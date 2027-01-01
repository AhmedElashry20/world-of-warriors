// Brings a district written by Tools/godot/export_city_raw.gd into the open level: its meshes as Nanite
// static meshes, its props as instances, the collision the game was tuned on. Called from Python
// (Tools/import_city.py), which makes the materials and the light.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowCityLibrary.generated.h"

class UMaterialInterface;
class UStaticMesh;

class AWowDoors;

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

	// The unseen boxes of the level that are `Size` large (cm), wherever they stand and however they are turned: a
	// house's door leaves. bTake: and takes them out of what stops a body.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static TArray<FTransform> BoxesOf(FVector Size, bool bTake);

	// Takes every door leaf (a box of `Leaf`: thick, wide, high) out of the city's walls, with whatever is drawn within
	// it, and hangs them all on `Doors`. How many of each it found.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static FString HangDoors(AWowDoors* Doors, FVector Leaf, double OpenYaw, bool bOpenAtFirst);

	// The ways through the doorways laid for whoever walks there by himself (Settle draws the ground anew with them).
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static void LinkDoorways(AWowDoors* Doors);

	// Cuts the doorways out of the shop glass drawn across them (whatever is of one of `Glass` or made from it), `Wide` by
	// `High` cm from the hinge's foot, and saves the meshes it changed. How many triangles gave way.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static int32 CutDoorways(AWowDoors* Doors, const TArray<UMaterialInterface*>& Glass, double Wide, double High);

	// Cuts openings in the level's walls (what is made of one of `Walls`) and saves the meshes it changed. A hole: its foot's
	// middle, X through the wall, Y along it; its scale how far to either side of the wall it reaches, how wide and how high
	// it is (cm). How many triangles gave way.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static int32 CutWalls(const TArray<UMaterialInterface*>& Walls, const TArray<FTransform>& Holes);

	// What the bounced light knows of each mesh that stands in the open level (its distance field): "path,material,triangles,
	// bricks,whether it is asked,x,y", a line a mesh. No bricks: light goes through it as if it were not there.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static TArray<FString> FieldsOf();

	// Takes the pieces that lie wholly within the boxes of `Where` (each one's scale: its size in cm) out of the level's
	// meshes, of what is made of `Of`, and saves the meshes it changed. How many triangles went.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static int32 TakePieces(UMaterialInterface* Of, const TArray<FTransform>& Where);

	// How far the corners of the level's meshes that are made of `Of` were lifted, over a flat export (a district on hills):
	// for each of `Corners` (its place on the flat), the lowest corner straight over or under it, less its own height; cm.
	// 1e9 where there is none.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static TArray<float> LiftsOf(UMaterialInterface* Of, const TArray<FVector>& Corners);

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
