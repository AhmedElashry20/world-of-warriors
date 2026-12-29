#include "AI/WowSquads.h"

#include "AI/WowBotController.h"
#include "AI/WowCoverMap.h"
#include "Combat/WowSmokeSubsystem.h"
#include "Combat/WowWeaponComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "NavigationPath.h"
#include "NavigationSystem.h"
#include "Player/WowCharacter.h"
#include "Rules/WowAi.h"
#include "Rules/WowDrop.h"
#include "Survival/WowVitalsComponent.h"

namespace
{
	class FMapGround final : public Wow::Squad::IGround
	{
	public:
		FMapGround(UWorld* InWorld, const AWowCoverMap* InCover) : World(InWorld), Cover(InCover)
		{
			Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
			Data = Nav ? Nav->GetDefaultNavDataInstance() : nullptr;
			Smoke = World->GetSubsystem<UWowSmokeSubsystem>();
		}

		virtual std::vector<Wow::Vec3> Way(const Wow::Vec3& From, const Wow::Vec3& To) const override
		{
			std::vector<Wow::Vec3> Out;
			if (!Data)
			{
				return Out;
			}
			FNavLocation A;
			FNavLocation B;
			if (!Nav->ProjectPointToNavigation(WowConvert::ToUnreal(From), A, FVector(200.0, 200.0, 300.0))
				|| !Nav->ProjectPointToNavigation(WowConvert::ToUnreal(To), B, FVector(400.0, 400.0, 400.0)))
			{
				return Out;
			}
			const FPathFindingResult Path = Nav->FindPathSync(FPathFindingQuery(World, *Data, A.Location, B.Location));
			if (Path.IsSuccessful() && Path.Path.IsValid())
			{
				for (const FNavPathPoint& P : Path.Path->GetPathPoints())
				{
					Out.push_back(WowConvert::ToRules(P.Location));
				}
			}
			return Out;
		}

		virtual void SpotsNear(const Wow::Vec3& At, double Within, std::vector<Wow::Squad::Spot>& Out) const override
		{
			if (!Cover)
			{
				return;
			}
			TArray<int32> Found;
			Cover->Near(WowConvert::ToUnreal(At), Within * 100.0, Found);
			for (const int32 I : Found)
			{
				Out.push_back(Cover->SpotOf(I));
			}
		}

		virtual bool Clear(const Wow::Vec3& From, const Wow::Vec3& To) const override
		{
			const FVector A = WowConvert::ToUnreal(From);
			const FVector B = WowConvert::ToUnreal(To);
			if (Smoke && Smoke->Blocks(A, B))
			{
				return false;
			}
			const FCollisionQueryParams Params(SCENE_QUERY_STAT(WowSquadSight), false);
			return !World->LineTraceTestByObjectType(A, B, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params);
		}

	private:
		UWorld* World;
		const AWowCoverMap* Cover;
		UNavigationSystemV1* Nav = nullptr;
		const ANavigationData* Data = nullptr;
		UWowSmokeSubsystem* Smoke = nullptr;
	};

	int32 IdOf(const AWowBotController* Bot)
	{
		const AWowPlayerState* PS = Bot ? Bot->GetPlayerState<AWowPlayerState>() : nullptr;
		return PS ? PS->MatchId : 0;
	}
}

void UWowSquads::Deinitialize()
{
	Leaders.Reset();
	Super::Deinitialize();
}

void UWowSquads::Reset()
{
	for (const TPair<int32, TSharedPtr<Wow::Squad::Leader>>& L : Leaders)
	{
		L.Value->Reset();
	}
	Thrown.Reset();
}

Wow::Squad::Leader& UWowSquads::LeaderOf(int32 Side)
{
	TSharedPtr<Wow::Squad::Leader>& L = Leaders.FindOrAdd(Side);
	if (!L)
	{
		L = MakeShared<Wow::Squad::Leader>();
	}
	return *L;
}

std::vector<Wow::Squad::Man> UWowSquads::MenOf(int32 Side) const
{
	std::vector<Wow::Squad::Man> Out;
	for (TActorIterator<AWowBotController> It(GetWorld()); It; ++It)
	{
		const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
		const AWowCharacter* Body = It->GetPawn<AWowCharacter>();
		if (!PS || PS->Team != Side || !Body || !Body->IsAlive() || Wow::Drop::InAir(Body->DropPhase()))
		{
			continue;
		}
		Wow::Squad::Man M;
		M.Id = PS->MatchId;
		M.At = WowConvert::ToRules(Body->GetActorLocation() - FVector(0.0, 0.0, Body->GetSimpleCollisionHalfHeight()));
		M.Health = Body->GetVitals() ? Body->GetVitals()->GetHealth() : 100.0;
		if (const Wow::Loadout* Kit = Body->GetWeapon() ? Body->GetWeapon()->GetLoadout() : nullptr)
		{
			M.Smokes = Kit->SmokeCount;
		}
		M.bBusy = It->GetBrain() && It->GetBrain()->Mode != Wow::Ai::State::Patrol;
		Out.push_back(M);
	}
	return Out;
}

void UWowSquads::Step(float DeltaSeconds, int32 Side, const std::vector<Wow::Squad::Goal>& Goals, const FVector& Front)
{
	const FMapGround Ground(GetWorld(), AWowCoverMap::In(GetWorld()));
	LeaderOf(Side).Step(DeltaSeconds, MenOf(Side), Goals, WowConvert::ToRules(Front), Ground);
}

const Wow::Squad::Order* UWowSquads::OrderFor(const AWowBotController* Bot) const
{
	const AWowPlayerState* PS = Bot ? Bot->GetPlayerState<AWowPlayerState>() : nullptr;
	const TSharedPtr<Wow::Squad::Leader>* L = PS ? Leaders.Find(PS->Team) : nullptr;
	if (!L)
	{
		return nullptr;
	}
	const Wow::Squad::Order& O = (*L)->OrderFor(PS->MatchId);
	return O.What == Wow::Squad::Order::Kind::None ? nullptr : &O;
}

void UWowSquads::Seen(AWowBotController* Bot, const FVector& At, bool bSaw)
{
	const AWowPlayerState* PS = Bot ? Bot->GetPlayerState<AWowPlayerState>() : nullptr;
	if (PS && Leaders.Contains(PS->Team))
	{
		LeaderOf(PS->Team).Seen(WowConvert::ToRules(At));
		if (bSaw)
		{
			Tell(Bot, Wow::Squad::Say::Contact, At);
		}
	}
}

void UWowSquads::Tell(AWowBotController* Bot, Wow::Squad::Say What, const FVector& At)
{
	const AWowPlayerState* PS = Bot ? Bot->GetPlayerState<AWowPlayerState>() : nullptr;
	AWowGameMode* Mode = GetWorld()->GetAuthGameMode<AWowGameMode>();
	if (PS && Mode && Leaders.Contains(PS->Team) && LeaderOf(PS->Team).Air.May(What))
	{
		Mode->Radio(PS->Team, FName(UTF8_TO_TCHAR(Wow::Squad::SayKey(What))), -1, At, Bot);
	}
}

bool UWowSquads::TakeSmoke(const AWowBotController* Bot)
{
	const Wow::Squad::Order* O = OrderFor(Bot);
	if (!O || O->What != Wow::Squad::Order::Kind::Smoke || Thrown.FindRef(IdOf(Bot)) == O->Smoke)
	{
		return false;
	}
	Thrown.Add(IdOf(Bot), O->Smoke);
	return true;
}
