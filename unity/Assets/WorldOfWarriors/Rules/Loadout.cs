// World of Warriors: the weapons and kit a player carries (the Unreal rules' Wow::Loadout, the Godot
// test bed's core/net/loadout.gd: the same numbers). Slot 0 the primary (a catalog long gun), slot 1
// the pistol (catalog entry 1), slot 2 a second long gun picked up. Switching takes the new weapon's
// equip time; grenades are cooked while held; bandages, first-aid kits, syringes and pills take
// their time in the hands. Plain C#.
using System;
using System.Collections.Generic;

namespace Wow
{
    public class LoadoutStepResult : WeaponStepResult
    {
        public bool Switched;
        public string Healed = "";  // "bandage" / "kit" / "syringe" / "pills" on the tick one is used
        public double Throw = -1.0; // seconds cooked, on the tick a grenade leaves the hand
        public bool ThrowSmoke;
        public bool ThrowFlash;
        public bool Pin;
    }

    public class Dropped
    {
        public string Kind = "";  // "gun" / "bandage" / "kit" / "syringe" / "pills" / "" nothing
        public int Index = -1;    // the gun's catalog index
        public int Ammo;
        public int Reserve;
        public int Count;

        public Dropped()
        {
        }

        public Dropped(string kind, int index, int ammo, int reserve, int count)
        {
            Kind = kind;
            Index = index;
            Ammo = ammo;
            Reserve = reserve;
            Count = count;
        }
    }

    public class Loadout
    {
        public const int Grenades = 2;
        public const int Smokes = 1;
        public const int Flashes = 1;
        public const double ThrowRecover = 0.45;
        public const double HealBandage = 15.0;
        public const double BandageTime = 4.0;
        public const double KitTime = 6.0;
        public const double HealCap = 75.0;
        public const int MaxBandages = 10;
        public const int MaxGrenades = 4;
        public const int MaxSmokes = 3;
        public const int MaxFlashes = 3;
        public const int MaxKits = 3;
        public const int StartBandages = 2;
        public const int BandageDrop = 3;
        // A syringe (the owner, Nov 1: "if the blood is low, the cure is a syringe that raises it"):
        // HEAL takes it first while below full health (HpMax), in SyringeTime, up to full health.
        public const int MaxSyringes = 2;
        public const double SyringeTime = 5.0;
        // Pills ("boosters he takes any time, that raise his energy"): BOOST at any health, in
        // PillTime, PillBoost energy each (0..BoostMax). The energy runs down by BoostDrain a second
        // and heals BoostRegen a second while there is any; above BoostFast the run is BoostSpeed faster.
        public const int MaxPills = 5;
        public const int PillDrop = 2;
        public const double PillTime = 2.0;
        public const double PillBoost = 40.0;
        public const double BoostMax = 100.0;
        public const double BoostDrain = 0.6;
        public const double BoostRegen = 0.5;
        public const double BoostFast = 60.0;
        public const double BoostSpeed = 1.06;
        // A backpack (levels 1..3, 0 none): each level carries more of each thing (MaxOf).
        public const int PackLevels = 3;
        // What it all weighs.
        public const double GrenadeKg = 0.45;
        public const double SmokeKg = 0.5;
        public const double FlashKg = 0.4;
        public const double BandageKg = 0.05;
        public const double KitKg = 0.4;
        public const double SyringeKg = 0.05;
        public const double PillKg = 0.01;
        public static readonly double[] BackpackKg = { 0.8, 1.3, 2.0 };

        public List<WeaponSim> Weapons = new List<WeaponSim>();
        public int Slot;
        public int Primary;
        public int Primary2 = -1;
        public int AskedLast;
        public int NextPrimary = -1;
        public int ClassPrimary;
        public double EquipLeft;
        public int GrenadeCount = Grenades;
        public int SmokeCount = Smokes;
        public int FlashCount = Flashes;
        public bool CookFlash;
        public bool CookSmoke;
        public int Bandages = StartBandages;
        public int Kits;
        public int Syringes;
        public int Pills;
        public double Boost;      // the pills' energy, 0..BoostMax
        public int Backpack;      // the backpack's level (0: none)
        public double HealLeft;
        public string HealKind = "";
        public double HpNow = 100.0;
        public double HpMax = 100.0;   // full health (a syringe's end), set by the body before each step
        public double HealedTo = -1.0; // set on the tick a heal finishes: the new health
        public double AimFactor = 1.0; // the shooter's steadiness (Vitals.AimFactor), on every weapon's cone
        // The body's wounds (the server's, each step): a bandage is worth using to stop a bleeding
        // even at full health, a first-aid kit to mend a hurt limb.
        public bool Bleeding;
        public bool LimbHurt;
        public double Cook;       // seconds cooking (0 none; -1 the button must be released first)
        public double ThrowLeft;

