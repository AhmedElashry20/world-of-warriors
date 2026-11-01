// The compass strip in Unity: headings clockwise from north (-Z), bearings to marks, the ticks across
// the strip (as the Godot test bed's hud_compass.gd draws them), gunfire marks. The same checks as
// the Unreal rules' unreal/RulesTests/compass_tests.cpp, the same numbers and check messages. Plain
// NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using NUnit.Framework;

namespace Wow.Tests
{
    public class CompassTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        [Test]
        public void CompassHeadingsAndBearings()
        {
            Near(Compass.HeadingOf(new Vec3(0.0, 0.0, -1.0)), 0.0, "facing -Z: north", 1e-9);
            Near(Compass.HeadingOf(new Vec3(1.0, 0.0, 0.0)), 90.0, "facing +X: east", 1e-9);
            Near(Compass.HeadingOf(new Vec3(0.0, 0.0, 1.0)), 180.0, "south", 1e-9);
            Near(Compass.HeadingOf(new Vec3(-1.0, 0.0, 0.0)), 270.0, "west", 1e-9);
            Near(Compass.HeadingOf(new Vec3(1.0, -5.0, -1.0)), 45.0, "looking down does not change it", 1e-9);
            Near(Compass.HeadingOf(new Vec3(0.0, 1.0, 0.0)), 0.0, "straight up: north", 1e-9);
            // The rules' yaw turns left (counter-clockwise from above): a quarter turn left faces west.
            Near(Compass.HeadingOf(WowMath.Direction(WowMath.Pi * 0.5, 0.0)), 270.0, "yaw +90 degrees: west", 1e-6);
            Near(Compass.BearingTo(new Vec3(10.0, 0.0, 10.0), new Vec3(20.0, 3.0, 0.0)), 45.0, "a mark north-east", 1e-9);
            Near(Compass.OffHeading(350.0, 10.0), 20.0, "across north: 20 to the right", 1e-9);
            Near(Compass.OffHeading(10.0, 350.0), -20.0, "and 20 to the left", 1e-9);
            Near(Compass.OffHeading(0.0, 180.0), 180.0, "behind", 1e-9);
            Check(WowMath.IsFinite(Compass.OffHeading(double.NaN, 10.0)), "no number: still a number");
        }

        [Test]
        public void CompassTicks()
        {
            var t = Compass.Ticks(0.0);
            Check(t.Count == 25, "120 degrees in 5s: 25 ticks");
            Check(t[0].Offset == -60.0 && t[t.Count - 1].Offset == 60.0, "from -60 to +60");
            Compass.Tick mid = t[12];
            Check(mid.Degrees == 0 && mid.Kind == Compass.TickKind.Cardinal && mid.WindKey == "compass.n", "north in the middle, named");
            Near(mid.Alpha, 1.0, "full in the middle", 1e-9);
            Near(t[0].Alpha, 0.0, "faded at the ends", 1e-9);
            Check(t[0].Degrees == 300 && t[t.Count - 1].Degrees == 60, "wrapped: 300 on the left, 60 on the right");
            bool ne = false;
            bool number = false;
            foreach (var k in t)
            {
                ne = ne || (k.Degrees == 45 && k.Kind == Compass.TickKind.Wind && k.WindKey == "compass.ne");
                number = number || (k.Degrees == 15 && k.Kind == Compass.TickKind.Number && k.WindKey == null);
            }
            Check(ne && number, "45 is a named wind, 15 a number");
            var u = Compass.Ticks(93.0);
            Check(u[0].Offset >= -60.0 && u[u.Count - 1].Offset <= 60.0 && u[0].Degrees % 5 == 0, "an odd heading: ticks on the 5s within the span");
            Check(Compass.Place(0.0, 440.0, out double x) && x == 220.0, "the heading in the middle");
            Check(Compass.Place(60.0, 440.0, out x) && x == 440.0, "the right edge");
            Check(!Compass.Place(61.0, 440.0, out x), "beyond: not drawn");
        }

        [Test]
        public void CompassGunfire()
        {
            Near(Compass.GunfireStrength(0.0, 10.0), 1.0, "a shot just now, near: full", 1e-9);
            Near(Compass.GunfireStrength(1.25, 10.0), 0.5, "half its time later: half", 1e-9);
            Check(Compass.GunfireStrength(2.6, 10.0) == 0.0, "after 2.5 s: gone");
            Check(Compass.GunfireStrength(0.0, 91.0) == 0.0, "beyond 90 m: not heard");
            Near(Compass.GunfireStrength(0.0, 90.0), 0.35, "at the edge of hearing: faint, not gone", 1e-9);
            Check(Compass.GunfireStrength(0.0, 30.0) > Compass.GunfireStrength(0.0, 60.0), "nearer: stronger");
            Check(Compass.GunfireStrength(-1.0, 10.0) == 0.0 && Compass.GunfireStrength(double.NaN, 10.0) == 0.0, "nonsense: nothing");
        }
    }
}
