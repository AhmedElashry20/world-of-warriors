// World of Warriors: how the first-person view moves (client presentation only), the Unreal rules'
// Wow::View and Wow::NightVision (WowView.h/.cpp), plain C#. What the player sees = the look + the
// weapon's recoil (the rules' WeaponSim, where the bullets go: the centre of the screen stays on the
// aim) + a short punch of each shot that springs back (only seen, never changes where a bullet goes)
// + the lean's roll and side step + the ADS zoom.
using System;

namespace Wow
{
    public static class View
    {
        // Degrees: X pitch (up), Y yaw (positive turns left, as the recoil), Z roll (positive: right side down).
        public class Kick
        {
            public const double Stiffness = 32.0;   // rad/s of the spring (critically damped)
            public const double KickSpeed = 100.0;  // deg/s of punch per degree of RecoilUp
            public const double RollSpeed = 60.0;   // deg/s of roll per degree of RecoilSide
            public const double MaxAngle = 6.0;     // the punch never shows more than this
            public const double MaxStep = 1.0 / 120.0;

            Vec3 _pos;
            Vec3 _vel;

            // One shot of `data` at ADS amount `ads` (0..1); `seed` picks the roll's side (any value).
            public void Shot(WeaponData data, double ads, ulong seed)
            {
                double k = WowMath.Lerp(1.0, data.RecoilAdsFactor, WowMath.Clamp(ads, 0.0, 1.0));
                var rng = new WowRandom(seed);
                double side = rng.Range(-1.0, 1.0);
                _vel.X += data.RecoilUp * k * KickSpeed;
                _vel.Y += data.RecoilSide * k * KickSpeed * 0.5 * side;
                _vel.Z += data.RecoilSide * k * RollSpeed * (side < 0.0 ? -1.0 : 1.0);
            }

            // Springs back; any frame time (long ones are split).
            public void Step(double dt)
            {
                if (!(dt > 0.0))
                {
                    return;
                }
                // A frame of over a second (a stall) leaves nothing to show.
                if (dt > 1.0)
                {
                    Reset();
                    return;
                }
                const double w = Stiffness;
                while (dt > 0.0)
                {
                    double h = Math.Min(dt, MaxStep);
                    dt -= h;
                    // Semi-implicit Euler of x'' = -w^2 x - 2 w x' (critical damping: no wobble).
                    _vel = _vel + (_pos * (-w * w) - _vel * (2.0 * w)) * h;
                    _pos = _pos + _vel * h;
                }
                _pos = new Vec3(WowMath.Clamp(_pos.X, -MaxAngle, MaxAngle), WowMath.Clamp(_pos.Y, -MaxAngle, MaxAngle), WowMath.Clamp(_pos.Z, -MaxAngle, MaxAngle));
            }

            public Vec3 Angles() => _pos;

            public void Reset()
            {
                _pos = new Vec3();
                _vel = new Vec3();
            }
        }

        // The field of view at ADS amount `ads`: the weapon's zoom (its data: a scope zooms more).
        public static double Fov(double baseFov, WeaponData data, double ads) =>
            baseFov * WowMath.Lerp(1.0, data.AdsFovFactor, WowMath.Clamp(ads, 0.0, 1.0));

        // The lean's camera roll, degrees (positive lean: right, right side down).
        public const double LeanRollMax = 9.0;

        public static double LeanRoll(double lean) => LeanRollMax * WowMath.Clamp(lean, -1.0, 1.0);

        // The hands and the weapon in the first-person view, and the small life of the camera: the
        // hands lag a turn and spring back, bob with the steps (a figure of eight, less crouched,
        // little aimed), drop and turn in a sprint; the camera rolls a little with each step and with
        // a sidestep (a roll never moves the screen's centre: the aim); aimed, the breath sways the
        // look itself (a slow figure of eight, wider and faster winded and tired: the owner's look,
        // sent to the server as any look). Presentation: each machine draws its own.
        public class HandsIn
        {
            public double Dt;
            public double LookPitch;  // the look's turn this frame, degrees (up positive)
            public double LookYaw;    // degrees (left positive, as the rules' yaw)
            public double Speed;      // m/s over the ground
            public double Strafe;     // the share of the speed to the right (-1 .. 1)
            public bool Grounded = true;
            public bool Sprinting;
            public bool Crouched;
            public double Ads;        // 0 .. 1
            public double StaminaShare = 1.0;  // stamina over its most, 0 .. 1
            public double Fatigue;    // 0 .. 100
            public bool HoldBreath;   // the key to hold the breath is held (counts only aimed)

            public HandsIn Clone() => (HandsIn)MemberwiseClone();
        }

        public struct HandsOut
        {
            public Vec3 Offset;        // metres, view space (x right, y up, z back)
            public Vec3 Angles;        // degrees: X pitch (up), Y yaw (left), Z roll (right side down)
            public double CameraRoll;  // degrees
            public double BreathPitch; // degrees: the aimed breath's sway of the look, now
            public double BreathYaw;
            public int BreathState;    // 0 breathing, 1 held, 2 gasping (for the HUD)
        }

