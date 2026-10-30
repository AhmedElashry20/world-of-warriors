// Life mode's jobs: a delivery taken at one place, handed over at another in time, paid once under
// its run's id; late, cancelled; a death loses the parcel; a day's limit; the parcel weighs.
#include "../Source/WorldOfWarriors/Rules/WowJobs.h"
#include "harness.h"

#include <cmath>
#include <limits>

using namespace Wow;
using namespace Wow::Jobs;

namespace
{
bool Same(double A, double B)
{
	return std::abs(A - B) < 1e-9;
}

std::vector<Def> Board()
{
	return {
		{"camp_to_village", "camp", "village", 120, 60.0, 3.0, 8.0},
		{"camp_to_oasis", "camp", "oasis", 200, 90.0, 5.0, 12.0},
		{"village_to_camp", "village", "camp", 110, 55.0, 3.0, 6.0},
	};
}

Character Fresh()
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	C.Supplies.clear();
	return C;
}
}

TEST(jobs_valid_and_offer)
{
	const auto All = Board();
	for (const Def& D : All)
	{
		Check(Valid(D), "the board's jobs are valid");
	}
	Check(!Valid({"x", "camp", "camp", 1, 1.0, 1.0, 1.0}), "the same place both ends: not a delivery");
	Check(!Valid({"x", "camp", "village", -1, 1.0, 1.0, 1.0}), "no negative pay");
	Check(!Valid({"x", "camp", "village", 1, 1.0, 0.0, 1.0}), "some time to do it");
	Check(!Valid({"x", "camp", "village", 1, std::numeric_limits<double>::quiet_NaN(), 1.0, 1.0}), "no NaN");
	Check(!Valid({"", "camp", "village", 1, 1.0, 1.0, 1.0}), "an id");
	Check(Offer(All, "well", 0, 0) == nullptr, "nothing starts at the well");
	const Def* A = Offer(All, "camp", 0, 0);
	const Def* Bb = Offer(All, "camp", 0, 1);
	Check(A && Bb && A != Bb && A->From == "camp" && Bb->From == "camp", "the camp's jobs in turn");
	Check(Offer(All, "camp", 1, 0) == Bb, "and another first tomorrow");
	Check(Offer(All, "camp", -3, 0) != nullptr, "a day before the calendar's start still offers");
}

TEST(jobs_deliver_once_in_time)
{
	const Balance B;
	Character C = Fresh();
	Run R;
	const auto All = Board();
	const double Kg0 = Vitals::LoadKg(C);
	Outcome T = R.Take(C, All[0], 10.0, 0, "job:aa", B);
	Check(T.R == Result::Taken && T.Key == "toast.job_taken" && T.Place == "village" && Same(T.Hours, 3.0), "taken, to the village, 3 h");
	Check(R.Active() && R.To() == "village" && Same(R.Deadline(), 13.0), "carried until 13:00");
	Check(Same(Vitals::LoadKg(C) - Kg0, 8.0), "the parcel weighs in the load");
	Check(R.Take(C, All[1], 10.5, 0, "job:bb", B).R == Result::Busy, "one parcel at a time");
	Check(R.Instance() == "job:aa", "the run keeps its id");
	Check(R.Deliver(C, "oasis", 11.0, 0).R == Result::None && R.Active(), "the wrong place: nothing");
	const Outcome D = R.Deliver(C, "village", 12.9, 0);
	Check(D.R == Result::Delivered && D.Instance == "job:aa" && D.Pay == 120 && Same(D.Xp, 60.0), "handed over: paid under its id");
	Check(!R.Active() && Same(Vitals::LoadKg(C), Kg0), "nothing carried after");
	Check(R.Deliver(C, "village", 13.0, 0).R == Result::None, "and not paid twice");
	Check(R.DoneOn(0) == 1 && R.DoneOn(1) == 0, "counted for the day");
	Check(R.Take(C, All[0], 14.0, 0, "", B).R == Result::None, "a run needs an id");
}

TEST(jobs_late_lost_and_day_limit)
{
	Balance B;
	Character C = Fresh();
	Run R;
	const auto All = Board();
	R.Take(C, All[0], 10.0, 0, "job:1", B);
	Check(R.Check(C, 13.0).R == Result::None && R.Active(), "on the deadline: still in time");
	const Outcome E = R.Check(C, 13.01);
	Check(E.R == Result::Expired && E.Key == "toast.job_expired" && !R.Active() && Same(C.JobKg, 0.0), "late: cancelled, the parcel gone");
	R.Take(C, All[0], 14.0, 0, "job:2", B);
	Check(R.Deliver(C, "village", 20.0, 0).R == Result::Expired, "handing over late is not paid");
	R.Take(C, All[0], 20.0, 0, "job:3", B);
	const Outcome L = R.Lose(C);
	Check(L.R == Result::Lost && L.Key == "toast.job_lost" && !R.Active() && Same(C.JobKg, 0.0), "a death loses it");
	Check(R.Lose(C).R == Result::None, "nothing more to lose");
	R.Take(C, All[0], 0.0, 0, "job:nan", B);
	Check(R.Check(C, std::numeric_limits<double>::quiet_NaN()).R == Result::Expired, "a NaN clock cancels, never pays");
	B.JobsPerDay = 2.0;
	Run Day;
	for (int I = 0; I < 2; ++I)
	{
		Day.Take(C, All[0], 1.0, 5, "job:d" + std::to_string(I), B);
		Check(Day.Deliver(C, "village", 2.0, 5).R == Result::Delivered, "within the day's limit");
	}
	Check(Day.Take(C, All[0], 3.0, 5, "job:d3", B).R == Result::DoneToday, "the day's jobs done");
	Check(Day.Take(C, All[0], 30.0, 6, "job:d4", B).R == Result::Taken, "tomorrow again");
}
