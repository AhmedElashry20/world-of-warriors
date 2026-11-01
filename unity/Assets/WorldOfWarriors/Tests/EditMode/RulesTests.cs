// The game rules' tests in Unity (Window > General > Test Runner > EditMode > Run All): the same
// checks as the Unreal rules' unreal/RulesTests/rules_tests.cpp and the Godot test bed's
// tests/unit (test_progression, test_rules, test_needs, test_environment), so every port agrees on
// the numbers. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    public class RulesTests
    {
        static Character Make(Balance b) => Character.New(Character.DefaultAttributes(b), b);

        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        // ---- test_progression.gd ---------------------------------------------------------------

        [Test]
        public void TrainingRaisesSkillAndXp()
        {
            var b = new Balance();
            var c = Make(b);
            var r = Progression.Train(c, "strike", 1.0, 0, b);
            Check(c.Get(Skill.Melee) > 50.0, "melee improved");
            Near(r.Gains["melee"], 1.5 * Math.Pow(0.5, 1.3), "gain = base x (1 - skill/100)^1.3");
            Check(c.Xp > 0.0, "xp gained");
            Near(c.CombatProficiency(), 50.0 + r.Gains["melee"] * 0.35, "proficiency follows melee at 35%");
            Near(c.Get(Attr.Strength), Character.DefaultAttributes(b)[0], "training never raises attributes");
        }

        [Test]
        public void UnknownActivityDoesNothing()
        {
            var b = new Balance();
            var c = Make(b);
            var r = Progression.Train(c, "teleport", 1.0, 0, b);
            Check(r.Gains.Count == 0, "no gains");
            Near(c.Xp, 0.0, "no xp");
        }

        [Test]
        public void DailySoftLimit()
        {
            var b = new Balance();
            var c = Make(b);
            double first = Progression.Train(c, "jump", 1.0, 0, b).Gains["fitness"];
            for (int i = 0; i < 30; ++i)
            {
                Progression.Train(c, "jump", 1.0, 0, b);
            }
            double tired = Progression.Train(c, "jump", 1.0, 0, b).Gains["fitness"];
            Check(tired < first * 0.3, "repeating the same activity on one day yields far less");
            double nextDay = Progression.Train(c, "jump", 1.0, 1, b).Gains["fitness"];
            Check(nextDay > tired * 2.0, "fresh day restores gains");
        }

        [Test]
        public void DiminishingReturnsAndCap()
        {
            var b = new Balance();
            Check(Progression.GainFor(30, 1, 1, 1, 100, b) > Progression.GainFor(80, 1, 1, 1, 100, b), "higher skill gains less");
            var c = Make(b);
            c.Set(Skill.Melee, b.SkillCap - 0.0001);
            for (int day = 0; day < 200; ++day)
            {
                Progression.Train(c, "strike", 5.0, day, b);
            }
            Check(c.Get(Skill.Melee) <= b.SkillCap, "never exceeds cap");
        }

        [Test]
        public void Levels()
        {
            var b = new Balance();
            var c = Make(b);
            Near(Progression.XpForLevel(1, b), 100.0, "level 1 needs 100");
            Near(Progression.XpForLevel(4, b), 800.0, "level 4 needs round(100 x 4^1.5) = 800");
            Near(Progression.XpForLevel(2, b), 283.0, "level 2 needs 283");
            double need = Progression.XpForLevel(1, b);
            Check(Progression.AddXp(c, need - 1.0, b) == 0, "just short of level 2");
            Check(Progression.AddXp(c, 1.0, b) == 1, "reaches level 2");
            Check(c.Level == 2, "level is 2");
            Check(c.FreePoints == 1, "a level gives one attribute point");
            Check(Progression.SpendPoint(c, Attr.Strength, b), "spend the point");
            Check(c.FreePoints == 0, "point used");
            Check(!Progression.SpendPoint(c, Attr.Strength, b), "no point left");
            c.FreePoints = 1;
            c.Set(Attr.Agility, b.AttributeCap);
            Check(!Progression.SpendPoint(c, Attr.Agility, b), "attribute cap of 20");
            Near(c.Xp, 0.0, "xp carried correctly");
            Check(Progression.AddXp(c, 1e12, b) == b.MaxLevel - 2, "stops at max level");
            Check(c.Level == b.MaxLevel, "max level");
        }

        [Test]
        public void AgingIsAShiftNotAPunishment()
        {
            var b = new Balance();
            var c = Make(b);
            var before = (double[])c.Attrs.Clone();
            Near(Progression.PhysicalFactor(c, b), 1.0, "full body at 18");
            Near(Progression.WisdomBonus(c, b), 0.0, "no wisdom bonus yet");
            Progression.ApplyBirthday(c, 28, b);
            Near(Progression.PhysicalFactor(c, b), 1.0, "still 1.0 at 28");
            Near(Progression.WisdomBonus(c, b), 0.08, "wisdom (28 - 18) x 0.8%");
            Progression.ApplyBirthday(c, 33, b);
            Near(Progression.PhysicalFactor(c, b), 0.95, "-1% a year after 28");
            Progression.ApplyBirthday(c, 70, b);
            Near(Progression.PhysicalFactor(c, b), 0.8, "floor 0.8");
            Near(Progression.WisdomBonus(c, b), 0.15, "wisdom capped at 15%");
            CollectionAssert.AreEqual(before, c.Attrs, "aging never changes stored attributes");
            var young = Make(b);
            Check(Vitals.MaxStamina(c, b) < Vitals.MaxStamina(young, b), "age lowers max stamina");
            double tOld = Progression.Train(c, "strike", 1.0, 0, b).Gains["melee"];
            double tYoung = Progression.Train(young, "strike", 1.0, 0, b).Gains["melee"];
            Near(tOld, tYoung, "age does not slow melee learning");
            b.Activities["drill"] = new Dictionary<string, double> { ["tactics"] = 1.0 };
            double wOld = Progression.Train(c, "drill", 1.0, 0, b).Gains["tactics"];
            double wYoung = Progression.Train(young, "drill", 1.0, 0, b).Gains["tactics"];
            Near(wOld, wYoung * 1.15, "wisdom boosts tactics gains");
        }

        [Test]
        public void AgeFollowsTheWorldCalendar()
        {
            var b = new Balance();
            var c = Make(b);
            Check(Progression.AgeOnDay(c, 5000, b) == b.StartAge, "no start day known: no aging");
            c.StartDay = 10;
            Check(Progression.AgeOnDay(c, 10, b) == b.StartAge, "18 on its first day");
            Check(Progression.AgeOnDay(c, 10 + b.WorldDaysPerYear, b) == b.StartAge + 1, "a year a WorldDaysPerYear");
            var had = Progression.CatchUpBirthdays(c, 10 + 3 * b.WorldDaysPerYear, b);
            Check(had.Count == 3 && had[2] == b.StartAge + 3 && c.LastBirthdayAge == b.StartAge + 3, "three birthdays caught up");
        }

        // ---- test_rules.gd ---------------------------------------------------------------------

        [Test]
        public void NameRulesAcceptAndRefuse()
        {
            Assert.AreEqual("", NameRules.Validate("Saif"), "latin name");
            Assert.AreEqual("", NameRules.Validate("سيف الدين"), "arabic name with space");
            Assert.AreEqual("", NameRules.Validate("  Omar_7  "), "trimmed, digits and underscore");
            Assert.AreEqual("", NameRules.Validate("Al"), "two letters are enough");
            Assert.AreEqual("create.err_name_short", NameRules.Validate("a"), "too short");
            Assert.AreEqual("create.err_name_long", NameRules.Validate(new string('a', 17)), "too long");
            Assert.AreEqual("create.err_name_chars", NameRules.Validate("Sa  if"), "double space");
            Assert.AreEqual("create.err_name_chars", NameRules.Validate("<script>"), "markup");
            Assert.AreEqual("create.err_name_chars", NameRules.Validate("1234"), "digits only");
            Assert.AreEqual("create.err_name_chars", NameRules.Validate("سـيف"), "tatweel not allowed");
            Assert.AreEqual("", NameRules.Validate(new string('س', 16)), "16 arabic letters fit");
            Assert.AreEqual("create.err_name_chars", NameRules.Validate("ab😀"), "an emoji is refused");
        }

        [Test]
        public void AttributePointBuy()
        {
            var b = new Balance();
            var a = Character.DefaultAttributes(b);
            Near(AttributeRules.TotalBudget(b), 6 * 5.0 + 6.0, "5 each plus 6 points");
            Assert.AreEqual("", AttributeRules.Validate(a, b), "default spread valid");
            Check(!AttributeRules.CanAdjust(a, Attr.Strength, 1.0, b), "cannot raise without free points");
            Check(AttributeRules.CanAdjust(a, Attr.Tactical, -1.0, b), "can lower");
            a[(int)Attr.Tactical] = 5.0;
            Check(!AttributeRules.CanAdjust(a, Attr.Tactical, -1.0, b), "never below the base of 5");
            Assert.AreEqual("create.err_points_left", AttributeRules.Validate(a, b), "unspent points");
            a[(int)Attr.Strength] = 7.0;
            Assert.AreEqual("", AttributeRules.Validate(a, b), "rebalanced spread valid");
            for (int i = 0; i < a.Length; ++i)
            {
                a[i] = 5.0;
            }
            a[(int)Attr.Strength] = 9.0;
            a[(int)Attr.Agility] = 7.0;
            Assert.AreEqual("", AttributeRules.Validate(a, b), "extreme but legal spread");
            Check(!AttributeRules.CanAdjust(a, Attr.Strength, 1.0, b), "max 9 at creation");
            a[(int)Attr.Strength] = 10.0;
            a[(int)Attr.Agility] = 6.0;
            Assert.AreEqual("create.err_attributes", AttributeRules.Validate(a, b), "10 at creation rejected");
        }

        [Test]
        public void VitalsNumbers()
        {
            var b = new Balance();
            var c = Make(b);
            var v = new Vitals();
            v.Reset(c, b);
            double full = Vitals.MaxStamina(c, b);
            Near(full, 70.0 + 6.0 * c.Get(Attr.Stamina), "max stamina = 70 + 6 x Stamina");
            Near(Vitals.MaxHealth(c, b), 80.0 + 4.0 * c.Get(Attr.Endurance), "max health = 80 + 4 x Endurance");
            Near(Vitals.CarryCapacity(c, b), 20.0 + 1.5 * c.Get(Attr.Strength), "carry = 20 + 1.5 x Strength");
            Check(v.Spend(c, b.JumpStaminaCost, b), "can jump");
            Check(c.Fatigue > 0.0, "exertion causes fatigue");
            Check(!v.Spend(c, full * 2.0, b), "cannot overspend");
            v.Tick(c, 0.5, false, b);
            Near(v.Stamina, full - b.JumpStaminaCost, "no regen during delay");
            v.Tick(c, b.StaminaRegenDelay + 10.0, false, b);
            Check(v.Stamina > full - b.JumpStaminaCost, "regenerates after delay");
            c.Fatigue = 100.0;
            Near(Vitals.MaxStamina(c, b), full * 0.6, "fatigue 100: max stamina -40%");
            Check(Vitals.SpeedFactor(c, b) < 1.0, "fatigue slows movement");
            double f = c.Fatigue;
            v.Tick(c, 1.0, true, b);
            Near(f - c.Fatigue, b.RestingFatigueRecoveryPerSec, "resting recovers fatigue faster");
        }

        [Test]
        public void CarryLoad()
        {
            var b = new Balance();
            var c = Make(b);
            Check(!Vitals.IsOverloaded(c, b), "starter kit is light");
            Needs.AddItem(c, "item.canned", 100);
            Check(Vitals.IsOverloaded(c, b), "100 cans is too heavy");
        }

        // ---- test_needs.gd ---------------------------------------------------------------------

        [Test]
        public void NewCharacterSupplies()
        {
            var b = new Balance();
            var c = Make(b);
            Near(c.Hunger, 100.0, "starts fed");
            Near(c.Thirst, 100.0, "starts hydrated");
            Near(c.FlaskMl, b.FlaskCapacityMl, "full flask");
            Check(c.Supplies["item.dates"] == 3, "starter dates");
        }

        [Test]
        public void NeedsDecayFollowsSpecRates()
        {
            var b = new Balance();
            var day = Make(b);
            Needs.Tick(day, 2.0, 1.0, 8.0, false, b);
            Near(day.Hunger, 100.0 - 2.0 * 1.6, "food -1.6 per hour");
            Near(day.Thirst, 100.0 - 2.0 * 3.2, "water -3.2 per hour");
            var hot = Make(b);
            Needs.Tick(hot, 2.0, 1.0, 13.0, false, b);
            Near(hot.Thirst, 100.0 - 2.0 * 4.4, "water -4.4 per hour at midday");
            var night = Make(b);
            Needs.Tick(night, 2.0, 1.0, 23.0, false, b);
            Near(night.Thirst, 100.0 - 2.0 * 2.0, "water -2 per hour at night");
            Check(Needs.IsNight(5.0, b) && !Needs.IsNight(6.0, b) && Needs.IsNight(19.5, b), "night window");
            var sprint = Make(b);
            Needs.Tick(sprint, 2.0, b.SprintNeedsMultiplier, 8.0, false, b);
            Near(sprint.Hunger, 100.0 - 2.0 * 1.6 * 1.8, "sprinting x1.8");
            var asleep = Make(b);
            Needs.Tick(asleep, 2.0, 1.0, 8.0, true, b);
            Check(asleep.Hunger > day.Hunger, "sleeping costs less");
        }

        [Test]
        public void LowAndCriticalNeeds()
        {
            var b = new Balance();
            var c = Make(b);
            double full = Vitals.MaxStamina(c, b);
            c.Hunger = 10.0;
            Near(Vitals.MaxStamina(c, b), full * 0.8, "food below 25: max stamina -20%");
            c.Thirst = 10.0;
            Near(Needs.RegenFactor(c, b), 0.6, "water below 25: regen -40%");
            c.Health = 50.0;
            Needs.TickHealth(c, 1.0, b);
            Near(c.Health, 50.0, "low but not critical: no drain, no healing");
            c.Thirst = 4.0;
            Needs.TickHealth(c, 10.0, b);
            Near(c.Health, 44.0, "critical water drains 0.6/s");
            c.Hunger = 4.0;
            Needs.TickHealth(c, 10.0, b);
            Near(c.Health, 44.0 - 9.5, "water and food together drain 0.95/s");
            c.Health = 2.0;
            Needs.TickHealth(c, 100.0, b);
            Near(c.Health, 1.0, "health floor (no death system yet)");
        }

        [Test]
        public void HealingAndInjury()
        {
            var b = new Balance();
            var c = Make(b);
            double maxHp = Vitals.MaxHealth(c, b);
            c.Health = maxHp * 0.5;
            Needs.TickHealth(c, 5.0, b);
            Near(c.Health, maxHp * 0.5 + 4.0, "fed characters heal 0.8/s");
            c.Health = maxHp * 0.2;
            Check(Vitals.IsInjured(c, b), "below 30% is injured");
            var fine = Make(b);
            Near(Vitals.SpeedFactor(c, b), Vitals.SpeedFactor(fine, b) * 0.75, "injured: -25% speed");
            Needs.TickHealth(c, 1000.0, b);
            Near(c.Health, Vitals.InjuryThreshold(c, b), "natural healing stops at the injury threshold");
            for (int i = 0; i < 100; ++i)
            {
                Needs.TickHealth(c, 1.0, b);
            }
            Near(c.Health, Vitals.InjuryThreshold(c, b), "and stays there, tick after tick, until a medkit");
            var grazed = Make(b);
            grazed.Health = Vitals.InjuryThreshold(grazed, b) + 1.0;
            Needs.TickHealth(grazed, 1000.0, b);
            Near(grazed.Health, Vitals.MaxHealth(grazed, b), "above the threshold: heals all the way");
        }

        [Test]
        public void EatingAndRawFood()
        {
            var b = new Balance();
            var c = Make(b);
            c.Hunger = 50.0;
            Check(Needs.Eat(c, "item.dates", b).Ok, "eat dates");
            Near(c.Hunger, 62.0, "dates restore 12");
            Check(c.Supplies["item.dates"] == 2, "one date used");
            Assert.AreEqual("needs.err_none_left", Needs.Eat(c, "item.meat_raw", b).Error, "cannot eat what you do not have");
            Needs.AddItem(c, "item.meat_raw", 1);
            double h = c.Health;
            var raw = Needs.Eat(c, "item.meat_raw", b);
            Check(raw.Ok && raw.Sick, "raw meat is eaten and flagged");
            Near(c.Fatigue, b.RawFoodFatigue, "raw meat adds fatigue");
            Near(c.Health, h, "raw meat does not cost health");
            Check(!c.Supplies.ContainsKey("item.meat_raw"), "empty stacks are removed");
            Assert.AreEqual("needs.err_not_food", Needs.Eat(c, "item.water_flask", b).Error, "non-food rejected");
        }

        [Test]
        public void FlaskAndSources()
        {
            var b = new Balance();
            var c = Make(b);
            c.Thirst = 30.0;
            Near(Needs.DrinkFlask(c, b), b.DrinkMl, "one draught");
            Near(c.Thirst, 30.0 + b.DrinkMl * b.WaterPerMl, "thirst restored");
            c.FlaskMl = 100.0;
            Near(Needs.DrinkFlask(c, b), 100.0, "last drops");
            Near(Needs.DrinkFlask(c, b), 0.0, "empty flask");
            Near(Needs.RefillFlask(c, b), b.FlaskCapacityMl, "refill amount");
            Needs.DrinkFromSource(c);
            Near(c.Thirst, 100.0, "drink fully from a well");
        }

        [Test]
        public void SleepRules()
        {
            var b = new Balance();
            var c = Make(b);
            Check(!Needs.CanSleep(c, 12.0, b), "not at noon when rested");
            Check(Needs.CanSleep(c, 22.0, b), "at night");
            c.Fatigue = 60.0;
            Check(Needs.CanSleep(c, 12.0, b), "when exhausted");
            Near(Needs.HoursUntilWake(22.0, b), 8.0, "22:00 to 06:00");
            Near(Needs.HoursUntilWake(5.5, b), 24.5, "too close to wake time sleeps a full day");
            Needs.Sleep(c, 8.0, b);
            Near(c.Fatigue, 0.0, "fatigue cleared");
            Check(c.Hunger < 100.0 && c.Hunger > 100.0 - 8.0 * b.FoodPerGameHour, "slept at the reduced rate");
        }

        // ---- test_environment.gd ---------------------------------------------------------------

        [Test]
        public void WindIsDeterministicAndBounded()
        {
            var b = new Balance();
            var a = new Wind();
            var w = new Wind();
            foreach (double t in new[] { 0.0, 3.3, 47.0, 600.0 })
            {
                a.Time = t;
                w.Time = t;
                var va = a.Vector(b);
                var vb = w.Vector(b);
                Check(va.X == vb.X && va.Y == vb.Y, "same time gives same wind");
                double s = a.Speed(b);
                Check(s >= b.WindMinSpeed - 0.001 && s <= b.WindMaxSpeed + 0.001, "speed within 3..17 m/s");
            }
        }

        [Test]
        public void HeadwindSlowsAndTires()
        {
            var b = new Balance();
            var north = new Vec3(0, 0, -1);
            var head = new Vec2(0, 10);
            var tail = new Vec2(0, -10);
            Check(Wind.MoveFactor(north, head, b) < 1.0, "headwind slows");
            Check(Wind.MoveFactor(north, tail, b) > 1.0, "tailwind helps a little");
            Check(Wind.Effort(north, head, b) > 1.0, "headwind costs effort");
            Near(Wind.Effort(north, tail, b), 1.0, "tailwind costs nothing");
            Near(Wind.MoveFactor(north, new Vec2(10, 0), b), 1.0, "pure crosswind neither helps nor hinders");
            Near(Wind.MoveFactor(north, new Vec2(0, 17), b), 0.68, "full headwind: -32%");
            Near(Wind.MoveFactor(north, new Vec2(0, -17), b), 1.06, "full tailwind: +6%");
            Near(Wind.MoveFactor(north, new Vec2(0, 1000), b), 0.68, "headwind penalty capped");
            Near(Wind.MoveFactor(north, new Vec2(0, 3), b), 1.0, "a 3 m/s breeze does nothing");
            Near(Wind.Effort(north, new Vec2(0, 17), b), 1.6, "full headwind effort");
        }

        [Test]
        public void FixedWindOverride()
        {
            var b = new Balance();
            var w = new Wind();
            w.SetFixed(new Vec2(3, 4));
            Near(w.Speed(b), 5.0, "fixed speed");
            w.Time = 0.0;
            w.Release();
            var a = w.Vector(b);
            var natural = new Wind().Vector(b);
            Check(a.X == natural.X && a.Y == natural.Y, "release returns to the natural wind");
        }

        [Test]
        public void Surfaces()
        {
            var b = new Balance();
            var expected = new Dictionary<string, double[]>
            {
                ["road"] = new[] { 1.0, 1.0 }, ["gravel"] = new[] { 0.95, 1.05 }, ["grass"] = new[] { 0.95, 1.0 },
                ["rock"] = new[] { 0.9, 1.15 }, ["sand"] = new[] { 0.86, 1.25 }, ["water"] = new[] { 0.7, 1.3 },
            };
            foreach (var kv in expected)
            {
                Near(Terrain.SpeedFactor(kv.Key, 0.0, b), kv.Value[0], kv.Key + " speed");
                Near(Terrain.Effort(kv.Key, 0.0, b), kv.Value[1], kv.Key + " stamina");
            }
            Near(Terrain.SpeedFactor("lava", 0.0, b), 0.86, "unknown surface falls back to sand");
        }

        [Test]
        public void Slopes()
        {
            var b = new Balance();
            double r = 1.0 / Math.Sqrt(2.0);
            var up = new Vec3(0, r, r);  // ground rising towards -Z
            var north = new Vec3(0, 0, -1);
            Near(Terrain.Grade(north, up), 1.0, "45 degree climb is grade 1");
            Near(Terrain.Grade(new Vec3(0, 0, 1), up), -1.0, "descending is negative");
            Near(Terrain.Grade(new Vec3(1, 0, 0), up), 0.0, "traversing is flat");
            Check(Terrain.SpeedFactor("road", 0.3, b) < Terrain.SpeedFactor("road", 0.0, b), "uphill slower");
            Check(Terrain.SpeedFactor("road", -0.3, b) > Terrain.SpeedFactor("road", 0.0, b), "downhill a little faster");
            Check(Terrain.Effort("road", 0.3, b) > Terrain.Effort("road", -0.3, b), "climbing costs more than descending");
            Near(Terrain.SpeedFactor("road", 0.2, b), 1.0 - 0.2 * 1.8, "uphill -(grade x 1.8)");
            Near(Terrain.SpeedFactor("road", 50.0, b), 0.35, "uphill penalty capped at 65%");
            Near(Terrain.SpeedFactor("road", -50.0, b), 1.12, "downhill bonus capped at 12%");
        }

        [Test]
        public void StrainBuildsFatigue()
        {
            var b = new Balance();
            var c = Make(b);
            var v = new Vitals();
            v.Strain(c, 1.0, 10.0, b);
            Near(c.Fatigue, 0.0, "easy going adds no fatigue");
            v.Strain(c, 1.6, 10.0, b);
            Check(c.Fatigue > 0.0, "hard going adds fatigue");
            var tough = Make(b);
            tough.Set(Attr.Endurance, 65.0);
            v.Strain(tough, 1.6, 10.0, b);
            Check(tough.Fatigue < c.Fatigue, "endurance reduces strain fatigue");
        }

        // ---- Wounds (unreal/RulesTests wounds; the test bed's bleeding, leg, arm, fall) -------------

        [Test]
        public void WoundsBleedLimpShakeAndFall()
        {
            var b = new Balance();
            var c = Make(b);
            Wounds.OnHit(c, Zone.Torso, 9.0, b);
            Near(c.BleedRate, 0.0, "a light hit: no wound");
            Wounds.OnHit(c, Zone.Head, 30.0, b);
            Near(c.BleedRate, 0.0, "the head: none");
            Wounds.OnHit(c, Zone.Torso, 20.0, b);
            Near(c.BleedRate, 0.25, "the torso: 0.25 a second");
            Near(Wounds.Bleed(c, 10.0, b), 2.5, "10 s: 2.5 lost");
            Wounds.OnHit(c, Zone.Leg, 20.0, b);
            Check(c.LegWound && Wounds.SpeedFactor(c, b) < 1.0, "a hard hit in the leg: a limp");
            Wounds.OnHit(c, Zone.Arm, 20.0, b);
            Near(Wounds.AimFactor(c, b), 1.3, "in the arm: the aim shakes");
            Wounds.Mend(c);
            Check(!c.LegWound && !c.ArmWound && c.BleedRate == 0.0, "a kit mends it all");
            Near(Wounds.Fall(c, 7.9, b), 0.0, "a 3 m drop: nothing");
            Near(Wounds.Fall(c, 14.0, b), 72.0, "14 m/s: (14 - 8) x 12");
            Check(c.LegWound, "and the leg broken");
        }
    }
}
