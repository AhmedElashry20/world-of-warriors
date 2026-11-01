// Townspeople in Unity: they go about their day (goals, activities, talking in turns), keep their
// personal space, run from a shot to the far side of town, and are the same from the same seed. The
// same checks as the Unreal rules' unreal/RulesTests/town_tests.cpp, the same numbers and check
// messages. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Town;

    public class TownTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        static List<Vec3> Grid()
        {
            var s = new List<Vec3>();
            for (int x = -2; x <= 2; ++x)
            {
                for (int z = -2; z <= 2; ++z)
                {
                    s.Add(new Vec3(x * 10.0, 0.0, z * 10.0));
                }
            }
            return s;
        }

        static Townsfolk Make(ulong seed) => new Townsfolk(Grid(),
            new[] { new Spot(new Vec3(5.0, 0.0, 5.0), 0.0), new Spot(new Vec3(-5.0, 0.0, 5.0), 1.0) },
            new[] { new Spot(new Vec3(0.0, 0.0, -5.0), 2.0) }, 14, seed);

        static readonly Spot[] NoSpots = new Spot[0];

        static double Hypot(double a, double b) => Math.Sqrt(a * a + b * b);

        [Test]
        public void TownGoesAboutItsDay()
        {
            Townsfolk t = Make(3);
            Check(t.People().Count == 14, "fourteen people");
            var seen = new HashSet<int>();
            bool finite = true;
            double fastest = 0.0;
            for (int i = 0; i < 6000; ++i)  // ten minutes at 10 Hz
            {
                t.Tick(0.1);
                foreach (Person p in t.People())
                {
                    seen.Add((int)p.Now);
                    finite = finite && WowMath.IsFinite(p.Pos.X) && WowMath.IsFinite(p.Pos.Z) && WowMath.IsFinite(p.Yaw);
                    fastest = Math.Max(fastest, p.Vel.Length());
                }
            }
            Check(finite, "always somewhere real");
            Check(seen.Contains((int)Doing.Walk) && seen.Contains((int)Doing.Shop) && seen.Contains((int)Doing.Sit), "they walk, shop and sit");
            Check(seen.Contains((int)Doing.Talk) && seen.Contains((int)Doing.Listen), "and talk to each other, in turns");
            Check(fastest < FleeSpeed, "unhurried (nobody fled: no shot)");
            foreach (Person p in t.People())
            {
                Check(Math.Abs(p.Pos.X) < 40.0 && Math.Abs(p.Pos.Z) < 40.0, "they stay in town");
            }
        }

        [Test]
        public void TownRunsFromAShot()
        {
            Townsfolk t = Make(5);
            for (int i = 0; i < 300; ++i)
            {
                t.Tick(0.1);
            }
            var shot = new Vec3(0.0, 0.0, 0.0);
            var before = new List<double>();
            foreach (Person p in t.People())
            {
                before.Add(Hypot(p.Pos.X, p.Pos.Z));
            }
            t.HearShot(shot);
            double fastest = 0.0;
            for (int i = 0; i < 80; ++i)
            {
                t.Tick(0.1);
                foreach (Person p in t.People())
                {
                    fastest = Math.Max(fastest, p.Vel.Length());
                }
            }
            int further = 0;
            for (int i = 0; i < t.People().Count; ++i)
            {
                further += Hypot(t.People()[i].Pos.X, t.People()[i].Pos.Z) > before[i] ? 1 : 0;
                Check(t.People()[i].Fear > 0.0, "everyone in town heard it");
            }
            Check(fastest > 2.5, "they run");
            Check(further >= 10, "most are further from the shot than before");
            Townsfolk far = Make(5);
            far.HearShot(new Vec3(500.0, 0.0, 500.0));
            foreach (Person p in far.People())
            {
                Check(p.Fear == 0.0, "a shot far off: nobody hears it");
            }
        }

        [Test]
        public void TownSpaceSeedAndRouter()
        {
            Townsfolk a = Make(9);
            Townsfolk b = Make(9);
            for (int i = 0; i < 500; ++i)
            {
                a.Tick(0.1);
                b.Tick(0.1);
            }
            bool same = true;
            for (int i = 0; i < a.People().Count; ++i)
            {
                same = same && a.People()[i].Pos.X == b.People()[i].Pos.X && a.People()[i].Pos.Z == b.People()[i].Pos.Z;
            }
            Check(same, "the same seed, the same town");
            // A player standing in someone's way: they step round (never through the same spot).
            var c = new Townsfolk(new[] { new Vec3(0.0, 0.0, 0.0), new Vec3(0.0, 0.0, -20.0) }, NoSpots, NoSpots, 1, 1);
            int calls = 0;
            c.SetRouter((from, to) =>
            {
                ++calls;
                return new List<Vec3> { to };
            });
            double closest = 1e9;
            var player = new[] { new Vec3(0.0, 0.0, -10.0) };
            for (int i = 0; i < 600; ++i)
            {
                c.Tick(0.1, player);
                closest = Math.Min(closest, Hypot(c.People()[0].Pos.X, c.People()[0].Pos.Z + 10.0));
            }
            Check(calls > 0, "the game's router is asked for the way");
            Check(closest > 0.3, "the player's space is kept");
            var empty = new Townsfolk(new Vec3[0], NoSpots, NoSpots, 5, 1);
            empty.Tick(0.1);
            Check(empty.People().Count == 0, "no streets: nobody");
            Townsfolk t = Make(2);
            t.Tick(double.NaN);
            t.Tick(-1.0);
            Check(WowMath.IsFinite(t.People()[0].Pos.X), "odd ticks do nothing");
        }

        [Test]
        public void TownFleeSkipsUnreachableAndHeightsFollow()
        {
            // A router that reaches nothing on the far side: they run only where a way exists.
            var t = new Townsfolk(new[] { new Vec3(0.0, 0.0, 0.0), new Vec3(30.0, 0.0, 0.0), new Vec3(-30.0, 2.0, 0.0) }, NoSpots, NoSpots, 1, 4);
            t.SetRouter((from, to) => to.X > 10.0 ? new List<Vec3>() : new List<Vec3> { to });
            for (int i = 0; i < 50; ++i)
            {
                t.Tick(0.1);
            }
            t.HearShot(new Vec3(5.0, 0.0, 0.0));
            Check(t.People()[0].G.Set && t.People()[0].G.At.X <= 0.0, "away from the shot by a way that exists");
            for (int i = 0; i < 400; ++i)
            {
                t.Tick(0.1);
            }
            Check(t.People()[0].Pos.Y > 0.5 || t.People()[0].Pos.X > -25.0, "the height follows the way (or still on it)");
        }
    }
}
