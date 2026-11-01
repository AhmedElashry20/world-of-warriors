// World of Warriors: small math for the rules (the Unreal rules' WowMath.h), plain C#: no
// UnityEngine types, so the same code runs in the editor, a dedicated server and plain unit tests.
using System;

namespace Wow
{
    public struct Vec2
    {
        public double X;
        public double Y;

        public Vec2(double x, double y)
        {
            X = x;
            Y = y;
        }

        public double Length() => Math.Sqrt(X * X + Y * Y);
        public static Vec2 operator +(Vec2 a, Vec2 b) => new Vec2(a.X + b.X, a.Y + b.Y);
        public static Vec2 operator -(Vec2 a, Vec2 b) => new Vec2(a.X - b.X, a.Y - b.Y);
        public static Vec2 operator *(Vec2 a, double k) => new Vec2(a.X * k, a.Y * k);
    }

    public struct Vec3
    {
        public double X;
        public double Y;
        public double Z;

        public Vec3(double x, double y, double z)
        {
            X = x;
            Y = y;
            Z = z;
        }

        public double Dot(Vec3 o) => X * o.X + Y * o.Y + Z * o.Z;
        public double Length() => Math.Sqrt(Dot(this));
        public static Vec3 operator +(Vec3 a, Vec3 b) => new Vec3(a.X + b.X, a.Y + b.Y, a.Z + b.Z);
        public static Vec3 operator -(Vec3 a, Vec3 b) => new Vec3(a.X - b.X, a.Y - b.Y, a.Z - b.Z);
        public static Vec3 operator *(Vec3 a, double k) => new Vec3(a.X * k, a.Y * k, a.Z * k);
        public static Vec3 operator -(Vec3 a) => new Vec3(-a.X, -a.Y, -a.Z);

        public Vec3 Normalized()
        {
            double l = Length();
            return l > 0.0 ? this * (1.0 / l) : new Vec3();
        }

        public Vec3 Lerp(Vec3 to, double t) => this + (to - this) * t;

        // Moves towards `to` by at most `delta`.
        public Vec3 MoveToward(Vec3 to, double delta)
        {
            Vec3 d = to - this;
            double l = d.Length();
            return l <= delta || l < 1e-12 ? to : this + d * (delta / l);
        }

        public override string ToString() => $"({X:F3}, {Y:F3}, {Z:F3})";
    }

    public static class WowMath
    {
        public const double Pi = Math.PI;
        public const double Tau = 2.0 * Math.PI;

        public static double Clamp(double v, double lo, double hi) => Math.Min(Math.Max(v, lo), hi);
        public static double Lerp(double a, double b, double t) => a + (b - a) * t;
        public static double InverseLerp(double a, double b, double v) => (v - a) / (b - a);
        public static bool IsFinite(double v) => !double.IsNaN(v) && !double.IsInfinity(v);

        public static double PosMod(double v, double m)
        {
            // (0..m, as C++'s fmod then + m for a negative.)
            return v - m * Math.Floor(v / m);
        }

        public static double MoveToward(double from, double to, double delta) =>
            Math.Abs(to - from) <= delta ? to : from + (to > from ? delta : -delta);

        public static double Radians(double degrees) => degrees * Pi / 180.0;

        // `v` wrapped into [lo, hi) (C++'s fmod, made positive).
        public static double Wrap(double v, double lo, double hi)
        {
            double r = hi - lo;
            double w = CFmod(v - lo, r);
            if (w < 0.0)
            {
                w += r;
            }
            return lo + w;
        }

        // C/C++ fmod: the remainder with the sign of `a` (C#'s % on doubles is the same).
        public static double CFmod(double a, double b) => a % b;

        public static double LerpAngle(double from, double to, double t)
        {
            double d = CFmod(to - from, Tau);
            double shortest = CFmod(2.0 * d, Tau) - d;
            return from + shortest * t;
        }

        // `v` turned by `yaw` about +Y (Godot's Basis(Vector3.UP, yaw) * v).
        public static Vec3 RotateYaw(Vec3 v, double yaw)
        {
            double c = Math.Cos(yaw);
            double s = Math.Sin(yaw);
            return new Vec3(c * v.X + s * v.Z, v.Y, -s * v.X + c * v.Z);
        }

        // The unit look direction for yaw / pitch (radians): yaw 0, pitch 0 looks along -Z.
        public static Vec3 Direction(double yaw, double pitch) =>
            new Vec3(-Math.Sin(yaw) * Math.Cos(pitch), Math.Sin(pitch), -Math.Cos(yaw) * Math.Cos(pitch));

        // A fixed hash (SplitMix64) and FNV-1a over the string's UTF-8 bytes: the same numbers as the
        // C++ rules and on every machine, so server and shooter agree on every bullet.
        public static ulong Mix(ulong x)
        {
            unchecked
            {
                x += 0x9E3779B97F4A7C15UL;
                x = (x ^ (x >> 30)) * 0xBF58476D1CE4E5B9UL;
                x = (x ^ (x >> 27)) * 0x94D049BB133111EBUL;
                return x ^ (x >> 31);
            }
        }

        // C's atoi: leading white space, a sign, then the digits; 0 when there are none (saved files).
        public static int Atoi(string s)
        {
            if (s == null)
            {
                return 0;
            }
            int i = 0;
            while (i < s.Length && (s[i] == ' ' || (s[i] >= '\t' && s[i] <= '\r')))
            {
                ++i;
            }
            bool negative = false;
            if (i < s.Length && (s[i] == '+' || s[i] == '-'))
            {
                negative = s[i] == '-';
                ++i;
            }
            long v = 0;
            while (i < s.Length && s[i] >= '0' && s[i] <= '9')
            {
                v = Math.Min(v * 10 + (s[i] - '0'), 1L << 32);
                ++i;
            }
            v = negative ? -v : v;
            return (int)Math.Max(int.MinValue, Math.Min(int.MaxValue, v));
        }

        // C's strtod over the whole of `s` in the C locale (leading white space, a sign, digits, a
        // point, an exponent): false when anything is left over or there is no number. (Hexadecimal
        // floats and "inf" / "nan", which the C++ callers refuse as not finite anyway, are not read.)
        public static bool ParseDouble(string s, out double v)
        {
            v = 0.0;
            if (string.IsNullOrEmpty(s) || char.IsWhiteSpace(s[s.Length - 1]))
            {
                return false;
            }
            return double.TryParse(s, System.Globalization.NumberStyles.AllowLeadingWhite | System.Globalization.NumberStyles.AllowLeadingSign
                | System.Globalization.NumberStyles.AllowDecimalPoint | System.Globalization.NumberStyles.AllowExponent,
                System.Globalization.CultureInfo.InvariantCulture, out v);
        }

        public static ulong HashString(string s)
        {
            unchecked
            {
                ulong h = 1469598103934665603UL;
                foreach (byte c in System.Text.Encoding.UTF8.GetBytes(s ?? ""))
                {
                    h = (h ^ c) * 1099511628211UL;
                }
                return h;
            }
        }
    }

    // SplitMix64 (the C++ rules' Math::Random).
    public struct WowRandom
    {
        public ulong State;

        public WowRandom(ulong seed)
        {
            State = seed;
        }

        public ulong Next()
        {
            unchecked
            {
                State += 0x9E3779B97F4A7C15UL;
                ulong z = State;
                z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
                z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
                return z ^ (z >> 31);
            }
        }

        // [0, 1)
        public double Unit() => (Next() >> 11) * (1.0 / 9007199254740992.0);

        public double Range(double lo, double hi) => lo + (hi - lo) * Unit();
    }
}
