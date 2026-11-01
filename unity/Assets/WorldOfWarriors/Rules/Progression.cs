// World of Warriors: progression and aging (the Unreal rules' Wow::Progression, the Godot test
// bed's core/progression.gd: the same numbers). Plain C#.
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Progression
    {
        // XP to the next level = round(XpLevelBase * level ^ XpLevelExponent).
        public static double XpForLevel(int level, Balance b) => Math.Round(b.XpLevelBase * Math.Pow(level, b.XpLevelExponent), MidpointRounding.AwayFromZero);

        // Adds experience; returns the levels gained (each gives AttributePointsPerLevel points).
        public static int AddXp(Character c, double amount, Balance b)
        {
            if (amount <= 0.0 || c.Level >= b.MaxLevel)
            {
                return 0;
            }
            c.Xp += amount;
            int gained = 0;
            while (c.Level < b.MaxLevel && c.Xp >= XpForLevel(c.Level, b))
            {
                c.Xp -= XpForLevel(c.Level, b);
                ++c.Level;
                ++gained;
            }
            if (c.Level >= b.MaxLevel)
            {
                c.Xp = 0.0;
            }
            c.FreePoints = Math.Min(b.MaxFreePoints, c.FreePoints + gained * b.AttributePointsPerLevel);
            return gained;
        }

        public static bool SpendPoint(Character c, Attr key, Balance b)
        {
            if (c.FreePoints <= 0 || c.Get(key) + 1.0 > b.AttributeCap)
            {
                return false;
            }
            c.Set(key, c.Get(key) + 1.0);
            --c.FreePoints;
            return true;
        }

        // The same activity on one day yields less and less (DailySoftLimit units halve it).
        public static double PracticeMultiplier(Character c, string activity, int day, Balance b)
        {
            double amount = 0.0;
            if (c.Practices.TryGetValue(activity, out var p) && p.Day == day)
            {
                amount = p.Amount;
            }
            return 1.0 / (1.0 + amount / b.DailySoftLimit);
        }

        // Gain = base x intensity x (1 - value / cap) ^ DiminishingPower x multiplier.
        public static double GainFor(double value, double baseGain, double intensity, double multiplier, double cap, Balance b)
        {
            double remaining = WowMath.Clamp((cap - value) / cap, 0.0, 1.0);
            return baseGain * intensity * Math.Pow(remaining, b.DiminishingPower) * multiplier;
        }

        public class TrainResult
        {
            public Dictionary<string, double> Gains = new Dictionary<string, double>();
            public int Levels;
            public double Xp;  // the experience the training gave (added to the character)
        }

        // Skills only grow from their own activity; Tactics a little faster with age (wisdom).
        public static TrainResult Train(Character c, string activity, double intensity, int day, Balance b)
        {
            var result = new TrainResult();
            if (activity == null || !b.Activities.TryGetValue(activity, out var spec) || spec.Count == 0
                || !(intensity > 0.0) || !WowMath.IsFinite(intensity))
            {
                return result;
            }
            double mult = PracticeMultiplier(c, activity, day, b);
            foreach (var kv in spec)
            {
                if (!Keys.SkillFromKey(kv.Key, out Skill s))
                {
                    continue;
                }
                double v = c.Get(s);
                double m = s == Skill.Tactics ? mult * (1.0 + WisdomBonus(c, b)) : mult;
                double g = Math.Min(GainFor(v, kv.Value, intensity, m, b.SkillCap, b), b.SkillCap - v);
                c.Set(s, v + g);
                result.Gains[kv.Key] = g;
            }
            double today = c.Practices.TryGetValue(activity, out var p) && p.Day == day ? p.Amount : 0.0;
            c.Practices[activity] = new Character.Practice { Day = day, Amount = today + intensity };
            result.Xp = b.XpPerTrainingUnit * intensity * mult;
            result.Levels = AddXp(c, result.Xp, b);
            return result;
        }

        // 1 until PhysicalDeclineAge, then -PhysicalDeclinePerYear a year, floor PhysicalFactorFloor.
        public static double PhysicalFactor(Character c, Balance b)
        {
            int over = c.LastBirthdayAge - b.PhysicalDeclineAge;
            if (over <= 0)
            {
                return 1.0;
            }
            return Math.Max(b.PhysicalFactorFloor, 1.0 - over * b.PhysicalDeclinePerYear);
        }

        // min(WisdomMax, (age - StartAge) x WisdomPerYear): aging is a shift, never a punishment.
        public static double WisdomBonus(Character c, Balance b) =>
            Math.Min(b.WisdomMax, Math.Max(0.0, (double)(c.LastBirthdayAge - b.StartAge)) * b.WisdomPerYear);

        public static void ApplyBirthday(Character c, int newAge, Balance b) => c.LastBirthdayAge = newAge;

        // The age on world day `day` (StartAge on its first day, a year more each WorldDaysPerYear
        // days; never below StartAge; StartAge when StartDay is not known).
        public static int AgeOnDay(Character c, int day, Balance b)
        {
            if (c.StartDay < 0 || day <= c.StartDay)
            {
                return b.StartAge;
            }
            int perYear = Math.Max(1, b.WorldDaysPerYear);
            return b.StartAge + (day - c.StartDay) / perYear;
        }

        // Every birthday up to `day` not yet had: the ages reached.
        public static List<int> CatchUpBirthdays(Character c, int day, Balance b)
        {
            var had = new List<int>();
            int age = Math.Min(AgeOnDay(c, day, b), 150);
            while (c.LastBirthdayAge < age)
            {
                ApplyBirthday(c, c.LastBirthdayAge + 1, b);
                had.Add(c.LastBirthdayAge);
            }
            return had;
        }
    }
}
