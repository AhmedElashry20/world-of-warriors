// The game's sounds by the names the rules use (Wow::Sound: "rifle_close", "footstep_boots_003",
// "crack_2", "explosion_far" ...). Filled by Tools/import_sounds.py in the editor from the licensed
// recordings under assets/audio/ (docs/ASSETS.md); a missing name plays nothing.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Engine/DeveloperSettings.h"

#include "WowSoundSet.generated.h"

class USoundAttenuation;
class USoundBase;

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowSoundSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, TObjectPtr<USoundBase>> Sounds;

	// Gunshots and blasts: heard far, muffled behind walls (occlusion on).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TObjectPtr<USoundAttenuation> LoudAttenuation;

	// Footsteps, cracks, impacts: heard near, muffled behind walls.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TObjectPtr<USoundAttenuation> NearAttenuation;

	USoundBase* Find(const FName& Key) const;
};

// Which sound set the game plays (Project Settings > Game > World of Warriors Audio).
UCLASS(Config = Game, DefaultConfig, meta = (DisplayName = "World of Warriors Audio"))
class WORLDOFWARRIORS_API UWowAudioSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UWowSoundSet> SoundSet;
};
