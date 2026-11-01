// Story missions in Unity (the test bed's tests/unit/test_story.gd, against the same data): the
// missions made from data/story read and are sound; the order and what is open; a run through reach,
// clear, hold and extract with the radio lines at their times; a hold pauses away and is lost to an
// overrun; planting; failing; what clients get; bad data reported; every text has a string. The same
// checks as the Unreal rules' unreal/RulesTests/story_tests.cpp, the same numbers and check messages.
// Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.CompilerServices;
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Story;

    public class StoryTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        // The repository's root, found from this source file (as the C++ tests' __FILE__):
        // unity/Assets/WorldOfWarriors/Tests/EditMode -> the root.
        static string Root([CallerFilePath] string here = "") =>
            Path.GetFullPath(Path.Combine(Path.GetDirectoryName(here) ?? "", "..", "..", "..", "..", ".."));

        static string ReadFile(string path) => File.Exists(path) ? File.ReadAllText(path) : "";

        static string StoryDir() => Path.Combine(Root(), "unreal", "Content", "Data", "Story");

        static Mission Load(string id)
        {
            bool ok = Parse(ReadFile(Path.Combine(StoryDir(), id + ".story")), out Mission m, out string error);
            Check(ok, id + " reads (" + error + ")");
            return m;
        }

        static List<string> Order()
        {
            var o = new List<string>();
            foreach (string raw in ReadFile(Path.Combine(StoryDir(), "order.txt")).Split('\n'))
            {
                if (raw.Length != 0)
                {
                    o.Add(raw);
                }
            }
            return o;
        }

        static bool Same(double a, double b) => Math.Abs(a - b) < 1e-9;

        static bool Seq<T>(IEnumerable<T> a, params T[] b) => a.SequenceEqual(b);

        [Test]
        public void StoryDataOrderAndOpen()
        {
            List<string> o = Order();
            Check(Seq(o, "m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon"), "three missions, in order");
            foreach (string id in o)
            {
                Mission m = Load(id);
                Check(m.Problems().Count == 0, id + ": no problems");
            }
            Mission m1 = Load("m1_dirah_sunset");
            var k = new List<Kind>();
            foreach (Step s in m1.Steps)
            {
                k.Add(s.K);
            }
            Check(Seq(k, Kind.Goto, Kind.Clear, Kind.Hold, Kind.Extract) && m1.Map == "riyadh" && !m1.AlliesFollow,
                "Riyadh: reach, clear, hold, extract; Rashid's men hold the gate");
            Mission m2 = Load("m2_cairo_dawn");
            Check(m1.Xp == 200.0, "the first mission's experience");
            Check(m2.Map == "cairo" && m2.Time == "morning" && m2.AlliesFollow && m2.Steps.Count == 5 && m2.Steps[3].K == Kind.Plant, "Cairo at dawn, a charge to set");
            var none = new List<string>();
            Check(NextId(o, none) == "m1_dirah_sunset" && NextId(o, new List<string> { "m1_dirah_sunset" }) == "m2_cairo_dawn" && NextId(o, o) == "m3_jeddah_noon",
                "the next one");
            Check(Seq(OpenIds(o, none), "m1_dirah_sunset") && OpenIds(o, new List<string> { "m1_dirah_sunset" }).Count == 2 && OpenIds(o, o).SequenceEqual(o),
                "open ones");
        }

        [Test]
        public void StoryEveryTextHasAString()
        {
            var keys = new HashSet<string>();
            foreach (string l in ReadFile(Path.Combine(Root(), "localization", "strings.csv")).Split('\n'))
            {
                int comma = l.IndexOf(',');
                if (comma >= 0 && comma + 1 < l.Length && l[comma + 1] != ',')
                {
                    keys.Add(l.Substring(0, comma));
                }
            }
            foreach (string id in Order())
            {
                Mission m = Load(id);
                var need = new List<string> { m.TitleKey };
                need.AddRange(m.Briefing);
                need.AddRange(m.Allies);
                foreach (Step s in m.Steps)
                {
                    need.Add(s.Objective);
                    foreach (Line ln in s.Lines)
                    {
                        need.Add(ln.Who);
                        need.Add(ln.Say);
                    }
                }
                string missing = "";
                foreach (string key in need)
                {
                    if (!keys.Contains(key))
                    {
                        missing += key + " ";
                    }
                }
                Check(missing.Length == 0, id + ": every key in strings.csv (missing: " + missing + ")");
            }
        }

        [Test]
        public void StoryARunThroughTheSteps()
        {
            Mission m = Load("m1_dirah_sunset");
            Check(m.GetState() == State.Briefing && !m.Tick(1.0, 0.0, 0).Done, "the briefing: nothing happens");
            m.Begin();
            TickResult r = m.Tick(1.5, 100.0, 0);
            Check(!r.Done && r.Lines.Count == 1, "far off: the first radio line");
            r = m.Tick(6.0, 50.0, 0);
            Check(r.Lines.Count == 1, "the second at its time");
            Check(m.Tick(0.1, 3.0, 0).Done && m.StepIndex() == 1, "at the gate: on to clearing");
            Check(!m.Tick(1.0, 20.0, 3).Done, "three left: not clear");
            Check(m.Tick(1.0, 20.0, 0).Done && m.StepIndex() == 2, "none left: on to holding");
            for (int i = 0; i < 30; ++i)
            {
                m.Tick(1.0, 5.0, 2);
            }
            Check(Same(m.HoldLeft(), 30.0), "30 s held, 30 left");
            for (int i = 0; i < 10; ++i)
            {
                m.Tick(1.0, 50.0, 2);
            }
            Check(Same(m.HoldLeft(), 30.0), "away: it pauses");
            for (int i = 0; i < 30; ++i)
            {
                m.Tick(1.0, 5.0, 2);
            }
            Check(m.StepIndex() == 3 && !m.Tick(1.0, 30.0, 0).Done, "held: on to the car, not there yet");
            Check(m.Tick(1.0, 2.0, 0).Done && m.GetState() == State.Won, "in the car: won");
        }

        [Test]
        public void StoryOverrunPlantFailClientsBadData()
        {
            Mission m = Load("m1_dirah_sunset");
            m.Begin();
            m.Tick(1.0, 3.0, 0);
            m.Tick(1.0, 20.0, 0);
            for (int i = 0; i < 8; ++i)
            {
                m.Tick(1.0, 40.0, 3);
            }
            Check(m.GetState() == State.Playing && Same(m.Overrun(), 8.0), "8 s away with 3 in it: not lost yet");
            for (int i = 0; i < 5; ++i)
            {
                m.Tick(1.0, 5.0, 3);
            }
            Check(Same(m.Overrun(), 3.0), "back: it recovers");
            for (int i = 0; i < 20; ++i)
            {
                m.Tick(1.0, 40.0, 2);
            }
            Check(m.GetState() == State.Playing, "two alone never take it");
            for (int i = 0; i < 12; ++i)
            {
                m.Tick(1.0, 40.0, 4);
            }
            Check(m.GetState() == State.Failed, "away while four take it: lost");
            Mission copy = Load("m1_dirah_sunset");
            copy.SetFromServer(m.GetState(), m.StepIndex(), m.Held(), m.Overrun());
            Check(copy.GetState() == State.Failed && copy.Overrun() >= OverrunTime, "a client sees it lost");

            Check(Parse("id=p\ntitle=t\nmap=riyadh\nstep=plant\nat=landmark\nradius=4\nseconds=6\nobjective=o\nstep=extract\nat=extract\nobjective=o\n",
                    out Mission p, out string error) && p.Problems().Count == 0,
                "a plant step is sound data");
            p.Begin();
            p.Tick(3.0, 10.0, 0, true);
            Check(Same(p.Held(), 0.0), "out of reach: nothing set");
            p.Tick(3.0, 2.0, 0, false);
            Check(Same(p.Held(), 0.0), "in reach, not holding Use: nothing");
            p.Tick(4.0, 2.0, 0, true);
            p.Tick(1.0, 2.0, 0, false);
            Check(Same(p.Held(), 4.0) && p.StepIndex() == 0, "4 s held, let go: kept");
            Check(p.Tick(2.5, 2.0, 0, true).Done && p.StepIndex() == 1, "the rest: set");

            Mission f = Load("m1_dirah_sunset");
            f.Begin();
            f.Fail();
            Check(f.GetState() == State.Failed && !f.Tick(1.0, 0.0, 0).Done, "failed: nothing more");

            Check(Parse("id=x\ntitle=t\nmap=riyadh\nstep=hold\nat=a\nobjective=o\n", out Mission bad, out error) && bad.Problems().Count >= 2,
                "a hold without seconds and no extract at the end are reported");
            Check(!Parse("step=fly\n", out bad, out error) && error.Length != 0, "an unknown step kind is refused, with the line");
            Check(!Parse("id=x\nstep=goto\nline=who|say\n", out bad, out error), "a radio line needs its time");
            Check(!Parse("nonsense\n", out bad, out error), "a line without '='");
        }
    }
}
