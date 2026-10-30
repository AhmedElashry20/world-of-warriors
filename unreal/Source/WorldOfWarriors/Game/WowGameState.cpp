#include "Game/WowGameState.h"

#include "Audio/WowSoundSubsystem.h"
#include "Fx/WowFxSubsystem.h"
#include "Rules/WowCombat.h"

#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"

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
	DOREPLIFETIME(AWowGameState, bWorld);
	DOREPLIFETIME(AWowGameState, StoryState);
	DOREPLIFETIME(AWowGameState, StoryStep);
	DOREPLIFETIME(AWowGameState, StoryHoldLeft);
	DOREPLIFETIME(AWowGameState, StoryObjective);
	DOREPLIFETIME(AWowGameState, StoryTarget);
	DOREPLIFETIME(AWowGameState, CalendarSeconds);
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