        public class Hands
        {
            public const double Stiffness = 14.0;  // rad/s of the sway's spring (critically damped)
            public const double MaxStep = 1.0 / 120.0;

            Vec3 _swayPos;  // degrees (pitch, yaw, -)
            Vec3 _swayVel;
            double _stepPhase;          // radians: one cycle is two steps
            double _bobAmount;          // 0 .. 1.5, eased
            double _breathPhase;        // radians
            double _breathLeft = -1.0;  // seconds of held breath left (-1: not yet set, full)
            double _gasp;               // seconds of gasping left
            bool _letGo;                // after a gasp, the key must be let go first
            double _breathSize = 1.0;   // the sway's size, eased
            double _sprintAmount;       // 0 .. 1, eased
            double _rollNow;            // the sidestep's roll, eased

            public void Reset()
            {
                _swayPos = new Vec3();
                _swayVel = new Vec3();
                _stepPhase = 0.0;
                _bobAmount = 0.0;
                _breathPhase = 0.0;
                _breathLeft = -1.0;
                _gasp = 0.0;
                _letGo = false;
                _breathSize = 1.0;
                _sprintAmount = 0.0;
                _rollNow = 0.0;
            }

            static double Finite(double v) => WowMath.IsFinite(v) ? v : 0.0;

            // One frame (any length; a stall over a second starts again from rest).
            public HandsOut Step(HandsIn input, Balance b)
            {
                var o = new HandsOut();
                if (!(input.Dt > 0.0) || !WowMath.IsFinite(input.Dt))
                {
                    return o;
                }
                if (input.Dt > 1.0)
                {
                    Reset();
                    return o;
                }
                double ads = WowMath.Clamp(Finite(input.Ads), 0.0, 1.0);
                double speed = Math.Max(0.0, Finite(input.Speed));
                double dt = input.Dt;

                // The sway: the hands are pushed against the turn (its speed) and spring back.
                double swayMax = Math.Max(0.0, b.ViewSwayMax) * WowMath.Lerp(1.0, 0.3, ads);
                double perDegSec = Math.Max(0.0, b.ViewSwayPerDegSec) * WowMath.Lerp(1.0, 0.3, ads);
                var target = new Vec3(WowMath.Clamp(-Finite(input.LookPitch) / dt * perDegSec, -swayMax, swayMax),
                    WowMath.Clamp(-Finite(input.LookYaw) / dt * perDegSec, -swayMax, swayMax), 0.0);
                double left = dt;
                while (left > 0.0)
                {
                    double h = Math.Min(left, MaxStep);
                    left -= h;
                    _swayVel = _swayVel + ((target - _swayPos) * (Stiffness * Stiffness) - _swayVel * (2.0 * Stiffness)) * h;
                    _swayPos = _swayPos + _swayVel * h;
                }
                _swayPos = new Vec3(WowMath.Clamp(_swayPos.X, -swayMax, swayMax), WowMath.Clamp(_swayPos.Y, -swayMax, swayMax), 0.0);

                // The steps: their pace from the speed and the stride, their size eased (none in the air).
                double stride = Math.Max(0.3, b.ViewStrideM);
                double walking = input.Grounded ? Math.Min(1.5, speed / 4.0) : 0.0;
                _bobAmount = WowMath.MoveToward(_bobAmount, walking, 4.0 * dt);
                if (input.Grounded)
                {
                    _stepPhase = WowMath.CFmod(_stepPhase + WowMath.Tau * speed / stride * dt, WowMath.Tau);
                }
                double bob = Math.Max(0.0, b.ViewBobM) * _bobAmount * (input.Crouched ? 0.6 : 1.0) * WowMath.Lerp(1.0, 0.15, ads);
                o.Offset = new Vec3(bob * Math.Sin(_stepPhase), -bob * 0.5 * (1.0 - Math.Cos(2.0 * _stepPhase)), 0.0);

                // The sprint: the weapon down and turned in, eased.
                _sprintAmount = WowMath.MoveToward(_sprintAmount, input.Sprinting && ads < 0.05 ? 1.0 : 0.0, 5.0 * dt);
                double tilt = Math.Max(0.0, b.ViewSprintTilt) * _sprintAmount;

                // The camera's roll: a little with each step and leaning into a sidestep.
                double stepRoll = Math.Max(0.0, b.ViewStepRoll) * _bobAmount * Math.Sin(_stepPhase) * WowMath.Lerp(1.0, 0.2, ads);
                // Into the sidestep: stepping right, the right side down (positive, as LeanRoll).
                double strafeTarget = Math.Max(0.0, b.ViewStrafeRoll) * WowMath.Clamp(Finite(input.Strafe), -1.0, 1.0) * Math.Min(1.0, speed / 4.0)
                    * (input.Grounded ? 1.0 : 0.0);
                _rollNow = WowMath.Lerp(_rollNow, strafeTarget, Math.Min(1.0, 6.0 * dt));
                o.CameraRoll = stepRoll + _rollNow;

                // The breath: faster and wider the more winded (stamina spent) and tired (fatigue).
                double winded = WowMath.Clamp(1.0 - Finite(input.StaminaShare), 0.0, 1.0);
                double tired = WowMath.Clamp(Finite(input.Fatigue) / 100.0, 0.0, 1.0);
                double need = Math.Max(winded, 0.6 * tired);
                double hz = WowMath.Lerp(Math.Max(0.05, b.ViewBreathRestHz), Math.Max(0.05, b.ViewBreathTiredHz), need);
                _breathPhase = WowMath.CFmod(_breathPhase + WowMath.Tau * hz * dt, WowMath.Tau * 2.0);
                double breath = WowMath.Lerp(Math.Max(0.0, b.ViewBreathDeg), Math.Max(0.0, b.ViewBreathTiredDeg), need);
                // A figure of eight: up and down with each breath, side to side once in two.
                double bPitch = breath * Math.Sin(_breathPhase);
                double bYaw = breath * 0.5 * Math.Sin(0.5 * _breathPhase);
                // Held breath, aimed: steadier for a while, then a gasp, wider, and the key let go before the next.
                double most = Math.Max(0.1, b.ViewBreathHoldSeconds);
                if (_breathLeft < 0.0)
                {
                    _breathLeft = most;
                }
                if (!input.HoldBreath)
                {
                    _letGo = false;
                }
                bool holding = input.HoldBreath && ads > 0.9 && _gasp <= 0.0 && _breathLeft > 0.0 && !_letGo;
                if (holding)
                {
                    _breathLeft = Math.Max(0.0, _breathLeft - dt);
                    if (_breathLeft <= 0.0)
                    {
                        _gasp = Math.Max(0.0, b.ViewBreathGaspSeconds);
                        _letGo = true;
                    }
                }
                else
                {
                    _breathLeft = Math.Min(most, _breathLeft + dt * Math.Max(0.0, b.ViewBreathRefill));
                }
                _gasp = Math.Max(0.0, _gasp - dt);
                double want = holding ? WowMath.Clamp(b.ViewBreathHeldShare, 0.0, 1.0) : (_gasp > 0.0 ? Math.Max(1.0, b.ViewBreathGaspScale) : 1.0);
                _breathSize = WowMath.MoveToward(_breathSize, want, 3.0 * dt);
                o.BreathState = _gasp > 0.0 ? 2 : (holding ? 1 : 0);
                o.BreathPitch = bPitch * ads * _breathSize;
                o.BreathYaw = bYaw * ads * _breathSize;

                // The hands: the sway, the steps' nod, the hip's breath (aimed, the look carries it), the sprint.
                o.Angles = new Vec3(_swayPos.X - bob * 40.0 * Math.Sin(2.0 * _stepPhase) * 0.25 + bPitch * (1.0 - ads) * 2.0 - tilt * 0.4,
                    _swayPos.Y + tilt, -_swayPos.Y * 0.5 + tilt * 0.3);
                o.Offset = o.Offset + new Vec3(tilt * 0.002, -tilt * 0.003, 0.0);
                return o;
            }
        }
    }