        public Loadout(IEnumerable<WeaponData> catalog)
        {
            foreach (WeaponData d in catalog)
            {
                Weapons.Add(new WeaponSim(d));
            }
            if (Weapons.Count == 0)
            {
                Weapons.Add(new WeaponSim());
            }
        }

        // A deep copy (the C++ Loadout is a value).
        public Loadout Clone()
        {
            var l = (Loadout)MemberwiseClone();
            l.Weapons = new List<WeaponSim>();
            foreach (WeaponSim w in Weapons)
            {
                l.Weapons.Add(w.Clone());
            }
            return l;
        }

        public WeaponSim Current => Weapons[HeldIndex()];

        public int HeldIndex()
        {
            if (Slot == 2 && Primary2 >= 0)
            {
                return Primary2;
            }
            return Slot == 0 || Weapons.Count < 2 ? Primary : 1;
        }

        public void ChoosePrimary(int index)
        {
            int n = Weapons.Count;
            if (index >= 0 && index < n && (index != 1 || n == 1))
            {
                NextPrimary = index;
            }
        }

        public bool IsEquipping => EquipLeft > 0.0;

        public bool IsBusy => EquipLeft > 0.0 || Cook > 0.0 || ThrowLeft > 0.0 || HealLeft > 0.0;

        public bool PrimaryEmpty => Empty(Primary);

        // The run's speed factor the energy gives.
        public double BoostSpeedFactor => Boost > BoostFast ? BoostSpeed : 1.0;

        // The most of `what` ("bandages", "kits", "grenades", "smokes", "flashes", "syringes",
        // "pills") carried with the backpack worn; -1 for anything else.
        public int MaxOf(string what)
        {
            int level = Math.Min(Math.Max(Backpack, 0), PackLevels);
            int[] extra;
            int baseCount;
            switch (what)
            {
                case "bandages": baseCount = MaxBandages; extra = new[] { 0, 5, 10, 15 }; break;
                case "kits": baseCount = MaxKits; extra = new[] { 0, 1, 2, 3 }; break;
                case "grenades": baseCount = MaxGrenades; extra = new[] { 0, 1, 2, 3 }; break;
                case "smokes": baseCount = MaxSmokes; extra = new[] { 0, 1, 1, 2 }; break;
                case "flashes": baseCount = MaxFlashes; extra = new[] { 0, 1, 1, 2 }; break;
                case "syringes": baseCount = MaxSyringes; extra = new[] { 0, 1, 2, 3 }; break;
                case "pills": baseCount = MaxPills; extra = new[] { 0, 2, 4, 6 }; break;
                default: return -1;
            }
            return baseCount + extra[level];
        }

        // How long using `kind` ("bandage", "kit", "syringe", "pills") takes.
        public static double UseTime(string kind)
        {
            switch (kind)
            {
                case "kit": return KitTime;
                case "syringe": return SyringeTime;
                case "pills": return PillTime;
                default: return BandageTime;
            }
        }

        // The energy runs down over `dt`; returns the health it gives back meanwhile.
        public double StepBoost(double dt)
        {
            if (Boost <= 0.0 || dt <= 0.0)
            {
                return 0.0;
            }
            // (Running out within the step: only the health the energy left had to give.)
            double ran = Math.Min(Boost, BoostDrain * dt);
            Boost -= ran;
            return BoostRegen * dt * (ran / (BoostDrain * dt));
        }

