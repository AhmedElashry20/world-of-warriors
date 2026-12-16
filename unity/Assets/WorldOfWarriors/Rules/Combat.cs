// World of Warriors: input frames, movement, weapons, hit geometry, lag compensation, grenades,
// armour and the loadout (the Unreal rules' WowCombat.h / .cpp, the Godot test bed's core/net:
// the same numbers and the same random streams). The server steps these with each input frame
// and decides every shot; the owning client steps identical copies only to predict. Plain C#.
//
// Units: metres, seconds, radians (angles in WeaponData are degrees, as tuned). Axes: Y up, -Z
// ahead at yaw 0, yaw about +Y (the Unity adapter converts at the boundary).
using System;
using System.Collections.Generic;

namespace Wow
{
    // ---- One tick of player input: the only thing a client sends about itself --------------
    public struct Input
    {
        public const uint Jump = 1;
        public const uint Sprint = 2;
        public const uint Crouch = 4;
        public const uint Walk = 8;
        public const uint Fire = 16;
        public const uint Aim = 32;
        public const uint Reload = 64;
        public const uint Prone = 128;
        public const uint LeanLeft = 256;
        public const uint LeanRight = 512;
        public const uint Secondary = 1024;  // a level: the pistol in the hands
        public const uint Grenade = 2048;    // held: cooking; released: thrown
        public const uint Use = 4096;
        public const uint Smoke = 8192;      // with Grenade: a smoke
        public const uint Weapon2 = 16384;   // a level: the second long gun
        public const uint Heal = 32768;
        public const uint Flash = 65536;     // with Grenade: a stun grenade
        public const uint Melee = 131072;    // a strike with the fists (pressed)
        public const uint Boost = 262144;    // held: take pills (energy), at any health
        public const uint AllButtons = 524287;
        public const double PitchLimit = 1.45;

        public uint Seq;
        public Vec2 Move;  // x right, y back (-1 forward), at most unit length
        public double Yaw;
        public double Pitch;
        public uint Buttons;
        // The server tick (fractional) the client was drawing others at: shots are tested there.
        public double ViewTick;

        public bool Has(uint b) => (Buttons & b) != 0;

        // What the server does with every frame from a client: false for NaN / infinite numbers;
        // otherwise move clamped to unit length, yaw wrapped, pitch clamped, unknown buttons dropped.
        public bool Sanitize()
        {
            if (!WowMath.IsFinite(Move.X) || !WowMath.IsFinite(Move.Y) || !WowMath.IsFinite(Yaw) || !WowMath.IsFinite(Pitch)
                || !WowMath.IsFinite(ViewTick))
            {
                return false;
            }
            double l = Move.Length();
            if (l > 1.0)
            {
                Move = Move * (1.0 / l);
            }
            Yaw = WowMath.Wrap(Yaw, -WowMath.Pi, WowMath.Pi);
            Pitch = WowMath.Clamp(Pitch, -PitchLimit, PitchLimit);
            Buttons &= AllButtons;
            return true;
        }
    }

    // ---- Movement (shared by server simulation and client prediction) ----------------------
    public static class Movement
    {
        public const double AccelGround = 12.0;
        public const double AccelAir = 2.5;
        // Stances.
        public const int Stand = 0;
        public const int Crouch = 1;
        public const int Prone = 2;
        public const int Slide = 3;
        public const double ProneSpeed = 0.9;
        public const double SlideTime = 0.8;
        public const double SlideBoost = 1.15;
        public const double SlideFriction = 1.6;
        public const double SlideMinSpeed = 2.6;
        public const double LeanRate = 6.0;
        public const double LeanOffset = 0.35;
        public const double VaultMin = 0.45;
        public const double VaultMax = 1.35;
        public const double VaultTime = 0.42;
        public const double ClimbMax = 2.2;
        public const double ClimbTime = 0.85;
        public const double WindowTime = 0.75;
        public const double WindowSillMin = 0.7;
        public const double WindowSillMax = 1.4;
        public const double WindowRoom = 0.7;
        public const double VaultReach = 1.2;

        public static bool IsSprinting(Input i) =>
            i.Has(Input.Sprint) && i.Move.Y < -0.5 && !i.Has(Input.Crouch) && !i.Has(Input.Prone) && !i.Has(Input.Fire) && !i.Has(Input.Aim);

        public static double WishSpeed(Input i, Balance b, double adsFactor = 1.0)
        {
            double aimK = i.Has(Input.Aim) ? adsFactor : 1.0;
            if (i.Has(Input.Prone))
            {
                return ProneSpeed;
            }
            if (i.Has(Input.Crouch))
            {
                return b.CrouchSpeed * aimK;
            }
            if (i.Has(Input.Walk))
            {
                return b.WalkSpeed * aimK;
            }
            if (IsSprinting(i))
            {
                return b.SprintSpeed;
            }
            return b.RunSpeed * aimK;
        }

