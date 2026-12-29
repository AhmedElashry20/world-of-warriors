// A district on a hill: flags, bots' places and the plane take the ground's height where they are, not one
// height for the whole map.
#include "../Source/WorldOfWarriors/Rules/WowGround.h"
#include "harness.h"

#include <algorithm>
#include <cmath>

using namespace Wow;

namespace
{
// Streets every 12 m up a hill of one in five, 100 m from its foot to its top.
std::vector<Vec3> Hill()
{
	std::vector<Vec3> Out;
	for (int I = 0; I <= 40; ++I)
	{
		for (int K = 0; K <= 40; ++K)
		{
			const double X = -240.0 + 12.0 * I;
			Out.push_back({X, 0.2 * (X + 240.0), -240.0 + 12.0 * K});
		}
	}
	return Out;
}
}

TEST(ground_flags_stand_on_their_own_street)
{
	const std::vector<Vec3> Streets = Hill();
	Near(Ground::At(Streets, {-240.0, 0.0}, 5.0), 0.0, "the flag at the foot", 0.05);
	Near(Ground::At(Streets, {240.0, 12.0}, 5.0), 96.0, "the flag at the top", 0.05);
	// Anywhere between them too: a bot is sent up to 7 m off the street point, and the way there is looked for
	// within 2.5 m up or down of it.
	double Worst = 0.0;
	for (int I = 0; I < 400; ++I)
	{
		const Vec2 P{-230.0 + 1.15 * I, 90.0 - 0.45 * I};
		Worst = std::max(Worst, std::fabs(Ground::At(Streets, P, 5.0) - 0.2 * (P.X + 240.0)));
	}
	Check(Worst < 1.6, "between the street points, well inside what the bots' way finding forgives");
}

TEST(ground_flat_maps_stay_as_they_were)
{
	Near(Ground::At({}, {3.0, 4.0}, 1.5), 1.5, "a map that lists no streets: what it was told", 1e-12);
	Near(Ground::ForPlane({}, {-100.0, -100.0, 200.0, 200.0}, 1.5), 1.5, "the plane too", 1e-12);
	const std::vector<Vec3> Flat{{0.0, 0.2, 0.0}, {10.0, 0.2, 0.0}, {0.0, 0.2, 10.0}, {30.0, 0.2, 30.0}};
	Near(Ground::At(Flat, {7.0, 3.0}, 9.0), 0.2, "a flat one: its one height", 1e-9);
	Near(Ground::ForPlane(Flat, {-100.0, -100.0, 200.0, 200.0}, 9.0), 0.2, "and the plane 220 m over it", 1e-9);
	Near(Ground::At({{5.0, 2.0, 5.0}}, {80.0, 80.0}, 9.0), 2.0, "one street point is enough", 1e-9);
}

TEST(ground_plane_clears_the_hill)
{
	const std::vector<Vec3> Streets = Hill();
	const Rect All{-250.0, -250.0, 500.0, 500.0};
	const double From = Ground::ForPlane(Streets, All, 0.0);
	for (uint64_t Seed = 1; Seed <= 20; ++Seed)
	{
		const Drop::Flight F = Drop::Flight::For(All, From, Seed);
		Check(F.From.Y - 96.0 > Drop::ChuteEarliest, "over the top one still falls before the parachute opens");
		Check(F.From.Y >= Drop::Height + 48.0 - 1e-9, "never lower than over the middle street");
	}
	// Only the ground that is fought over counts, not a mountain beside it.
	Near(Ground::ForPlane(Streets, {-250.0, -250.0, 100.0, 500.0}, 0.0), 0.2 * 48.0, "the foot of the hill alone", 2.5);
}
