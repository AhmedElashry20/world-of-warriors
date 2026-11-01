// Wounds in Unity: where a bullet strikes, the bleeding and the hurt limbs, what a bandage and a kit
// do; the same checks as the Unreal rules' unreal/RulesTests/wounds_tests.cpp, the same numbers and
// the same check messages. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using NUnit.Framework;

namespace Wow.Tests
{
    public class WoundsTests
    {
        static Character Make(Balance b) => Character.New(Character.DefaultAttributes(b), b);

        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        [Test]
        public void WoundsZones()
        {
            var feet = new Vec3(0.0, 0.0, 0.0);
            // Facing yaw 0 (-Z ahead, +X right).
            Check(Wounds.ZoneOf(new Vec3(0.0, 1.66, 0.0), feet, Movement.Stand, 0.0, 0.0, true) == Zone.Head, "the hit test's head wins");
            Check(Wounds.ZoneOf(new Vec3(0.0, 1.1, -0.27), feet, Movement.Stand, 0.0, 0.0, false) == Zone.Torso, "the chest");
            Check(Wounds.ZoneOf(new Vec3(0.0, 0.5, -0.27), feet, Movement.Stand, 0.0, 0.0, false) == Zone.Leg, "a thigh");
            Check(Wounds.ZoneOf(new Vec3(0.26, 1.1, 0.0), feet, Movement.Stand, 0.0, 0.0, false) == Zone.Arm, "out to the side: an arm");
            Check(Wounds.ZoneOf(new Vec3(0.0, 1.1, 0.26), feet, Movement.Stand, WowMath.Pi / 2.0, 0.0, false) == Zone.Arm, "turned: the side is another way");
            Check(Wounds.ZoneOf(new Vec3(0.2, 1.1, -0.18), feet, Movement.Stand, 0.0, 0.0, false) == Zone.Torso, "a flank shot meeting the chest's front corner: torso");
            Check(Wounds.ZoneOf(new Vec3(0.0, 0.6, -0.27), feet, Movement.Crouch, 0.0, 0.0, false) == Zone.Torso, "crouched: the hips are lower");
            Check(Wounds.ZoneOf(new Vec3(0.0, 0.2, 0.7), feet, Movement.Prone, 0.0, 0.0, false) == Zone.Leg, "lying: the legs behind");
            Check(Wounds.ZoneOf(new Vec3(0.0, 0.2, -0.3), feet, Movement.Prone, 0.0, 0.0, false) == Zone.Torso, "lying: the body ahead");
            Check(Wounds.ZoneOf(new Vec3(0.0, 0.2, -0.6), feet, Movement.Slide, 0.0, 0.0, false) == Zone.Leg, "sliding: feet first");
            Check(Wounds.ZoneOf(new Vec3(double.NaN, 1.0, 0.0), feet, Movement.Stand, 0.0, 0.0, false) == Zone.Torso, "no point: the torso");
            Check(Wounds.ZoneName(Zone.Leg) == "leg", "names");
        }

        [Test]
        public void WoundsBleedingAndLimbs()
        {
            var b = new Balance();
            Near(Wounds.DamageFactor(Zone.Torso, b), 1.0, "the torso takes it all");
            Check(Wounds.DamageFactor(Zone.Arm, b) < 1.0 && Wounds.DamageFactor(Zone.Leg, b) < 1.0, "a limb a little less");
            Character c = Make(b);
            Wounds.OnHit(c, Zone.Torso, 5.0, b);
            Near(c.BleedRate, 0.0, "a graze does not bleed");
            Wounds.OnHit(c, Zone.Torso, 25.0, b);
            Near(c.BleedRate, b.BleedTorso, "a hard hit bleeds");
            Check(!c.LegWound && !c.ArmWound, "no limb hurt by a chest hit");
            double speed = Vitals.SpeedFactor(c, b);
            Wounds.OnHit(c, Zone.Leg, 20.0, b);
            Check(c.LegWound, "a leg hit hard: the leg is hurt");
            Near(Vitals.SpeedFactor(c, b), speed * b.WoundLegSpeed, "a limp");
            Near(c.BleedRate, b.BleedTorso + b.BleedLimb, "both wounds bleed");
            Wounds.OnHit(c, Zone.Arm, 16.0, b);
            Check(c.ArmWound && Wounds.AimFactor(c, b) > 1.0, "an arm hurt: the aim shakes");
            for (int i = 0; i < 20; ++i)
            {
                Wounds.OnHit(c, Zone.Torso, 40.0, b);
            }
            Near(c.BleedRate, b.BleedMax, "bleeding held to its most");
            Near(Wounds.Bleed(c, 2.0, b), b.BleedMax * 2.0, "two seconds' loss");
            Near(c.BleedRate, b.BleedMax, "a bad wound does not close by itself");
            Wounds.Bandage(c);
            Near(c.BleedRate, 0.0, "a bandage stops it");
            Check(c.LegWound && c.ArmWound, "but mends nothing");
            Wounds.Mend(c);
            Check(!c.LegWound && !c.ArmWound && c.BleedRate == 0.0, "a kit mends the limbs");
            Character small = Make(b);
            Wounds.OnHit(small, Zone.Arm, 12.0, b);
            double lost = 0.0;
            for (int i = 0; i < 200; ++i)
            {
                lost += Wounds.Bleed(small, 1.0, b);
            }
            Near(small.BleedRate, 0.0, "a small wound clots in time");
            Check(lost > 5.0 && lost < 20.0, "after a few points of health");
            small.BleedRate = double.NaN;
            Near(Wounds.Bleed(small, 1.0, b), 0.0, "no number: no bleeding");
            Wounds.OnHit(small, Zone.Torso, double.NaN, b);
            Near(small.BleedRate, 0.0, "nor from no damage");
            Wounds.OnHit(small, Zone.Head, 80.0, b);
            Near(small.BleedRate, 0.0, "the head's hit is its weapon's (no bleed counted)");
        }

