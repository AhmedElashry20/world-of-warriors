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

// Where a caravan is on its route as clients draw it: how far along, how fast, as of when (the
// server's clock). Sent when its pace changes or drifts, not every tick; between, each client moves
// it along the route itself (no stutter of plain replicated movement).
USTRUCT()
struct FWowCaravanTrack
{
	GENERATED_BODY()

	// (The route in the level: a placed actor, referred to across the network.)
	UPROPERTY()
	TObjectPtr<AWowCaravanRoute> Route;

	UPROPERTY()
	float Along = 0.f;   // metres

	UPROPERTY()
	float Speed = 0.f;   // m/s

	UPROPERTY()
	double At = 0.0;     // server time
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
	// Server: where it is along `Route` now (metres): moves it there and tells the clients when its
	// pace changed or their reckoning would be off.
	void Track(AWowCaravanRoute* Route, double Along);
	// Server: it stands where it is (an escort over).
	void Halt();
	virtual void Tick(float DeltaSeconds) override;
	void SetState(float InHealth, float InMaxHealth, float InProgress);

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float Health = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float MaxHealth = 0.f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	float Progress = 0.f;

private:
	UPROPERTY(Replicated)
	FWowCaravanTrack Path;

	double LastAlong = -1.0;
	double LastAt = 0.0;
	double Pace = 0.0;
};
