// World of Warriors: the air and the ground under a soldier's feet (PROJECT_NOTES.md section 4: wind,
// surfaces, slopes; section 3: sandstorms), the Unreal rules' Wow::Weather, Wow::Going and
// Wow::Ballistics (WowWeather.h/.cpp), plain C#.
//
// Weather: the calendar is cut into periods (Balance.WeatherPeriod seconds); each period is clear,
// dusty, a sandstorm or rain, picked by a hash of the world's seed and the period's number. So the
// server and every client know the weather from the clock alone, as they know the wind; the change
// from one period to the next is blended over WeatherBlend seconds. A seed of 0 is always clear (the
// team match: the same air for both sides every round).
//
// The dust (0 clear .. 1 a full storm) shortens the enemy's sight, holds the wind up to a storm's
// strength, makes a body thirstier and thickens the fog the client draws.
//
// Going: the ground and the wind together for one step: how fast (a factor on the gait's speed) and
// how hard (the effort: above 1 tires the body and costs a sprint more stamina), as the Godot test
// bed's player does (scenes/player/player.gd).
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Weather
    {
        public enum Kind { Clear, Dusty, Storm, Rain }

        public static string KindName(Kind k)
        {
            switch (k)
            {
                case Kind.Dusty: return "dusty";
                case Kind.Storm: return "storm";
                case Kind.Rain: return "rain";
                default: return "clear";
            }
        }

        // splitmix64: the same bits on every machine.
        static double WeatherHash01(uint seed, long period)
        {
            unchecked
            {
                ulong z = ((ulong)seed << 32) ^ (ulong)period ^ 0x9E3779B97F4A7C15UL;
                z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
                z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
                z ^= z >> 31;
                return (z >> 11) / 9007199254740992.0;  // [0, 1)
            }
        }

        static double Smooth(double t)
        {
            double c = WowMath.Clamp(t, 0.0, 1.0);
            return c * c * (3.0 - 2.0 * c);
        }

        // The period's weather (seed 0: always clear). Rain comes out of the clear share, so the
        // storms and the dust of a seed are where they always were.
        public static Kind KindOf(uint seed, long period, Balance b)
        {
            if (seed == 0)
            {
                return Kind.Clear;
            }
            double h = WeatherHash01(seed, period);
            double storm = WowMath.Clamp(b.WeatherStormChance, 0.0, 1.0);
            double dusty = WowMath.Clamp(b.WeatherDustyChance, 0.0, 1.0 - storm);
            double rain = WowMath.Clamp(b.WeatherRainChance, 0.0, 1.0 - storm - dusty);
            if (h < storm)
            {
                return Kind.Storm;
            }
            if (h < storm + dusty)
            {
                return Kind.Dusty;
            }
            return h < storm + dusty + rain ? Kind.Rain : Kind.Clear;
        }

        public static double DustOf(Kind k, Balance b)
        {
            switch (k)
            {
                case Kind.Storm: return 1.0;
                case Kind.Dusty: return WowMath.Clamp(b.WeatherDustyDust, 0.0, 1.0);
                default: return 0.0;
            }
        }

        // The rain of a kind (1 for rain, else 0).
        public static double RainOf(Kind k) => k == Kind.Rain ? 1.0 : 0.0;

        public struct Sky
        {
            public Kind Now;
            public Kind Was;     // the period before (still blending in its first WeatherBlend seconds)
            public Kind Next;    // the period after
            public double Dust;  // 0 .. 1
            public double Rain;  // 0 .. 1 (how hard it rains: blended as the dust)
            public double Wet;   // 0 .. 1 (how wet the ground is: soaks in the rain, dries after)
            public double NextIn;  // seconds until the next period
        }

        // A sky that is always `k` (the development option -WowWeather=): no blending, the ground as
        // wet as the weather leaves it.
        public static Sky Held(Kind k, Balance b)
        {
            var s = new Sky { Now = k, Was = k, Next = k };
            s.Dust = DustOf(k, b);
            s.Rain = RainOf(k);
            s.Wet = s.Rain;
            s.NextIn = Math.Max(60.0, b.WeatherPeriod);
            return s;
        }

        public static Sky At(double seconds, uint seed, Balance b)
        {
            var s = new Sky();
            double length = Math.Max(60.0, b.WeatherPeriod);
            if (!WowMath.IsFinite(seconds))
            {
                seconds = 0.0;
            }
            double p = Math.Floor(seconds / length);
            // Far beyond any calendar: held to the clear sky rather than overflowing the period's number.
            if (Math.Abs(p) > 1e15)
            {
                s.NextIn = length;
                return s;
            }
            long period = (long)p;
            double into = seconds - p * length;
            s.Now = KindOf(seed, period, b);
            s.Was = KindOf(seed, period - 1, b);
            s.Next = KindOf(seed, period + 1, b);
            s.NextIn = length - into;
            double blend = Math.Min(Math.Max(1.0, b.WeatherBlend), length);
            double mix = Smooth(into / blend);
            s.Dust = WowMath.Lerp(DustOf(s.Was, b), DustOf(s.Now, b), mix);
            s.Rain = WowMath.Lerp(RainOf(s.Was), RainOf(s.Now), mix);
            // The ground: soaking while it rains (from as wet as the period before left it), drying
            // after. The drying is held to one period, so only the period before matters.
            double wetTime = WowMath.Clamp(b.WeatherWetTime, 1.0, length);  // soaked within its period
            double dryTime = WowMath.Clamp(b.WeatherDryTime, 1.0, Math.Max(1.0, length - blend * 0.5));
            if (s.Now == Kind.Rain)
            {
                double carried = s.Was == Kind.Rain ? 1.0 : 0.0;
                s.Wet = Math.Min(1.0, carried + into / wetTime);
            }
            else if (s.Was == Kind.Rain)
            {
                // The rain fades over the blend: the drying starts as it stops.
                s.Wet = Math.Max(0.0, 1.0 - Math.Max(0.0, into - blend * 0.5) / dryTime);
            }
            return s;
        }

        // The share of the enemy's sight left in this dust (1 clear, WeatherStormSight in a full storm).
        public static double SightFactor(double dust, Balance b)
        {
            double d = WowMath.Clamp(dust, 0.0, 1.0);
            return 1.0 - d * (1.0 - WowMath.Clamp(b.WeatherStormSight, 0.0, 1.0));
        }

        // The wind in this dust: no weaker than dust x WeatherStormWind m/s (its direction kept).
        public static Vec2 WindIn(Vec2 baseWind, double dust, Balance b)
        {
            double floor = WowMath.Clamp(dust, 0.0, 1.0) * Math.Max(0.0, b.WeatherStormWind);
            double speed = baseWind.Length();
            if (speed >= floor || speed < 1e-6)
            {
                return baseWind;
            }
            return baseWind * (floor / speed);
        }

        // Thirst's rate in this dust (1 clear .. WeatherStormThirst).
        public static double ThirstFactor(double dust, Balance b) =>
            1.0 + WowMath.Clamp(dust, 0.0, 1.0) * (Math.Max(1.0, b.WeatherStormThirst) - 1.0);

        // The fog's density the client draws: the map's own (`clearDensity`, the art's clear air)
        // thickening to WeatherStormFog in a full storm (never thinner than the map's).
        public static double FogDensity(double dust, double clearDensity, Balance b)
        {
            double clear = WowMath.IsFinite(clearDensity) ? Math.Max(0.0, clearDensity) : 0.0;
            return WowMath.Lerp(clear, Math.Max(clear, b.WeatherStormFog), WowMath.Clamp(dust, 0.0, 1.0));
        }

        // The whole sky's air together (dust and rain): the sight left, thirst's rate, the fog's
        // density (the thicker of the dust's and the rain's), the share of footsteps heard.
        public static double SightIn(Sky s, Balance b)
        {
            double r = WowMath.Clamp(s.Rain, 0.0, 1.0);
            return SightFactor(s.Dust, b) * WowMath.Lerp(1.0, WowMath.Clamp(b.WeatherRainSight, 0.0, 1.0), r);
        }

        public static double ThirstIn(Sky s, Balance b)
        {
            double r = WowMath.Clamp(s.Rain, 0.0, 1.0);
            return ThirstFactor(s.Dust, b) * WowMath.Lerp(1.0, WowMath.Clamp(b.WeatherRainThirst, 0.5, 1.0), r);
        }

        public static double FogIn(Sky s, double clearDensity, Balance b)
        {
            double dust = FogDensity(s.Dust, clearDensity, b);
            double clear = WowMath.IsFinite(clearDensity) ? Math.Max(0.0, clearDensity) : 0.0;
            double rain = WowMath.Lerp(clear, Math.Max(clear, b.WeatherRainFog), WowMath.Clamp(s.Rain, 0.0, 1.0));
            return Math.Max(dust, rain);
        }

        public static double HearingIn(Sky s, Balance b) =>
            WowMath.Lerp(1.0, WowMath.Clamp(b.WeatherRainHearing, 0.0, 1.0), WowMath.Clamp(s.Rain, 0.0, 1.0));

        // The light of the sky at an hour of the day: the sun, up from NightEndHour to NightStartHour
        // (the needs' night), at most SunHighest degrees at midday, across the sky from the east (-90
        // degrees from its midday bearing) to the west (+90); full light from SunFullAbove degrees up,
        // none on the horizon. In the twilight (the sun less than 6 degrees down) the light is out;
        // deeper in the night the light is the moon's, SunMoonHeight up, opposite the sun, at
        // SunNightLight (rising to it as the twilight ends). Dust halves it in a full storm.
        public struct SunAt
        {
            public double Elevation;     // where the light comes from: degrees above the horizon
            public double Azimuth;       // degrees from the sun's midday bearing
            public double Light;         // the share of the map's sunlight, 0 .. 1
            public bool Moon;            // the night's light, not the sun's
            public double SunElevation;  // the sun itself (below the horizon at night)
        }

        public static SunAt Sun(double hour, double dust, Balance b)
        {
            var s = new SunAt { Light = 1.0 };
            double h = WowMath.IsFinite(hour) ? WowMath.CFmod(WowMath.CFmod(hour, 24.0) + 24.0, 24.0) : 12.0;
            double rise = WowMath.Clamp(b.NightEndHour, 0.0, 23.0);
            double set = WowMath.Clamp(b.NightStartHour, rise + 1.0, 24.0);
            double day = set - rise;
            double sunAzimuth;
            if (h >= rise && h <= set)
            {
                double f = (h - rise) / day;
                s.SunElevation = b.SunHighest * Math.Sin(WowMath.Pi * f);
                sunAzimuth = (f - 0.5) * 180.0;
            }
            else
            {
                double f = (h > set ? h - set : h + 24.0 - set) / (24.0 - day);
                s.SunElevation = -b.SunLowest * Math.Sin(WowMath.Pi * f);
                sunAzimuth = 90.0 + f * 180.0;  // round under the world, east again by morning
            }
            double air = 1.0 - 0.5 * WowMath.Clamp(dust, 0.0, 1.0);
            if (s.SunElevation >= -6.0)
            {
                s.Elevation = s.SunElevation;
                s.Azimuth = sunAzimuth;
                s.Light = WowMath.Clamp(s.SunElevation / Math.Max(0.1, b.SunFullAbove), 0.0, 1.0) * air;
            }
            else
            {
                s.Moon = true;
                s.Elevation = WowMath.Clamp(b.SunMoonHeight, 5.0, 90.0);
                s.Azimuth = sunAzimuth - 180.0;
                s.Light = WowMath.Clamp(b.SunNightLight, 0.0, 1.0) * WowMath.Clamp((-6.0 - s.SunElevation) / 6.0, 0.0, 1.0) * air;
            }
            // Never straight up (a light pointing straight down has no bearing to compare).
            s.Elevation = Math.Min(s.Elevation, 89.0);
            while (s.Azimuth > 180.0)
            {
                s.Azimuth -= 360.0;
            }
            while (s.Azimuth <= -180.0)
            {
                s.Azimuth += 360.0;
            }
            return s;
        }
    }

    // The ground and the wind together for one step (the C++ Wow::Going and Wow::GoingFor).
    public struct Going
    {
        public double Speed;   // on the gait's speed
        public double Effort;  // 1 easy going

        // One step on `surface` with `grade` (Terrain.Grade) moving along `moveDir` (any length:
        // under 0.05 is standing, which is easy) in wind `w` (m/s).
        public static Going For(string surface, double grade, Vec3 moveDir, Vec2 w, Balance b)
        {
            var g = new Going { Speed = 1.0, Effort = 1.0 };
            if (Math.Sqrt(moveDir.X * moveDir.X + moveDir.Z * moveDir.Z) < 0.05)
            {
                return g;
            }
            g.Speed = Terrain.SpeedFactor(surface, grade, b) * Wind.MoveFactor(moveDir, w, b);
            g.Effort = Terrain.Effort(surface, grade, b) * Wind.Effort(moveDir, w, b);
            return g;
        }
    }

    public static class Ballistics
    {
        static double Hypot(double a, double b) => Math.Sqrt(a * a + b * b);

        // The level right of a way (rules axes: yaw 0 looks along -Z, +X is right), unit; none for
        // straight up.
        static bool LevelRight(Vec3 dir, out Vec3 right)
        {
            right = new Vec3();
            double len = Hypot(dir.X, dir.Z);
            if (!(len > 1e-6))
            {
                return false;
            }
            right = new Vec3(-dir.Z / len, 0.0, dir.X / len);
            return true;
        }

        // The wind's sideways push on a bullet (PROJECT_NOTES.md section 3: long-range drift): Didion's
        // lag-time form with the lag growing as the square of the range, so it drifts DriftK x
        // crosswind x d^2 metres at d metres (a rifle round, 1e-6: 0.9 m at 300 m in a 10 m/s
        // crosswind; 1 cm at 30 m). The crosswind is the wind across the shot, level; the drift is
        // level too.
        public static double DriftAt(Vec3 dir, Vec2 wind, double distance, double driftK)
        {
            if (!WowMath.IsFinite(distance) || distance <= 0.0 || !WowMath.IsFinite(driftK) || driftK <= 0.0 || !LevelRight(dir, out Vec3 right)
                || !WowMath.IsFinite(wind.X) || !WowMath.IsFinite(wind.Y))
            {
                return 0.0;
            }
            double cross = wind.X * right.X + wind.Y * right.Z;
            return cross * driftK * distance * distance;
        }

        // The way to aim a straight hit test so it meets what the drifting bullet would at
        // `distance` (the angle that drift is from there; at most 3 degrees).
        public static Vec3 Drifted(Vec3 dir, Vec2 wind, double distance, double driftK)
        {
            double side = DriftAt(dir, wind, distance, driftK);
            if (side == 0.0 || !LevelRight(dir, out Vec3 right))
            {
                return dir;
            }
            double angle = WowMath.Clamp(side / distance, -0.05, 0.05);
            Vec3 turned = dir + right * (angle * dir.Length());
            double len = turned.Length();
            return len > 0.0 ? turned * (dir.Length() / len) : dir;
        }

        // The drop at `distance` below the line of sight, for a round leaving at `muzzleSpeed` from
        // sights set for `zeroRange` (gravity `g`): 0.5 g / v^2 x (d^2 - d x zero), so a little high
        // before the zero, on it at the zero, below after (a rifle at 900 m/s set for 100 m: 36 cm low
        // at 300 m). (Flight at the muzzle's speed: no drag.)
        public static double DropAt(double distance, double muzzleSpeed, double zeroRange, double g = 9.8)
        {
            if (!WowMath.IsFinite(distance) || distance <= 0.0 || !WowMath.IsFinite(muzzleSpeed) || muzzleSpeed < 1.0 || !WowMath.IsFinite(zeroRange)
                || zeroRange < 0.0 || !WowMath.IsFinite(g))
            {
                return 0.0;
            }
            return 0.5 * g / (muzzleSpeed * muzzleSpeed) * (distance * distance - distance * zeroRange);
        }

        // The way to aim a straight hit test so it meets what the falling bullet would at `distance`
        // (at most 3 degrees).
        public static Vec3 Dropped(Vec3 dir, double distance, double muzzleSpeed, double zeroRange, double g = 9.8)
        {
            double drop = DropAt(distance, muzzleSpeed, zeroRange, g);
            double len = dir.Length();
            if (drop == 0.0 || !(len > 0.0))
            {
                return dir;
            }
            // Turned down (a drop) or up (high before the zero) about the level right: the pitch less the angle.
            double angle = WowMath.Clamp(drop / distance, -0.05, 0.05);
            double level = Hypot(dir.X, dir.Z);
            double pitch = Math.Atan2(dir.Y, level) - angle;
            if (!(level > 1e-6))
            {
                return dir;  // straight up or down: no level to fall from
            }
            double c = Math.Cos(pitch);
            return new Vec3(dir.X / level * c, Math.Sin(pitch), dir.Z / level * c) * len;
        }

        // Where the bullet is at `d` metres along the aimed unit line `u` from `eye`.
        static Vec3 BulletAt(Vec3 eye, Vec3 u, Vec2 wind, double d, double driftK, double muzzleSpeed, double zeroRange)
        {
            Vec3 p = eye + u * d;
            if (LevelRight(u, out Vec3 right))
            {
                p = p + right * DriftAt(u, wind, d, driftK);
                // Down across the line: the world's up less its share along the line, unit.
                var up = new Vec3(0.0, 1.0, 0.0);
                Vec3 across = up - u * u.Dot(up);
                double len = across.Length();
                if (len > 1e-6)
                {
                    across = across * (1.0 / len);
                    // Gravity across the line is cos(pitch) of it; the sights' lift (the zero) is not gravity's.
                    double cosPitch = Hypot(u.X, u.Z);
                    double lift = DropAt(d, muzzleSpeed, zeroRange) - DropAt(d, muzzleSpeed, 0.0);  // the zero's term, negative
                    p = p - across * (DropAt(d, muzzleSpeed, 0.0) * cosPitch + lift);
                }
            }
            return p;
        }

        // The bullet's way itself, as points from the eye: at distance d along the aimed line, pushed
        // DriftAt(d) downwind and DropAt(d) x cos(pitch) below the line (the rifleman's rule: gravity
        // across the line of sight). `segments`+1 points out to `range` (0 a straight line: two
        // points). A shot is tested segment by segment, so it meets what the curved bullet meets.
        public static List<Vec3> Path(Vec3 eye, Vec3 dir, Vec2 wind, double range, double driftK, double muzzleSpeed, double zeroRange, int segments)
        {
            var o = new List<Vec3>();
            double len = dir.Length();
            if (!(len > 0.0) || !WowMath.IsFinite(range) || range <= 0.0)
            {
                o.Add(eye);
                return o;
            }
            Vec3 u = dir * (1.0 / len);
            int n = Math.Max(1, Math.Min(segments, 32));
            o.Add(eye);
            for (int i = 1; i <= n; ++i)
            {
                double d = range * i / n;
                o.Add(segments <= 0 ? eye + u * d : BulletAt(eye, u, wind, d, driftK, muzzleSpeed, zeroRange));
            }
            return o;
        }

        // How far the bullet strays from the aimed line at most over `range` (to tell whether to bother).
        public static double MostStray(Vec3 dir, Vec2 wind, double range, double driftK, double muzzleSpeed, double zeroRange)
        {
            if (!WowMath.IsFinite(range) || range <= 0.0)
            {
                return 0.0;
            }
            double side = Math.Abs(DriftAt(dir, wind, range, driftK));
            // The drop's largest either way: at the far end, or the rise's top at half the zero.
            double fall = Math.Max(Math.Abs(DropAt(range, muzzleSpeed, zeroRange)), Math.Abs(DropAt(Math.Min(range, zeroRange * 0.5), muzzleSpeed, zeroRange)));
            return side + fall;
        }

        // Where to aim so the bullet meets `target` from `eye` (the inverse, for bots): the target
        // raised by the drop and moved against the drift at its distance.
        public static Vec3 AimFor(Vec3 eye, Vec3 target, Vec2 wind, double driftK, double muzzleSpeed, double zeroRange)
        {
            Vec3 to = target - eye;
            double d = to.Length();
            if (!(d > 0.0))
            {
                return target;
            }
            // Where a bullet aimed straight at it would go, and the target moved the other way by as much.
            Vec3 lands = BulletAt(eye, to * (1.0 / d), wind, d, driftK, muzzleSpeed, zeroRange);
            return target + (target - lands);
        }

        // The scope's reading for a shot along `dir` at something `range` metres off: how far to hold
        // over and into the wind, in milliradians, as a marksman's scope shows it. Elevation positive:
        // hold high; negative: low. Wind positive: hold right (the wind pushes left). Taken as the
        // server takes the shot (Path), so it holds on a slope too.
        public struct Hold
        {
            public double Range;   // metres
            public double DropM;   // below the line of sight, metres (negative: above)
            public double DriftM;  // to the right, metres
            public double ElevationMil;
            public double WindMil;
        }

        public static Hold HoldFor(Vec3 dir, Vec2 wind, double range, double driftK, double muzzleSpeed, double zeroRange)
        {
            var h = new Hold();
            if (!WowMath.IsFinite(range) || range <= 0.0)
            {
                return h;
            }
            h.Range = range;
            double len = dir.Length();
            if (!(len > 0.0) || !LevelRight(dir, out Vec3 right))
            {
                h.DropM = DropAt(range, muzzleSpeed, zeroRange);
                h.ElevationMil = h.DropM / range * 1000.0;
                return h;  // straight up or down: no level, no drift
            }
            Vec3 u = dir * (1.0 / len);
            Vec3 off = BulletAt(new Vec3(), u, wind, range, driftK, muzzleSpeed, zeroRange) - u * range;
            Vec3 across = new Vec3(0.0, 1.0, 0.0) - u * u.Y;
            double acrossLen = across.Length();
            across = acrossLen > 1e-9 ? across * (1.0 / acrossLen) : new Vec3(0.0, 1.0, 0.0);
            h.DropM = -off.Dot(across);
            h.DriftM = off.Dot(right);
            h.ElevationMil = h.DropM / range * 1000.0;
            h.WindMil = -h.DriftM / range * 1000.0;
            return h;
        }
    }
}
