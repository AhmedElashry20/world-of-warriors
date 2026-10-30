// World of Warriors: Life mode's jobs, standard C++ (the server runs them; nothing here trusts a
// client). The first job is a delivery: take a parcel at one place, hand it over at another before
// a deadline (in-game hours), and be paid once.
// - The jobs are data (Content/Data/Jobs.csv, from data/life/jobs.json): where from, where to,
//   the pay, the experience, the hours allowed and the parcel's weight.
// - A character carries one parcel at a time; it counts in the load (Character::JobKg).
// - The pay and the experience are sent under PayId (the character, the day, the day's slot), the
//   same on every server: a retry is a duplicate, a run is never paid twice, and the day's limit
//   holds across servers.
// - Late, the run is cancelled (no pay). A death loses the parcel.
// - At most Balance::JobsPerDay finished per in-game day.
#pragma once

#include "WowRules.h"

#include <cstdint>
#include <string>
#include <vector>

namespace Wow::Jobs
{

struct Def
{
	std::string Id;
	std::string From;  // the place it is taken at (a job point's name)
	std::string To;    // the place it is handed over at
	std::int64_t Pay = 0;
	double Xp = 0.0;
	double Hours = 0.0;  // in-game hours allowed
	double WeightKg = 0.0;
};

// Whether a definition can be played: an id, two different places, pay and xp >= 0, hours > 0,
// weight >= 0 (and none of them NaN).
bool Valid(const Def& D);

// The job `Point` offers a character today: its jobs taken in turn by the day and how many it has
// done today (nullptr: none start here).
const Def* Offer(const std::vector<Def>& All, const std::string& Point, int Day, int DoneToday);

enum class Result
{
	None,       // nothing happened
	Taken,      // the parcel is carried
	Busy,       // one parcel at a time
	DoneToday,  // the day's jobs are done
	Delivered,  // handed over in time: pay it
	Expired,    // too late: cancelled
	Lost,       // the parcel is gone (a death)
};

struct Outcome
{
	Result R = Result::None;
	std::string Key;       // the toast
	std::string Instance;  // the run's id (pay it under this one)
	std::string Place;     // where it goes
	std::int64_t Pay = 0;
	double Xp = 0.0;
	double Hours = 0.0;    // given on taking
	int Day = -1;          // delivered: the in-game day and which of its deliveries (0 ..)
	int Slot = -1;
};

// The id a delivery is paid under: the character, the day and which of the day's deliveries it is.
// The same on every server, so the day's limit holds across them (the backend answers "duplicate"
// to a ninth paid on another server).
std::string PayId(const std::string& CharacterId, int Day, int Slot);

// One character's job: what it carries, until when, and its day's count.
class Run
{
public:
	bool Active() const { return !JobId.empty(); }
	const std::string& Job() const { return JobId; }
	const std::string& To() const { return Dest; }
	const std::string& Instance() const { return Inst; }
	double Deadline() const { return Until; }
	double Weight() const { return Kg; }
	int DoneOn(int Day) const { return Day == DoneDay ? Done : 0; }

	// Takes `D` at `Now` (absolute in-game hours; `Day` the in-game day), its id `Instance`
	// (unique: the caller names it). The parcel's weight goes on `C`.
	Outcome Take(Character& C, const Def& D, double Now, int Day, const std::string& Instance, const Balance& B);
	// At `Point` at `Now`: handed over if it is the place and in time.
	Outcome Deliver(Character& C, const std::string& Point, double Now, int Day);
	// Each tick: cancelled once `Now` passes the deadline.
	Outcome Check(Character& C, double Now);
	// The body died: the parcel is lost.
	Outcome Lose(Character& C);

	// Everything of it, to save with the character and restore on another server.
	struct Saved
	{
		std::string JobId, Dest, Inst;
		double Until = 0.0;
		std::int64_t Pay = 0;
		double Xp = 0.0;
		double Kg = 0.0;
		int DoneDay = -1;
		int Done = 0;
	};
	Saved Save() const;
	// (A parcel's weight goes back on the load by the caller: Character::JobKg.)
	void Restore(const Saved& S);

private:
	void Clear(Character& C);
	std::string JobId;
	std::string Dest;
	std::string Inst;
	double Until = 0.0;
	std::int64_t Pay = 0;
	double Xp = 0.0;
	double Kg = 0.0;
	int DoneDay = -1;
	int Done = 0;
};

} // namespace Wow::Jobs
