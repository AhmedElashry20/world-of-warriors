// Brings in what Tools/kit/kit.cpp makes (dressings, loot): each .kit file as a static mesh, its colour,
// shade, roughness, metal and weave in the vertices, for the material Tools/import_kit.py builds.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowKitLibrary.generated.h"

class UMaterialInterface;
class UStaticMesh;

UCLASS()
class UWowKitLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// `File` as the mesh `Package`/`Name`, made anew if it is there. `bNanite`: drawn by it (not what a
	// material cuts away as it goes, as a bandage being wound). Null when the file cannot be read.
	UFUNCTION(BlueprintCallable, Category = "Wow|Kit")
	static UStaticMesh* MakeMesh(const FString& File, const FString& Package, const FString& Name, UMaterialInterface* Material, bool bNanite);
};
