// What wounds are dressed with and what lies about to be taken: the models Tools/kit makes, by name
// ("roll", "injector_cap", "loot_vest_2" ...), and the sounds of handling them. Filled by
// Tools/import_kit.py; with no set, or a missing thing, nothing of it is drawn or heard.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Engine/DeveloperSettings.h"

#include "WowKitSet.generated.h"

class UMaterialInterface;
class USoundBase;
class UStaticMesh;

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowKitSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UStaticMesh*> Things;

	// By the names Wow::Medic::Cues uses.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, USoundBase*> Sounds;

	// Where a turning piece turns, on the bone its thing hangs from: its X is what it turns about.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, FTransform> Pivots;

	// Laid over a gun that is near enough to take: the light along its edges.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UMaterialInterface* Sheen = nullptr;

	UStaticMesh* Thing(const FName& Name) const
	{
		UStaticMesh* const* M = Things.Find(Name);
		return M ? *M : nullptr;
	}
};

// Which set the game draws with (Project Settings > Game > World of Warriors Kit).
UCLASS(Config = Game, DefaultConfig, meta = (DisplayName = "World of Warriors Kit"))
class WORLDOFWARRIORS_API UWowKitSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UWowKitSet> KitSet;

	// The set, loaded; null without one.
	static UWowKitSet* Load() { return GetDefault<UWowKitSettings>()->KitSet.LoadSynchronous(); }
};