        public static Vec3 WishDir(Input i)
        {
            Vec3 d = WowMath.RotateYaw(new Vec3(i.Move.X, 0.0, i.Move.Y), i.Yaw);
            double l = d.Length();
            return l > 1.0 ? d * (1.0 / l) : d;
        }

        public static Vec3 StepVelocity(Vec3 vel, Input i, bool onFloor, double dt, Balance b, double gravity, double adsFactor = 1.0)
        {
            Vec3 target = WishDir(i) * WishSpeed(i, b, adsFactor);
            double k = 1.0 - Math.Exp(-(onFloor ? AccelGround : AccelAir) * dt);
            var o = new Vec3(WowMath.Lerp(vel.X, target.X, k), vel.Y, WowMath.Lerp(vel.Z, target.Z, k));
            if (onFloor)
            {
                bool canJump = i.Has(Input.Jump) && !i.Has(Input.Crouch) && !i.Has(Input.Prone);
                o.Y = canJump ? b.JumpVelocity : Math.Min(o.Y, 0.0);
            }
            else
            {
                o.Y -= gravity * dt;
            }
            return o;
        }

        public static Vec3 SlideVelocity(Vec3 vel, bool onFloor, double dt, double gravity)
        {
            double k = Math.Exp(-SlideFriction * dt);
            return new Vec3(vel.X * k, onFloor ? Math.Min(vel.Y, 0.0) : vel.Y - gravity * dt, vel.Z * k);
        }

        public static double LeanToward(double lean, Input i, double dt, bool allowed)
        {
            double want = 0.0;
            if (allowed)
            {
                want = (i.Has(Input.LeanRight) ? 1.0 : 0.0) - (i.Has(Input.LeanLeft) ? 1.0 : 0.0);
            }
            return WowMath.MoveToward(lean, want, LeanRate * dt);
        }

        public static Vec3 LeanOffsetFor(double yaw, double lean) => WowMath.RotateYaw(new Vec3(LeanOffset * lean, -0.08 * Math.Abs(lean), 0.0), yaw);

        // What an obstacle `height` metres over the feet allows: 0 none, 1 vault, 2 climb.
        public static int ObstacleMove(double height)
        {
            if (height >= VaultMin && height <= VaultMax)
            {
                return 1;
            }
            return height > VaultMax && height <= ClimbMax ? 2 : 0;
        }
    }

    // ---- A firearm's tunables (a ScriptableObject row in Unity) ----------------------------
    public class WeaponData
    {
        public string Id = "rifle";
        public string Category = "";
        public int UnlockLevel = 1;
        // Damage
        public double Damage = 25.0;
        public double HeadshotMultiplier = 2.0;
        public double FalloffStart = 30.0;
        public double FalloffEnd = 70.0;
        public double MinDamageFactor = 0.7;
        public double MaxRange = 300.0;
        public int Pellets = 1;
        public double PelletSpread = 0.0;  // degrees
        // Handling
        public bool Automatic = true;
        public double RoundsPerMinute = 750.0;
        public int Magazine = 30;
        public int Reserve = 120;
        public double ReloadTime = 2.1;
        public double ReloadEmptyTime = 2.6;
        public bool ReloadPerRound;
        public double AdsTime = 0.22;
        public double AdsMoveFactor = 0.7;
        public double SprintOutTime = 0.15;
        public double EquipTime = 0.6;
        // Spread (degrees)
        public double SpreadHip = 2.4;
        public double SpreadAds = 0.12;
        public double SpreadMove = 1.6;
        public double SpreadAir = 3.0;
        public double SpreadCrouchFactor = 0.75;
        public double SpreadPerShot = 0.18;
        public double SpreadMaxBloom = 1.8;
        public double SpreadRecovery = 6.0;
        // Recoil (degrees)
        public double RecoilUp = 0.55;
        public double RecoilSide = 0.22;
        public double RecoilAdsFactor = 0.75;
        public double RecoilRecovery = 5.0;
        // Presentation (client only)
        public bool Scope;
        public double AdsFovFactor = 0.72;
        public string Sound = "";  // the recording its shots use (empty: the id)
        public double SoundPitch = 1.0;
        // Weight: the gun empty, one round.
        public double WeightKg = 3.6;
        public double RoundKg = 0.012;
        // The wind's push on its bullet; its round's muzzle speed (m/s) and the sights' zero range.
        public double DriftK = 1.0e-6;
        public double MuzzleSpeed = 900.0;
        public double ZeroRange = 100.0;

        public string SoundKind => string.IsNullOrEmpty(Sound) ? Id : Sound;

        public double FireInterval() => 60.0 / RoundsPerMinute;

        public WeaponData Clone() => (WeaponData)MemberwiseClone();

        public double DamageAt(double distance, bool headshot)
        {
            double t = WowMath.Clamp((distance - FalloffStart) / Math.Max(FalloffEnd - FalloffStart, 0.001), 0.0, 1.0);
            double d = Damage * WowMath.Lerp(1.0, MinDamageFactor, t);
            return d * (headshot ? HeadshotMultiplier : 1.0);
        }

