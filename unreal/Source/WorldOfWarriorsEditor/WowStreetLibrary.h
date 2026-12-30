// The life of the streets (Tools/import_streets.py): the shapes that Tools/make_streets.py wrote made
// into meshes with their own simple collision, and set down in the open level as instances.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowStreetLibrary.generated.h"

class UMaterialInterface;
class UPhysicalMaterial;
class UStaticMesh;

UCLASS()
class UWowStreetLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// The shapes of `File` (<File>.json and <File>.bin, the rules' metres and axes) as static meshes under
	// `Package`. `Materials` and `Surfaces` by the names the shapes use. `Only`: these shapes (empty: all).
	// Returns a line saying what was made; empty when it failed.
	UFUNCTION(BlueprintCallable, Category = "Wow|Streets")
	static FString MakeMeshes(const FString& File, const FString& Package, const TMap<FString, UMaterialInterface*>& Materials,
		const TMap<FString, UPhysicalMaterial*>& Surfaces, const TArray<FString>& Only);

	// The pictures `Files`, all of one size, as one texture array `Asset`: surfaces (their fourth number too), or
	// normals. False when one is missing or of another size.
	UFUNCTION(BlueprintCallable, Category = "Wow|Streets")
	static bool MakeArray(const TArray<FString>& Files, const FString& Asset, bool bNormals);

	// Takes the city's own stopping boxes (import_city.py, "CitySolid") away round these places: the boxes whose
	// middle lies within `Reach` cm and that are no longer than `Longest` cm. Returns how many went.
	UFUNCTION(BlueprintCallable, Category = "Wow|Streets")
	static int32 TakeBoxes(const TArray<FVector>& At, float Reach, float Longest);

	// Takes the city's props (import_city.py, "CityProps") away round these places: X, Y, and how far round (cm).
	UFUNCTION(BlueprintCallable, Category = "Wow|Streets")
	static int32 TakeProps(const TArray<FVector>& Round);

	// How high above each place the first thing over it is (cm, looking down from `Up` above; under a roof or
	// in a wall it is far more than nothing).
	UFUNCTION(BlueprintCallable, Category = "Wow|Streets")
	static TArray<float> RoofsOver(const TArray<FVector>& At, float Up);

	// `Mesh` at each place, as one component of the actor `Label` (made where there is none). `Tints`: each
	// one's paint (as many as the places, or none). `Instead`: other materials for some of its slots.
	// `CullMetres`: not drawn past it (0: always). `bSolid`: stops soldiers, bullets and paths.
	// `bFine`: too small to matter to the bounced light and to far shadows.
	UFUNCTION(BlueprintCallable, Category = "Wow|Streets")
	static void Place(UStaticMesh* Mesh, const TArray<FTransform>& At, const TArray<FLinearColor>& Tints, const TMap<FString, UMaterialInterface*>& Instead,
		const FString& Label, const FString& Folder, float CullMetres, bool bSolid, bool bFine);

	// The height of what a boot would stand on at each place (Unreal cm; -1e9 where there is nothing within
	// `Down` under it), looking from `Up` above it.
	UFUNCTION(BlueprintCallable, Category = "Wow|Streets")
	static TArray<float> FloorsAt(const TArray<FVector>& At, float Up, float Down);

	// The level just loaded made ready for the three questions here: its meshes finished, its bodies in the
	// physics scene (a commandlet has no tick that would do it: every line went through the walls).
	UFUNCTION(BlueprintCallable, Category = "Wow|Streets")
	static void MakeReady();

	// How far the way is free from each of `From` to the `To` of the same number (0 .. 1).
	UFUNCTION(BlueprintCallable, Category = "Wow|Streets")
	static TArray<float> WaysClear(const TArray<FVector>& From, const TArray<FVector>& To);
};
