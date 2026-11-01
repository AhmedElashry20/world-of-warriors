// The first-person view in Unity: each shot punches the view up and it springs back without wobble;
// aiming down sights kicks less; long frames are safe; the ADS zoom follows the weapon's data; the
// hands' sway, bob and breath; night vision. The same checks as the Unreal rules'
// unreal/RulesTests/view_tests.cpp, the same numbers and check messages. Plain NUnit: they also run
// outside Unity (unity/RulesCi, `dotnet test`).
using System;
using NUnit.Framework;

namespace Wow.Tests
{
    public class ViewTests
    {
        static Character Make(Balance b) => Character.New(Character.DefaultAttributes(b), b);

        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        [Test]
        public void ViewKickPunchesAndSettles()
        {
            WeaponData rifle = WeaponData.Rifle();
            var k = new View.Kick();
            k.Shot(rifle, 0.0, 7);
            double peak = 0.0;
            double peakAt = 0.0;
            double lowest = 0.0;
            for (int i = 1; i <= 60; ++i)  // half a second at 120 Hz
            {
                k.Step(1.0 / 120.0);
                if (k.Angles().X > peak)
                {
                    peak = k.Angles().X;
                    peakAt = i / 120.0;
                }
                lowest = Math.Min(lowest, k.Angles().X);
            }
            Check(peak > 0.2 && peak < 1.0, "a rifle shot punches the view up a fraction of a degree");
            Check(peakAt < 0.06, "the punch peaks at once (under 60 ms)");
            Check(lowest > -0.01, "critically damped: it never dips below the aim");
            Check(Math.Abs(k.Angles().X) < 0.01 && Math.Abs(k.Angles().Z) < 0.01, "back on the aim within half a second");
        }

        static double PeakOf(WeaponData d, double ads)
        {
            var k = new View.Kick();
            k.Shot(d, ads, 3);
            double p = 0.0;
            for (int i = 0; i < 30; ++i)
            {
                k.Step(1.0 / 120.0);
                p = Math.Max(p, k.Angles().X);
            }
            return p;
        }

        [Test]
        public void ViewKickAdsAndWeapons()
        {
            WeaponData rifle = WeaponData.Rifle();
            Check(PeakOf(rifle, 1.0) < PeakOf(rifle, 0.0), "aiming down sights kicks less");
            Near(PeakOf(rifle, 1.0) / PeakOf(rifle, 0.0), rifle.RecoilAdsFactor, "by the weapon's ADS factor", 1e-9);
            Check(PeakOf(WeaponData.Shotgun(), 0.0) > PeakOf(WeaponData.Pistol(), 0.0), "a shotgun kicks harder than a pistol");
        }

        [Test]
        public void ViewKickSafeAndBounded()
        {
            WeaponData shotgun = WeaponData.Shotgun();
            var k = new View.Kick();
            for (int i = 0; i < 200; ++i)
            {
                k.Shot(shotgun, 0.0, (ulong)i);
            }
            k.Step(1.0 / 60.0);
            Vec3 a = k.Angles();
            Check(Math.Abs(a.X) <= View.Kick.MaxAngle && Math.Abs(a.Y) <= View.Kick.MaxAngle && Math.Abs(a.Z) <= View.Kick.MaxAngle,
                "never more than the cap, however many shots");
            k.Step(0.25);  // a long frame is split, not exploded
            Check(WowMath.IsFinite(k.Angles().X) && Math.Abs(k.Angles().X) <= View.Kick.MaxAngle, "a long frame stays sane");
            k.Step(5.0);
            Check(k.Angles().X == 0.0 && k.Angles().Z == 0.0, "after a stall nothing is left");
            k.Step(-1.0);
            k.Step(double.NaN);
            Check(k.Angles().X == 0.0, "bad frame times are ignored");
            var a1 = new View.Kick();
            var a2 = new View.Kick();
            a1.Shot(shotgun, 0.0, 99);
            a2.Shot(shotgun, 0.0, 99);
            a1.Step(0.01);
            a2.Step(0.01);
            Check(a1.Angles().Z == a2.Angles().Z, "the same seed rolls the same way");
        }

