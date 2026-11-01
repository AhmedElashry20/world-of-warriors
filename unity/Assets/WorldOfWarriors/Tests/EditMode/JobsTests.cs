// Life mode's jobs in Unity: a delivery taken at one place, handed over at another in time, paid once
// under its run's id; late, cancelled; a death loses the parcel; a day's limit; the parcel weighs.
// The same checks as the Unreal rules' unreal/RulesTests/jobs_tests.cpp, the same numbers and check
// messages. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Jobs;

    public class JobsTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        static bool Same(double a, double b) => Math.Abs(a - b) < 1e-9;

        static List<Def> Board() => new List<Def>
        {
            new Def("camp_to_village", "camp", "village", 120, 60.0, 3.0, 8.0),
            new Def("camp_to_oasis", "camp", "oasis", 200, 90.0, 5.0, 12.0),
            new Def("village_to_camp", "village", "camp", 110, 55.0, 3.0, 6.0),
        };

        static Character Fresh()
        {
            var b = new Balance();
            Character c = Character.New(Character.DefaultAttributes(b), b);
            c.Supplies.Clear();
            return c;
        }

        [Test]
        public void JobsValidAndOffer()
        {
            var all = Board();
            foreach (Def d in all)
            {
                Check(Valid(d), "the board's jobs are valid");
            }
            Check(!Valid(new Def("x", "camp", "camp", 1, 1.0, 1.0, 1.0)), "the same place both ends: not a delivery");
            Check(!Valid(new Def("x", "camp", "village", -1, 1.0, 1.0, 1.0)), "no negative pay");
            Check(!Valid(new Def("x", "camp", "village", 1, 1.0, 0.0, 1.0)), "some time to do it");
            Check(!Valid(new Def("x", "camp", "village", 1, double.NaN, 1.0, 1.0)), "no NaN");
            Check(!Valid(new Def("", "camp", "village", 1, 1.0, 1.0, 1.0)), "an id");
            Check(Offer(all, "well", 0, 0) == null, "nothing starts at the well");
            Def a = Offer(all, "camp", 0, 0);
            Def bb = Offer(all, "camp", 0, 1);
            Check(a != null && bb != null && a != bb && a.From == "camp" && bb.From == "camp", "the camp's jobs in turn");
            Check(Offer(all, "camp", 1, 0) == bb, "and another first tomorrow");
            Check(Offer(all, "camp", -3, 0) != null, "a day before the calendar's start still offers");
        }

        [Test]
        public void JobsDeliverOnceInTime()
        {
            var b = new Balance();
            Character c = Fresh();
            var r = new Run();
            var all = Board();
            double kg0 = Vitals.LoadKg(c);
            Outcome t = r.Take(c, all[0], 10.0, 0, "job:aa", b);
            Check(t.R == Result.Taken && t.Key == "toast.job_taken" && t.Place == "village" && Same(t.Hours, 3.0), "taken, to the village, 3 h");
            Check(r.Active() && r.To() == "village" && Same(r.Deadline(), 13.0), "carried until 13:00");
            Check(Same(Vitals.LoadKg(c) - kg0, 8.0), "the parcel weighs in the load");
            Check(r.Take(c, all[1], 10.5, 0, "job:bb", b).R == Result.Busy, "one parcel at a time");
            Check(r.Instance() == "job:aa", "the run keeps its id");
            Check(r.Deliver(c, "oasis", 11.0, 0).R == Result.None && r.Active(), "the wrong place: nothing");
            Outcome d = r.Deliver(c, "village", 12.9, 0);
            Check(d.R == Result.Delivered && d.Instance == "job:aa" && d.Pay == 120 && Same(d.Xp, 60.0), "handed over: paid");
            Check(d.Day == 0 && d.Slot == 0, "the day's first delivery");
            Check(!r.Active() && Same(Vitals.LoadKg(c), kg0), "nothing carried after");
            Check(r.Deliver(c, "village", 13.0, 0).R == Result.None, "and not paid twice");
            Check(r.DoneOn(0) == 1 && r.DoneOn(1) == 0, "counted for the day");
            Check(r.Take(c, all[0], 14.0, 0, "", b).R == Result.None, "a run needs an id");
        }

        [Test]
        public void JobsLateLostAndDayLimit()
        {
            var b = new Balance();
            Character c = Fresh();
            var r = new Run();
            var all = Board();
            r.Take(c, all[0], 10.0, 0, "job:1", b);
            Check(r.Check(c, 13.0).R == Result.None && r.Active(), "on the deadline: still in time");
            Outcome e = r.Check(c, 13.01);
            Check(e.R == Result.Expired && e.Key == "toast.job_expired" && !r.Active() && Same(c.JobKg, 0.0), "late: cancelled, the parcel gone");
            r.Take(c, all[0], 14.0, 0, "job:2", b);
            Check(r.Deliver(c, "village", 20.0, 0).R == Result.Expired, "handing over late is not paid");
            r.Take(c, all[0], 20.0, 0, "job:3", b);
            Outcome l = r.Lose(c);
            Check(l.R == Result.Lost && l.Key == "toast.job_lost" && !r.Active() && Same(c.JobKg, 0.0), "a death loses it");
            Check(r.Lose(c).R == Result.None, "nothing more to lose");
            r.Take(c, all[0], 0.0, 0, "job:nan", b);
            Check(r.Check(c, double.NaN).R == Result.Expired, "a NaN clock cancels, never pays");
            b.JobsPerDay = 2.0;
            var day = new Run();
            for (int i = 0; i < 2; ++i)
            {
                day.Take(c, all[0], 1.0, 5, "job:d" + i, b);
                Check(day.Deliver(c, "village", 2.0, 5).R == Result.Delivered, "within the day's limit");
            }
            Check(day.Take(c, all[0], 3.0, 5, "job:d3", b).R == Result.DoneToday, "the day's jobs done");
            Check(day.Take(c, all[0], 30.0, 6, "job:d4", b).R == Result.Taken, "tomorrow again");
        }

        [Test]
        public void JobsPayIdSameEverywhere()
        {
            string a = PayId("c1", 3, 0);
            Check(a.Length == 20 && a.StartsWith("job:", StringComparison.Ordinal), "job:<16 hex>");
            Check(a == PayId("c1", 3, 0), "the same on every server");
            Check(a != PayId("c1", 3, 1) && a != PayId("c1", 4, 0) && a != PayId("c2", 3, 0), "another slot, day or character: another id");
            var b = new Balance();
            Character c = Fresh();
            var r = new Run();
            var all = Board();
            r.Take(c, all[0], 1.0, 3, "job:x", b);
            r.Deliver(c, "village", 2.0, 3);
            r.Take(c, all[0], 2.0, 3, "job:y", b);
            Outcome second = r.Deliver(c, "village", 3.0, 3);
            Check(second.Slot == 1 && second.Day == 3, "the second of the day: slot 1");
        }
    }
}
