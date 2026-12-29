// The things on the ground in a match and who takes them (the server; the rules' Wow::Loot):
// walking over what is worth it picks it up, USE takes the nearest thing (and swaps a gun into a
// full slot), a fallen soldier leaves what was carried, and a round starts with the houses filled.
#pragma once

#include "CoreMinimal.h"
#include "Combat/WowPickup.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowLootSubsystem.generated.h"

class AWowCharacter;

UCLASS()
class WORLDOFWARRIORS_API UWowLootSubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	// What a dropped thing is in the world (a Blueprint child with the meshes; none: the C++ class).
	UPROPERTY()
	TSubclassOf<AWowPickup> PickupClass;

	// Server: a thing on the ground at `Where`.
	AWowPickup* Spawn(const FWowLootItem& Item, const FVector& Where, AActor* LeftBy = nullptr);
	// Server: `Soldier` takes the nearest thing in reach (bUse) or whatever is worth it underfoot.
	// (`Only`: that one, or nothing.)
	bool PickUp(AWowCharacter* Soldier, bool bUse, const AWowPickup* Only = nullptr);
	// Server: a fallen soldier leaves what was carried round where they fell.
	void DropAll(AWowCharacter* Soldier);
	// Server: fills up to Wow::Loot::LootMax of `Spots` with loot, the same for the same seed.
	void FillSpots(const TArray<FVector>& Spots, uint64 Seed, const TArray<FName>& Guns, AWowCharacter* CatalogFrom);
	// Server: everything on the ground goes (a new round).
	void Clear();

	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

private:
	TArray<TWeakObjectPtr<AWowPickup>> Items;
};
