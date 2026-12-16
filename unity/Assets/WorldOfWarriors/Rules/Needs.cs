// World of Warriors: hunger, thirst, food, water and sleep (the Unreal rules' Wow::Needs, the Godot
// test bed's core/needs.gd: the same numbers, PROJECT_NOTES.md section 4). Plain C#.
using System;

namespace Wow
{
    public static class Needs
    {
        public class EatResult
        {
            public bool Ok;
            public string Error = "";
            public bool Sick;
        }

        // `thirstScale`: on water's rate alone (the dust faster, rain slower; 0.5 .. 3).
        public static void Tick(Character c, double gameHours, double activity, double hour, bool sleeping, Balance b, double thirstScale = 1.0)
        {
            if (gameHours <= 0.0)
            {
                return;
            }
            double k = gameHours * activity * (sleeping ? b.SleepNeedsRate : 1.0);
            c.Hunger = Math.Max(0.0, c.Hunger - b.FoodPerGameHour * k);
            double dry = WowMath.IsFinite(thirstScale) && thirstScale > 0.0 ? WowMath.Clamp(thirstScale, 0.5, 3.0) : 1.0;
            c.Thirst = Math.Max(0.0, c.Thirst - WaterRate(hour, b) * k * dry);
        }

        public static double WaterRate(double hour, Balance b)
        {
            if (hour >= b.HotStartHour && hour < b.HotEndHour)
            {
                return b.WaterPerGameHourHot;
            }
            return IsNight(hour, b) ? b.WaterPerGameHourNight : b.WaterPerGameHour;
        }

        public static bool IsNight(double hour, Balance b) => hour < b.NightEndHour || hour >= b.NightStartHour;

        public static void TickHealth(Character c, double dt, Balance b)
        {
            if (dt <= 0.0)
            {
                return;
            }
            double drain = 0.0;
            if (c.Thirst < b.NeedsCriticalThreshold)
            {
                drain += b.CriticalWaterHealthPerSec;
            }
            if (c.Hunger < b.NeedsCriticalThreshold)
            {
                drain += b.CriticalFoodHealthPerSec;
            }
            if (drain > 0.0)
            {
                c.Health = Math.Max(1.0, c.Health - drain * dt);
            }
            // (A bleeding body does not heal by itself.)
            else if (c.Hunger > b.NeedsLowThreshold && c.Thirst > b.NeedsLowThreshold && !(c.BleedRate > 0.0))
            {
                // Injured (at or below the threshold): natural healing stops there until a medkit.
                double limit = Vitals.InjuryThreshold(c, b);
                double cap = c.Health <= limit ? limit : Vitals.MaxHealth(c, b);
                if (c.Health < cap)
                {
                    c.Health = Math.Min(cap, c.Health + b.HealthRegenPerSec * dt);
                }
            }
        }

        public static double StaminaFactor(Character c, Balance b) => c.Hunger < b.NeedsLowThreshold ? 1.0 - b.LowFoodStaminaPenalty : 1.0;

        public static double RegenFactor(Character c, Balance b) => c.Thirst < b.NeedsLowThreshold ? 1.0 - b.LowWaterRegenPenalty : 1.0;

        public static void AddItem(Character c, string id, int count = 1)
        {
            if (count <= 0)
            {
                return;
            }
            var d = Items.Find(id);
            c.Supplies.TryGetValue(id, out int have);
            c.Supplies[id] = Math.Min(have + count, d != null ? Math.Max(1, d.MaxCarry) : 999);
        }

        public static bool TakeItem(Character c, string id, int count = 1)
        {
            c.Supplies.TryGetValue(id, out int have);
            if (count <= 0 || have < count)
            {
                return false;
            }
            if (have == count)
            {
                c.Supplies.Remove(id);
            }
            else
            {
                c.Supplies[id] = have - count;
            }
            return true;
        }

        public static EatResult Eat(Character c, string id, Balance b)
        {
            var def = Items.Find(id);
            if (def == null || (def.Food <= 0.0 && def.Water <= 0.0))
            {
                return new EatResult { Error = "needs.err_not_food" };
            }
            if (!TakeItem(c, id))
            {
                return new EatResult { Error = "needs.err_none_left" };
            }
            c.Hunger = Math.Min(100.0, c.Hunger + def.Food);
            c.Thirst = Math.Min(100.0, c.Thirst + def.Water);
            c.Meals += 1.0;
            if (def.Raw)
            {
                c.Fatigue = Math.Min(100.0, c.Fatigue + b.RawFoodFatigue);
            }
            return new EatResult { Ok = true, Sick = def.Raw };
        }

        public static double DrinkFlask(Character c, Balance b)
        {
            double ml = Math.Min(b.DrinkMl, c.FlaskMl);
            if (ml <= 0.0)
            {
                return 0.0;
            }
            c.FlaskMl -= ml;
            c.Thirst = Math.Min(100.0, c.Thirst + ml * b.WaterPerMl);
            return ml;
        }

        public static void DrinkFromSource(Character c) => c.Thirst = 100.0;

        public static double RefillFlask(Character c, Balance b)
        {
            double added = b.FlaskCapacityMl - c.FlaskMl;
            c.FlaskMl = b.FlaskCapacityMl;
            return added;
        }

        public static bool CanSleep(Character c, double hour, Balance b) => hour >= 20.0 || hour < b.WakeHour - 1.0 || c.Fatigue >= b.SleepMinFatigue;

        public static double HoursUntilWake(double hour, Balance b)
        {
            double h = WowMath.PosMod(b.WakeHour - hour, 24.0);
            return h >= 1.0 ? h : h + 24.0;
        }

        public static void Sleep(Character c, double hours, Balance b)
        {
            Tick(c, hours, 1.0, 0.0, true, b);
            TickHealth(c, hours * 3600.0 / Math.Max(1.0, b.GameSecondsPerRealSecond), b);
            c.Fatigue = 0.0;
            c.NightsSlept += 1.0;
        }
    }
}
