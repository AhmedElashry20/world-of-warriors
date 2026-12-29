// Brings a district written by Tools/godot/export_city_raw.gd into the open level: its meshes as Nanite
// static meshes, its props as instances, the collision the game was tuned on. Called from Python
// (Tools/import_city.py), which makes the materials and the light.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowCityLibrary.generated.h"

class UMaterialInterface;

UCLASS()
class UWowCityLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// `Folder`: the export (city.json, city.bin). `Package`: where the meshes go, e.g. /Game/Cities/riyadh.
	// `Materials`: one for each of city.json's (null: that material's surfaces are left out).
	// Only what lies within `Radius` metres of (`X`, `Z`) in the map's own metres is brought in; a material
	// in `Everywhere` is brought in whole. Returns a line saying what was made; empty when it failed.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static FString ImportCity(const FString& Folder, const FString& Package, const TArray<UMaterialInterface*>& Materials,
		const TArray<int32>& Everywhere, float X, float Z, float Radius);

	// Makes the open level answer traces and paths now, in the middle of a script: nothing ticks while one
	// runs, so what it placed is in neither the physics scene nor the navigation mesh yet. Returns the
	// number of the mesh's tiles that hold ground to walk on.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static int32 Settle();
};