        public string HealChoice()
        {
            // A syringe first: it brings the most back (all the way).
            if (Syringes > 0 && HpNow < HpMax)
            {
                return "syringe";
            }
            bool hurt = HpNow < HealCap;
            if (!hurt && !Bleeding && !LimbHurt)
            {
                return "";
            }
            // A kit for a hurt limb or a deep loss; a bandage for the rest (it stops a bleeding too).
            if (Kits > 0 && (LimbHurt || HpNow < HealCap - HealBandage))
            {
                return "kit";
            }
            if (Bandages > 0 && (hurt || Bleeding))
            {
                return "bandage";
            }
            return Kits > 0 ? "kit" : "";
        }

        string StepHeal(Input i, double dt, bool sprinting)
        {
            if (HealLeft > 0.0)
            {
                if (sprinting || i.Has(Input.Jump))
                {
                    HealLeft = 0.0;
                    HealKind = "";
                    return "";
                }
                HealLeft -= dt;
                if (HealLeft > 0.0)
                {
                    return "";
                }
                HealLeft = 0.0;
                string used = HealKind;
                HealKind = "";
                if (used == "pills")
                {
                    if (Pills <= 0)
                    {
                        return "";
                    }
                    --Pills;
                    Boost = Math.Min(Boost + PillBoost, BoostMax);
                    return used;
                }
                double to = Math.Min(HpNow + HealBandage, HealCap);
                if (used == "kit")
                {
                    if (Kits <= 0)
                    {
                        return "";
                    }
                    to = HealCap;
                    --Kits;
                }
                else if (used == "syringe")
                {
                    if (Syringes <= 0)
                    {
                        return "";
                    }
                    to = HpMax;
                    --Syringes;
                }
                else
                {
                    if (Bandages <= 0)
                    {
                        return "";
                    }
                    --Bandages;
                }
                HealedTo = Math.Max(to, HpNow);
                return used;
            }
            bool healAsked = i.Has(Input.Heal);
            if ((healAsked || i.Has(Input.Boost)) && !sprinting && Cook == 0.0 && ThrowLeft <= 0.0)
            {
                string pick = healAsked ? HealChoice() : (Pills > 0 && Boost < BoostMax - 1.0 ? "pills" : "");
                if (pick.Length > 0)
                {
                    HealKind = pick;
                    HealLeft = UseTime(pick);
                    Current.ReloadLeft = 0.0;
                }
            }
            return "";
        }

        public void Refill()
        {
            if (NextPrimary >= 0)
            {
                ClassPrimary = NextPrimary;
                NextPrimary = -1;
            }
            Primary = ClassPrimary;
            Primary2 = -1;
            if (Slot == 2)
            {
                Slot = 0;
            }
            foreach (WeaponSim w in Weapons)
            {
                w.Refill();
            }
            EquipLeft = 0.0;
            HealLeft = 0.0;
            HealKind = "";
            Bandages = StartBandages;
            Kits = 0;
            Syringes = 0;
            Pills = 0;
            Boost = 0.0;
            Backpack = 0;
            GrenadeCount = Grenades;
            SmokeCount = Smokes;
            FlashCount = Flashes;
            Cook = 0.0;
            ThrowLeft = 0.0;
        }

        bool Empty(int index)
        {
            if (index < 0)
            {
                return true;
            }
            WeaponSim w = Weapons[index];
            return w.Ammo == 0 && w.Reserve == 0;
        }

