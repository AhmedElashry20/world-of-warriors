// Melee in Unity: the prototype's fist damage formula, the nearest target in reach and ahead, one
// strike per press and per cooldown. The same checks as the Unreal rules'
// unreal/RulesTests/melee_tests.cpp, the same numbers and check messages. Plain NUnit: they also run
// outside Unity (unity/RulesCi, `dotnet test`).
using System;
using NUnit.Framework;

namespace Wow.Tests
{
    public class MeleeTests
    {
        static Character Make(Balance b) => Character.New(Character.DefaultAttributes(b), b);

        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        [Test]
        public void MeleeDamageFormula()
        {
            var b = new Balance();
            Character c = Make(b);
            double str = c.Get(Attr.Strength);
            Near(Melee.Damage(c, b), 14.0 * (1.0 + (str - 5.0) * 0.05) * (0.8 + 50.0 / 250.0), "at 18, skill 50");
            c.Set(Skill.Melee, 100.0);
            Check(Melee.Damage(c, b) > 14.0 * (1.0 + (str - 5.0) * 0.05), "trained hands hit harder");
            Progression.ApplyBirthday(c, 38, b);
            Check(Melee.Damage(c, b) < 14.0 * (1.0 + (str - 5.0) * 0.05) * 1.2, "and age takes a little back");
        }

        [Test]
        public void MeleePickAndStrikes()
        {
            var b = new Balance();
            var me = new Vec3(0.0, 0.0, 0.0);
            // Facing yaw 0: -Z is ahead.
            var t = new[] { new Vec3(0.0, 0.0, -2.0), new Vec3(0.0, 0.0, -1.0), new Vec3(0.0, 0.0, 1.0), new Vec3(0.0, 0.0, -4.0), new Vec3(0.0, 3.0, -1.0) };
            Check(Melee.Pick(me, 0.0, t, b) == 1, "the nearest ahead (not the one behind, not the one up a wall)");
            Check(Melee.Pick(me, WowMath.Pi, t, b) == 2, "turned round: the one behind");
            Check(Melee.Pick(me, 0.0, new[] { new Vec3(0.0, 0.0, -4.0) }, b) == -1, "out of reach");
            Check(Melee.Pick(me, 0.0, new[] { new Vec3(1.5, 0.0, -0.5) }, b) == -1, "too far to the side");
            Check(Melee.Pick(me, 0.0, new Vec3[0], b) == -1, "nobody");
            var s = new Melee.Striker();
            Check(s.Step(true, 0.016, b), "a press strikes");
            Check(!s.Step(true, 0.016, b), "held: not again");
            Check(!s.Step(false, 0.016, b) && !s.Step(true, 0.016, b), "pressed again within the cooldown: no");
            Check(!s.Step(false, b.FistCooldown, b) && s.Step(true, 0.016, b), "after it: yes");
        }

        [Test]
        public void MeleeReflexesQuickenTheHands()
        {
            var b = new Balance();
            Character c = Make(b);
            c.Set(Attr.Reflexes, 15.0);
            double quick = Vitals.StrikeTimeFactor(c, b);
            Check(quick < 1.0, "quick reflexes: a shorter cooldown");
            var s = new Melee.Striker();
            Check(s.Step(true, 0.016, b, quick), "a press strikes");
            Check(!s.Step(false, b.FistCooldown * quick - 0.01, b, quick) && !s.Step(true, 0.0, b, quick), "not before the shorter cooldown");
            Check(!s.Step(false, 0.02, b, quick) && s.Step(true, 0.0, b, quick), "and again right after it");
            var odd = new Melee.Striker();
            Check(odd.Step(true, 0.016, b, double.NaN) && !odd.Step(false, b.FistCooldown - 0.01, b) && !odd.Step(true, 0.0, b), "no number: the plain cooldown");
        }
    }
}
