// World of Warriors: the houses' doors (standard C++ only; the numbers of the Godot game's city_map.gd and
// range.gd). A leaf on its hinge in a doorway: Use opens or shuts the nearest one within reach, it is never
// shut on somebody standing in the doorway, and what stops bodies and bullets turns with it at once while the
// leaf that is seen swings there.
#pragma once

#include "WowMath.h"

#include <unordered_map>
#include <vector>

namespace Wow::Door
{

constexpr double Reach = 1.8;        // m, flat, from the feet to the doorway's middle
constexpr double High = 1.5;         // and no further above or below it
constexpr double Clear = 0.6;        // nobody alive this near the middle when it shuts
constexpr double SwingTime = 0.35;   // seconds from shut to open
constexpr double Through = 1.35;     // m: one on his way in opens it from here
constexpr double PushTime = 0.55;    // seconds the hand is off the weapon for it
constexpr double Arm = 0.55;         // m: how far out of the shoulder it goes
constexpr double Behind = 1.6;       // seconds after the last of the street's people that it falls shut again

// How far a leaf has swung (0 .. 1), `T` seconds after it began.
double Swung(double T);
// How far the hand is out to the door (0 .. 1), `T` seconds after the push.
double Pushed(double T);

// The doorways of a map, by where their middles are on the ground.
class Ways
{
public:
	void Set(std::vector<Vec3> InMiddles);
	size_t Num() const { return Middles.size(); }
	const Vec3& Middle(int I) const { return Middles[static_cast<size_t>(I)]; }
	// The nearest within `Within` metres of `At` (-1: none).
	int Near(const Vec3& At, double Within = Reach) const;
	// The one that somebody at `At`, going `Way`, is about to walk into (-1: none).
	int Before(const Vec3& At, const Vec3& Way, double Within = Through) const;

private:
	template <typename F>
	void Each(const Vec3& At, F&& Do) const;
	std::vector<Vec3> Middles;
	std::unordered_map<long long, std::vector<int>> Cells;
};

// Whether a door may be shut: nobody of these stands in its doorway.
bool MayShut(const Vec3& Middle, const std::vector<Vec3>& Feet);

} // namespace Wow::Door
