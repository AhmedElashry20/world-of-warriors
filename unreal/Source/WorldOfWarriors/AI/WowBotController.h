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

class AWowGameMode;
class AWowPickup;
class AWowCharacter;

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

	// On his way out of where no way leads from.
	bool IsStray() const { return bStray; }
	// What he has set out for, of all that lies about.
	const AWowPickup* GetErrand() const { return Errand.Get(); }
	// What he is about, in a few words (for the tests).
	FString Tell() const;
	Wow::Ai::Brain* GetBrain() const { return Brain.Get(); }
	// How far it has made out whom it stands guard against (the mode's say: AWowGameMode::BotIsWary).
	const Wow::Ai::Notice& GetNotice() const { return Notice; }

	// Server events passed on to the brain.
	void HearShot(const FVector& From, const AController* By = nullptr);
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
	Wow::Ai::Notice Notice;
	TUniquePtr<Wow::Ai::Thrower> Thrower;
	// A grenade being thrown: held (cooking) for HoldLeft more seconds, aimed along the plan.
	Wow::Ai::ThrowPlan Throw;
	double HoldLeft = 0.0;
	bool bReleasing = false;  // the frame that lets go, still facing the throw
	static constexpr double ThrowTurnRate = 720.0;  // degrees per second
	// The count before a match and the result after it: ready behind his cover, weapon low, going nowhere.
	void StandBy(const FVector& Facing, float DeltaSeconds);
	uint32 Seq = 0;
	// The two sides' ends and this bot's lane between them (a map with team starts).
	void PlanRounds();
	// Where to come down, falling: open ground near `Want`.
	Wow::Vec2 LandAt(const Wow::Vec2& Want);
	bool bLandAt = false;
	Wow::Vec2 LandWant, LandSpot;
	// A thing lying about that he goes and gets, his mode willing (AWowGameMode::BotFetches): one he can walk to, no
	// mate's, and left alone for good when he comes no nearer to having it.
	bool Fetch(double DeltaSeconds, const AWowGameMode& Mode, FVector& Out);
	TWeakObjectPtr<const AWowPickup> Errand;
	TSet<TWeakObjectPtr<const AWowPickup>> NotThat;
	FVector ErrandAt = FVector::ZeroVector;  // (the ground beside it)
	double ErrandLeft = 0.0;
	double ErrandNear = 0.0;
	double FetchAt = 0.0;
	bool bAtErrand = false;
	// The way: by the navigation mesh, or a step straight there.
	void Walk(const Wow::Ai::Intent& I, float DeltaSeconds);
	// A teammate who is down and has nobody nearer: `Out` where he lies.
	const AWowCharacter* ToHelp(const AWowCharacter* Me) const;
	// Getting nowhere on its way: over what is there, round it, and at last somewhere else.
	double JamFor = 0.0;
	FVector JamAt = FVector::ZeroVector;
	int32 JamRun = 0;
	double HopLeft = 0.0;
	double AsideLeft = 0.0;
	double AsideWay = 1.0;
	double AskedAt = -100.0;
	// No way leads from where he is: straight to the nearest ground that is joined to the streets.
	void FindWayOut();
	double MeshAt = 0.0;
	bool bStray = false;
	bool bHelps = false;       // (at a mate's side, raising him)
	float StuckFor = 0.f;      // (near him, and no nearer)
	bool bStrayLow = false;
	int32 StrayTries = 0;
	FVector StrayTo = FVector::ZeroVector;
	bool bOffRoof = false;  // (under the canopy from there: on to StrayTo)
	bool bWalking = false;
	// Out of rounds with somebody near: the pistol, until it is quiet.
	bool bPistol = false;
	TWeakObjectPtr<AController> Attacker;
	double AttackedAt = -1000.0;
	FVector LastMoveGoal = FVector(FLT_MAX);
	// The last sighting passed to teammates (one every ReportEvery seconds at most).
	double ReportedAt = -100.0;
	static constexpr double ReportEvery = 2.0;
	// cm a goal moves before a new way is asked for: a fifth of the way there, within these.
	static constexpr double ReplanLeast = 100.0;
	static constexpr double ReplanMost = 600.0;
	// Seconds of walking without getting a metre and a half on, before it does something about it.
	static constexpr double JamAfter = 2.2;
	static constexpr double JamMove = 150.0;
	static constexpr double JamFree = 500.0;
	static constexpr double TurnRate = 260.0;  // degrees per second, a human's
};
