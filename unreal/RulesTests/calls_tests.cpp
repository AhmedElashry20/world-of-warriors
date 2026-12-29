// The calls of a match (the Godot test bed's cases for match_calls.gd that this client can meet).
#include "../Source/WorldOfWarriors/Rules/WowCalls.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Calls;

namespace
{
	Now Match(int Mine, int Theirs, double Clock = 300.0, int Limit = 30)
	{
		Now N;
		N.bPlaying = true;
		N.Round = 1;
		N.Mine = Mine;
		N.Theirs = Theirs;
		N.Clock = Clock;
		N.Limit = Limit;
		return N;
	}

	std::string Said(const std::vector<Call>& C)
	{
		std::string Out;
		for (const Call& K : C)
		{
			Out += (Out.empty() ? "" : " ") + (K.Key.empty() ? K.Sound : K.Key) + (K.N >= 0 ? "=" + std::to_string(K.N) : "") + K.Letter;
		}
		return Out;
	}
}

TEST(calls_lead)
{
	Caller C;
	Eq(Said(C.Look(Match(0, 0), 1.0)), "", "the first look says nothing");
	Eq(Said(C.Look(Match(3, 5), 1.0)), "", "a first lead is no change of it");
	Eq(Said(C.Look(Match(5, 5), 1.0)), "", "a draw");
	Eq(Said(C.Look(Match(6, 5), 1.0)), "call.lead_ours", "through a draw to us");
	Eq(Said(C.Look(Match(6, 8), 1.0)), "", "not again so soon");
	Eq(Said(C.Look(Match(9, 8), 20.0)), "call.lead_ours", "later: said");
	Eq(Said(C.Look(Match(9, 11), 20.0)), "call.lead_theirs", "and theirs");
}

TEST(calls_marks_and_clock)
{
	Caller C;
	C.Look(Match(20, 10), 1.0);
	Eq(Said(C.Look(Match(25, 10), 1.0)), "call.near_win=5", "five to go");
	Eq(Said(C.Look(Match(26, 10), 1.0)), "", "once");
	Eq(Said(C.Look(Match(29, 10), 1.0)), "call.near_win=1", "two marks passed at once: the nearest");
	Eq(Said(C.Look(Match(29, 27), 1.0)), "call.near_loss=3", "theirs");
	Eq(Said(C.Look(Match(29, 27, 59.5), 1.0)), "call.last_minute", "the last minute");
	C.Look(Match(29, 27, 10.4), 1.0);
	Eq(Said(C.Look(Match(29, 27, 9.8), 0.5)), "call_tick", "the last seconds tick");
	Check(Caller::Marks(200).front() == 25 && Caller::Marks(30).front() == 5, "marks by the score to win");
	// Joined late: what has passed is not called.
	Caller Late;
	Late.Look(Match(27, 5, 30.0), 1.0);
	Eq(Said(Late.Look(Match(27, 5, 29.0), 1.0)), "", "nothing late");
}

TEST(calls_objectives)
{
	Caller C;
	Now N = Match(0, 0, 500.0, 200);
	N.Flags = {-1, -1, -1};
	C.Look(N, 1.0);
	N.Flags = {0, -1, 1};
	Eq(Said(C.Look(N, 1.0)), "call.flag_oursA call.flag_theirsC", "flags taken");
	Caller H;
	Now Z = Match(0, 0, 500.0, 250);
	Z.Zone = 0;
	Z.ZoneLeft = 12.0;
	H.Look(Z, 1.0);
	Z.ZoneLeft = 9.5;
	Eq(Said(H.Look(Z, 1.0)), "call.zone_moves=10", "about to move");
	Z.Zone = 1;
	Z.ZoneLeft = 60.0;
	Eq(Said(H.Look(Z, 1.0)), "call.zone_moved", "moved");
}

TEST(calls_battle)
{
	Caller C;
	Now N = Match(0, 0, 900.0, 1000);
	N.bBattle = true;
	N.Foes = 4;
	C.Look(N, 1.0);
	N.bClosing = true;
	Eq(Said(C.Look(N, 1.0)), "match.zone_banner_closing", "the circle closes");
	N.Foes = 1;
	Eq(Said(C.Look(N, 1.0)), "call.last_foe", "one left");
	Eq(Said(C.Look(N, 1.0)), "", "once");
	N.bPlaying = false;
	Eq(Said(C.Look(N, 1.0)), "", "over");
}
