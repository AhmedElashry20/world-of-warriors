// The body (PROJECT_NOTES.md section 4), decided on the server: health, stamina, fatigue, hunger, thirst,
// injury, armour. The rules' Wow::Character, Wow::Vitals and Wow::Armour hold the state; this
// component steps them, takes damage, and replicates what the HUD shows (health and armour to
// everyone, the rest to the owner only).
#pragma once

#include "CoreMinimal.h"
#include "Components/ActorComponent.h"
#include "Rules/WowTraining.h"
#include "Rules/WowWounds.h"
#include "Rules/WowCombat.h"
#include "Rules/WowJobs.h"
#include "Rules/WowLife.h"
#include "Rules/WowMove.h"
#include "Rules/WowRules.h"

#include "WowVitalsComponent.generated.h"

class AController;

// One kind of supply carried, as its owner sees it (the server keeps the real ones).
USTRUCT(BlueprintType)
struct FWowSupply
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	FName Item;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Count = 0;
};

// The character's progress as its owner sees it (the character sheet): level, experience,
// points to spend, attributes and skills in the rules' order (Wow::Attr, Wow::Skill).
USTRUCT(BlueprintType)
struct FWowProgress
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Level = 1;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float Xp = 0.f;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float XpNext = 100.f;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 FreePoints = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Age = 18;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float Proficiency = 50.f;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	TArray<float> Attributes;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	TArray<float> Skills;

	// What is carried, and what can be carried before it slows (kg).
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float LoadKg = 0.f;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float CarryKg = 27.5f;

	// Over the capacity (the rules' own answer, not the rounded numbers): slower.
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	bool bOverloaded = false;

	// Wounds (Wow::Wounds): bleeding, a hurt leg (a limp), a hurt arm (the aim shakes).
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	bool bBleeding = false;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	bool bLegWound = false;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	bool bArmWound = false;

	// The money as last read from the backend (-1: not known yet, or a guest's: none).
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int64 Money = -1;

	bool operator==(const FWowProgress& O) const
	{
		return Level == O.Level && Xp == O.Xp && XpNext == O.XpNext && FreePoints == O.FreePoints && Age == O.Age
			&& Proficiency == O.Proficiency && Attributes == O.Attributes && Skills == O.Skills && LoadKg == O.LoadKg
			&& CarryKg == O.CarryKg && bOverloaded == O.bOverloaded
			&& bBleeding == O.bBleeding && bLegWound == O.bLegWound && bArmWound == O.bArmWound && Money == O.Money;
	}
};

UCLASS(ClassGroup = (Wow), meta = (BlueprintSpawnableComponent))
class WORLDOFWARRIORS_API UWowVitalsComponent : public UActorComponent
{
	GENERATED_BODY()

public:
	UWowVitalsComponent();

