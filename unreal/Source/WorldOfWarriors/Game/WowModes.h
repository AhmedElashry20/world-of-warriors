// The match modes beyond the team match (the rules in WowMatch / WowLoot):
//   AWowCombatOpGameMode: PUBG's combat operation: everyone drops from a plane (free fall, then
//     a parachute), starts with a pistol, loots the houses; a shrinking circle hurts outside, no
//     coming back, the last team standing wins.
//   AWowDominationGameMode: Call of Duty's Domination: three flags, held flags earn the points.
//   AWowLifeGameMode: Life mode's world: hunger, thirst and fatigue on, campfires, wells, palms;
//     a death evacuates the body to base (a start tagged "Base"), costs 20% of the money (through
//     the backend, once per death), and keeps the gear.
//   AWowHardpointGameMode: Call of Duty's Hardpoint: one zone that moves every minute; a team
//     alone in it earns a point a second.
#pragma once

#include "CoreMinimal.h"
#include "Game/WowGameMode.h"
#include "Rules/WowMatch.h"
#include "Templates/UniquePtr.h"

#include "WowModes.generated.h"

class AWowCharacter;

UCLASS()
class WORLDOFWARRIORS_API AWowCombatOpGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowCombatOpGameMode();

	// The fighting area on the ground (Unreal X/Y, cm): the first circle holds all of it.
	UPROPERTY(EditAnywhere, Category = "Wow")
	FBox2D FightArea = FBox2D(FVector2D(-18000.0, -18000.0), FVector2D(18000.0, 18000.0));

	// Actors with this tag are where the loot lies at the start of a round.
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName LootSpotTag = FName(TEXT("LootSpot"));

	// The long guns found in the houses (weapon rows; none: every long gun in the table).
	UPROPERTY(EditAnywhere, Category = "Wow")
	TArray<FName> LootGuns;

	// Start each round in the plane over the area (off: on the ground at the player starts).
	UPROPERTY(EditAnywhere, Category = "Wow")
	bool bDropFromPlane = true;

	virtual void OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With) override;

protected:
	virtual bool CanRespawn(AController* /*C*/) const override { return false; }
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;

private:
	TUniquePtr<Wow::ShrinkingZone> Zone;
	// Everyone aboard; `GroundZ`: the area's ground height (cm).
	void StartPlane(double GroundZ);
	// Bots jump at their own point; anyone still aboard at the far edge is put out.
	void TickPlane();
	// Each bot's share of the plane's path where it jumps.
	TMap<TWeakObjectPtr<AWowCharacter>, double> BotJump;
};

UCLASS()
class WORLDOFWARRIORS_API AWowDominationGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowDominationGameMode();

	UPROPERTY(EditAnywhere, Category = "Wow")
	FBox2D FightArea = FBox2D(FVector2D(-9000.0, -6000.0), FVector2D(9000.0, 6000.0));

protected:
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;
	virtual bool BotGoal(const AController* Bot, FVector& Out) const override;

private:
	TUniquePtr<Wow::Domination> Flags;
	double FloorZ = 0.0;
};

UCLASS()
class WORLDOFWARRIORS_API AWowHardpointGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowHardpointGameMode();

	UPROPERTY(EditAnywhere, Category = "Wow")
	FBox2D FightArea = FBox2D(FVector2D(-9000.0, -6000.0), FVector2D(9000.0, 6000.0));

protected:
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;
	virtual bool BotGoal(const AController* Bot, FVector& Out) const override;

private:
	TUniquePtr<Wow::Hardpoint> Zone;
	double FloorZ = 0.0;
};

UCLASS()
class WORLDOFWARRIORS_API AWowLifeGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowLifeGameMode();

	virtual void InitGameState() override;
	virtual void SetPlayerDefaults(APawn* PlayerPawn) override;
	virtual void OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With) override;
	virtual AActor* ChoosePlayerStart_Implementation(AController* Player) override;
	virtual void Logout(AController* Exiting) override;
	// Anyone can hurt anyone (no teams in the world), once play is on.
	virtual bool CanDamage(AController* Shooter, AController* Victim) const override;

	// Where the evacuated come back.
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName BaseTag = FName(TEXT("Base"));

protected:
	virtual void ApplyRecordMidPlay(APawn* Body) override;
	virtual void TickPlay(float DeltaSeconds) override;

private:
	// What a character keeps between bodies (a death, a reconnect): its gear and today's takes,
	// and what of its supplies the backend has been told (the next changes are sent from there).
	struct FKeep
	{
		bool bBody = false;          // a body's gear is stored (not only what was written)
		TMap<FString, int32> Supplies;
		double FlaskMl = 0.0;
		float Vest = 0.f;
		float Helmet = 0.f;
		TOptional<Wow::Loadout::Kit> Kit;
		Wow::Life::Daily Daily;
		TArray<FName> TakenToday;
		int32 TakenDay = -1;
		TOptional<std::map<std::string, int>> Written;
	};
	TMap<FString, FKeep> Kept;
	double SyncLeft = 0.0;
	static constexpr double SyncEvery = 2.0;
	// The character's key: its backend id, else the player's net id, else its name.
	static FString KeyOf(const AController* C);
	void Store(const AController* C);
	// The body's supplies as the backend has them (from its record), the baseline of later changes.
	void TakeRecordSupplies(AWowCharacter* Body);
	// Sends what changed in `C`'s supplies since last written.
	void SyncSupplies(const AController* C);
};
