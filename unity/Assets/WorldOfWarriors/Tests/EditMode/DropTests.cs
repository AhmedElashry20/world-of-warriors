// The combat operation's drop in Unity: the plane crosses the area through its middle, high up;
// jumping keeps a little of its speed; the free fall glides or dives with the look; the parachute
// opens by itself low down or on Jump under its earliest height; under it the fall is slow and
// steered. The same checks as the Unreal rules' unreal/RulesTests/drop_tests.cpp, the same numbers
// and check messages. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using NUnit.Framework;
using static Wow.Drop;

namespace Wow.Tests
{
    public class DropTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        static double Hypot(double a, double b) => Math.Sqrt(a * a + b * b);

        [Test]
        public void DropPlanePath()
        {
            var area = new Rect(-180.0, -120.0, 360.0, 240.0);
            bool Outside(Vec3 p) => p.X < area.X - 1.0 || p.X > area.X + area.W + 1.0 || p.Z < area.Y - 1.0 || p.Z > area.Y + area.H + 1.0;
            for (ulong seed = 1; seed <= 50; ++seed)
            {
                Flight f = Flight.For(area, 2.0, seed);
                Near(f.From.Y, 222.0, "220 m over the ground", 1e-9);
                Near(f.Velocity.Length(), PlaneSpeed, "at the plane's speed", 1e-9);
                Check(f.Velocity.Y == 0.0, "level");
                // The middle of the path is near the middle of the area.
                Vec3 mid = f.At(f.Duration * 0.5);
                Check(Hypot(mid.X - 0.0, mid.Z - 0.0) <= 0.15 * Hypot(360.0, 240.0) * 0.5 + 1e-6, "through the middle");
                // It starts and ends outside the area.
                Check(Outside(f.At(0.0)) && Outside(f.At(f.Duration)), "from outside to outside");
                Near(f.Share(f.Duration), 1.0, "share 1 at the far end", 1e-12);
                double j = BotJumpShare(seed);
                Check(j >= BotJumpFirst && j <= BotJumpLast, "bots jump along the middle of the path");
            }
            Flight a = Flight.For(area, 0.0, 7);
            Flight b = Flight.For(area, 0.0, 7);
            Flight c = Flight.For(area, 0.0, 8);
            Check(a.From.X == b.From.X && a.Velocity.Z == b.Velocity.Z, "the same round, the same path (every machine agrees)");
            Check(a.Velocity.X != c.Velocity.X, "another round, another direction");
        }

        [Test]
        public void DropLeaveAndFall()
        {
            var i = new Input();
            var planeV = new Vec3(32.0, 0.0, 0.0);
            StepResult r = Step(Phase.Plane, planeV, i, 220.0, 9.8, 1.0 / 60.0, planeV);
            Check(r.Next == Phase.Plane && r.Velocity.X == 32.0, "aboard: carried along");
            i.Buttons = Input.Jump;
            r = Step(Phase.Plane, planeV, i, 220.0, 9.8, 1.0 / 60.0, planeV);
            Check(r.Next == Phase.FreeFall, "jump: out");
            Near(r.Velocity.X, 8.0, "a quarter of the plane's speed", 1e-9);
            // Falling looking level vs straight down, for 6 s.
            Vec3 Fall(double pitch, Vec2 move)
            {
                var f = new Input();
                f.Pitch = pitch;
                f.Move = move;
                var v = new Vec3();
                for (int t = 0; t < 360; ++t)
                {
                    v = Step(Phase.FreeFall, v, f, 1000.0, 9.8, 1.0 / 60.0).Velocity;
                }
                return v;
            }
            Vec3 level = Fall(0.0, new Vec2(0.0, -1.0));
            Vec3 dive = Fall(-1.4, new Vec2(0.0, -1.0));
            Near(level.Y, -FallSlow, "level: falls at the slow speed", 1e-6);
            Near(dive.Y, -FallFast, "diving: the fast one", 1e-6);
            Near(level.Z, -GlideLevel, "level: glides forward fast", 1e-6);
            Near(dive.Z, -GlideDiving, "diving: less across", 1e-6);
            Near(Fall(-0.6, new Vec2(0.0, 0.0)).Y, -(FallSlow + FallFast) * 0.5, "half a dive: half way", 1e-6);
        }

