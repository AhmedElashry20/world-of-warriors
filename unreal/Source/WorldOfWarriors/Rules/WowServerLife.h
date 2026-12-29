// World of Warriors: one game server process, from its first player to its end, standard C++. How long
// its ticks take (what says whether a machine carries one more match), and when it should stop taking
// players and when it should end: a match's own process goes when its players have gone; one told to
// drain lets the match end first.
#pragma once

#include <array>
#include <cstddef>

namespace Wow::Servers
{

// The ticks' length in a histogram of quarter milliseconds, up to 250 ms.
class TickMeter
{
public:
	void Add(double Ms);
	int Count() const { return Total; }
	double Average() const { return Total > 0 ? Sum / Total : 0.0; }
	// The length a share of the ticks stayed under (0.95: all but one in twenty), to a quarter ms.
	double Under(double Share) const;
	double Worst() const { return Most; }
	// How many took longer than `Ms` (a tick at 60 a second has 16.7).
	int Over(double Ms) const;
	void Reset() { *this = TickMeter(); }

private:
	static constexpr double Step = 0.25;
	static constexpr std::size_t Cells = 1001;
	std::array<int, Cells> Held{};
	int Total = 0;
	double Sum = 0.0;
	double Most = 0.0;
};

// What a server says of itself, and does.
enum class Stand
{
	Open,      // takes players
	Draining,  // takes nobody new, the match goes on
	End,       // the process stops
};

struct LifeRules
{
	double FirstWait = 180.0;   // s: a match's process waits this long for its first player
	double EmptyWait = 60.0;    // s: ... and this long after the last one left (they may come back)
	double DrainMost = 900.0;   // s: a match that has not ended by itself by then is ended (Life mode has no end)
};

class ServerLife
{
public:
	// `bOneMatch`: started for one match (and ends with it); false: a server that stands always.
	explicit ServerLife(bool bInOneMatch, const LifeRules& InRules = LifeRules()) : bOneMatch(bInOneMatch), Rules(InRules) {}

	// `Dt` seconds on: how many people play, whether it was told to drain, and whether a match ended
	// (its results shown) since the last call.
	Stand Tick(double Dt, int Players, bool bDrain, bool bMatchEnded);
	Stand Now() const { return Is; }

private:
	bool bOneMatch;
	LifeRules Rules;
	Stand Is = Stand::Open;
	bool bHadPlayers = false;
	double Empty = 0.0;
	double Drained = 0.0;
};

} // namespace Wow::Servers
