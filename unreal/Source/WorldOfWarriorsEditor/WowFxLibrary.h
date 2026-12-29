// What Tools/import_fx.py needs of the engine that Python cannot reach.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowFxLibrary.generated.h"

class UStaticMesh;

UCLASS()
class UWowFxLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// A mesh that is drawn as its material says: its coordinates kept as they are written (they are
	// numbers the material reads), nothing solid, no distance field.
	UFUNCTION(BlueprintCallable, Category = "Wow|Fx")
	static void KeepWhole(UStaticMesh* Mesh);
};
