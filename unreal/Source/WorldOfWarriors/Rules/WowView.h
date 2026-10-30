// World of Warriors: how the first-person view moves (client presentation only), standard C++.
// What the player sees = the look + the weapon's recoil (the rules' WeaponSim, where the bullets
// go: the centre of the screen stays on the aim) + a short punch of each shot that springs back
// (only seen, never changes where a bullet goes) + the lean's roll and side step + the ADS zoom.
#pragma once

#include "WowCombat.h"
#include "WowMath.h"

#include <cstdint>

namespace Wow::View
{

// Degrees: X pitch (up), Y yaw (positive turns left, as the recoil), Z roll (positive: right side down).
class Kick
{
public:
	static constexpr double Stiffness = 32.0;     // rad/s of the spring (critically damped)
	static constexpr double KickSpeed = 100.0;    // deg/s of punch per degree of RecoilUp
	static constexpr double RollSpeed = 60.0;     // deg/s of roll per degree of RecoilSide
	static constexpr double MaxAngle = 6.0;       // the punch never shows more than this
	static constexpr double MaxStep = 1.0 / 120.0;

	// One shot of `Data` at ADS amount `Ads` (0..1); `Seed` picks the roll's side (any value).
	void Shot(const WeaponData& Data, double Ads, uint64_t Seed);
	// Springs back; any frame time (long ones are split).
	void Step(double Dt);
	Vec3 Angles() const { return Pos; }
	void Reset() { Pos = {}; Vel = {}; }

private:
	Vec3 Pos;
	Vec3 Vel;
};

// The field of view at ADS amount `Ads`: the weapon's zoom (its data: a scope zooms more).
double Fov(double BaseFov, const WeaponData& Data, double Ads);

// The lean's camera roll, degrees (positive Lean: right, right side down).
constexpr double LeanRollMax = 9.0;
inline double LeanRoll(double Lean) { return LeanRollMax * Math::Clamp(Lean, -1.0, 1.0); }

}  // namespace Wow::View
