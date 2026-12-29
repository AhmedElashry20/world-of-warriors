#include "AI/WowCoverMap.h"

#include "Components/SceneComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerStart.h"
#include "NavigationSystem.h"
#include "WorldOfWarriors.h"
#include "World/WowPlayArea.h"
#include "World/WowStrongpoint.h"

namespace
{
	bool Hit(const UWorld* World, const FVector& A, const FVector& B, FHitResult* Out = nullptr)
	{
		const FCollisionQueryParams Params(SCENE_QUERY_STAT(WowCover), false);
		const FCollisionObjectQueryParams Solid(FCollisionObjectQueryParams::AllStaticObjects);
		FHitResult Found;
		const bool bHit = World->LineTraceSingleByObjectType(Found, A, B, Solid, Params);
		if (Out)
		{
			*Out = Found;
		}
		return bHit;
	}
}

AWowCoverMap::AWowCoverMap()
{
	PrimaryActorTick.bCanEverTick = false;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
	SetCanBeDamaged(false);
}

AWowCoverMap* AWowCoverMap::In(UWorld* World, bool bMake)
{
	if (!World)
	{
		return nullptr;
	}
	if (TActorIterator<AWowCoverMap> It(World); It)
	{
		return *It;
	}
	if (!bMake || World->GetNetMode() == NM_Client)
	{
		return nullptr;
	}
	FActorSpawnParameters Params;
	Params.ObjectFlags |= RF_Transient;
	AWowCoverMap* Map = World->SpawnActor<AWowCoverMap>(Params);
	if (Map)
	{
		const double From = FPlatformTime::Seconds();
		const int32 N = Map->Build();
		UE_LOG(LogWow, Log, TEXT("Cover worked out at run time: %d places in %.2f s (Tools/import_modes.py keeps it in the level)"), N, FPlatformTime::Seconds() - From);
	}
	return Map;
}

int32 AWowCoverMap::Build()
{
	At.Reset();
	Low.Reset();
	High.Reset();
	Indexed = -1;
	UWorld* World = GetWorld();
	const UNavigationSystemV1* Nav = World ? FNavigationSystem::GetCurrent<UNavigationSystemV1>(World) : nullptr;
	if (!Nav)
	{
		return 0;
	}
	// Looked from: the street points, the places held and the starts.
	TArray<FVector> From;
	if (const AWowPlayArea* Place = AWowPlayArea::In(World))
	{
		From.Append(Place->Streets);
	}
	for (TActorIterator<APlayerStart> It(World); It; ++It)
	{
		From.Add(It->GetActorLocation());
	}
	for (TActorIterator<AWowStrongpoint> It(World); It; ++It)
	{
		From.Add(It->GetActorLocation());
		for (int32 K = 0; K < 8; ++K)
		{
			From.Add(It->GetActorLocation() + FRotator(0.0, 45.0 * K, 0.0).Vector() * It->Radius * 0.55);
		}
	}
	TSet<FIntPoint> Used;
	const auto Try = [&](const FVector& Want) {
		FNavLocation On;
		if (!Nav->ProjectPointToNavigation(Want, On, FVector(60.0, 60.0, 160.0)))
		{
			return;
		}
		const FIntPoint Key(FMath::FloorToInt(On.Location.X / Apart), FMath::FloorToInt(On.Location.Y / Apart));
		if (Used.Contains(Key))
		{
			return;
		}
		// The ground itself, not the navigation mesh's idea of it.
		FHitResult Floor;
		if (!Hit(World, On.Location + FVector(0.0, 0.0, 120.0), On.Location - FVector(0.0, 0.0, 120.0), &Floor) || Floor.ImpactNormal.Z < 0.7)
		{
			return;
		}
		const FVector Foot = Floor.ImpactPoint;
		uint16 L = 0;
		uint16 H = 0;
		for (int32 K = 0; K < Wow::Squad::Sectors; ++K)
		{
			const FVector Dir = WowConvert::DirToUnreal(Wow::Squad::SectorDir(K));
			const FVector Knee = Foot + FVector(0.0, 0.0, 95.0);
			const FVector Eye = Foot + FVector(0.0, 0.0, 155.0);
			L |= Hit(World, Knee, Knee + Dir * Lean) ? 1 << K : 0;
			H |= Hit(World, Eye, Eye + Dir * Lean) ? 1 << K : 0;
		}
		// (Nothing beside it, or shut in on nearly every side: no use to anybody.)
		if (L == 0 || FMath::CountBits(static_cast<uint64>(H)) > 12)
		{
			return;
		}
		Used.Add(Key);
		At.Add(Foot);
		Low.Add(L);
		High.Add(H);
	};
	for (const FVector& P : From)
	{
		const FVector Waist = P + FVector(0.0, 0.0, 20.0);
		FHitResult Floor;
		const FVector Foot = Hit(World, Waist + FVector(0.0, 0.0, 60.0), Waist - FVector(0.0, 0.0, 250.0), &Floor) ? FVector(Floor.ImpactPoint) : P;
		// (Low enough to find a barrier or a bonnet, over a kerb.)
		const FVector Eye = Foot + FVector(0.0, 0.0, 70.0);
		for (int32 K = 0; K < 24; ++K)
		{
			const FVector Dir = FRotator(0.0, 15.0 * K, 0.0).Vector();
			FHitResult Wall;
			if (Hit(World, Eye, Eye + Dir * RayFar, &Wall) && Wall.Distance > 60.f)
			{
				// Beside it: off the face along its own normal, and a step along it each way.
				const FVector Out = FVector(Wall.ImpactNormal.X, Wall.ImpactNormal.Y, 0.0).GetSafeNormal();
				const FVector Side(-Out.Y, Out.X, 0.0);
				const FVector Beside = Wall.ImpactPoint + (Out.IsNearlyZero() ? -Dir : Out) * 55.0 - FVector(0.0, 0.0, 70.0);
				Try(Beside);
				Try(Beside + Side * 170.0);
				Try(Beside - Side * 170.0);
			}
		}
	}
	return At.Num();
}

