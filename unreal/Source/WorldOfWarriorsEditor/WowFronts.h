// The fronts of a district's houses as Tools/kit/build.py laid them out (Import/Cities/<name>/kit): the holes
// cut in its walls and what they are finished with, and the kit's pieces, courses and their places.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowFronts.generated.h"

class UMaterialInterface;

// A surface's corners and triangles, as city.bin keeps them (the rules' axes, metres).
struct FWowCorners
{
	TArray<FVector3f> V, N;
	TArray<FVector2f> Uv, Uv2;
	TArray<FColor> C;
	TArray<int32> I;
};

// The district's walls, cut where the pieces stand. Used while the walls are read (WowCityLibrary.cpp ImportCity).
class FWowFronts
{
public:
	// False: no fronts were laid out for this district; it keeps its old ones.
	bool Load(const FString& Folder);

	// Takes the holes out of `Wall` (whose corners are measured from `Origin`) and hands back what is left of it
	// by material: its own, `Own`, and those of the finishes that lie on it (ashlar, brick ...).
	TMap<int32, FWowCorners> Cut(const FWowCorners& Wall, const FVector3f& Origin, int32 Own) const;

	// Walls the kit adds: the narrow gaps between houses, closed. [the material, the corners]
	TArray<TPair<int32, FWowCorners>> Walls;

private:
	struct FRect
	{
		float U0, U1, Y0, Y1;
	};
	struct FEdge
	{
		FVector2f A, Along;
		float Length;
		TArray<FRect> Holes;
		TArray<TPair<FRect, int32>> Finish;   // [where, its material]
	};
	int32 EdgeAt(const FVector2f& P, const FVector2f& Out) const;

	static constexpr float Cell = 8.f;
	TArray<FEdge> Edges;
	TMap<FIntPoint, TArray<int32>> In;
};

UCLASS()
class UWowFrontsLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// Makes the kit's pieces that stand in `Folder`'s district (Nanite static meshes in `Package`) and sets them
	// down in the open level as instances, one component for a piece, a wall's material and a square of the
	// city, with the courses round the houses; those of an earlier run are taken out first.
	// `Walls`: for each of the district's materials, the one a piece's own plaster gets there. `Solid`, `Glass`:
	// the pieces' other two. Returns a line saying what was made; empty when it failed.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static FString Build(const FString& Folder, const FString& Package, const TArray<UMaterialInterface*>& Walls, UMaterialInterface* Solid, UMaterialInterface* Glass);

	// Pictures of one size and kind, laid on each other: one texture for all the surfaces the kit knows.
	UFUNCTION(BlueprintCallable, Category = "Wow|City")
	static UTexture2DArray* Stack(const TArray<UTexture2D*>& Pictures, const FString& Package, const FString& Name);
};
