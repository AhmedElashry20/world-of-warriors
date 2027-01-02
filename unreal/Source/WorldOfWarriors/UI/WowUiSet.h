// What the interface is drawn and heard with: the pictures and icons by name, the two weights of the
// game's Arabic typeface with a fallback for signs, the buttons' sounds, the menu's music, and the
// sound classes the volumes work on. Filled by Tools/import_ui.py from the repository's own art
// (docs/ASSETS.md) and what Tools/draw_ui.py draws. With no set the interface still works, plainer:
// the engine's font and flat boxes.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Engine/DeveloperSettings.h"

#include "WowUiSet.generated.h"

class UFontFace;
class USoundBase;
class USoundClass;
class USoundMix;
class UTexture2D;

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowUiSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	// By file name: "btn_crouch", "ui_play", "gun_ar_01", "mode_tdm" (icon), "art_mode_team", "map_riyadh" ...
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, UTexture2D*> Pictures;

	// The places' maps from above ("map_riyadh") and the menus' large pictures ("art_mode_tdm"): big, so only
	// what is asked for is read (PictureNamed), and what the menus showed is let go in a match (LetGoOfArt).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, TSoftObjectPtr<UTexture2D>> Maps;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UFontFace* Regular = nullptr;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UFontFace* Bold = nullptr;
	// For the arrows and signs the typeface lacks.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UFontFace* Signs = nullptr;

	// click, confirm, back, toggle.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, USoundBase*> Sounds;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TArray<USoundBase*> Music;

	// Effects, Ambience, Music, Voice, Interface, under Master; and the mix the player's volumes are set on.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, USoundClass*> Classes;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	USoundMix* Mix = nullptr;

	// Each small map's half side in metres, about the rules' origin ("Riyadh" by the level's name, its
	// picture "map_riyadh").
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, float> MapHalf;

	// The set the project names (loaded once), null without one.
	static const UWowUiSet* Get();
	// A picture by its name, a map read when it is first asked for; null when there is none.
	UTexture2D* PictureNamed(FName Name) const;
	void LetGoOfArt() const;
	static bool IsArt(FName Name) { return Name.ToString().StartsWith(TEXT("art_")); }
	bool Has(FName Name) const { return Pictures.Contains(Name) || Maps.Contains(Name); }

private:
	// The maps read so far, kept (a brush does not hold its texture).
	UPROPERTY(Transient)
	mutable TArray<TObjectPtr<UTexture2D>> Read;
};

UCLASS(Config = Game, DefaultConfig, meta = (DisplayName = "World of Warriors Interface"))
class WORLDOFWARRIORS_API UWowUiSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	UPROPERTY(Config, EditAnywhere, Category = "Wow")
	TSoftObjectPtr<UWowUiSet> UiSet;
};