        [Test]
        public void ViewFovAndLean()
        {
            WeaponData rifle = WeaponData.Rifle();
            WeaponData marksman = WeaponData.Marksman();
            Near(View.Fov(90.0, rifle, 0.0), 90.0, "hip: the base view", 1e-9);
            Near(View.Fov(90.0, rifle, 1.0), 90.0 * rifle.AdsFovFactor, "aimed: the weapon's zoom", 1e-9);
            Check(View.Fov(90.0, marksman, 1.0) < View.Fov(90.0, rifle, 1.0), "the scope zooms more");
            Near(View.Fov(90.0, rifle, 3.0), View.Fov(90.0, rifle, 1.0), "ADS clamped", 1e-9);
            Near(View.LeanRoll(1.0), View.LeanRollMax, "full lean right: full roll", 1e-9);
            Near(View.LeanRoll(-0.5), -View.LeanRollMax * 0.5, "half left: half the other way", 1e-9);
            Near(View.LeanRoll(4.0), View.LeanRollMax, "clamped", 1e-9);
        }

        static double Sway(Balance b, double stamina, double fatigue, out int crossings)
        {
            var h = new View.Hands();
            var input = new View.HandsIn { Dt = 1.0 / 60.0, Ads = 1.0, StaminaShare = stamina, Fatigue = fatigue };
            double most = 0.0;
            double was = 0.0;
            crossings = 0;
            for (int i = 0; i < 600; ++i)  // ten seconds
            {
                View.HandsOut o = h.Step(input, b);
                most = Math.Max(most, Math.Abs(o.BreathPitch));
                if (i > 0 && (o.BreathPitch > 0.0) != (was > 0.0))
                {
                    ++crossings;
                }
                was = o.BreathPitch;
            }
            return most;
        }

