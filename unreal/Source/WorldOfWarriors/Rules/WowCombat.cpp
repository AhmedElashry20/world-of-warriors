// World of Warriors: combat and movement rules (see WowCombat.h). Standard C++ only.
#include "WowCombat.h"

#include <algorithm>
#include <cmath>
#include <utility>

namespace Wow
{

// ---- Input -------------------------------------------------------------------------------

bool Input::Sanitize()
{
	if (!std::isfinite(Move.X) || !std::isfinite(Move.Y) || !std::isfinite(Yaw) || !std::isfinite(Pitch) || !std::isfinite(ViewTick))
	{
		return false;
	}
	const double L = Move.Length();
	if (L > 1.0)
	{
		Move = Move * (1.0 / L);
	}
	Yaw = Math::Wrap(Yaw, -Math::Pi, Math::Pi);
	Pitch = Math::Clamp(Pitch, -PitchLimit, PitchLimit);
	Buttons &= AllButtons;
	return true;
}

// ---- Movement ----------------------------------------------------------------------------

bool Movement::IsSprinting(const Input& In)
{
	return In.Has(Input::Sprint) && In.Move.Y < -0.5 && !In.Has(Input::Crouch) && !In.Has(Input::Prone)
		&& !In.Has(Input::Fire) && !In.Has(Input::Aim);
}

double Movement::WishSpeed(const Input& In, const Balance& B, double AdsFactor)
{
	const double AimK = In.Has(Input::Aim) ? AdsFactor : 1.0;
	if (In.Has(Input::Prone))
	{
		return ProneSpeed;
	}
	if (In.Has(Input::Crouch))
	{
		return B.CrouchSpeed * AimK;
	}
	if (In.Has(Input::Walk))
	{
		return B.WalkSpeed * AimK;
	}
	if (IsSprinting(In))
	{
		return B.SprintSpeed;
	}
	return B.RunSpeed * AimK;
}

Vec3 Movement::WishDir(const Input& In)
{
	Vec3 D = Math::RotateYaw({In.Move.X, 0.0, In.Move.Y}, In.Yaw);
	const double L = D.Length();
	return L > 1.0 ? D * (1.0 / L) : D;
}

Vec3 Movement::StepVelocity(const Vec3& Vel, const Input& In, bool bOnFloor, double Dt, const Balance& B, double Gravity, double AdsFactor)
{
	const Vec3 Target = WishDir(In) * WishSpeed(In, B, AdsFactor);
	const double K = 1.0 - std::exp(-(bOnFloor ? AccelGround : AccelAir) * Dt);
	Vec3 Out{Math::Lerp(Vel.X, Target.X, K), Vel.Y, Math::Lerp(Vel.Z, Target.Z, K)};
	if (bOnFloor)
	{
		const bool bCanJump = In.Has(Input::Jump) && !In.Has(Input::Crouch) && !In.Has(Input::Prone);
		Out.Y = bCanJump ? B.JumpVelocity : std::min(Out.Y, 0.0);
	}
	else
	{
		Out.Y -= Gravity * Dt;
	}
	return Out;
}

Vec3 Movement::SlideVelocity(const Vec3& Vel, bool bOnFloor, double Dt, double Gravity)
{
	const double K = std::exp(-SlideFriction * Dt);
	return {Vel.X * K, bOnFloor ? std::min(Vel.Y, 0.0) : Vel.Y - Gravity * Dt, Vel.Z * K};
}

double Movement::LeanToward(double Lean, const Input& In, double Dt, bool bAllowed)
{
	double Want = 0.0;
	if (bAllowed)
	{
		Want = (In.Has(Input::LeanRight) ? 1.0 : 0.0) - (In.Has(Input::LeanLeft) ? 1.0 : 0.0);
	}
	return Math::MoveToward(Lean, Want, LeanRate * Dt);
}

Vec3 Movement::LeanOffsetFor(double Yaw, double Lean)
{
	return Math::RotateYaw({LeanOffset * Lean, -0.08 * std::fabs(Lean), 0.0}, Yaw);
}

int Movement::ObstacleMove(double Height)
{
	if (Height >= VaultMin && Height <= VaultMax)
	{
		return 1;
	}
	return Height > VaultMax && Height <= ClimbMax ? 2 : 0;
}

// ---- Weapon data -------------------------------------------------------------------------

double WeaponData::DamageAt(double Distance, bool bHeadshot) const
{
	const double T = Math::Clamp((Distance - FalloffStart) / std::max(FalloffEnd - FalloffStart, 0.001), 0.0, 1.0);
	const double D = Damage * Math::Lerp(1.0, MinDamageFactor, T);
	return D * (bHeadshot ? HeadshotMultiplier : 1.0);
}

WeaponData WeaponData::Rifle()
{
	WeaponData W;
	W.Category = "assault_rifle";
	return W;
}

WeaponData WeaponData::Marksman()
{
	WeaponData W;
	W.WeightKg = 4.6;
	W.RoundKg = 0.025;
	W.Id = "dmr";
	W.Category = "dmr";
	W.Damage = 52.0;
	W.HeadshotMultiplier = 2.4;
	W.FalloffStart = 60.0;
	W.FalloffEnd = 150.0;
	W.MinDamageFactor = 0.85;
	W.MaxRange = 500.0;
	W.bAutomatic = false;
	W.RoundsPerMinute = 280.0;
	W.Magazine = 10;
	W.Reserve = 40;
	W.ReloadTime = 2.6;
	W.ReloadEmptyTime = 3.1;
	W.AdsTime = 0.32;
	W.AdsMoveFactor = 0.55;
	W.SprintOutTime = 0.22;
	W.EquipTime = 0.75;
	W.SpreadHip = 3.4;
	W.SpreadAds = 0.02;
	W.SpreadMove = 2.2;
	W.SpreadAir = 4.0;
	W.SpreadCrouchFactor = 0.7;
	W.SpreadPerShot = 0.6;
	W.SpreadMaxBloom = 2.0;
	W.SpreadRecovery = 4.0;
	W.RecoilUp = 1.7;
	W.RecoilSide = 0.35;
	W.RecoilAdsFactor = 0.7;
	W.RecoilRecovery = 4.5;
	W.bScope = true;
	W.AdsFovFactor = 0.3;
	W.KickBack = 0.07;
	W.KickRot = 6.5;
	W.CameraPunch = 1.2;
	return W;
}

WeaponData WeaponData::Pistol()
{
	WeaponData W;
	W.WeightKg = 0.9;
	W.RoundKg = 0.008;
	W.Id = "pistol";
	W.Category = "pistol";
	W.Damage = 21.0;
	W.FalloffStart = 15.0;
	W.FalloffEnd = 40.0;
	W.MinDamageFactor = 0.6;
	W.MaxRange = 120.0;
	W.bAutomatic = false;
	W.RoundsPerMinute = 400.0;
	W.Magazine = 15;
	W.Reserve = 60;
	W.ReloadTime = 1.5;
	W.ReloadEmptyTime = 1.9;
	W.AdsTime = 0.15;
	W.AdsMoveFactor = 0.85;
	W.SprintOutTime = 0.08;
	W.EquipTime = 0.35;
	W.SpreadHip = 1.8;
	W.SpreadAds = 0.25;
	W.SpreadMove = 1.0;
	W.SpreadAir = 2.5;
	W.SpreadCrouchFactor = 0.8;
	W.SpreadPerShot = 0.35;
	W.SpreadMaxBloom = 1.5;
	W.SpreadRecovery = 7.0;
	W.RecoilUp = 1.1;
	W.RecoilSide = 0.3;
	W.RecoilAdsFactor = 0.8;
	W.RecoilRecovery = 7.0;
	W.AdsFovFactor = 0.85;
	W.KickBack = 0.03;
	W.KickRot = 7.0;
	W.CameraPunch = 0.8;
	return W;
}

WeaponData WeaponData::Shotgun()
{
	WeaponData W;
	W.WeightKg = 3.4;
	W.RoundKg = 0.045;
	W.Id = "shotgun";
	W.Category = "shotgun";
	W.Damage = 14.0;
	W.HeadshotMultiplier = 1.5;
	W.FalloffStart = 6.0;
	W.FalloffEnd = 22.0;
	W.MinDamageFactor = 0.25;
	W.MaxRange = 60.0;
	W.Pellets = 8;
	W.PelletSpread = 3.2;
	W.bAutomatic = false;
	W.RoundsPerMinute = 75.0;
	W.Magazine = 6;
	W.Reserve = 30;
	W.ReloadTime = 0.5;
	W.ReloadEmptyTime = 0.85;
	W.bReloadPerRound = true;
	W.AdsTime = 0.25;
	W.AdsMoveFactor = 0.75;
	W.SprintOutTime = 0.2;
	W.EquipTime = 0.65;
	W.SpreadHip = 1.2;
	W.SpreadAds = 0.5;
	W.SpreadMove = 0.8;
	W.SpreadAir = 2.0;
	W.SpreadCrouchFactor = 0.85;
	W.SpreadPerShot = 0.0;
	W.SpreadMaxBloom = 0.0;
	W.SpreadRecovery = 6.0;
	W.RecoilUp = 3.2;
	W.RecoilSide = 0.6;
	W.RecoilAdsFactor = 0.85;
	W.RecoilRecovery = 3.0;
	W.AdsFovFactor = 0.85;
	W.KickBack = 0.09;
	W.KickRot = 10.0;
	W.CameraPunch = 2.2;
	return W;
}

// ---- Weapon simulation -------------------------------------------------------------------

std::vector<FireMode> FireModesOf(const std::string& Text)
{
	std::vector<FireMode> Out;
	size_t At = 0;
	while (At < Text.size())
	{
		size_t End = Text.find(' ', At);
		End = End == std::string::npos ? Text.size() : End;
		const std::string Word = Text.substr(At, End - At);
		if (Word == "auto")
		{
			Out.push_back(FireMode::Auto);
		}
		else if (Word == "burst")
		{
			Out.push_back(FireMode::Burst);
		}
		else if (Word == "single")
		{
			Out.push_back(FireMode::Single);
		}
		At = End + 1;
	}
	return Out;
}

std::vector<FireMode> WeaponData::Modes() const
{
	if (!FireModes.empty())
	{
		return FireModes;
	}
	return bAutomatic ? std::vector<FireMode>{FireMode::Auto, FireMode::Single} : std::vector<FireMode>{FireMode::Single};
}

FireMode WeaponSim::ModeNow() const
{
	const std::vector<FireMode> M = Data.Modes();
	return M[static_cast<size_t>(std::clamp(Mode, 0, static_cast<int>(M.size()) - 1))];
}

WeaponSim::WeaponSim(const WeaponData& D) : Data(D) { Refill(); }

void WeaponSim::Refill()
{
	Ammo = Data.Magazine;
	Reserve = Data.Reserve;
	Cooldown = 0.0;
	ReloadLeft = 0.0;
	Ads = 0.0;
	Bloom = 0.0;
	Recoil = {};
	Burst = 0;
	BurstLeft = 0;
	SprintOut = 0.0;
}

double WeaponSim::Spread(double Speed, bool bGrounded, bool bCrouching, double RunSpeed, double SkillFactor) const
{
	double S = Math::Lerp(Data.SpreadHip, Data.SpreadAds, Ads);
	S += Data.SpreadMove * Math::Clamp(Speed / std::max(RunSpeed, 0.01), 0.0, 1.0) * (1.0 - Ads * 0.7);
	if (!bGrounded)
	{
		S += Data.SpreadAir;
	}
	S += Bloom * (1.0 - Ads * 0.6);
	if (bCrouching)
	{
		S *= Data.SpreadCrouchFactor;
	}
	return S * SkillFactor;
}

WeaponStepResult WeaponSim::Step(const Input& In, double Dt, double Speed, bool bGrounded, bool bSprinting, double RunSpeed, uint64_t SeedBase)
{
	WeaponStepResult Out;
	// The fire-mode switch: once a press, to the weapon's next mode (not in the middle of a burst).
	const bool bSwitch = In.Has(Input::FireMode);
	if (bSwitch && !bModeHeld && BurstLeft <= 0)
	{
		if (const int Count = static_cast<int>(Data.Modes().size()); Count > 1)
		{
			Mode = (Mode + 1) % Count;
			Out.bModeChanged = true;
		}
	}
	bModeHeld = bSwitch;
	const FireMode M = ModeNow();
	Ads = Math::MoveToward(Ads, In.Has(Input::Aim) && !bSprinting ? 1.0 : 0.0, Dt / std::max(Data.AdsTime, 0.01));
	SprintOut = bSprinting ? Data.SprintOutTime : std::max(SprintOut - Dt, 0.0);
	if (In.Has(Input::Fire) && !bSprinting)
	{
		// The first touch of the trigger out of a run brings the gun up at once.
		SprintOut = std::min(SprintOut, Data.SprintOutTime * TriggerSprintOut);
	}
	Bloom = Math::MoveToward(Bloom, 0.0, Data.SpreadRecovery * Dt);

	if (ReloadLeft > 0.0 && Data.bReloadPerRound && Ammo > 0 && In.Has(Input::Fire) && Cooldown <= 0.0)
	{
		// A shell tube: pulling the trigger stops loading and fires what is in.
		ReloadLeft = 0.0;
	}
	if (ReloadLeft > 0.0)
	{
		ReloadLeft -= Dt;
		if (ReloadLeft <= 0.0)
		{
			ReloadLeft = 0.0;
			int Take = std::min(Data.Magazine - Ammo, Reserve);
			if (Data.bReloadPerRound)
			{
				Take = std::min(Take, 1);
				Out.bRoundIn = true;
			}
			Ammo += Take;
			Reserve -= Take;
			if (Data.bReloadPerRound && Ammo < Data.Magazine && Reserve > 0)
			{
				ReloadLeft = Data.ReloadTime;
			}
			else
			{
				Out.bReloadDone = true;
			}
		}
	}
	else if (Reserve > 0 && Ammo < Data.Magazine && (In.Has(Input::Reload) || (Ammo == 0 && In.Has(Input::Fire))))
	{
		ReloadLeft = Ammo == 0 ? Data.ReloadEmptyTime : Data.ReloadTime;
		Burst = 0;
		BurstLeft = 0;
		Out.bReloadStarted = true;
	}

	const bool bPressed = In.Has(Input::Fire);
	const bool bReady = ReloadLeft <= 0.0 && SprintOut <= 0.0 && !bSprinting;
	// A burst: a fresh press lets out all its rounds, even if the trigger is let go.
	if (M == FireMode::Burst && bPressed && Burst == 0 && BurstLeft <= 0 && bReady)
	{
		BurstLeft = std::max(1, Data.BurstRounds);
	}
	if (!bReady || M != FireMode::Burst)
	{
		BurstLeft = 0;
	}
	const bool bTrigger = (bPressed || BurstLeft > 0) && bReady;
	// Single, and a burst's end: `Burst` counts this press's shots (reset on release).
	bool bPressSpent = (M == FireMode::Single && Burst > 0) || (M == FireMode::Burst && BurstLeft <= 0 && Burst > 0);
	Cooldown -= Dt;
	if (bTrigger && Ammo <= 0 && Cooldown <= 0.0)
	{
		Out.bDry = true;
		Cooldown = Data.FireInterval();
	}
	while (bTrigger && !bPressSpent && Ammo > 0 && Cooldown <= 0.0)
	{
		// Prone steadies the aim a little more than crouching.
		const bool bLow = In.Has(Input::Crouch) || In.Has(Input::Prone);
		const double Steady = std::isfinite(AimScale) ? Math::Clamp(AimScale, 0.5, 1.6) : 1.0;
		const double Cone = Math::Radians(Spread(Speed, bGrounded, bLow, RunSpeed, (In.Has(Input::Prone) ? 0.7 : 1.0) * Steady));
		Math::Random Rng(Math::Mix(SeedBase ^ Math::Mix(static_cast<uint64_t>(Burst) + 0x51ED27ull)));
		const double Ang = Rng.Unit() * Math::Tau;
		const double R = std::sqrt(Rng.Unit()) * Cone;
		const ShotDir Aim{In.Yaw + Math::Radians(Recoil.Y) + std::cos(Ang) * R, In.Pitch + Math::Radians(Recoil.X) + std::sin(Ang) * R};
		for (int K = 0; K < Data.Pellets; ++K)
		{
			if (Data.Pellets == 1)
			{
				Out.Shots.push_back(Aim);
				continue;
			}
			const double Pa = Rng.Unit() * Math::Tau;
			const double Pr = std::sqrt(Rng.Unit()) * Math::Radians(Data.PelletSpread);
			Out.Shots.push_back({Aim.Yaw + std::cos(Pa) * Pr, Aim.Pitch + std::sin(Pa) * Pr});
		}
		++Out.Fired;
		--Ammo;
		++Burst;
		Bloom = std::min(Bloom + Data.SpreadPerShot, Data.SpreadMaxBloom);
		if (M == FireMode::Burst)
		{
			--BurstLeft;
			Cooldown += BurstLeft > 0 ? Data.BurstInterval() : std::max(Data.FireInterval(), Data.BurstInterval());
			bPressSpent = BurstLeft <= 0;
		}
		else
		{
			Cooldown += Data.FireInterval();
			bPressSpent = M == FireMode::Single;
		}
		const double K = Math::Lerp(1.0, Data.RecoilAdsFactor, Ads) * KickScale;
		const double Side = PatternSide(Data, Burst) * Data.RecoilSide + Rng.Range(-1.0, 1.0) * Data.RecoilSide * (Data.PatternJitter >= 0.0 ? Data.PatternJitter : PatternJitter);
		const double Up = Data.RecoilUp * (Burst > StraightOf(Data) ? Data.PatternClimb : 1.0);
		Recoil.X = std::min(Recoil.X + Up * K, MaxRecoilUp);
		Recoil.Y = Math::Clamp(Recoil.Y + Side * K, -MaxRecoilSide, MaxRecoilSide);
	}
	if (!bTrigger || Ammo <= 0)
	{
		Cooldown = std::max(Cooldown, 0.0);
	}
	if (Ammo <= 0)
	{
		BurstLeft = 0;
	}
	if (!bPressed && BurstLeft <= 0)
	{
		Burst = 0;
	}
	// The aim settles only once the trigger is released, so a held burst keeps climbing.
	if (!bTrigger)
	{
		Recoil = Recoil * std::exp(-Data.RecoilRecovery * Dt);
	}
	return Out;
}

int WeaponSim::StraightOf(const WeaponData& D)
{
	return D.PatternStraight >= 0 ? D.PatternStraight : PatternStraight;
}

double WeaponSim::PatternSide(const WeaponData& D, int BurstShot)
{
	const int Straight = StraightOf(D);
	if (BurstShot <= Straight)
	{
		return 0.0;
	}
	const uint64_t H = Math::HashString(D.Id);
	const double Sign = D.PatternSide != 0 ? (D.PatternSide > 0 ? 1.0 : -1.0) : (H % 2 == 0 ? 1.0 : -1.0);
	const double Width = D.PatternWidth > 0.0 ? D.PatternWidth : 0.7 + static_cast<double>((H / 2) % 50) / 100.0;
	const double Pace = D.PatternPace > 0.0 ? D.PatternPace : 0.3 + static_cast<double>((H / 100) % 20) / 100.0;
	return Sign * Width * std::sin(static_cast<double>(BurstShot - Straight) * Pace);
}

// ---- Hit geometry ------------------------------------------------------------------------

double Hitscan::RaySphere(const Vec3& O, const Vec3& D, const Vec3& C, double R)
{
	const Vec3 Oc = O - C;
	const double Bq = Oc.Dot(D);
	const double Cq = Oc.Dot(Oc) - R * R;
	double H = Bq * Bq - Cq;
	if (H < 0.0)
	{
		return -1.0;
	}
	H = std::sqrt(H);
	double T = -Bq - H;
	if (T < 0.0)
	{
		T = -Bq + H;
	}
	return T >= 0.0 ? T : -1.0;
}

double Hitscan::RayCapsule(const Vec3& O, const Vec3& D, const Vec3& A, const Vec3& B, double R)
{
	const Vec3 Ba = B - A;
	const Vec3 Oa = O - A;
	const double Baba = Ba.Dot(Ba);
	const double Bard = Ba.Dot(D);
	const double Baoa = Ba.Dot(Oa);
	const double Rdoa = D.Dot(Oa);
	const double Oaoa = Oa.Dot(Oa);
	const double Qa = Baba - Bard * Bard;
	const double Qb = Baba * Rdoa - Baoa * Bard;
	const double Qc = Baba * Oaoa - Baoa * Baoa - R * R * Baba;
	if (std::fabs(Qa) > 1e-9)
	{
		const double H = Qb * Qb - Qa * Qc;
		if (H >= 0.0)
		{
			const double T = (-Qb - std::sqrt(H)) / Qa;
			const double Y = Baoa + T * Bard;
			if (T >= 0.0 && Y > 0.0 && Y < Baba)
			{
				return T;
			}
		}
	}
	// The caps (also a ray along the axis).
	double Best = -1.0;
	for (const Vec3& C : {A, B})
	{
		const double Tc = RaySphere(O, D, C, R);
		if (Tc >= 0.0 && (Best < 0.0 || Tc < Best))
		{
			Best = Tc;
		}
	}
	return Best;
}

Hit Hitscan::HitPose(const Vec3& O, const Vec3& D, const Vec3& Feet, int Stance, double Yaw, double Lean, double MaxDist)
{
	Vec3 HeadC;
	Vec3 Bottom;
	Vec3 Top;
	double Radius = BodyRadius;
	if (Stance == Movement::Prone)
	{
		HeadC = Feet + Math::RotateYaw(ProneHead, Yaw);
		Bottom = Feet + Math::RotateYaw(ProneBodyBack, Yaw);
		Top = Feet + Math::RotateYaw(ProneBodyFront, Yaw);
		Radius = ProneRadius;
	}
	else if (Stance == Movement::Slide)
	{
		HeadC = Feet + Math::RotateYaw(SlideHead, Yaw);
		Bottom = Feet + Math::RotateYaw(SlideBodyFeet, Yaw);
		Top = Feet + Math::RotateYaw(SlideBodyBack, Yaw);
		Radius = ProneRadius;
	}
	else
	{
		const bool bCrouched = Stance == Movement::Crouch;
		const Vec3 Side = Movement::LeanOffsetFor(Yaw, Lean);
		HeadC = Feet + Vec3{0.0, bCrouched ? HeadCrouch : HeadStand, 0.0} + Side;
		if (bCrouched)
		{
			HeadC += Math::RotateYaw({0.0, 0.0, -HeadCrouchAhead}, Yaw);
		}
		Bottom = Feet + Vec3{0.0, BodyBottom, 0.0};
		Top = Feet + Vec3{0.0, bCrouched ? BodyTopCrouch : BodyTopStand, 0.0} + Side * 0.7;
	}
	const double Th = RaySphere(O, D, HeadC, HeadRadius);
	const double Tb = RayCapsule(O, D, Bottom, Top, Radius);
	Hit Best;
	if (Th >= 0.0 && Th <= MaxDist)
	{
		Best = {true, Th, true};
	}
	if (Tb >= 0.0 && Tb <= MaxDist && (!Best.bHit || Tb < Best.Dist))
	{
		Best = {true, Tb, false};
	}
	return Best;
}

void PoseHistory::Record(int Tick, const Pose& P)
{
	Ticks.push_back(Tick);
	Poses.push_back(P);
	if (static_cast<int>(Ticks.size()) > MaxTicks)
	{
		Ticks.pop_front();
		Poses.pop_front();
	}
}

void PoseHistory::Clear()
{
	Ticks.clear();
	Poses.clear();
}

bool PoseHistory::Sample(double AtTick, Pose& Out) const
{
	const size_t N = Ticks.size();
	if (N == 0)
	{
		return false;
	}
	if (AtTick <= Ticks.front())
	{
		Out = Poses.front();
		return true;
	}
	if (AtTick >= Ticks.back())
	{
		Out = Poses.back();
		return true;
	}
	size_t I = N - 1;
	while (I > 0 && Ticks[I - 1] > AtTick)
	{
		--I;
	}
	const Pose& A = Poses[I - 1];
	const Pose& B = Poses[I];
	const double T = (AtTick - Ticks[I - 1]) / static_cast<double>(Ticks[I] - Ticks[I - 1]);
	Out.Feet = A.Feet.Lerp(B.Feet, T);
	Out.Stance = T > 0.5 ? B.Stance : A.Stance;
	Out.bAlive = A.bAlive && B.bAlive;
	Out.Yaw = Math::LerpAngle(A.Yaw, B.Yaw, T);
	Out.Lean = Math::Lerp(A.Lean, B.Lean, T);
	return true;
}

// ---- Armour ------------------------------------------------------------------------------

double Armour::Absorb(double Damage, bool bHead, bool bFromWeapon)
{
	if (!bFromWeapon)
	{
		return Damage;
	}
	// (Each level its own share and wear; worn out, it is gone.)
	if (bHead && Helmet > 0.0)
	{
		const size_t L = static_cast<size_t>(LevelOf(HelmetLevel) - 1);
		Helmet = std::max(Helmet - HelmetWears[L], 0.0);
		if (Helmet <= 0.0)
		{
			HelmetLevel = 0;
		}
		return Damage * (1.0 - HelmetShares[L]);
	}
	if (!bHead && Vest > 0.0)
	{
		const size_t L = static_cast<size_t>(LevelOf(VestLevel) - 1);
		Vest = std::max(Vest - VestWears[L], 0.0);
		if (Vest <= 0.0)
		{
			VestLevel = 0;
		}
		return Damage * (1.0 - VestShares[L]);
	}
	return Damage;
}

// ---- Grenades ----------------------------------------------------------------------------

Vec3 GrenadeSim::ThrowVelocity(double Yaw, double Pitch, const Vec3& Carried)
{
	return Math::Direction(Yaw, std::min(Pitch + ThrowLift, 1.4)) * ThrowSpeed + Carried * 0.5;
}

Vec3 GrenadeSim::AimToLand(const Vec3& From, const Vec3& To, double Gravity, bool bHigh)
{
	const double X = std::hypot(To.X - From.X, To.Z - From.Z);
	const double H = To.Y - From.Y;
	const double V2 = ThrowSpeed * ThrowSpeed;
	const double Root = V2 * V2 - Gravity * (Gravity * X * X + 2.0 * H * V2);
	if (Root < 0.0 || X < 0.5)
	{
		return {};
	}
	const double Angle = std::atan((V2 + (bHigh ? std::sqrt(Root) : -std::sqrt(Root))) / (Gravity * X));
	const double Pitch = Angle - ThrowLift;
	if (Pitch > 1.4 || Pitch < -1.4)
	{
		return {};
	}
	return {Pitch, X / (ThrowSpeed * std::cos(Angle)), 1.0};
}

std::vector<Vec3> GrenadeSim::FlightPoints(const Vec3& From, double Yaw, double Pitch, double Seconds, int N, double Gravity)
{
	const Vec3 V = ThrowVelocity(Yaw, Pitch, {});
	std::vector<Vec3> Out;
	for (int I = 0; I <= N; ++I)
	{
		const double T = Seconds * I / N;
		Out.push_back(From + V * T + Vec3{0.0, -0.5 * Gravity * T * T, 0.0});
	}
	return Out;
}

double GrenadeSim::DamageAt(double Distance)
{
	if (Distance >= Outer)
	{
		return 0.0;
	}
	const double T = Math::Clamp((Distance - Inner) / (Outer - Inner), 0.0, 1.0);
	return MaxDamage * std::pow(1.0 - T, 1.6);
}

bool GrenadeSim::Step(double Dt, const IRayWorld& World)
{
	FuseLeft -= Dt;
	if (!bResting)
	{
		Velocity.Y -= Gravity * Dt;
		const Vec3 To = Position + Velocity * Dt;
		const RayHit H = World.Ray(Position, To + Velocity.Normalized() * Radius);
		if (!H.bHit)
		{
			Position = To;
		}
		else
		{
			const Vec3& N = H.Normal;
			const double Into = Velocity.Dot(N);
			const Vec3 Along = Velocity - N * Into;
			Velocity = Along * SurfaceKeep - N * (Into * Restitution);
			Position = H.Position + N * Radius;
			// On the ground and slow: it rolls, then stops.
			if (N.Y > 0.7 && std::fabs(Velocity.Y) < 1.2)
			{
				Velocity.Y = 0.0;
				if (Velocity.Length() < 0.4)
				{
					bResting = true;
					Velocity = {};
				}
			}
		}
		if (!bResting && Velocity.Y == 0.0)
		{
			Velocity = Velocity.MoveToward({}, RollDrag * Dt);
			const RayHit Down = World.Ray(Position, Position + Vec3{0.0, -(Radius + 0.1), 0.0});
			if (!Down.bHit)
			{
				// Rolled off an edge: falling again.
				Velocity.Y = -0.01;
			}
			else if (Velocity.Length() < 0.2)
			{
				bResting = true;
				Velocity = {};
			}
		}
	}
	return FuseLeft <= 0.0;
}

// ---- Smoke and stun grenades -------------------------------------------------------------

double Throwables::SmokeRadiusAt(double Age)
{
	if (Age < 0.0 || Age > SmokeTime)
	{
		return 0.0;
	}
	return SmokeRadius * Math::Clamp(Age / SmokeSpread, 0.15, 1.0);
}

bool Throwables::SmokeBlocks(const Vec3& At, double Age, const Vec3& A, const Vec3& B)
{
	const double R = SmokeRadiusAt(Age);
	if (R <= 0.0)
	{
		return false;
	}
	const Vec3 C = At + Vec3{0.0, SmokeHeight, 0.0};
	// The point of the segment A-B nearest the cloud's middle.
	const Vec3 Ab = B - A;
	const double Len2 = Ab.Dot(Ab);
	const double T = Len2 > 0.0 ? Math::Clamp((C - A).Dot(Ab) / Len2, 0.0, 1.0) : 0.0;
	return (C - (A + Ab * T)).Length() < R;
}

double Throwables::FlashStrength(const Vec3& Eye, const Vec3& Forward, const Vec3& At)
{
	const Vec3 To = At - Eye;
	const double D = To.Length();
	if (D >= FlashRange)
	{
		return 0.0;
	}
	const double Facing = Forward.Normalized().Dot(To * (1.0 / std::max(D, 0.001)));
	return std::pow(1.0 - D / FlashRange, 0.7) * Math::Lerp(0.25, 1.0, Math::Clamp((Facing + 0.2) / 1.2, 0.0, 1.0));
}

// ---- Loadout -----------------------------------------------------------------------------

Loadout::Loadout(const std::vector<WeaponData>& Catalog)
{
	for (const WeaponData& D : Catalog)
	{
		Weapons.emplace_back(D);
	}
	if (Weapons.empty())
	{
		Weapons.emplace_back();
	}
}

int Loadout::HeldIndex() const
{
	if (Slot == 2 && Primary2 >= 0)
	{
		return Primary2;
	}
	return Slot == 0 || Weapons.size() < 2 ? Primary : 1;
}

void Loadout::ChoosePrimary(int Index)
{
	const int N = static_cast<int>(Weapons.size());
	if (Index >= 0 && Index < N && (Index != 1 || N == 1))
	{
		NextPrimary = Index;
	}
}

int Loadout::MaxOf(const std::string& What) const
{
	// The extra a backpack of each level carries (none, 1, 2, 3).
	struct Row
	{
		const char* Name;
		int Base;
		int Extra[PackLevels + 1];
	};
	static constexpr Row Rows[] = {
		{"bandages", MaxBandages, {0, 5, 10, 15}}, {"kits", MaxKits, {0, 1, 2, 3}}, {"grenades", MaxGrenades, {0, 1, 2, 3}},
		{"smokes", MaxSmokes, {0, 1, 1, 2}}, {"flashes", MaxFlashes, {0, 1, 1, 2}}, {"syringes", MaxSyringes, {0, 1, 2, 3}},
		{"pills", MaxPills, {0, 2, 4, 6}},
	};
	const size_t Level = static_cast<size_t>(std::clamp(Backpack, 0, PackLevels));
	for (const Row& R : Rows)
	{
		if (What == R.Name)
		{
			return R.Base + R.Extra[Level];
		}
	}
	return -1;
}

double Loadout::UseTime(const std::string& Kind)
{
	if (Kind == "kit")
	{
		return KitTime;
	}
	if (Kind == "syringe")
	{
		return SyringeTime;
	}
	if (Kind == "pills")
	{
		return PillTime;
	}
	return BandageTime;
}

double Loadout::StepBoost(double Dt)
{
	if (Boost <= 0.0 || Dt <= 0.0)
	{
		return 0.0;
	}
	// (Running out within the step: only the health the energy left had to give.)
	const double Ran = std::min(Boost, BoostDrain * Dt);
	Boost -= Ran;
	return BoostRegen * Dt * (Ran / (BoostDrain * Dt));
}

std::string Loadout::HealChoice() const
{
	// A syringe first: it brings the most back (all the way).
	if (Syringes > 0 && HpNow < HpMax)
	{
		return "syringe";
	}
	const bool bHurt = HpNow < HealCap;
	if (!bHurt && !bBleeding && !bLimbHurt)
	{
		return "";
	}
	// A kit for a hurt limb or a deep loss; a bandage for the rest (it stops a bleeding too).
	if (Kits > 0 && (bLimbHurt || HpNow < HealCap - HealBandage))
	{
		return "kit";
	}
	if (Bandages > 0 && (bHurt || bBleeding))
	{
		return "bandage";
	}
	return Kits > 0 ? "kit" : "";
}

bool Loadout::MayUse(const std::string& Kind) const
{
	if (Kind == "pills")
	{
		return Pills > 0 && Boost < BoostMax - 1.0;
	}
	if (Kind == "syringe")
	{
		return Syringes > 0 && HpNow < HpMax;
	}
	const bool bHelps = HpNow < HealCap || bBleeding;
	return Kind == "kit" ? Kits > 0 && (bHelps || bLimbHurt) : Kind == "bandage" && Bandages > 0 && bHelps;
}

std::string Loadout::StepHeal(const Input& In, double Dt, bool bSprinting)
{
	const std::string Asked = std::exchange(HealAsk, std::string());
	if (HealLeft > 0.0)
	{
		if (bSprinting || In.Has(Input::Jump))
		{
			HealLeft = 0.0;
			HealKind.clear();
			return "";
		}
		HealLeft -= Dt;
		if (HealLeft > 0.0)
		{
			return "";
		}
		HealLeft = 0.0;
		const std::string Used = HealKind;
		HealKind.clear();
		if (Used == "pills")
		{
			if (Pills <= 0)
			{
				return "";
			}
			--Pills;
			Boost = std::min(Boost + PillBoost, BoostMax);
			return Used;
		}
		double To = std::min(HpNow + HealBandage, HealCap);
		int* Count = &Bandages;
		if (Used == "kit")
		{
			To = HealCap;
			Count = &Kits;
		}
		else if (Used == "syringe")
		{
			To = HpMax;
			Count = &Syringes;
		}
		if (*Count <= 0)
		{
			return "";
		}
		--*Count;
		HealedTo = std::max(To, HpNow);
		return Used;
	}
	const bool bHealAsked = In.Has(Input::Heal);
	if ((bHealAsked || In.Has(Input::Boost) || !Asked.empty()) && !bSprinting && Cook == 0.0 && ThrowLeft <= 0.0)
	{
		const std::string Pick = !Asked.empty() ? (MayUse(Asked) ? Asked : "") : bHealAsked ? HealChoice() : (MayUse("pills") ? "pills" : "");
		if (!Pick.empty())
		{
			HealKind = Pick;
			HealLeft = UseTime(Pick);
			Current().ReloadLeft = 0.0;
		}
	}
	return "";
}

void Loadout::Refill()
{
	if (NextPrimary >= 0)
	{
		ClassPrimary = NextPrimary;
		NextPrimary = -1;
	}
	Primary = ClassPrimary;
	Primary2 = -1;
	if (Slot == 2)
	{
		Slot = 0;
	}
	for (WeaponSim& W : Weapons)
	{
		W.Refill();
	}
	EquipLeft = 0.0;
	HealLeft = 0.0;
	HealKind.clear();
	Bandages = StartBandages;
	Kits = 0;
	Syringes = 0;
	Pills = 0;
	Boost = 0.0;
	Backpack = 0;
	GrenadeCount = Grenades;
	SmokeCount = Smokes;
	FlashCount = Flashes;
	Cook = 0.0;
	ThrowLeft = 0.0;
}

bool Loadout::Empty(int Index) const
{
	if (Index < 0)
	{
		return true;
	}
	const WeaponSim& W = Weapons[static_cast<size_t>(Index)];
	return W.Ammo == 0 && W.Reserve == 0;
}

LoadoutStepResult Loadout::Step(const Input& In, double Dt, double Speed, bool bGrounded, bool bSprinting, double RunSpeed, uint64_t SeedBase)
{
	HealedTo = -1.0;
	const int N = static_cast<int>(Weapons.size());
	const int Asked = In.Has(Input::Secondary) && N > 1 ? 1 : (In.Has(Input::Weapon2) && Primary2 >= 0 ? 2 : 0);
	// The weapon changes when what is asked for changes, not every tick it differs (a gun picked
	// up is put in the hands by the server; the client's ask catches up a round trip later).
	int Wanted = Slot;
	if (Asked != AskedLast)
	{
		Wanted = Asked;
		AskedLast = Asked;
	}
	// An empty long gun stays put away.
	if (Wanted == 0 && PrimaryEmpty() && N > 1)
	{
		Wanted = Primary2 >= 0 && !Empty(Primary2) ? 2 : 1;
	}
	else if (Wanted == 2 && Empty(Primary2) && N > 1)
	{
		Wanted = !PrimaryEmpty() ? 0 : 1;
	}
	bool bSwitched = false;
	if (Wanted != Slot)
	{
		WeaponSim& Old = Current();
		Old.ReloadLeft = 0.0;
		Old.Ads = 0.0;
		Old.Burst = 0;
		Old.BurstLeft = 0;
		Slot = Wanted;
		EquipLeft = Current().Data.EquipTime;
		bSwitched = true;
	}
	// Put away, the hands do anything but shoot; drawing it again takes its time.
	const bool bAsksAway = In.Has(Input::Holster);
	if (bAway && !bAsksAway)
	{
		EquipLeft = std::max(EquipLeft, Current().Data.EquipTime);
	}
	else if (!bAway && bAsksAway)
	{
		Current().ReloadLeft = 0.0;
		Current().Ads = 0.0;
		Current().BurstLeft = 0;
	}
	bAway = bAsksAway;
	const std::string Healed = StepHeal(In, Dt, bSprinting);
	double Thrown = -1.0;
	bool bPulled = false;
	bool bThrownSmoke = false;
	bool bThrownFlash = false;
	ThrowLeft = std::max(ThrowLeft - Dt, 0.0);
	if (Cook > 0.0)
	{
		Cook += Dt;
		if (!In.Has(Input::Grenade) || Cook >= GrenadeSim::Fuse)
		{
			Thrown = std::min(Cook, GrenadeSim::Fuse);
			Cook = In.Has(Input::Grenade) ? -1.0 : 0.0;
			if (bCookFlash)
			{
				--FlashCount;
			}
			else if (bCookSmoke)
			{
				--SmokeCount;
			}
			else
			{
				--GrenadeCount;
			}
			bThrownSmoke = bCookSmoke;
			bThrownFlash = bCookFlash;
			ThrowLeft = ThrowRecover;
		}
	}
	else if (Cook < 0.0)
	{
		if (!In.Has(Input::Grenade))
		{
			Cook = 0.0;
		}
	}
	else
	{
		const int Have = In.Has(Input::Flash) ? FlashCount : (In.Has(Input::Smoke) ? SmokeCount : GrenadeCount);
		if (In.Has(Input::Grenade) && Have > 0 && ThrowLeft <= 0.0 && !bSprinting)
		{
			Cook = Dt;
			bCookFlash = In.Has(Input::Flash);
			bCookSmoke = In.Has(Input::Smoke) && !bCookFlash;
			Current().ReloadLeft = 0.0;
			bPulled = true;
		}
	}
	LoadoutStepResult Out;
	if (IsBusy() || bAway)
	{
		EquipLeft = std::max(EquipLeft - Dt, 0.0);
		// Drawing, throwing or healing: the weapon only settles; trigger, aim and reload wait.
		Input Held = In;
		Held.Buttons = In.Buttons & ~(Input::Fire | Input::Aim | Input::Reload | Input::FireMode);
		Current().AimScale = AimFactor;
		Current().KickScale = KickFactor;
		static_cast<WeaponStepResult&>(Out) = Current().Step(Held, Dt, Speed, bGrounded, bSprinting, RunSpeed, SeedBase);
		// A trigger held through the draw does not fire a semi-automatic the moment it is ready.
		if (In.Has(Input::Fire))
		{
			Current().Burst = std::max(Current().Burst, 1);
		}
	}
	else
	{
		Current().AimScale = AimFactor;
		Current().KickScale = KickFactor;
		static_cast<WeaponStepResult&>(Out) = Current().Step(In, Dt, Speed, bGrounded, bSprinting, RunSpeed, SeedBase);
	}
	Out.bSwitched = bSwitched;
	Out.Healed = Healed;
	Out.Throw = Thrown;
	Out.bThrowSmoke = bThrownSmoke;
	Out.bThrowFlash = bThrownFlash;
	Out.bPin = bPulled;
	return Out;
}

namespace
{
	int IndexOfId(const std::vector<WeaponSim>& Weapons, const std::string& Id)
	{
		for (size_t I = 0; I < Weapons.size(); ++I)
		{
			if (Weapons[I].Data.Id == Id)
			{
				return static_cast<int>(I);
			}
		}
		return -1;
	}

