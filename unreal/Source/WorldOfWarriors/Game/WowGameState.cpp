#include "Game/WowGameState.h"

#include "Audio/WowSoundSubsystem.h"
#include "Fx/WowFxSubsystem.h"
#include "Rules/WowCombat.h"
#include "Rules/WowLife.h"

#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "World/WowStrongpoint.h"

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
	DOREPLIFETIME(AWowGameState, StoryState);
	DOREPLIFETIME(AWowGameState, StoryStep);
	DOREPLIFETIME(AWowGameState, StoryHoldLeft);
	DOREPLIFETIME(AWowGameState, StoryObjective);
	DOREPLIFETIME(AWowGameState, StoryTarget);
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
}

double AWowGameState::ViewTick(double InterpSeconds) const
{
	return (GetServerWorldTimeSeconds() - InterpSeconds) * AWowCharacter::PoseRate;
}

void AWowPlayerState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowPlayerState, Team);
	DOREPLIFETIME(AWowPlayerState, Kills);
	DOREPLIFETIME(AWowPlayerState, Deaths);
	DOREPLIFETIME(AWowPlayerState, MatchScore);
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
