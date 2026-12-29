// Every weapon there is a model of, by its key (Wow::Arms::KeyOf: "carbine", "ak47" ...), with what
// comes off it and what else the hands take up (grenades, a bandage ...), and the player's own arms.
// Filled by Tools/import_weapons.py from the models under assets/ (docs/ASSETS.md); with no set the
// player sees no arms and the others keep the look set's four weapons.
// Each whole weapon (SM_Gun_<key>) carries the sockets grip_r, grip_l (the hands' own places on it),
// muzzle, eject and sight.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"

#include "WowGunSet.generated.h"

class UMaterialInterface;
class USkeletalMesh;
class UStaticMesh;

USTRUCT(BlueprintType)
struct FWowGunLook
{
	GENERATED_BODY()

	// All of it in one, as others carry it and as it lies on the ground; and its magazine alone.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UStaticMesh* Whole = nullptr;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UStaticMesh* Mag = nullptr;
	// What moves on it, each a piece of its own in the player's hands (body, bolt, trigger, mag ...).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UStaticMesh*> Parts;
	// Its sight is a glass with a lit ring.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	bool bRing = false;
};

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowGunSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	// The player's own arms, and the ring seen in an aimed sight (a metre's plane; parameter "Seen").
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	USkeletalMesh* Arms = nullptr;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UStaticMesh* RingMesh = nullptr;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UMaterialInterface* RingMaterial = nullptr;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, FWowGunLook> Guns;

	// Where everything is on them and how a hand closes on each (Tools/weapon_facts.json, made by
	// Tools/solve_grips.py; read by Wow::Arms::Book).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	FString Facts;
};
