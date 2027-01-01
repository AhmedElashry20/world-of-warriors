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
	// Server: fills up to `Most` of `Spots` with loot, the same for the same seed.
	void FillSpots(const TArray<FVector>& Spots, uint64 Seed, const TArray<FName>& Guns, AWowCharacter* CatalogFrom, int32 Most = Wow::Loot::LootMax);
	// Server: the nearest long gun lying within `Reach` cm of `From` (null: none).
	const AWowPickup* NearestGun(const FVector& From, double Reach) const;
	// Server: the nearest thing within `Reach` cm worth `Soldier`'s while that `May` be gone for (`bGun`: a long gun and
	// nothing else). What lies on another floor counts as further off.
	const AWowPickup* Wanted(const AWowCharacter* Soldier, bool bGun, double Reach, TFunctionRef<bool(const AWowPickup&)> May) const;
	// Server: everything on the ground goes (a new round).
	void Clear();
	// What USE would take for this soldier: in reach, and of what is, the one he looks at. The server and
	// the player's own machine ask the same (null: nothing to take).
	AWowPickup* Before(const AWowCharacter* Soldier) const;
	// Everything that lies about on this machine tells of itself (AWowPickup).
	void Add(AWowPickup* P) { All.AddUnique(P); }
	void Remove(AWowPickup* P) { All.RemoveSwap(P); }
	const TArray<TWeakObjectPtr<AWowPickup>>& Lying() const { return All; }

	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

private:
	// Where a thing put down near `At` comes to lie: on the ground, on a table or a counter near by, by a
	// wall where there is one; how it is turned; whether a gun leans there.
	FTransform Settle(const FVector& At, const FWowLootItem& Item, bool bFind, bool& bLeans) const;
	void ShowNear();

	TArray<TWeakObjectPtr<AWowPickup>> Items;
	TArray<TWeakObjectPtr<AWowPickup>> All;
	TWeakObjectPtr<AWowPickup> Near;
	double NearAt = 0.0;
	bool bFilling = false;
};
