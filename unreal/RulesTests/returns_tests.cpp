// How the fallen come back (Rules/WowReturns.h).
#include "../Source/WorldOfWarriors/Rules/WowReturns.h"
#include "harness.h"

using namespace Wow;

TEST(returns_never_near_or_seen)
{
	Returns::Place P;
	P.Enemy = 80.0;
	Check(Returns::Fits(P), "far off and out of sight: yes");
	P.bSeen = true;
	Check(!Returns::Fits(P), "in sight: never");
	P.bSeen = false;
	P.Enemy = Returns::Never - 0.1;
	Check(!Returns::Fits(P), "near one: never");
	Check(Returns::Never > 25.0, "with room to spare over the 25 m that are asked for");
}

TEST(returns_behind_their_own)
{
	Returns::Place Behind;
	Behind.Enemy = 70.0;
	Behind.Front = 40.0;
	Behind.Way = 60.0;
	Behind.bCovered = true;
	Returns::Place Ahead = Behind;
	Ahead.Enemy = 39.0;
	Ahead.Way = 20.0;
	Check(Returns::Worth(Behind) > Returns::Worth(Ahead), "behind the foremost man, though it is a longer walk");
	Returns::Place Far = Behind;
	Far.Enemy = 200.0;
	Far.Way = 190.0;
	Check(Returns::Worth(Behind) > Returns::Worth(Far), "not at the far end of the town");
	Returns::Place Bare = Behind;
	Bare.bCovered = false;
	Check(Returns::Worth(Behind) > Returns::Worth(Bare), "beside a wall rather than in the middle of the street");
}

TEST(returns_together)
{
	Returns::Queue Q;
	Q.Fell(1, 0, 3.0);
	Q.Step(1.0);
	Q.Fell(2, 0, 3.0);
	Q.Fell(3, 1, 3.0);
	Q.Step(2.1);
	Check(Q.Due(0).empty(), "the first waits for the one who fell a second later");
	Check(Q.Due(1).empty(), "the other side's is not due");
	Q.Step(1.0);
	Check(Q.Due(0).size() == 2, "then both come back");
	Q.Forget(1);
	Q.Forget(2);
	Check(!Q.Has(1) && Q.Count(0) == 0 && Q.Count(1) == 1, "and are off the list");
}

TEST(returns_do_not_wait_for_ever)
{
	// One falls every second and a half: nobody is held up longer than Together.
	Returns::Queue Q;
	double Longest = 0.0;
	int Id = 0;
	double Next = 0.0;
	for (int I = 0; I < 600; ++I)
	{
		Next -= 0.1;
		if (Next <= 0.0)
		{
			Next = 1.5;
			Q.Fell(++Id, 0, 3.0);
		}
		Q.Step(0.1);
		Longest = std::max(Longest, Q.Late(0));
		for (const int Back : Q.Due(0))
		{
			Q.Forget(Back);
		}
	}
	Check(Longest <= Returns::Together + 0.11, "nobody waits for the others longer than that");
}