    public static class NightVision
    {
        // The goggles' item id (in the character's supplies: bought, carried, saved as any supply).
        public const string Item = "item.nvg";

        public static bool Owns(Character c) => c.Supplies.TryGetValue(Item, out int n) && n > 0;

        // How the view looks through the tube in a scene lit `light` (the share of the map's
        // sunlight, Weather.Sun's Light: about 0.04 under the moon): the exposure added in stops (the
        // gain), the film grain (more the harder it works) and how washed out it is (daylight floods
        // the tube).
        public struct Look
        {
            public double ExposureStops;
            public double Grain;  // 0 .. 1
            public double Wash;   // 0 .. 1
        }

        public static Look For(double light, Balance b)
        {
            var l = new Look();
            double lit = WowMath.IsFinite(light) ? WowMath.Clamp(light, 0.0, 1.0) : 1.0;
            double most = Math.Max(1.0, b.NvgGainMax);
            double gain = WowMath.Clamp(Math.Max(0.0, b.NvgTargetLight) / Math.Max(lit, 1e-3), 1.0, most);
            l.ExposureStops = Math.Log2(gain);
            l.Grain = most > 1.0 ? WowMath.Clamp(b.NvgGrainMax, 0.0, 1.0) * Math.Log(gain) / Math.Log(most) : 0.0;
            double above = WowMath.Clamp(b.NvgWashAbove, 0.0, 0.99);
            l.Wash = WowMath.Clamp((lit - above) / (1.0 - above), 0.0, 1.0);
            return l;
        }
    }
}
