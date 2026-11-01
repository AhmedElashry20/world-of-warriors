// World of Warriors: the combat operation's drop (PUBG's start), the Unreal rules' Wow::Drop
// (WowDrop.h/.cpp, itself the Godot test bed's range.gd _drop_in / _tick_plane), same numbers.
// - A plane crosses the fighting area 220 m up, along a direction of the round's, passing near its
//   middle; everyone rides it. Jump leaves it; anyone still aboard at the far edge is put out. Bots
//   jump each at its own point along the middle of the path.
// - Out of the plane: free fall. Looking level it glides across fast and falls slower; looking down
//   it dives. The parachute opens by itself 55 m over whatever is below, or on Jump once under 150 m.
// - Under the parachute: a slow fall, steered across with the movement keys, until the feet touch.
// No shooting from the plane to the ground (the weapon is put away until landing). The server owns
// the phase; the movement is predicted by the owner like any other movement. Plain C#.
using System;

namespace Wow
{
    public static class Drop
    {
        public enum Phase { Ground = 0, Plane = 1, FreeFall = 2, Chute = 3 }

        public const double Height = 220.0;         // metres over the area's ground
        public const double PlaneSpeed = 32.0;      // m/s
        public const double PlaneOverrun = 40.0;    // metres flown beyond the area at each end
        public const double PlaneCarry = 0.25;      // share of the plane's speed kept on jumping
        public const double FallSlow = 22.0;        // m/s down, looking level
        public const double FallFast = 48.0;        // m/s down, looking straight down
        public const double GlideLevel = 24.0;      // m/s across, looking level
        public const double GlideDiving = 10.0;     // m/s across, diving
        public const double DivePitch = 1.2;        // radians down for a full dive
        public const double ChuteOpen = 55.0;       // metres over the ground: opens by itself
        public const double ChuteEarliest = 150.0;  // metres over the ground: Jump opens it from here
        public const double ChuteFall = 5.5;        // m/s down under the parachute
        public const double ChuteSpeed = 7.0;       // m/s across under the parachute
        public const double BotJumpFirst = 0.15;    // bots jump between these shares of the path
        public const double BotJumpLast = 0.8;

        // The buttons dropped from every frame while the hands are busy (the server does it too).
        public const uint HandButtons = Input.Fire | Input.Aim | Input.Reload | Input.Grenade | Input.Heal | Input.Use | Input.Melee
            | Input.Smoke | Input.Flash;

        // The plane's way across the area (rules ground: X, Z = the Rect's X, Y).
        public struct Flight
        {
            public Vec3 From;
            public Vec3 Velocity;
            public double Duration;  // seconds from one end of the path over the area to the other

            // `ground`: the area's ground height (metres, rules Y).
            public static Flight For(Rect area, double ground, ulong seed)
            {
                var rng = new WowRandom(WowMath.Mix(seed ^ 0x706c616e65UL));
                double angle = rng.Unit() * WowMath.Tau;
                double offset = rng.Range(-0.15, 0.15);
                var dir = new Vec3(Math.Cos(angle), 0.0, Math.Sin(angle));
                var across = new Vec3(-dir.Z, 0.0, dir.X);
                double diagonal = Math.Sqrt(area.W * area.W + area.H * area.H);
                Vec3 mid = new Vec3(area.X + area.W * 0.5, 0.0, area.Y + area.H * 0.5) + across * (offset * diagonal * 0.5);
                double half = Math.Abs(dir.X) * area.W * 0.5 + Math.Abs(dir.Z) * area.H * 0.5 + PlaneOverrun;
                var f = new Flight();
                f.From = mid - dir * half + new Vec3(0.0, ground + Height, 0.0);
                f.Velocity = dir * PlaneSpeed;
                f.Duration = half * 2.0 / PlaneSpeed;
                return f;
            }

            public Vec3 At(double seconds) => From + Velocity * seconds;

