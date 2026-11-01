// Life mode's survival in Unity: the campfire cooks raw meat in 8 s and burns it 15 s later, one dish
// at a time; wells refill, the sea does not; palms and rations once a day each; quick eat picks well;
// the calendar, supply changes, swimming and sleep. The same checks as the Unreal rules'
// unreal/RulesTests/life_tests.cpp, the same numbers and check messages. Plain NUnit: they also run
// outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Life;

    public class LifeTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        static void Eq(string got, string want, string what) => Assert.That(got == want, $"{what} (got \"{got}\", want \"{want}\")");

        // A new character carries starting food: emptied here, so each test says what it has.
        static Character Fresh()
        {
            var b = new Balance();
            Character c = Character.New(Character.DefaultAttributes(b), b);
            c.Supplies.Clear();
            return c;
        }

        static int Count(Character c, string id) => c.Supplies.TryGetValue(id, out int n) ? n : 0;

        [Test]
        public void LifeCampfireCooksAndBurns()
        {
            var b = new Balance();
            Character c = Fresh();
            var f = new Campfire();
            Check(f.PutOn(c).Length == 0 && string.IsNullOrEmpty(f.PromptFor(c).Key), "nothing raw: nothing to cook, no prompt");
            Needs.AddItem(c, "item.meat_raw", 2);
            Eq(f.PromptFor(c).Key, "prompt.cook", "raw meat: the cook prompt");
            Eq(f.PutOn(c), "item.meat_raw", "on the fire");
            Check(Count(c, "item.meat_raw") == 1 && f.IsCooking(), "one taken from the supplies, cooking");
            Check(f.PutOn(c).Length == 0, "one dish at a time");
            f.Step(4.0, b);
            Near(f.Progress(b), 0.5, "half way at 4 s", 1e-12);
            Eq(f.PromptFor(c).Key, "prompt.cooking", "the progress prompt");
            f.Step(4.0, b);
            Eq(f.Dish(), "item.meat_cooked", "cooked at 8 s");
            Eq(f.PromptFor(c).Key, "prompt.take_from_fire", "ready to take");
            Eq(f.TakeOff(c), "item.meat_cooked", "taken off");
            Check(Count(c, "item.meat_cooked") == 1 && f.Dish().Length == 0, "into the supplies, the fire free");
            f.PutOn(c);
            f.Step(8.0, b);
            f.Step(14.9, b);
            Eq(f.Dish(), "item.meat_cooked", "not burnt before 15 s");
            f.Step(0.2, b);
            Eq(f.Dish(), "item.meat_burnt", "left on too long: burnt");
            f.Step(100.0, b);
            Eq(f.Dish(), "item.meat_burnt", "and it stays burnt");
            Check(f.TakeOff(c) == "item.meat_burnt" && f.TakeOff(c).Length == 0, "taken once");
        }

        [Test]
        public void LifeWaterSources()
        {
            var b = new Balance();
            Character c = Fresh();
            c.Thirst = 20.0;
            c.FlaskMl = 100.0;
            DrinkResult sea = DrinkAt(c, Water.Sea, b);
            Check(!sea.Ok && sea.Key == "needs.err_sea_water" && c.Thirst == 20.0 && c.FlaskMl == 100.0, "sea water: refused, nothing changes");
            DrinkResult well = DrinkAt(c, Water.Well, b);
            Check(well.Ok && c.Thirst == 100.0 && c.FlaskMl == b.FlaskCapacityMl, "a well: drunk your fill and the flask full");
            Near(well.FilledMl, b.FlaskCapacityMl - 100.0, "the flask topped up by what it lacked", 1e-9);
            c.Thirst = 50.0;
            Check(DrinkAt(c, Water.River, b).Ok && c.Thirst == 100.0, "a river too");
        }

        [Test]
        public void LifeDailyGathering()
        {
            var b = new Balance();
            Character c = Fresh();
            var d = new Daily();
            Check(Gather(c, d, "palm_3", "palm", 1, b) == 3 && Count(c, "item.dates") == 3, "a palm: three dates");
            Check(Gather(c, d, "palm_3", "palm", 1, b) == 0 && Count(c, "item.dates") == 3, "not twice the same day");
            Check(Gather(c, d, "palm_4", "palm", 1, b) == 3, "another palm is another source");
            Check(Gather(c, d, "palm_3", "palm", 2, b) == 3, "the next day it gives again");
            Check(Gather(c, d, "camp", "rations", 1, b) == 3 && Count(c, "item.meat_raw") == 2 && Count(c, "item.bread") == 1,
                "rations: two raw meat and a bread");
            Check(Gather(c, d, "camp", "well", 1, b) == 0, "a well gives no items");
            var other = new Daily();
            Character c2 = Fresh();
            Check(Gather(c2, other, "palm_3", "palm", 1, b) == 3, "each character has its own day (another player picks too)");
        }

        [Test]
        public void LifeBestFood()
        {
            Character c = Fresh();
            Check(BestFood(c).Length == 0, "nothing: nothing to eat");
            Needs.AddItem(c, "item.meat_raw");
            Eq(BestFood(c), "item.meat_raw", "only raw: raw it is");
            Needs.AddItem(c, "item.dates");
            Needs.AddItem(c, "item.meat_cooked");
            c.Hunger = 85.0;
            Eq(BestFood(c), "item.dates", "a little hungry: the dates (no waste)");
            c.Hunger = 40.0;
            Eq(BestFood(c), "item.meat_cooked", "very hungry: the grilled meat");
            Needs.AddItem(c, "item.water_flask");
            Check(BestFood(c) != "item.water_flask", "a flask is not food");
            c.Supplies.Remove("item.dates");
            c.Supplies.Remove("item.meat_cooked");
            c.Hunger = 99.0;
            Eq(BestFood(c), "item.meat_raw", "raw only when nothing else is left");
        }

        [Test]
        public void LifeCalendar()
        {
            var b = new Balance();
            Near(HourAt(0.0, b), 8.0, "a world starts at 08:00", 1e-12);
            Near(HourAt(60.0, b), 9.0, "a real minute is an in-game hour", 1e-12);
            Check(DayAt(0.0, b) == 1 && DayAt(15.9 * 60.0, b) == 1 && DayAt(16.0 * 60.0, b) == 2, "day 2 at midnight (16 real minutes in)");
            Near(HourAt(16.0 * 60.0, b), 0.0, "midnight", 1e-9);
            Near(GameHours(30.0, b), 0.5, "half an hour in 30 s", 1e-12);
            Check(DayAt(-5.0, b) == 1, "never before day 1");
        }

        [Test]
        public void LifeSupplyChanges()
        {
            var written = new Dictionary<string, int> { ["item.dates"] = 3, ["item.bread"] = 1 };
            Check(SupplyChanges(written, written).Count == 0, "nothing changed: nothing to write");
            var d = SupplyChanges(written, new Dictionary<string, int> { ["item.dates"] = 1, ["item.meat_raw"] = 2 });
            Check(d.Count == 3 && d["item.dates"] == -2 && d["item.meat_raw"] == 2 && d["item.bread"] == -1,
                "two dates eaten, two meats gained, the bread gone");
            Check(SupplyChanges(new Dictionary<string, int>(), new Dictionary<string, int> { ["item.dates"] = 0 }).Count == 0, "a zero count is no change");
        }

        [Test]
        public void LifeSwimmingAndDrowning()
        {
            var b = new Balance();
            Character c = Fresh();
            var body = new Vitals();
            body.Reset(c, b);
            Check(!IsDeep(1.1, b) && IsDeep(1.3, b), "deeper than 1.2 m: swimming");
            double start = body.Stamina;
            Check(SwimStep(c, body, true, 1.0, b) == 0.0, "with stamina: no harm");
            Near(start - body.Stamina, 4.0, "4 stamina a second swimming", 1e-9);
            SwimStep(c, body, false, 1.0, b);
            Near(start - body.Stamina, 5.5, "1.5 a second floating", 1e-9);
            Near(c.Fatigue, 1.0, "tiring 0.5 a second", 1e-9);
            body.Tick(c, 0.5, false, b);
            Near(start - body.Stamina, 5.5, "no breath back while swimming", 1e-9);
            double lost = 0.0;
            for (int i = 0; i < 600 && lost == 0.0; ++i)
            {
                lost = SwimStep(c, body, true, 0.1, b);
            }
            Check(body.Stamina == 0.0 && Math.Abs(lost - 0.6) < 1e-9, "out of stamina: drowning, 6 health a second");
            Check(SwimStep(c, body, true, -1.0, b) == 0.0, "a bad frame does nothing");
        }

        [Test]
        public void LifeSleepPlan()
        {
            var b = new Balance();
            Character c = Fresh();
            c.Fatigue = 0.0;
            SleepPlan noon = PlanSleep(c, 12.0, b);
            Check(!noon.Ok && noon.Key == "toast.not_tired", "rested at noon: not tired enough");
            c.Fatigue = 50.0;
            SleepPlan tired = PlanSleep(c, 12.0, b);
            Check(tired.Ok && Math.Abs(tired.Hours - 18.0) < 1e-9 && tired.RealSeconds == b.SleepRealSeconds,
                "tired at noon: sleeps until 06:00 (18 h), a 30 s lie-down");
            c.Fatigue = 0.0;
            SleepPlan night = PlanSleep(c, 22.0, b);
            Check(night.Ok && Math.Abs(night.Hours - 8.0) < 1e-9, "at 22:00 anyone may sleep: 8 h until 06:00");
        }
    }
}
