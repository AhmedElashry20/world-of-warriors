// What the player set for his hands on this machine: the buttons on the glass and where they stand, the
// gamepad's sticks and buttons, the aim's help, the vibration. Kept in GameUserSettings.ini; every one
// takes effect when it is set. And the aim help's numbers, which are the game's, not the player's
// (Config/DefaultGame.ini). Nothing here changes what the server decides.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DeveloperSettings.h"
#include "Rules/WowAimHelp.h"
#include "Rules/WowPad.h"
#include "Rules/WowTouch.h"

#include "WowHandSettings.generated.h"

UCLASS(config = Game, defaultconfig, meta = (DisplayName = "World of Warriors Aim Help"))
class WORLDOFWARRIORS_API UWowAimHelpSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	virtual FName GetCategoryName() const override { return FName("Game"); }
	Wow::AimHelp::Numbers Numbers() const;

	// (What each one is: Rules/WowAimHelp.h.)
	UPROPERTY(config, EditAnywhere, Category = "Aim help", meta = (Units = "m"))
	float BodyHalf = 0.9f;
	UPROPERTY(config, EditAnywhere, Category = "Aim help", meta = (Units = "deg"))
	float MinDegrees = 1.15f;
	UPROPERTY(config, EditAnywhere, Category = "Aim help", meta = (Units = "deg"))
	float MaxDegrees = 6.9f;
	UPROPERTY(config, EditAnywhere, Category = "Aim help")
	float Slow = 0.45f;
	UPROPERTY(config, EditAnywhere, Category = "Aim help")
	float Snap = 0.5f;
	UPROPERTY(config, EditAnywhere, Category = "Aim help", meta = (Units = "deg"))
	float SnapDegrees = 4.f;
	UPROPERTY(config, EditAnywhere, Category = "Aim help")
	float Follow = 2.5f;
	UPROPERTY(config, EditAnywhere, Category = "Aim help")
	float FollowMost = 14.f;
	UPROPERTY(config, EditAnywhere, Category = "Aim help", meta = (Units = "m"))
	float Reach = 120.f;
};

UCLASS(config = GameUserSettings, configdonotcheckdefaults)
class WORLDOFWARRIORS_API UWowHandSettings : public UObject
{
	GENERATED_BODY()

public:
	static UWowHandSettings& Get();

	// ---- The glass ---- (each within the limits of Wow::Touch::Options)
	UPROPERTY(config)
	float ButtonSize = 1.f;
	UPROPERTY(config)
	float ButtonOpacity = 0.75f;
	UPROPERTY(config)
	float TouchLook = 0.55f;
	UPROPERTY(config)
	float TouchAim = 0.55f;
	UPROPERTY(config)
	float TouchScope = 0.45f;
	UPROPERTY(config)
	float TouchFiring = 0.85f;
	UPROPERTY(config)
	float TouchSwift = 0.5f;
	// 0 by the button, 1 by itself on an enemy, 2 the button aims as it fires.
	UPROPERTY(config)
	int32 TouchFire = 0;
	UPROPERTY(config)
	bool bLeftFire = true;
	UPROPERTY(config)
	bool bMoreButtons = false;
	UPROPERTY(config)
	bool bLeftHanded = false;
	UPROPERTY(config)
	bool bHoldAim = false;
	// The buttons moved, sized and faded one by one (Wow::Touch::Layout::Save).
	UPROPERTY(config)
	FString Places;

	// ---- The turning of the phone, or of a gamepad that feels it ---- (0 off, 1 while aiming, 2 always)
	UPROPERTY(config)
	int32 Gyro = 0;
	UPROPERTY(config)
	float GyroSpeed = 1.f;
	UPROPERTY(config)
	bool bGyroFlipX = false;
	UPROPERTY(config)
	bool bGyroFlipY = false;

	// ---- The gamepad ----
	UPROPERTY(config)
	float MoveInner = 0.14f;
	UPROPERTY(config)
	float LookInner = 0.12f;
	UPROPERTY(config)
	float StickOuter = 0.05f;
	// 0 even, 1 fine in the middle, 2 fine in the middle and quick at the end.
	UPROPERTY(config)
	int32 LookCurve = 1;
	// Degrees a second with the stick right out.
	UPROPERTY(config)
	float PadYaw = 170.f;
	UPROPERTY(config)
	float PadPitch = 105.f;
	UPROPERTY(config)
	float PadAim = 0.55f;
	UPROPERTY(config)
	float PadScope = 0.35f;
	UPROPERTY(config)
	float PadRush = 0.45f;
	UPROPERTY(config)
	bool bPadInvert = false;
	UPROPERTY(config)
	float TriggerAt = 0.25f;
	UPROPERTY(config)
	int32 PadLayout = 0;
	UPROPERTY(config)
	bool bSticksSwapped = false;
	UPROPERTY(config)
	bool bPadToggleAim = false;
	UPROPERTY(config)
	bool bPadToggleCrouch = true;
	UPROPERTY(config)
	bool bPadToggleSprint = true;
	UPROPERTY(config)
	bool bPadToggleLean = true;
	UPROPERTY(config)
	bool bAutoSprint = false;
	// Buttons changed over: "Gamepad_RightTrigger=Gamepad_RightShoulder".
	UPROPERTY(config)
	TArray<FString> PadSwaps;
	// The buttons' pictures: 0 as the pad in the hands has them, 1 letters, 2 shapes, 3 only their places.
	UPROPERTY(config)
	int32 PadPictures = 0;

	// ---- Both ----
	UPROPERTY(config)
	bool bAimHelp = true;
	// 0 off, 1 light, 2 full.
	UPROPERTY(config)
	int32 Vibration = 2;
	UPROPERTY(config)
	bool bTriggers = true;

	Wow::Touch::Options Touch() const;
	Wow::Pads::Options Pad() const;
	void TakeLayout(const Wow::Touch::Layout& L);
	void TakePreset(int32 Which);
	int32 PresetNow() const;
	void SwapPadKeys(Wow::Pads::Key Logical, Wow::Pads::Key Pressed);
	void ResetPadKeys();

	// Something changed: whoever keeps a copy looks again (and it is written down).
	FSimpleMulticastDelegate OnChanged;
	void Changed(bool bSave = true);
};
