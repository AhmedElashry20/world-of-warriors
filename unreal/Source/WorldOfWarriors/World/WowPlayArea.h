// Where a map is fought over: the ground the match may use, the landmark the sides meet round, the
// street points a soldier can stand on, and the places loot lies. Each map has one
// (Tools/import_city.py puts it in the level); the modes ask it instead of keeping numbers of their
// own, so a bigger city plays bigger. A map without one keeps the mode's own area.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowMath.h"

#include <vector>

#include "WowPlayArea.generated.h"

UCLASS()
class WORLDOFWARRIORS_API AWowPlayArea : public AActor
{
	GENERATED_BODY()

public:
	AWowPlayArea();

	// This world's (null: none).
	static const AWowPlayArea* In(const UWorld* World);

	// Half the ground's sides, round this actor (Unreal X/Y, cm).
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FVector2D Half = FVector2D(18000.0, 18000.0);

	// The landmark: where the flags stand and the first hardpoint is, and its name (string table key, or empty).
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FVector Landmark = FVector::ZeroVector;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FString LandmarkAr;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FString LandmarkEn;

	// Open street points, each one reached on foot from the starts.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Streets;

	// Where loot may lie: in the houses' rooms, on roofs, at street corners.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Loot;

	FBox2D Box() const;
	// The street point nearest `At` (Unreal X/Y, cm), or `At` where the map lists none.
	FVector2D OnStreet(const FVector2D& At) const;
	// The ground's height there (cm), as the street points tell it; `Else` where the map lists none.
	double GroundAt(const FVector2D& At, double Else) const;
	// The height the plane's is counted from: over a hill, higher (Wow::Ground).
	double GroundForPlane(const FBox2D& Area, double Else) const;
	// The middle of a side's starts ("Team0", "Team1"); the landmark where it has none.
	FVector2D StartsOf(int32 Team) const;

private:
	// The street points in the rules' axes, made when first asked for.
	const std::vector<Wow::Vec3>& Known() const;
	mutable std::vector<Wow::Vec3> KnownStreets;
};