        [Test]
        public void ViewHandsSwayBobBreath()
        {
            var b = new Balance();
            // Standing still, rested, at the hip: almost nothing moves.
            {
                var h = new View.Hands();
                var o = new View.HandsOut();
                var input = new View.HandsIn { Dt = 1.0 / 60.0 };
                for (int i = 0; i < 120; ++i)
                {
                    o = h.Step(input, b);
                }
                Check(o.Offset.Length() < 1e-9, "still: no bob");
                Check(Math.Abs(o.CameraRoll) < 1e-9, "still: no roll");
                Check(o.BreathPitch == 0.0 && o.BreathYaw == 0.0, "at the hip the look carries no breath");
            }
            // A quick turn right: the hands lag to the left, then come back when the turn stops.
            {
                var h = new View.Hands();
                var input = new View.HandsIn { Dt = 1.0 / 60.0 };
                input.LookYaw = -3.0;  // 180 deg/s to the right
                var o = new View.HandsOut();
                for (int i = 0; i < 30; ++i)
                {
                    o = h.Step(input, b);
                }
                Check(o.Angles.Y > 1.0, "a turn right leaves the hands turned left");
                Check(o.Angles.Y <= b.ViewSwayMax + 1e-9, "at most the sway's limit");
                input.LookYaw = 0.0;
                for (int i = 0; i < 60; ++i)
                {
                    o = h.Step(input, b);
                }
                Check(Math.Abs(o.Angles.Y) < 0.05, "the turn over: back in a second");
            }
            // Walking: the hands bob and the camera rolls a little, both within their sizes; less aimed.
            {
                var hip = new View.Hands();
                var aimed = new View.Hands();
                var input = new View.HandsIn { Dt = 1.0 / 60.0, Speed = 4.0 };
                double hipMost = 0.0;
                double aimMost = 0.0;
                double rollMost = 0.0;
                for (int i = 0; i < 240; ++i)
                {
                    input.Ads = 0.0;
                    View.HandsOut a = hip.Step(input, b);
                    input.Ads = 1.0;
                    View.HandsOut c = aimed.Step(input, b);
                    if (i > 60)
                    {
                        hipMost = Math.Max(hipMost, a.Offset.Length());
                        aimMost = Math.Max(aimMost, c.Offset.Length());
                        rollMost = Math.Max(rollMost, Math.Abs(a.CameraRoll));
                    }
                }
                Check(hipMost > b.ViewBobM * 0.5 && hipMost < b.ViewBobM * 1.5, "walking: a bob of about ViewBobM");
                Check(aimMost < hipMost * 0.3, "aimed: the bob almost gone");
                Check(rollMost > 0.0 && rollMost <= b.ViewStepRoll + 1e-9, "a small roll with the steps");
            }
            // Aimed: the breath sways the look, more when winded and tired, and faster.
            {
                double rested = Sway(b, 1.0, 0.0, out int calm);
                double spent = Sway(b, 0.0, 100.0, out int winded);
                Near(rested, b.ViewBreathDeg, "rested: a sway of ViewBreathDeg", b.ViewBreathDeg * 0.05);
                Near(spent, b.ViewBreathTiredDeg, "winded: ViewBreathTiredDeg", b.ViewBreathTiredDeg * 0.05);
                Check(winded > calm * 2, "winded: the breath comes faster");
            }
            // A sidestep right leans the camera into it: right side down (positive, as LeanRoll); left, the other way.
            {
                var right = new View.Hands();
                var left = new View.Hands();
                var input = new View.HandsIn { Dt = 1.0 / 60.0, Speed = 4.0 };
                double rightSum = 0.0;
                double leftSum = 0.0;
                for (int i = 0; i < 240; ++i)
                {
                    input.Strafe = 1.0;
                    View.HandsOut r = right.Step(input, b);
                    input.Strafe = -1.0;
                    View.HandsOut l = left.Step(input, b);
                    if (i >= 120)
                    {
                        rightSum += r.CameraRoll;
                        leftSum += l.CameraRoll;
                    }
                }
                Check(rightSum / 120.0 > b.ViewStrafeRoll * 0.8, "stepping right: rolled right side down on average");
                Check(leftSum / 120.0 < -b.ViewStrafeRoll * 0.8, "stepping left: the other way");
            }
            // The sprint lowers the weapon; a stall or nonsense is safe.
            {
                var h = new View.Hands();
                var input = new View.HandsIn { Dt = 1.0 / 60.0, Speed = 6.0, Sprinting = true };
                var o = new View.HandsOut();
                for (int i = 0; i < 60; ++i)
                {
                    o = h.Step(input, b);
                }
                Check(o.Angles.Y > b.ViewSprintTilt * 0.9, "sprinting: the weapon turned in");
                input.Dt = 5.0;
                o = h.Step(input, b);
                Check(o.Offset.Length() == 0.0 && o.Angles.Length() == 0.0, "a stall: from rest");
                input.Dt = 1.0 / 60.0;
                input.Speed = double.NaN;
                input.LookYaw = double.PositiveInfinity;
                o = h.Step(input, b);
                Check(WowMath.IsFinite(o.Offset.Length()) && WowMath.IsFinite(o.Angles.Length()) && WowMath.IsFinite(o.CameraRoll), "nonsense in, sane out");
            }
        }

