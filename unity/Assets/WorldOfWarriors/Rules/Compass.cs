// World of Warriors: the compass strip across the top of the screen (PROJECT_NOTES.md section 4's HUD; the
// Godot test bed's scenes/range/hud_compass.gd), the Unreal rules' Wow::Compass (WowCompass.h/.cpp),
// plain C#. The heading the view faces in the middle, ticks every 5 degrees, numbers every 15, the
// eight winds named, fading towards the ends; marks (objectives) at their bearing.
//
// Rules axes: north is -Z, east is +X; headings are degrees clockwise from north, 0 .. 360.
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Compass
    {
        public const double Span = 120.0;  // degrees the strip shows, centred on the heading

        static double Wrap360(double d)
        {
            if (!WowMath.IsFinite(d))
            {
                return 0.0;
            }
            double w = WowMath.CFmod(d, 360.0);
            return w < 0.0 ? w + 360.0 : w;
        }

        static readonly string[] WindKeys = { "compass.n", "compass.ne", "compass.e", "compass.se", "compass.s", "compass.sw", "compass.w", "compass.nw" };

        static string WindKeyOf(int d) => d % 45 == 0 ? WindKeys[(d / 45) % 8] : null;

        // The heading of a way (any length; level part only; straight up or down: 0).
        public static double HeadingOf(Vec3 forward)
        {
            if (!(Math.Sqrt(forward.X * forward.X + forward.Z * forward.Z) > 1e-9))
            {
                return 0.0;
            }
            return Wrap360(Math.Atan2(forward.X, -forward.Z) * 180.0 / WowMath.Pi);
        }

        // The bearing from `from` to `to` (level), and how far off the heading `h` it is (-180 .. 180).
        public static double BearingTo(Vec3 from, Vec3 to) => HeadingOf(to - from);

        public static double OffHeading(double h, double bearing)
        {
            double d = Wrap360(bearing) - Wrap360(h);
            if (d > 180.0)
            {
                d -= 360.0;
            }
            if (d <= -180.0)
            {
                d += 360.0;
            }
            return d;
        }

        public enum TickKind { Minor, Number, Wind, Cardinal }

        public struct Tick
        {
            public int Degrees;      // 0 .. 355
            public double Offset;    // degrees from the middle (-Span/2 .. Span/2)
            public TickKind Kind;
            public double Alpha;     // fades to 0 at the ends
            public string WindKey;   // the wind's string key (compass.n ... compass.nw), winds only (else null)
        }

        // The strip's ticks at heading `h`, left to right.
        public static List<Tick> Ticks(double h)
        {
            var o = new List<Tick>();
            h = Wrap360(h);
            double half = Span * 0.5;
            int first = (int)Math.Ceiling((h - half) / 5.0) * 5;
            for (int deg = first; deg <= h + half; deg += 5)
            {
                var t = new Tick { Kind = TickKind.Minor, Alpha = 1.0 };
                t.Degrees = (int)Wrap360(deg);
                t.Offset = deg - h;
                double a = WowMath.Clamp(1.0 - Math.Abs(t.Offset) / half, 0.0, 1.0);
                t.Alpha = a * a * (3.0 - 2.0 * a);
                if (t.Degrees % 90 == 0)
                {
                    t.Kind = TickKind.Cardinal;
                }
                else if (t.Degrees % 45 == 0)
                {
                    t.Kind = TickKind.Wind;
                }
                else if (t.Degrees % 15 == 0)
                {
                    t.Kind = TickKind.Number;
                }
                t.WindKey = WindKeyOf(t.Degrees);
                o.Add(t);
            }
            return o;
        }

        // Gunfire on the strip (as CoD Mobile marks it): an enemy heard firing `ageSeconds` ago,
        // `distance` metres off, shows at its bearing this strongly (0: not at all; beyond
        // GunfireShown seconds or GunfireHeard metres), stronger the nearer and the newer.
        public const double GunfireShown = 2.5;
        public const double GunfireHeard = 90.0;

        public static double GunfireStrength(double ageSeconds, double distance)
        {
            if (!WowMath.IsFinite(ageSeconds) || !WowMath.IsFinite(distance) || ageSeconds < 0.0 || ageSeconds > GunfireShown || distance > GunfireHeard)
            {
                return 0.0;
            }
            return (1.0 - ageSeconds / GunfireShown) * WowMath.Clamp(1.2 - Math.Max(0.0, distance) / GunfireHeard, 0.35, 1.0);
        }

        // Where a mark at `offset` degrees sits along a strip `width` wide (0 at the left edge), or
        // whether it is beyond the strip (then it is not drawn).
        public static bool Place(double offset, double width, out double x)
        {
            x = 0.0;
            if (!WowMath.IsFinite(offset) || Math.Abs(offset) > Span * 0.5)
            {
                return false;
            }
            x = width * 0.5 + offset * (width / Span);
            return true;
        }
    }
}
