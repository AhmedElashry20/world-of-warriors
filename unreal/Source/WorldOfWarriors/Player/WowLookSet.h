// What a soldier is drawn with: the body, the player's own arms, the weapons, and every clip by its
// name ("rifle_walk_f", "pistol_reload" ...). Filled by Tools/import_soldier.py from the licensed
// models and motion under assets/ (docs/ASSETS.md); with no set, or a missing clip, nothing is drawn.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Engine/DeveloperSettings.h"

#include "WowLookSet.generated.h"

class UAnimSequence;
class UMaterialInterface;
class UPhysicsAsset;
class USkeletalMesh;
class UStaticMesh;
class UWowMotionSet;

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowLookSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	USkeletalMesh* Body = nullptr;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	USkeletalMesh* Arms = nullptr;

	// The body's clips, and the arms' (hip, aim, sprint, reload), each by "<hold>_<clip>".
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UAnimSequence*> BodyClips;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UAnimSequence*> ArmsClips;
	// The speed (m/s) at which a gait's feet stay on the ground.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, float> Paces;

	// The weapons by hold (rifle, marksman, shotgun, pistol), and the magazines that come off them.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UStaticMesh*> Guns;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UStaticMesh*> Mags;

	// Where a weapon sits off the body's "weapon" bone (cm; the arms' bone is its own place).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, FVector> BodyShifts;

	// The ring and dot seen in a weapon's sight when aimed: a square metre's plane, its material
	// (parameter "Seen", 0 to 1), and by hold where its middle is on the weapon (cm) and its width (W).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UStaticMesh* RingMesh = nullptr;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UMaterialInterface* RingMaterial = nullptr;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, FVector4> Rings;

	// What is seen through a scope, over the whole screen (the weapon itself is out of sight then).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UMaterialInterface* ScopeMaterial = nullptr;

	// The second team's cloth, by the body's material slot (the first team's is on the mesh).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UMaterialInterface*> SecondTeam;
};

// Which look set the game draws with (Project Settings > Game > World of Warriors Look).
UCLASS(Config = Game, DefaultConfig, meta = (DisplayName = "World of Warriors Look"))
class WORLDOFWARRIORS_API UWowLookSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UWowLookSet> LookSet;
	// The weapons and the player's own arms (Player/WowGunSet.h).
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<class UWowGunSet> GunSet;

	// The body's motion, made on each machine by Tools/import_epic.py; where there is none, the look
	// set's own clips are played.
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UWowMotionSet> MotionSet;

	// What the body falls with when he dies (Tools/import_soldier_limbs.py); none: the mesh's own.
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UPhysicsAsset> Limbs;
};
