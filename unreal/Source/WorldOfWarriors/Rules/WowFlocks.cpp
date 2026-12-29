// World of Warriors: the city's pigeons (see WowFlocks.h). Standard C++ only.
#include "WowFlocks.h"

#include <cmath>
#include <utility>

namespace Wow::Flocks
{

double ReachOf(double Speed, bool bSprinting, bool bCrouching, bool bProne)
{
	if (!std::isfinite(Speed) || Speed < 0.4)
	{
		return 0.0;
	}
	if (bProne)
	{
		return ReachCrawl;
	}
	if (bCrouching)
	{
		return ReachCrouch;
	}
	if (bSprinting)
	{
		return ReachSprint;
	}
	return Speed > 3.0 ? ReachRun : ReachWalk;
}

Flight::Flight(std::vector<Vec3> Places) : Where(std::move(Places)), Since(Where.size(), 1e9)
{
}

void Flight::Tick(double Dt)
{
	if (!std::isfinite(Dt) || Dt <= 0.0)
	{
		return;
	}
	for (double& S : Since)
	{
		S += Dt;
	}
}

std::vector<size_t> Flight::Startle(const Vec3& At, double Reach)
{
	std::vector<size_t> Out;
	for (size_t I = 0; I < Where.size(); ++I)
	{
		const double X = Where[I].X - At.X, Z = Where[I].Z - At.Z;
		if (Since[I] >= Up + Calm && X * X + Z * Z < Reach * Reach)
		{
			Since[I] = 0.0;
			Out.push_back(I);
		}
	}
	return Out;
}

} // namespace Wow::Flocks
