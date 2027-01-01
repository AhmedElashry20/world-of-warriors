#include "Game/WowGameState.h"

#include "Audio/WowSoundSubsystem.h"
#include "Fx/WowFxSubsystem.h"
#include "Player/WowHands.h"
#include "Rules/WowCombat.h"
#include "Rules/WowLife.h"

#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "World/WowStrongpoint.h"
#include "World/WowStreetHarm.h"

void AWowGameState::OnRep_World()
{
	if (bWorld)
	{
		AWowStrongpoint::ClearAway(GetWorld());
	}
}

void AWowGameState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowGameState, Phase);
	DOREPLIFETIME(AWowGameState, Clock);
	DOREPLIFETIME(AWowGameState, ScoreTeam0);
	DOREPLIFETIME(AWowGameState, ScoreTeam1);
	DOREPLIFETIME(AWowGameState, ScoreLimit);
	DOREPLIFETIME(AWowGameState, Winner);
	DOREPLIFETIME(AWowGameState, Round);
	DOREPLIFETIME(AWowGameState, ZoneState);
	DOREPLIFETIME(AWowGameState, ZoneClock);
	DOREPLIFETIME(AWowGameState, ZoneCentre);
	DOREPLIFETIME(AWowGameState, ZoneRadius);
	DOREPLIFETIME(AWowGameState, ZoneNextCentre);
	DOREPLIFETIME(AWowGameState, ZoneNextRadius);
	DOREPLIFETIME(AWowGameState, Flags);
	DOREPLIFETIME(AWowGameState, ModeKey);
	DOREPLIFETIME(AWowGameState, OrderKey);
	DOREPLIFETIME(AWowGameState, PlaceAr);
	DOREPLIFETIME(AWowGameState, PlaceEn);
	DOREPLIFETIME(AWowGameState, bHeld);
	DOREPLIFETIME(AWowGameState, TeamScores);
	DOREPLIFETIME(AWowGameState, WarChapter);
	DOREPLIFETIME(AWowGameState, FrontAt);
	DOREPLIFETIME(AWowGameState, HardpointAr);
	DOREPLIFETIME(AWowGameState, HardpointEn);
	DOREPLIFETIME(AWowGameState, HardpointNextAr);
	DOREPLIFETIME(AWowGameState, HardpointNextEn);
	DOREPLIFETIME(AWowGameState, bWorld);
	DOREPLIFETIME(AWowGameState, bChooseWeapons);
	DOREPLIFETIME(AWowGameState, StoryState);
	DOREPLIFETIME(AWowGameState, BurntCars);
	DOREPLIFETIME(AWowGameState, StoryStep);
	DOREPLIFETIME(AWowGameState, StoryHoldLeft);
	DOREPLIFETIME(AWowGameState, StoryObjective);
	DOREPLIFETIME(AWowGameState, StoryTarget);
	DOREPLIFETIME(AWowGameState, StoryFound);
	DOREPLIFETIME(AWowGameState, StoryCount);
	DOREPLIFETIME(AWowGameState, StoryLimitLeft);
	DOREPLIFETIME(AWowGameState, bStoryUnseen);
	DOREPLIFETIME(AWowGameState, StoryNotice);
	DOREPLIFETIME(AWowGameState, StoryNoticeFrom);
	DOREPLIFETIME(AWowGameState, StoryEnd);
	DOREPLIFETIME(AWowGameState, CalendarSeconds);
	DOREPLIFETIME(AWowGameState, MatchHour);
	DOREPLIFETIME(AWowGameState, WeatherSeed);
	DOREPLIFETIME(AWowGameState, WeatherForce);
	DOREPLIFETIME(AWowGameState, HardpointCentre);
	DOREPLIFETIME(AWowGameState, HardpointNext);
	DOREPLIFETIME(AWowGameState, HardpointRadius);
	DOREPLIFETIME(AWowGameState, HardpointHolder);
	DOREPLIFETIME(AWowGameState, HardpointClock);
	DOREPLIFETIME(AWowGameState, PlaneFrom);
	DOREPLIFETIME(AWowGameState, PlaneVelocity);
	DOREPLIFETIME(AWowGameState, PlaneStart);
	DOREPLIFETIME(AWowGameState, PlaneDuration);
	DOREPLIFETIME(AWowGameState, bZoneHeld);
}

double AWowGameState::DrawnAt() const
{
	const UWorld* World = GetWorld();
	if (DrawnFrame != GFrameCounter && World)
	{
		DrawnFrame = GFrameCounter;
		DrawnBefore = Drawn;
		// (On the server's own machine only a host draws anybody, its guests: AWowCharacter::DrawGuest.)
		const bool bNow = World->GetNetMode() == NM_Standalone || World->GetNetMode() == NM_DedicatedServer;
		Behind.Step(World->GetDeltaSeconds());
		// Never back in time: a better reckoning of the server's clock slows the others for a moment.
		Drawn = FMath::Max(Drawn, GetServerWorldTimeSeconds() - (bNow ? 0.0 : Behind.Get()));
		if (Drawn - GetServerWorldTimeSeconds() > 0.5)
		{
			Drawn = GetServerWorldTimeSeconds() - Behind.Get();  // (another server's clock)
		}
	}
	return Drawn;
}

