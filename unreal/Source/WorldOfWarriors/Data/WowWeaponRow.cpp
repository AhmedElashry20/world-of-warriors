#include "Data/WowWeaponRow.h"

Wow::WeaponData FWowWeaponRow::ToRules(const FName& RowName) const
{
	Wow::WeaponData W;
	W.Id = TCHAR_TO_UTF8(*RowName.ToString());
	W.Category = TCHAR_TO_UTF8(*Category);
	W.UnlockLevel = UnlockLevel;
	W.Damage = Damage;
	W.HeadshotMultiplier = HeadshotMultiplier;
	W.FalloffStart = FalloffStart;
	W.FalloffEnd = FalloffEnd;
	W.MinDamageFactor = MinDamageFactor;
	W.MaxRange = MaxRange;
	W.Pellets = FMath::Max(1, Pellets);
	W.PelletSpread = PelletSpread;
	W.bAutomatic = bAutomatic;
	W.RoundsPerMinute = FMath::Max(1.f, RoundsPerMinute);
	W.Magazine = FMath::Max(1, Magazine);
	W.Reserve = FMath::Max(0, Reserve);
	W.ReloadTime = ReloadTime;
	W.ReloadEmptyTime = ReloadEmptyTime;
	W.bReloadPerRound = bReloadPerRound;
	W.AdsTime = AdsTime;
	W.AdsMoveFactor = AdsMoveFactor;
	W.SprintOutTime = SprintOutTime;
	W.EquipTime = EquipTime;
	W.SpreadHip = SpreadHip;
	W.SpreadAds = SpreadAds;
	W.SpreadMove = SpreadMove;
	W.SpreadAir = SpreadAir;
	W.SpreadCrouchFactor = SpreadCrouchFactor;
	W.SpreadPerShot = SpreadPerShot;
	W.SpreadMaxBloom = SpreadMaxBloom;
	W.SpreadRecovery = SpreadRecovery;
	W.RecoilUp = RecoilUp;
	W.RecoilSide = RecoilSide;
	W.RecoilAdsFactor = RecoilAdsFactor;
	W.RecoilRecovery = RecoilRecovery;
	W.bScope = bScope;
	W.AdsFovFactor = AdsFovFactor;
	W.Sound = TCHAR_TO_UTF8(*Sound);
	W.SoundPitch = SoundPitch;
	W.WeightKg = FMath::IsFinite(WeightKg) ? FMath::Clamp(static_cast<double>(WeightKg), 0.0, 30.0) : 3.6;
	W.RoundKg = FMath::IsFinite(RoundKg) ? FMath::Clamp(static_cast<double>(RoundKg), 0.0, 5.0) : 0.012;
	W.DriftK = FMath::IsFinite(DriftK) ? FMath::Clamp(static_cast<double>(DriftK), 0.0, 1.0e-4) : 1.0e-6;
	W.MuzzleSpeed = FMath::IsFinite(MuzzleSpeed) ? FMath::Clamp(static_cast<double>(MuzzleSpeed), 50.0, 2000.0) : 900.0;
	W.ZeroRange = FMath::IsFinite(ZeroRange) ? FMath::Clamp(static_cast<double>(ZeroRange), 5.0, 1000.0) : 100.0;
	return W;
}
