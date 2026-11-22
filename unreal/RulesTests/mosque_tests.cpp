// No one goes into the mosques: someone on one is put down in the street outside its nearest wall,
// Out metres from it, never inside it, another mosque, or where the level says a body does not fit.
#include "../Source/WorldOfWarriors/Rules/WowMosque.h"
#include "harness.h"

#include <algorithm>

using namespace Wow;
using namespace Wow::Mosque;

namespace
{
// A 20 x 12 m mosque, its corner at the origin, counter-clockwise on the ground plan.
Footprint Hall()
{
	return {{0.0, 0.0}, {20.0, 0.0}, {20.0, 12.0}, {0.0, 12.0}};
}

// An L: the hall with its top right quarter cut out.
Footprint Ell()
{
	return {{0.0, 0.0}, {20.0, 0.0}, {20.0, 6.0}, {10.0, 6.0}, {10.0, 12.0}, {0.0, 12.0}};
}
}

TEST(mosque_exits_are_outside_nearest_first)
{
	const Footprint F = Hall();
	Check(Inside({5.0, 5.0}, F) && !Inside({-1.0, 5.0}, F) && !Inside({5.0, 12.5}, F), "inside the hall, not off it");
	// Two metres from the west wall, the rest further.
	const std::vector<Vec2> E = Exits({2.0, 5.0}, F);
	Check(E.size() == 12, "three steps out from each of the four walls");
	Near(E[0].X, -Out, "nearest first: off the west wall");
	Near(E[0].Y, 5.0, "straight out from where one stood");
	bool bAllOut = true;
	for (const Vec2& P : E)
	{
		bAllOut = bAllOut && !Inside(P, F);
	}
	Check(bAllOut, "no exit inside the footprint");
	for (size_t I = 1; I < E.size(); ++I)
	{
		Check((E[I] - Vec2{2.0, 5.0}).Length() >= (E[I - 1] - Vec2{2.0, 5.0}).Length() - 1e-9, "sorted by distance");
	}
	// Wound the other way: the same exits.
	Footprint Back = F;
	std::reverse(Back.begin(), Back.end());
	const std::vector<Vec2> E2 = Exits({2.0, 5.0}, Back);
	Near(E2[0].X, -Out, "either winding: out of the west wall");
}

TEST(mosque_exits_not_in_its_other_arm)
{
	const Footprint F = Ell();
	const std::vector<Vec2> E = Exits({8.0, 8.0}, F);
	bool bAllOut = true;
	for (const Vec2& P : E)
	{
		bAllOut = bAllOut && !Inside(P, F);
	}
	Check(bAllOut, "an L-shaped footprint: no exit lands in its other arm");
	// (Off the inner corner along the notch's floor wall, (10, 7.2), is on the arm's wall: not one.)
	bool bClear = true;
	for (const Vec2& P : E)
	{
		bClear = bClear && !(std::fabs(P.X - 10.0) < 1e-6 && P.Y > 6.0 && P.Y < 12.0);
	}
	Check(bClear, "no exit on a wall of the footprint");
	// Nearest is the inner corner's wall: 2 m east of (8, 8) is x = 10, out to 10 + Out.
	Near(E[0].X, 10.0 + Out, "out through the inner wall, into the notch");
}

TEST(mosque_put_down_where_a_body_fits)
{
	const std::vector<Footprint> Mosques = {Hall(), {{-6.0, 0.0}, {-0.5, 0.0}, {-0.5, 12.0}, {-6.0, 12.0}}};
	const std::vector<Vec2> Streets = {{30.0, 5.0}, {5.0, -8.0}};
	PutDown None = OutOfMosque({25.0, 5.0}, Mosques, nullptr, Streets);
	Check(!None.bMoved, "in the street: nobody is moved");
	// Next to the west wall, but another mosque stands there (1.2 m out is inside it): the next wall.
	PutDown R = OutOfMosque({2.0, 5.0}, Mosques, nullptr, Streets);
	Check(R.bMoved && R.bFound, "on the mosque: put down");
	Check(!Inside(R.At, Mosques[0]) && !Inside(R.At, Mosques[1]), "not on the mosque next door");
	Near(R.At.Y, -Out, "out through the south wall, the nearest after the west");
	// The level says a body fits nowhere by its walls (cars all round): the nearest street point.
	PutDown S = OutOfMosque({2.0, 5.0}, Mosques, [](Vec2) { return false; }, Streets);
	Check(S.bFound, "a street point when no exit fits");
	Near(S.At.X, 5.0, "the nearest street point");
	Near(S.At.Y, -8.0, "the nearest street point (y)");
	// On its roof or in its courtyard: the same footprint, so the same rule (height plays no part).
	PutDown T = OutOfMosque({18.5, 6.0}, Mosques, nullptr, Streets);
	Near(T.At.X, 20.0 + Out, "near the east wall: out of it");
}
