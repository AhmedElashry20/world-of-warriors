// The closing circle of the combat operation, as it is seen and heard: a storm. A wall of dust as high as
// a tower stands round the ground that is left, seen from anywhere over the roofs, boiling, driving sand
// before it; it comes on with the circle, roaring from the side it is nearest on; within it one sees no
// further than across a street. Its foot is the circle. Where that is and whom it hurts the server decides
// (AWowGameState's Zone fields, by the rules' numbers); this only draws and sounds, on a player's machine.
// Made by Tools/import_modes.py (Shaders/WowModes.ush); without that nothing is drawn.
#pragma once

#include "CoreMinimal.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowStormWall.generated.h"

class UAudioComponent;
class UMaterialInstanceDynamic;
class UStaticMeshComponent;

UCLASS()
class WORLDOFWARRIORS_API UWowStormSubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

	// Whether it stands in this world now.
	bool Stands() const { return Amount > 0.f; }
	// How far `At` is behind its face (cm; less than none: before it): what else blows, sounds or dims by it asks.
	double Behind(const FVector& At) const { return Stands() ? FVector2D::Distance(FVector2D(At), Centre) - Radius : -1.0e9; }

private:
	bool Make();

	UPROPERTY(Transient)
	TObjectPtr<AActor> Host;

	UPROPERTY(Transient)
	TObjectPtr<UStaticMeshComponent> Air;

	UPROPERTY(Transient)
	TObjectPtr<UMaterialInstanceDynamic> Look;
	TWeakObjectPtr<class UExponentialHeightFogComponent> Fog;

	UPROPERTY(Transient)
	TObjectPtr<UAudioComponent> Roar;

	bool bMissing = false;
	float Amount = 0.f;
	// (The server tells a few times a second: followed smoothly.)
	FVector2D Centre = FVector2D::ZeroVector;
	double Radius = 0.0;
	double First = 0.0;    // the round's first circle
	double Ground = 0.0;
	FVector Roll = FVector::ZeroVector;
};