        // The four built-in weapons (data/weapons/*.tres in the test bed).
        public static WeaponData Rifle() => new WeaponData { Category = "assault_rifle" };

        public static WeaponData Marksman() => new WeaponData
        {
            WeightKg = 4.6, RoundKg = 0.025, Id = "dmr", Category = "dmr", Damage = 52.0, HeadshotMultiplier = 2.4,
            FalloffStart = 60.0, FalloffEnd = 150.0, MinDamageFactor = 0.85, MaxRange = 500.0, Automatic = false,
            RoundsPerMinute = 280.0, Magazine = 10, Reserve = 40, ReloadTime = 2.6, ReloadEmptyTime = 3.1, AdsTime = 0.32,
            AdsMoveFactor = 0.55, SprintOutTime = 0.22, EquipTime = 0.75, SpreadHip = 3.4, SpreadAds = 0.02, SpreadMove = 2.2,
            SpreadAir = 4.0, SpreadCrouchFactor = 0.7, SpreadPerShot = 0.6, SpreadMaxBloom = 2.0, SpreadRecovery = 4.0,
            RecoilUp = 1.7, RecoilSide = 0.35, RecoilAdsFactor = 0.7, RecoilRecovery = 4.5, Scope = true, AdsFovFactor = 0.3,
        };

        public static WeaponData Pistol() => new WeaponData
        {
            WeightKg = 0.9, RoundKg = 0.008, Id = "pistol", Category = "pistol", Damage = 21.0, FalloffStart = 15.0,
            FalloffEnd = 40.0, MinDamageFactor = 0.6, MaxRange = 120.0, Automatic = false, RoundsPerMinute = 400.0,
            Magazine = 15, Reserve = 60, ReloadTime = 1.5, ReloadEmptyTime = 1.9, AdsTime = 0.15, AdsMoveFactor = 0.85,
            SprintOutTime = 0.08, EquipTime = 0.35, SpreadHip = 1.8, SpreadAds = 0.25, SpreadMove = 1.0, SpreadAir = 2.5,
            SpreadCrouchFactor = 0.8, SpreadPerShot = 0.35, SpreadMaxBloom = 1.5, SpreadRecovery = 7.0, RecoilUp = 1.1,
            RecoilSide = 0.3, RecoilAdsFactor = 0.8, RecoilRecovery = 7.0, AdsFovFactor = 0.85,
        };

        public static WeaponData Shotgun() => new WeaponData
        {
            WeightKg = 3.4, RoundKg = 0.045, Id = "shotgun", Category = "shotgun", Damage = 14.0, HeadshotMultiplier = 1.5,
            FalloffStart = 6.0, FalloffEnd = 22.0, MinDamageFactor = 0.25, MaxRange = 60.0, Pellets = 8, PelletSpread = 3.2,
            Automatic = false, RoundsPerMinute = 75.0, Magazine = 6, Reserve = 30, ReloadTime = 0.5, ReloadEmptyTime = 0.85,
            ReloadPerRound = true, AdsTime = 0.25, AdsMoveFactor = 0.75, SprintOutTime = 0.2, EquipTime = 0.65, SpreadHip = 1.2,
            SpreadAds = 0.5, SpreadMove = 0.8, SpreadAir = 2.0, SpreadCrouchFactor = 0.85, SpreadPerShot = 0.0,
            SpreadMaxBloom = 0.0, SpreadRecovery = 6.0, RecoilUp = 3.2, RecoilSide = 0.6, RecoilAdsFactor = 0.85,
            RecoilRecovery = 3.0, AdsFovFactor = 0.85,
        };
    }

    // A shot's direction: yaw and pitch, radians.
    public struct ShotDir
    {
        public double Yaw;
        public double Pitch;

        public ShotDir(double yaw, double pitch)
        {
            Yaw = yaw;
            Pitch = pitch;
        }
    }

    public class WeaponStepResult
    {
        public List<ShotDir> Shots = new List<ShotDir>();  // one per pellet
        public int Fired;                                    // trigger shots
        public bool ReloadStarted;
        public bool ReloadDone;
        public bool RoundIn;
        public bool Dry;

        public void CopyFrom(WeaponStepResult o)
        {
            Shots = o.Shots;
            Fired = o.Fired;
            ReloadStarted = o.ReloadStarted;
            ReloadDone = o.ReloadDone;
            RoundIn = o.RoundIn;
            Dry = o.Dry;
        }
    }

    // ---- One held firearm: ammo, timing, reload, aim, spread, recoil ------------------------
    // Random spread comes from a seed both sides know (player, input seq, shot number), so the
    // shooter's predicted tracers match the server's bullets. Recoil is added to the look on both
    // machines, so a modified client cannot remove it.
    public class WeaponSim
    {
        public const double MaxRecoilUp = 9.0;
        public const double MaxRecoilSide = 4.0;
        public const double PatternJitter = 0.25;
        public const int PatternStraight = 3;

