// World of Warriors: what is called out as a match builds to its end (standard C++; the Godot test
// bed's core/match/match_calls.gd): who took the lead, how few are left to win, the last minute, the
// last seconds, a flag taken or lost, the hardpoint about to move, a battle's last ones and its
// circle. Worked out on each machine from the state the server already sends. A picture of the match
// in, the calls out.
#pragma once

#include <map>
#include <string>
#include <vector>

namespace Wow::Calls
{

enum class Tone : int { Plain, Good, Bad, Big };

struct Call
{
	std::string Key;     // the words' key (empty: only a sound)
	int N = -1;          // {n} in them (-1: none)
	std::string Letter;  // {l}: a flag's
	Tone Is = Tone::Plain;
	std::string Sound;   // call_good, call_bad, call_big, call_tick
};

// The match as this machine sees it now. Sides: 0 ours, 1 theirs, -1 nobody.
struct Now
{
	bool bPlaying = false;
	int Round = 0;
	double Clock = 0.0;
	int Mine = 0;
	int Theirs = 0;
	int Limit = 0;
	std::vector<int> Flags;     // each flag's side
	int Zone = -1;              // the hardpoint's place in its round (-1: not this mode)
	double ZoneLeft = 0.0;      // seconds until it moves
	bool bBattle = false;       // the battle: no score, the last side standing
	int Foes = -1;              // enemies still up in it
	bool bClosing = false;      // its circle is closing
};

class Caller
{
public:
	std::vector<Call> Look(const Now& State, double Dt);
	// The marks "n to go" is said at, for a match won at `Limit`.
	static std::vector<int> Marks(int Limit);

private:
	void PassMarks(const Now& State);
	void Teams(const Now& State, std::vector<Call>& Out);
	void Battle(const Now& State, std::vector<Call>& Out);
	bool Once(const std::string& What);

	bool bHas = false;
	Now Was;
	int Led = 0;
	double Time = 0.0;
	double LeadSaid = -1.0e9;
	std::map<std::string, bool> Said;
};

}  // namespace Wow::Calls
