// Life mode's hunting in Unity: an animal grazes and wanders near home, runs from a soldier it senses
// (nearer when crouched or prone) or a shot it hears, is hit body or head by the hitscan, dies, and
// its carcass is butchered once for meat. The same checks as the Unreal rules'
// unreal/RulesTests/hunt_tests.cpp, the same numbers and check messages. Plain NUnit: they also run
// outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Hunt;

    public class HuntTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        static readonly Vec3 Origin = new Vec3(0.0, 0.0, 0.0);
        static readonly Threat[] NoOne = new Threat[0];

        static Threat[] One(double x, double y, double z, int stance) => new[] { new Threat(new Vec3(x, y, z), stance) };

        static Steer Run(Animal a, ref Vec3 feet, double seconds, IList<Threat> t = null)
        {
            var s = new Steer();
            for (double time = 0.0; time < seconds; time += 0.1)
            {
                s = a.Step(0.1, feet, t ?? NoOne, false, Origin);
                feet = feet + s.Velocity * 0.1;
            }
            return s;
        }

        [Test]
        public void HuntDefAndSenses()
        {
            var d = new AnimalDef { Id = "gazelle" };
            Check(Valid(d), "the default gazelle is valid");
            AnimalDef bad = d.Clone();
            bad.RunSpeed = d.WalkSpeed;
            Check(!Valid(bad), "it runs faster than it walks");
            bad = d.Clone();
            bad.MeatItem = "item.unknown";
            Check(!Valid(bad), "its meat is an item");
            bad = d.Clone();
            bad.Health = double.NaN;
            Check(!Valid(bad), "no NaN");
            bad = d.Clone();
            bad.CrouchSense = 1.5;
            Check(!Valid(bad), "crouching is never seen further than standing");
            bad = d.Clone();
            bad.ProneSense = 0.9;
            Check(!Valid(bad), "nor prone further than crouching");
            Check(SenseRange(d, Movement.Stand) > SenseRange(d, Movement.Crouch) && SenseRange(d, Movement.Crouch) > SenseRange(d, Movement.Prone),
                "standing is seen furthest, prone nearest");
        }

        [Test]
        public void HuntWandersNearHome()
        {
            var d = new AnimalDef { Id = "gazelle" };
            var a = new Animal(d, Origin, 7);
            Vec3 feet = Origin;
            bool walked = false;
            double far = 0.0;
            for (int i = 0; i < 6000; ++i)  // ten minutes
            {
                Steer s = a.Step(0.1, feet, NoOne, false, Origin);
                walked = walked || s.Moving;
                Check(!s.Moving || Math.Abs(s.Velocity.Length() - d.WalkSpeed) < 1e-9, "unscared, it only walks");
                feet = feet + s.Velocity * 0.1;
                far = Math.Max(far, Math.Sqrt(feet.X * feet.X + feet.Z * feet.Z));
            }
            Check(walked, "it moves now and then");
            Check(far < d.Roam + 25.0, "it stays near home");
            var same = new Animal(d, Origin, 7);
            Vec3 f2 = Origin;
            var again = new Animal(d, Origin, 7);
            Vec3 f3 = Origin;
            Run(same, ref f2, 30.0);
            Run(again, ref f3, 30.0);
            Check(f2.X == f3.X && f2.Z == f3.Z, "the same seed, the same walk");
        }

        [Test]
        public void HuntFleesSoldiersAndShots()
        {
            var d = new AnimalDef { Id = "gazelle" };
            var a = new Animal(d, Origin, 3);
            Vec3 feet = Origin;
            // A soldier crouching at 30 m: not sensed (45 x 0.55 = 24.75); standing there: sensed.
            Steer s = a.Step(0.1, feet, One(30.0, 0.0, 0.0, Movement.Crouch), false, Origin);
            Check(a.GetMood() != Mood.Flee, "a crouching hunter at 30 m is not sensed");
            s = a.Step(0.1, feet, One(30.0, 0.0, 0.0, Movement.Stand), false, Origin);
            Check(a.GetMood() == Mood.Flee && Math.Abs(s.Velocity.Length() - d.RunSpeed) < 1e-9, "standing: it runs");
            Check(s.Velocity.X < 0.0, "away from the soldier (he is at +X)");
            // A steady line while the danger stays (no zigzag).
            Steer s1 = a.Step(0.1, feet, One(30.0, 0.0, 0.0, Movement.Stand), false, Origin);
            Steer s2 = a.Step(0.1, feet, One(30.0, 0.0, 0.0, Movement.Stand), false, Origin);
            Check(Math.Abs(YawOf(s1.Velocity) - YawOf(s2.Velocity)) < 1e-12, "the same heading, think after think");
            Vec3 f = feet;
            Run(a, ref f, d.FleeSeconds + 1.0);
            Check(a.GetMood() != Mood.Flee, "it calms down once out of sight");
            var b = new Animal(d, Origin, 4);
            b.Step(0.1, Origin, NoOne, true, new Vec3(0.0, 0.0, 100.0));
            Check(b.GetMood() == Mood.Flee, "a shot at 100 m: it runs");
            var c = new Animal(d, Origin, 5);
            c.Step(0.1, Origin, NoOne, true, new Vec3(0.0, 0.0, 400.0));
            Check(c.GetMood() != Mood.Flee, "a shot at 400 m: not heard");
        }

        [Test]
        public void HuntHitKillButcher()
        {
            var d = new AnimalDef { Id = "gazelle" };
            // Facing yaw 0 (-Z): a shot from the side at body height hits the body, at head height the head.
            var from = new Vec3(-20.0, d.BodyHeight, 0.0);
            var east = new Vec3(1.0, 0.0, 0.0);
            Hit body = HitAnimal(from, east, Origin, 0.0, d, 100.0);
            Check(body.Struck && !body.Head && Math.Abs(body.Dist - (20.0 - d.BodyRadius)) < 1e-6, "the body");
            Hit head = HitAnimal(new Vec3(-20.0, d.HeadHeight, -d.HeadForward), east, Origin, 0.0, d, 100.0);
            Check(head.Struck && head.Head, "the head");
            Check(!HitAnimal(new Vec3(-20.0, 2.5, 0.0), east, Origin, 0.0, d, 100.0).Struck, "over its back: a miss");
            Check(!HitAnimal(from, east, Origin, 0.0, d, 10.0).Struck, "beyond the wall: no hit");
            Check(HitAnimal(new Vec3(0.0, d.BodyHeight, 20.0), new Vec3(0.0, 0.0, -1.0), Origin, 0.0, d, 100.0).Struck, "from behind, along the spine");
            var a = new Animal(d, Origin, 9);
            Check(!a.Hurt(30.0, Origin, from) && a.GetMood() == Mood.Flee, "wounded: it runs");
            Check(!a.Hurt(-5.0, Origin, from) && !a.Hurt(double.PositiveInfinity, Origin, from), "no healing, no infinities");
            Check(a.Hurt(40.0, Origin, from) && !a.IsAlive(), "killed");
            Check(!a.Hurt(10.0, Origin, from), "killed once");
            Check(!a.Step(0.1, Origin, NoOne, true, Origin).Moving, "the dead do not run");
            var bal = new Balance();
            Character me = Character.New(Character.DefaultAttributes(bal), bal);
            me.Supplies.Clear();
            var k = new Carcass(d);
            Check(k.Butcher(me) == d.Meat && me.Supplies["item.meat_raw"] == d.Meat, "butchered: raw meat");
            Check(k.Butcher(me) == 0 && me.Supplies["item.meat_raw"] == d.Meat && k.Butchered(), "once");
        }
    }
}
