// Loot in a combat operation (the test bed's pickups): taking, what is left behind, walking over
// things, what a fallen soldier leaves, and the start-of-round spread. The same checks as the Unreal
// rules' unreal/RulesTests/loot_tests.cpp, the same numbers and the same check messages. Plain NUnit:
// they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;
using static Wow.Loot;

namespace Wow.Tests
{
    public class LootTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        static WeaponData[] Catalog() => new[] { WeaponData.Rifle(), WeaponData.Pistol(), WeaponData.Marksman(), WeaponData.Shotgun() };

        [Test]
        public void LootGuns()
        {
            var l = new Loadout(Catalog());
            var a = new Armour();
            var shotgun = new Item(Kind.Gun, 3, 4, 9, 100.0, 1);
            Check(WantsAuto(l, a, shotgun), "a free second slot: walking over a shotgun takes it");
            TakeResult r = Take(l, ref a, shotgun, false);
            Check(r.Taken && r.Left.Count == 0 && l.Primary2 == 3, "taken, nothing left behind");
            var dmr = new Item(Kind.Gun, 2, 10, 20, 100.0, 1);
            Check(!WantsAuto(l, a, dmr), "both slots full: not by walking over it");
            Check(!Take(l, ref a, dmr, false).Taken, "so it stays");
            r = Take(l, ref a, dmr, true);
            Check(r.Taken && r.Left.Count == 1 && r.Left[0].Index == 3 && r.Left[0].Ammo == 4, "with USE: swapped, the shotgun left with its shells");
            Check(!WantsAuto(l, a, new Item(Kind.Gun, 1, 15, 60, 100.0, 1)), "a pistol is not a long gun");
            l.Weapons[2].Ammo = 0;
            l.Weapons[2].Reserve = 0;
            r = Take(l, ref a, new Item(Kind.Gun, 3, 6, 6, 100.0, 1), true);
            Check(r.Taken && r.Left.Count == 0, "an emptied gun swapped out is not left lying about");
        }

        [Test]
        public void LootAmmo()
        {
            var l = new Loadout(Catalog());
            var a = new Armour();
            l.Weapons[0].Reserve = 30;
            var box = new Item(Kind.Ammo, -1, 0, 0, 100.0, 1);
            Check(WantsAuto(l, a, box) && Take(l, ref a, box, false).Taken, "an ammo box is picked up by walking over it");
            Check(l.Weapons[0].Reserve == 30 + 3 * 30, "three magazines of the rifle");
            Check(!WantsAuto(l, a, box), "full: left for someone else");
            l.StripPrimary();
            l.Weapons[0].Reserve = 0;
            Check(!WantsAuto(l, a, box), "nothing to load it into: left");
        }

        [Test]
        public void LootArmour()
        {
            var l = new Loadout(Catalog());
            var a = new Armour();
            a.Vest = 40.0;
            Check(WantsAuto(l, a, new Item(Kind.Vest, -1, 0, 0, 100.0, 1)), "a better vest is put on by walking over it");
            TakeResult r = Take(l, ref a, new Item(Kind.Vest, -1, 0, 0, 100.0, 1), false);
            Check(r.Taken && a.Vest == 100.0, "on");
            Check(r.Left.Count == 1 && r.Left[0].What == Kind.Vest && r.Left[0].Condition == 40.0, "the worn one left on the ground as it was");
            Check(!WantsAuto(l, a, new Item(Kind.Vest, -1, 0, 0, 60.0, 1)) && !Take(l, ref a, new Item(Kind.Vest, -1, 0, 0, 60.0, 1), true).Taken,
                "a worse one: not even with USE");
            Check(Take(l, ref a, new Item(Kind.Helmet, -1, 0, 0, 100.0, 1), false).Taken && a.Helmet == 100.0, "a helmet onto a bare head");
        }

        [Test]
        public void LootMedsAndThrowables()
        {
            var l = new Loadout(Catalog());
            var a = new Armour();
            l.Bandages = Loadout.MaxBandages - 1;
            TakeResult r = Take(l, ref a, new Item(Kind.Bandage, -1, 0, 0, 100.0, 3), false);
            Check(r.Taken && l.Bandages == Loadout.MaxBandages, "a roll of three into a pack with room for one");
            Check(r.Left.Count == 1 && r.Left[0].Count == 2, "the other two stay on the ground");
            Check(!WantsAuto(l, a, new Item(Kind.Bandage, -1, 0, 0, 100.0, 3)), "full: walking over them does nothing");
            l.GrenadeCount = 0;
            Check(Take(l, ref a, new Item(Kind.Grenade, -1, 0, 0, 100.0, 1), false).Taken && l.GrenadeCount == 1, "a grenade");
            l.FlashCount = Loadout.MaxFlashes;
            Check(!Take(l, ref a, new Item(Kind.Flash, -1, 0, 0, 100.0, 1), true).Taken, "no room for another stun grenade");
        }