double AWowGameState::ViewTick() const
{
	const UWorld* World = GetWorld();
	if (World && (World->GetNetMode() == NM_Standalone || World->GetNetMode() == NM_DedicatedServer))
	{
		return GetServerWorldTimeSeconds() * AWowCharacter::PoseRate;
	}
	DrawnAt();
	return DrawnBefore * AWowCharacter::PoseRate;
}

void AWowPlayerState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowPlayerState, Team);
	DOREPLIFETIME(AWowPlayerState, Kills);
	DOREPLIFETIME(AWowPlayerState, Deaths);
	DOREPLIFETIME(AWowPlayerState, MatchScore);
	DOREPLIFETIME_CONDITION(AWowPlayerState, Primary, COND_OwnerOnly);
	DOREPLIFETIME(AWowPlayerState, SquadNo);
	DOREPLIFETIME(AWowPlayerState, Hand);
	DOREPLIFETIME(AWowPlayerState, Outfit);
}

double AWowGameState::PlaneShare() const
{
	return PlaneDuration > 0.f ? (GetServerWorldTimeSeconds() - PlaneStart) / PlaneDuration : 0.0;
}

FVector AWowGameState::PlanePosition() const
{
	return PlaneFrom + PlaneVelocity * FMath::Max(0.0, GetServerWorldTimeSeconds() - PlaneStart);
}

void AWowGameState::MulticastBlast_Implementation(FVector Where)
{
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
	{
		Sounds->Burst(Wow::Throwables::Frag, Where);
	}
	if (UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>())
	{
		Fx->Burst(Wow::Throwables::Frag, Where);
	}
	UWowHands::Blast(GetWorld(), Where);
}

void AWowGameState::BurnCar(const FVector& Where)
{
	BurntCars.Add(Where);
	MulticastCarBlast(Where);
}

void AWowGameState::OnRep_BurntCars()
{
	if (UWowStreetHarm* Streets = GetWorld()->GetSubsystem<UWowStreetHarm>())
	{
		for (const FVector& Where : BurntCars)
		{
			Streets->Burnt(Where, false);
		}
	}
}

void AWowGameState::MulticastCarBlast_Implementation(FVector_NetQuantize Where)
{
	if (UWowStreetHarm* Streets = GetWorld()->GetSubsystem<UWowStreetHarm>())
	{
		Streets->Burnt(Where, true);
	}
}

void AWowGameState::MulticastCarHurt_Implementation(FVector_NetQuantize Where, uint8 Stage)
{
	if (UWowStreetHarm* Streets = GetWorld()->GetSubsystem<UWowStreetHarm>())
	{
		Streets->Hurt(Where, Stage);
	}
}

void AWowGameState::MulticastFallen_Implementation(APlayerState* Killer, APlayerState* Victim, FName With, bool bHead)
{
	if (GetNetMode() == NM_DedicatedServer || !Victim)
	{
		return;
	}
	FWowFallen F;
	const AWowPlayerState* V = Cast<AWowPlayerState>(Victim);
	F.Victim = Victim->GetPlayerName();
	F.VictimTeam = V ? V->Team : -1;
	F.VictimId = Victim->GetPlayerId();
	if (Killer && Killer != Victim)
	{
		const AWowPlayerState* K = Cast<AWowPlayerState>(Killer);
		F.Killer = Killer->GetPlayerName();
		F.KillerTeam = K ? K->Team : -1;
		F.KillerId = Killer->GetPlayerId();
	}
	F.With = With;
	F.bHead = bHead;
	F.At = GetWorld()->GetTimeSeconds();
	constexpr int32 Keep = 12;
	LastFallen.Add(F);
	if (LastFallen.Num() > Keep)
	{
		LastFallen.RemoveAt(0, LastFallen.Num() - Keep);
	}
}

double AWowGameState::CalendarNow() const
{
	return GetServerWorldTimeSeconds() + CalendarSeconds;
}

double AWowGameState::HourNow(const Wow::Balance& B) const
{
	return bWorld ? Wow::Life::HourAt(CalendarNow(), B) : static_cast<double>(MatchHour);
}

Wow::Weather::Sky AWowGameState::SkyAt(double T, const Wow::Balance& B) const
{
	if (WeatherForce >= 0 && WeatherForce <= static_cast<int32>(Wow::Weather::Kind::Rain))
	{
		return Wow::Weather::Held(static_cast<Wow::Weather::Kind>(WeatherForce), B);
	}
	return Wow::Weather::At(T, static_cast<uint32>(FMath::Max(0, WeatherSeed)), B);
}

Wow::Vec2 AWowGameState::WindAt(double T, const Wow::Balance& B) const
{
	Wow::Wind W;
	W.Time = T;
	return Wow::Weather::WindIn(W.Vector(B), SkyAt(T, B).Dust, B);
}

Wow::Weather::Sky AWowGameState::SkyIn(const UWorld* World, const Wow::Balance& B)
{
	const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
	return GS ? GS->SkyNow(B) : Wow::Weather::Sky();
}

Wow::Vec2 AWowGameState::WindIn(const UWorld* World, const Wow::Balance& B)
{
	const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
	if (GS)
	{
		return GS->WindNow(B);
	}
	const Wow::Wind W;
	return W.Vector(B);
}
