// Brings in what Tools/people sewed (unreal/Import/People/people.bin): each piece as a static mesh with its
// four levels of detail, the bones each corner hangs on written in its spare texture coordinates, and the
// clips as one picture of numbers. Called from Tools/import_people.py, which makes the materials.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowPeopleLibrary.generated.h"

class UMaterialInterface;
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
};