        [Test]
        public void LootDeathDrop()
        {
            var l = new Loadout(Catalog());
            var a = new Armour();
            a.Vest = 52.0;
            l.Take(3, 2, 10);
            l.Kits = 1;
            List<Item> drop = DeathDrop(l, a);
            int guns = 0;
            bool vest = false;
            bool kit = false;
            foreach (Item i in drop)
            {
                guns += i.What == Kind.Gun ? 1 : 0;
                vest = vest || (i.What == Kind.Vest && i.Condition == 52.0);
                kit = kit || (i.What == Kind.Kit && i.Count == 1);
            }
            Check(guns == 3, "the rifle, the shotgun and the pistol, with their rounds");
            Check(vest && kit, "the worn vest and the kit");
            var empty = new Loadout(Catalog());
            empty.StripPrimary();
            empty.Weapons[1].Ammo = 0;
            empty.Weapons[1].Reserve = 0;
            empty.GrenadeCount = 0;
            empty.SmokeCount = 0;
            empty.FlashCount = 0;
            Check(DeathDrop(empty, new Armour()).Count == 0, "nothing worth leaving: nothing left");
        }

        [Test]
        public void LootRollSpread()
        {
            var r = new WowRandom(104729);
            var counts = new int[12];
            var levels = new int[4];
            const int n = 20000;
            var choices = new List<int> { 0, 2, 3 };
            for (int i = 0; i < n; ++i)
            {
                Item it = Roll(ref r, choices, Catalog());
                ++counts[(int)it.What];
                if (it.What == Kind.Gun)
                {
                    Check(it.Index != 1 && it.Ammo == Catalog()[it.Index].Magazine && it.Reserve == it.Ammo * 2, "a long gun with a magazine and two spare");
                }
                if (it.What == Kind.Vest || it.What == Kind.Helmet || it.What == Kind.Backpack)
                {
                    Check(it.Level >= 1 && it.Level <= 3, "a level 1..3");
                    ++levels[it.Level];
                }
            }
            double Share(Kind k) => counts[(int)k] / (double)n;
            Near(Share(Kind.Vest), 0.10, "10% vests", 0.015);
            Near(Share(Kind.Helmet), 0.10, "10% helmets", 0.015);
            Near(Share(Kind.Backpack), 0.06, "6% backpacks", 0.015);
            Near(Share(Kind.Kit), 0.04, "4% kits", 0.015);
            Near(Share(Kind.Syringe), 0.02, "2% syringes", 0.01);
            Near(Share(Kind.Pills), 0.04, "4% pills", 0.015);
            Near(Share(Kind.Bandage), 0.06, "6% bandages", 0.015);
            Near(Share(Kind.Ammo), 0.09, "9% ammo", 0.015);
            Near(Share(Kind.Grenade) + Share(Kind.Smoke) + Share(Kind.Flash), 0.10, "10% grenades of the three kinds", 0.015);
            Near(Share(Kind.Gun), 0.39, "the rest guns", 0.02);
            double leveled = levels[1] + levels[2] + levels[3];
            Near(levels[1] / leveled, 0.55, "55% of the gear level 1", 0.03);
            Near(levels[3] / leveled, 0.12, "12% level 3 (rare)", 0.03);
        }

