// Life mode's caravan escort: it rolls while the escort is near, waits when behind, is lost after
// the leash time; raids come at even points; raiders at it harm it; it arrives (paid once, a pay
// id the same everywhere) within the day's limit.
#include "../Source/WorldOfWarriors/Rules/WowEscort.h"
#include "harness.h"

#include <cmath>
#include <limits>

using namespace Wow;
using namespace Wow::Escort;

namespace
{
Def Caravan()
{
	Def D;
	D.Id = "camp_to_oasis";
	D.Route = "camp_oasis";
	D.Pay = 400;
	D.Xp = 150.0;
	return D;
}
}

TEST(escort_valid_and_start)
{
	const Balance B;
	Check(Valid(Caravan()), "the caravan is valid");
	Def Bad = Caravan();
	Bad.Waves = 9;
	Check(!Valid(Bad), "at most five raids");
	Bad = Caravan();
	Bad.Speed = std::numeric_limits<double>::quiet_NaN();
	Check(!Valid(Bad), "no NaN");
	Run R;
	Check(R.Start(Caravan(), 0.5, 0, B).R == Result::None && !R.Active(), "a route needs some length");
	Check(R.Start(Caravan(), 300.0, 0, B).R == Result::Started && R.Active(), "started");
	Check(R.Start(Caravan(), 300.0, 0, B).R == Result::Busy, "one at a time");
}

TEST(escort_rolls_raids_and_arrives)
{
	const Balance B;
	Run R;
	const Def D = Caravan();
	R.Start(D, 300.0, 2, B);
	int Waves = 0;
	Event Arrived;
	for (int I = 0; I < 3000 && R.Active(); ++I)
	{
		for (const Event& E : R.Step(0.1, 10.0, 0, true, 2))
		{
			if (E.R == Result::Wave)
			{
				Check(E.Raiders == D.RaidersPerWave && E.Wave == Waves, "a wave of raiders, in order");
				++Waves;
			}
			if (E.R == Result::Arrived)
			{
				Arrived = E;
			}
		}
	}
	Check(Waves == D.Waves, "every raid came");
	Check(Arrived.R == Result::Arrived && Arrived.Pay == 400 && Arrived.Day == 2 && Arrived.Slot == 0, "arrived: paid, the day's first");
	Check(!R.Active() && R.DoneOn(2) == 1, "done, counted");
	Check(R.Step(0.1, 10.0, 0, true, 2).empty(), "nothing after");
	Check(PayId("c1", 2, 0) == PayId("c1", 2, 0) && PayId("c1", 2, 0) != PayId("c1", 2, 1), "the pay id: the same everywhere, one per slot");
	Check(PayId("c1", 2, 0).compare(0, 7, "escort:") == 0, "escort:<hex>");
}

TEST(escort_waits_leash_harm_and_limit)
{
	Balance B;
	Run R;
	const Def D = Caravan();
	R.Start(D, 300.0, 0, B);
	R.Step(1.0, 10.0, 0, true, 0);
	const double At = R.Along();
	R.Step(1.0, 80.0, 0, true, 0);
	Check(R.Along() == At && !R.Moving() && R.Active(), "the escort behind: it waits");
	R.Step(1.0, 10.0, 0, true, 0);
	Check(R.Along() > At, "caught up: on again");
	std::vector<Event> E;
	for (int I = 0; I < 50 && R.Active(); ++I)
	{
		E = R.Step(1.0, 200.0, 0, true, 0);
	}
	Check(!R.Active() && !E.empty() && E.back().Key == "toast.escort_left_behind", "too long behind: lost");
	R.Start(D, 300.0, 0, B);
	for (int I = 0; I < 200 && R.Active(); ++I)
	{
		E = R.Step(1.0, 10.0, 4, true, 0);  // four raiders at it, 16 a second
	}
	Check(!R.Active() && E.back().Key == "toast.escort_destroyed" && R.CaravanHealth() == 0.0, "raided to pieces: lost");
	R.Start(D, 300.0, 0, B);
	E = R.Step(0.1, 10.0, 0, false, 0);
	Check(E.size() == 1 && E[0].R == Result::Lost, "the escort dead: lost");
	R.Start(D, 300.0, 0, B);
	Check(R.Abandon().R == Result::Lost && !R.Active() && R.Abandon().R == Result::None, "a logout: lost, once");
	Check(R.Step(std::numeric_limits<double>::quiet_NaN(), 10.0, 0, true, 0).empty(), "a NaN step does nothing");
	B.EscortsPerDay = 1.0;
	Run L;
	L.Start(D, 10.0, 5, B);
	for (int I = 0; I < 100 && L.Active(); ++I)
	{
		L.Step(1.0, 1.0, 0, true, 5);
	}
	Check(L.DoneOn(5) == 1 && L.Start(D, 10.0, 5, B).R == Result::DoneToday, "the day's escorts done");
	Check(L.Start(D, 10.0, 6, B).R == Result::Started, "tomorrow again");
	Balance Few;
	Few.EscortStartsPerDay = 2.0;
	Run S;
	for (int I = 0; I < 2; ++I)
	{
		Check(S.Start(D, 300.0, 9, Few).R == Result::Started && S.Abandon().R == Result::Lost, "started and lost");
	}
	Check(S.Start(D, 300.0, 9, Few).R == Result::DoneToday && S.StartedOn(9) == 2, "the day's starts used up");
}