        public LoadoutStepResult Step(Input i, double dt, double speed, bool grounded, bool sprinting, double runSpeed, ulong seedBase)
        {
            HealedTo = -1.0;
            int n = Weapons.Count;
            int asked = i.Has(Input.Secondary) && n > 1 ? 1 : (i.Has(Input.Weapon2) && Primary2 >= 0 ? 2 : 0);
            // The weapon changes when what is asked for changes, not every tick it differs (a gun
            // picked up is put in the hands by the server; the client's ask catches up later).
            int wanted = Slot;
            if (asked != AskedLast)
            {
                wanted = asked;
                AskedLast = asked;
            }
            // An empty long gun stays put away.
            if (wanted == 0 && PrimaryEmpty && n > 1)
            {
                wanted = Primary2 >= 0 && !Empty(Primary2) ? 2 : 1;
            }
            else if (wanted == 2 && Empty(Primary2) && n > 1)
            {
                wanted = !PrimaryEmpty ? 0 : 1;
            }
            bool switched = false;
            if (wanted != Slot)
            {
                WeaponSim old = Current;
                old.ReloadLeft = 0.0;
                old.Ads = 0.0;
                old.Burst = 0;
                Slot = wanted;
                EquipLeft = Current.Data.EquipTime;
                switched = true;
            }
            string healed = StepHeal(i, dt, sprinting);
            double thrown = -1.0;
            bool pulled = false;
            bool thrownSmoke = false;
            bool thrownFlash = false;
            ThrowLeft = Math.Max(ThrowLeft - dt, 0.0);
            if (Cook > 0.0)
            {
                Cook += dt;
                if (!i.Has(Input.Grenade) || Cook >= GrenadeSim.Fuse)
                {
                    thrown = Math.Min(Cook, GrenadeSim.Fuse);
                    Cook = i.Has(Input.Grenade) ? -1.0 : 0.0;
                    if (CookFlash)
                    {
                        --FlashCount;
                    }
                    else if (CookSmoke)
                    {
                        --SmokeCount;
                    }
                    else
                    {
                        --GrenadeCount;
                    }
                    thrownSmoke = CookSmoke;
                    thrownFlash = CookFlash;
                    ThrowLeft = ThrowRecover;
                }
            }
            else if (Cook < 0.0)
            {
                if (!i.Has(Input.Grenade))
                {
                    Cook = 0.0;
                }
            }
            else
            {
                int have = i.Has(Input.Flash) ? FlashCount : (i.Has(Input.Smoke) ? SmokeCount : GrenadeCount);
                if (i.Has(Input.Grenade) && have > 0 && ThrowLeft <= 0.0 && !sprinting)
                {
                    Cook = dt;
                    CookFlash = i.Has(Input.Flash);
                    CookSmoke = i.Has(Input.Smoke) && !CookFlash;
                    Current.ReloadLeft = 0.0;
                    pulled = true;
                }
            }
            var o = new LoadoutStepResult();
            if (IsBusy)
            {
                EquipLeft = Math.Max(EquipLeft - dt, 0.0);
                // Drawing, throwing or healing: the weapon only settles; trigger, aim and reload wait.
                Input held = i;
                held.Buttons = i.Buttons & ~(Input.Fire | Input.Aim | Input.Reload);
                Current.AimScale = AimFactor;
                o.CopyFrom(Current.Step(held, dt, speed, grounded, sprinting, runSpeed, seedBase));
                // A trigger held through the draw does not fire a semi-automatic the moment it is ready.
                if (i.Has(Input.Fire))
                {
                    Current.Burst = Math.Max(Current.Burst, 1);
                }
            }
            else
            {
                Current.AimScale = AimFactor;
                o.CopyFrom(Current.Step(i, dt, speed, grounded, sprinting, runSpeed, seedBase));
            }
            o.Switched = switched;
            o.Healed = healed;
            o.Throw = thrown;
            o.ThrowSmoke = thrownSmoke;
            o.ThrowFlash = thrownFlash;
            o.Pin = pulled;
            return o;
        }

        int IndexOfId(string id)
        {
            for (int i = 0; i < Weapons.Count; ++i)
            {
                if (Weapons[i].Data.Id == id)
                {
                    return i;
                }
            }
            return -1;
        }

        // The reserve a gun can hold: what it is issued with, twice over (picked-up rounds).
        static int MaxReserve(WeaponData d) => Math.Max(d.Reserve * 2, d.Magazine * 2);

        // What it all weighs (the carry load): the guns carried (the pistol and a second long gun
        // always; the first long gun while it has rounds) with their rounds, the throwables, the kit.
        public double WeightKg()
        {
            double kg = 0.0;
            void Gun(int index, bool always)
            {
                if (index < 0 || index >= Weapons.Count || (!always && Empty(index)))
                {
                    return;
                }
                WeaponSim w = Weapons[index];
                kg += Math.Max(0.0, w.Data.WeightKg) + Math.Max(0.0, w.Data.RoundKg) * (Math.Max(0, w.Ammo) + Math.Max(0, w.Reserve));
            }
            Gun(Primary, false);
            Gun(Weapons.Count > 1 ? 1 : -1, true);
            if (Primary2 != Primary)
            {
                Gun(Primary2, true);  // a second long gun is carried even with no rounds left
            }
            kg += GrenadeCount * GrenadeKg + SmokeCount * SmokeKg + FlashCount * FlashKg + Bandages * BandageKg + Kits * KitKg
                + Syringes * SyringeKg + Pills * PillKg;
            if (Backpack >= 1 && Backpack <= PackLevels)
            {
                kg += BackpackKg[Backpack - 1];
            }
            return kg;
        }

