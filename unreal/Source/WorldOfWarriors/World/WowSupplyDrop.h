// The supply drop of a combat operation (the rules are Wow::Supply): a crate under a cargo parachute, let
// go high over the circle to come, and signal smoke on it. Everyone sees it come down; no map shows it.
// The server puts it over open ground, opens it and lays out what is in it; the way it hangs, swings,
// lands and smokes is worked out from one time on every machine. Shapes and smoke by Tools/import_modes.py;
// without them the things are simply there.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowSupply.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowSupplyDrop.generated.h"

class UMaterialInstanceDynamic;
class UStaticMeshComponent;

UCLASS(NotBlueprintable)
class WORLDOFWARRIORS_API AWowSupplyDrop : public AActor
{
	GENERATED_BODY()

public:
	AWowSupplyDrop();

	// Server: let go now, to land on `Ground`; `Wind` in m/s (Unreal's X and Y). `Ago`: that long since (pictures).
	void Begin(const FVector& Ground, const FVector2D& Wind, double Ago = 0.0);

	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Seconds since it was let go.
	double Since() const;
	bool HasLanded() const { return bLetGo && Since() >= Wow::Supply::Down(); }

private:
	void Dress();
	void Draw(double T);
	void Open();

	UPROPERTY(Replicated)
	FVector Mark = FVector::ZeroVector;

	UPROPERTY(Replicated)
	FVector2D Blow = FVector2D::ZeroVector;

	// By the server's clock.
	UPROPERTY(Replicated)
	double From = 0.0;

	UPROPERTY(Replicated)
	bool bLetGo = false;

	UPROPERTY()
	TObjectPtr<UStaticMeshComponent> Crate;

	UPROPERTY(Transient)
	TObjectPtr<UStaticMeshComponent> Cloth;

	UPROPERTY(Transient)
	TObjectPtr<UStaticMeshComponent> Fallen;

	UPROPERTY(Transient)
	TObjectPtr<UStaticMeshComponent> Smoke;

	UPROPERTY(Transient)
	TObjectPtr<UMaterialInstanceDynamic> SmokeLook;

	bool bDressed = false;
	bool bDown = false;
	bool bOpened = false;
	float Yaw = 0.f;
	float Lies = 0.f;     // which way its cloth lies once it is down
};

// Server: watches the circle and has one let go when the rules say so.
UCLASS()
class WORLDOFWARRIORS_API UWowSupplySubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

	// Somewhere under the open sky within `Reach` cm of `Middle` that a man can walk to; false: nowhere.
	bool FindMark(const FVector2D& Middle, double Reach, FVector& Out) const;
	AWowSupplyDrop* LetGo(const FVector& Mark, double Ago = 0.0);

private:
	Wow::Supply::Calls Calls;
	int32 Round = 0;
	bool bClosed = false;
	TArray<TWeakObjectPtr<AWowSupplyDrop>> Dropped;
};
