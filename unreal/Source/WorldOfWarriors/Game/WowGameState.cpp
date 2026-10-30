#include "Game/WowGameState.h"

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
