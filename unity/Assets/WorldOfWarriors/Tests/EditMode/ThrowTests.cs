// Bots and grenades in Unity: a fighting bot throws at where its target hid, only in range, never
// onto its own team, not again for a while, along an arc that is clear, and the throw lands where it
// meant. The same checks as the Unreal rules' unreal/RulesTests/throw_tests.cpp, the same numbers and
// check messages. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;
using static Wow.Ai;

namespace Wow.Tests
{
    public class ThrowTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        sealed class OpenSky : IAiWorld
        {
            public bool Clear(Vec3 a, Vec3 b) => true;
        }

        // A wall 3 m tall across the way at Z = -5 (between the bot at 0 and targets beyond -5).
        sealed class LowWall : IAiWorld
        {
            public bool Clear(Vec3 a, Vec3 b)
            {
                if ((a.Z + 5.0) * (b.Z + 5.0) > 0.0)
                {
                    return true;
                }
                double t = (a.Z + 5.0) / (a.Z - b.Z);
                return a.Y + (b.Y - a.Y) * t > 3.0;
            }
        }

        sealed class Roof : IAiWorld
        {
            public bool Clear(Vec3 a, Vec3 b) => a.Y < 3.0 && b.Y < 3.0;
        }

        static readonly Vec3[] NoFriends = new Vec3[0];
        static readonly Vec3[] Nowhere = new Vec3[0];
        static readonly Vec3 Hand = new Vec3(0.0, 1.45, 0.0);

        // A brain in combat that last saw its target `dist` m ahead (along -Z) and lost it `hidden` s ago.
        static Brain Fighting(double dist, double hidden)
        {
            var b = new Brain(5);
            var sky = new OpenSky();
            var c = new Contact { Id = 4, Position = new Vec3(0.0, 0.0, -dist) };
            b.Think(0.1, new Vec3(), new Vec3(0.0, 1.6, 0.0), 0.0, 1.0, false, new[] { c }, Nowhere, sky);
            var none = new Contact[0];
            for (double t = 0.0; t < hidden; t += 0.1)
            {
                b.Think(0.1, new Vec3(), new Vec3(0.0, 1.6, 0.0), 0.0, 1.0, false, none, Nowhere, sky);
            }
            return b;
        }

        // Seconds of trying until it throws (or -1 within a minute).
        static double TimeToThrow(Thrower t, Brain b, int grenades, IList<Vec3> friends, IAiWorld w) => TimeToThrow(t, b, grenades, friends, w, out _);

        static double TimeToThrow(Thrower t, Brain b, int grenades, IList<Vec3> friends, IAiWorld w, out ThrowPlan plan)
        {
            plan = new ThrowPlan();
            for (int i = 0; i < 600; ++i)
            {
                ThrowPlan p = t.Decide(0.1, b, Hand, grenades, friends, w);
                if (p.Throw)
                {
                    plan = p;
                    return i * 0.1;
                }
            }
            return -1.0;
        }

        [Test]
        public void BotThrowWhenTargetHides()
        {
            var sky = new OpenSky();
            Brain b = Fighting(15.0, 2.0);
            Check(b.Mode == State.Combat && b.UnseenFor() >= Thrower.HiddenFor, "the brain is still fighting a hidden target");
            var t = new Thrower(1);
            double when = TimeToThrow(t, b, 2, NoFriends, sky, out ThrowPlan p);
            Check(when >= 0.0 && when < 30.0, "it throws within a reasonable time");
            Near(p.At.Z, -15.0, "at the last known place", 1e-9);
            Check(Math.Abs(p.Yaw) < 1e-9, "facing it (straight ahead)");
            // Thrown along that aim, the grenade lands there (flat ground, no wind).
            List<Vec3> arc = GrenadeSim.FlightPoints(Hand, p.Yaw, p.Pitch, p.Flight, 20);
            Near(arc[arc.Count - 1].Z, -15.0, "the arc ends on the target", 0.05);
            Near(arc[arc.Count - 1].Y, 0.1, "at its height", 0.05);
            Check(p.Cook > 0.0 && p.Cook <= Thrower.MaxCook, "cooked a little");
            Check(p.Cook + p.Flight <= GrenadeSim.Fuse - Thrower.FuseAtLanding + 1e-9, "never so long it bursts in the air");
            Check(t.Decide(0.1, b, Hand, 2, NoFriends, sky).Throw == false && TimeToThrow(t, b, 2, NoFriends, sky) > Thrower.Cooldown - 1.0,
                "then not again before the cooldown");
        }

