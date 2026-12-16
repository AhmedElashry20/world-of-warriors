// World of Warriors: Life mode's survival in the world (PROJECT_NOTES.md section 4), the Unreal rules'
// Wow::Life (WowLife.h/.cpp), plain C#, the server's. Ported from the Godot test bed
// (scenes/world/campfire.gd, test_world.gd), same numbers.
// - A campfire cooks one dish: raw food put on becomes its cooked self after CookSeconds; a cooked
//   dish left on burns after BurnSeconds more. Taken off, it goes to the taker's supplies.
// - Wells and rivers: drink your fill and refill the flask. The sea is salt: undrinkable.
// - Once a day per character: a date palm gives DatesPerPalm dates, the camp's crate the rations.
// - Quick eat: the food that does the most for the hunger without waste; raw only when nothing
//   else is left.
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Life
    {
        // The supplies in the C++ std::map's order (by the item id's bytes): what is picked first
        // must not depend on the order the dictionary was filled in.
        static List<KeyValuePair<string, int>> Ordered(IDictionary<string, int> supplies)
        {
            var o = new List<KeyValuePair<string, int>>(supplies);
            o.Sort((a, b) => string.CompareOrdinal(a.Key, b.Key));
            return o;
        }

        // The first item of `c`'s supplies that cooks (empty: none).
        public static string Cookable(Character c)
        {
            foreach (var supply in Ordered(c.Supplies))
            {
                ItemDef def = Items.Find(supply.Key);
                if (supply.Value > 0 && def != null && !string.IsNullOrEmpty(def.CooksTo))
                {
                    return supply.Key;
                }
            }
            return "";
        }

        public class Campfire
        {
            string _onFire = "";
            double _t;

            public string Dish() => _onFire;
            public double Time() => _t;

            public bool IsCooking()
            {
                ItemDef def = _onFire.Length == 0 ? null : Items.Find(_onFire);
                return def != null && def.Raw;
            }

            // Puts the first cookable item of `c`'s supplies on the fire (empty: none, or the fire is busy).
            public string PutOn(Character c)
            {
                if (_onFire.Length != 0)
                {
                    return "";
                }
                string raw = Cookable(c);
                if (raw.Length == 0 || !Needs.TakeItem(c, raw))
                {
                    return "";
                }
                _onFire = raw;
                _t = 0.0;
                return raw;
            }

            public void Step(double dt, Balance b)
            {
                if (_onFire.Length == 0 || !(dt > 0.0))
                {
                    return;
                }
                _t += dt;
                ItemDef def = Items.Find(_onFire);
                if (def == null)
                {
                    return;
                }
                if (def.Raw && !string.IsNullOrEmpty(def.CooksTo) && _t >= b.CookSeconds)
                {
                    _onFire = def.CooksTo;
                    _t = 0.0;
                }
                else if (!def.Raw && !string.IsNullOrEmpty(def.BurnsTo) && def.BurnsTo != _onFire && _t >= b.BurnSeconds)
                {
                    _onFire = def.BurnsTo;
                    _t = 0.0;
                }
            }

            // Takes the dish off into `c`'s supplies (empty: nothing on it).
            public string TakeOff(Character c)
            {
                if (_onFire.Length == 0)
                {
                    return "";
                }
                string o = _onFire;
                Needs.AddItem(c, o);
                _onFire = "";
                _t = 0.0;
                return o;
            }

            // 0..1 of the cooking (0 when nothing raw is on).
            public double Progress(Balance b) => IsCooking() && b.CookSeconds > 0.0 ? Math.Min(_t / b.CookSeconds, 1.0) : 0.0;

            // What the fire would do for `c` now: the prompt's key and its item.
            public struct Prompt
            {
                public string Key;   // prompt.cook / prompt.cooking / prompt.take_from_fire / "" nothing
                public string Item;

                public Prompt(string key, string item)
                {
                    Key = key;
                    Item = item;
                }
            }

            public Prompt PromptFor(Character c)
            {
                if (IsCooking())
                {
                    return new Prompt("prompt.cooking", _onFire);
                }
                if (_onFire.Length != 0)
                {
                    return new Prompt("prompt.take_from_fire", _onFire);
                }
                string raw = Cookable(c);
                return raw.Length == 0 ? new Prompt("", "") : new Prompt("prompt.cook", raw);
            }
        }

        public enum Water { Well = 0, River = 1, Sea = 2 }

        public struct DrinkResult
        {
            public bool Ok;
            public string Key;  // the toast, or the refusal's key
            public double FilledMl;
        }

        // Drinks at a source: thirst to full and the flask filled (not at the sea).
        public static DrinkResult DrinkAt(Character c, Water source, Balance b)
        {
            if (source == Water.Sea)
            {
                return new DrinkResult { Ok = false, Key = "needs.err_sea_water", FilledMl = 0.0 };
            }
            Needs.DrinkFromSource(c);
            double filled = Needs.RefillFlask(c, b);
            return new DrinkResult { Ok = true, Key = "toast.drank_full", FilledMl = filled };
        }

        // Once-a-day takes (a palm, the rations crate), per character, by in-game day.
        public class Daily
        {
            SortedDictionary<string, int> _lastDay = new SortedDictionary<string, int>(StringComparer.Ordinal);

            public bool Available(string source, int day) => !_lastDay.TryGetValue(source, out int last) || last != day;

            // Marks it taken today; false when it was already.
            public bool Take(string source, int day)
            {
                if (!Available(source, day))
                {
                    return false;
                }
                _lastDay[source] = day;
                return true;
            }

            // Each source and the day it was last taken (saved with the character).
            public IReadOnlyDictionary<string, int> Days() => _lastDay;

            public void SetDays(IDictionary<string, int> d) => _lastDay = new SortedDictionary<string, int>(d, StringComparer.Ordinal);
        }

        // A palm's dates or the camp's rations into `c`'s supplies, once a day (`kind` "palm" /
        // "rations"). The number of items given (0: not today).
        public static int Gather(Character c, Daily d, string source, string kind, int day, Balance b)
        {
            if ((kind != "palm" && kind != "rations") || !d.Take(source, day))
            {
                return 0;
            }
            if (kind == "palm")
            {
                Needs.AddItem(c, "item.dates", b.DatesPerPalm);
                return b.DatesPerPalm;
            }
            int n = 0;
            foreach (var r in Ordered(b.DailyRations))
            {
                Needs.AddItem(c, r.Key, r.Value);
                n += r.Value;
            }
            return n;
        }

        // The supply to eat now (empty: nothing edible).
        public static string BestFood(Character c)
        {
            // The most hunger (and thirst) met without waste: the gap filled, less what spills over;
            // raw food last (it tires).
            double hungry = 100.0 - c.Hunger;
            double thirsty = 100.0 - c.Thirst;
            string best = "";
            double bestScore = -1e300;
            bool bestRaw = true;
            foreach (var supply in Ordered(c.Supplies))
            {
                ItemDef def = Items.Find(supply.Key);
                if (supply.Value <= 0 || def == null || (def.Food <= 0.0 && def.Water <= 0.0))
                {
                    continue;
                }
                double used = Math.Min(def.Food, hungry) + Math.Min(def.Water, thirsty);
                double waste = Math.Max(def.Food - hungry, 0.0) + Math.Max(def.Water - thirsty, 0.0);
                double score = used - 0.5 * waste;
                bool better = (bestRaw && !def.Raw) || (bestRaw == def.Raw && score > bestScore);
                if (best.Length == 0 || better)
                {
                    best = supply.Key;
                    bestScore = score;
                    bestRaw = def.Raw;
                }
            }
            return best;
        }

        // What changed in the supplies since they were last written to the backend: item -> +gained /
        // -used (none: an empty map). The backend's items follow by one transaction of these.
        public static SortedDictionary<string, int> SupplyChanges(IDictionary<string, int> written, IDictionary<string, int> now)
        {
            var o = new SortedDictionary<string, int>(StringComparer.Ordinal);
            foreach (var n in now)
            {
                int delta = n.Value - (written.TryGetValue(n.Key, out int w) ? w : 0);
                if (delta != 0)
                {
                    o[n.Key] = delta;
                }
            }
            foreach (var w in written)
            {
                if (!now.ContainsKey(w.Key) && w.Value != 0)
                {
                    o[w.Key] = -w.Value;
                }
            }
            return o;
        }

        // Swimming: one tick of a body in deep water. Its stamina goes (no regeneration meanwhile), it
        // tires, and with none left it drowns: the health it loses this tick (0 while it can still swim).
        public static bool IsDeep(double waterDepth, Balance b) => waterDepth > b.SwimDepth;

        public static double SwimStep(Character c, Vitals body, bool moving, double dt, Balance b)
        {
            if (!(dt > 0.0))
            {
                return 0.0;
            }
            body.Stamina = Math.Max(0.0, body.Stamina - (moving ? b.SwimStaminaMovingPerSec : b.SwimStaminaStillPerSec) * dt);
            // No breath back while swimming.
            body.RegenCooldown = Math.Max(body.RegenCooldown, 1.0);
            c.Fatigue = Math.Min(100.0, c.Fatigue + b.SwimFatiguePerSec * dt);
            return body.Stamina <= 0.0 ? b.DrownHealthPerSec * dt : 0.0;
        }

        // A night's sleep: false (and the refusal's key) when the body is not tired and it is not
        // night; else the real seconds of the lie-down and the in-game hours it counts for (until the
        // wake hour).
        public struct SleepPlan
        {
            public bool Ok;
            public string Key;  // toast.not_tired
            public double RealSeconds;
            public double Hours;
        }

        public static SleepPlan PlanSleep(Character c, double hour, Balance b)
        {
            if (!Needs.CanSleep(c, hour, b))
            {
                return new SleepPlan { Ok = false, Key = "toast.not_tired" };
            }
            return new SleepPlan { Ok = true, Key = "", RealSeconds = b.SleepRealSeconds, Hours = Needs.HoursUntilWake(hour, b) };
        }

        // In-game hours in `realSeconds` of play.
        public static double GameHours(double realSeconds, Balance b) => realSeconds * b.GameSecondsPerRealSecond / 3600.0;

        // The in-game calendar from the world's (server's) clock: the hour (0..24) and the day (from 1).
        public static double HourAt(double worldSeconds, Balance b)
        {
            double h = WowMath.CFmod(b.StartHour + GameHours(Math.Max(worldSeconds, 0.0), b), 24.0);
            return h < 0.0 ? h + 24.0 : h;
        }

        public static int DayAt(double worldSeconds, Balance b) =>
            1 + (int)Math.Floor((b.StartHour + GameHours(Math.Max(worldSeconds, 0.0), b)) / 24.0);
    }
}
