// The player's own settings, kept in GameUserSettings.ini beside the engine's (resolution, window,
// frame limit, the graphics levels): the picture, the volumes, the keys, the look of the crosshair and
// the HUD, the language, and what he chose in the lobby (mode, map, hour, weapon). Every one takes
// effect when it is set; Save writes them. Nothing here changes what the server decides.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameUserSettings.h"
#include "InputCoreTypes.h"

#include "WowUserSettings.generated.h"

UENUM()
enum class EWowCrosshair : uint8
{
	Cross,
	CrossDot,
	Circle,
	Dot,
	Corners,
	Count UMETA(Hidden),
};

UENUM()
enum class EWowColourSight : uint8
{
	Normal,
	Deuteranopia,
	Protanopia,
	Tritanopia,
	Count UMETA(Hidden),
};

DECLARE_MULTICAST_DELEGATE(FWowSettingsChanged);

UCLASS(config = GameUserSettings, configdonotcheckdefaults)
class WORLDOFWARRIORS_API UWowUserSettings : public UGameUserSettings
{
	GENERATED_BODY()

public:
	// The player's settings (the class's defaults where there is no game user settings object: a
	// commandlet, a dedicated server).
	static const UWowUserSettings& Get();
	static UWowUserSettings* Mutable();

	// ---- The picture ----
	static constexpr float FovMin = 70.f;
	static constexpr float FovMax = 110.f;
	static constexpr float FovDefault = 90.f;
	UPROPERTY(config)
	float Fov = FovDefault;
	// 1: the display's own gamma.
	UPROPERTY(config)
	float Brightness = 1.f;
	UPROPERTY(config)
	bool bMotionBlur = false;
	// How crisp the picture is drawn (0..1), and a film's grain over it.
	UPROPERTY(config)
	float Sharpness = 0.5f;
	UPROPERTY(config)
	bool bFilmGrain = false;
	// Light standing in the street's dust.
	UPROPERTY(config)
	bool bSunbeams = true;
	// The levels were chosen for this machine by measuring it (UI/WowFitting.h); 0: not yet.
	UPROPERTY(config)
	int32 Fitted = 0;
	UPROPERTY(config)
	bool bHdr = false;
	UPROPERTY(config)
	bool bShowFps = false;

	// ---- The sound ---- (0..1)
	UPROPERTY(config)
	float MasterVolume = 0.8f;
	UPROPERTY(config)
	float EffectsVolume = 1.f;
	UPROPERTY(config)
	float MusicVolume = 0.6f;
	UPROPERTY(config)
	float VoiceVolume = 1.f;
	UPROPERTY(config)
	float AmbienceVolume = 0.8f;

	// ---- The controls ----
	// Mouse: 1 is the game's own 0.25 degree a count (Godot's mouse_sensitivity). Aimed and scoped ones
	// multiply it, after the zoom's own narrowing (the hand covers the same screen at any zoom).
	UPROPERTY(config)
	float Sensitivity = 1.f;
	UPROPERTY(config)
	float AimSensitivity = 1.f;
	UPROPERTY(config)
	float ScopeSensitivity = 1.f;
	// The right stick at its end: radians a second (Godot's stick_sensitivity).
	UPROPERTY(config)
	float StickSensitivity = 2.6f;
	UPROPERTY(config)
	bool bInvertY = false;
	// Tapped on and off instead of held.
	UPROPERTY(config)
	bool bToggleAim = false;
	UPROPERTY(config)
	bool bToggleCrouch = false;
	UPROPERTY(config)
	bool bToggleLean = false;
	UPROPERTY(config)
	bool bToggleSprint = false;
	// The keys that are not the default ones: "Action:DefaultKey" to the key now ("None": no key).
	UPROPERTY(config)
	TMap<FString, FString> KeyChanges;

	// ---- The game ----
	// "ar" or "en"; empty: Arabic, the game's own language.
	UPROPERTY(config)
	FString Language;
	UPROPERTY(config)
	EWowCrosshair Crosshair = EWowCrosshair::Cross;
	UPROPERTY(config)
	int32 CrosshairColour = 0;
	UPROPERTY(config)
	float CrosshairSize = 1.f;
	UPROPERTY(config)
	bool bHitMarker = true;
	UPROPERTY(config)
	bool bBlood = true;
	// 0 (none) .. 1: how much the view shakes (read by whoever shakes it).
	UPROPERTY(config)
	float CameraShake = 1.f;
	UPROPERTY(config)
	EWowColourSight ColourSight = EWowColourSight::Normal;
	UPROPERTY(config)
	float ColourStrength = 1.f;
	UPROPERTY(config)
	bool bSubtitles = true;
	UPROPERTY(config)
	float HudScale = 1.f;
	UPROPERTY(config)
	bool bMinimapTurns = true;

	// ---- The lobby ----
	UPROPERTY(config)
	FString PlayerName;
	UPROPERTY(config)
	FName Primary = FName("rifle");
	// The soldier's face and cloth (0: the first there is): for the look to read.
	UPROPERTY(config)
	int32 SoldierFace = 0;
	UPROPERTY(config)
	int32 SoldierCloth = 0;
	// Their names (string keys), filled by the look when it has more than one of them; the soldier's page
	// offers a choice only then, and OnChanged tells the look that another was taken.
	static TArray<FString>& Faces();
	static TArray<FString>& Cloths();
	UPROPERTY(config)
	FName LastMode = FName("tdm");
	UPROPERTY(config)
	FName LastMap = FName("Riyadh");
	UPROPERTY(config)
	FName LastTime = FName("sunset");
	UPROPERTY(config)
	FName LastMission;
	UPROPERTY(config)
	int32 LastSquad = 4;
	UPROPERTY(config)
	int32 LastBots = 2;  // 0 easy, 1 normal, 2 hard: as strong as the player

	// Something changed (the HUD and the keys look again).
	FWowSettingsChanged OnChanged;
	// Takes hold of everything below the engine's own part: the brightness, the blur, HDR, the language,
	// colours, blood. The volumes are the interface subsystem's (they need a world).
	void ApplyGame();
	void Changed(bool bSave = true);

	// The language the game speaks now ("ar" or "en").
	FString LanguageNow() const;

	virtual void SetToDefaults() override;
	virtual void ApplyNonResolutionSettings() override;


	static FLinearColor CrosshairTint(int32 Index);
	static constexpr int32 CrosshairTints = 6;
	// The colours of friend and foe, for the player's eyes.
	static FLinearColor Friend();
	static FLinearColor Foe();
	static FLinearColor Mate();
};