        public WeaponData Data;
        public int Ammo;
        public int Reserve;
        public double Cooldown;
        public double ReloadLeft;
        public double Ads;
        public double Bloom;
        public Vec2 Recoil;  // degrees: X up, Y side (positive turns left)
        public int Burst;
        public double SprintOut;
        // The shooter's own steadiness on the cone (Vitals.AimFactor; 1 average). Set by the loadout.
        public double AimScale = 1.0;

        public WeaponSim(WeaponData d = null)
        {
            Data = (d ?? new WeaponData()).Clone();
            Refill();
        }

        public WeaponSim Clone()
        {
            var w = (WeaponSim)MemberwiseClone();
            w.Data = Data.Clone();
            return w;
        }

        public void Refill()
        {
            Ammo = Data.Magazine;
            Reserve = Data.Reserve;
            Cooldown = 0.0;
            ReloadLeft = 0.0;
            Ads = 0.0;
            Bloom = 0.0;
            Recoil = new Vec2();
            Burst = 0;
            SprintOut = 0.0;
        }

        public bool IsReloading => ReloadLeft > 0.0;

        // Cone half-angle, degrees.
        public double Spread(double speed, bool grounded, bool crouching, double runSpeed, double skillFactor = 1.0)
        {
            double s = WowMath.Lerp(Data.SpreadHip, Data.SpreadAds, Ads);
            s += Data.SpreadMove * WowMath.Clamp(speed / Math.Max(runSpeed, 0.01), 0.0, 1.0) * (1.0 - Ads * 0.7);
            if (!grounded)
            {
                s += Data.SpreadAir;
            }
            s += Bloom * (1.0 - Ads * 0.6);
            if (crouching)
            {
                s *= Data.SpreadCrouchFactor;
            }
            return s * skillFactor;
        }

        public WeaponStepResult Step(Input i, double dt, double speed, bool grounded, bool sprinting, double runSpeed, ulong seedBase)
        {
            var o = new WeaponStepResult();
            Ads = WowMath.MoveToward(Ads, i.Has(Input.Aim) && !sprinting ? 1.0 : 0.0, dt / Math.Max(Data.AdsTime, 0.01));
            SprintOut = sprinting ? Data.SprintOutTime : Math.Max(SprintOut - dt, 0.0);
            Bloom = WowMath.MoveToward(Bloom, 0.0, Data.SpreadRecovery * dt);

            if (ReloadLeft > 0.0 && Data.ReloadPerRound && Ammo > 0 && i.Has(Input.Fire) && Cooldown <= 0.0)
            {
                // A shell tube: pulling the trigger stops loading and fires what is in.
                ReloadLeft = 0.0;
            }
            if (ReloadLeft > 0.0)
            {
                ReloadLeft -= dt;
                if (ReloadLeft <= 0.0)
                {
                    ReloadLeft = 0.0;
                    int take = Math.Min(Data.Magazine - Ammo, Reserve);
                    if (Data.ReloadPerRound)
                    {
                        take = Math.Min(take, 1);
                        o.RoundIn = true;
                    }
                    Ammo += take;
                    Reserve -= take;
                    if (Data.ReloadPerRound && Ammo < Data.Magazine && Reserve > 0)
                    {
                        ReloadLeft = Data.ReloadTime;
                    }
                    else
                    {
                        o.ReloadDone = true;
                    }
                }
            }
            else if (Reserve > 0 && Ammo < Data.Magazine && (i.Has(Input.Reload) || (Ammo == 0 && i.Has(Input.Fire))))
            {
                ReloadLeft = Ammo == 0 ? Data.ReloadEmptyTime : Data.ReloadTime;
                Burst = 0;
                o.ReloadStarted = true;
            }

            bool trigger = i.Has(Input.Fire) && ReloadLeft <= 0.0 && SprintOut <= 0.0 && !sprinting;
            // Semi-automatic: `Burst` counts this press's shots (reset on release).
            bool pressSpent = !Data.Automatic && Burst > 0;
            Cooldown -= dt;
            if (trigger && Ammo <= 0 && Cooldown <= 0.0)
            {
                o.Dry = true;
                Cooldown = Data.FireInterval();
            }
            while (trigger && !pressSpent && Ammo > 0 && Cooldown <= 0.0)
            {
                // Prone steadies the aim a little more than crouching.
                bool low = i.Has(Input.Crouch) || i.Has(Input.Prone);
                double steady = WowMath.IsFinite(AimScale) ? WowMath.Clamp(AimScale, 0.5, 1.6) : 1.0;
                double cone = WowMath.Radians(Spread(speed, grounded, low, runSpeed, (i.Has(Input.Prone) ? 0.7 : 1.0) * steady));
                var rng = new WowRandom(WowMath.Mix(seedBase ^ WowMath.Mix(unchecked((ulong)Burst + 0x51ED27UL))));
                double ang = rng.Unit() * WowMath.Tau;
                double r = Math.Sqrt(rng.Unit()) * cone;
                var aim = new ShotDir(i.Yaw + WowMath.Radians(Recoil.Y) + Math.Cos(ang) * r, i.Pitch + WowMath.Radians(Recoil.X) + Math.Sin(ang) * r);
                for (int k = 0; k < Data.Pellets; ++k)
                {
                    if (Data.Pellets == 1)
                    {
                        o.Shots.Add(aim);
                        continue;
                    }
                    double pa = rng.Unit() * WowMath.Tau;
                    double pr = Math.Sqrt(rng.Unit()) * WowMath.Radians(Data.PelletSpread);
                    o.Shots.Add(new ShotDir(aim.Yaw + Math.Cos(pa) * pr, aim.Pitch + Math.Sin(pa) * pr));
                }
                ++o.Fired;
                --Ammo;
                ++Burst;
                Cooldown += Data.FireInterval();
                Bloom = Math.Min(Bloom + Data.SpreadPerShot, Data.SpreadMaxBloom);
                pressSpent = !Data.Automatic;
                double kk = WowMath.Lerp(1.0, Data.RecoilAdsFactor, Ads);
                double side = PatternSide(Data, Burst) * Data.RecoilSide + rng.Range(-1.0, 1.0) * Data.RecoilSide * PatternJitter;
                Recoil.X = Math.Min(Recoil.X + Data.RecoilUp * kk, MaxRecoilUp);
                Recoil.Y = WowMath.Clamp(Recoil.Y + side * kk, -MaxRecoilSide, MaxRecoilSide);
            }
            if (!trigger || Ammo <= 0)
            {
                Cooldown = Math.Max(Cooldown, 0.0);
            }
            if (!i.Has(Input.Fire))
            {
                Burst = 0;
            }
            // The aim settles only once the trigger is released, so a held burst keeps climbing.
            if (!trigger)
            {
                Recoil = Recoil * Math.Exp(-Data.RecoilRecovery * dt);
            }
            return o;
        }

