// World of Warriors: a character and its creation (the Unreal rules' WowRules.h/.cpp: Character,
// ItemDef, DefaultAttributes, NewCharacter, AttributeRules, NameRules; the Godot test bed's
// core/character_data.gd, attribute_rules.gd, name_rules.gd). Owned by the server. Plain C#.
using System;
using System.Collections.Generic;

namespace Wow
{
    // The six attributes and four skills, in a fixed order (save files and the network use the index).
    public enum Attr { Strength, Endurance, Agility, Reflexes, Stamina, Tactical }

    public enum Skill { Melee, Marksmanship, Tactics, Fitness }

    public static class Keys
    {
        public const int AttrCount = 6;
        public const int SkillCount = 4;
        static readonly string[] AttrKeys = { "strength", "endurance", "agility", "reflexes", "stamina", "tactical" };
        static readonly string[] SkillKeys = { "melee", "marksmanship", "tactics", "fitness" };

        public static string Of(Attr a) => AttrKeys[(int)a];
        public static string Of(Skill s) => SkillKeys[(int)s];

        public static bool SkillFromKey(string key, out Skill skill)
        {
            for (int i = 0; i < SkillCount; ++i)
            {
                if (key == SkillKeys[i])
                {
                    skill = (Skill)i;
                    return true;
                }
            }
            skill = Skill.Melee;
            return false;
        }
    }

    // One item definition (core/item_catalog.gd; in Unity a ScriptableObject table later).
    public class ItemDef
    {
        public double Food;
        public double Water;
        public double WeightKg;
        public bool Raw;
        public string CooksTo = "";  // on a campfire: what it becomes (raw food)
        public string BurnsTo = "";  // left on too long
        public int MaxCarry = 999;   // the most one body carries (gear worn: one)

        public ItemDef(double food, double water, double weightKg, bool raw = false, string cooksTo = "", string burnsTo = "", int maxCarry = 999)
        {
            Food = food;
            Water = water;
            WeightKg = weightKg;
            Raw = raw;
            CooksTo = cooksTo;
            BurnsTo = burnsTo;
            MaxCarry = maxCarry;
        }
    }

    public static class Items
    {
        static readonly Dictionary<string, ItemDef> Table = new Dictionary<string, ItemDef>
        {
            ["item.dates"] = new ItemDef(12.0, 2.0, 0.2),
            ["item.bread"] = new ItemDef(22.0, 0.0, 0.4),
            ["item.canned"] = new ItemDef(30.0, 6.0, 0.45),
            ["item.meat_raw"] = new ItemDef(10.0, 0.0, 0.6, true, "item.meat_cooked", "item.meat_burnt"),
            ["item.meat_cooked"] = new ItemDef(42.0, 2.0, 0.5, false, "", "item.meat_burnt"),
            ["item.meat_burnt"] = new ItemDef(8.0, 0.0, 0.4),
            ["item.clothes_basic"] = new ItemDef(0.0, 0.0, 1.5),
            ["item.hand_wraps"] = new ItemDef(0.0, 0.0, 0.1),
            ["item.water_flask"] = new ItemDef(0.0, 0.0, 0.3),
            // Night-vision goggles: worn on the helmet's mount, 0.6 kg.
            ["item.nvg"] = new ItemDef(0.0, 0.0, 0.6, false, "", "", 1),
        };

        // null when there is no such item.
        public static ItemDef Find(string id) => id != null && Table.TryGetValue(id, out var d) ? d : null;
    }

    // The persistent state of one character (core/character_data.gd), owned by the server.
    public class Character
    {
        public int LastBirthdayAge = 18;
        // The world calendar's day the character was made on, at StartAge (-1: not known; no aging).
        public int StartDay = -1;
        public double[] Attrs = new double[Keys.AttrCount];
        public double[] Skl = new double[Keys.SkillCount];
        public double Xp;
        public int Level = 1;
        public int FreePoints;
        public double Health = 100.0;
        public double Fatigue;
        public double Hunger = 100.0;  // 100 = fed
        public double Thirst = 100.0;  // 100 = hydrated
        public double FlaskMl;
        public Dictionary<string, int> Supplies = new Dictionary<string, int>();
        // Gear carried (item ids), counted in the load.
        public List<string> Inventory = new List<string>();
        // Goods carried for a job (a parcel), counted in the load; not an item of its own.
        public double JobKg;
        // The guns, rounds, throwables, kits and armour carried, counted in the load.
        public double GearKg;
        // Wounds: health lost a second to bleeding; a hurt leg (a limp), a hurt arm.
        public double BleedRate;
        public bool LegWound;
        public bool ArmWound;

        public class Practice
        {
            public int Day = -1;
            public double Amount;
        }

        public Dictionary<string, Practice> Practices = new Dictionary<string, Practice>();
        public double Meals;
        public double NightsSlept;

        // A copy of its own (the C++ Character is copied by value).
        public Character Clone()
        {
            var c = (Character)MemberwiseClone();
            c.Attrs = (double[])Attrs.Clone();
            c.Skl = (double[])Skl.Clone();
            c.Supplies = new Dictionary<string, int>(Supplies);
            c.Inventory = new List<string>(Inventory);
            c.Practices = new Dictionary<string, Practice>();
            foreach (var kv in Practices)
            {
                c.Practices[kv.Key] = new Practice { Day = kv.Value.Day, Amount = kv.Value.Amount };
            }
            return c;
        }

