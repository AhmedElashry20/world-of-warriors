// What moves and glows in a city's streets, on a player's machine only (Tools/import_streets.py puts one
// in each level): the bulbs over the stalls, some of them flickering, each a real light where the eye is
// near; radios playing in front of the shops; a car passing now and then on the roads round the ground.
// The rules know nothing of it: nothing here can be stood on, shot or counted on.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"

#include "WowStreetLife.generated.h"

class UAudioComponent;
class UInstancedStaticMeshComponent;
class UMaterialInterface;
class UPointLightComponent;
class USoundBase;
class UStaticMesh;

// A road cars pass along: its middle line from end to end (Unreal cm, on the ground).
USTRUCT(BlueprintType)
struct FWowStreetRoad
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Line;
};

// A kind of car: its parts (body, glass, sign), all with their middle on the ground, looking along -X as every shape of the streets' kit does.
USTRUCT(BlueprintType)
struct FWowStreetCar
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<UStaticMesh*> Parts;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FLinearColor> Paints;
};

UCLASS()
class WORLDOFWARRIORS_API AWowStreetLife : public AActor
{
	GENERATED_BODY()

public:
	AWowStreetLife();
	virtual void BeginPlay() override;
	virtual void Tick(float DeltaTime) override;

	// The bulbs over the stalls and tables, and each one's colour (alpha: how much it flickers, 0 .. 1).
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Bulbs;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FLinearColor> BulbLooks;

	// Radios standing in front of shops and by tables; the tunes they play.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Radios;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<USoundBase*> Tunes;

	// Where something cooks and where water runs, for the sounds of the street.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Fires;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Fountains;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FWowStreetRoad> Roads;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FWowStreetCar> Cars;

private:
	void PickBulbs(const FVector& Eye);
	void Shine(const FVector& Eye, float Night, double Now);
	void PickRadio(const FVector& Eye);
	void Drive(float DeltaTime, const FVector& Eye);

	UPROPERTY(Transient)
	TArray<UPointLightComponent*> Lights;
	TArray<int32> LightAt;          // which bulb each light stands at (INDEX_NONE: none)

	UPROPERTY(Transient)
	UAudioComponent* Radio = nullptr;
	int32 RadioAt = INDEX_NONE;

	struct FCarNow
	{
		int32 Kind = INDEX_NONE;     // INDEX_NONE: not on the road, waiting
		int32 Slot = 0;              // its place in its kind's instances
		int32 Road = 0;
		bool bBack = false;          // from the road's end to its start
		double Along = 0.0;          // cm
		double Speed = 0.0;          // cm/s
		double Wait = 0.0;           // s
	};
	TArray<FCarNow> Traffic;
	struct FKindNow
	{
		TArray<UInstancedStaticMeshComponent*> Parts;
	};
	TArray<FKindNow> Kinds;
	TArray<TArray<double>> RoadRuns;   // each road's length from its start to each of its points

	UPROPERTY(Transient)
	TArray<UInstancedStaticMeshComponent*> Bodies;   // (the kinds' parts, kept from being collected)

	double PickLeft = 0.0;
	bool bShown = false;
	FRandomStream Dice{20261229};
};
