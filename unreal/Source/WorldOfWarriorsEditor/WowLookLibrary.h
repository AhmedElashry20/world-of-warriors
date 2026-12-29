// What the look of a district needs from C++ and Python cannot do quickly: its plan drawn as a picture
// (how far every spot is from a wall, where feet and wheels go), and shapes made by a script brought in
// as Nanite meshes. Called from Tools/import_look.py.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowLookLibrary.generated.h"

class UMaterialInterface;
class UStaticMesh;
class UTexture2D;

UCLASS()
class UWowLookLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// The district's plan as a picture, `Half` metres each way from (`X`, `Z`), in the map's metres:
	//   red    how far from the nearest wall: 0.5 at it, 1 eight metres out in the street, 0 eight metres in
	//   green  how far from the middle of the nearest street, 0 to 1 at its edge
	//   blue   how much walked and driven on: 1 a main road's, 0 where no street goes
	//   alpha  how much is built close about: 1 a deep lane, 0 an open square
	// `Plan`: data/maps/<city>.json. Null when it failed.
	UFUNCTION(BlueprintCallable, Category = "Wow|Look")
	static UTexture2D* DrawPlan(const FString& Plan, const FString& Package, const FString& Name, float X, float Z, float Half, int32 Side);

	// Shapes from a file a script wrote (<File>.json says what is in <File>.bin, as city.json does): each
	// a Nanite mesh in `Package`, dressed with `Materials`. Returns them in the file's order.
	UFUNCTION(BlueprintCallable, Category = "Wow|Look")
	static TArray<UStaticMesh*> MakeMeshes(const FString& File, const FString& Package, const TArray<UMaterialInterface*>& Materials, bool bKeepThin);

	// `Mesh` set down at each place, with four numbers of its own each (`Numbers`: four a place).
	// Neither stops anything nor counts for paths. `CullMetres`: not drawn past it (0: always).
	UFUNCTION(BlueprintCallable, Category = "Wow|Look")
	static void Strew(UStaticMesh* Mesh, const TArray<FTransform>& At, const TArray<float>& Numbers, const FString& Label, const FString& Folder, float CullMetres, bool bShadow);
};
