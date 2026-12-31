// The houses' doors (Rules/WowDoor.h): which one Use takes, whom one opens before, when it may shut, how it swings,
// and the hand that pushes it.
#include "../Source/WorldOfWarriors/Rules/WowDoor.h"
#include "harness.h"

using namespace Harness;
using namespace Wow;

namespace
{
	Door::Ways Three()
	{
		Door::Ways W;
		W.Set({{0, 0, 0}, {3.0, 0, 0}, {-3.9, 3.2, -3.9}});
		return W;
	}
}

TEST(door_the_nearest_within_reach)
{
	const Door::Ways W = Three();
	Check(W.Near({1.0, 0, 0}) == 0, "the nearer of two");
	Check(W.Near({1.6, 0, 0}) == 1, "and past the middle the other");
	Check(W.Near({0, 0, 1.79}) == 0 && W.Near({0, 0, 1.81}) == -1, "1.8 m and no further");
	Check(W.Near({-3.9, 3.0, -3.9}) == 2 && W.Near({-3.9, 0.0, -3.9}) == -1, "not the one on the floor above");
	Check(W.Near({-0.1, 0, -0.1}) == 0, "across the edge of a square");
	Check(Door::Ways().Near({0, 0, 0}) == -1, "a map without doors");
}

TEST(door_opened_before_whom_walks_into_it)
{
	const Door::Ways W = Three();
	Check(W.Before({0, 0, 1.2}, {0, 0, -1.5}) == 0, "on his way in");
	Check(W.Before({0, 0, 1.2}, {0, 0, 1.5}) == -1, "going away");
	Check(W.Before({0, 0, 1.2}, {2.0, 0, 0}) == -1, "passing along the wall");
	Check(W.Before({0, 0, 1.2}, {0, 0, 0}) == -1, "standing");
	Check(W.Before({0, 0, 1.4}, {0, 0, -1.5}) == -1, "too far yet");
	Check(W.Before({0, 0, 0.1}, {0, 0, 1.5}) == 0, "in the doorway already");
}

TEST(door_not_shut_on_anybody)
{
	Check(Door::MayShut({0, 0, 0}, {}), "nobody there");
	Check(!Door::MayShut({0, 0, 0}, {{0.3, 0, 0.3}}), "one in the doorway");
	Check(Door::MayShut({0, 0, 0}, {{0.5, 0, 0.5}, {0.0, 3.2, 0.0}}), "beside it, and one upstairs");
}

TEST(door_swings_and_the_hand_comes_back)
{
	Check(Door::Swung(-1.0) == 0.0 && Door::Swung(Door::SwingTime) == 1.0 && Door::Swung(9.0) == 1.0, "from shut to open");
	double Last = 0.0;
	for (double T = 0.0; T <= Door::SwingTime; T += 0.01)
	{
		Check(Door::Swung(T) >= Last, "never back");
		Last = Door::Swung(T);
	}
	Check(Door::Pushed(0.2) > 0.99, "the hand is on it");
	Check(Door::Pushed(0.0) == 0.0 && Door::Pushed(Door::PushTime + 0.01) == 0.0 && Door::Pushed(-1.0) == 0.0, "and off it before and after");
}