	UFUNCTION(BlueprintPure, Category = "Wow")
	float GetHealth() const { return Health; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	float GetMaxHealth() const { return MaxHealth; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	float GetStamina() const { return Stamina; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	float GetMaxStamina() const { return MaxStamina; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	float GetHunger() const { return Hunger; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	float GetThirst() const { return Thirst; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	float GetFatigue() const { return Fatigue; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	float GetVest() const { return Vest; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	float GetHelmet() const { return Helmet; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	bool IsInjured() const { return bInjured; }

	// Server: the Tactical awareness attribute (enemies spot an aware player later).
	float GetTactical() const { return static_cast<float>(Sheet.Attr(Wow::Attr::Tactical)); }

	// Server: the character's sheet (from the backend), or a fresh one with the default spread.
	void SetCharacter(const Wow::Character& InSheet);
	// Server: damage from a weapon (armour takes its share) or not (the zone, falling, hunger).
	// Returns true when it killed.
	// `bArmoured` false: the vest and the helmet do not cover where it struck (a limb).
	// `bReact` false: a bot hurt by it does not take it for a new attack (bleeding: the wound's, not
	// a shot's, though the one who opened it is credited).
	bool ApplyDamage(float Amount, bool bHead, bool bFromWeapon, AController* Instigator, FName With, bool bArmoured = true, bool bReact = true);
	// The damage the last ApplyDamage let through (after the armour).
	double LastThrough() const { return LastDamageThrough; }
	// Where the next damage comes from, when it is not from where who did it stands (a blast).
	void CameFrom(const FVector& Where) { HurtFrom = Where; }
	// Server: when the body last fired or was hurt by a weapon (world seconds), and marking it: the
	// Living World's people do not talk to someone in a fight (Wow::Living::CanTalk).
	double LastCombatAt() const { return CombatAt; }
	void MarkCombat();
	// Server: knocked down with nobody left standing on its side: the end.
	void GiveUp();
	// Server: a bandage or a kit finished: health up to `To` (never down).
	void HealTo(float To);
	// Server: armour put on (condition 0..100).
	void SetArmour(float InVest, float InHelmet);
	// Server: the rules' armour (picking a vest up changes it); Changed() after.
	Wow::Armour& GetArmour() { return Armour; }
	const Wow::Armour& GetArmour() const { return Armour; }
	void Changed()
	{
		bSuppliesDirty = true;
		Publish();
	}
	// The movement factor from agility, age, fatigue and injury (the server's).
	float SpeedFactor() const;
	// Whether the body can sprint at all: not with a hurt leg, not winded. The server's word; the
	// owner predicts by its copy.
	bool CanSprint() const;
	bool IsWinded() const { return bWinded; }
	// What a jump costs of the stamina shown (a fight's breath, or the needs' stamina in Life mode).
	double JumpCost() const;
	// Server: pays for a jump; false when there is not the breath.
	bool PayJump();
	// How much more a weapon kicks in these arms (Wow::Wounds::KickFactor), as AimFactor is known.
	double KickFactor() const;

	virtual void BeginPlay() override;
	virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* ThisTickFunction) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Whether the needs run (Life mode); off in the arena matches. The game mode sets it.
	UPROPERTY(EditDefaultsOnly, Replicated, Category = "Wow")
	bool bNeedsEnabled = false;
	void SetNeedsEnabled(bool bOn) { bNeedsEnabled = bOn; }

	// Server: a character's attributes, skills and progress, keeping this body's health, needs and
	// supplies (a record that arrived mid-life).
	void ApplyProgress(const Wow::Character& From);
	// Server: today's takes, carried from the last body (Life mode: dying does not reset the palms).
	void SetDaily(const Wow::Life::Daily& D, const TArray<FName>& Today, int32 Day);
	const TArray<FName>& GetTakenToday() const { return TakenToday; }
	int32 GetTakenDay() const { return TakenDay; }

	// Server: the sheet itself (Life mode's world changes it: a fire, a well, a palm); Changed() after.
	Wow::Character& GetSheet() { return Sheet; }
	const Wow::Character& GetSheet() const { return Sheet; }
	// Server: what this character already took today (palms, rations).
	Wow::Life::Daily& GetDaily() { return Taken; }
	// Server: `Source` was taken today (the owner's prompts hide it until tomorrow).
	void NoteTaken(FName Source);
	// The in-game day and hour now (the server's clock, the same on every machine).
	int32 GameDay() const;
	double GameHour() const;

	// Server: lies down to sleep (a tent): `Plan` from Wow::Life::PlanSleep. Damage wakes it.
	void StartSleep(const Wow::Life::SleepPlan& Plan);
	bool IsSleeping() const { return bSleeping; }
	// Server: the supplies are waiting for the backend's items (nothing eaten, cooked or gathered
	// meanwhile: the read would overwrite it).
	void SetSuppliesLocked(bool bLocked) { bSuppliesLocked = bLocked; }
	bool AreSuppliesLocked() const { return bSuppliesLocked; }
	// The in-game clock in hours since the calendar began (day x 24 + hour).
	double ClockHours() const { return GameDay() * 24.0 + GameHour(); }
	// Server: the character's job (a parcel carried); JobChanged() after changing it.
	Wow::Jobs::Run& GetJob() { return Job; }
	// Server: a job carried over from the last body (a logout); its parcel goes on the load.
	void SetJob(const Wow::Jobs::Run& Run);
	void JobChanged();
	// Where the parcel goes (none: no job), its deadline (clock hours) and today's done count, as
	// the owner knows them (for the HUD and the job points' prompts).
	FName GetJobTo() const { return JobTo; }
	float GetJobDeadline() const { return JobDeadline; }
	int32 JobsDoneOn(int32 Day) const { return Day == JobDay ? JobsDone : 0; }
	// Server: the mission from a conversation (Living World), as its owner's HUD shows it: its kind
	// ("" none), the job point to head for (none: no place), how many of how many, the deadline.
	void SetLiving(const FString& Kind, FName Target, int32 Got, int32 Need, float Deadline, int32 Step, int32 Steps)
	{
		LivingKind = Kind;
		LivingTarget = Target;
		LivingGot = Got;
		LivingNeed = Need;
		LivingDeadline = Deadline;
		LivingStep = Step;
		LivingSteps = Steps;
	}
	// Which step of how many (0 ..; 0 steps: none).
	int32 GetLivingStep() const { return LivingStep; }
	int32 GetLivingSteps() const { return LivingSteps; }
	const FString& GetLivingKind() const { return LivingKind; }
	FName GetLivingTarget() const { return LivingTarget; }
	int32 GetLivingGot() const { return LivingGot; }
	int32 GetLivingNeed() const { return LivingNeed; }
	float GetLivingDeadline() const { return LivingDeadline; }
	// The caravan it escorts, for its HUD: how far (0..1, < 0: none), its health, whether it waits.
	void SetEscort(float InProgress, float InHealth, bool bInWaiting)
	{
		EscortProgress = InProgress;
		EscortHealth = InHealth;
		bEscortWaiting = bInWaiting;
	}
	float GetEscortProgress() const { return EscortProgress; }
	float GetEscortHealth() const { return EscortHealth; }
	bool IsEscortWaiting() const { return bEscortWaiting; }
	// Server: a strike's (or a jump's) cost (stamina, a little fatigue); false when there is not
	// the stamina.
	bool SpendStrike(double Stamina, double Fatigue);
	// Server: something that trains a skill happened (an activity of Balance::Activities: "jump",
	// "strike"; sprinting and marching are counted here as the body moves). The skills grow by the
	// rules at once and the game mode records it (a player's body only).
	void Train(const FString& Activity, double Intensity = 1.0);
	// Server: a shot of this body's landed on an enemy or on game (marksmanship; at most one a
	// volley, and one in AimedHitEvery seconds).
	void TrainAimedHit();
	// The character's money as last read from the backend (-1: not known). Server: SetMoney.
	int64 GetMoney() const { return Money; }
	void SetMoney(int64 InMoney) { Money = InMoney; }
	// Server: tells the owner about a job (`Out`'s toast, with its place and numbers).
	void ToastJob(const Wow::Jobs::Outcome& Out) const;

	// Whether the body is in deep water (the movement's swimming), as last ticked.
	bool IsSwimming() const { return bSwimming; }

	// The character sheet (the owner's copy).
	const FWowProgress& GetProgress() const { return Progress; }
	// Server: a bullet's hit of `Damage` (what got through the armour) landed in `Zone` (after
	// ApplyDamage, the body alive): the bleeding it opens, the limb it hurts (Wow::Wounds); `By`
	// is credited if the body bleeds out.
	void Wound(Wow::Wounds::Zone Zone, double Damage, AController* By = nullptr, FName With = NAME_None);
	// Server: the body landed at `ImpactSpeed` m/s down (Wow::Wounds::Fall).
	void Fell(double ImpactSpeed);
	// Server: a bandage (stops the bleeding) or a first-aid kit (stops it, mends the limbs) used.
	void Treated(bool bKit);
	// Server: what the guns, rounds, throwables and kits weigh now (Loadout::WeightKg); the armour
	// worn is added here. Counted in the carry load.
	void SetWeaponsKg(double Kg) { WeaponsKg = FMath::IsFinite(Kg) ? FMath::Max(0.0, Kg) : 0.0; }
	// Whether the server's sheet is set yet.
	bool HasSheet() const { return bHasSheet; }
	// How high this body jumps (Wow::Vitals::JumpFactor: Agility), on the server's sheet or the
	// owner's copy of it, so the owner predicts the same jump.
	double JumpFactor() const;
	// How steadily this body holds a gun (Wow::Vitals::AimFactor): the server's sheet, or on the
	// owner's machine its copy of it (the same numbers, so its predicted shots match the server's).
	double AimFactor() const;
	// The owner asks: one free point into attribute `Attribute` (Wow::Attr's index; the server
	// decides, by the rules: a point to spend, at most AttributeCap).
	UFUNCTION(Server, Reliable)
	void ServerSpendPoint(uint8 Attribute);

	// The owner asks: eat the best food carried / drink from the flask (the server decides).
	UFUNCTION(Server, Reliable)
	void ServerEatBest();
	UFUNCTION(Server, Reliable)
	void ServerDrinkFlask();

	// What the owner carries (for the HUD and the prompts).
	const TArray<FWowSupply>& GetSupplies() const { return Supplies; }
	float GetFlaskMl() const { return FlaskMl; }
	bool TookToday(FName Source) const { return TakenToday.Contains(Source); }
	// The owner's sheet as far as this machine knows it (supplies and needs), for prompts.
	Wow::Character KnownSheet() const;

protected:
	UPROPERTY(Replicated)
	float Health = 100.f;

	UPROPERTY(Replicated)
	float MaxHealth = 100.f;

	UPROPERTY(Replicated)
	float Vest = 0.f;

	UPROPERTY(Replicated)
	float Helmet = 0.f;

	UPROPERTY(Replicated)
	bool bInjured = false;

	UPROPERTY(Replicated)
	float Stamina = 100.f;

	UPROPERTY(Replicated)
	float MaxStamina = 100.f;

	// Run right out of breath (the arena's matches: Movement::FightBreath).
	UPROPERTY(Replicated)
	bool bWinded = false;

	UPROPERTY(Replicated)
	float Hunger = 100.f;

	UPROPERTY(Replicated)
	float Thirst = 100.f;

	UPROPERTY(Replicated)
	float Fatigue = 0.f;

	UPROPERTY(Replicated)
	float FlaskMl = 0.f;

	UPROPERTY(Replicated)
	TArray<FWowSupply> Supplies;

	// The once-a-day sources taken on the current day.
	UPROPERTY(Replicated)
	TArray<FName> TakenToday;

	// Lying asleep in a tent (everyone sees it: the body is there to be found).
	UPROPERTY(Replicated)
	bool bSleeping = false;

	UPROPERTY(Replicated)
	bool bSwimming = false;

	UPROPERTY(Replicated)
	int64 Money = -1;

	UPROPERTY(Replicated)
	FWowProgress Progress;

	UPROPERTY(Replicated)
	float EscortProgress = -1.f;

	UPROPERTY(Replicated)
	float EscortHealth = 0.f;

	UPROPERTY(Replicated)
	bool bEscortWaiting = false;

	UPROPERTY(Replicated)
	FName JobTo;

	UPROPERTY(Replicated)
	FString LivingKind;
	UPROPERTY(Replicated)
	FName LivingTarget;
	UPROPERTY(Replicated)
	int32 LivingGot = 0;
	UPROPERTY(Replicated)
	int32 LivingNeed = 0;
	UPROPERTY(Replicated)
	float LivingDeadline = 0.f;
	UPROPERTY(Replicated)
	int32 LivingStep = 0;
	UPROPERTY(Replicated)
	int32 LivingSteps = 0;

	UPROPERTY(Replicated)
	float JobDeadline = 0.f;

	UPROPERTY(Replicated)
	int32 JobsDone = 0;

	UPROPERTY(Replicated)
	int32 JobDay = -1;

private:
	const Wow::Balance& Rules() const;
	void Publish();
	Wow::Character Sheet;
	Wow::Vitals Body;
	Wow::Movement::FightBreath Breath;
	Wow::Armour Armour;
	// Knocked down (AWowCharacter::IsKnocked): who did it, credited if the body bleeds out there.
	Wow::Downed::State Down;
	TWeakObjectPtr<AController> KnockedBy;
	FName KnockedWith;
	void StepDown(float DeltaTime);
	bool IsHelped() const;
	void TellDeath(AController* Instigator, FName With, bool bHead) const;
	bool bHasSheet = false;
	Wow::Life::Daily Taken;
	int32 TakenDay = -1;
	bool bSuppliesDirty = true;
	double SleepLeft = 0.0;
	double SleepHours = 0.0;
	double SleptHours = 0.0;
	bool bSuppliesLocked = false;
	Wow::Jobs::Run Job;
	double DrownWarnAt = -100.0;
	Wow::Training::Meters Meters;
	double AimedHitAt = -100.0;
	double SpentAt = -100.0;
	double LastDamageThrough = 0.0;
	TOptional<FVector> HurtFrom;
	double CombatAt = -1.0e9;
	// Who opened the wounds last and when: a bleed-out is theirs (within WoundCredit seconds).
	TWeakObjectPtr<AController> WoundedBy;
	FName WoundedWith;
	double WoundedAt = -1000.0;
	static constexpr double WoundCredit = 180.0;
	double WeaponsKg = 0.0;
	// The world day the body's age was last brought up to.
	int32 AgedDay = -1;
	static constexpr double AimedHitEvery = 0.5;
	double LastAsked = -1.0;
	// A request from the owner at most every this many seconds.
	static constexpr double AskEvery = 0.4;
	bool MayAsk();
	void Toast(const FString& Key, FName Item = NAME_None, int32 Number = 0) const;
};