        [Test]
        public void WoundsHealChoiceAndSave()
        {
            var l = new Loadout(new[] { WeaponData.Rifle(), WeaponData.Pistol() });
            l.HpNow = 100.0;
            l.Kits = 1;
            Check(string.IsNullOrEmpty(l.HealChoice()), "whole: nothing to use");
            l.Bleeding = true;
            Check(l.HealChoice() == "bandage", "bleeding at full health: a bandage");
            l.Bleeding = false;
            l.LimbHurt = true;
            Check(l.HealChoice() == "kit", "a hurt limb: the kit");
            var s = new LifeSave.State();
            s.BleedRate = 0.43;
            s.LegWound = true;
            var back = new LifeSave.State();
            Check(LifeSave.Read(LifeSave.Write(s), ref back) && back.BleedRate == 0.43 && back.LegWound && !back.ArmWound, "wounds go between servers");
            string old = LifeSave.Write(new LifeSave.State());
            int cut = old.IndexOf("bleed=", StringComparison.Ordinal);
            old = old.Remove(cut, old.IndexOf("\n", old.IndexOf("arm=", StringComparison.Ordinal), StringComparison.Ordinal) + 1 - cut);
            var fromOld = new LifeSave.State();
            fromOld.BleedRate = 9.0;
            Check(LifeSave.Read(old, ref fromOld) && fromOld.BleedRate == 0.0 && !fromOld.LegWound, "a text from before wounds reads as none");
            string bad = LifeSave.Write(s);
            int leg = bad.IndexOf("leg=1", StringComparison.Ordinal);
            bad = bad.Substring(0, leg) + "leg=7" + bad.Substring(leg + 5);
            var refused = new LifeSave.State();
            Check(!LifeSave.Read(bad, ref refused), "a damaged wound is refused");
        }

        [Test]
        public void WoundsNoNaturalHealingWhileBleeding()
        {
            var b = new Balance();
            Character c = Make(b);
            c.Health = 60.0;
            c.BleedRate = 0.25;
            Needs.TickHealth(c, 10.0, b);
            Near(c.Health, 60.0, "bleeding: no natural healing");
            Wounds.Bandage(c);
            Needs.TickHealth(c, 10.0, b);
            Check(c.Health > 60.0, "bound: it heals again");
        }

        [Test]
        public void WoundsFalls()
        {
            var b = new Balance();
            Character c = Make(b);
            double From(double metres) => Math.Sqrt(2.0 * 9.8 * metres);
            Near(Wounds.Fall(c, From(1.0), b), 0.0, "a step down: nothing");
            Near(Wounds.Fall(c, From(3.0), b), 0.0, "three metres: still nothing");
            double four = Wounds.Fall(c, From(4.0), b);
            Check(four > 5.0 && four < 15.0 && !c.LegWound, "four metres: a jolt, the legs hold");
            double six = Wounds.Fall(c, From(6.0), b);
            Check(six > 25.0 && c.LegWound, "six metres: hurt, and a broken leg");
            Check(Wounds.Fall(c, From(15.0), b) > 100.0, "fifteen: deadly");
            Near(Wounds.Fall(c, double.NaN, b), 0.0, "no number: no fall");
        }
    }
}
