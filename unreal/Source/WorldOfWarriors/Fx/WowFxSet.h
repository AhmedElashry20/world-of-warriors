// What the game draws its effects with. Every effect is the rules' Wow::Fx numbers fed to a few
// assets (the parameters each one must take are in unreal/README.md, "Effects"):
//   Puff     a Niagara system: a burst of soft cards (impacts, dust, the blast's layers, flashes)
//   Tracer   a Niagara system: a beam from Tail to Head
//   Hole     a decal material: a bullet hole
//   Scorch   a decal material: a blast's mark on the ground
//   Rain     a Niagara system round the camera: falling streaks (Rate, Wind); it simulates in
//            world space (the component follows the eye each frame) and its streaks collide
//            with the depth buffer, so none fall under a roof
//   Weather  a material parameter collection the materials read: Wet, Rain, Dust (0 .. 1), so the
//            ground darkens and shines in the rain and dries after (README, "Effects")
// A missing one draws nothing (the game runs without them).
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Engine/DeveloperSettings.h"

#include "WowFxSet.generated.h"

class UMaterialInterface;
class UMaterialParameterCollection;
class UNiagaraSystem;

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowFxSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UNiagaraSystem* Puff = nullptr;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UNiagaraSystem* Tracer = nullptr;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UMaterialInterface* Hole = nullptr;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UMaterialInterface* Scorch = nullptr;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UNiagaraSystem* Rain = nullptr;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UMaterialParameterCollection* Weather = nullptr;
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