        // The owner (Nov 1): vests, helmets and backpacks in three levels, from the weakest to the
        // strongest (the test bed's NetPlayer.VEST_SHARES, Loadout.PACK_EXTRA).
        [Test]
        public void LootGearLevels()
        {
            var l = new Loadout(new[] { WeaponData.Rifle(), WeaponData.Pistol(), WeaponData.Marksman() });
            var a = new Armour();
            var v1 = new Item();
            v1.What = Kind.Vest;
            v1.Level = 1;
            Check(Take(l, ref a, v1, false).Taken && a.VestLevel == 1 && a.Vest == 100.0, "a level-1 vest put on");
            Near(a.Absorb(20.0, false, true), 15.0, "level 1: 25% off a body hit");
            Near(a.Vest, 85.0, "worn by 15");
            Item v3 = v1.Clone();
            v3.Level = 3;
            v3.Condition = 40.0;
            TakeResult up = Take(l, ref a, v3, false);
            Check(up.Taken && a.VestLevel == 3 && a.Vest == 40.0, "a level-3 one, however worn, is taken over a level 1");
            Check(up.Left.Count == 1 && up.Left[0].Level == 1 && up.Left[0].Condition == 85.0, "the level 1 is left, as worn as it was");
            Check(!Take(l, ref a, v1, false).Taken && !WantsAuto(l, a, v1), "a level 1 is not taken over a level 3");
            Near(a.Absorb(20.0, false, true), 10.0, "level 3: 50% off");
            Item v3New = v3.Clone();
            v3New.Condition = 100.0;
            Check(WantsAuto(l, a, v3New), "the same level in better condition: taken");
            a.Vest = 5.0;
            a.Absorb(20.0, false, true);
            Check(a.Vest == 0.0 && a.VestLevel == 0, "worn out: gone");
            var h3 = new Item();
            h3.What = Kind.Helmet;
            h3.Level = 3;
            Take(l, ref a, h3, false);
            Near(a.Absorb(20.0, true, true), 11.0, "a level-3 helmet: 45% off a headshot");
            Near(a.Helmet, 82.0, "worn by 18");
            // Before the levels (a Life-mode kit): read as level 2, PROJECT_NOTES.md's 35%.
            var old = new Armour();
            old.Vest = 100.0;
            Near(old.Absorb(20.0, false, true), 13.0, "no level: the standard vest");
            // Backpacks.
            int bare = l.MaxOf("bandages");
            var p2 = new Item();
            p2.What = Kind.Backpack;
            p2.Level = 2;
            Check(Take(l, ref a, p2, false).Taken && l.Backpack == 2 && l.MaxOf("bandages") > bare, "a level-2 backpack carries more");
            Item p1 = p2.Clone();
            p1.Level = 1;
            Check(!WantsAuto(l, a, p1) && !Take(l, ref a, p1, true).Taken, "a smaller one is not taken");
            Item p3 = p2.Clone();
            p3.Level = 3;
            TakeResult big = Take(l, ref a, p3, true);
            Check(big.Taken && l.Backpack == 3 && big.Left.Count == 1 && big.Left[0].What == Kind.Backpack && big.Left[0].Level == 2, "a bigger one: the old one left");
            l.Bandages = 0;
            var rolls = new Item();
            rolls.What = Kind.Bandage;
            rolls.Count = 50;
            TakeResult many = Take(l, ref a, rolls, true);
            Check(l.Bandages == Loadout.MaxBandages + 15 && many.Left.Count == 1 && many.Left[0].Count == 50 - l.Bandages, "a large backpack: 15 more bandages, the rest left");
            l.Syringes = 1;
            l.Pills = 3;
            List<Item> fallen = DeathDrop(l, a);
            int found = 0;
            foreach (Item i in fallen)
            {
                found += (i.What == Kind.Backpack && i.Level == 3 ? 1 : 0) + (i.What == Kind.Helmet && i.Level == 3 ? 1 : 0)
                    + (i.What == Kind.Syringe && i.Count == 1 ? 1 : 0) + (i.What == Kind.Pills && i.Count == 3 ? 1 : 0);
            }
            Check(found == 4, "a fallen soldier leaves the backpack and helmet with their levels, the syringe and the pills");
        }

        [Test]
        public void LootAutoPickupKeepsTheLoad()
        {
            var l = new Loadout(new[] { WeaponData.Rifle(), WeaponData.Pistol(), WeaponData.Marksman() });
            var a = new Armour();
            var gun = new Item();
            gun.What = Kind.Gun;
            gun.Index = 2;
            gun.Ammo = 10;
            gun.Reserve = 30;
            Check(WantsAuto(l, a, gun), "room enough: walked over, taken");
            Check(!WantsAuto(l, a, gun, 4.0), "it would overload: left (USE still takes it)");
            Check(WantsAuto(l, a, gun, 4.6 + 0.025 * 40 + 0.01), "just fits");
            var vest = new Item();
            vest.What = Kind.Vest;
            vest.Condition = 80.0;
            Check(!WantsAuto(l, a, vest, 2.0) && WantsAuto(l, a, vest, 7.0), "a first vest only with room for it");
            a.Vest = 20.0;
            Check(WantsAuto(l, a, vest, 0.0), "a better one for the one worn: no heavier");
            Check(!WantsAuto(l, a, gun, double.NaN), "no number: nothing heavy");
        }
    }
}
