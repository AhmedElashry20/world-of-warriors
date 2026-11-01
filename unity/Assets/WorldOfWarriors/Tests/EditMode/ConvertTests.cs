// The axis conversion of the Unreal adapter (Core/WowConvert.h), checked as the Unreal rules'
// unreal/RulesTests/convert_tests.cpp does, without an engine: the same formulas over plain structs
// (Unreal's FVector is X forward, Y right, Z up, centimetres), the same numbers and check messages.
// Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using NUnit.Framework;

namespace Wow.Tests
{
    public class ConvertTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        struct UVec
        {
            public double X, Y, Z;

            public UVec(double x, double y, double z)
            {
                X = x;
                Y = y;
                Z = z;
            }
        }

        static UVec ToUnreal(Vec3 v) => new UVec(-v.Z * 100.0, v.X * 100.0, v.Y * 100.0);
        static Vec3 ToRules(UVec v) => new Vec3(v.Y / 100.0, v.Z / 100.0, -v.X / 100.0);
        static double YawToUnreal(double rulesYaw) => -rulesYaw * 180.0 / WowMath.Pi;

        // As C++'s std::to_string(double): six decimals.
        static string ToStr(double v) => v.ToString("F6", System.Globalization.CultureInfo.InvariantCulture);

        [Test]
        public void ConvertAxes()
        {
            // Looking along the rules' yaw 0 (-Z) is Unreal's yaw 0 (+X).
            UVec ahead = ToUnreal(WowMath.Direction(0.0, 0.0));
            Near(ahead.X, 100.0, "rules ahead is Unreal +X");
            Near(ahead.Y, 0.0, "no sideways part");
            // The rules' +X (right at yaw 0) is Unreal's +Y (right).
            Near(ToUnreal(new Vec3(1.0, 0.0, 0.0)).Y, 100.0, "right is right");
            Near(ToUnreal(new Vec3(0.0, 1.0, 0.0)).Z, 100.0, "up is up");
            // A yaw turn: the rules' direction at yaw a matches Unreal's forward at -a degrees.
            foreach (double a in new[] { 0.3, 1.2, -2.0 })
            {
                UVec d = ToUnreal(WowMath.Direction(a, 0.0));
                double u = YawToUnreal(a) * WowMath.Pi / 180.0;
                Near(d.X / 100.0, Math.Cos(u), "forward x at yaw " + ToStr(a));
                Near(d.Y / 100.0, Math.Sin(u), "forward y at yaw " + ToStr(a));
            }
            var p = new Vec3(1.5, -2.0, 7.25);
            Vec3 back = ToRules(ToUnreal(p));
            Check(Math.Abs(back.X - p.X) < 1e-12 && Math.Abs(back.Y - p.Y) < 1e-12 && Math.Abs(back.Z - p.Z) < 1e-12, "a round trip is exact");
        }

        [Test]
        public void ConvertGroundAndAreas()
        {
            // A point on the ground: Unreal (X forward, Y right) cm -> the rules' {x, z} m and back.
            var u = new UVec(300.0, -150.0, 0.0);
            Vec3 r = ToRules(u);
            var g = new Vec2(u.Y / 100.0, -u.X / 100.0);
            Near(g.X, r.X, "ground x is the rules' x");
            Near(g.Y, r.Z, "ground y is the rules' z");
            // An Unreal box X 100..500, Y -200..600 -> a rectangle x -2..6, z -5..-1.
            const double minX = 100, maxX = 500, minY = -200, maxY = 600;
            double rx = minY / 100.0, ry = -maxX / 100.0, rw = (maxY - minY) / 100.0, rh = (maxX - minX) / 100.0;
            Near(rx, -2.0, "left edge");
            Near(ry, -5.0, "far edge");
            Near(rx + rw, 6.0, "right edge");
            Near(ry + rh, -1.0, "near edge");
            // Every corner of the box lands inside the rectangle.
            foreach (UVec c in new[] { new UVec(minX, minY, 0), new UVec(maxX, maxY, 0), new UVec(minX, maxY, 0), new UVec(maxX, minY, 0) })
            {
                Vec3 q = ToRules(c);
                Check(q.X >= rx - 1e-9 && q.X <= rx + rw + 1e-9 && q.Z >= ry - 1e-9 && q.Z <= ry + rh + 1e-9, "a corner is inside");
            }
        }
    }
}