        // The side kick (in RecoilSide units) of shot `burstShot` (1: the first) of a burst: each
        // weapon its own swing, the same every burst, so a player learns to pull against it.
        public static double PatternSide(WeaponData d, int burstShot)
        {
            if (burstShot <= PatternStraight)
            {
                return 0.0;
            }
            ulong h = WowMath.HashString(d.Id);
            double sign = h % 2 == 0 ? 1.0 : -1.0;
            double width = 0.7 + (double)((h / 2) % 50) / 100.0;
            double pace = 0.3 + (double)((h / 100) % 20) / 100.0;
            return sign * width * Math.Sin((burstShot - PatternStraight) * pace);
        }
    }

    // ---- Hit geometry (lag compensation tests past poses without moving physics bodies) -----
    public struct Hit
    {
        public bool Struck;
        public double Dist;
        public bool Head;

        public Hit(bool struck, double dist, bool head)
        {
            Struck = struck;
            Dist = dist;
            Head = head;
        }
    }

    public static class Hitscan
    {
        public const double HeadRadius = 0.13;
        public const double HeadStand = 1.66;
        public const double HeadCrouch = 1.0;
        public const double HeadCrouchAhead = 0.25;
        public const double BodyRadius = 0.27;
        public const double BodyBottom = 0.12;
        public const double BodyTopStand = 1.28;
        public const double BodyTopCrouch = 0.8;
        public const double ProneRadius = 0.22;
        public static readonly Vec3 ProneHead = new Vec3(0.0, 0.24, -0.6);
        public static readonly Vec3 ProneBodyBack = new Vec3(0.0, 0.18, 0.85);
        public static readonly Vec3 ProneBodyFront = new Vec3(0.0, 0.2, -0.4);
        public static readonly Vec3 SlideHead = new Vec3(0.0, 0.68, 0.3);
        public static readonly Vec3 SlideBodyFeet = new Vec3(0.0, 0.15, -0.72);
        public static readonly Vec3 SlideBodyBack = new Vec3(0.0, 0.36, 0.12);

        public static double RaySphere(Vec3 o, Vec3 d, Vec3 c, double r)
        {
            Vec3 oc = o - c;
            double bq = oc.Dot(d);
            double cq = oc.Dot(oc) - r * r;
            double h = bq * bq - cq;
            if (h < 0.0)
            {
                return -1.0;
            }
            h = Math.Sqrt(h);
            double t = -bq - h;
            if (t < 0.0)
            {
                t = -bq + h;
            }
            return t >= 0.0 ? t : -1.0;
        }

