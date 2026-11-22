// World of Warriors: no one goes into the mosques (the test bed's CityMap.out_of_mosque and
// mosque_exits, scenes/maps/city_map.gd), standard C++. A mosque's walls are solid and have no
// gate, but the roof of the house next door is a jump away and a parachute comes down anywhere:
// the server puts someone standing on a mosque (its roof, its dome, a great mosque's courtyard)
// down in the street outside its nearest wall, Out metres from it, and tells them why.
// Footprints on the ground plan (X and Z of the world, metres).
#pragma once

#include "WowMath.h"

#include <functional>
#include <vector>

namespace Wow::Mosque
{

constexpr double Out = 1.2;  // m outside the wall

using Footprint = std::vector<Vec2>;

// True when P is inside the footprint (even-odd rule).
bool Inside(Vec2 P, const Footprint& Poly);

// The points outside Poly where someone at Here (inside it) would be put down, nearest first: off
// each wall's point nearest Here along the wall's outward side, Out out and twice and three times
// that. None inside the footprint nor nearer than Out to any of its walls (an L-shaped one's other
// arm, the wall round its inner corner). Either winding.
std::vector<Vec2> Exits(Vec2 Here, const Footprint& Poly);

struct PutDown
{
	bool bMoved = false;  // Here was on a mosque
	bool bFound = false;  // somewhere to put them was found
	Vec2 At;
};

// Where someone standing at Here is put down: nothing when Here is on no mosque; else the nearest
// exit of the mosque Here is on that is on no mosque and where Fits says a body fits (not in a
// building, a car, the water, outside the fighting area: the level's to say); failing all of them
// the nearest of Streets that is on no mosque.
PutDown OutOfMosque(Vec2 Here, const std::vector<Footprint>& Mosques, const std::function<bool(Vec2)>& Fits,
	const std::vector<Vec2>& Streets);

} // namespace Wow::Mosque
