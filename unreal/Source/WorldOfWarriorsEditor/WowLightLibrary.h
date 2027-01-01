// Lays what the bounced light goes by in a district (World/WowLightPlates.h): plain plates, unseen, just before each wall, roof
// and floor. Called from Python (Tools/lay_light.py).
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"
#include "WowLightLibrary.generated.h"

class UMaterialInterface;
class UStaticMesh;

UCLASS()
class UWowLightLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// The plate: a cube a metre wide, with a distance field and a card for each side.
	UFUNCTION(BlueprintCallable, Category = "Wow|Light")
	static UStaticMesh* MakePlate(const FString& Package, UMaterialInterface* Look);

	// Lays `Plate` over whatever of the open level's meshes is flat and made of one of `Of`, and keeps where beside the map
	// (UWowLightPlates; the map itself stays as it is). `Walls`, `Tops`: the light each of `Of` sends back from its walls and
	// from what of it looks up. Within `Half` of `Middle` everything from `Least` square metres, and beyond only what is ten
	// times that. `Uneven`: which of `Of` are ground on hills, and get a plate every few metres. What was laid, in words.
	UFUNCTION(BlueprintCallable, Category = "Wow|Light")
	static FString LayPlates(UStaticMesh* Plate, const TArray<UMaterialInterface*>& Of, const TArray<FLinearColor>& Walls, const TArray<FLinearColor>& Tops,
		const TArray<bool>& Uneven, FVector Middle, FVector Half, double Least);
};
