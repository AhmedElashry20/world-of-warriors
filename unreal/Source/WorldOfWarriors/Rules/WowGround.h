// World of Warriors: how high the ground lies where the map tells it only at its street points, standard C++.
// A district on a hill has no one height: a flag stands on the street it is on, a bot is sent to a place at that
// place's own height, and the plane clears the hill's top.
#pragma once

#include "WowDrop.h"
#include "WowMatch.h"
#include "WowMath.h"

#include <vector>

namespace Wow::Ground
{

// The plane goes at least so far over the highest street: more than ChuteEarliest, so that whoever jumps out right
// over the hill still falls before the parachute may open, as over the plain.
constexpr double PlaneClear = Drop::ChuteEarliest + 10.0;

// The ground at `P`, from the three known places nearest to it (rules' axes: Y up), the nearer the more. `Else`:
// where nothing is known.
double At(const std::vector<Vec3>& Known, const Vec2& P, double Else);

// The height the plane's own height is counted from (Drop::Flight::For): the middle one of the area's streets, or
// more where the highest would come too near.
double ForPlane(const std::vector<Vec3>& Known, const Rect& Area, double Else);

}  // namespace Wow::Ground