        public static double RayCapsule(Vec3 o, Vec3 d, Vec3 a, Vec3 b, double r)
        {
            Vec3 ba = b - a;
            Vec3 oa = o - a;
            double baba = ba.Dot(ba);
            double bard = ba.Dot(d);
            double baoa = ba.Dot(oa);
            double rdoa = d.Dot(oa);
            double oaoa = oa.Dot(oa);
            double qa = baba - bard * bard;
            double qb = baba * rdoa - baoa * bard;
            double qc = baba * oaoa - baoa * baoa - r * r * baba;
            if (Math.Abs(qa) > 1e-9)
            {
                double h = qb * qb - qa * qc;
                if (h >= 0.0)
                {
                    double t = (-qb - Math.Sqrt(h)) / qa;
                    double y = baoa + t * bard;
                    if (t >= 0.0 && y > 0.0 && y < baba)
                    {
                        return t;
                    }
                }
            }
            // The caps (also a ray along the axis).
            double best = -1.0;
            foreach (Vec3 c in new[] { a, b })
            {
                double tc = RaySphere(o, d, c, r);
                if (tc >= 0.0 && (best < 0.0 || tc < best))
                {
                    best = tc;
                }
            }
            return best;
        }

        public static Hit HitPose(Vec3 o, Vec3 d, Vec3 feet, int stance, double yaw, double lean, double maxDist)
        {
            Vec3 headC;
            Vec3 bottom;
            Vec3 top;
            double radius = BodyRadius;
            if (stance == Movement.Prone)
            {
                headC = feet + WowMath.RotateYaw(ProneHead, yaw);
                bottom = feet + WowMath.RotateYaw(ProneBodyBack, yaw);
                top = feet + WowMath.RotateYaw(ProneBodyFront, yaw);
                radius = ProneRadius;
            }
            else if (stance == Movement.Slide)
            {
                headC = feet + WowMath.RotateYaw(SlideHead, yaw);
                bottom = feet + WowMath.RotateYaw(SlideBodyFeet, yaw);
                top = feet + WowMath.RotateYaw(SlideBodyBack, yaw);
                radius = ProneRadius;
            }
            else
            {
                bool crouched = stance == Movement.Crouch;
                Vec3 side = Movement.LeanOffsetFor(yaw, lean);
                headC = feet + new Vec3(0.0, crouched ? HeadCrouch : HeadStand, 0.0) + side;
                if (crouched)
                {
                    headC = headC + WowMath.RotateYaw(new Vec3(0.0, 0.0, -HeadCrouchAhead), yaw);
                }
                bottom = feet + new Vec3(0.0, BodyBottom, 0.0);
                top = feet + new Vec3(0.0, crouched ? BodyTopCrouch : BodyTopStand, 0.0) + side * 0.7;
            }
            double th = RaySphere(o, d, headC, HeadRadius);
            double tb = RayCapsule(o, d, bottom, top, radius);
            var best = new Hit();
            if (th >= 0.0 && th <= maxDist)
            {
                best = new Hit(true, th, true);
            }
            if (tb >= 0.0 && tb <= maxDist && (!best.Struck || tb < best.Dist))
            {
                best = new Hit(true, tb, false);
            }
            return best;
        }

        public static Hit HitPlayer(Vec3 o, Vec3 d, Vec3 feet, bool crouching, double maxDist) =>
            HitPose(o, d, feet, crouching ? Movement.Crouch : Movement.Stand, 0.0, 0.0, maxDist);
    }

    // Where one player was, tick by tick, for the last second.
    public struct Pose
    {
        public Vec3 Feet;
        public int Stance;   // Movement.Stand ...
        public bool Dead;    // (C++: bAlive; inverted so a default Pose is a live one)
        public double Yaw;
        public double Lean;

        public bool Alive
        {
            get => !Dead;
            set => Dead = !value;
        }
    }

    public class PoseHistory
    {
        public const int MaxTicks = 60;

        readonly List<int> _ticks = new List<int>();
        readonly List<Pose> _poses = new List<Pose>();

        public void Record(int tick, Pose p)
        {
            _ticks.Add(tick);
            _poses.Add(p);
            if (_ticks.Count > MaxTicks)
            {
                _ticks.RemoveAt(0);
                _poses.RemoveAt(0);
            }
        }

        public void Clear()
        {
            _ticks.Clear();
            _poses.Clear();
        }

        public int OldestTick => _ticks.Count == 0 ? -1 : _ticks[0];

        // Interpolated at a fractional tick, clamped to what is stored; false when empty.
        public bool Sample(double atTick, out Pose o)
        {
            o = new Pose();
            int n = _ticks.Count;
            if (n == 0)
            {
                return false;
            }
            if (atTick <= _ticks[0])
            {
                o = _poses[0];
                return true;
            }
            if (atTick >= _ticks[n - 1])
            {
                o = _poses[n - 1];
                return true;
            }
            int i = n - 1;
            while (i > 0 && _ticks[i - 1] > atTick)
            {
                --i;
            }
            Pose a = _poses[i - 1];
            Pose b = _poses[i];
            double t = (atTick - _ticks[i - 1]) / (double)(_ticks[i] - _ticks[i - 1]);
            o.Feet = a.Feet.Lerp(b.Feet, t);
            o.Stance = t > 0.5 ? b.Stance : a.Stance;
            o.Alive = a.Alive && b.Alive;
            o.Yaw = WowMath.LerpAngle(a.Yaw, b.Yaw, t);
            o.Lean = WowMath.Lerp(a.Lean, b.Lean, t);
            return true;
        }
    }