        // What a soldier carries, by weapon id, to be given back to a new body (Life mode keeps the
        // gear through a death).
        public class Kit
        {
            public class Gun
            {
                public string Id = "";
                public int Ammo;
                public int Reserve;

                public Gun()
                {
                }

                public Gun(string id, int ammo, int reserve)
                {
                    Id = id ?? "";
                    Ammo = ammo;
                    Reserve = reserve;
                }

                public Gun Clone() => (Gun)MemberwiseClone();
            }

            public Gun Primary = new Gun();
            public Gun Pistol = new Gun();
            public Gun Primary2 = new Gun();  // Id empty: none
            public int Slot;
            public int Grenades;
            public int Smokes;
            public int Flashes;
            public int Bandages;
            public int Kits;
            public int Syringes;
            public int Pills;
            public int Backpack;

            // A copy of its own (the C++ Kit is copied by value).
            public Kit Clone()
            {
                var k = (Kit)MemberwiseClone();
                k.Primary = Primary.Clone();
                k.Pistol = Pistol.Clone();
                k.Primary2 = Primary2.Clone();
                return k;
            }
        }

        public Kit Pack()
        {
            Kit.Gun GunOf(int index)
            {
                var g = new Kit.Gun();
                if (index >= 0 && index < Weapons.Count)
                {
                    WeaponSim w = Weapons[index];
                    g.Id = w.Data.Id;
                    g.Ammo = w.Ammo;
                    g.Reserve = w.Reserve;
                }
                return g;
            }
            return new Kit
            {
                Primary = GunOf(Primary), Pistol = GunOf(Weapons.Count > 1 ? 1 : -1), Primary2 = GunOf(Primary2), Slot = Slot,
                Grenades = GrenadeCount, Smokes = SmokeCount, Flashes = FlashCount, Bandages = Bandages, Kits = Kits,
                Syringes = Syringes, Pills = Pills, Backpack = Backpack,
            };
        }

        // Puts `k` back (a weapon the catalog lacks is skipped; rounds and counts kept within the
        // weapon's and the loadout's limits). False when something had to be dropped or cut.
        public bool Unpack(Kit k)
        {
            bool whole = true;
            int Put(Kit.Gun g)
            {
                int i = IndexOfId(g.Id);
                if (i < 0)
                {
                    whole = whole && string.IsNullOrEmpty(g.Id);
                    return -1;
                }
                WeaponSim w = Weapons[i];
                int ammo = Math.Min(Math.Max(g.Ammo, 0), w.Data.Magazine);
                int reserve = Math.Min(Math.Max(g.Reserve, 0), MaxReserve(w.Data));
                whole = whole && ammo == g.Ammo && reserve == g.Reserve;
                w.Ammo = ammo;
                w.Reserve = reserve;
                w.ReloadLeft = 0.0;
                return i;
            }
            int p = Put(k.Primary);
            // (The class's own primary stays: a gun carried is not the class's choice.)
            if (p >= 0 && (p != 1 || Weapons.Count == 1))
            {
                Primary = p;
            }
            Put(k.Pistol);
            int p2 = Put(k.Primary2);
            Primary2 = p2 >= 0 && p2 != 1 && p2 != Primary ? p2 : -1;
            Slot = k.Slot == 2 && Primary2 < 0 ? 0 : Math.Min(Math.Max(k.Slot, 0), 2);
            int Count(int want, int max)
            {
                int got = Math.Min(Math.Max(want, 0), max);
                whole = whole && got == want;
                return got;
            }
            // (The backpack first: it decides how much of the rest fits.)
            Backpack = Count(k.Backpack, PackLevels);
            GrenadeCount = Count(k.Grenades, MaxOf("grenades"));
            SmokeCount = Count(k.Smokes, MaxOf("smokes"));
            FlashCount = Count(k.Flashes, MaxOf("flashes"));
            Bandages = Count(k.Bandages, MaxOf("bandages"));
            Kits = Count(k.Kits, MaxOf("kits"));
            Syringes = Count(k.Syringes, MaxOf("syringes"));
            Pills = Count(k.Pills, MaxOf("pills"));
            // Nothing half done carries over (a cook, a heal, a weapon coming up).
            EquipLeft = 0.0;
            Cook = 0.0;
            ThrowLeft = 0.0;
            HealLeft = 0.0;
            HealKind = "";
            return whole;
        }