            // 0 at the start, 1 at the far end (more after).
            public double Share(double seconds) => Duration > 0.0 ? seconds / Duration : 1.0;
        }

        public struct StepResult
        {
            public Phase Next;
            public Vec3 Velocity;
        }

        // Where along the path (share 0..1) a bot jumps.
        public static double BotJumpShare(ulong seed)
        {
            var rng = new WowRandom(WowMath.Mix(seed ^ 0x6a756d70UL));
            return rng.Range(BotJumpFirst, BotJumpLast);
        }

        // How steeply the fall dives for a look `pitch` (radians, down negative): 0 level, 1 down.
        public static double Steepness(double pitch) => WowMath.Clamp(-pitch / DivePitch, 0.0, 1.0);

        // The velocity on leaving the plane (a little of its speed, none of its height).
        public static Vec3 LeaveVelocity(Vec3 planeVelocity) => new Vec3(planeVelocity.X, 0.0, planeVelocity.Z) * PlaneCarry;

        public static bool InAir(Phase p) => p != Phase.Ground;

        // The weapon is put away (no firing, aiming or throwing) until the feet are down.
        public static bool HandsBusy(Phase p) => p != Phase.Ground;

        // One tick in the air. `below`: metres down to whatever is under the feet. Plane: the
        // velocity is the plane's, and Jump leaves it. Landing (the feet touching) is the movement's
        // to tell.
        public static StepResult Step(Phase now, Vec3 velocity, Input i, double below, double gravity, double dt, Vec3 planeVelocity = default) =>
            Step(now, velocity, Movement.WishDir(i), i.Pitch, i.Has(Input.Jump), below, gravity, dt, planeVelocity);

        // The same from what the movement already has: `wishIn` the world direction the stick asks
        // for (at most unit length), the look's pitch and whether Jump is held.
        public static StepResult Step(Phase now, Vec3 velocity, Vec3 wishIn, double pitch, bool jump, double below, double gravity,
            double dt, Vec3 planeVelocity = default)
        {
            var o = new StepResult { Next = now, Velocity = velocity };
            double l = Math.Sqrt(wishIn.X * wishIn.X + wishIn.Z * wishIn.Z);
            Vec3 wish = l > 1.0 ? new Vec3(wishIn.X / l, 0.0, wishIn.Z / l) : new Vec3(wishIn.X, 0.0, wishIn.Z);
            switch (now)
            {
                case Phase.Ground:
                    break;
                case Phase.Plane:
                    if (jump)
                    {
                        o.Next = Phase.FreeFall;
                        o.Velocity = LeaveVelocity(planeVelocity);
                    }
                    else
                    {
                        o.Velocity = planeVelocity;
                    }
                    break;
                case Phase.FreeFall:
                {
                    if (below <= ChuteOpen || (jump && below <= ChuteEarliest))
                    {
                        o.Next = Phase.Chute;
                        // The canopy brakes the fall at once (to the parachute's speed, falling no faster).
                        o.Velocity = new Vec3(velocity.X, Math.Max(velocity.Y, -ChuteFall), velocity.Z);
                        break;
                    }
                    double steep = Steepness(pitch);
                    var flat = new Vec3(velocity.X, 0.0, velocity.Z);
                    Vec3 across = flat.MoveToward(wish * WowMath.Lerp(GlideLevel, GlideDiving, steep), 12.0 * dt);
                    double down = WowMath.MoveToward(velocity.Y, -WowMath.Lerp(FallSlow, FallFast, steep), 20.0 * dt);
                    o.Velocity = new Vec3(across.X, down, across.Z);
                    break;
                }
                case Phase.Chute:
                {
                    var flat = new Vec3(velocity.X, 0.0, velocity.Z);
                    Vec3 across = flat.MoveToward(wish * ChuteSpeed, 6.0 * dt);
                    o.Velocity = new Vec3(across.X, Math.Max(velocity.Y - gravity * dt, -ChuteFall), across.Z);
                    break;
                }
            }
            return o;
        }
    }
}