        [Test]
        public void BotThrowHoldsBack()
        {
            var sky = new OpenSky();
            var a = new Thrower(3);
            Check(TimeToThrow(a, Fighting(15.0, 2.0), 0, NoFriends, sky) < 0.0, "no grenades: no throw");
            var bt = new Thrower(3);
            Check(TimeToThrow(bt, Fighting(5.0, 2.0), 2, NoFriends, sky) < 0.0, "too close: it would be in the blast");
            var c = new Thrower(3);
            Check(TimeToThrow(c, Fighting(40.0, 2.0), 2, NoFriends, sky) < 0.0, "too far");
            var d = new Thrower(3);
            Check(TimeToThrow(d, Fighting(15.0, 2.0), 2, new[] { new Vec3(1.0, 0.0, -14.0) }, sky) < 0.0, "a teammate is near the spot: no throw");
            var e = new Thrower(3);
            Check(TimeToThrow(e, Fighting(15.0, 2.0), 2, new[] { new Vec3(0.0, 0.0, -2.0) }, sky) >= 0.0, "a teammate beside the thrower is fine");
            // In sight: it shoots instead.
            var seeing = new Brain(5);
            var cn = new Contact { Id = 4, Position = new Vec3(0.0, 0.0, -15.0) };
            for (int i = 0; i < 30; ++i)
            {
                seeing.Think(0.1, new Vec3(), new Vec3(0.0, 1.6, 0.0), 0.0, 1.0, false, new[] { cn }, Nowhere, sky);
            }
            var f = new Thrower(3);
            Check(TimeToThrow(f, seeing, 2, NoFriends, sky) < 0.0, "a target in sight is shot, not grenaded");
            Brain blind = Fighting(15.0, 2.0);
            blind.Blind(100.0);
            var g = new Thrower(3);
            Check(TimeToThrow(g, blind, 2, NoFriends, sky) < 0.0, "a stunned bot throws nothing");
        }

        [Test]
        public void BotThrowArcOverCover()
        {
            var wall = new LowWall();
            ThrowPlan low = Thrower.Aim(Hand, new Vec3(0.0, 0.1, -12.0), new OpenSky(), 1.0);
            ThrowPlan over = Thrower.Aim(Hand, new Vec3(0.0, 0.1, -12.0), wall, 1.0);
            Check(low.Throw && over.Throw, "both find a throw");
            Check(over.Pitch > low.Pitch + 0.3, "a wall in the way: the high lob");
            Check(over.Flight > low.Flight, "which flies longer");
            Check(over.Cook < low.Cook, "so it is cooked less");
            ThrowPlan inside = Thrower.Aim(Hand, new Vec3(0.0, 0.1, -20.0), new Roof(), 1.0);
            Check(inside.Throw, "under a 3 m roof the low arc still fits at 20 m");
            ThrowPlan boxed = Thrower.Aim(Hand, new Vec3(0.0, 0.1, -12.0), new Roof(), 1.0);
            Check(boxed.Throw && boxed.Pitch < 0.5, "and the lob is never chosen into the roof");
            ThrowPlan easy = Thrower.Aim(Hand, new Vec3(0.0, 0.1, -12.0), new OpenSky(), 0.4);
            Near(easy.Cook, low.Cook * 0.4, "an easier bot cooks less", 1e-9);
            Check(!Thrower.Aim(Hand, new Vec3(0.0, 0.1, -60.0), new OpenSky(), 1.0).Throw, "out of reach: none");
        }
    }
}
