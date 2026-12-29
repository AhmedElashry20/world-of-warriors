// World of Warriors: what the hands feel (standard C++; the test bed's core/haptics.gd): each shot a
// knock as hard as the weapon kicks, a hit and a kill told apart without looking, the magazine
// seating, a blow taken, a blast close by; on a phone's motor or a gamepad's two; and how a gamepad's
// triggers push back where they can. A stronger one is never cut short by a weaker one after it.
#pragma once

#include <string>
#include <vector>

namespace Wow::Feel
{

enum class What : int { Tap, ShotPistol, ShotRifle, ShotHeavy, Dry, MagOut, MagIn, Bolt, Land, Hit, Head, Kill, Hurt, Blast, Count };
enum class Level : int { Off, Light, Full };

struct Pulse
{
	double At = 0.0;      // seconds from the start
	double For = 0.0;     // seconds long
	double Deep = 0.0;    // the pad's slow heavy motor, 0 .. 1
	double Sharp = 0.0;   // its quick light one, and a phone's
};
int Rank(What W);
std::vector<Pulse> Plan(What W, Level L, double Strength = 1.0);

// The shot's own, by how the weapon is held ("pistol", "rifle", "marksman", "shotgun") and how hard it
// kicks (its RecoilUp, degrees); a suppressed one knocks less.
What ShotOf(const std::string& Hold, double RecoilUp);
double ShotStrength(double RecoilUp, bool bSuppressed);

class Hands
{
public:
	// Whether `W` may begin at `Time` (seconds): not under a stronger one still going.
	bool Take(What W, Level L, double Time);
	void Reset() { Until = 0.0; Now = -1; }

private:
	double Until = 0.0;
	int Now = -1;
};

// How a trigger pushes back over its way: from `Start` to `End` (0 .. 9), `From` to `To` (0 .. 8); as
// the engine's trigger resistance wants it. All zero: a free trigger.
struct Trigger
{
	int Start = 0, From = 0, End = 0, To = 0;
	bool operator==(const Trigger& O) const { return Start == O.Start && From == O.From && End == O.End && To == O.To; }
};
// The fire trigger: a wall that gives where the weapon fires, stiffer for a heavier one, free when
// there is nothing in it. The aim trigger: a light even pull, heavier with a scope.
Trigger FireTrigger(const std::string& Hold, bool bLoaded);
Trigger AimTrigger(const std::string& Hold);

}  // namespace Wow::Feel
