// One game server process: its ticks' length and its end (Rules/WowServerLife).
#include "harness.h"

#include "../Source/WorldOfWarriors/Rules/WowServerLife.h"

#include <limits>

using namespace Wow::Servers;

TEST(server_ticks_measured)
{
	TickMeter M;
	Near(M.Under(0.95), 0.0, "no ticks yet");
	for (int I = 0; I < 95; ++I)
	{
		M.Add(4.1);
	}
	for (int I = 0; I < 5; ++I)
	{
		M.Add(20.0);
	}
	Check(M.Count() == 100, "every tick counted");
	Near(M.Average(), (95 * 4.1 + 5 * 20.0) / 100.0, "the average");
	Near(M.Under(0.95), 4.25, "nineteen in twenty stayed under a quarter-ms step");
	Near(M.Under(0.99), 20.0, "and all but one in a hundred under the longest");
	Near(M.Worst(), 20.0, "the longest");
	Check(M.Over(16.7) == 5, "the late ones");
	M.Add(std::numeric_limits<double>::quiet_NaN());
	M.Add(-3.0);
	Check(M.Count() == 100, "a clock that went wrong is not a tick");
	M.Add(5000.0);
	Near(M.Under(1.0), 250.25, "past the end of the histogram", 1e-6);
	Near(M.Worst(), 5000.0, "the longest as it was");
	M.Reset();
	Check(M.Count() == 0 && M.Worst() == 0.0, "afresh");
}

TEST(server_a_matchs_own_process_ends_with_it)
{
	ServerLife L(true);
	Check(L.Tick(100.0, 0, false, false) == Stand::Open, "waits for the first player");
	Check(L.Tick(100.0, 0, false, false) == Stand::End, "nobody came");
	ServerLife M(true);
	M.Tick(100.0, 0, false, false);
	Check(M.Tick(1.0, 3, false, false) == Stand::Open, "they came");
	Check(M.Tick(1.0, 3, false, true) == Stand::Open, "another round while they stay");
	Check(M.Tick(50.0, 0, false, false) == Stand::Open, "all gone: a moment for one who lost the line");
	Check(M.Tick(1.0, 1, false, false) == Stand::Open, "and one came back");
	Check(M.Tick(50.0, 0, false, false) == Stand::Open, "counted from the last to leave");
	Check(M.Tick(11.0, 0, false, false) == Stand::End, "ended");
	Check(M.Tick(1.0, 5, false, false) == Stand::End, "an end is an end");
}

TEST(server_that_stands_always)
{
	ServerLife L(false);
	Check(L.Tick(1e6, 0, false, false) == Stand::Open, "empty is no matter");
	Check(L.Tick(1.0, 0, true, false) == Stand::End, "drained while empty: at once");
}

TEST(server_drained_lets_the_match_end)
{
	ServerLife L(true);
	L.Tick(1.0, 8, false, false);
	Check(L.Tick(1.0, 8, true, false) == Stand::Draining, "nobody new, the match goes on");
	Check(L.Tick(1.0, 8, false, false) == Stand::Open, "told to go on after all");
	Check(L.Tick(300.0, 8, true, false) == Stand::Draining, "still playing");
	Check(L.Tick(1.0, 8, true, true) == Stand::End, "the match over: ended");
	ServerLife N(false);
	N.Tick(1.0, 8, true, false);
	Check(N.Tick(898.0, 8, true, false) == Stand::Draining, "a world with no end is given a quarter of an hour");
	Check(N.Tick(2.0, 8, true, false) == Stand::End, "and no more");
}
