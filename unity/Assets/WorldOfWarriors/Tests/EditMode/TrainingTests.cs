// Training in Unity: the moving activities' meters (as the Godot test bed's player), what one unit of
// training gives (the experience it reports), the batches sent to the backend, merging a body's
// training into an older record, and aging by the world calendar. The same checks as the Unreal
// rules' unreal/RulesTests/training_tests.cpp, the same numbers and check messages. Plain NUnit: they
// also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    public class TrainingTests
    {
        static Character Make(Balance b) => Character.New(Character.DefaultAttributes(b), b);

        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        static Character.Practice P(int day, double amount) => new Character.Practice { Day = day, Amount = amount };

        [Test]
        public void TrainingMeters()
        {
            var b = new Balance();
            var m = new Training.Meters();
            int sprints = 0;
            for (int i = 0; i < 100; ++i)
            {
                sprints += m.Step(0.5, true, 1.0, b).Count;
            }
            Check(sprints == 2, "50 m sprinted on a road: two units of 25 m");
            var sand = new Training.Meters();
            int hard = 0;
            for (int i = 0; i < 100; ++i)
            {
                hard += sand.Step(0.5, true, 1.25, b).Count;
            }
            Check(hard == 2 && sand.Sprint > 10.0, "in sand a sprint trains sooner (62.5 units of effort)");
            var easy = new Training.Meters();
            int marches = 0;
            for (int i = 0; i < 1000; ++i)
            {
                marches += easy.Step(0.5, false, 1.04, b).Count;
            }
            Check(marches == 0 && easy.March == 0.0, "easy going is no march");
            var up = new Training.Meters();
            var last = new List<string>();
            for (int i = 0; i < 40; ++i)
            {
                last.AddRange(up.Step(0.5, false, 1.5, b));
            }
            Check(last.Count == 2 && last[0] == "march", "20 m at effort 1.5: 40 units, two marches");
            var odd = new Training.Meters();
            Check(odd.Step(double.NaN, true, 1.0, b).Count == 0 && odd.Step(1.0, true, double.NaN, b).Count == 0
                    && odd.Step(-3.0, true, 1.0, b).Count == 0 && odd.Sprint == 0.0,
                "no number, or backwards: nothing");
            Check(odd.Step(1e9, true, 1.0, b).Count == 0 && odd.Sprint == 2.0, "a jump across the map counts as one stride");
        }

        [Test]
        public void TrainingReportsItsExperience()
        {
            var b = new Balance();
            Character c = Make(b);
            double before = c.Get(Skill.Marksmanship);
            Progression.TrainResult r = Progression.Train(c, "aimed_hit", 1.0, 3, b);
            Check(r.Gains.ContainsKey("marksmanship") && c.Get(Skill.Marksmanship) > before, "a landed shot trains marksmanship");
            Check(c.Get(Skill.Melee) == 50.0 && c.Get(Skill.Fitness) == 50.0, "and nothing else");
            Near(r.Xp, b.XpPerTrainingUnit, "the first unit of the day: full experience");
            Progression.TrainResult again = Progression.Train(c, "aimed_hit", 1.0, 3, b);
            Near(again.Xp, b.XpPerTrainingUnit / (1.0 + 1.0 / b.DailySoftLimit), "the day's practice lowers it");
            Check(Progression.Train(c, "aimed_hit", double.NaN, 3, b).Gains.Count == 0, "no number: no training");
            Check(Progression.Train(c, "nothing", 1.0, 3, b).Xp == 0.0, "an unknown activity gives nothing");
        }

        [Test]
        public void TrainingMergeKeepsWhatWasLearned()
        {
            var b = new Balance();
            Character old = Make(b);
            old.Practices["sprint"] = P(5, 3.0);
            old.Practices["strike"] = P(6, 1.0);
            Character body = old.Clone();
            body.Set(Skill.Fitness, 51.0);
            body.Practices["sprint"] = P(5, 4.0);
            body.Practices["strike"] = P(4, 9.0);
            body.Practices["jump"] = P(6, 1.0);
            old.Set(Skill.Melee, 52.0);
            Training.Merge(old, body, b);
            Near(old.Get(Skill.Fitness), 51.0, "the body's newer fitness");
            Near(old.Get(Skill.Melee), 52.0, "the record's higher melee stays");
            Check(old.Practices["sprint"].Amount == 4.0, "the same day: the larger practice");
            Check(old.Practices["strike"].Day == 6 && old.Practices["strike"].Amount == 1.0, "an older day's leaves it");
            Check(old.Practices["jump"].Day == 6, "a new activity is taken");
            Character bad = body.Clone();
            bad.Skl[0] = double.NaN;
            Training.Merge(old, bad, b);
            Check(WowMath.IsFinite(old.Skl[0]), "no number never replaces one");
        }

        [Test]
        public void TrainingPendingBatches()
        {
            var p = new Training.Pending();
            var sprint = new Progression.TrainResult();
            sprint.Gains["fitness"] = 0.2;
            sprint.Xp = 4.0;
            for (int i = 0; i < 10; ++i)
            {
                Check(p.Add("sprint", 1.0, 7, sprint).Count == 0, "ten units fit one event");
            }
            var strike = new Progression.TrainResult();
            strike.Gains["melee"] = 1.5;
            Check(p.Add("strike", 1.0, 7, strike).Count == 0 && p.Batches.Count == 2, "another activity: its own batch");
            List<Training.Batch> over = p.Add("sprint", 1.0, 7, sprint);
            Check(over.Count == 1 && over[0].Activity == "sprint", "the eleventh would pass 10 of intensity: the ten go");
            Near(over[0].Intensity, 10.0, "with their intensity");
            Near(over[0].Gains["fitness"], 2.0, "their gains");
            Near(over[0].Xp, 40.0, "and their experience");
            Check(p.Add("strike", 1.0, 7, strike).Count == 0 && p.Add("strike", 1.0, 7, strike).Count == 0, "4.5 of melee held");
            Check(p.Add("strike", 1.0, 7, strike).Count == 1, "6 would pass 5 of a gain: the three go");
            Check(p.Add("sprint", 1.0, 8, sprint).Count == 1, "a new day: the old day's go");
            List<Training.Batch> all = p.TakeAll();
            Check(all.Count == 2 && p.Empty(), "all taken, none left");
            int units = 0;
            foreach (Training.Batch bt in all)
            {
                units += (int)bt.Intensity;
            }
            Check(units == 2, "the units since the last batches went: one sprint (day 8), one strike");
            var none = new Progression.TrainResult();
            Check(p.Add("sprint", 1.0, 8, none).Count == 0 && p.Empty(), "no gains: nothing held");
            Check(p.Add("sprint", double.NaN, 8, sprint).Count == 0 && p.Empty(), "no number: nothing held");
        }

        [Test]
        public void TrainingMergeKeepsLevelsNotAttributes()
        {
            var b = new Balance();
            Character record = Make(b);
            record.Set(Attr.Strength, 8.0);
            record.FreePoints = 2;
            // A body not yet built from this character (the defaults): its attributes are not taken.
            Character guest = Make(b);
            Character kept = record.Clone();
            Training.Merge(kept, guest, b);
            Near(kept.Get(Attr.Strength), 8.0, "the record's attribute");
            Near(kept.Get(Attr.Agility), record.Get(Attr.Agility), "none invented");
            Check(kept.FreePoints == 2 && kept.Level == record.Level, "points and level as they were");
            // The body levelled up by training: the record follows, with the level's point.
            Character body = record.Clone();
            Progression.AddXp(body, Progression.XpForLevel(1, b) + 5.0, b);
            Check(body.Level == 2 && body.FreePoints == 3, "a level up on the body");
            Character old = record.Clone();
            Training.Merge(old, body, b);
            Check(old.Level == 2 && old.FreePoints == 3, "the record keeps the level and its point");
            Near(old.Xp, 5.0, "and the experience");
            Character newer = old.Clone();
            newer.Xp = 50.0;
            Training.Merge(newer, body, b);
            Check(newer.Level == 2 && newer.FreePoints == 3 && newer.Xp == 50.0, "a copy further on keeps its own");
        }

        [Test]
        public void AgingByTheWorldCalendar()
        {
            var b = new Balance();
            Character c = Make(b);
            Check(Progression.AgeOnDay(c, 9000, b) == b.StartAge, "a day not known: no aging");
            Check(Progression.CatchUpBirthdays(c, 9000, b).Count == 0 && c.LastBirthdayAge == b.StartAge, "and no birthdays");
            c.StartDay = 7000;
            Check(Progression.AgeOnDay(c, 7000, b) == b.StartAge, "made today: StartAge");
            Check(Progression.AgeOnDay(c, 6000, b) == b.StartAge, "before it: never younger");
            Check(Progression.AgeOnDay(c, 7000 + b.WorldDaysPerYear - 1, b) == b.StartAge, "a day short of a year");
            Check(Progression.AgeOnDay(c, 7000 + b.WorldDaysPerYear, b) == b.StartAge + 1, "a year on: a birthday");
            List<int> had = Progression.CatchUpBirthdays(c, 7000 + 11 * b.WorldDaysPerYear, b);
            Check(had.Count == 11 && had[0] == 19 && had[had.Count - 1] == 29 && c.LastBirthdayAge == 29, "eleven years away: each birthday had");
            Check(Progression.CatchUpBirthdays(c, 7000 + 11 * b.WorldDaysPerYear + 3, b).Count == 0, "none twice");
            Near(Progression.PhysicalFactor(c, b), 0.99, "at 29 the body starts to slow (1% a year past 28)");
            Check(Progression.WisdomBonus(c, b) > 0.0, "and wisdom has grown");
            Check(Progression.CatchUpBirthdays(c, 2000000000, b).Count <= 150, "a broken clock never loops for ever");
        }
    }
}
