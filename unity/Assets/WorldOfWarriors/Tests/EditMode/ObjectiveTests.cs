// Where bots go in the objective modes, in Unity: the flags their team lacks, the hardpoint (the next
// one just before it moves), spread over the zone, and running there. The same checks as the Unreal
// rules' unreal/RulesTests/objective_tests.cpp, the same numbers and check messages. Plain NUnit: they
// also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    public class ObjectiveTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        sealed class Sky : Ai.IAiWorld
        {
            public bool Clear(Vec3 from, Vec3 to) => true;
        }

        [Test]
        public void ObjectiveDomination()
        {
            var d = new Domination();
            Check(d.Flags.Count == 3, "three flags");
            Vec2 me = d.Flags[0].Position + new Vec2(1.0, 0.0);
            Check((Objective.ForDomination(d, 0, me) - d.Flags[0].Position).Length() < 1e-9, "none held: the nearest flag");
            d.Flags[0].Owner = 0;
            d.Flags[0].Progress = -1.0;
            Vec2 next = Objective.ForDomination(d, 0, me);
            Check((next - d.Flags[0].Position).Length() > 1.0, "ours: on to one we lack");
            double d1 = (d.Flags[1].Position - me).Length();
            double d2 = (d.Flags[2].Position - me).Length();
            Check((next - d.Flags[d1 < d2 ? 1 : 2].Position).Length() < 1e-9, "the nearer of the two");
            Check((Objective.ForDomination(d, 1, me) - d.Flags[0].Position).Length() < 1e-9, "the other team goes for ours");
            foreach (Domination.Flag f in d.Flags)
            {
                f.Owner = 0;
                f.Progress = -1.0;
            }
            d.Flags[2].Progress = -0.4;  // being taken
            Check((Objective.ForDomination(d, 0, me) - d.Flags[2].Position).Length() < 1e-9, "all ours: defend the one being taken");
            d.Flags[2].Progress = -1.0;
            Check((Objective.ForDomination(d, 0, me) - d.Flags[0].Position).Length() < 1e-9, "all safe: stay near");
            var none = new Domination();
            none.Flags.Clear();
            Check((Objective.ForDomination(none, 0, me) - me).Length() < 1e-9, "no flags: stay");
        }

        [Test]
        public void ObjectiveHardpoint()
        {
            var h = new Hardpoint();
            Check((Objective.ForHardpoint(h) - h.Position()).Length() < 1e-9, "the zone");
            h.Tick(Hardpoint.RotateTime - Objective.HardpointSoon + 0.1, 0, 0);
            Check((Objective.ForHardpoint(h) - h.NextPosition()).Length() < 1e-9, "its last seconds: the next one");
            h.Tick(Objective.HardpointSoon, 0, 0);
            Check(h.Index == 1 && (Objective.ForHardpoint(h) - h.Position()).Length() < 1e-9, "moved: there");
        }

        [Test]
        public void ObjectiveSpots()
        {
            var c = new Vec2(10.0, -4.0);
            var seen = new HashSet<(long, long)>();
            double closest = 1e9;
            for (int id = 0; id < 16; ++id)
            {
                Vec2 s = Objective.SpotIn(c, 7.0, id);
                Check((s - c).Length() <= 7.0 * 0.6 + 1e-9, "inside the zone");
                for (int other = 0; other < id; ++other)
                {
                    closest = Math.Min(closest, (s - Objective.SpotIn(c, 7.0, other)).Length());
                }
                seen.Add(((long)Math.Round(s.X * 100, MidpointRounding.AwayFromZero), (long)Math.Round(s.Y * 100, MidpointRounding.AwayFromZero)));
            }
            Check(seen.Count == 16 && closest > 0.6, "sixteen bots, sixteen spots, none on top of another");
            Check((Objective.SpotIn(c, 7.0, 3) - Objective.SpotIn(c, 7.0, 3)).Length() == 0.0, "the same id, the same spot");
            Check(WowMath.IsFinite(Objective.SpotIn(c, 7.0, -5).X), "any id");
        }

        [Test]
        public void ObjectiveBotsRunThere()
        {
            var w = new Sky();
            var nobody = new Ai.Contact[0];
            var calm = new Ai.Brain(1);
            var keen = new Ai.Brain(1);
            keen.Objective = true;
            var far = new[] { new Vec3(0.0, 0.0, -40.0) };
            Ai.Intent a = calm.Think(0.1, new Vec3(), new Vec3(0.0, 1.6, 0.0), 0.0, 1.0, false, nobody, far, w);
            Ai.Intent b = keen.Think(0.1, new Vec3(), new Vec3(0.0, 1.6, 0.0), 0.0, 1.0, false, nobody, far, w);
            Check(a.Move && !a.Sprint, "a patrol walks");
            Check(b.Move && b.Sprint, "to an objective far away it runs");
            var near = new Ai.Brain(1);
            near.Objective = true;
            Ai.Intent n = near.Think(0.1, new Vec3(), new Vec3(0.0, 1.6, 0.0), 0.0, 1.0, false, nobody, new[] { new Vec3(0.0, 0.0, -8.0) }, w);
            Check(n.Move && !n.Sprint, "close by it walks in");
        }
    }
}
