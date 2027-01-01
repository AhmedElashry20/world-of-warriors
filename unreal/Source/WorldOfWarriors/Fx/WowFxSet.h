// What the game draws its effects with, all of it made by Tools/make_fx.py and Tools/import_fx.py.
// What each look is told (a card's numbers, a mark's colour) is in Fx/WowFxCards.h and
// Fx/WowFxSubsystem.h; what it does with them, in Shaders/WowFx.ush. By name:
//   Looks    Struck, Puff, Wisp (lit smoke), Blast, Flash, Streak, Glow, Bits, Splash, Gush, Fire: the cards;
//            Hole, Blood, BloodCloth, Scorch: the marks; Case; Cloud: the smoke grenade's;
//            Rain; Haboob: the dust wall; View: what a hurt man sees
//   Shapes   CaseRifle, CasePistol, CaseShotgun, Rain, Ball, Box
//   Sounds   thunder_1 .. 3 (near to far), sandstorm, drips, rain
//   Muzzles  where each weapon's barrel ends, in the weapon's own frame (by the hold's name)
//   Weather  a material parameter collection the cities' materials read: Wet, Rain, Dust (0 .. 1)
// A missing one draws nothing (the game runs without them).
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Engine/DeveloperSettings.h"

#include "WowFxSet.generated.h"

class UMaterialInterface;
class UMaterialParameterCollection;
class USoundBase;
class UStaticMesh;

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowFxSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UMaterialInterface*> Looks;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UStaticMesh*> Shapes;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, USoundBase*> Sounds;

	// Centimetres.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, FVector> Muzzles;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UMaterialParameterCollection* Weather = nullptr;

	UMaterialInterface* Look(FName Name) const { return Looks.FindRef(Name); }
	UStaticMesh* Shape(FName Name) const { return Shapes.FindRef(Name); }
	USoundBase* Sound(FName Name) const { return Sounds.FindRef(Name); }
};

// Which effect set the game draws with (Project Settings > Game > World of Warriors Effects).
UCLASS(Config = Game, DefaultConfig, meta = (DisplayName = "World of Warriors Effects"))
class WORLDOFWARRIORS_API UWowFxSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UWowFxSet> FxSet;

	// What the cities' materials are told (scalar "Night", 0 to 1: their windows' lamps).
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UMaterialParameterCollection> City;
};
