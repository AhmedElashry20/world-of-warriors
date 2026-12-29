// Where on a map there is something to get behind: places on the ground beside walls, corners, cars and
// sandbags, each with the directions it hides a man from, crouched and standing (Wow::Squad::Spot). Made
// once for a level by Tools/import_modes.py and kept in it; on a map without one the server works it out
// when the first match needs it. The bots move and hold by it, and the fallen come back beside it.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowSquad.h"

#include "WowCoverMap.generated.h"

UCLASS()
class WORLDOFWARRIORS_API AWowCoverMap : public AActor
{
	GENERATED_BODY()

public:
	AWowCoverMap();

	// This world's; worked out now when it has none and `bMake` (the server).
	static AWowCoverMap* In(UWorld* World, bool bMake = true);

	// Unreal cm, on the ground.
	UPROPERTY()
	TArray<FVector> At;

	UPROPERTY()
	TArray<uint16> Low;

	UPROPERTY()
	TArray<uint16> High;

	// What the briefing calls the ground fought over: the district and its city, by their real names.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FString PlaceAr;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FString PlaceEn;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FString CityAr;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FString CityEn;

	// Works the map out: round every street point of the play area and every place held. The level must
	// answer traces and have its navigation mesh. Returns how many places it found.
	UFUNCTION(BlueprintCallable, Category = "Wow")
	int32 Build();

	void Near(const FVector& Where, double Within, TArray<int32>& Out) const;
	Wow::Squad::Spot SpotOf(int32 I) const;
	// The best against somebody in the direction of `Threat`, within `Within` cm of `Where`; -1: none.
	int32 BestNear(const FVector& Where, double Within, const FVector& Threat, const TArray<FVector>& NotNear, double Room) const;

private:
	void Index() const;
	static constexpr double Cell = 800.0;
	static constexpr double Apart = 130.0;   // cm between two places
	static constexpr double RayFar = 1500.0;
	static constexpr double Lean = 110.0;    // within this something counts as to get behind
	mutable TMultiMap<FIntPoint, int32> Grid;
	mutable int32 Indexed = -1;
};
