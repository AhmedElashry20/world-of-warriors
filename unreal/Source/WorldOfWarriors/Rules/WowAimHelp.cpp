#include "WowAimHelp.h"

#include <algorithm>
#include <cmath>

namespace Wow::AimHelp
{

namespace
{
	constexpr double ToDegrees = 57.29577951308232;
	double Limit(double V, double Lo, double Hi, double Fallback) { return std::isfinite(V) ? std::min(std::max(V, Lo), Hi) : Fallback; }
}

void Numbers::Clean()
{
	const Numbers D;
	BodyHalf = Limit(BodyHalf, 0.1, 2.0, D.BodyHalf);
	MinDegrees = Limit(MinDegrees, 0.1, 5.0, D.MinDegrees);
	MaxDegrees = std::max(Limit(MaxDegrees, 0.5, 12.0, D.MaxDegrees), MinDegrees);
	Slow = Limit(Slow, 0.2, 1.0, D.Slow);
	Snap = Limit(Snap, 0.0, 0.7, D.Snap);
	SnapDegrees = Limit(SnapDegrees, 0.0, 6.0, D.SnapDegrees);
	Follow = Limit(Follow, 0.0, 5.0, D.Follow);
	FollowMost = Limit(FollowMost, 0.0, 30.0, D.FollowMost);
	Reach = Limit(Reach, 0.0, 200.0, D.Reach);
}

double Ring(double Metres, const Numbers& N)
{
	if (!std::isfinite(Metres) || Metres <= 0.0)
	{
		return N.MaxDegrees;
	}
	return std::min(std::max(std::atan(N.BodyHalf / Metres) * ToDegrees, N.MinDegrees), N.MaxDegrees);
}

double Slow(double Off, double Metres, const Numbers& N)
{
	if (!std::isfinite(Off) || !std::isfinite(Metres) || Metres > N.Reach)
	{
		return 1.0;
	}
	const double R = Ring(Metres, N);
	return N.Slow + (1.0 - N.Slow) * std::min(std::max((Off - R) / R, 0.0), 1.0);
}

Turn Pull(Turn Off, double Metres, bool bBegan, bool bAimed, bool bHand, double Dt, const Numbers& N)
{
	const double Away = std::sqrt(Off.Yaw * Off.Yaw + Off.Pitch * Off.Pitch);
	if (!bAimed || !std::isfinite(Away) || !std::isfinite(Metres) || Metres > N.Reach)
	{
		return {};
	}
	if (bBegan && Away < N.SnapDegrees)
	{
		return {Off.Yaw * N.Snap, Off.Pitch * N.Snap};
	}
	if (!bHand || Away <= 0.0 || Away >= Ring(Metres, N))
	{
		return {};
	}
	Dt = Limit(Dt, 0.0, 0.1, 0.0);
	const double By = std::min(Away * (1.0 - std::exp(-N.Follow * Dt)), N.FollowMost * Dt) / Away;
	return {Off.Yaw * By, Off.Pitch * By};
}

}  // namespace Wow::AimHelp
