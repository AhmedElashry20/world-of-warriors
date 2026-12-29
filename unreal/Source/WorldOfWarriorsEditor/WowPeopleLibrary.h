// Brings in what Tools/people sewed (unreal/Import/People/people.bin): each piece as a static mesh with its
// four levels of detail, the bones each corner hangs on written in its spare texture coordinates, and the
// clips as one picture of numbers. Called from Tools/import_people.py, which makes the materials.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowPeopleLibrary.generated.h"

class UMaterialInterface;
class UStaticMesh;
class UTexture2D;

UCLASS()
class UWowPeopleLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// The clips' picture, as `Package`/T_PeopleMotion. Null when the file cannot be read.
	UFUNCTION(BlueprintCallable, Category = "Wow|People")
	static UTexture2D* ImportMotion(const FString& File, const FString& Package);

	// The pieces, as `Package`/Pieces/SM_..., and the set the game draws from, `Package`/WowPeopleSet.
	// `Materials`: by what a face is drawn with and whose photographs: "head_08m", "hair_08m", "body_08m",
	// "cloth", "thing". Returns a line saying what was made; empty when it failed.
	UFUNCTION(BlueprintCallable, Category = "Wow|People")
	static FString ImportPieces(const FString& File, const FString& Package, const TMap<FName, UMaterialInterface*>& Materials);

	// One pigeon, 34 cm long, standing with its wings open (the test bed's scenes/maps/flock_view.gd): its
	// material folds, beats and flies it. First texture coordinates: the part (0 body, 1/4 head, 1/2 feet,
	// 3/4 wing) and how far out along the wing or forward on the neck; second: the shade and the side.
	UFUNCTION(BlueprintCallable, Category = "Wow|People")
	static UStaticMesh* MakePigeon(const FString& Package, UMaterialInterface* Material);
};
