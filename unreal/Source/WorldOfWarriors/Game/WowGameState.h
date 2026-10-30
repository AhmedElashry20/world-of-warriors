// What every client sees of the match (the server's Wow::TeamMatch): phase, clock, team scores,
// winner; and each player's team, kills, deaths and score on their player state.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameStateBase.h"
#include "GameFramework/PlayerState.h"
#include "Game/WowBackendSubsystem.h"

#include "WowGameState.generated.h"

UENUM(BlueprintType)
enum class EWowMatchPhase : uint8
{
	Warmup,
	Playing,
	Results,
};

// A Domination flag as clients see it.
USTRUCT(BlueprintType)
struct FWowFlagState
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	FVector Position = FVector::ZeroVector;

	// -1 nobody, 0 or 1.
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Owner = -1;

	// -1 (team 0) .. +1 (team 1).
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float Progress = 0.f;
};

UCLASS()
class WORLDOFWARRIORS_API AWowGameState : public AGameStateBase
{
	GENERATED_BODY()

public:
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	EWowMatchPhase Phase = EWowMatchPhase::Warmup;

	// Seconds left in the phase.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float Clock = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 ScoreTeam0 = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 ScoreTeam1 = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 ScoreLimit = 30;

	// -1: a draw (or not over).
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Winner = -1;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Round = 1;

	// The combat operation's circle (no circle: radius 0). State: 0 waiting, 1 closing, 2 done.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 ZoneState = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float ZoneClock = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector ZoneCentre = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float ZoneRadius = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector ZoneNextCentre = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float ZoneNextRadius = 0.f;

	// A story mission's blast (what was planted going up): the grenade's burst on every screen.
	UFUNCTION(NetMulticast, Reliable)
	void MulticastBlast(FVector Where);

	// A story mission (Story mode; StoryState < 0: none): its state (Wow::Story::State), the step,
	// the seconds left to hold or set, the step's objective (a string key) and where it points.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 StoryState = -1;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 StoryStep = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float StoryHoldLeft = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FName StoryObjective;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector StoryTarget = FVector::ZeroVector;

	// Life mode: a world, not a match (no teams to score, no clock): the HUD shows no score line.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	bool bWorld = false;

	// Added to the server's clock for the in-game calendar (Life mode: seconds since the world's
	// epoch, the same on every server, so a day is the same day everywhere).
	UPROPERTY(Replicated)
	double CalendarSeconds = 0.0;

	// Domination's flags (none in other modes).
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	TArray<FWowFlagState> Flags;

	// Hardpoint: the zone (radius 0: not this mode), the next one, who holds it (-1 nobody, 0 or
	// 1, 2 contested) and the seconds until it moves.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector HardpointCentre = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector HardpointNext = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float HardpointRadius = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 HardpointHolder = -1;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float HardpointClock = 0.f;

	// The combat operation's plane (duration 0: none): where it set off, its velocity (cm/s), the
	// server time it set off and the seconds it takes across the area.
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector PlaneFrom = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	FVector PlaneVelocity = FVector::ZeroVector;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	double PlaneStart = 0.0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float PlaneDuration = 0.f;

	// 0 at the start of the path, 1 at the far edge of the area (more after); 0 with no plane.
	double PlaneShare() const;
	FVector PlanePosition() const;

	// The server's simulation tick as the client draws the world now (for lag compensation): its
	// clock, less the time other players are drawn behind.
	double ViewTick(double InterpSeconds = 0.1) const;

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
};

UCLASS()
class WORLDOFWARRIORS_API AWowPlayerState : public APlayerState
{
	GENERATED_BODY()

public:
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Team = -1;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Kills = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 Deaths = 0;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	int32 MatchScore = 0;

	// The id the rules' match knows this player by (players positive, bots negative).
	int32 MatchId = 0;

	// Server: the character from the backend (none: a guest with the default spread).
	FString CharacterId;
	TOptional<FWowCharacterRecord> Record;

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
};
