// World of Warriors: the compass strip (see WowCompass.h). Standard C++ only.
#include "WowCompass.h"

#include <cmath>

namespace Wow::Compass
{

namespace
{
	double Wrap360(double D)
	{
		if (!std::isfinite(D))
		{
			return 0.0;
		}
		const double W = std::fmod(D, 360.0);
		return W < 0.0 ? W + 360.0 : W;
	}

	const char* WindKeyOf(int D)
	{
		static const char* Keys[] = {"compass.n", "compass.ne", "compass.e", "compass.se", "compass.s", "compass.sw", "compass.w", "compass.nw"};
		return D % 45 == 0 ? Keys[(D / 45) % 8] : nullptr;
	}
}

double HeadingOf(const Vec3& Forward)
{
	if (!(std::hypot(Forward.X, Forward.Z) > 1e-9))
	{
		return 0.0;
	}
	return Wrap360(std::atan2(Forward.X, -Forward.Z) * 180.0 / Math::Pi);
}

double BearingTo(const Vec3& From, const Vec3& To)
{
	return HeadingOf(To - From);
}

double OffHeading(double H, double Bearing)
{
	double D = Wrap360(Bearing) - Wrap360(H);
	if (D > 180.0)
	{
		D -= 360.0;
	}
	if (D <= -180.0)
	{
		D += 360.0;
	}
	return D;
}

std::vector<Tick> Ticks(double H)
{
	std::vector<Tick> Out;
	H = Wrap360(H);
	const double Half = Span * 0.5;
	const int First = static_cast<int>(std::ceil((H - Half) / 5.0)) * 5;
	for (int Deg = First; Deg <= H + Half; Deg += 5)
	{
		Tick T;
		T.Degrees = static_cast<int>(Wrap360(Deg));
		T.Offset = Deg - H;
		double A = Math::Clamp(1.0 - std::fabs(T.Offset) / Half, 0.0, 1.0);
		T.Alpha = A * A * (3.0 - 2.0 * A);
		if (T.Degrees % 90 == 0)
		{
			T.Kind = TickKind::Cardinal;
		}
		else if (T.Degrees % 45 == 0)
		{
			T.Kind = TickKind::Wind;
		}
		else if (T.Degrees % 15 == 0)
		{
			T.Kind = TickKind::Number;
		}
		T.WindKey = WindKeyOf(T.Degrees);
		Out.push_back(T);
	}
	return Out;
}

double GunfireStrength(double AgeSeconds, double Distance)
{
	if (!std::isfinite(AgeSeconds) || !std::isfinite(Distance) || AgeSeconds < 0.0 || AgeSeconds > GunfireShown || Distance > GunfireHeard)
	{
		return 0.0;
	}
	return (1.0 - AgeSeconds / GunfireShown) * Math::Clamp(1.2 - std::max(0.0, Distance) / GunfireHeard, 0.35, 1.0);
}

bool Place(double Offset, double Width, double& OutX)
{
	if (!std::isfinite(Offset) || std::fabs(Offset) > Span * 0.5)
	{
		return false;
	}
	OutX = Width * 0.5 + Offset * (Width / Span);
	return true;
}

}  // namespace Wow::Compass
