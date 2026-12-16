// World of Warriors: the ground underfoot and the wind (the Unreal rules' Wow::Terrain and Wow::Wind,
// the Godot test bed's core/terrain.gd and wind.gd: the same numbers, PROJECT_NOTES.md section 4). The wind
// is deterministic: the same time gives the same wind, so server and clients agree without
// syncing. Plain C#.
using System;

namespace Wow
{
    public static class Terrain
    {
        // The surface's {speed, stamina}; an unknown one is sand.
        public static Balance.Surface Spec(string surface, Balance b)
        {
            if (surface != null && b.Surfaces.TryGetValue(surface, out var s))
            {
                return s;
            }
            return b.Surfaces.TryGetValue("sand", out var sand) ? sand : new Balance.Surface(1.0, 1.0);
        }

        // Rise over run along the move (positive uphill), from the floor's normal.
        public static double Grade(Vec3 moveDir, Vec3 floorNormal)
        {
            double len = Math.Sqrt(moveDir.X * moveDir.X + moveDir.Z * moveDir.Z);
            if (len < 0.01 || floorNormal.Y < 0.05)
            {
                return 0.0;
            }
            return -(moveDir.X / len * floorNormal.X + moveDir.Z / len * floorNormal.Z) / floorNormal.Y;
        }

        // Uphill -(grade x 1.8) up to -65%; downhill up to +12%.
        public static double SpeedFactor(string surface, double grade, Balance b)
        {
            double f = Spec(surface, b).Speed;
            if (grade > 0.0)
            {
                f *= 1.0 - Math.Min(b.MaxUphillPenalty, grade * b.UphillSpeedPenalty);
            }
            else
            {
                f *= 1.0 + Math.Min(b.DownhillSpeedBonus, -grade * b.DownhillSpeedPerGrade);
            }
            return f;
        }

        public static double Effort(string surface, double grade, Balance b) =>
            Spec(surface, b).Stamina * (1.0 + WowMath.Clamp(grade * b.UphillStamina, 0.0, b.MaxUphillEffort));
    }

    public class Wind
    {
        public double Time;
        public double Seed = 0.37;
        bool _override;
        Vec2 _fixed;

        public void Advance(double dt) => Time += Math.Max(0.0, dt);

        public void SetFixed(Vec2 blowingTo)
        {
            _override = true;
            _fixed = blowingTo;
        }

        public void Release() => _override = false;

        public double Angle(Balance b)
        {
            if (_override)
            {
                return Math.Atan2(_fixed.Y, _fixed.X);
            }
            return Seed * WowMath.Tau + 0.9 * Math.Sin(Time * b.WindDirectionDrift)
                + 0.35 * Math.Sin(Time * b.WindDirectionDrift * 3.7 + 1.1);
        }

        public double Gust(Balance b)
        {
            double p = WowMath.Tau / Math.Max(0.1, b.WindGustPeriod);
            double g = 0.6 * Math.Sin(Time * p + Seed * 10.0) + 0.4 * Math.Sin(Time * p * 2.7 + 1.3);
            return WowMath.Clamp(g, 0.0, 1.0);
        }

        // 3..17 m/s.
        public double Speed(Balance b)
        {
            if (_override)
            {
                return _fixed.Length();
            }
            double s = WowMath.Clamp(b.WindCalmStrength + b.WindGustStrength * Gust(b), 0.0, 1.0);
            return WowMath.Lerp(b.WindMinSpeed, b.WindMaxSpeed, s);
        }

        // Where it blows to, on the ground (X, Z), m/s.
        public Vec2 Vector(Balance b)
        {
            if (_override)
            {
                return _fixed;
            }
            double a = Angle(b);
            double s = Speed(b);
            return new Vec2(Math.Cos(a) * s, Math.Sin(a) * s);
        }

        public static double Along(Vec3 moveDir, Vec2 w)
        {
            double len = Math.Sqrt(moveDir.X * moveDir.X + moveDir.Z * moveDir.Z);
            if (len < 0.01)
            {
                return 0.0;
            }
            return moveDir.X / len * w.X + moveDir.Z / len * w.Y;
        }

        public static double Strength(Vec2 w, Balance b) => WowMath.Clamp(WowMath.InverseLerp(b.WindMinSpeed, b.WindMaxSpeed, w.Length()), 0.0, 1.0);

        public static double AlongStrength(Vec3 moveDir, Vec2 w, Balance b)
        {
            double len = w.Length();
            if (len < 0.001)
            {
                return 0.0;
            }
            return Along(moveDir, w) / len * Strength(w, b);
        }

        // Into the wind: up to -32%; with it: up to +6%.
        public static double MoveFactor(Vec3 moveDir, Vec2 w, Balance b)
        {
            double a = AlongStrength(moveDir, w, b);
            return a < 0.0 ? 1.0 + a * b.WindHeadwindMaxPenalty : 1.0 + a * b.WindTailwindMaxBonus;
        }

        public static double Effort(Vec3 moveDir, Vec2 w, Balance b) => 1.0 + Math.Max(0.0, -AlongStrength(moveDir, w, b)) * b.WindMaxEffort;
    }
}
