// Life mode's caravan escort in Unity: it rolls while the escort is near, waits when behind, is lost
// after the leash time; raids come at even points; raiders at it harm it; it arrives (paid once, a pay
// id the same everywhere) within the day's limit. The same checks as the Unreal rules'
// unreal/RulesTests/escort_tests.cpp, the same numbers and check messages. Plain NUnit: they also run
// outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Escort;

    public class EscortTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        static Def Caravan() => new Def { Id = "camp_to_oasis", Route = "camp_oasis", Pay = 400, Xp = 150.0 };

        [Test]
        public void EscortValidAndStart()
        {
            var b = new Balance();
            Check(Valid(Caravan()), "the caravan is valid");
            Def bad = Caravan();
            bad.Waves = 9;
            Check(!Valid(bad), "at most five raids");
            bad = Caravan();
            bad.Speed = double.NaN;
            Check(!Valid(bad), "no NaN");
            var r = new Run();
            Check(r.Start(Caravan(), 0.5, 0, b).R == Result.None && !r.Active(), "a route needs some length");
            Check(r.Start(Caravan(), 300.0, 0, b).R == Result.Started && r.Active(), "started");
            Check(r.Start(Caravan(), 300.0, 0, b).R == Result.Busy, "one at a time");
        }

        [Test]
        public void EscortRollsRaidsAndArrives()
        {
            var b = new Balance();
            var r = new Run();
            Def d = Caravan();
            r.Start(d, 300.0, 2, b);
            int waves = 0;
            var arrived = new Event();
            for (int i = 0; i < 3000 && r.Active(); ++i)
            {
                foreach (Event e in r.Step(0.1, 10.0, 0, true, 2))
                {
                    if (e.R == Result.Wave)
                    {
                        Check(e.Raiders == d.RaidersPerWave && e.Wave == waves, "a wave of raiders, in order");
                        ++waves;
                    }
                    if (e.R == Result.Arrived)
                    {
                        arrived = e;
                    }
                }
            }
            Check(waves == d.Waves, "every raid came");
            Check(arrived.R == Result.Arrived && arrived.Pay == 400 && arrived.Day == 2 && arrived.Slot == 0, "arrived: paid, the day's first");
            Check(!r.Active() && r.DoneOn(2) == 1, "done, counted");
            Check(r.Step(0.1, 10.0, 0, true, 2).Count == 0, "nothing after");
            Check(PayId("c1", 2, 0) == PayId("c1", 2, 0) && PayId("c1", 2, 0) != PayId("c1", 2, 1), "the pay id: the same everywhere, one per slot");
            Check(PayId("c1", 2, 0).StartsWith("escort:", StringComparison.Ordinal), "escort:<hex>");
        }

        [Test]
        public void EscortWaitsLeashHarmAndLimit()
        {
            var b = new Balance();
            var r = new Run();
            Def d = Caravan();
            r.Start(d, 300.0, 0, b);
            r.Step(1.0, 10.0, 0, true, 0);
            double at = r.Along();
            r.Step(1.0, 80.0, 0, true, 0);
            Check(r.Along() == at && !r.Moving() && r.Active(), "the escort behind: it waits");
            r.Step(1.0, 10.0, 0, true, 0);
            Check(r.Along() > at, "caught up: on again");
            var e = new List<Event>();
            for (int i = 0; i < 50 && r.Active(); ++i)
            {
                e = r.Step(1.0, 200.0, 0, true, 0);
            }
            Check(!r.Active() && e.Count != 0 && e[e.Count - 1].Key == "toast.escort_left_behind", "too long behind: lost");
            r.Start(d, 300.0, 0, b);
            for (int i = 0; i < 200 && r.Active(); ++i)
            {
                e = r.Step(1.0, 10.0, 4, true, 0);  // four raiders at it, 16 a second
            }
            Check(!r.Active() && e[e.Count - 1].Key == "toast.escort_destroyed" && r.CaravanHealth() == 0.0, "raided to pieces: lost");
            r.Start(d, 300.0, 0, b);
            e = r.Step(0.1, 10.0, 0, false, 0);
            Check(e.Count == 1 && e[0].R == Result.Lost, "the escort dead: lost");
            r.Start(d, 300.0, 0, b);
            Check(r.Abandon().R == Result.Lost && !r.Active() && r.Abandon().R == Result.None, "a logout: lost, once");
            Check(r.Step(double.NaN, 10.0, 0, true, 0).Count == 0, "a NaN step does nothing");
            b.EscortsPerDay = 1.0;
            var l = new Run();
            l.Start(d, 10.0, 5, b);
            for (int i = 0; i < 100 && l.Active(); ++i)
            {
                l.Step(1.0, 1.0, 0, true, 5);
            }
            Check(l.DoneOn(5) == 1 && l.Start(d, 10.0, 5, b).R == Result.DoneToday, "the day's escorts done");
            Check(l.Start(d, 10.0, 6, b).R == Result.Started, "tomorrow again");
            var few = new Balance();
            few.EscortStartsPerDay = 2.0;
            var s = new Run();
            for (int i = 0; i < 2; ++i)
            {
                Check(s.Start(d, 300.0, 9, few).R == Result.Started && s.Abandon().R == Result.Lost, "started and lost");
            }
            Check(s.Start(d, 300.0, 9, few).R == Result.DoneToday && s.StartedOn(9) == 2, "the day's starts used up");
        }
    }
}
