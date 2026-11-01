// Running a story mission in Unity: the friends and the first enemies at the start, a square to clear
// filled with its count, the fled and the fallen taken away, the stragglers, the hold's waves
// (capped), the checkpoint, and what was planted going up when it is won. The same checks as the
// Unreal rules' unreal/RulesTests/story_director_tests.cpp, the same numbers and check messages.
// Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using System.Linq;
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Story;

    public class StoryDirectorTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        static Mission Simple()
        {
            Parse("id=t\ntitle=t\nmap=riyadh\n"
                + "step=goto\nat=landmark_approach\nradius=8\nobjective=o\nline=who|say|1\n"
                + "step=clear\nat=landmark\nradius=40\ncount=3\nobjective=o\n"
                + "step=hold\nat=landmark\nradius=12\nseconds=60\nobjective=o\n"
                + "step=plant\nat=landmark\nradius=4\nseconds=5\nobjective=o\n"
                + "step=extract\nat=extract\nradius=6\nobjective=o\n",
                out Mission m, out string error);
            return m;
        }

        static readonly Dictionary<string, Vec3> Places = new Dictionary<string, Vec3>
        {
            ["start"] = new Vec3(0.0, 0.0, 130.0), ["landmark_approach"] = new Vec3(0.0, 0.0, 25.0), ["landmark"] = new Vec3(0.0, 0.0, 0.0),
            ["extract"] = new Vec3(40.0, 0.0, 0.0),
        };

        static readonly Enemy[] None = new Enemy[0];

        [Test]
        public void StoryDirectorRunsAMission()
        {
            var d = new Director(Simple());
            Check(d.Checkpoint() == "start", "before anything: the start");
            Orders o = d.Begin();
            Check(o.FriendsToSpawn == Friends && o.FriendsAt == "landmark" && o.Spawn == 0, "friends at the gate; reaching sends nobody");
            o = d.Tick(1.5, Places, Places["start"], true, false, None);
            Check(o.Lines.Count == 1 && !o.StepDone, "the radio line at its time");
            o = d.Tick(0.1, Places, Places["landmark_approach"], true, false, None);
            Check(o.StepDone && o.Spawn == 3 && o.SpawnAt == "landmark" && o.SpawnNear == 12.0 && o.SpawnFar == 32.0, "reached: the square filled with three");
            Check(d.Checkpoint() == "landmark_approach", "the checkpoint: where the last step led");
            for (int id = -1; id >= -3; --id)
            {
                d.Sent(id);
            }
            var e = new List<Enemy>
            {
                new Enemy(-1, new Vec3(5.0, 0.0, 5.0), true), new Enemy(-2, new Vec3(10.0, 0.0, 0.0), true), new Enemy(-3, new Vec3(100.0, 0.0, 0.0), true),
            };
            o = d.Tick(1.0, Places, Places["landmark_approach"], true, false, e);
            Check(o.Remove.SequenceEqual(new[] { -3 }) && !d.IsEnemy(-3), "one 100 m off has fled: taken away");
            e.RemoveAt(e.Count - 1);
            e[0] = new Enemy(e[0].Id, e[0].At, false);
            d.Down(-1);
            o = d.Tick(1.0, Places, Places["landmark"], true, false, e);
            Check(!o.StepDone, "one still up: not clear");
            Check(d.StragglersCome(e) == false, "not yet: too early for stragglers");
            for (int i = 0; i < 30; ++i)
            {
                o = d.Tick(1.0, Places, Places["landmark"], true, false, e);
            }
            Check(d.StragglersCome(e), "half a minute in, one left: it comes for the player");
            Check(!d.IsEnemy(-1), "the fallen one lay its time and went");
            e[1] = new Enemy(e[1].Id, e[1].At, false);
            d.Down(-2);
            o = d.Tick(1.0, Places, Places["landmark"], true, false, e);
            Check(o.StepDone && o.Spawn == 0, "clear: on to holding (the first wave a little later)");
            int waves = 0;
            int sent = 0;
            o = new Orders();
            for (int i = 0; i < 61 && !o.StepDone; ++i)
            {
                o = d.Tick(1.0, Places, Places["landmark"], true, false, None);
                if (o.Spawn > 0)
                {
                    ++waves;
                    sent += o.Spawn;
                    Check(o.SpawnNear == HoldNear && o.SpawnFar == HoldFar, "a wave from 55-85 m off");
                }
            }
            Check(o.StepDone && waves >= 3 && sent == waves * HoldWave, "held a minute through waves of two");
            o = d.Tick(5.5, Places, Places["landmark"], true, true, None);
            Check(o.StepDone, "the charge set");
            o = d.Tick(0.1, Places, Places["extract"], true, false, None);
            Check(o.Won && o.Blasts.SequenceEqual(new[] { "landmark" }), "won: what was planted goes up");
        }

        [Test]
        public void StoryDirectorHoldCapAndFleeLate()
        {
            var d = new Director(Simple());
            d.Begin();
            d.Tick(0.1, Places, Places["landmark_approach"], true, false, None);
            // Clearing a minute with two left: they have fled.
            d.Sent(-1);
            d.Sent(-2);
            d.Sent(-3);
            var e = new List<Enemy>
            {
                new Enemy(-1, new Vec3(5.0, 0.0, 0.0), true), new Enemy(-2, new Vec3(6.0, 0.0, 0.0), true), new Enemy(-3, new Vec3(7.0, 0.0, 0.0), false),
            };
            var o = new Orders();
            for (int i = 0; i < 62 && !o.StepDone; ++i)
            {
                o = d.Tick(1.0, Places, Places["landmark"], true, false, e);
            }
            Check(o.StepDone && !d.IsEnemy(-1) && !d.IsEnemy(-2), "a minute in, the last two have fled: clear");
            // Holding with four alive: no more come.
            for (int id = -10; id > -14; --id)
            {
                d.Sent(id);
            }
            var four = new[]
            {
                new Enemy(-10, new Vec3(60.0, 0.0, 0.0), true), new Enemy(-11, new Vec3(60.0, 0.0, 0.0), true), new Enemy(-12, new Vec3(60.0, 0.0, 0.0), true),
                new Enemy(-13, new Vec3(60.0, 0.0, 0.0), true),
            };
            int sent = 0;
            for (int i = 0; i < 40; ++i)
            {
                sent += d.Tick(1.0, Places, Places["landmark"], true, false, four).Spawn;
            }
            Check(sent == 0, "four alive: the waves wait");
            var dead = new Director(Simple());
            dead.Begin();
            Check(!dead.Tick(1.0, Places, Places["landmark_approach"], false, false, None).StepDone, "a dead hero reaches nothing");
        }
    }
}
