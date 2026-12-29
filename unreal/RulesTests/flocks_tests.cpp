// The city's pigeons (Rules/WowFlocks.h).
#include "../Source/WorldOfWarriors/Rules/WowFlocks.h"
#include "harness.h"

using namespace Harness;
using namespace Wow;

TEST(flocks_go_up_by_how_one_comes)
{
	Check(Flocks::ReachOf(0.1, false, false, false) == 0.0, "who stands still frightens nobody");
	Check(Flocks::ReachOf(1.5, false, true, false) < Flocks::ReachOf(1.5, false, false, false), "crouched, one gets nearer");
	Check(Flocks::ReachOf(6.0, true, false, false) > Flocks::ReachOf(4.0, false, false, false), "a sprint is seen from further");
}

TEST(flocks_rise_once_and_settle)
{
	Flocks::Flight F({{0, 0, 0}, {100, 0, 0}});
	Check(F.Startle({10, 0, 0}, 5.0).empty(), "too far off");
	const auto Risen = F.Startle({10, 0, 0}, Flocks::Shot);
	Check(Risen.size() == 1 && Risen[0] == 0, "the near one goes up, the far one feeds on");
	Check(!F.IsDown(0) && F.IsDown(1), "one in the air");
	F.Tick(Flocks::Up + 1.0);
	Check(F.IsDown(0) && F.Startle({0, 0, 0}, 5.0).empty(), "just down: not at once again");
	F.Tick(Flocks::Calm);
	Check(F.Startle({0, 0, 0}, 5.0).size() == 1, "calm again, and up again");
}
