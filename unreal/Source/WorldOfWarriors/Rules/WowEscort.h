// World of Warriors: Life mode's caravan escort, standard C++ (the server runs it). A character
// takes a caravan at its post; the caravan rolls along its route at a walking pace while its escort
// keeps near it (it stops when the escort falls behind, and the job is lost after LeashSeconds
// away); raiders come in waves along the way and harm the caravan while they are at it; it arrives
// (paid once, under a pay id of the character, the day and the day's slot, the same on every
// server) or is lost (the caravan destroyed, the escort dead or gone).
// The escorts are data (Content/Data/Escorts.csv, from data/life/escorts.json).
#pragma once

#include "WowRules.h"

#include <cstdint>
#include <string>
#include <vector>

namespace Wow::Escort
{

struct Def
{
	std::string Id;
	std::string Route;          // the route's name in the level (AWowCaravanRoute::Route)
	std::int64_t Pay = 0;
	double Xp = 0.0;
	double Speed = 1.6;         // m/s
	double Health = 400.0;      // the caravan's
	int Waves = 2;              // raids along the way (evenly spaced)
	int RaidersPerWave = 3;
	double RaidRange = 6.0;     // m: a raider this near harms the caravan
	double RaidDamagePerSec = 4.0;
	double Leash = 35.0;        // m: the escort keeps within this of the caravan
	double LeashSeconds = 45.0; // away longer: lost
};

// Playable: an id and a route, pay and xp >= 0, positive speed, health, range, damage, leash,
// 0..5 waves of 1..8 raiders.
bool Valid(const Def& D);

enum class Result
{
	None,
	Started,
	Busy,       // one job at a time
	DoneToday,  // the day's escorts done (or started: EscortStartsPerDay, so raids are not farmed)
	Wave,       // raiders come now (Raiders of them)
	Arrived,    // in: pay it
	Lost,       // the caravan destroyed, or the escort away too long, dead or gone
};

struct Event
{
	Result R = Result::None;
	std::string Key;  // the toast
	int Raiders = 0;
	int Wave = 0;     // which (0 ..)
	std::int64_t Pay = 0;
	double Xp = 0.0;
	int Day = -1;     // arrived: the day and the day's slot (for PayId)
	int Slot = -1;
};

// The id an escort is paid under ("escort:<16 hex>").
std::string PayId(const std::string& CharacterId, int Day, int Slot);

class Run
{
public:
	bool Active() const { return !EscortId.empty(); }
	const std::string& Escort() const { return EscortId; }
	// Metres along the route, and its length.
	double Along() const { return Pos; }
	double Length() const { return Len; }
	double CaravanHealth() const { return Hp; }
	bool Moving() const { return bMoving; }
	const Def& Definition() const { return D; }
	int DoneOn(int Day) const { return Day == DoneDay ? Done : 0; }
	int StartedOn(int Day) const { return Day == StartDay ? Starts : 0; }

	// Takes `D` on a route `RouteLength` m long (> 0), on `Day`.
	Event Start(const Def& D, double RouteLength, int Day, const Balance& B);
	// A step of `Dt` s: how far the escort is from the caravan (m), how many raiders are within
	// RaidRange of it, and whether the escort is alive. The events in order (a wave, then the end).
	std::vector<Event> Step(double Dt, double EscortDistance, int RaidersNear, bool bEscortAlive, int Day);
	// The escort left (a logout) or died outside a step: lost.
	Event Abandon();

	// The day's counts, saved with the character (a running escort is not: it ends with the server).
	struct Counts
	{
		int DoneDay = -1;
		int Done = 0;
		int StartDay = -1;
		int Starts = 0;
	};
	Counts GetCounts() const { return {DoneDay, Done, StartDay, Starts}; }
	void SetCounts(const Counts& C)
	{
		DoneDay = C.DoneDay;
		Done = C.Done;
		StartDay = C.StartDay;
		Starts = C.Starts;
	}

private:
	Event End(Result R, const char* Key);
	std::string EscortId;
	Def D;
	double Len = 0.0;
	double Pos = 0.0;
	double Hp = 0.0;
	double Away = 0.0;
	int NextWave = 0;
	bool bMoving = false;
	int DoneDay = -1;
	int Done = 0;
	int StartDay = -1;
	int Starts = 0;
};

} // namespace Wow::Escort
