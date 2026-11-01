// Combat and movement in Unity: the same checks as the Unreal rules' unreal/RulesTests/combat_tests.cpp
// (itself the Godot test bed's tests/unit/test_weapon.gd and test_net.gd), the same numbers and the
// same check messages. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    public class CombatTests
    {
        const double Dt = 1.0 / 60.0;

        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        // C++ std::lround.
        static int LRound(double x) => (int)Math.Round(x, MidpointRounding.AwayFromZero);

        static Input In(uint buttons, uint seq = 1)
        {
            var f = new Input();
            f.Seq = seq;
            f.Buttons = buttons;
            return f;
        }

        static int Hold(WeaponSim w, uint buttons, double seconds, double speed = 0.0)
        {
            int shots = 0;
            int n = LRound(seconds / Dt);
            for (int i = 0; i < n; ++i)
            {
                shots += w.Step(In(buttons, (uint)i), Dt, speed, true, false, 4.6, 7).Shots.Count;
            }
            return shots;
        }

        static int StepLoadout(Loadout l, uint buttons, double seconds)
        {
            int shots = 0;
            int n = LRound(seconds / Dt);
            for (int i = 0; i < n; ++i)
            {
                shots += l.Step(In(buttons, (uint)i), Dt, 0.0, true, false, 4.6, 7).Shots.Count;
            }
            return shots;
        }

        // Flat ground at y = 0.
        sealed class Ground : IRayWorld
        {
            public RayHit Ray(Vec3 from, Vec3 to)
            {
                if (to.Y >= 0.0)
                {
                    return new RayHit();
                }
                double t = from.Y / Math.Max(from.Y - to.Y, 0.0001);
                return new RayHit { Hit = true, Position = from.Lerp(to, t), Normal = new Vec3(0.0, 1.0, 0.0) };
            }
        }

        static Loadout Kit2() => new Loadout(new[] { WeaponData.Rifle(), WeaponData.Pistol() });

        static Loadout Kit4() => new Loadout(new[] { WeaponData.Rifle(), WeaponData.Pistol(), WeaponData.Marksman(), WeaponData.Shotgun() });

        // ---- test_net.gd ----------------------------------------------------------------------

        [Test]
        public void InputSanitize()
        {
            var f = new Input();
            f.Seq = 7;
            f.Move = new Vec2(1000.0, -1000.0);
            f.Yaw = 50.0;
            f.Pitch = 9.0;
            f.Buttons = 0xFFFFFFu;
            Check(f.Sanitize(), "a finite frame is accepted");
            Near(f.Move.Length(), 1.0, "move clamped to unit length");
            Check(f.Yaw >= -WowMath.Pi && f.Yaw <= WowMath.Pi, "yaw wrapped");
            Near(f.Pitch, Input.PitchLimit, "pitch clamped");
            Check(f.Buttons == Input.AllButtons, "unknown button bits dropped");
            var bad = new Input();
            bad.Move.X = double.NaN;
            Check(!bad.Sanitize(), "NaN rejected");
            var inf = new Input();
            inf.ViewTick = double.PositiveInfinity;
            Check(!inf.Sanitize(), "infinite view tick rejected");
        }

        [Test]
        public void WishSpeedsFollowBalance()
        {
            var b = new Balance();
            Input Frame(Vec2 move, uint buttons)
            {
                var f = new Input();
                f.Move = move;
                f.Buttons = buttons;
                return f;
            }
            var fwd = new Vec2(0, -1);
            Near(Movement.WishSpeed(Frame(fwd, 0), b), b.RunSpeed, "run");
            Near(Movement.WishSpeed(Frame(fwd, Input.Sprint), b), b.SprintSpeed, "sprint forward");
            Near(Movement.WishSpeed(Frame(new Vec2(1, 0), Input.Sprint), b), b.RunSpeed, "no sprint sideways");
            Near(Movement.WishSpeed(Frame(fwd, Input.Crouch | Input.Sprint), b), b.CrouchSpeed, "crouch wins");
            Near(Movement.WishSpeed(Frame(fwd, Input.Walk), b), b.WalkSpeed, "walk");
            Near(Movement.WishSpeed(Frame(fwd, Input.Sprint | Input.Fire), b), b.RunSpeed, "firing stops sprint");
            Near(Movement.WishSpeed(Frame(fwd, Input.Aim), b, 0.7), b.RunSpeed * 0.7, "aiming slows");
        }

        [Test]
        public void VelocityConvergesAndJumps()
        {
            var b = new Balance();
            var f = new Input();
            f.Move = new Vec2(0, -1);
            var v = new Vec3();
            for (int i = 0; i < 120; ++i)
            {
                v = Movement.StepVelocity(v, f, true, Dt, b, 9.8);
            }
            Near(Math.Sqrt(v.X * v.X + v.Z * v.Z), b.RunSpeed, "reaches run speed in 2 s", 0.01);
            Check(v.Z < 0.0, "yaw 0 forward is -Z");
            Vec3 j = Movement.StepVelocity(v, In(Input.Jump), true, Dt, b, 9.8);
            Near(j.Y, b.JumpVelocity, "jump from the floor");
            Vec3 air = Movement.StepVelocity(new Vec3(0, 1, 0), In(Input.Jump), false, 0.5, b, 9.8);
            Near(air.Y, 1.0 - 4.9, "no jump in the air, gravity applies");
        }

        [Test]
        public void MovementIsDeterministic()
        {
            var b = new Balance();
            var a = new Vec3();
            var c = new Vec3();
            for (int i = 0; i < 300; ++i)
            {
                var f = new Input();
                f.Move = new Vec2(Math.Sin(i * 0.1), -Math.Cos(i * 0.07));
                f.Sanitize();
                f.Buttons = i % 50 < 25 ? Input.Sprint : 0;
                f.Yaw = i * 0.01;
                a = Movement.StepVelocity(a, f, i % 90 != 0, Dt, b, 9.8);
                c = Movement.StepVelocity(c, f, i % 90 != 0, Dt, b, 9.8);
            }
            Check(a.X == c.X && a.Y == c.Y && a.Z == c.Z, "same inputs give identical velocity");
        }

        [Test]
        public void LeanAndObstacles()
        {
            double lean = 0.0;
            for (int i = 0; i < 30; ++i)
            {
                lean = Movement.LeanToward(lean, In(Input.LeanRight), Dt, true);
            }
            Near(lean, 1.0, "lean comes in");
            Near(Movement.LeanToward(1.0, In(Input.LeanRight), Dt, false), 1.0 - Movement.LeanRate * Dt, "not allowed: it goes back out");
            Near(Movement.LeanOffsetFor(0.0, 1.0).X, Movement.LeanOffset, "leaning right moves the eye right");
            Check(Movement.ObstacleMove(0.3) == 0 && Movement.ObstacleMove(1.0) == 1 && Movement.ObstacleMove(1.8) == 2 && Movement.ObstacleMove(2.5) == 0,
                "low steps walk, waist-high vault, shoulder-high climb, higher stops");
            Vec3 s = Movement.SlideVelocity(new Vec3(5, 0, 0), true, 1.0, 9.8);
            Near(s.X, 5.0 * Math.Exp(-Movement.SlideFriction), "a slide bleeds speed");
        }

        // ---- test_weapon.gd -------------------------------------------------------------------

        [Test]
        public void RifleFireRate()
        {
            WeaponData r = WeaponData.Rifle();
            Near(r.FireInterval(), 0.08, "750 rpm is one shot per 80 ms");
            var w = new WeaponSim(r);
            int shots = Hold(w, Input.Fire, 1.0);
            Check(shots >= 12 && shots <= 13, $"about 12.5 shots in one second at 750 rpm ({shots})");
            Check(w.Ammo == 30 - shots, "each shot uses a round");
        }

        [Test]
        public void TappingCannotBeatTheFireRate()
        {
            foreach (int every in new[] { 1, 2, 3, 5 })
            {
                var w = new WeaponSim(WeaponData.Rifle());
                int shots = 0;
                for (int i = 0; i < 120; ++i)
                {
                    bool held = (i / every) % 2 == 0;
                    shots += w.Step(In(held ? Input.Fire : 0, (uint)i), Dt, 0.0, true, false, 4.6, 7).Shots.Count;
                }
                Check(shots <= 26, $"tapping every {every} tick(s) fires at most 750 rpm");
            }
        }

        [Test]
        public void MagazineEmptiesThenReloads()
        {
            WeaponData r = WeaponData.Rifle();
            var w = new WeaponSim(r);
            Check(Hold(w, Input.Fire, 3.0) == 30, "a full magazine and no more");
            Check(w.IsReloading, "holding the trigger on empty starts a reload");
            Hold(w, 0, r.ReloadEmptyTime + 0.1);
            Check(w.Ammo == 30, "magazine refilled");
            Check(w.Reserve == r.Reserve - 30, "reserve paid for it");
        }

        [Test]
        public void CannotFireWhileReloadingOrSprinting()
        {
            var w = new WeaponSim(WeaponData.Rifle());
            Hold(w, Input.Fire, 0.2);
            w.Step(In(Input.Reload), Dt, 0.0, true, false, 4.6, 1);
            Check(w.IsReloading, "R starts a reload with a partly used magazine");
            Check(Hold(w, Input.Fire, 0.5) == 0, "no shots during the reload");
            var s = new WeaponSim(WeaponData.Rifle());
            int shots = 0;
            for (int i = 0; i < 30; ++i)
            {
                shots += s.Step(In(Input.Fire), Dt, 7.0, true, true, 4.6, 1).Shots.Count;
            }
            Check(shots == 0, "no shots while sprinting");
        }

        [Test]
        public void DryFire()
        {
            var w = new WeaponSim(WeaponData.Rifle());
            w.Ammo = 0;
            w.Reserve = 0;
            WeaponStepResult r = w.Step(In(Input.Fire), Dt, 0.0, true, false, 4.6, 1);
            Check(r.Dry && r.Shots.Count == 0, "click, no shot");
        }

        [Test]
        public void AdsTightensSpread()
        {
            WeaponData r = WeaponData.Rifle();
            var w = new WeaponSim(r);
            double hip = w.Spread(0.0, true, false, 4.6);
            Hold(w, Input.Aim, r.AdsTime * 0.5);
            Check(w.Ads > 0.3 && w.Ads < 0.7, "half way after half the ADS time");
            Hold(w, Input.Aim, r.AdsTime);
            Near(w.Ads, 1.0, "fully aimed");
            double aimed = w.Spread(0.0, true, false, 4.6);
            Check(aimed < hip * 0.2, "aiming down sights is far more accurate");
            Check(w.Spread(4.6, true, false, 4.6) > aimed, "moving adds spread");
            Check(w.Spread(0.0, false, false, 4.6) > aimed, "jumping adds spread");
            var still = new WeaponSim(r);
            Check(still.Spread(0.0, true, true, 4.6) < still.Spread(0.0, true, false, 4.6), "crouching reduces spread");
        }

        [Test]
        public void RecoilHasAPattern()
        {
            WeaponData rifle = WeaponData.Rifle();
            WeaponData pistol = WeaponData.Pistol();
            for (int b = 1; b <= WeaponSim.PatternStraight; ++b)
            {
                Check(WeaponSim.PatternSide(rifle, b) == 0.0, "the first shots go straight up");
            }
            double lo = 0.0;
            double hi = 0.0;
            for (int b = 1; b < 30; ++b)
            {
                lo = Math.Min(lo, WeaponSim.PatternSide(rifle, b));
                hi = Math.Max(hi, WeaponSim.PatternSide(rifle, b));
            }
            Check(Math.Max(Math.Abs(lo), Math.Abs(hi)) > 0.6, "then it swings aside");
            Check(lo < -0.1 && hi > 0.1, "and back past the middle (a swing, not a drift)");
            bool differs = false;
            for (int b = 4; b < 20; ++b)
            {
                differs = differs || Math.Abs(WeaponSim.PatternSide(rifle, b) - WeaponSim.PatternSide(pistol, b)) > 0.05;
            }
            Check(differs, "each weapon has its own");
            var ends = new double[2];
            for (int run = 0; run < 2; ++run)
            {
                var w = new WeaponSim(rifle);
                for (int i = 0; i < 90; ++i)
                {
                    w.Step(In(Input.Fire, (uint)(run * 1000 + i)), Dt, 0.0, true, false, 4.0, (ulong)(run * 7919 + i));
                }
                ends[run] = w.Recoil.Y;
            }
            Check(Math.Abs(ends[0] - ends[1]) < rifle.RecoilSide * 12.0 * WeaponSim.PatternJitter, "two bursts land close together");
        }

        [Test]
        public void RecoilClimbsAndSettles()
        {
            var w = new WeaponSim(WeaponData.Rifle());
            Hold(w, Input.Fire, 0.5);
            Check(w.Recoil.X > 2.0, "sustained fire climbs");
            Check(w.Recoil.X <= WeaponSim.MaxRecoilUp, "climb is capped");
            Hold(w, 0, 1.0);
            Check(w.Recoil.Length() < 0.1, "released trigger settles back");
        }

        [Test]
        public void FirstAimedShotFollowsTheCrosshair()
        {
            WeaponData r = WeaponData.Rifle();
            var w = new WeaponSim(r);
            Hold(w, Input.Aim, r.AdsTime + 0.05);
            WeaponStepResult res = w.Step(In(Input.Fire | Input.Aim), Dt, 0.0, true, false, 4.6, 99);
            Check(res.Shots.Count == 1, "one shot");
            ShotDir s = res.Shots[0];
            Check(Math.Sqrt(s.Yaw * s.Yaw + s.Pitch * s.Pitch) <= WowMath.Radians(r.SpreadAds) + 1e-9, "inside the ADS cone");
        }

        [Test]
        public void ShotsAreDeterministic()
        {
            var a = new WeaponSim(WeaponData.Rifle());
            var c = new WeaponSim(WeaponData.Rifle());
            var sa = new List<ShotDir>();
            var sc = new List<ShotDir>();
            for (int i = 0; i < 40; ++i)
            {
                sa.AddRange(a.Step(In(Input.Fire, (uint)i), Dt, 3.0, true, false, 4.6, 1234UL + (ulong)i).Shots);
                sc.AddRange(c.Step(In(Input.Fire, (uint)i), Dt, 3.0, true, false, 4.6, 1234UL + (ulong)i).Shots);
            }
            bool same = sa.Count > 0 && sa.Count == sc.Count;
            for (int i = 0; same && i < sa.Count; ++i)
            {
                same = sa[i].Yaw == sc[i].Yaw && sa[i].Pitch == sc[i].Pitch;
            }
            Check(same, "same inputs and seeds give the same bullets");
            Check(a.Ammo == c.Ammo && a.Recoil.X == c.Recoil.X && a.Recoil.Y == c.Recoil.Y && a.Bloom == c.Bloom, "same state afterwards");
            // A known value, so a change of generator or seeding (which would split server and client) shows.
            var r = new WowRandom(42);
            ulong first = r.Next();
            Check(first == 0xBDD732262FEB6E95UL, "SplitMix64(42) first value is fixed across machines");
        }

        [Test]
        public void DamageFalloffAndHeadshots()
        {
            WeaponData r = WeaponData.Rifle();
            Near(r.DamageAt(10.0, false), 25.0, "full damage close");
            Near(r.DamageAt(10.0, true), 50.0, "headshot x2");
            Near(r.DamageAt(200.0, false), 25.0 * 0.7, "far shots keep 70%");
            Check(r.DamageAt(50.0, false) < 25.0 && r.DamageAt(50.0, false) > 17.5, "linear in between");
            double hp = 80.0 + 4.0 * 5.0;
            Check(Math.Ceiling(hp / r.DamageAt(10.0, false)) == 4.0, "four body shots kill up close");
            Check(Math.Ceiling(hp / r.DamageAt(10.0, true)) == 2.0, "two headshots kill up close");
        }

        [Test]
        public void Hitboxes()
        {
            var feet = new Vec3(0, 0, -10);
            var o = new Vec3(0, 1.62, 0);
            var ahead = new Vec3(0, 0, -1);
            Hit head = Hitscan.HitPlayer(o, ahead, feet, false, 100.0);
            Check(head.Struck && head.Head, "eye-level shot hits the head");
            Near(head.Dist, 10.0 - Hitscan.HeadRadius, "at the right distance", 0.01);
            Hit body = Hitscan.HitPlayer(new Vec3(0, 1.0, 0), ahead, feet, false, 100.0);
            Check(body.Struck && !body.Head, "chest shot hits the body");
            Check(!Hitscan.HitPlayer(new Vec3(0.6, 1.0, 0), ahead, feet, false, 100.0).Struck, "shot past the side misses");
            Check(!Hitscan.HitPlayer(o, ahead, feet, true, 100.0).Struck, "crouched target ducks under an eye-level shot");
            Check(!Hitscan.HitPlayer(o, ahead, feet, false, 5.0).Struck, "out of range misses");
            var left = new Vec3(-1, 0, 0);
            Hit atHead = Hitscan.HitPose(feet + new Vec3(3, Hitscan.HeadCrouch, -Hitscan.HeadCrouchAhead), left, feet, Movement.Crouch, 0.0, 0.0, 100.0);
            Check(atHead.Struck && atHead.Head, "crouched: a shot at the head drawn is a head shot");
            Check(!Hitscan.HitPose(feet + new Vec3(3, 1.25, 0), left, feet, Movement.Crouch, 0.0, 0.0, 100.0).Struck, "crouched: nothing at 1.25 m");
            Hit turned = Hitscan.HitPose(feet + new Vec3(-Hitscan.HeadCrouchAhead, Hitscan.HeadCrouch, 3), ahead, feet, Movement.Crouch, WowMath.Pi * 0.5, 0.0, 100.0);
            Check(turned.Struck && turned.Head, "crouched and facing -X: the head is ahead that way");
            Hit slideHead = Hitscan.HitPose(feet + new Vec3(3, Hitscan.SlideHead.Y, Hitscan.SlideHead.Z), left, feet, Movement.Slide, 0.0, 0.0, 100.0);
            Check(slideHead.Struck && slideHead.Head, "sliding: the head is low and behind");
            Hit slideFeet = Hitscan.HitPose(feet + new Vec3(3, 0.15, -0.6), left, feet, Movement.Slide, 0.0, 0.0, 100.0);
            Check(slideFeet.Struck && !slideFeet.Head, "sliding: the legs ahead are the body");
            Hit proneHead = Hitscan.HitPose(feet + new Vec3(3, Hitscan.ProneHead.Y, Hitscan.ProneHead.Z), left, feet, Movement.Prone, 0.0, 0.0, 100.0);
            Check(proneHead.Struck && proneHead.Head, "prone: the head lies ahead");
            Vec3 d = WowMath.Direction(0.0, 0.0);
            Check(Math.Abs(d.X) < 1e-12 && Math.Abs(d.Y) < 1e-12 && Math.Abs(d.Z + 1.0) < 1e-12, "yaw 0 looks along -Z");
        }

        [Test]
        public void PoseHistoryInterpolates()
        {
            var h = new PoseHistory();
            Check(!h.Sample(0.0, out Pose o), "empty: nothing");
            for (int t = 0; t < 10; ++t)
            {
                h.Record(100 + t, new Pose { Feet = new Vec3(t, 0, 0) });
            }
            h.Sample(104.5, out o);
            Near(o.Feet.X, 4.5, "half way between ticks");
            h.Sample(50.0, out o);
            Near(o.Feet.X, 0.0, "clamped to the oldest");
            for (int t = 0; t < 100; ++t)
            {
                h.Record(200 + t, new Pose());
            }
            Check(h.OldestTick == 300 - PoseHistory.MaxTicks, "keeps one second");
        }

        [Test]
        public void PistolIsSemiAutomatic()
        {
            var w = new WeaponSim(WeaponData.Pistol());
            Check(Hold(w, Input.Fire, 1.0) == 1, "holding the trigger fires one round");
            Hold(w, 0, 0.1);
            Check(Hold(w, Input.Fire, 0.1) == 1, "a new press fires again");
            int shots = 0;
            for (int i = 0; i < 20; ++i)
            {
                shots += Hold(w, Input.Fire, 0.05);
                Hold(w, 0, 0.1);
            }
            Check(shots == 13, "fast presses empty the magazine (15) and no more");
        }

        [Test]
        public void MarksmanRifle()
        {
            WeaponData d = WeaponData.Marksman();
            Check(!d.Automatic && d.Scope && d.Magazine == 10, "semi-automatic, scoped, 10 rounds");
            Check(d.DamageAt(80.0, false) * 2.0 >= 100.0 && d.DamageAt(140.0, true) >= 100.0, "two body shots at 80 m or one head shot at 140 m kill");
        }

        [Test]
        public void Shotgun()
        {
            var w = new WeaponSim(WeaponData.Shotgun());
            WeaponStepResult o = w.Step(In(Input.Fire | Input.Aim, 1), Dt, 0.0, true, false, 4.6, 7);
            Check(o.Fired == 1 && o.Shots.Count == 8, "one press, eight pellets");
            double widest = 0.0;
            foreach (ShotDir s in o.Shots)
            {
                widest = Math.Max(widest, Math.Sqrt(s.Yaw * s.Yaw + s.Pitch * s.Pitch) * 180.0 / WowMath.Pi);
            }
            Check(widest > 1.0 && widest < 3.2 + 1.5, "pellets spread round the aim");
            Check(Hold(w, Input.Fire, 0.5) == 0, "holding the trigger does not fire again");
            Check(Hold(w, 0, 0.3) + Hold(w, Input.Fire, 0.05) == 8, "a new press after the pump fires again");
            WeaponData sd = WeaponData.Shotgun();
            Check(sd.DamageAt(5.0, false) * 8 >= 100.0 && sd.DamageAt(30.0, false) * 8 < 40.0, "deadly up close, weak far off");
            Check(w.Ammo == 4, "two shots fired, four in the tube");
            Hold(w, Input.Reload, Dt);
            Hold(w, 0, 0.85 + 0.5 + 0.05);
            Check(w.Ammo == 6, "a shell per half second after the first");
            w.Ammo = 2;
            w.ReloadLeft = 0.0;
            Hold(w, Input.Reload, Dt);
            Hold(w, 0, 0.9);
            Check(w.IsReloading && w.Ammo == 3, "loading shells one at a time");
            Check(w.Step(In(Input.Fire, 900), Dt, 0.0, true, false, 4.6, 7).Fired == 1 && !w.IsReloading, "the trigger stops the loading and fires");
        }

        [Test]
        public void ArmourAbsorbs()
        {
            var a = new Armour();
            a.Vest = 100.0;
            a.Helmet = 30.0;
            Near(a.Absorb(40.0, false, true), 40.0 * 0.65, "a vest takes 35% off a body hit");
            Near(a.Vest, 100.0 - Armour.VestWear, "and wears");
            Near(a.Absorb(40.0, true, true), 40.0 * 0.7, "a helmet takes 30% off a head shot");
            Near(a.Absorb(40.0, true, true), 40.0 * 0.7, "the helmet's last 5 still stops a share");
            Near(a.Helmet, 0.0, "worn out");
            Near(a.Absorb(40.0, true, true), 40.0, "no helmet: full damage");
            Near(a.Absorb(10.0, false, false), 10.0, "the zone ignores armour");
        }

        // ---- Loadout --------------------------------------------------------------------------

        [Test]
        public void SwitchingWeapons()
        {
            Loadout l = Kit2();
            Check(StepLoadout(l, Input.Fire, 0.5) >= 6, "the rifle fires at the start");
            int rifleAmmo = l.Weapons[0].Ammo;
            StepLoadout(l, Input.Reload, 0.1);
            Check(l.Weapons[0].IsReloading, "rifle reload starts");
            LoadoutStepResult o = l.Step(In(Input.Secondary | Input.Fire), Dt, 0.0, true, false, 4.6, 7);
            Check(o.Switched && l.Slot == 1 && l.IsEquipping, "the switch puts the pistol in the hands");
            Check(!l.Weapons[0].IsReloading && l.Weapons[0].Ammo == rifleAmmo, "the rifle's reload is abandoned, its ammo kept");
            Check(StepLoadout(l, Input.Secondary | Input.Fire | Input.Aim, WeaponData.Pistol().EquipTime - 0.05) == 0, "no shot while drawing");
            Check(l.Current.Ads == 0.0, "no aiming while drawing");
            Check(StepLoadout(l, Input.Secondary | Input.Fire, 0.2) == 0, "a trigger held through the draw does not fire");
            StepLoadout(l, Input.Secondary, 0.05);
            Check(StepLoadout(l, Input.Secondary | Input.Fire, 0.1) == 1, "the drawn pistol fires on a new press");
            Check(l.Weapons[1].Ammo == 14 && l.Weapons[0].Ammo == rifleAmmo, "each weapon keeps its own ammo");
            StepLoadout(l, 0, WeaponData.Rifle().EquipTime + 0.05);
            Check(l.Slot == 0 && !l.IsEquipping, "releasing the switch goes back to the rifle");
        }

        [Test]
        public void GrenadeThrows()
        {
            Loadout l = Kit2();
            int shots = 0;
            for (uint i = 0; i < 60; ++i)
            {
                shots += l.Step(In(Input.Grenade | Input.Fire, i), Dt, 0.0, true, false, 4.6, 7).Shots.Count;
            }
            Check(l.Cook > 0.9 && shots == 0, "holding the button cooks the grenade and the rifle does not fire");
            double cooked = l.Step(In(0, 61), Dt, 0.0, true, false, 4.6, 7).Throw;
            Check(cooked > 0.95 && cooked < 1.1 && l.GrenadeCount == 1, "letting go throws it, one left");
            Check(l.Step(In(Input.Fire, 62), Dt, 0.0, true, false, 4.6, 7).Shots.Count == 0, "the arm is still coming back: no shot");
            for (uint i = 0; i < 30; ++i)
            {
                l.Step(In(0, 63 + i), Dt, 0.0, true, false, 4.6, 7);
            }
            Check(l.Step(In(Input.Fire, 100), Dt, 0.0, true, false, 4.6, 7).Shots.Count == 1, "then the rifle fires again");
            double gone = -1.0;
            int fuseTicks = (int)(GrenadeSim.Fuse / Dt) + 5;
            for (int i = 0; i < fuseTicks; ++i)
            {
                LoadoutStepResult o = l.Step(In(Input.Grenade, 200u + (uint)i), Dt, 0.0, true, false, 4.6, 7);
                if (o.Throw >= 0.0)
                {
                    gone = o.Throw;
                }
            }
            Near(gone, GrenadeSim.Fuse, "held for the whole fuse it leaves with no fuse left");
            Check(l.GrenadeCount == 0, "none left");
            for (uint i = 0; i < 10; ++i)
            {
                l.Step(In(0, 400 + i), Dt, 0.0, true, false, 4.6, 7);
            }
            bool none = true;
            for (uint i = 0; i < 30; ++i)
            {
                none = none && l.Step(In(i < 20 ? Input.Grenade : 0, 500 + i), Dt, 0.0, true, false, 4.6, 7).Throw < 0.0;
            }
            Check(none, "no grenades left, nothing is thrown");
            l.Refill();
            Check(l.GrenadeCount == Loadout.Grenades, "respawn gives the grenades back");
        }

        [Test]
        public void GrenadeFlightAndBlast()
        {
            var g = new Ground();
            var s = new GrenadeSim();
            s.Position = new Vec3(0, 1.6, 0);
            s.Velocity = GrenadeSim.ThrowVelocity(0.0, 0.3, new Vec3());
            double peak = 0.0;
            double landedAt = 0.0;
            double t = 0.0;
            bool exploded = false;
            while (!exploded && t < 10.0)
            {
                exploded = s.Step(Dt, g);
                t += Dt;
                peak = Math.Max(peak, s.Position.Y);
                if (landedAt == 0.0 && s.Position.Y < 0.06)
                {
                    landedAt = -s.Position.Z;
                }
            }
            Check(exploded && Math.Abs(t - GrenadeSim.Fuse) < Dt * 1.5, "it explodes when the fuse runs out");
            Check(peak > 2.8 && peak < 4.5, "thrown a little upwards it lobs");
            Check(landedAt > 15.0 && landedAt < 30.0, "it first lands 15-30 m away");
            Check(s.Resting && s.Position.Y > 0.0 && s.Position.Y < 0.1, "it comes to rest on the ground");
            Check(-s.Position.Z > landedAt && -s.Position.Z < landedAt + 8.0, "it bounces and rolls on a little");
            Check(GrenadeSim.DamageAt(0.5) >= 100.0, "close to it is lethal");
            Check(GrenadeSim.DamageAt(4.0) > 10.0 && GrenadeSim.DamageAt(4.0) < 60.0, "at 4 m it wounds");
            Check(GrenadeSim.DamageAt(7.5) == 0.0, "beyond 7 m nothing");
        }

        [Test]
        public void GrenadeAimLandsOnTarget()
        {
            var g = new Ground();
            foreach (double dist in new[] { 8.0, 15.0, 24.0 })
            {
                var from = new Vec3(0, 1.55, 0);
                Vec3 aim = GrenadeSim.AimToLand(from, new Vec3(0, 0, -dist));
                var s = new GrenadeSim();
                s.Position = from;
                s.Velocity = GrenadeSim.ThrowVelocity(0.0, aim.X, new Vec3());
                double t = 0.0;
                while (s.Position.Y > GrenadeSim.Radius + 0.01 && t < 5.0)
                {
                    s.Step(Dt, g);
                    t += Dt;
                }
                Check(Math.Abs(-s.Position.Z - dist) < 1.0 && Math.Abs(t - aim.Y) < 0.1, $"aimed at {dist:F6} m it lands there");
            }
            Vec3 lob = GrenadeSim.AimToLand(new Vec3(0, 1.55, 0), new Vec3(0, 0, -16), 9.8, true);
            List<Vec3> pts = GrenadeSim.FlightPoints(new Vec3(0, 1.55, 0), 0.0, lob.X, lob.Y, 20);
            double top = 0.0;
            foreach (Vec3 p in pts)
            {
                top = Math.Max(top, p.Y);
            }
            Vec3 last = pts[pts.Count - 1];
            Check(top > 6.0 && Math.Abs(-last.Z - 16.0) < 0.3 && Math.Abs(last.Y) < 0.3, "the high arc lobs over cover and comes down on target");
            Vec3 far = GrenadeSim.AimToLand(new Vec3(), new Vec3(0, 0, -80));
            Check(far.X == 0.0 && far.Y == 0.0 && far.Z == 0.0, "out of reach: no aim");
        }

        [Test]
        public void ChoosingThePrimary()
        {
            var l = new Loadout(new[] { WeaponData.Rifle(), WeaponData.Pistol(), WeaponData.Marksman() });
            l.ChoosePrimary(1);
            Check(l.NextPrimary == -1, "the pistol cannot be the primary");
            l.ChoosePrimary(2);
            Check(l.Primary == 0 && l.Current.Data.Id == "rifle", "the rifle stays until the next life");
            l.Refill();
            Check(l.Primary == 2 && l.Current.Data.Id == "dmr" && l.HeldIndex() == 2, "after a respawn the marksman rifle is in the hands");
            l.Step(In(Input.Secondary), Dt, 0.0, true, false, 4.6, 7);
            Check(l.HeldIndex() == 1 && l.Current.Data.Id == "pistol", "the pistol is still the second slot");
        }

        [Test]
        public void PickingUpAWeapon()
        {
            Loadout l = Kit4();
            l.Weapons[0].Ammo = 12;
            Dropped d = l.Take(3, 4, 9);
            Check(string.IsNullOrEmpty(d.Kind) || d.Index == -1, "a free second slot: nothing dropped");
            Check(l.Primary == 0 && l.Primary2 == 3 && l.Slot == 2 && l.HeldIndex() == 3 && l.Current.Ammo == 4 && l.Current.Reserve == 9,
                "the shotgun is in the hands as the second long gun, the rifle kept");
            Check(l.IsEquipping, "it has to be brought up first");
            d = l.Take(2, 10, 20);
            Check(d.Index == 3 && d.Ammo == 4 && d.Reserve == 9 && l.Primary2 == 2 && l.Primary == 0, "both full: the one in the hands is swapped");
            l.Slot = 1;
            d = l.Take(3, 2, 2);
            Check(d.Index == 0 && d.Ammo == 12 && d.Reserve == 120 && l.Primary == 3 && l.Slot == 0, "with the pistol in the hands: the first long gun is swapped");
            l.Refill();
            Check(l.Primary == 0 && l.Primary2 == -1 && l.Current.Data.Id == "rifle", "after a respawn the chosen kit is back");
        }

        [Test]
        public void TwoLongGuns()
        {
            Loadout l = Kit4();
            for (uint i = 0; i < 5; ++i)
            {
                l.Step(In(Input.Weapon2, i), Dt, 0.0, true, false, 5.0, i);
            }
            Check(l.Slot == 0, "no second gun: asking for it keeps the first");
            l.Take(3, 6, 18);
            for (uint i = 0; i < 5; ++i)
            {
                l.Step(In(0, i), Dt, 0.0, true, false, 5.0, i);
            }
            Check(l.Slot == 2, "picked up: it stays in the hands while the request catches up");
            l.Slot = 0;
            l.AskedLast = 0;
            for (uint i = 0; i < 5; ++i)
            {
                l.Step(In(Input.Weapon2, i), Dt, 0.0, true, false, 5.0, i);
            }
            Check(l.Slot == 2 && l.HeldIndex() == 3, "WEAPON2: the second long gun in the hands");
            l.Step(In(Input.Secondary | Input.Weapon2, 9), Dt, 0.0, true, false, 5.0, 9);
            Check(l.HeldIndex() == 1, "SECONDARY wins: the pistol");
            l.Weapons[3].Ammo = 0;
            l.Weapons[3].Reserve = 0;
            for (uint i = 0; i < 60; ++i)
            {
                l.Step(In(Input.Weapon2, i), Dt, 0.0, true, false, 5.0, i);
            }
            Check(l.Slot == 0, "an emptied second gun: the first long gun instead");
        }

        [Test]
        public void EmptyLongGunStaysAway()
        {
            Loadout l = Kit2();
            l.StripPrimary();
            for (uint i = 0; i < 60; ++i)
            {
                l.Step(In(0, i), Dt, 0.0, true, false, 5.0, i);
            }
            Check(l.Slot == 1, "the pistol stays in the hands");
            l.Take(0, 30, 60);
            for (uint i = 0; i < 120; ++i)
            {
                l.Step(In(0, i), Dt, 0.0, true, false, 5.0, i);
            }
            Check(l.Slot == 0 && !l.PrimaryEmpty, "a picked-up gun comes to the hands");
        }

        [Test]
        public void SmokeAndStunGrenades()
        {
            Loadout l = Kit2();
            LoadoutStepResult o = null;
            for (uint i = 0; i < 20; ++i)
            {
                o = l.Step(In(Input.Grenade | Input.Smoke, i), Dt, 0.0, true, false, 4.6, 7);
            }
            o = l.Step(In(Input.Smoke, 21), Dt, 0.0, true, false, 4.6, 7);
            Check(o.Throw >= 0.0 && o.ThrowSmoke && l.SmokeCount == 0 && l.GrenadeCount == Loadout.Grenades, "with smoke chosen the throw is a smoke");
            for (uint i = 0; i < 30; ++i)
            {
                l.Step(In(0, 22 + i), Dt, 0.0, true, false, 4.6, 7);
            }
            l.Step(In(Input.Grenade | Input.Smoke, 60), Dt, 0.0, true, false, 4.6, 7);
            Check(l.Cook == 0.0, "no smoke left: none is pulled");
            l.Step(In(0, 61), Dt, 0.0, true, false, 4.6, 7);
            for (uint i = 0; i < 20; ++i)
            {
                o = l.Step(In(Input.Grenade | Input.Flash, 70 + i), Dt, 0.0, true, false, 4.6, 7);
            }
            o = l.Step(In(0, 95), Dt, 0.0, true, false, 4.6, 7);
            Check(o.Throw >= 0.0 && o.ThrowFlash && !o.ThrowSmoke && l.FlashCount == 0 && l.GrenadeCount == Loadout.Grenades, "a stun grenade from its own count");
            l.Refill();
            Check(l.SmokeCount == Loadout.Smokes && l.FlashCount == Loadout.Flashes, "respawn gives them back");
        }

        [Test]
        public void Healing()
        {
            Loadout l = Kit2();
            Check(l.Bandages == Loadout.StartBandages && l.Kits == 0, "a respawn gives two bandages");
            l.HpNow = 40.0;
            l.Step(In(Input.Heal), 0.1, 0.0, true, false, 5.0, 1);
            Check(l.HealKind == "bandage" && l.IsBusy, "HEAL hurt, no kit: a bandage; the weapon waits");
            Check(l.Step(In(Input.Fire), 0.1, 0.0, true, false, 5.0, 2).Fired == 0, "no shot while bandaging");
            double healed = -1.0;
            for (uint i = 0; i < 40; ++i)
            {
                l.Step(In(0), 0.1, 0.0, true, false, 5.0, 3 + i);
                if (l.HealedTo >= 0.0)
                {
                    healed = l.HealedTo;
                }
            }
            Near(healed, 55.0, "4 s later: 40 -> 55");
            Check(l.Bandages == Loadout.StartBandages - 1, "one bandage used");
            l.Kits = 1;
            l.HpNow = 30.0;
            l.Step(In(Input.Heal), 0.1, 0.0, true, false, 5.0, 50);
            Check(l.HealKind == "kit", "badly hurt with a kit: the kit");
            l.Step(In(0), 0.1, 0.0, true, true, 5.0, 51);
            Check(l.HealLeft == 0.0 && l.Kits == 1, "sprinting stops it, the kit kept");
            l.Step(In(Input.Heal), 0.1, 0.0, true, false, 5.0, 52);
            for (uint i = 0; i < 70; ++i)
            {
                l.Step(In(0), 0.1, 0.0, true, false, 5.0, 60 + i);
                if (l.HealedTo >= 0.0)
                {
                    healed = l.HealedTo;
                }
            }
            Near(healed, Loadout.HealCap, "the kit: up to 75");
            Check(l.Kits == 0, "kit used");
            l.HpNow = 80.0;
            l.Step(In(Input.Heal), 0.1, 0.0, true, false, 5.0, 200);
            Check(l.HealLeft == 0.0, "above 75: nothing to heal");
        }

        [Test]
        public void DroppingFromTheBackpack()
        {
            Loadout l = Kit4();
            l.Take(3, 6, 18);
            Dropped got = l.Drop("gun2");
            Check(got.Index == 3 && got.Ammo == 6 && got.Reserve == 18 && l.Primary2 == -1 && l.Slot == 0 && l.EquipLeft > 0.0, "the second gun leaves; the first comes up");
            Check(string.IsNullOrEmpty(l.Drop("gun2").Kind), "no second gun: nothing to leave");
            int a = l.Weapons[0].Ammo;
            int r = l.Weapons[0].Reserve;
            got = l.Drop("gun1");
            Check(got.Index == 0 && got.Ammo == a && got.Reserve == r && l.PrimaryEmpty && l.Slot == 1, "the first gun leaves; the pistol comes out");
            Check(string.IsNullOrEmpty(l.Drop("gun1").Kind), "an empty first slot: nothing to leave");
            l.Bandages = 5;
            l.Kits = 1;
            got = l.Drop("bandage");
            Check(got.Kind == "bandage" && got.Count == 3 && l.Bandages == 2, "a roll of three");
            got = l.Drop("bandage");
            Check(got.Count == 2 && l.Bandages == 0, "then the last two");
            Check(string.IsNullOrEmpty(l.Drop("bandage").Kind), "none left");
            l.HealLeft = 2.0;
            Check(string.IsNullOrEmpty(l.Drop("kit").Kind) && l.Kits == 1, "not while putting one on");
            l.HealLeft = 0.0;
            got = l.Drop("kit");
            Check(got.Kind == "kit" && l.Kits == 0, "a kit");
            Check(string.IsNullOrEmpty(l.Drop("pistol").Kind), "the pistol is kept");
        }

        // ---- Smoke and stun grenades (range.gd's numbers) -------------------------------------

        [Test]
        public void SmokeCloud()
        {
            Near(Throwables.SmokeRadiusAt(0.0), Throwables.SmokeRadius * 0.15, "a puff at first");
            Near(Throwables.SmokeRadiusAt(Throwables.SmokeSpread), Throwables.SmokeRadius, "spread after 2.5 s");
            Check(Throwables.SmokeRadiusAt(Throwables.SmokeTime + 0.1) == 0.0, "gone after 25 s");
            var at = new Vec3(0, 0, -10);
            var eye = new Vec3(0, 1.6, 0);
            Check(Throwables.SmokeBlocks(at, 5.0, eye, new Vec3(0, 1.3, -20)), "a cloud between two soldiers hides them from each other");
            Check(!Throwables.SmokeBlocks(at, 5.0, eye, new Vec3(6, 1.3, -10)), "a line passing 6 m to its side is clear");
            Check(!Throwables.SmokeBlocks(at, 5.0, eye, new Vec3(0, 1.3, -4)), "a target in front of the cloud is not behind it");
            Check(!Throwables.SmokeBlocks(at, 30.0, eye, new Vec3(0, 1.3, -20)), "a cleared cloud hides nothing");
        }

        [Test]
        public void StunGrenadeStrength()
        {
            var eye = new Vec3(0, 1.6, 0);
            var ahead = new Vec3(0, 0, -1);
            double nearFacing = Throwables.FlashStrength(eye, ahead, new Vec3(0, 1.0, -3));
            double farFacing = Throwables.FlashStrength(eye, ahead, new Vec3(0, 1.0, -15));
            double nearAway = Throwables.FlashStrength(eye, new Vec3(0, 0, 1), new Vec3(0, 1.0, -3));
            Check(nearFacing > 0.75 && farFacing < nearFacing * 0.5, "nearer and facing it is worse");
            Check(nearAway > 0.1 && nearAway < nearFacing * 0.4, "looking away still takes some");
            Check(Throwables.FlashStrength(eye, ahead, new Vec3(0, 1.0, -25)) == 0.0, "out of range: nothing");
        }

        [Test]
        public void LoadoutKitRoundTrip()
        {
            var catalog = new List<WeaponData> { WeaponData.Rifle(), WeaponData.Pistol(), WeaponData.Shotgun(), WeaponData.Marksman() };
            var a = new Loadout(catalog);
            a.Primary = 2;
            a.Primary2 = 3;
            a.Slot = 2;
            a.Weapons[2].Ammo = 3;
            a.Weapons[2].Reserve = 11;
            a.Weapons[1].Ammo = 4;
            a.Weapons[3].Reserve = 7;
            a.GrenadeCount = 3;
            a.Bandages = 5;
            a.Kits = 1;
            a.Cook = 1.2;
            Loadout.Kit k = a.Pack();
            Check(k.Primary.Id == "shotgun" && k.Pistol.Id == "pistol" && k.Primary2.Id == "dmr", "packed by weapon id");
            var b = new Loadout(catalog);
            Check(b.Unpack(k), "a whole kit goes back whole");
            Check(b.Primary == 2 && b.Primary2 == 3 && b.Slot == 2, "the same guns, the same one in the hands");
            Check(b.Weapons[2].Ammo == 3 && b.Weapons[2].Reserve == 11 && b.Weapons[1].Ammo == 4 && b.Weapons[3].Reserve == 7, "the same rounds");
            Check(b.GrenadeCount == 3 && b.Bandages == 5 && b.Kits == 1, "the same throwables and dressings");
            Check(b.Cook == 0.0 && b.EquipLeft == 0.0 && b.HealLeft == 0.0, "nothing half done carried over");
            Check(b.Current.Data.Id == "dmr", "the second long gun in the hands");
        }

        [Test]
        public void LoadoutKitChecked()
        {
            var catalog = new List<WeaponData> { WeaponData.Rifle(), WeaponData.Pistol() };
            var l = new Loadout(catalog);
            Loadout.Kit k = l.Pack();
            k.Primary.Ammo = 999;
            k.Primary.Reserve = -4;
            k.Grenades = 40;
            k.Primary2.Id = "laser";  // not in this catalog
            k.Slot = 2;
            Check(!l.Unpack(k), "a kit out of bounds is cut, and says so");
            Check(l.Weapons[0].Ammo == WeaponData.Rifle().Magazine && l.Weapons[0].Reserve == 0, "rounds within the magazine, none below 0");
            Check(l.GrenadeCount == Loadout.MaxGrenades, "throwables within the loadout's limit");
            Check(l.Primary2 == -1 && l.Slot == 0, "an unknown gun is dropped (and not held)");
            Loadout.Kit pistol = l.Pack();
            pistol.Primary.Id = "pistol";
            var m = new Loadout(catalog);
            m.Unpack(pistol);
            Check(m.Primary == 0, "the pistol is never the primary");
        }

        [Test]
        public void CombatAimFactor()
        {
            var b = new Balance();
            Near(Vitals.AimFactor(50.0, 5.0, 0.0, b), 1.0, "average and rested: the weapon's own cone");
            Near(Vitals.AimFactor(100.0, 5.0, 0.0, b), 0.75, "a master marksman: three quarters");
            Near(Vitals.AimFactor(0.0, 5.0, 0.0, b), 1.25, "untrained: a quarter wider");
            Check(Vitals.AimFactor(50.0, 12.0, 0.0, b) < 1.0, "quick reflexes steady it");
            Near(Vitals.AimFactor(50.0, 5.0, 100.0, b), 1.3, "worn out: 30% wider");
            Near(Vitals.AimFactor(50.0, 5.0, 4.9, b), 1.0, "fatigue counts in steps (both machines agree as it creeps)");
            Check(Vitals.AimFactor(100.0, 20.0, 0.0, b) >= 0.5 && Vitals.AimFactor(0.0, 1.0, 100.0, b) <= 1.6, "held to 0.5 .. 1.6");
            Near(Vitals.AimFactor(double.NaN, double.NaN, double.NaN, b), 1.0, "no numbers: average");
            // On the loadout: a steadier shooter's shots land closer to the aim, with the same seed.
            double Spread(double factor)
            {
                Loadout l = Kit2();
                l.AimFactor = factor;
                var input = new Input();
                input.Buttons = Input.Fire;
                double worst = 0.0;
                for (int i = 0; i < 30; ++i)
                {
                    LoadoutStepResult o = l.Step(input, 1.0 / 60.0, 0.0, true, false, 3.8, 77UL + (ulong)i);
                    foreach (ShotDir d in o.Shots)
                    {
                        worst = Math.Max(worst, Math.Sqrt(d.Yaw * d.Yaw + d.Pitch * d.Pitch));
                    }
                }
                return worst;
            }
            Check(Spread(0.75) < Spread(1.25), "a master's cone is tighter than a beginner's");
        }

        [Test]
        public void CombatGearWeighs()
        {
            var b = new Balance();
            Loadout l = Kit2();
            WeaponSim rifle = l.Weapons[0];
            WeaponSim pistol = l.Weapons[1];
            double guns = 3.6 + 0.012 * (rifle.Ammo + rifle.Reserve) + 0.9 + 0.008 * (pistol.Ammo + pistol.Reserve);
            double thrown = l.GrenadeCount * Loadout.GrenadeKg + l.SmokeCount * Loadout.SmokeKg + l.FlashCount * Loadout.FlashKg;
            Near(l.WeightKg(), guns + thrown + l.Bandages * Loadout.BandageKg, "a rifle, a pistol, their rounds, the throwables and bandages");
            l.StripPrimary();
            Check(l.WeightKg() < guns + thrown - 3.6, "a stripped long gun is not carried");
            var a = new Armour();
            Near(a.WeightKg, 0.0, "nothing worn");
            a.Vest = 40.0;
            a.Helmet = 5.0;
            Near(a.WeightKg, Armour.VestKg + Armour.HelmetKg, "a vest and a helmet");
            Character c = Character.New(Character.DefaultAttributes(b), b);
            double bare = Vitals.LoadKg(c);
            c.GearKg = 12.0;
            Near(Vitals.LoadKg(c), bare + 12.0, "the gear counts in the load");
            c.GearKg = 40.0;
            Check(Vitals.IsOverloaded(c, b), "too much gear: overloaded (-35% speed)");
            c.GearKg = double.NaN;
            Near(Vitals.LoadKg(c), bare, "no number: nothing");
        }

        // The syringe (the owner, Nov 1): HEAL takes it first, over SyringeTime, up to full health (past a
        // kit's 75); the test bed's test_syringe.
        [Test]
        public void Syringe()
        {
            Loadout l = Kit2();
            l.Syringes = 1;
            l.Kits = 1;
            l.HpNow = 30.0;
            l.HpMax = 100.0;
            var heal = new Input();
            heal.Buttons = Input.Heal;
            l.Step(heal, 0.1, 0.0, true, false, 5.0, 1);
            Check(l.HealKind == "syringe", "HEAL with a syringe and a kit: the syringe");
            string used = "";
            for (int i = 0; i < 51 && string.IsNullOrEmpty(used); ++i)
            {
                l.HealedTo = -1.0;
                used = l.Step(new Input(), 0.1, 0.0, true, false, 5.0, (ulong)(2 + i)).Healed;
            }
            Check(used == "syringe" && l.HealedTo == 100.0 && l.Syringes == 0 && l.Kits == 1, "5 s later: up to 100, the syringe used, the kit kept");
            l.HpNow = 90.0;
            l.Step(heal, 0.1, 0.0, true, false, 5.0, 100);
            Check(l.HealLeft == 0.0, "at 90 with none left: nothing (kits and bandages stop at 75)");
            Near(Loadout.UseTime("syringe"), 5.0, "five seconds");
        }

        // Pills: BOOST at any health, PillBoost energy each; the energy runs down, heals a little, and above
        // BoostFast speeds the run (the test bed's test_pills_and_energy, the same numbers).
        [Test]
        public void PillsAndEnergy()
        {
            Loadout l = Kit2();
            l.Pills = 3;
            l.HpNow = 100.0;
            var boost = new Input();
            boost.Buttons = Input.Boost;
            l.Step(boost, 0.1, 0.0, true, false, 5.0, 1);
            Check(l.HealKind == "pills" && l.IsBusy, "BOOST at full health: the pills are taken; the weapon waits");
            string used = "";
            for (int i = 0; i < 21 && string.IsNullOrEmpty(used); ++i)
            {
                l.HealedTo = -1.0;
                used = l.Step(new Input(), 0.1, 0.0, true, false, 5.0, (ulong)(2 + i)).Healed;
            }
            Check(used == "pills" && l.Pills == 2 && l.HealedTo < 0.0, "2 s later: two left, no health set at once");
            Near(l.Boost, 40.0, "energy 40");
            Near(l.BoostSpeedFactor, 1.0, "40: no faster run");
            l.Boost = 90.0;
            Near(l.BoostSpeedFactor, 1.06, "above 60: 6% faster");
            double back = 0.0;
            for (int i = 0; i < 100; ++i)
            {
                back += l.StepBoost(0.1);
            }
            Near(back, 5.0, "10 s: 5 health back", 1e-9);
            Near(l.Boost, 84.0, "the energy down by 6", 1e-9);
            l.Boost = 0.05;
            Check(l.StepBoost(1.0) <= 0.5 && l.Boost == 0.0, "running out: no more than it had");
            Near(l.StepBoost(1.0), 0.0, "none: nothing");
            l.Boost = Loadout.BoostMax;
            l.Step(boost, 0.1, 0.0, true, false, 5.0, 200);
            Check(l.HealLeft == 0.0, "full of energy: none taken");
            l.Boost = 0.0;
            Dropped d = l.Drop("pills");
            Check(d.Kind == "pills" && d.Count == 2 && l.Pills == 0, "dropped: the two left");
        }

        // The backpack's levels carry more, and a kit keeps it (Life mode gives it back).
        [Test]
        public void BackpackLevels()
        {
            Loadout l = Kit2();
            Check(l.MaxOf("bandages") == Loadout.MaxBandages && l.MaxOf("nothing") == -1, "none: the counts as before");
            int was = l.MaxOf("pills");
            for (int level = 1; level <= 3; ++level)
            {
                l.Backpack = level;
                Check(l.MaxOf("pills") > was, "each level carries more pills");
                was = l.MaxOf("pills");
            }
            l.Pills = was;
            l.Syringes = 2;
            double kg = l.WeightKg();
            Loadout.Kit k = l.Pack();
            Loadout back = Kit2();
            Check(back.Unpack(k) && back.Backpack == 3 && back.Pills == was && back.Syringes == 2, "a kit keeps the backpack and what it holds");
            Near(back.WeightKg(), kg, "the same weight", 1e-9);
            l.Refill();
            Check(l.Backpack == 0 && l.Pills == 0 && l.Boost == 0.0, "a respawn: none");
        }
    }
}
