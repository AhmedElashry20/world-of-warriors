// A server-side opponent: the rules' Wow::Ai::Brain decides (patrol, investigate, combat, retreat,
// search); this controller turns the decision into the same input frames a player sends, so a bot
// moves, aims, shoots and reloads under exactly a player's rules. Paths come from the navigation
// mesh (a NavMeshBoundsVolume in the level).
#pragma once

#include "CoreMinimal.h"
#include "AIController.h"
#include "Rules/WowAi.h"
#include "Templates/UniquePtr.h"

#include "WowBotController.generated.h"

UCLASS()
class WORLDOFWARRIORS_API AWowBotController : public AAIController
{
	GENERATED_BODY()

public:
	AWowBotController();

	// Lower: slower to react (easier enemies), as the test bed's story mercenaries.
	UPROPERTY(EditAnywhere, Category = "Wow")
	float Skill = 1.f;

	// Night lowers sight (PROJECT_NOTES.md section 4): Life mode sets it each tick by the world's hour;
	// elsewhere (no hours) as the level sets it.
	UPROPERTY(EditAnywhere, Category = "Wow")
	bool bNight = false;

	// Places to walk between when nothing is going on (none: the player starts' positions).
	UPROPERTY(EditAnywhere, Category = "Wow")
	TArray<FVector> PatrolPoints;

	Wow::Ai::Brain* GetBrain() const { return Brain.Get(); }

	// Server events passed on to the brain.
	void HearShot(const FVector& From);
	void Hurt(float Amount, float MaxHealth, const FVector& From);
	// Who hurt it last, and whether `C` did within `Seconds` (a raider fights back whoever it is).
	void NoteAttacker(AController* By);
	bool HurtBy(const AController* C, double Seconds) const;

	virtual void Tick(float DeltaSeconds) override;

	// A teammate's report: an enemy seen at `At` (PROJECT_NOTES.md section 4: a bot knows of a player by
	// sight, sound or a teammate's report).
	void HearReport(const FVector& At);
	// Server: a soldier of `Victim`'s side fell at `Where`: its bots near enough lose heart.
	static void TellFriendDown(UWorld* World, const AController* Victim, const FVector& Where);

protected:
	virtual void OnPossess(APawn* InPawn) override;

private:
	TUniquePtr<Wow::Ai::Brain> Brain;
	TUniquePtr<Wow::Ai::Thrower> Thrower;
	// A grenade being thrown: held (cooking) for HoldLeft more seconds, aimed along the plan.
	Wow::Ai::ThrowPlan Throw;
	double HoldLeft = 0.0;
	bool bReleasing = false;  // the frame that lets go, still facing the throw
	static constexpr double ThrowTurnRate = 720.0;  // degrees per second
	bool bThrowSmoke = false;
	// The count before a match and the result after it: ready behind his cover, weapon low, going nowhere.
	void StandBy(const FVector& Facing, float DeltaSeconds);
	uint32 Seq = 0;
	TWeakObjectPtr<AController> Attacker;
	double AttackedAt = -1000.0;
	FVector LastMoveGoal = FVector(FLT_MAX);
	// The last sighting passed to teammates (one every ReportEvery seconds at most).
	double ReportedAt = -100.0;
	static constexpr double ReportEvery = 2.0;
	// cm a walking goal moves before a new way is asked for (once there, any move over a metre).
	static constexpr double ReplanFollow = 600.0;
};