        public double Get(Attr a) => Attrs[(int)a];
        public void Set(Attr a, double v) => Attrs[(int)a] = v;
        public double Get(Skill s) => Skl[(int)s];
        public void Set(Skill s, double v) => Skl[(int)s] = v;

        // 0.35 Melee + 0.40 Marksmanship + 0.25 Tactics. A measure of training, not a win chance.
        public double CombatProficiency() => Get(Skill.Melee) * 0.35 + Get(Skill.Marksmanship) * 0.4 + Get(Skill.Tactics) * 0.25;

        // The base everywhere, the creation points dealt out in attribute order (a valid spread).
        public static double[] DefaultAttributes(Balance b)
        {
            var o = new double[Keys.AttrCount];
            for (int i = 0; i < Keys.AttrCount; ++i)
            {
                int share = b.CreationPoints / Keys.AttrCount + (i < b.CreationPoints % Keys.AttrCount ? 1 : 0);
                o[i] = b.AttributeBase + share;
            }
            return o;
        }

        // A new character from valid inputs: full health, skills at the start value, starter supplies.
        public static Character New(double[] attrs, Balance b)
        {
            var c = new Character { LastBirthdayAge = b.StartAge };
            Array.Copy(attrs, c.Attrs, Keys.AttrCount);
            for (int i = 0; i < Keys.SkillCount; ++i)
            {
                c.Skl[i] = b.SkillStart;
            }
            c.Health = Vitals.MaxHealth(c, b);
            c.Inventory = new List<string> { "item.clothes_basic", "item.hand_wraps", "item.water_flask" };
            c.Supplies = new Dictionary<string, int> { ["item.dates"] = 3, ["item.bread"] = 1 };
            c.FlaskMl = b.FlaskCapacityMl;
            return c;
        }
    }

    // ---- Character creation ----------------------------------------------------------------
    public static class AttributeRules
    {
        public static double TotalBudget(Balance b) => b.AttributeBase * Keys.AttrCount + b.CreationPoints;

        public static double FreePoints(double[] a, Balance b)
        {
            double spent = 0.0;
            foreach (double v in a)
            {
                spent += v;
            }
            return TotalBudget(b) - spent;
        }

        public static bool CanAdjust(double[] a, Attr key, double delta, Balance b)
        {
            double next = a[(int)key] + delta;
            if (next < b.AttributeBase || next > b.AttributeMaxAtCreation)
            {
                return false;
            }
            return delta <= 0.0 || FreePoints(a, b) >= delta;
        }

        // "" when valid, otherwise a localization key.
        public static string Validate(double[] a, Balance b)
        {
            foreach (double v in a)
            {
                if (!WowMath.IsFinite(v) || v != Math.Round(v) || v < b.AttributeBase || v > b.AttributeMaxAtCreation)
                {
                    return "create.err_attributes";
                }
            }
            if (Math.Abs(FreePoints(a, b)) > 1e-6)
            {
                return "create.err_points_left";
            }
            return "";
        }
    }

    public static class NameRules
    {
        public const int MinLen = 2;
        public const int MaxLen = 16;

        static bool IsSpace(char c) => c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\v' || c == '\f';
        static bool IsArabicLetter(char c) => (c >= 'ء' && c <= 'غ') || (c >= 'ف' && c <= 'ي');
        static bool IsLatinLetter(char c) => (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');

        static bool IsAllowed(char c) =>
            IsArabicLetter(c) || IsLatinLetter(c) || (c >= '٠' && c <= '٩') || (c >= '0' && c <= '9')
            || c == ' ' || c == '_' || c == '-';

        // Trims spaces.
        public static string Normalize(string s)
        {
            if (s == null)
            {
                return "";
            }
            int lo = 0;
            int hi = s.Length;
            while (lo < hi && IsSpace(s[lo]))
            {
                ++lo;
            }
            while (hi > lo && IsSpace(s[hi - 1]))
            {
                --hi;
            }
            return s.Substring(lo, hi - lo);
        }

        // "" when acceptable, otherwise a localization key. Arabic and Latin letters, Arabic-Indic and
        // Latin digits, space, "_" and "-"; at least one letter; no double spaces; no tatweel. (Every
        // allowed character is one UTF-16 unit: a surrogate pair is refused as not allowed, so the
        // length counts letters.)
        public static string Validate(string name)
        {
            string s = Normalize(name);
            if (s.Length < MinLen)
            {
                return "create.err_name_short";
            }
            if (s.Length > MaxLen)
            {
                return "create.err_name_long";
            }
            bool letter = false;
            for (int i = 0; i < s.Length; ++i)
            {
                if (!IsAllowed(s[i]) || (i > 0 && s[i] == ' ' && s[i - 1] == ' '))
                {
                    return "create.err_name_chars";
                }
                letter = letter || IsArabicLetter(s[i]) || IsLatinLetter(s[i]);
            }
            return letter ? "" : "create.err_name_chars";
        }
    }
}
