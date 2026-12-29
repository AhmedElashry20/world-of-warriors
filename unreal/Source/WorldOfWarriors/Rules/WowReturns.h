// World of Warriors: how the fallen come back in a match with respawns, standard C++. Never beside an
// enemy nor where one could see them step in: those of a side who fell about the same time come back
// together, behind their own men, and have a moment to look round before anyone may shoot them.
// The scores are the test bed's (scenes/range/zone_starts.gd): the walk to the fight against the
// distance from the nearest enemy.
#pragma once

#include <vector>

namespace Wow::Returns
{

// Nearer an enemy than this nobody comes back, whatever else is wrong with the other places.
constexpr double Never = 32.0;
// Further off than this another metre is worth nothing; past it the walk decides.
constexpr double Safe = 60.0;
// A metre of the way to the fight against a metre of distance from the nearest enemy.
constexpr double Walk = 0.35;
// Those due within this many seconds of the first one wait for each other.
constexpr double Together = 2.5;
// A place in front of one's own foremost man costs this much, and one with nothing beside it to stand
// against this.
constexpr double InFront = 40.0;
constexpr double Bare = 6.0;
// Room between two who come back together, and how far apart they may be.
constexpr double Room = 2.2;
constexpr double Reach = 18.0;
// Seconds nobody may hurt one who has just come back (nor he anybody).
constexpr double Ready = 1.5;
// Nobody waits longer than this for the best kind of place: past it any that is out of sight will do.
constexpr double Patience = 6.0;

struct Place
{
	double Enemy = 1e9;    // metres to the nearest living enemy
	double Front = 1e9;    // metres from its own foremost living man to his nearest enemy
	double Way = 0.0;      // metres to where the fight is
	bool bSeen = false;    // some enemy has a clear line to it
	bool bCovered = false; // something to stand against
};

// Whether anybody may come back there at all.
bool Fits(const Place& P);
// The higher the better.
double Worth(const Place& P);

// Who is down and when they may come back.
class Queue
{
public:
	void Fell(int Id, int Side, double Wait);
	void Forget(int Id);
	void Clear() { Down.clear(); }
	void Step(double Dt);
	bool Has(int Id) const;
	int Count(int Side) const;
	// Those of `Side` to be brought back now, together (none: not yet). They stay here until Forget: a
	// place may not be found at once.
	std::vector<int> Due(int Side) const;
	// How long the first of them has waited past his time.
	double Late(int Side) const;

private:
	struct Man
	{
		int Id;
		int Side;
		double Left;
	};
	std::vector<Man> Down;
};

} // namespace Wow::Returns
