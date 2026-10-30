// What every client sees of the match (the server's Wow::TeamMatch): phase, clock, team scores,
// winner; and each player's team, kills, deaths and score on their player state.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameStateBase.h"
#include "GameFramework/PlayerState.h"

#include "WowGameState.generated.h"

UENUM(BlueprintType)
enum class EWowMatchPhase : uint8
{
	Warmup,
	Playing,
	Results,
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

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
};
