// Weather in Unity (clear, dusty, sandstorm, rain from the clock and a seed), Going (the ground and
// the wind for one step), the sun across the day, and the bullet's drift and drop. The same checks as
// the Unreal rules' unreal/RulesTests/weather_tests.cpp, the same numbers and check messages. Plain
// NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Weather;

    public class WeatherTests
    {
        static Character Make(Balance b) => Character.New(Character.DefaultAttributes(b), b);

        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        sealed class Wall : Ai.IAiWorld
        {
            public bool Clear(Vec3 from, Vec3 to) => false;
        }

        [Test]
        public void WeatherSeedZeroIsClear()
        {
            var b = new Balance();
            bool allClear = true;
            for (long p = -50; p < 5000; ++p)
            {
                allClear = allClear && KindOf(0, p, b) == Kind.Clear;
            }
            Check(allClear, "no seed: always clear");
            Sky s = At(123456.0, 0, b);
            Check(s.Now == Kind.Clear && s.Dust == 0.0, "and no dust");
        }

        [Test]
        public void WeatherSharesAndDeterminism()
        {
            var b = new Balance();
            int storms = 0;
            int dusty = 0;
            const int n = 40000;
            for (long p = 0; p < n; ++p)
            {
                Kind k = KindOf(7, p, b);
                storms += k == Kind.Storm ? 1 : 0;
                dusty += k == Kind.Dusty ? 1 : 0;
            }
            Near(storms / (double)n, b.WeatherStormChance, "storms as often as the balance says", 0.01);
            Near(dusty / (double)n, b.WeatherDustyChance, "dusty as often as the balance says", 0.015);
            Sky a = At(98765.4, 7, b);
            Sky c = At(98765.4, 7, b);
            Check(a.Now == c.Now && a.Dust == c.Dust && a.NextIn == c.NextIn, "the same clock, the same sky");
            int differ = 0;
            for (long p = 0; p < 200; ++p)
            {
                differ += KindOf(7, p, b) != KindOf(8, p, b) ? 1 : 0;
            }
            Check(differ > 10, "another world's seed: another weather");
            Balance none = b.Clone();
            none.WeatherStormChance = 0.0;
            none.WeatherDustyChance = 0.0;
            none.WeatherRainChance = 0.0;
            bool clear = true;
            for (long p = 0; p < 500; ++p)
            {
                clear = clear && KindOf(7, p, none) == Kind.Clear;
            }
            Check(clear, "no chances: always clear");
            Balance all = b.Clone();
            all.WeatherStormChance = 2.0;
            Check(KindOf(7, 3, all) == Kind.Storm, "a chance over 1 is held to always");
        }

        [Test]
        public void WeatherBlendsIntoAStorm()
        {
            var b = new Balance();
            // A storm after a clear period.
            long p = 1;
            while (!(KindOf(7, p, b) == Kind.Storm && KindOf(7, p - 1, b) == Kind.Clear) && p < 100000)
            {
                ++p;
            }
            Check(p < 100000, "a storm after a clear sky exists");
            double start = p * b.WeatherPeriod;
            Sky s = At(start, 7, b);
            Check(s.Now == Kind.Storm && s.Was == Kind.Clear, "the period's kinds");
            Near(s.Dust, 0.0, "it starts from the clear sky");
            Near(s.NextIn, b.WeatherPeriod, "a whole period to go");
            Check(s.Next == KindOf(7, p + 1, b), "the next period's weather is known");
            Near(At(start + b.WeatherBlend * 0.5, 7, b).Dust, 0.5, "half way through the blend");
            Check(At(start + b.WeatherBlend * 0.25, 7, b).Dust < 0.5, "rising");
            Near(At(start + b.WeatherBlend, 7, b).Dust, 1.0, "a full storm after the blend");
            Near(At(start + b.WeatherPeriod - 1.0, 7, b).Dust, 1.0, "until the period ends");
            Near(At(start + b.WeatherPeriod - 1.0, 7, b).NextIn, 1.0, "a second to go");
        }

        [Test]
        public void WeatherOddClocks()
        {
            var b = new Balance();
            Sky before = At(-1.0, 7, b);
            Check(before.Now == KindOf(7, -1, b), "before the epoch: period -1");
            Near(before.NextIn, 1.0, "a second to period 0");
            Sky bad = At(double.NaN, 7, b);
            Check(bad.Now == KindOf(7, 0, b) && WowMath.IsFinite(bad.Dust), "no clock: as at 0");
            Sky far = At(1e300, 7, b);
            Check(far.Now == Kind.Clear && far.Dust == 0.0, "beyond any calendar: clear");
            Balance shortB = b.Clone();
            shortB.WeatherPeriod = 0.0;
            shortB.WeatherBlend = -5.0;
            Sky s = At(1000.0, 7, shortB);
            Check(WowMath.IsFinite(s.Dust) && s.Dust >= 0.0 && s.Dust <= 1.0 && s.NextIn > 0.0, "a broken balance stays sane");
            Check(KindName(Kind.Storm) == "storm" && KindName(Kind.Clear) == "clear", "names");
        }

        [Test]
        public void WeatherEffects()
        {
            var b = new Balance();
            Near(SightFactor(0.0, b), 1.0, "clear: full sight");
            Near(SightFactor(1.0, b), b.WeatherStormSight, "a storm: its share");
            Near(SightFactor(5.0, b), b.WeatherStormSight, "held to a full storm");
            Check(SightFactor(DustOf(Kind.Dusty, b), b) < 1.0 && SightFactor(DustOf(Kind.Dusty, b), b) > b.WeatherStormSight, "dusty: between");
            var calm = new Vec2(3.0, 0.0);
            Vec2 storm = WindIn(calm, 1.0, b);
            Near(storm.Length(), b.WeatherStormWind, "a storm holds the wind up");
            Near(storm.Y, 0.0, "from the same side");
            Check(storm.X > 0.0, "the same way");
            var gale = new Vec2(0.0, -16.0);
            Near(WindIn(gale, 1.0, b).Y, -16.0, "a stronger wind is left as it is");
            Near(WindIn(calm, 0.0, b).X, 3.0, "clear: as it was");
            Near(WindIn(new Vec2(), 1.0, b).Length(), 0.0, "no wind has no direction to strengthen");
            Near(ThirstFactor(0.0, b), 1.0, "clear: thirst as usual");
            Near(ThirstFactor(1.0, b), b.WeatherStormThirst, "a storm: thirstier");
            Near(FogDensity(0.0, 0.02, b), 0.02, "clear: the map's own fog");
            Near(FogDensity(1.0, 0.02, b), b.WeatherStormFog, "a storm: the storm's");
            Near(FogDensity(0.5, 0.02, b), 0.02 + (b.WeatherStormFog - 0.02) * 0.5, "between");
            Near(FogDensity(1.0, 0.5, b), 0.5, "never thinner than the map's");
            Near(FogDensity(0.0, double.NaN, b), 0.0, "no number: none");
        }

        [Test]
        public void GoingGroundAndWind()
        {
            var b = new Balance();
            var north = new Vec3(0.0, 0.0, -1.0);
            Going still = Going.For("sand", 0.4, new Vec3(), new Vec2(0.0, 17.0), b);
            Near(still.Speed, 1.0, "standing: no factor");
            Near(still.Effort, 1.0, "standing: easy");
            Going road = Going.For("road", 0.0, north, new Vec2(), b);
            Near(road.Speed, 1.0, "a flat road, no wind");
            Near(road.Effort, 1.0, "easy going");
            Going sand = Going.For("sand", 0.0, north, new Vec2(), b);
            Near(sand.Speed, 0.86, "sand is slower");
            Near(sand.Effort, 1.25, "and harder");
            // The wind blowing to +Z: walking north (-Z) is into it.
            var gale = new Vec2(0.0, b.WindMaxSpeed);
            Going intoWind = Going.For("road", 0.0, north, gale, b);
            Near(intoWind.Speed, 1.0 - b.WindHeadwindMaxPenalty, "into a full gale");
            Near(intoWind.Effort, 1.0 + b.WindMaxEffort, "and much harder");
            Going withWind = Going.For("road", 0.0, new Vec3(0.0, 0.0, 2.0), gale, b);
            Near(withWind.Speed, 1.0 + b.WindTailwindMaxBonus, "with it (a long stick is the same way)");
            Near(withWind.Effort, 1.0, "and no harder");
            Going up = Going.For("rock", 0.2, north, new Vec2(), b);
            Near(up.Speed, Terrain.SpeedFactor("rock", 0.2, b), "uphill rock");
            Check(up.Effort > 1.15, "uphill is harder than flat rock");
            Going both = Going.For("sand", 0.0, north, gale, b);
            Near(both.Speed, 0.86 * (1.0 - b.WindHeadwindMaxPenalty), "sand into the wind: both");
            Near(both.Effort, 1.25 * (1.0 + b.WindMaxEffort), "and both efforts");
        }

        [Test]
        public void WeatherReachesTheEnemyAndTheBody()
        {
            var b = new Balance();
            var c = new Ai.Contact();
            c.Tactical = 5.0;
            double clear = Ai.SightRangeFor(c, false);
            Near(Ai.SightRangeFor(c, false, 1.0), clear, "no dust: the same sight");
            Near(Ai.SightRangeFor(c, false, SightFactor(1.0, b)), clear * b.WeatherStormSight, "a sandstorm shortens it");
            Near(Ai.SightRangeFor(c, true, 0.5), Ai.SightRangeFor(c, true) * 0.5, "night and dust together");
            Near(Ai.SightRangeFor(c, false, double.NaN), clear, "no number: no effect (never all-seeing)");
            Near(Ai.SightRangeFor(c, false, 7.0), clear, "never beyond clear air");
            Character dry = Make(b);
            Character storm = dry.Clone();
            Needs.Tick(dry, 2.0, 1.0, 20.0, false, b);
            Needs.Tick(storm, 2.0, 1.0, 20.0, false, b, ThirstFactor(1.0, b));
            Near(100.0 - storm.Thirst, (100.0 - dry.Thirst) * b.WeatherStormThirst, "a storm dries a body faster");
            Near(storm.Hunger, dry.Hunger, "but hunger is as before");
            Character odd = Make(b);
            Needs.Tick(odd, 2.0, 1.0, 20.0, false, b, -4.0);
            Near(odd.Thirst, dry.Thirst, "a scale of no sense (under 0) counts as none");
            Character rainy = Make(b);
            Needs.Tick(rainy, 2.0, 1.0, 20.0, false, b, ThirstIn(Held(Kind.Rain, b), b));
            Near(100.0 - rainy.Thirst, (100.0 - dry.Thirst) * b.WeatherRainThirst, "rain: thirst slower");
        }

        [Test]
        public void WeatherSunAcrossTheDay()
        {
            var b = new Balance();
            double noon = (b.NightEndHour + b.NightStartHour) * 0.5;
            Near(Sun(noon, 0.0, b).Elevation, b.SunHighest, "highest at midday");
            Near(Sun(noon, 0.0, b).Azimuth, 0.0, "on its midday bearing");
            Near(Sun(noon, 0.0, b).Light, 1.0, "full light");
            Near(Sun(b.NightEndHour, 0.0, b).Elevation, 0.0, "on the horizon at dawn");
            Near(Sun(b.NightEndHour, 0.0, b).Light, 0.0, "no light yet");
            Near(Sun(b.NightEndHour, 0.0, b).Azimuth, -90.0, "in the east");
            Near(Sun(b.NightStartHour, 0.0, b).Azimuth, 90.0, "setting in the west");
            Check(Sun(b.NightEndHour + 0.5, 0.0, b).Elevation > 0.0 && Sun(b.NightEndHour + 0.5, 0.0, b).Light < 1.0, "just risen: up, still dim");
            SunAt dusk = Sun(b.NightStartHour + 0.3, 0.0, b);
            Check(!dusk.Moon && dusk.SunElevation < 0.0 && dusk.Light == 0.0, "the twilight: the sun just down, no light");
            SunAt midnight = Sun(0.25, 0.0, b);
            Check(midnight.Moon && midnight.SunElevation < -b.SunLowest * 0.9, "midnight: the sun deep below, the moon's light");
            Near(midnight.Elevation, b.SunMoonHeight, "the moon up in the sky (light from above, never from under the ground)");
            Near(midnight.Light, b.SunNightLight, "the night's light");
            Check(midnight.Azimuth > -180.0 && midnight.Azimuth <= 180.0, "a bearing in range");
            Near(Sun(noon, 1.0, b).Light, 0.5, "a sandstorm halves the sunlight");
            Near(Sun(noon + 24.0, 0.0, b).Elevation, b.SunHighest, "the hour wraps");
            Near(Sun(noon - 48.0, 0.0, b).Elevation, b.SunHighest, "backwards too");
            Check(WowMath.IsFinite(Sun(double.NaN, 0.0, b).Elevation), "no hour: midday");
            double last = -1000.0;
            bool rising = true;
            for (double h = b.NightEndHour; h < noon; h += 0.25)
            {
                double e = Sun(h, 0.0, b).Elevation;
                rising = rising && e > last;
                last = e;
            }
            Check(rising, "rising all morning");
            double lightLast = 1.0;
            bool dimming = true;
            for (double h = b.NightStartHour; h < b.NightStartHour + 2.5; h += 0.05)
            {
                double l = Sun(h, 0.0, b).Light;
                dimming = dimming && (l <= lightLast + 1e-9 || l <= b.SunNightLight + 1e-9);
                lightLast = l;
            }
            Check(dimming, "dusk dims smoothly to the night's light (no flash)");
        }

        [Test]
        public void BallisticsWindDrift()
        {
            var north = new Vec3(0.0, 0.0, -1.0);  // yaw 0
            var fromLeft = new Vec2(10.0, 0.0);    // blowing to +X: across, left to right
            Near(Ballistics.DriftAt(north, fromLeft, 300.0, 1e-6), 0.9, "a rifle round at 300 m: 0.9 m downwind");
            Near(Ballistics.DriftAt(north, fromLeft, 30.0, 1e-6), 0.009, "at 30 m: a centimetre");
            Near(Ballistics.DriftAt(north, new Vec2(0.0, 10.0), 300.0, 1e-6), 0.0, "a head- or tailwind: no drift sideways");
            Near(Ballistics.DriftAt(north, new Vec2(-10.0, 0.0), 300.0, 1e-6), -0.9, "from the other side: the other way");
            Near(Ballistics.DriftAt(new Vec3(0.0, 1.0, 0.0), fromLeft, 300.0, 1e-6), 0.0, "straight up: none");
            Near(Ballistics.DriftAt(north, fromLeft, double.NaN, 1e-6), 0.0, "no distance: none");
            Vec3 d = Ballistics.Drifted(north, fromLeft, 300.0, 1e-6);
            Near(d.Length(), 1.0, "still a unit way");
            Near(d.X * 300.0, 0.9, "aimed to meet it at 300 m", 1e-3);
            Near(d.Y, 0.0, "level");
            Vec3 big = Ballistics.Drifted(north, new Vec2(50.0, 0.0), 2000.0, 1e-4);
            Check(Math.Abs(Math.Atan2(big.X, -big.Z)) <= 0.0501, "at most 3 degrees");
            Vec3 calm = Ballistics.Drifted(north, new Vec2(), 300.0, 1e-6);
            Check(calm.X == north.X && calm.Z == north.Z, "no wind: as it was");
        }

        [Test]
        public void BallisticsDrop()
        {
            Near(Ballistics.DropAt(100.0, 900.0, 100.0), 0.0, "on the line at the zero");
            Check(Ballistics.DropAt(50.0, 900.0, 100.0) < 0.0, "a little high before it");
            Near(Ballistics.DropAt(300.0, 900.0, 100.0), 0.5 * 9.8 / 810000.0 * 60000.0, "36 cm low at 300 m");
            Check(Ballistics.DropAt(300.0, 360.0, 25.0) > 3.0, "a pistol at 300 m: metres low");
            Near(Ballistics.DropAt(double.NaN, 900.0, 100.0), 0.0, "no distance: none");
            Near(Ballistics.DropAt(300.0, 0.0, 100.0), 0.0, "no speed: none");
            var north = new Vec3(0.0, 0.0, -1.0);
            Vec3 d = Ballistics.Dropped(north, 300.0, 900.0, 100.0);
            Near(d.Length(), 1.0, "a unit way");
            Near(-d.Y * 300.0, Ballistics.DropAt(300.0, 900.0, 100.0), "aimed down to meet it", 1e-3);
            Near(d.X, 0.0, "the same bearing");
            Vec3 up = Ballistics.Dropped(new Vec3(0.0, 0.5, -0.8660254), 300.0, 900.0, 100.0);
            Check(up.Y < 0.5 && up.Z < 0.0, "aimed up a slope: a little lower");
            Vec3 straight = Ballistics.Dropped(new Vec3(0.0, 1.0, 0.0), 300.0, 900.0, 100.0);
            Check(straight.Y == 1.0, "straight up: as it was");
            Vec3 far = Ballistics.Dropped(north, 5000.0, 100.0, 25.0);
            Check(Math.Abs(Math.Atan2(far.Y, -far.Z)) <= 0.0501, "at most 3 degrees");
        }

        [Test]
        public void BallisticsPath()
        {
            var eye = new Vec3(0.0, 1.6, 0.0);
            var north = new Vec3(0.0, 0.0, -1.0);
            var gale = new Vec2(10.0, 0.0);
            List<Vec3> p = Ballistics.Path(eye, north, gale, 300.0, 1e-6, 900.0, 100.0, 6);
            Check(p.Count == 7, "six segments: seven points");
            Near(p[p.Count - 1].X, 0.9, "300 m: 0.9 m downwind");
            Near(eye.Y - p[p.Count - 1].Y, Ballistics.DropAt(300.0, 900.0, 100.0), "and dropped");
            Near(-p[p.Count - 1].Z, 300.0, "along the line");
            Check(p[1].Y > eye.Y, "a little high before the zero (50 m)");
            List<Vec3> straight = Ballistics.Path(eye, north, gale, 300.0, 1e-6, 900.0, 100.0, 0);
            Check(straight.Count == 2 && straight[1].X == 0.0 && straight[1].Y == eye.Y, "no segments: the straight line");
            // Up a 30 degree slope the drop across the line is the rifleman's rule's: cos 30 of the level one.
            double c30 = Math.Cos(WowMath.Radians(30.0));
            var up30 = new Vec3(0.0, Math.Sin(WowMath.Radians(30.0)), -c30);
            List<Vec3> slope = Ballistics.Path(eye, up30, new Vec2(), 300.0, 1e-6, 900.0, 100.0, 4);
            Vec3 line = eye + up30 * 300.0;
            Near((line - slope[slope.Count - 1]).Length(),
                Ballistics.DropAt(300.0, 900.0, 0.0) * c30 - (Ballistics.DropAt(300.0, 900.0, 0.0) - Ballistics.DropAt(300.0, 900.0, 100.0)),
                "up a slope: gravity's part less (the sights' lift as on the level)", 1e-6);
            // The bot's inverse: aiming there, the bullet meets the target.
            var target = new Vec3(5.0, 1.2, -400.0);
            Vec3 aim = Ballistics.AimFor(eye, target, gale, 1e-6, 900.0, 100.0);
            Vec3 u = (aim - eye) * (1.0 / (aim - eye).Length());
            List<Vec3> shot = Ballistics.Path(eye, u, gale, (target - eye).Length(), 1e-6, 900.0, 100.0, 1);
            Check((shot[shot.Count - 1] - target).Length() < 0.05, "held over and into the wind: on target (within 5 cm)");
            Check(Ballistics.MostStray(north, new Vec2(17.0, 0.0), 44.0, 3e-6, 400.0, 25.0) > 0.05, "a shotgun's stray at its range, in a gale");
            Near(Ballistics.MostStray(north, new Vec2(), 0.0, 1e-6, 900.0, 100.0), 0.0, "no range: none");
            Check(Ballistics.Path(eye, new Vec3(), gale, 300.0, 1e-6, 900.0, 100.0, 6).Count == 1, "no way: the eye only");
        }

        [Test]
        public void WeatherRain()
        {
            var b = new Balance();
            // As often as the balance says, out of the clear share: the storms and the dust where they were.
            Balance dryB = b.Clone();
            dryB.WeatherRainChance = 0.0;
            int rains = 0;
            bool same = true;
            const int n = 40000;
            for (long q = 0; q < n; ++q)
            {
                Kind k = KindOf(7, q, b);
                rains += k == Kind.Rain ? 1 : 0;
                Kind w = KindOf(7, q, dryB);
                same = same && (k == Kind.Rain ? w == Kind.Clear : w == k);
            }
            Near(rains / (double)n, b.WeatherRainChance, "rain as often as the balance says", 0.01);
            Check(same, "rain only where it was clear");
            Check(KindName(Kind.Rain) == "rain", "its name");

            // A rain after a clear period: it comes in over the blend, the ground soaks, then dries after.
            long p = 1;
            while (!(KindOf(7, p, b) == Kind.Rain && KindOf(7, p - 1, b) == Kind.Clear && KindOf(7, p + 1, b) != Kind.Rain) && p < 200000)
            {
                ++p;
            }
            Check(p < 200000, "a lone rain found");
            double l = b.WeatherPeriod;
            double t0 = p * l;
            Sky start = At(t0 + 1.0, 7, b);
            Check(start.Rain < 0.05 && start.Wet < 0.01, "a second in: hardly raining, dry ground");
            Sky half = At(t0 + b.WeatherWetTime * 0.5, 7, b);
            Check(half.Rain > 0.99, "past the blend: full rain");
            Near(half.Wet, 0.5, "half the soaking time: half wet", 1e-6);
            Sky late = At(t0 + l - 1.0, 7, b);
            Check(late.Wet == 1.0 && late.Dust == 0.0, "late in the rain: soaked, no dust");
            Sky after = At(t0 + l + b.WeatherBlend * 0.5 + b.WeatherDryTime * 0.5, 7, b);
            Check(after.Rain < 0.01, "the next period: stopped");
            Near(after.Wet, 0.5, "half the drying time: half dry", 1e-6);
            Sky longS = At(t0 + 2.0 * l - 1.0, 7, b);
            Check(longS.Wet == 0.0, "by the period's end: dry");
            Sky next = At(t0 + 2.0 * l + 1.0, 7, b);
            Check(KindOf(7, p + 2, b) == Kind.Rain || next.Wet == 0.0, "and dry in the period after (no jump)");
            // The drying is held inside one period whatever the balance says.
            Balance slow = b.Clone();
            slow.WeatherDryTime = 1e9;
            Check(At(t0 + 2.0 * l - 1.0, 7, slow).Wet < 0.1, "a drying longer than a period is held to it");

            // Its effects: less sight, a cooler body, a thicker fog, footsteps covered.
            Sky wet = Held(Kind.Rain, b);
            Sky clear = Held(Kind.Clear, b);
            Check(wet.Now == Kind.Rain && wet.Rain == 1.0 && wet.Wet == 1.0 && wet.Dust == 0.0, "a held rain");
            Near(SightIn(wet, b), b.WeatherRainSight, "rain: the sight left", 1e-9);
            Near(SightIn(clear, b), 1.0, "clear: all of it", 1e-9);
            Near(ThirstIn(wet, b), b.WeatherRainThirst, "rain: thirst slower", 1e-9);
            Near(FogIn(wet, 0.01, b), b.WeatherRainFog, "rain: its fog", 1e-9);
            Near(FogIn(clear, 0.01, b), 0.01, "clear: the map's own", 1e-9);
            Near(FogIn(Held(Kind.Storm, b), 0.01, b), b.WeatherStormFog, "a storm: its own fog as before", 1e-9);
            Near(HearingIn(wet, b), b.WeatherRainHearing, "rain: steps heard nearer", 1e-9);
            Near(SightIn(Held(Kind.Storm, b), b), SightFactor(1.0, b), "a storm: as before", 1e-9);

            // The enemy hears a runner 12 m behind a wall in the clear, not in the rain (15 m x 0.6 = 9 m).
            var wall = new Wall();
            var runner = new Ai.Contact();
            runner.Id = 2;
            runner.Position = new Vec3(0.0, 0.0, 12.0);
            runner.Speed = 5.6;
            runner.Sprinting = true;
            var noPatrol = new Vec3[0];
            var inClear = new Ai.Brain(3);
            inClear.Think(0.1, new Vec3(), new Vec3(0.0, 1.6, 0.0), 0.0, 1.0, false, new[] { runner }, noPatrol, wall);
            Check(inClear.Mode == Ai.State.Investigate, "clear: a sprinter 12 m off is heard");
            var inRain = new Ai.Brain(3);
            inRain.HearScale = HearingIn(wet, b);
            inRain.Think(0.1, new Vec3(), new Vec3(0.0, 1.6, 0.0), 0.0, 1.0, false, new[] { runner }, noPatrol, wall);
            Check(inRain.Mode == Ai.State.Patrol, "rain: not heard");
            var odd = new Ai.Brain(3);
            odd.HearScale = double.NaN;
            odd.Think(0.1, new Vec3(), new Vec3(0.0, 1.6, 0.0), 0.0, 1.0, false, new[] { runner }, noPatrol, wall);
            Check(odd.Mode == Ai.State.Investigate, "no number: hears as in the clear");
        }

        [Test]
        public void BallisticsScopeHold()
        {
            var north = new Vec3(0.0, 0.0, -1.0);
            // A rifle at 900 m/s set for 100 m, 300 m off in a 10 m/s wind blowing to the right (+X).
            Ballistics.Hold h = Ballistics.HoldFor(north, new Vec2(10.0, 0.0), 300.0, 1.0e-6, 900.0, 100.0);
            Near(h.DropM, Ballistics.DropAt(300.0, 900.0, 100.0), "the drop at the range");
            Near(h.ElevationMil, h.DropM / 300.0 * 1000.0, "hold over: the drop over the range, in mils", 1e-9);
            Check(h.ElevationMil > 1.0 && h.ElevationMil < 1.4, "about 1.2 mil high at 300 m");
            Near(h.DriftM, 0.9, "pushed 0.9 m right", 1e-9);
            Near(h.WindMil, -3.0, "so hold 3 mil left", 1e-9);
            Ballistics.Hold near50 = Ballistics.HoldFor(north, new Vec2(0.0, 0.0), 50.0, 1.0e-6, 900.0, 100.0);
            Check(near50.ElevationMil < 0.0, "before the zero the bullet is still rising: hold low");
            Ballistics.Hold atZero = Ballistics.HoldFor(north, new Vec2(0.0, 0.0), 100.0, 1.0e-6, 900.0, 100.0);
            Near(atZero.ElevationMil, 0.0, "at the zero: none", 1e-9);
            Ballistics.Hold head = Ballistics.HoldFor(north, new Vec2(0.0, 10.0), 300.0, 1.0e-6, 900.0, 100.0);
            Near(head.WindMil, 0.0, "a headwind or tailwind: no wind hold", 1e-9);
            // Up a 30 degree slope gravity pulls across the line less: hold less than level, and the
            // bullet's way (the server's Path) lands where the hold says.
            var up30 = new Vec3(0.0, Math.Sin(WowMath.Radians(30.0)), -Math.Cos(WowMath.Radians(30.0)));
            Ballistics.Hold slope = Ballistics.HoldFor(up30, new Vec2(0.0, 0.0), 300.0, 1.0e-6, 900.0, 100.0);
            Check(slope.ElevationMil > 0.0 && slope.ElevationMil < h.ElevationMil, "up a slope: less hold than level");
            List<Vec3> way = Ballistics.Path(new Vec3(), up30, new Vec2(0.0, 0.0), 300.0, 1.0e-6, 900.0, 100.0, 1);
            Vec3 aim = up30 * 300.0;
            Vec3 across = new Vec3(0.0, 1.0, 0.0) - up30 * up30.Y;
            across = across * (1.0 / across.Length());
            Near(-(way[way.Count - 1] - aim).Dot(across), slope.DropM, "the same drop as the server's way", 1e-9);
            Ballistics.Hold none = Ballistics.HoldFor(north, new Vec2(10.0, 0.0), double.NaN, 1.0e-6, 900.0, 100.0);
            Check(none.Range == 0.0 && none.ElevationMil == 0.0 && none.WindMil == 0.0, "no range: no reading");
        }
    }
}