    // ---- Armour (PROJECT_NOTES.md: vest -35% and wears per hit; a helmet for the head) --------------
    // Vests and helmets in three levels (the owner, Nov 1: "from the weakest to the strongest"),
    // each its own share of a hit and its own wear. Level 2 is the vest and helmet of PROJECT_NOTES.md
    // (35%, 30%); a level of 0 with a condition (armour from before the levels) is read as level 2.
    public struct Armour
    {
        public const double VestShare = 0.35;
        public const double VestWear = 12.0;
        public const double HelmetShare = 0.3;
        public const double HelmetWear = 25.0;
        public const int Levels = 3;
        public static readonly double[] VestShares = { 0.25, 0.35, 0.5 };
        public static readonly double[] VestWears = { 15.0, 12.0, 9.0 };
        public static readonly double[] HelmetShares = { 0.2, 0.3, 0.45 };
        public static readonly double[] HelmetWears = { 30.0, 25.0, 18.0 };
        public const double VestKg = 6.0;
        public const double HelmetKg = 1.4;

        public double Vest;    // condition 0..100 (0: none)
        public double Helmet;
        public int VestLevel;  // 1..3 (0: read as 2, see LevelOf)
        public int HelmetLevel;

        // The level whose numbers a worn `level` uses (1..3; anything else: 2).
        public static int LevelOf(int level) => level >= 1 && level <= Levels ? level : 2;

        // Whether a vest or helmet of `level` in `condition` is better than the one worn
        // (`wornLevel` in `worn`; 0: none): a higher level, or the same in better condition.
        public static bool Better(int level, double condition, int wornLevel, double worn) =>
            worn <= 0.0 || LevelOf(level) > LevelOf(wornLevel) || (LevelOf(level) == LevelOf(wornLevel) && condition > worn);

        public double WeightKg => (Vest > 0.0 ? VestKg : 0.0) + (Helmet > 0.0 ? HelmetKg : 0.0);

        // The damage that gets through a hit from a weapon, wearing what took it. The vest does not
        // cover the head; the shrinking zone ignores both (fromWeapon false).
        public double Absorb(double damage, bool head, bool fromWeapon)
        {
            if (!fromWeapon)
            {
                return damage;
            }
            if (head && Helmet > 0.0)
            {
                int l = LevelOf(HelmetLevel) - 1;
                Helmet = Math.Max(Helmet - HelmetWears[l], 0.0);
                if (Helmet <= 0.0)
                {
                    HelmetLevel = 0;
                }
                return damage * (1.0 - HelmetShares[l]);
            }
            if (!head && Vest > 0.0)
            {
                int l = LevelOf(VestLevel) - 1;
                Vest = Math.Max(Vest - VestWears[l], 0.0);
                if (Vest <= 0.0)
                {
                    VestLevel = 0;
                }
                return damage * (1.0 - VestShares[l]);
            }
            return damage;
        }
    }

    // ---- A thrown fragmentation grenade ----------------------------------------------------
    public struct RayHit
    {
        public bool Hit;
        public Vec3 Position;
        public Vec3 Normal;
    }

    public interface IRayWorld
    {
        // The first static surface between from and to.
        RayHit Ray(Vec3 from, Vec3 to);
    }

    public class GrenadeSim
    {
        public const double Fuse = 3.5;
        public const double ThrowSpeed = 18.0;
        public const double ThrowLift = 0.12;
        public const double Radius = 0.05;
        public const double Restitution = 0.35;
        public const double SurfaceKeep = 0.6;
        public const double RollDrag = 2.5;
        public const double MaxDamage = 150.0;
        public const double Inner = 1.2;
        public const double Outer = 7.0;

        public Vec3 Position;
        public Vec3 Velocity;
        public double FuseLeft = Fuse;
        public bool Resting;
        public double Gravity = 9.8;

        public static Vec3 ThrowVelocity(double yaw, double pitch, Vec3 carried) =>
            WowMath.Direction(yaw, Math.Min(pitch + ThrowLift, 1.4)) * ThrowSpeed + carried * 0.5;

        // {pitch, flight seconds, 1} for a throw landing at `to` (low arc, or the high lob), or all
        // zero when out of reach.
        public static Vec3 AimToLand(Vec3 from, Vec3 to, double gravity = 9.8, bool high = false)
        {
            double x = Math.Sqrt((to.X - from.X) * (to.X - from.X) + (to.Z - from.Z) * (to.Z - from.Z));
            double h = to.Y - from.Y;
            double v2 = ThrowSpeed * ThrowSpeed;
            double root = v2 * v2 - gravity * (gravity * x * x + 2.0 * h * v2);
            if (root < 0.0 || x < 0.5)
            {
                return new Vec3();
            }
            double angle = Math.Atan((v2 + (high ? Math.Sqrt(root) : -Math.Sqrt(root))) / (gravity * x));
            double pitch = angle - ThrowLift;
            if (pitch > 1.4 || pitch < -1.4)
            {
                return new Vec3();
            }
            return new Vec3(pitch, x / (ThrowSpeed * Math.Cos(angle)), 1.0);
        }

