// One thing lying on the ground (the rules' Wow::Loot::Item): a gun with its rounds, an ammo box,
// a vest or helmet with its condition, meds, grenades. The server decides who takes it
// (UWowLootSubsystem); everyone sees it through replication. It lies as such a thing lies: a gun on its
// side or leant on a wall, the rest on their feet, on the ground or the table they were left on. What
// it looks like is the kit set's (Combat/WowKitSet.h) and the weapons' own; none is needed for the rules.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowLoot.h"

#include "WowPickup.generated.h"

class UStaticMeshComponent;

USTRUCT(BlueprintType)
struct FWowLootItem
{
	GENERATED_BODY()

	// Wow::Loot::Kind.
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Kind = 0;

	// A gun: its weapon row.
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	FName Weapon;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Ammo = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Reserve = 0;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float Condition = 100.f;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Count = 1;

	// A vest, a helmet or a backpack: its level, 1 (weakest) to 3 (strongest). (Ammunition: which box
	// it is in, 1 to 4: drawn only.)
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Level = 2;
};

UCLASS()
class WORLDOFWARRIORS_API AWowPickup : public AActor
{
	GENERATED_BODY()

public:
	AWowPickup();

	UFUNCTION(BlueprintPure, Category = "Wow")
	const FWowLootItem& GetItem() const { return Item; }

	// Server.
	void SetItem(const FWowLootItem& In);
	// Server: who left it there may not take it straight back by walking over it.
	TWeakObjectPtr<AActor> LeftBy;

	// The look changes with the kind (a Blueprint child may set another).
	UFUNCTION(BlueprintImplementableEvent, Category = "Wow")
	void OnItemChanged();

	// What it is called, in the player's language: with its level or its number.
	UFUNCTION(BlueprintPure, Category = "Wow")
	FText Name() const;
	// Server: whether a gun leans on the wall it faces (else it lies).
	void Lean(bool bOn) { bLeans = bOn; }
	bool Leans() const { return bLeans; }
	// This machine: it is what the player would take now: a soft sheen on it.
	void SetNear(bool bOn);
	// How big it is lying (cm): half its length, half its width, its height; by its kind, on the server too.
	static FVector SizeOf(const FWowLootItem& Item);

	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

protected:
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	UStaticMeshComponent* Body = nullptr;

	UPROPERTY(Replicated)
	bool bLeans = false;

	UPROPERTY(ReplicatedUsing = OnRep_Item)
	FWowLootItem Item;

	UFUNCTION()
	void OnRep_Item();

private:
	void ShowModel();
};