        [Test]
        public void NightVisionLooks()
        {
            var b = new Balance();
            Character c = Make(b);
            Check(!NightVision.Owns(c), "a new character has no goggles");
            double before = Vitals.LoadKg(c);
            Needs.AddItem(c, NightVision.Item, 1);
            Check(NightVision.Owns(c), "bought: owned");
            Near(Vitals.LoadKg(c) - before, 0.6, "and carried: 0.6 kg", 1e-9);
            c.Supplies[NightVision.Item] = 0;
            Check(!NightVision.Owns(c), "none left: not owned");

            NightVision.Look moon = NightVision.For(b.SunNightLight, b);
            Near(moon.ExposureStops, Math.Log2(b.NvgTargetLight / b.SunNightLight), "under the moon: lifted to the light it aims at (x10)", 1e-9);
            Check(moon.Grain > 0.5 && moon.Grain <= b.NvgGrainMax, "and grainy");
            Check(moon.Wash == 0.0, "no wash at night");
            NightVision.Look dusk = NightVision.For(0.1, b);
            Near(dusk.ExposureStops, 2.0, "a tenth of daylight: two stops (x4)", 1e-9);
            Check(dusk.Grain > 0.0 && dusk.Grain < moon.Grain, "less grain than at night");
            NightVision.Look noon = NightVision.For(1.0, b);
            Near(noon.ExposureStops, 0.0, "daylight: no gain", 1e-9);
            Near(noon.Grain, 0.0, "no grain", 1e-9);
            Near(noon.Wash, 1.0, "washed out in full day", 1e-9);
            NightVision.Look odd = NightVision.For(double.NaN, b);
            Check(WowMath.IsFinite(odd.ExposureStops) && WowMath.IsFinite(odd.Grain) && WowMath.IsFinite(odd.Wash), "no number: sane");
            Near(NightVision.For(0.0, b).ExposureStops, Math.Log2(b.NvgGainMax), "pitch dark: held to the most gain", 1e-9);
        }

        // The most of the breath's sway over the second half of `seconds` (the C++ test's Most); the
        // input is copied as the C++ lambda takes it by value.
        static double Most(View.Hands h, View.HandsIn input, double seconds, Balance b, ref int lastState)
        {
            View.HandsIn copy = input.Clone();
            double m = 0.0;
            int n = (int)(seconds * 60.0);
            for (int i = 0; i < n; ++i)
            {
                View.HandsOut o = h.Step(copy, b);
                if (i > n / 2)
                {
                    m = Math.Max(m, Math.Sqrt(o.BreathPitch * o.BreathPitch + o.BreathYaw * o.BreathYaw));
                }
                lastState = o.BreathState;
            }
            return m;
        }

        [Test]
        public void ViewHoldBreath()
        {
            // Aimed, the sprint key held standing still holds the breath: steadier for
            // ViewBreathHoldSeconds, then a gasp (wider), then the key must be let go (as the test
            // bed's ScopeBreath).
            var b = new Balance();
            int ignored = 0;
            var input = new View.HandsIn { Dt = 1.0 / 60.0, Ads = 1.0 };
            var rested = new View.Hands();
            double free = Most(rested, input, 12.0, b, ref ignored);
            Check(free > 0.0, "aimed: the breath sways the look");
            var h = new View.Hands();
            Most(h, input, 6.0, b, ref ignored);
            input.HoldBreath = true;
            int state = -1;
            double held = Most(h, input, 3.0, b, ref state);
            Check(state == 1, "held: the state says so");
            Check(held < free * 0.5, "held: steadier");
            Most(h, input, 1.2, b, ref state);
            Check(state == 2, "past the breath's seconds: a gasp");
            double gasping = Most(h, input, 1.0, b, ref state);
            Check(gasping > free * 0.9, "gasping: wider again");
            Most(h, input, 2.0, b, ref state);
            Check(state == 0, "after the gasp, the key still held: not held again until let go");
            input.HoldBreath = false;
            Most(h, input, 4.0, b, ref state);
            input.HoldBreath = true;
            Most(h, input, 0.5, b, ref state);
            Check(state == 1, "let go and pressed again: held");
            var hip = new View.Hands();
            var hipIn = new View.HandsIn { Dt = 1.0 / 60.0, HoldBreath = true };
            int hipState = -1;
            Most(hip, hipIn, 2.0, b, ref hipState);
            Check(hipState == 0, "at the hip the key holds nothing");
        }
    }
}