void AWowCoverMap::Index() const
{
	if (Indexed == At.Num())
	{
		return;
	}
	Grid.Reset();
	for (int32 I = 0; I < At.Num(); ++I)
	{
		Grid.Add(FIntPoint(FMath::FloorToInt(At[I].X / Cell), FMath::FloorToInt(At[I].Y / Cell)), I);
	}
	Indexed = At.Num();
}

void AWowCoverMap::Near(const FVector& Where, double Within, TArray<int32>& Out) const
{
	Index();
	const FIntPoint Lo(FMath::FloorToInt((Where.X - Within) / Cell), FMath::FloorToInt((Where.Y - Within) / Cell));
	const FIntPoint Hi(FMath::FloorToInt((Where.X + Within) / Cell), FMath::FloorToInt((Where.Y + Within) / Cell));
	for (int32 X = Lo.X; X <= Hi.X; ++X)
	{
		for (int32 Y = Lo.Y; Y <= Hi.Y; ++Y)
		{
			for (auto It = Grid.CreateConstKeyIterator(FIntPoint(X, Y)); It; ++It)
			{
				if (FVector::DistSquared2D(At[It.Value()], Where) <= Within * Within)
				{
					Out.Add(It.Value());
				}
			}
		}
	}
}

Wow::Squad::Spot AWowCoverMap::SpotOf(int32 I) const
{
	return {WowConvert::ToRules(At[I]), Low[I], High[I]};
}

int32 AWowCoverMap::BestNear(const FVector& Where, double Within, const FVector& Threat, const TArray<FVector>& NotNear, double Room) const
{
	TArray<int32> Around;
	Near(Where, Within, Around);
	const Wow::Vec3 Foe = WowConvert::ToRules(Threat);
	int32 Best = INDEX_NONE;
	double BestScore = -1e9;
	for (const int32 I : Around)
	{
		if (FMath::Abs(At[I].Z - Where.Z) > 250.0 || NotNear.ContainsByPredicate([&](const FVector& P) { return FVector::DistSquared2D(P, At[I]) < Room * Room; }))
		{
			continue;
		}
		const Wow::Squad::Spot S = SpotOf(I);
		const double Score = Wow::Squad::Worth(S, Wow::Squad::Sector(S.At, Foe)) * 400.0 - FVector::Dist2D(At[I], Where);
		if (Score > BestScore)
		{
			BestScore = Score;
			Best = I;
		}
	}
	return Best;
}
