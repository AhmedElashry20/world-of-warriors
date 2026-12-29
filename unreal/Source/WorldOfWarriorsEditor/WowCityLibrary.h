// Brings a district written by Tools/godot/export_city_raw.gd into the open level: its meshes as Nanite
// static meshes, its props as instances, the collision the game was tuned on. Called from Python
// (Tools/import_city.py), which makes the materials and the light.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowCityLibrary.generated.h"

class UMaterialInterface;
class UStaticMesh;

UCLASS()
class UWowCityLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// `Folder`: the export (city.json, city.bin). `Package`: where the meshes go, e.g. /Game/Cities/riyadh.
	// `Materials`: one for each of city.json's (null: that material's surfaces are left out).
	// Only what lies within `Radius` metres of (`X`, `Z`) in the map's own metres is brought in; a material
	// in `Everywhere` is brought in whole, and one in `Beyond` only outside the radius (the plain stand-ins
	// of the buildings that are not brought in). Returns a line saying what was made; empty when it failed.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static FString ImportCity(const FString& Folder, const FString& Package, const TArray<UMaterialInterface*>& Materials,
		const TArray<int32>& Everywhere, const TArray<int32>& Beyond, float X, float Z, float Radius);

	// Makes the open level answer traces and paths now, in the middle of a script: nothing ticks while one
	// runs, so what it placed is in neither the physics scene nor the navigation mesh yet. Returns the
	// number of the mesh's tiles that hold ground to walk on.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static int32 Settle();

	// Where `Mesh`'s instances stand in the open level; with `bTake` they are taken out of it.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static TArray<FTransform> InstancesOf(UStaticMesh* Mesh, bool bTake);

	// What stops soldiers and bullets at `Mesh`: its own faces (`bSolid`), or nothing. An import wraps
	// each mesh in a hull of its own, which round a ring of mountains takes in the whole city.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static void SetSolid(UStaticMesh* Mesh, bool bSolid);

	// Sets `Mesh` down at each place, as one actor's instances. `CullMetres`: not drawn past it (0: always).
	// `bSolid`: stops soldiers and bullets.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static void Scatter(UStaticMesh* Mesh, const TArray<FTransform>& At, const FString& Label, const FString& Folder, float CullMetres, bool bSolid);

	// Shapes a script wrote, as city.json and city.bin hold a district's (UWowLookLibrary::MakeMeshes).
	static TArray<UStaticMesh*> MeshesFrom(const FString& File, const FString& Package, const TArray<UMaterialInterface*>& Materials, bool bKeepThin);
};
