// One thing lying on the ground (the rules' Wow::Loot::Item): a gun with its rounds, an ammo box,
// a vest or helmet with its condition, meds, grenades. The server decides who takes it
// (UWowLootSubsystem); everyone sees it through replication. The look per kind is set on a
// Blueprint child (meshes are art; none is needed for the rules to work); a gun and what is thrown or
// taken for the health have the weapons' set's own (Player/WowGunSet.h).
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

	// The look changes with the kind (a Blueprint child sets the mesh).
	UFUNCTION(BlueprintImplementableEvent, Category = "Wow")
	void OnItemChanged();

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

protected:
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	UStaticMeshComponent* Body = nullptr;

	UPROPERTY(ReplicatedUsing = OnRep_Item)
	FWowLootItem Item;

	UFUNCTION()
	void OnRep_Item();

private:
	void ShowModel();
};
