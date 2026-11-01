// World of Warriors: things on the ground in a combat operation (PUBG's loot), the Unreal rules'
// Wow::Loot (WowLoot.h/.cpp): what a soldier takes, what goes back on the ground (a swapped gun, a
// worn vest, what does not fit), what is picked up just by walking over it, what a fallen soldier
// leaves, and what the houses hold at the start. Match loot only: lasting things (Life mode) go
// through the economy ledger. Plain C#.
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Loot
    {
        public enum Kind { Gun, Ammo, Vest, Helmet, Bandage, Kit, Grenade, Smoke, Flash, Backpack, Syringe, Pills }

        public const int AmmoMags = 3;     // an ammo box: three magazines of the long gun in the hands
        public const double Reach = 1.2;   // metres: walking over it
        public const int LootMax = 60;     // places filled at the start of a round
        public const int BandageRoll = 3;  // bandages in a found roll
        public const int PillPack = 2;     // pills in a found bottle
        // The share of each level among the vests, helmets and backpacks found: level 1 below the
        // first, level 2 below the second, the rest level 3 (the strongest are rare).
        public static readonly double[] LevelOdds = { 0.55, 0.88 };

        public class Item
        {
            public Kind What = Kind.Gun;
            public int Index = -1;           // a gun's catalog index
            public int Ammo;
            public int Reserve;
            public double Condition = 100.0; // a vest or helmet
            public int Count = 1;            // bandages, kits, grenades, syringes, pills
            public int Level = 2;            // a vest, a helmet or a backpack: 1..3 (2: the standard one)

            public Item()
            {
            }

            public Item(Kind what, int index, int ammo, int reserve, double condition = 100.0, int count = 1, int level = 2)
            {
                What = what;
                Index = index;
                Ammo = ammo;
                Reserve = reserve;
                Condition = condition;
                Count = count;
                Level = level;
            }

            public Item Clone() => (Item)MemberwiseClone();
        }

        public class TakeResult
        {
            public bool Taken;
            public List<Item> Left = new List<Item>();  // what goes back on the ground because of it
        }

        // Room among the throwables and meds (with the backpack worn) and how many are carried
        // (-1: not a counted thing).
        static int CountOf(Loadout l, Kind k, out int max)
        {
            switch (k)
            {
                case Kind.Bandage: max = l.MaxOf("bandages"); return l.Bandages;
                case Kind.Kit: max = l.MaxOf("kits"); return l.Kits;
                case Kind.Grenade: max = l.MaxOf("grenades"); return l.GrenadeCount;
                case Kind.Smoke: max = l.MaxOf("smokes"); return l.SmokeCount;
                case Kind.Flash: max = l.MaxOf("flashes"); return l.FlashCount;
                case Kind.Syringe: max = l.MaxOf("syringes"); return l.Syringes;
                case Kind.Pills: max = l.MaxOf("pills"); return l.Pills;
                default: max = 0; return -1;
            }
        }

        static void SetCount(Loadout l, Kind k, int n)
        {
            switch (k)
            {
                case Kind.Bandage: l.Bandages = n; break;
                case Kind.Kit: l.Kits = n; break;
                case Kind.Grenade: l.GrenadeCount = n; break;
                case Kind.Smoke: l.SmokeCount = n; break;
                case Kind.Flash: l.FlashCount = n; break;
                case Kind.Syringe: l.Syringes = n; break;
                case Kind.Pills: l.Pills = n; break;
            }
        }

        // (A level out of 1..3 is read as the standard one, 2, as Armour.LevelOf.)
        static int LevelOf(Item i) => Armour.LevelOf(i.Level);

        // The long gun ammo goes into: the one in the hands (the second if it is that), else the first.
        static int AmmoTarget(Loadout l) => l.Slot == 2 && l.Primary2 >= 0 ? l.Primary2 : l.Primary;

        static bool AmmoFits(Loadout l)
        {
            int into = AmmoTarget(l);
            if (into < 0)
            {
                return false;
            }
            WeaponSim g = l.Weapons[into];
            return (g.Ammo > 0 || g.Reserve > 0) && g.Reserve < g.Data.Reserve;
        }

        static bool IsLongGun(Loadout l, int index) => index >= 0 && index < l.Weapons.Count && index != 1;

        // Whether walking over `i` picks it up (no swap that leaves something behind, nothing
        // useless, nothing heavy that would overload the body: `roomKg` left before the carry
        // capacity; USE still takes it).
        public static bool WantsAuto(Loadout l, Armour a, Item i, double roomKg = 1e9)
        {
            double room = WowMath.IsFinite(roomKg) ? roomKg : 0.0;
            switch (i.What)
            {
                case Kind.Ammo:
                    return AmmoFits(l);
                case Kind.Vest:
                    return Armour.Better(LevelOf(i), i.Condition, a.VestLevel, a.Vest) && (a.Vest > 0.0 || Armour.VestKg <= room);
                case Kind.Helmet:
                    return Armour.Better(LevelOf(i), i.Condition, a.HelmetLevel, a.Helmet) && (a.Helmet > 0.0 || Armour.HelmetKg <= room);
                case Kind.Backpack:
                    // A bigger one only (it weighs little more than the one worn).
                    return LevelOf(i) > l.Backpack
                        && Loadout.BackpackKg[LevelOf(i) - 1] - (l.Backpack > 0 ? Loadout.BackpackKg[l.Backpack - 1] : 0.0) <= room;
                case Kind.Gun:
                {
                    // Only into a free slot (the first has nothing to fire, or there is no second),
                    // and not the same gun as one carried: with both full, a swap needs USE. Not one
                    // that would overload.
                    if (!IsLongGun(l, i.Index) || i.Index == l.Primary || i.Index == l.Primary2 || !(l.PrimaryEmpty || l.Primary2 < 0))
                    {
                        return false;
                    }
                    WeaponData d = l.Weapons[i.Index].Data;
                    return d.WeightKg + d.RoundKg * (Math.Max(0, i.Ammo) + Math.Max(0, i.Reserve)) <= room;
                }
                default:
                {
                    int have = CountOf(l, i.What, out int max);
                    return have >= 0 && have < max;
                }
            }
        }

        // What taking `i` does (`use`: the player pressed USE, which also swaps a gun into a full slot).
        public static TakeResult Take(Loadout l, ref Armour a, Item i, bool use)
        {
            var o = new TakeResult();
            if (!use && !WantsAuto(l, a, i))
            {
                return o;
            }
            switch (i.What)
            {
                case Kind.Gun:
                {
                    if (!IsLongGun(l, i.Index))
                    {
                        return o;
                    }
                    Dropped d = l.Take(i.Index, i.Ammo, i.Reserve);
                    o.Taken = true;
                    // An empty gun is not left lying about.
                    if (d.Index >= 0 && d.Ammo + d.Reserve > 0)
                    {
                        o.Left.Add(new Item(Kind.Gun, d.Index, d.Ammo, d.Reserve, 100.0, 1));
                    }
                    return o;
                }
                case Kind.Ammo:
                {
                    if (!AmmoFits(l))
                    {
                        return o;
                    }
                    WeaponSim g = l.Weapons[AmmoTarget(l)];
                    g.Reserve = Math.Min(g.Reserve + g.Data.Magazine * AmmoMags, g.Data.Reserve);
                    o.Taken = true;
                    return o;
                }
                case Kind.Vest:
                case Kind.Helmet:
                {
                    bool vest = i.What == Kind.Vest;
                    double worn = vest ? a.Vest : a.Helmet;
                    int wornLevel = vest ? a.VestLevel : a.HelmetLevel;
                    if (!Armour.Better(LevelOf(i), i.Condition, wornLevel, worn))
                    {
                        return o;
                    }
                    // The worn one goes on the ground, as it is.
                    if (worn > 0.0)
                    {
                        o.Left.Add(new Item(i.What, -1, 0, 0, worn, 1, Armour.LevelOf(wornLevel)));
                    }
                    if (vest)
                    {
                        a.Vest = Math.Min(i.Condition, 100.0);
                        a.VestLevel = LevelOf(i);
                    }
                    else
                    {
                        a.Helmet = Math.Min(i.Condition, 100.0);
                        a.HelmetLevel = LevelOf(i);
                    }
                    o.Taken = true;
                    return o;
                }
                case Kind.Backpack:
                {
                    if (LevelOf(i) <= l.Backpack)
                    {
                        return o;
                    }
                    // The one worn is left (what it held stays with the player: the new one holds more).
                    if (l.Backpack > 0)
                    {
                        o.Left.Add(new Item(Kind.Backpack, -1, 0, 0, 100.0, 1, l.Backpack));
                    }
                    l.Backpack = LevelOf(i);
                    o.Taken = true;
                    return o;
                }
                default:
                {
                    int have = CountOf(l, i.What, out int max);
                    if (have < 0 || have >= max || i.Count <= 0)
                    {
                        return o;
                    }
                    int fits = Math.Min(i.Count, max - have);
                    SetCount(l, i.What, have + fits);
                    if (fits < i.Count)
                    {
                        Item rest = i.Clone();
                        rest.Count = i.Count - fits;
                        o.Left.Add(rest);
                    }
                    o.Taken = true;
                    return o;
                }
            }
        }

        // Everything a fallen soldier carried that is worth leaving (guns with rounds, armour, meds,
        // throwables).
        public static List<Item> DeathDrop(Loadout l, Armour a)
        {
            var o = new List<Item>();
            int pistol = l.Weapons.Count > 1 ? 1 : -1;
            foreach (int index in new[] { l.Primary, l.Primary2 != l.Primary ? l.Primary2 : -1, pistol != l.Primary ? pistol : -1 })
            {
                if (index < 0)
                {
                    continue;
                }
                WeaponSim g = l.Weapons[index];
                if (g.Ammo + g.Reserve > 0)
                {
                    o.Add(new Item(Kind.Gun, index, g.Ammo, g.Reserve, 100.0, 1));
                }
            }
            if (a.Vest > 0.0)
            {
                o.Add(new Item(Kind.Vest, -1, 0, 0, a.Vest, 1, Armour.LevelOf(a.VestLevel)));
            }
            if (a.Helmet > 0.0)
            {
                o.Add(new Item(Kind.Helmet, -1, 0, 0, a.Helmet, 1, Armour.LevelOf(a.HelmetLevel)));
            }
            if (l.Backpack > 0)
            {
                o.Add(new Item(Kind.Backpack, -1, 0, 0, 100.0, 1, l.Backpack));
            }
            var counts = new (Kind K, int N)[]
            {
                (Kind.Bandage, l.Bandages), (Kind.Kit, l.Kits), (Kind.Grenade, l.GrenadeCount), (Kind.Smoke, l.SmokeCount),
                (Kind.Flash, l.FlashCount), (Kind.Syringe, l.Syringes), (Kind.Pills, l.Pills),
            };
            foreach (var (k, n) in counts)
            {
                if (n > 0)
                {
                    o.Add(new Item(k, -1, 0, 0, 100.0, n));
                }
            }
            return o;
        }

        static readonly (double Below, Kind What, int Count)[] Shares =
        {
            (0.10, Kind.Vest, 1), (0.20, Kind.Helmet, 1), (0.26, Kind.Backpack, 1), (0.30, Kind.Kit, 1), (0.32, Kind.Syringe, 1),
            (0.36, Kind.Pills, PillPack), (0.42, Kind.Bandage, BandageRoll), (0.51, Kind.Ammo, 1), (0.55, Kind.Grenade, 1),
            (0.58, Kind.Smoke, 1), (0.61, Kind.Flash, 1),
        };

        // One place's loot at the start of a round (the test bed's _place_loot): about 10 in 100 a
        // vest, 10 a helmet, 6 a backpack (each of a level by LevelOdds), 4 a first-aid kit, 2 a
        // syringe, 4 pills, 6 bandages, 9 an ammo box, 4 a frag, 3 a smoke, 3 a stun grenade, the
        // rest a long gun from `gunChoices` (catalog indices) with a magazine and two spare.
        public static Item Roll(ref WowRandom r, IList<int> gunChoices, IList<WeaponData> catalog)
        {
            double roll = r.Unit();
            foreach (var s in Shares)
            {
                if (roll < s.Below)
                {
                    var o = new Item(s.What, -1, 0, 0, 100.0, s.Count, 1);
                    if (s.What == Kind.Vest || s.What == Kind.Helmet || s.What == Kind.Backpack)
                    {
                        double lv = r.Unit();
                        o.Level = lv < LevelOdds[0] ? 1 : (lv < LevelOdds[1] ? 2 : 3);
                    }
                    return o;
                }
            }
            if (gunChoices.Count == 0)
            {
                return new Item(Kind.Ammo, -1, 0, 0, 100.0, 1);
            }
            int index = gunChoices[(int)(r.Next() % (ulong)gunChoices.Count)];
            int mag = index >= 0 && index < catalog.Count ? catalog[index].Magazine : 0;
            return new Item(Kind.Gun, index, mag, mag * 2, 100.0, 1);
        }
    }
}
