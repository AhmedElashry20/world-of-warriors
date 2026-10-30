// Life mode's caravan escort in the level (the rules' Wow::Escort):
//   AWowCaravanRoute  the way a caravan goes: points (editable in the level) named by Route
//   AWowCaravan       the caravan itself, moved along its route by the server (its look is a
//                     Blueprint child's); its health and progress for its escort's HUD
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"

#include "WowCaravan.generated.h"

UCLASS()
class WORLDOFWARRIORS_API AWowCaravanRoute : public AActor
{
	GENERATED_BODY()

public:
	AWowCaravanRoute();

	// Its name in the escorts (Content/Data/Escorts.csv's Route).
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName Route;

	// The way, from the start (the actor's place) through these points (relative to it), at ground level.
	UPROPERTY(EditAnywhere, Category = "Wow", meta = (MakeEditWidget = true))
	TArray<FVector> Points;

	// Its length (m) and where along it (world, cm) `Metres` from the start; `Forward` the way it goes.
	double LengthMetres() const;
	FVector At(double Metres, FVector* Forward = nullptr) const;

	static AWowCaravanRoute* Find(UWorld* World, FName Name);

private:
	TArray<FVector> WorldPoints() const;
};

UCLASS()
class WORLDOFWARRIORS_API AWowCaravan : public AActor
{
	GENERATED_BODY()

public:
	AWowCaravan();

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Server: its place on the route and its state (shown to everyone; the HUD shows its escort).
	void Place(const FVector& Where, const FVector& Forward);
	void SetState(float InHealth, float InMaxHealth, float InProgress);

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float Health = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float MaxHealth = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float Progress = 0.f;
};