        public void StripPrimary()
        {
            Primary2 = -1;
            Bandages = 0;
            Kits = 0;
            Syringes = 0;
            Pills = 0;
            Boost = 0.0;
            Backpack = 0;
            WeaponSim w = Weapons[Primary];
            w.Ammo = 0;
            w.Reserve = 0;
            if (Weapons.Count > 1)
            {
                Slot = 1;
            }
            EquipLeft = 0.0;
        }

        public Dropped Drop(string what)
        {
            var o = new Dropped();
            if (HealLeft > 0.0)
            {
                return o;
            }
            if (what == "gun1" || what == "gun2")
            {
                bool first = what == "gun1";
                int index = first ? Primary : Primary2;
                if (Empty(index) && !(!first && index >= 0))
                {
                    return o;
                }
                WeaponSim w = Weapons[index];
                o = new Dropped("gun", index, w.Ammo, w.Reserve, 1);
                w.ReloadLeft = 0.0;
                bool inHands = first ? Slot == 0 : Slot == 2;
                if (first)
                {
                    w.Ammo = 0;
                    w.Reserve = 0;
                }
                else
                {
                    Primary2 = -1;
                }
                if (inHands)
                {
                    int pistol = Math.Min(Weapons.Count, 2) - 1;
                    Slot = first && Primary2 >= 0 ? 2 : (!first && !PrimaryEmpty ? 0 : pistol);
                    EquipLeft = Current.Data.EquipTime;
                }
                return o;
            }
            if (what == "bandage" && Bandages > 0)
            {
                int count = Math.Min(Bandages, BandageDrop);
                Bandages -= count;
                return new Dropped("bandage", -1, 0, 0, count);
            }
            if (what == "kit" && Kits > 0)
            {
                --Kits;
                return new Dropped("kit", -1, 0, 0, 1);
            }
            if (what == "syringe" && Syringes > 0)
            {
                --Syringes;
                return new Dropped("syringe", -1, 0, 0, 1);
            }
            if (what == "pills" && Pills > 0)
            {
                int count = Math.Min(Pills, PillDrop);
                Pills -= count;
                return new Dropped("pills", -1, 0, 0, count);
            }
            return o;
        }

        // Picks up catalog weapon `kind` with `ammo` / `reserve`; returns the gun it replaced.
        public Dropped Take(int kind, int ammo, int reserveCount)
        {
            int n = Weapons.Count;
            kind = Math.Min(Math.Max(kind, 0), n - 1);
            int into = 0;
            if (kind == Primary2)
            {
                into = 2;
            }
            else if (kind == Primary || PrimaryEmpty)
            {
                into = 0;
            }
            else if (Primary2 < 0 && n > 1)
            {
                into = 2;
            }
            else if (Slot == 2)
            {
                into = 2;
            }
            int was = into == 2 ? Primary2 : Primary;
            var o = new Dropped();
            if (was >= 0)
            {
                WeaponSim old = Weapons[was];
                o = new Dropped("gun", was, old.Ammo, old.Reserve, 1);
                old.ReloadLeft = 0.0;
            }
            if (into == 2)
            {
                Primary2 = kind;
            }
            else
            {
                Primary = kind;
            }
            WeaponSim w = Weapons[kind];
            w.Refill();
            w.Ammo = Math.Min(Math.Max(ammo, 0), w.Data.Magazine);
            w.Reserve = Math.Max(reserveCount, 0);
            Slot = into;
            EquipLeft = w.Data.EquipTime;
            return o;
        }
    }
}
