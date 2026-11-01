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
    }

    public static class WowMath
    {
        public const double Tau = 6.283185307179586;

        public static double Clamp(double v, double lo, double hi) => Math.Min(Math.Max(v, lo), hi);
        public static double Lerp(double a, double b, double t) => a + (b - a) * t;
        public static double InverseLerp(double a, double b, double v) => (v - a) / (b - a);
        public static bool IsFinite(double v) => !double.IsNaN(v) && !double.IsInfinity(v);

        public static double PosMod(double v, double m)
        {
            // (0..m, as C++'s fmod then + m for a negative.)
            return v - m * Math.Floor(v / m);
        }
    }
}
