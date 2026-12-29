#include "WowCalls.h"

#include <algorithm>
#include <cmath>

namespace Wow::Calls
{

namespace
{
	constexpr int Few = 60;
	constexpr double LeadFrom = 0.15;
	constexpr double LeadEvery = 12.0;
	constexpr double LastMinute = 60.0;
	constexpr int LastSeconds = 10;
	constexpr double ZoneWarn = 10.0;

	int Sign(int V) { return V > 0 ? 1 : (V < 0 ? -1 : 0); }

	Call Say(const char* Key, Tone T, const char* Sound, int N = -1)
	{
		Call C;
		C.Key = Key;
		C.Is = T;
		C.Sound = Sound;
		C.N = N;
		return C;
	}
}

std::vector<int> Caller::Marks(int Limit)
{
	if (Limit <= 5)
	{
		return {1};
	}
	return Limit <= Few ? std::vector<int>{5, 3, 1} : std::vector<int>{25, 10};
}

bool Caller::Once(const std::string& What)
{
	bool& B = Said[What];
	const bool bFirst = !B;
	B = true;
	return bFirst;
}

std::vector<Call> Caller::Look(const Now& State, double Dt)
{
	Time += Dt;
	std::vector<Call> Out;
	if (!State.bPlaying)
	{
		bHas = false;
		return Out;
	}
	if (!bHas || Was.Round != State.Round)
	{
		// Joined, or play just started: nothing before now to compare with, and marks already passed
		// are not called late.
		Said.clear();
		LeadSaid = -1.0e9;
		Led = Sign(State.Mine - State.Theirs);
		PassMarks(State);
		Was = State;
		bHas = true;
		return Out;
	}
	if (State.bBattle)
	{
		Battle(State, Out);
	}
	else
	{
		Teams(State, Out);
	}
	Was = State;
	return Out;
}

void Caller::PassMarks(const Now& State)
{
	for (const int N : Marks(State.Limit))
	{
		if (State.Limit - State.Mine <= N)
		{
			Once("mine" + std::to_string(N));
		}
		if (State.Limit - State.Theirs <= N)
		{
			Once("theirs" + std::to_string(N));
		}
	}
	if (State.Clock <= LastMinute)
	{
		Once("minute");
	}
	if (State.Foes >= 0 && State.Foes <= 1)
	{
		Once("last");
	}
}

void Caller::Teams(const Now& State, std::vector<Call>& Out)
{
	const int Gap = Sign(State.Mine - State.Theirs);
	// The lead: called when it passes from one side to the other (through a draw too).
	if (Gap != 0)
	{
		if (Led == -Gap && std::max(State.Mine, State.Theirs) >= State.Limit * LeadFrom && Time - LeadSaid >= LeadEvery)
		{
			LeadSaid = Time;
			Out.push_back(Gap > 0 ? Say("call.lead_ours", Tone::Good, "call_good") : Say("call.lead_theirs", Tone::Bad, "call_bad"));
		}
		Led = Gap;
	}
	// How few to go, each mark once a side; the nearest passed is the one said.
	for (int Side = 1; Side >= 0; --Side)
	{
		const int Has = Side == 0 ? State.Mine : State.Theirs;
		const int Had = Side == 0 ? Was.Mine : Was.Theirs;
		const int Left = State.Limit - Has;
		int Said1 = 0;
		for (const int N : Marks(State.Limit))
		{
			if (Left <= N && Left > 0 && Once((Side == 0 ? "mine" : "theirs") + std::to_string(N)))
			{
				Said1 = Left;
			}
		}
		if (Said1 > 0 && Has > Had)
		{
			Out.push_back(Side == 0 ? Say("call.near_win", Tone::Good, "call_good", Said1) : Say("call.near_loss", Tone::Bad, "call_bad", Said1));
		}
	}
	if (Was.Clock > LastMinute && State.Clock <= LastMinute && State.Clock > 0.0 && Once("minute"))
	{
		Out.push_back(Say("call.last_minute", Tone::Big, "call_big"));
	}
	const int Second = static_cast<int>(std::ceil(State.Clock));
	if (State.Clock > 0.0 && Second <= LastSeconds && Second < static_cast<int>(std::ceil(Was.Clock)))
	{
		Out.push_back(Say("", Tone::Plain, "call_tick"));
	}
	for (size_t I = 0; I < std::min(State.Flags.size(), Was.Flags.size()); ++I)
	{
		if (State.Flags[I] == Was.Flags[I] || State.Flags[I] < 0)
		{
			continue;
		}
		const bool bOurs = State.Flags[I] == 0;
		Call C = Say(bOurs ? "call.flag_ours" : "call.flag_theirs", bOurs ? Tone::Good : Tone::Bad, bOurs ? "call_good" : "call_bad");
		C.Letter = std::string(1, static_cast<char>('A' + static_cast<int>(I)));
		Out.push_back(C);
	}
	if (State.Zone >= 0 && Was.Zone >= 0)
	{
		if (State.Zone != Was.Zone)
		{
			Out.push_back(Say("call.zone_moved", Tone::Plain, "call_good"));
		}
		else if (Was.ZoneLeft > ZoneWarn && State.ZoneLeft <= ZoneWarn)
		{
			Out.push_back(Say("call.zone_moves", Tone::Plain, "call_tick", static_cast<int>(ZoneWarn)));
		}
	}
}

void Caller::Battle(const Now& State, std::vector<Call>& Out)
{
	if (State.bClosing && !Was.bClosing)
	{
		Out.push_back(Say("match.zone_banner_closing", Tone::Bad, "call_bad"));
	}
	if (State.Foes == 1 && Once("last"))
	{
		Out.push_back(Say("call.last_foe", Tone::Big, "call_big"));
	}
}

}  // namespace Wow::Calls
