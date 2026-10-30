// The body (CLAUDE.md section 4), decided on the server: health, stamina, fatigue, hunger, thirst,
// injury, armour. The rules' Wow::Character, Wow::Vitals and Wow::Armour hold the state; this
// component steps them, takes damage, and replicates what the HUD shows (health and armour to
// everyone, the rest to the owner only).
#pragma once

#include "CoreMinimal.h"
#include "Components/ActorComponent.h"
#include "Rules/WowCombat.h"
#include "Rules/WowRules.h"

#include "WowVitalsComponent.generated.h"

class AController;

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
	bool ApplyDamage(float Amount, bool bHead, bool bFromWeapon, AController* Instigator, FName With);
	// Server: a bandage or a kit finished: health up to `To` (never down).
	void HealTo(float To);
	// Server: armour put on (condition 0..100).
	void SetArmour(float InVest, float InHelmet);
	// Server: the rules' armour (picking a vest up changes it); Changed() after.
	Wow::Armour& GetArmour() { return Armour; }
	void Changed() { Publish(); }
	// The movement factor from agility, age, fatigue and injury (the server's).
	float SpeedFactor() const;

	virtual void BeginPlay() override;
	virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* ThisTickFunction) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// In-game seconds per real second (the calendar: one real minute is one in-game hour).
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	float GameSecondsPerRealSecond = 60.f;

	// Whether the needs run (Life mode); off in the arena matches.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	bool bNeedsEnabled = false;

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

	UPROPERTY(Replicated)
	float Hunger = 100.f;

	UPROPERTY(Replicated)
	float Thirst = 100.f;

	UPROPERTY(Replicated)
	float Fatigue = 0.f;

private:
	const Wow::Balance& Rules() const;
	void Publish();
	Wow::Character Sheet;
	Wow::Vitals Body;
	Wow::Armour Armour;
	bool bHasSheet = false;
};
