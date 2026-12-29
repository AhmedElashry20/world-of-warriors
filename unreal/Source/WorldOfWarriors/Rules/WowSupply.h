// World of Warriors: the supply drop of a combat operation (PUBG's), standard C++. When the circle first
// closes, and again two closings later, a crate comes down by parachute inside the circle to come, with
// signal smoke on it: worth going for, and seen by everyone. What is in it is the best the houses have,
// not anything they have not: the numbers of weapons and armour are the same as everywhere.
#pragma once

#include "WowCombat.h"
#include "WowLoot.h"
#include "WowMath.h"

#include <vector>

namespace Wow::Supply
{

constexpr double High = 270.0;        // metres it is let go at
constexpr double Fall = 7.5;          // metres a second under a cargo parachute
constexpr double Opens = 1.6;         // seconds after it is down its lid is off
constexpr double SmokeGrows = 7.0;    // seconds the smoke takes to stand
constexpr double SmokeFor = 95.0;     // and how long it burns after the landing
constexpr double SmokeFades = 14.0;
constexpr double Drift = 0.35;        // of the wind's speed a loaded parachute is carried with
constexpr double Clear = 2.6;         // metres of open ground it needs round it
constexpr double Within = 0.62;       // of the next circle's breadth it comes down in

// Seconds from letting go to the ground.
constexpr double Down() { return High / Fall; }

// Where it hangs `Left` seconds before it lands on `Ground` (rules' axes: y up), the wind blowing `Wind` m/s.
Vec3 At(const Vec3& Ground, const Vec2& Wind, double Left);

// How thick its smoke is `Since` seconds after the landing (0 to 1).
double Smoke(double Since);

// Told the circle's state every tick, says when one is due: as the first closing begins and as the third does.
class Calls
{
public:
	bool Due(bool bCloses);
	void Reset() { *this = Calls(); }

private:
	int Closings = 0;
	bool bWas = false;
};

// What is in it: two long guns, the ones that carry furthest and hit hardest, no two of a kind; the best
// vest and helmet; what heals; smoke to get away with it.
std::vector<Loot::Item> Contents(Math::Random& R, const std::vector<int>& GunChoices, const std::vector<WeaponData>& Catalog);

} // namespace Wow::Supply
