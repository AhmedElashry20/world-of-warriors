// World of Warriors: melee (the prototype's fists), standard C++. The server strikes: the nearest
// soldier or animal within reach and inside a cone ahead is hit; a strike costs stamina and a little
// fatigue and waits a cooldown; its damage grows with Strength and the Melee skill, and with age
// falls with the physical factor (PROJECT_NOTES.md section 4).
#pragma once

#include "WowRules.h"

#include <vector>

namespace Wow::Melee
{

// The damage of a fist strike by `C`.
double Damage(const Character& C, const Balance& B);

// Of `Targets` (feet), the nearest within reach of `Feet` and inside the cone along `Yaw`; -1: none.
int Pick(const Vec3& Feet, double Yaw, const std::vector<Vec3>& Targets, const Balance& B);

// One soldier's strikes: edge-triggered (a held button strikes once), one per cooldown.
class Striker
{
public:
	// The button's state this step, `Dt` s on; true when a strike starts now (the caller checks the
	// stamina and spends it).
	// `TimeFactor`: on the cooldown (Vitals::StrikeTimeFactor: quicker with Reflexes).
	bool Step(bool bDown, double Dt, const Balance& B, double TimeFactor = 1.0);
	// A strike refused (no stamina): a short wait all the same.
	void Refused(const Balance& B) { Wait = B.FistCooldown * 0.6; }

private:
	bool bWasDown = false;
	double Wait = 0.0;
};

} // namespace Wow::Melee