        public static List<Vec3> FlightPoints(Vec3 from, double yaw, double pitch, double seconds, int n, double gravity = 9.8)
        {
            Vec3 v = ThrowVelocity(yaw, pitch, new Vec3());
            var o = new List<Vec3>();
            for (int i = 0; i <= n; ++i)
            {
                double t = seconds * i / n;
                o.Add(from + v * t + new Vec3(0.0, -0.5 * gravity * t * t, 0.0));
            }
            return o;
        }

        public static double DamageAt(double distance)
        {
            if (distance >= Outer)
            {
                return 0.0;
            }
            double t = WowMath.Clamp((distance - Inner) / (Outer - Inner), 0.0, 1.0);
            return MaxDamage * Math.Pow(1.0 - t, 1.6);
        }

        // Advances; true when the fuse has run out (explode now).
        public bool Step(double dt, IRayWorld world)
        {
            FuseLeft -= dt;
            if (!Resting)
            {
                Velocity.Y -= Gravity * dt;
                Vec3 to = Position + Velocity * dt;
                RayHit h = world.Ray(Position, to + Velocity.Normalized() * Radius);
                if (!h.Hit)
                {
                    Position = to;
                }
                else
                {
                    Vec3 n = h.Normal;
                    double into = Velocity.Dot(n);
                    Vec3 along = Velocity - n * into;
                    Velocity = along * SurfaceKeep - n * (into * Restitution);
                    Position = h.Position + n * Radius;
                    // On the ground and slow: it rolls, then stops.
                    if (n.Y > 0.7 && Math.Abs(Velocity.Y) < 1.2)
                    {
                        Velocity.Y = 0.0;
                        if (Velocity.Length() < 0.4)
                        {
                            Resting = true;
                            Velocity = new Vec3();
                        }
                    }
                }
                if (!Resting && Velocity.Y == 0.0)
                {
                    Velocity = Velocity.MoveToward(new Vec3(), RollDrag * dt);
                    RayHit down = world.Ray(Position, Position + new Vec3(0.0, -(Radius + 0.1), 0.0));
                    if (!down.Hit)
                    {
                        // Rolled off an edge: falling again.
                        Velocity.Y = -0.01;
                    }
                    else if (Velocity.Length() < 0.2)
                    {
                        Resting = true;
                        Velocity = new Vec3();
                    }
                }
            }
            return FuseLeft <= 0.0;
        }
    }

    // ---- Smoke and stun grenades -----------------------------------------------------------
    public static class Throwables
    {
        public const int Frag = 0;
        public const int Smoke = 1;
        public const int Flash = 2;
        public const double SmokeTime = 25.0;    // seconds a cloud stands
        public const double SmokeRadius = 3.2;   // metres, once spread
        public const double SmokeSpread = 2.5;   // seconds to spread to it
        public const double SmokeHeight = 1.2;   // the cloud's middle over the ground
        public const double FlashRange = 20.0;
        public const double FlashMax = 4.5;      // seconds blinded at full strength

        // The cloud's radius `age` seconds after it went off (0 once it has cleared).
        public static double SmokeRadiusAt(double age)
        {
            if (age < 0.0 || age > SmokeTime)
            {
                return 0.0;
            }
            return SmokeRadius * WowMath.Clamp(age / SmokeSpread, 0.15, 1.0);
        }

        // Whether the cloud (on the ground at `at`, `age` seconds old) stands between a and b.
        public static bool SmokeBlocks(Vec3 at, double age, Vec3 a, Vec3 b)
        {
            double r = SmokeRadiusAt(age);
            if (r <= 0.0)
            {
                return false;
            }
            Vec3 c = at + new Vec3(0.0, SmokeHeight, 0.0);
            Vec3 ab = b - a;
            double len2 = ab.Dot(ab);
            double t = len2 > 0.0 ? WowMath.Clamp((c - a).Dot(ab) / len2, 0.0, 1.0) : 0.0;
            return (c - (a + ab * t)).Length() < r;
        }

        // How blinding a stun grenade at `at` is for eyes at `eye` looking along `forward`: 0 beyond
        // FlashRange, up to 1 close and looking at it; looking away still takes a quarter.
        public static double FlashStrength(Vec3 eye, Vec3 forward, Vec3 at)
        {
            Vec3 to = at - eye;
            double d = to.Length();
            if (d >= FlashRange)
            {
                return 0.0;
            }
            double facing = forward.Normalized().Dot(to * (1.0 / Math.Max(d, 0.001)));
            return Math.Pow(1.0 - d / FlashRange, 0.7) * WowMath.Lerp(0.25, 1.0, WowMath.Clamp((facing + 0.2) / 1.2, 0.0, 1.0));
        }
    }
}
