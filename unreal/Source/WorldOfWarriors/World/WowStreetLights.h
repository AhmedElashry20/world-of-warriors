// A city's lamps by night: the street lamps' heads and the lanterns by the houses' doors, where the
// map has them (Tools/import_city.py puts one of these in the level). A few real lights stand at the
// ones nearest the eye and move on as it does, so a district of thousands costs what a street does.
// Nothing by day, nor on a dedicated server (the rules know the night by the clock, not by this). The lanterns in the
// open houses' rooms are lit day and night: there is no window in them, only the door.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"

#include "WowStreetLights.generated.h"

class ULocalLightComponent;

UCLASS()
class WORLDOFWARRIORS_API AWowStreetLights : public AActor
{
	GENERATED_BODY()

public:
	AWowStreetLights();
	virtual void BeginPlay() override;
	virtual void Tick(float DeltaTime) override;

	// The street lamps' heads, and the lanterns' glass (the light a little out from the wall).
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Lamps;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Lanterns;

	// The rooms' lanterns, a little under their glass.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Rooms;

	// Of the street lamps, the share that has been changed for cold white ones (0 to 1, Tools/city_looks.py).
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	float Cold = 0.f;

	// A district of today (Tools/modern): its lamps are all new, warm white, the low ones by the paths far weaker than those
	// over the carriageways, and it needs no lamps on its houses' walls.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	bool bModern = false;

private:
	// One kind of lamp: where they are, and the lights that stand at the nearest of them.
	struct FKind
	{
		const TArray<FVector>* Places = nullptr;
		TArray<ULocalLightComponent*> Pool;
		TArray<int32> At;          // which place each light of the pool stands at (INDEX_NONE: none)
		double Reach = 0.0;        // seen this far (cm), fading over the last third
		double Fade = 0.0;         // ... or as far as the pool goes, where there are more in reach
	};
	// Lamps on arms from the houses' walls wherever a street would be dark: the maps have a lamp every so often on
	// their widest roads only. Each machine finds the same ones, from the same walls.
	void FillDarkStreets();
	void Pick(FKind& Kind, const FVector& Eye);
	// Whether any of a room's light is seen from `Eye`: he is in it, or its door stands open.
	bool Shows(int32 Room, const FVector& Eye);
	void Shine(FKind& Kind, const FVector& Eye, float Candela, float Night);

	FKind Kinds[3];               // the street's, the doors', the rooms'
	TArray<FVector> AllLamps;     // the map's and those on the walls
	TArray<int32> RoomDoors;      // each room's own door (INDEX_NONE: none near it)
	double PickLeft = 0.0;
	bool bShown = false;

	UPROPERTY(Transient)
	TArray<ULocalLightComponent*> Made;   // (the pools', kept from being collected)
};