        [Test]
        public void DropParachuteOpens()
        {
            var i = new Input();
            var v = new Vec3(0.0, -40.0, -10.0);
            Check(Step(Phase.FreeFall, v, i, 160.0, 9.8, 0.016).Next == Phase.FreeFall, "high up: still falling");
            i.Buttons = Input.Jump;
            Check(Step(Phase.FreeFall, v, i, 160.0, 9.8, 0.016).Next == Phase.FreeFall, "jump over 150 m: too high to open");
            StepResult early = Step(Phase.FreeFall, v, i, 149.0, 9.8, 0.016);
            Check(early.Next == Phase.Chute, "jump under 150 m: it opens");
            Near(early.Velocity.Y, -ChuteFall, "braked to the parachute's fall", 1e-9);
            i.Buttons = 0;
            Check(Step(Phase.FreeFall, v, i, 55.0, 9.8, 0.016).Next == Phase.Chute, "55 m: it opens by itself");
            // Under the parachute: steered, slow.
            i.Move = new Vec2(1.0, 0.0);
            Vec3 c = early.Velocity;
            for (int t = 0; t < 300; ++t)
            {
                StepResult s = Step(Phase.Chute, c, i, 40.0, 9.8, 1.0 / 60.0);
                Check(s.Next == Phase.Chute, "until landing");
                c = s.Velocity;
            }
            Near(c.Y, -ChuteFall, "falls at 5.5 m/s", 1e-9);
            Near(c.X, ChuteSpeed, "steered right at 7 m/s", 1e-6);
            Check(Math.Abs(c.Z) < 1e-6, "the forward speed bled off");
            Check(Step(Phase.Ground, new Vec3(1.0, 0.0, 0.0), i, 0.0, 9.8, 0.016).Velocity.X == 1.0, "on the ground: nothing changes");
            Check(HandsBusy(Phase.Chute) && HandsBusy(Phase.FreeFall) && HandsBusy(Phase.Plane) && !HandsBusy(Phase.Ground),
                "no weapon until landed");
            // From 220 m it takes a while, as in PUBG, but not too long.
            var down = new Input();
            down.Pitch = -1.4;
            double h = 220.0;
            var vel = new Vec3();
            Phase p = Phase.FreeFall;
            double time = 0.0;
            while (h > 0.0 && time < 120.0)
            {
                StepResult s = Step(p, vel, down, h, 9.8, 1.0 / 60.0);
                p = s.Next;
                vel = s.Velocity;
                h += vel.Y / 60.0;
                time += 1.0 / 60.0;
            }
            Check(time > 12.0 && time < 25.0, "a diving drop takes 12-25 s to the ground");
        }

        [Test]
        public void DropWishFormMatches()
        {
            var i = new Input();
            i.Move = new Vec2(0.6, -0.8);
            i.Yaw = 0.7;
            i.Pitch = -0.5;
            var v = new Vec3(3.0, -20.0, -4.0);
            StepResult a = Step(Phase.FreeFall, v, i, 400.0, 9.8, 0.016);
            StepResult b = Step(Phase.FreeFall, v, Movement.WishDir(i), i.Pitch, false, 400.0, 9.8, 0.016);
            Check(a.Next == b.Next && (a.Velocity - b.Velocity).Length() < 1e-12, "the frame form and the movement's form agree");
            StepResult big = Step(Phase.Chute, new Vec3(), new Vec3(5.0, 3.0, 0.0), 0.0, false, 40.0, 9.8, 10.0);
            Near(big.Velocity.X, ChuteSpeed, "a stick over unit length is cut to unit (and its height ignored)", 1e-9);
        }

        [Test]
        public void DropHandsButtons()
        {
            var i = new Input();
            i.Buttons = Input.AllButtons;
            i.Buttons &= ~HandButtons;
            Check(!i.Has(Input.Fire) && !i.Has(Input.Aim) && !i.Has(Input.Grenade) && !i.Has(Input.Reload) && !i.Has(Input.Heal),
                "no firing, aiming, throwing, reloading or healing in the air");
            Check(i.Has(Input.Jump) && i.Has(Input.Sprint), "jump (the parachute) and the rest still work");
        }
    }
}
