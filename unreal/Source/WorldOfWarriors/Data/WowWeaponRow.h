// One firearm as a Data Table row (Content/Data/Weapons.csv, made by unreal/Tools/make_data.py
// from the owner's list of weapons). Gameplay numbers go to the rules (Wow::WeaponData) on the
// server and in the shooter's prediction alike; the rest is how it looks and sounds.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataTable.h"
#include "Rules/WowCombat.h"

#include "WowWeaponRow.generated.h"

USTRUCT(BlueprintType)
struct WORLDOFWARRIORS_API FWowWeaponRow : public FTableRowBase
{
	GENERATED_BODY()

	// Display name: a key of the WowStrings string table ("weapon.<id>").
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Weapon")
	FString NameKey;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Weapon")
	FString Category;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Weapon")
	int32 UnlockLevel = 1;

	// The model it is drawn with (a name in the weapon art set; no real maker's mark).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Weapon")
	FString Model;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Damage")
	float Damage = 25.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Damage")
	float HeadshotMultiplier = 2.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Damage")
	float FalloffStart = 30.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Damage")
	float FalloffEnd = 70.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Damage")
	float MinDamageFactor = 0.7f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Damage")
	float MaxRange = 300.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Damage")
	int32 Pellets = 1;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Damage")
	float PelletSpread = 0.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	bool bAutomatic = true;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	float RoundsPerMinute = 750.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	int32 Magazine = 30;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	int32 Reserve = 120;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	float ReloadTime = 2.1f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	float ReloadEmptyTime = 2.6f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	bool bReloadPerRound = false;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	float AdsTime = 0.22f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	float AdsMoveFactor = 0.7f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	float SprintOutTime = 0.15f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	float EquipTime = 0.6f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Spread")
	float SpreadHip = 2.4f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Spread")
	float SpreadAds = 0.12f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Spread")
	float SpreadMove = 1.6f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Spread")
	float SpreadAir = 3.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Spread")
	float SpreadCrouchFactor = 0.75f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Spread")
	float SpreadPerShot = 0.18f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Spread")
	float SpreadMaxBloom = 1.8f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Spread")
	float SpreadRecovery = 6.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	float RecoilUp = 0.55f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	float RecoilSide = 0.22f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	float RecoilAdsFactor = 0.75f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	float RecoilRecovery = 5.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Presentation")
	bool bScope = false;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Presentation")
	float AdsFovFactor = 0.72f;

	// The recording its shots use ("rifle", "pistol", "smg" ...: the sound set's "<sound>_close" and
	// "<sound>_far") and the pitch it is played at.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Presentation")
	FString Sound;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Presentation")
	float SoundPitch = 1.f;

	// Weight (kg): the gun empty, one round (data/weapons/weights.json by category).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Weight")
	float WeightKg = 3.6f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Weight")
	float RoundKg = 0.012f;

	// The wind's push on its bullet (Wow::Ballistics::DriftAt).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Weight")
	float DriftK = 0.000001f;

	// Its round's speed leaving the barrel (m/s) and the range its sights are set for (m).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Weight")
	float MuzzleSpeed = 900.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Weight")
	float ZeroRange = 100.f;

	// The fire modes it has, the first the one it starts in ("auto burst single"), a burst's rounds
	// and its rate (0: the weapon's own).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	FString FireModes;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	int32 BurstRounds = 3;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Handling")
	float BurstRpm = 0.f;

	// Its burst's own way (Wow::WeaponData).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	int32 PatternStraight = -1;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	float PatternClimb = 1.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	float PatternWidth = 0.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	float PatternPace = 0.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	int32 PatternSide = 0;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Recoil")
	float PatternJitter = -1.f;

	// What a shot does in the player's hands and to his head (seen only).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Presentation")
	float KickBack = 0.045f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Presentation")
	float KickRot = 4.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Presentation")
	float CameraPunch = 0.6f;

	// The rules' weapon, its id the row's name.
	Wow::WeaponData ToRules(const FName& RowName) const;
};
