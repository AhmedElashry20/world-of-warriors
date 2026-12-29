// The closing circle as it is seen (the combat operation): a tall thin veil of blue light, bright where
// it meets the ground and the houses, and a dashed line of light where the next circle will be. Only
// drawn: where the circle is and whom it hurts the server decides (AWowGameState's Zone fields).
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowZone.generated.h"

class UMaterialInstanceDynamic;
class UStaticMeshComponent;

UCLASS(NotBlueprintable, Transient)
class AWowZoneView : public AActor
{
	GENERATED_BODY()

public:
	AWowZoneView();
	virtual void Tick(float DeltaSeconds) override;

private:
	void Put(UStaticMeshComponent* Wall, UMaterialInstanceDynamic* Look, const FVector2D& Centre, double Radius, double High) const;

	UPROPERTY()
	UStaticMeshComponent* Now = nullptr;
	UPROPERTY()
	UStaticMeshComponent* Next = nullptr;
	UPROPERTY()
	UMaterialInstanceDynamic* NowLook = nullptr;
	UPROPERTY()
	UMaterialInstanceDynamic* NextLook = nullptr;

	// The ground it stands on, and where it is drawn (the server tells it a few times a second).
	double Ground = 0.0;
	bool bGround = false;
	FVector2D Centre = FVector2D::ZeroVector;
	double Radius = 0.0;
};

// Puts the view into any world that has a circle.
UCLASS()
class UWowZoneSubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

private:
	UPROPERTY()
	AWowZoneView* View = nullptr;
};
