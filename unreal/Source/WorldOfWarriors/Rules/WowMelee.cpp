// World of Warriors: melee (see WowMelee.h). Standard C++ only.
#include "WowMelee.h"

#include "WowMath.h"

#include <algorithm>
#include <cmath>

namespace Wow::Melee
{

double Damage(const Character& C, const Balance& B)
{
	const double Str = C.Attr(Attr::Strength);
	const double Skill = C.Skl[static_cast<size_t>(Skill::Melee)];
	return B.FistDamage * (1.0 + (Str - 5.0) * 0.05) * (0.8 + Skill / 250.0) * Progression::PhysicalFactor(C, B);
}

int Pick(const Vec3& Feet, double Yaw, const std::vector<Vec3>& Targets, const Balance& B)
{
	const Vec3 Ahead = Math::Direction(Yaw, 0.0);
	int Best = -1;
	double BestD = 0.0;
	for (size_t I = 0; I < Targets.size(); ++I)
	{
		Vec3 D{Targets[I].X - Feet.X, 0.0, Targets[I].Z - Feet.Z};
		const double Dist = D.Length();
		if (!std::isfinite(Dist) || Dist > B.FistReach + 0.3 || std::abs(Targets[I].Y - Feet.Y) > 1.6)
		{
			continue;
		}
		// Right on top of it counts as ahead.
		if (Dist > 0.05 && D.Dot(Ahead) / Dist < B.MeleeConeCos)
		{
			continue;
		}
		if (Best < 0 || Dist < BestD)
		{
			Best = static_cast<int>(I);
			BestD = Dist;
		}
	}
	return Best;
}

bool Striker::Step(bool bDown, double Dt, const Balance& B, double TimeFactor)
{
	if (std::isfinite(Dt) && Dt > 0.0)
	{
		Wait = std::max(0.0, Wait - Dt);
	}
	const bool bPressed = bDown && !bWasDown;
	bWasDown = bDown;
	if (!bPressed || Wait > 0.0)
	{
		return false;
	}
	Wait = B.FistCooldown * (std::isfinite(TimeFactor) ? std::clamp(TimeFactor, 0.5, 1.5) : 1.0);
	return true;
}

} // namespace Wow::Melee
