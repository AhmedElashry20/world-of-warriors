// What a combat operation is drawn with: the transport and its hold, the strip it leaves from, the
// parachute, the clouds, the closing circle's wall, the things lying about, and the body's poses in
// the air. Filled by Tools/import_plane.py from what Tools/make_plane.py and make_gear.py write; with
// no set, or a missing piece, the operation is played the same and that piece is not drawn.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Engine/DeveloperSettings.h"

#include "WowOpSet.generated.h"

class UAnimSequence;
class UMaterialInterface;
class UStaticMesh;

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowOpSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UStaticMesh*> Meshes;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UMaterialInterface*> Materials;
	// plane_sit, plane_stand, fall_free, fall_dive, chute_hang ... on the soldier's own skeleton.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UAnimSequence*> Clips;

	UStaticMesh* Mesh(const TCHAR* Name) const;
	UMaterialInterface* Material(const TCHAR* Name) const;
	UAnimSequence* Clip(const TCHAR* Name) const;

	// The project's set (null: none made on this machine).
	static UWowOpSet* Get();
};

// Which set the combat operation is drawn with (Project Settings > Game > World of Warriors Operation).
UCLASS(Config = Game, DefaultConfig, meta = (DisplayName = "World of Warriors Operation"))
class WORLDOFWARRIORS_API UWowOpSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UWowOpSet> OpSet;
};