	// The reserve a gun can hold: what it is issued with, twice over (picked-up rounds).
	int MaxReserve(const WeaponData& D) { return std::max(D.Reserve * 2, D.Magazine * 2); }
}

double Loadout::WeightKg() const
{
	double Kg = 0.0;
	auto Gun = [this, &Kg](int Index, bool bAlways) {
		if (Index < 0 || Index >= static_cast<int>(Weapons.size()) || (!bAlways && Empty(Index)))
		{
			return;
		}
		const WeaponSim& W = Weapons[static_cast<size_t>(Index)];
		Kg += std::max(0.0, W.Data.WeightKg) + std::max(0.0, W.Data.RoundKg) * static_cast<double>(std::max(0, W.Ammo) + std::max(0, W.Reserve));
	};
	Gun(Primary, false);
	Gun(Weapons.size() > 1 ? 1 : -1, true);
	if (Primary2 != Primary)
	{
		Gun(Primary2, true);  // a second long gun is carried even with no rounds left (it can be dropped)
	}
	Kg += GrenadeCount * GrenadeKg + SmokeCount * SmokeKg + FlashCount * FlashKg + Bandages * BandageKg + Kits * KitKg
		+ Syringes * SyringeKg + Pills * PillKg;
	if (Backpack >= 1 && Backpack <= PackLevels)
	{
		Kg += BackpackKg[static_cast<size_t>(Backpack - 1)];
	}
	return Kg;
}

Loadout::Kit Loadout::Pack() const
{
	Kit K;
	auto GunOf = [this](int Index) {
		Kit::Gun G;
		if (Index >= 0 && Index < static_cast<int>(Weapons.size()))
		{
			const WeaponSim& W = Weapons[static_cast<size_t>(Index)];
			G.Id = W.Data.Id;
			G.Ammo = W.Ammo;
			G.Reserve = W.Reserve;
		}
		return G;
	};
	K.Primary = GunOf(Primary);
	K.Pistol = GunOf(Weapons.size() > 1 ? 1 : -1);
	K.Primary2 = GunOf(Primary2);
	K.Slot = Slot;
	K.Grenades = GrenadeCount;
	K.Smokes = SmokeCount;
	K.Flashes = FlashCount;
	K.Bandages = Bandages;
	K.Kits = Kits;
	K.Syringes = Syringes;
	K.Pills = Pills;
	K.Backpack = Backpack;
	return K;
}

bool Loadout::Unpack(const Kit& K)
{
	bool bWhole = true;
	auto Put = [this, &bWhole](const Kit::Gun& G) {
		const int I = IndexOfId(Weapons, G.Id);
		if (I < 0)
		{
			bWhole = bWhole && G.Id.empty();
			return -1;
		}
		WeaponSim& W = Weapons[static_cast<size_t>(I)];
		const int Ammo = std::clamp(G.Ammo, 0, W.Data.Magazine);
		const int Reserve = std::clamp(G.Reserve, 0, MaxReserve(W.Data));
		bWhole = bWhole && Ammo == G.Ammo && Reserve == G.Reserve;
		W.Ammo = Ammo;
		W.Reserve = Reserve;
		W.ReloadLeft = 0.0;
		return I;
	};
	const int P = Put(K.Primary);
	// (The class's own primary stays: a gun carried is not the class's choice.)
	if (P >= 0 && (P != 1 || Weapons.size() == 1))
	{
		Primary = P;
	}
	Put(K.Pistol);
	const int P2 = Put(K.Primary2);
	Primary2 = P2 >= 0 && P2 != 1 && P2 != Primary ? P2 : -1;
	Slot = K.Slot == 2 && Primary2 < 0 ? 0 : std::clamp(K.Slot, 0, 2);
	auto Count = [&bWhole](int Want, int Max) {
		const int Got = std::clamp(Want, 0, Max);
		bWhole = bWhole && Got == Want;
		return Got;
	};
	// (The backpack first: it decides how much of the rest fits.)
	Backpack = Count(K.Backpack, PackLevels);
	GrenadeCount = Count(K.Grenades, MaxOf("grenades"));
	SmokeCount = Count(K.Smokes, MaxOf("smokes"));
	FlashCount = Count(K.Flashes, MaxOf("flashes"));
	Bandages = Count(K.Bandages, MaxOf("bandages"));
	Kits = Count(K.Kits, MaxOf("kits"));
	Syringes = Count(K.Syringes, MaxOf("syringes"));
	Pills = Count(K.Pills, MaxOf("pills"));
	// Nothing half done carries over (a cook, a heal, a weapon coming up).
	EquipLeft = 0.0;
	Cook = 0.0;
	ThrowLeft = 0.0;
	HealLeft = 0.0;
	HealKind.clear();
	return bWhole;
}

void Loadout::StripPrimary()
{
	Primary2 = -1;
	Bandages = 0;
	Kits = 0;
	Syringes = 0;
	Pills = 0;
	Boost = 0.0;
	Backpack = 0;
	WeaponSim& W = Weapons[static_cast<size_t>(Primary)];
	W.Ammo = 0;
	W.Reserve = 0;
	if (Weapons.size() > 1)
	{
		Slot = 1;
	}
	EquipLeft = 0.0;
}

Dropped Loadout::Drop(const std::string& What)
{
	Dropped Out;
	if (HealLeft > 0.0)
	{
		return Out;
	}
	if (What == "gun1" || What == "gun2")
	{
		const bool bFirst = What == "gun1";
		const int Index = bFirst ? Primary : Primary2;
		if (Empty(Index) && !(!bFirst && Index >= 0))
		{
			return Out;
		}
		WeaponSim& W = Weapons[static_cast<size_t>(Index)];
		Out = {"gun", Index, W.Ammo, W.Reserve, 1};
		W.ReloadLeft = 0.0;
		const bool bInHands = bFirst ? Slot == 0 : Slot == 2;
		if (bFirst)
		{
			W.Ammo = 0;
			W.Reserve = 0;
		}
		else
		{
			Primary2 = -1;
		}
		if (bInHands)
		{
			const int Pistol = std::min(static_cast<int>(Weapons.size()), 2) - 1;
			Slot = bFirst && Primary2 >= 0 ? 2 : (!bFirst && !PrimaryEmpty() ? 0 : Pistol);
			EquipLeft = Current().Data.EquipTime;
		}
		return Out;
	}
	if (What == "bandage" && Bandages > 0)
	{
		const int Count = std::min(Bandages, BandageDrop);
		Bandages -= Count;
		return {"bandage", -1, 0, 0, Count};
	}
	if (What == "kit" && Kits > 0)
	{
		--Kits;
		return {"kit", -1, 0, 0, 1};
	}
	if (What == "syringe" && Syringes > 0)
	{
		--Syringes;
		return {"syringe", -1, 0, 0, 1};
	}
	if (What == "pills" && Pills > 0)
	{
		const int Count = std::min(Pills, PillDrop);
		Pills -= Count;
		return {"pills", -1, 0, 0, Count};
	}
	return Out;
}

Dropped Loadout::Take(int Kind, int Ammo, int ReserveCount)
{
	const int N = static_cast<int>(Weapons.size());
	Kind = std::min(std::max(Kind, 0), N - 1);
	int Into = 0;
	if (Kind == Primary2)
	{
		Into = 2;
	}
	else if (Kind == Primary || PrimaryEmpty())
	{
		Into = 0;
	}
	else if (Primary2 < 0 && N > 1)
	{
		Into = 2;
	}
	else if (Slot == 2)
	{
		Into = 2;
	}
	const int Was = Into == 2 ? Primary2 : Primary;
	Dropped Out;
	if (Was >= 0)
	{
		WeaponSim& Old = Weapons[static_cast<size_t>(Was)];
		Out = {"gun", Was, Old.Ammo, Old.Reserve, 1};
		Old.ReloadLeft = 0.0;
	}
	if (Into == 2)
	{
		Primary2 = Kind;
	}
	else
	{
		Primary = Kind;
	}
	WeaponSim& W = Weapons[static_cast<size_t>(Kind)];
	W.Refill();
	W.Ammo = std::min(std::max(Ammo, 0), W.Data.Magazine);
	W.Reserve = std::max(ReserveCount, 0);
	Slot = Into;
	EquipLeft = W.Data.EquipTime;
	return Out;
}

} // namespace Wow
