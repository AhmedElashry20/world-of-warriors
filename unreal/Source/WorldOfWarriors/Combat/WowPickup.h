// One thing lying on the ground (the rules' Wow::Loot::Item): a gun with its rounds, an ammo box,
// a vest or helmet with its condition, meds, grenades. The server decides who takes it
// (UWowLootSubsystem); everyone sees it through replication: its model lying there (the guns from the
// look set, the rest from the operation's set), in a ring of soft light. With no sets nothing is
// drawn, and it is picked up the same.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowLoot.h"

#include "WowPickup.generated.h"

class AWowCharacter;
class UStaticMesh;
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

	// A vest, a helmet or a backpack: its level, 1 (weakest) to 3 (strongest). The Blueprint child
	// picks the mesh by kind and level.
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

	// What it is called ("Assault rifle", "armour vest (Lv. 2)").
	FText Label() const;
	// What to tell a soldier standing by something to take (empty: nothing in reach).
	static FText PromptFor(const AWowCharacter* Soldier);

	// The look changes with the kind (a Blueprint child may add to it).
	UFUNCTION(BlueprintImplementableEvent, Category = "Wow")
	void OnItemChanged();

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

protected:
	virtual void BeginPlay() override;
	// Puts its model there.
	void Show();
	UStaticMesh* Model(bool& bGun) const;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	UStaticMeshComponent* Body = nullptr;
	// The ring of light round it on the ground.
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	UStaticMeshComponent* Ring = nullptr;

	UPROPERTY(ReplicatedUsing = OnRep_Item)
	FWowLootItem Item;

	UFUNCTION()
	void OnRep_Item();

private:
	void ShowModel();
};
