// World of Warriors: the ground's height from the street points (see WowGround.h). Standard C++ only.
#include "WowGround.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>

namespace Wow::Ground
{

double At(const std::vector<Vec3>& Known, const Vec2& P, double Else)
{
	constexpr double Never = std::numeric_limits<double>::max();
	std::array<double, 3> Far{Never, Never, Never};
	std::array<double, 3> High{0.0, 0.0, 0.0};
	for (const Vec3& K : Known)
	{
		double D = (K.X - P.X) * (K.X - P.X) + (K.Z - P.Y) * (K.Z - P.Y), H = K.Y;
		for (size_t I = 0; I < Far.size(); ++I)
		{
			if (D < Far[I])
			{
				std::swap(D, Far[I]);
				std::swap(H, High[I]);
			}
		}
	}
	double Sum = 0.0, Weight = 0.0;
	for (size_t I = 0; I < Far.size(); ++I)
	{
		if (Far[I] < Never)
		{
			const double W = 1.0 / (Far[I] + 1e-4);
			Sum += W * High[I];
			Weight += W;
		}
	}
	return Weight > 0.0 ? Sum / Weight : Else;
}

double ForPlane(const std::vector<Vec3>& Known, const Rect& Area, double Else)
{
	std::vector<double> Heights;
	for (const Vec3& K : Known)
	{
		if (Area.Has({K.X, K.Z}))
		{
			Heights.push_back(K.Y);
		}
	}
	if (Heights.empty())
	{
		return Else;
	}
	std::sort(Heights.begin(), Heights.end());
	return std::max(Heights[Heights.size() / 2], Heights.back() + PlaneClear - Drop::Height);
}

}  // namespace Wow::Ground
