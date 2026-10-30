// The first-person view: each shot punches the view up and it springs back without wobble; aiming
// down sights kicks less; long frames are safe; the ADS zoom follows the weapon's data.
#include "../Source/WorldOfWarriors/Rules/WowView.h"
#include "harness.h"

#include <cmath>

using namespace Wow;

TEST(view_kick_punches_and_settles)
{
	const WeaponData Rifle = WeaponData::Rifle();
	View::Kick K;
	K.Shot(Rifle, 0.0, 7);
	double Peak = 0.0;
	double PeakAt = 0.0;
	double Lowest = 0.0;
	for (int I = 1; I <= 60; ++I)  // half a second at 120 Hz
	{
		K.Step(1.0 / 120.0);
		if (K.Angles().X > Peak)
		{
			Peak = K.Angles().X;
			PeakAt = I / 120.0;
		}
		Lowest = std::min(Lowest, K.Angles().X);
	}
	Check(Peak > 0.2 && Peak < 1.0, "a rifle shot punches the view up a fraction of a degree");
	Check(PeakAt < 0.06, "the punch peaks at once (under 60 ms)");
	Check(Lowest > -0.01, "critically damped: it never dips below the aim");
	Check(std::fabs(K.Angles().X) < 0.01 && std::fabs(K.Angles().Z) < 0.01, "back on the aim within half a second");
}

TEST(view_kick_ads_and_weapons)
{
	auto PeakOf = [](const WeaponData& D, double Ads) {
		View::Kick K;
		K.Shot(D, Ads, 3);
		double P = 0.0;
		for (int I = 0; I < 30; ++I)
		{
			K.Step(1.0 / 120.0);
			P = std::max(P, K.Angles().X);
		}
		return P;
	};
	const WeaponData Rifle = WeaponData::Rifle();
	Check(PeakOf(Rifle, 1.0) < PeakOf(Rifle, 0.0), "aiming down sights kicks less");
	Near(PeakOf(Rifle, 1.0) / PeakOf(Rifle, 0.0), Rifle.RecoilAdsFactor, "by the weapon's ADS factor", 1e-9);
	Check(PeakOf(WeaponData::Shotgun(), 0.0) > PeakOf(WeaponData::Pistol(), 0.0), "a shotgun kicks harder than a pistol");
}

TEST(view_kick_safe_and_bounded)
{
	const WeaponData Shotgun = WeaponData::Shotgun();
	View::Kick K;
	for (int I = 0; I < 200; ++I)
	{
		K.Shot(Shotgun, 0.0, static_cast<uint64_t>(I));
	}
	K.Step(1.0 / 60.0);
	const Vec3 A = K.Angles();
	Check(std::fabs(A.X) <= View::Kick::MaxAngle && std::fabs(A.Y) <= View::Kick::MaxAngle && std::fabs(A.Z) <= View::Kick::MaxAngle,
		"never more than the cap, however many shots");
	K.Step(0.25);  // a long frame is split, not exploded
	Check(std::isfinite(K.Angles().X) && std::fabs(K.Angles().X) <= View::Kick::MaxAngle, "a long frame stays sane");
	K.Step(5.0);
	Check(K.Angles().X == 0.0 && K.Angles().Z == 0.0, "after a stall nothing is left");
	K.Step(-1.0);
	K.Step(std::nan(""));
	Check(K.Angles().X == 0.0, "bad frame times are ignored");
	View::Kick A1;
	View::Kick A2;
	A1.Shot(Shotgun, 0.0, 99);
	A2.Shot(Shotgun, 0.0, 99);
	A1.Step(0.01);
	A2.Step(0.01);
	Check(A1.Angles().Z == A2.Angles().Z, "the same seed rolls the same way");
}

TEST(view_fov_and_lean)
{
	const WeaponData Rifle = WeaponData::Rifle();
	const WeaponData Marksman = WeaponData::Marksman();
	Near(View::Fov(90.0, Rifle, 0.0), 90.0, "hip: the base view", 1e-9);
	Near(View::Fov(90.0, Rifle, 1.0), 90.0 * Rifle.AdsFovFactor, "aimed: the weapon's zoom", 1e-9);
	Check(View::Fov(90.0, Marksman, 1.0) < View::Fov(90.0, Rifle, 1.0), "the scope zooms more");
	Near(View::Fov(90.0, Rifle, 3.0), View::Fov(90.0, Rifle, 1.0), "ADS clamped", 1e-9);
	Near(View::LeanRoll(1.0), View::LeanRollMax, "full lean right: full roll", 1e-9);
	Near(View::LeanRoll(-0.5), -View::LeanRollMax * 0.5, "half left: half the other way", 1e-9);
	Near(View::LeanRoll(4.0), View::LeanRollMax, "clamped", 1e-9);
}
