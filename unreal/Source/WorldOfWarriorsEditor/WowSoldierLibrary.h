// What the soldier's import needs beyond Python: the body he falls with. Called from
// Tools/import_soldier_limbs.py.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowSoldierLibrary.generated.h"

class UPhysicsAsset;
class USkeletalMesh;

UCLASS()
class UWowSoldierLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// Fills `Asset` with a man's limbs, their weights and how far each joint goes, for the Character
	// Creator skeleton of `Mesh` in its rest pose (the arms out to the sides, looking along -Y).
	// False: a bone is missing.
	UFUNCTION(BlueprintCallable, Category = "Wow|Soldier")
	static bool MakeLimbs(UPhysicsAsset* Asset, USkeletalMesh* Mesh);
};
