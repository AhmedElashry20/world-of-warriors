// World of Warriors: the first-person view's presentation (see WowView.h). Standard C++ only.
#include "WowView.h"

#include <algorithm>
#include <cmath>

namespace Wow::View
{

void Kick::Shot(const WeaponData& Data, double Ads, uint64_t Seed)
{
	const double K = Math::Lerp(1.0, Data.RecoilAdsFactor, Math::Clamp(Ads, 0.0, 1.0));
	Math::Random Rng(Seed);
	const double Side = Rng.Range(-1.0, 1.0);
	Vel.X += Data.RecoilUp * K * KickSpeed;
	Vel.Y += Data.RecoilSide * K * KickSpeed * 0.5 * Side;
	Vel.Z += Data.RecoilSide * K * RollSpeed * (Side < 0.0 ? -1.0 : 1.0);
}

void Kick::Step(double Dt)
{
	if (!(Dt > 0.0))
	{
		return;
	}
	// A frame of over a second (a stall) leaves nothing to show.
	if (Dt > 1.0)
	{
		Reset();
		return;
	}
	const double W = Stiffness;
	while (Dt > 0.0)
	{
		const double H = std::min(Dt, MaxStep);
		Dt -= H;
		// Semi-implicit Euler of x'' = -w^2 x - 2 w x' (critical damping: no wobble).
		Vel = Vel + (Pos * (-W * W) - Vel * (2.0 * W)) * H;
		Pos = Pos + Vel * H;
	}
	Pos = {Math::Clamp(Pos.X, -MaxAngle, MaxAngle), Math::Clamp(Pos.Y, -MaxAngle, MaxAngle), Math::Clamp(Pos.Z, -MaxAngle, MaxAngle)};
}

double Fov(double BaseFov, const WeaponData& Data, double Ads)
{
	return BaseFov * Math::Lerp(1.0, Data.AdsFovFactor, Math::Clamp(Ads, 0.0, 1.0));
}

}  // namespace Wow::View
