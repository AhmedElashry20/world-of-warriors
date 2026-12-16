// World of Warriors: melee (the prototype's fists), the Unreal rules' Wow::Melee (WowMelee.h/.cpp).
// The server strikes: the nearest soldier or animal within reach and inside a cone ahead is hit; a
// strike costs stamina and a little fatigue and waits a cooldown; its damage grows with Strength and
// the Melee skill, and with age falls with the physical factor (PROJECT_NOTES.md section 4). Plain C#.
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Melee
    {
        // The damage of a fist strike by `c`.
        public static double Damage(Character c, Balance b)
        {
            double str = c.Get(Attr.Strength);
            double skill = c.Get(Skill.Melee);
            return b.FistDamage * (1.0 + (str - 5.0) * 0.05) * (0.8 + skill / 250.0) * Progression.PhysicalFactor(c, b);
        }

        // Of `targets` (feet), the nearest within reach of `feet` and inside the cone along `yaw`; -1: none.
        public static int Pick(Vec3 feet, double yaw, IList<Vec3> targets, Balance b)
        {
            Vec3 ahead = WowMath.Direction(yaw, 0.0);
            int best = -1;
            double bestD = 0.0;
            for (int i = 0; i < targets.Count; ++i)
            {
                var d = new Vec3(targets[i].X - feet.X, 0.0, targets[i].Z - feet.Z);
                double dist = d.Length();
                if (!WowMath.IsFinite(dist) || dist > b.FistReach + 0.3 || Math.Abs(targets[i].Y - feet.Y) > 1.6)
                {
                    continue;
                }
                // Right on top of it counts as ahead.
                if (dist > 0.05 && d.Dot(ahead) / dist < b.MeleeConeCos)
                {
                    continue;
                }
                if (best < 0 || dist < bestD)
                {
                    best = i;
                    bestD = dist;
                }
            }
            return best;
        }

        // One soldier's strikes: edge-triggered (a held button strikes once), one per cooldown.
        public class Striker
        {
            bool _wasDown;
            double _wait;

            // The button's state this step, `dt` s on; true when a strike starts now (the caller
            // checks the stamina and spends it). `timeFactor`: on the cooldown
            // (Vitals.StrikeTimeFactor: quicker with Reflexes).
            public bool Step(bool down, double dt, Balance b, double timeFactor = 1.0)
            {
                if (WowMath.IsFinite(dt) && dt > 0.0)
                {
                    _wait = Math.Max(0.0, _wait - dt);
                }
                bool pressed = down && !_wasDown;
                _wasDown = down;
                if (!pressed || _wait > 0.0)
                {
                    return false;
                }
                _wait = b.FistCooldown * (WowMath.IsFinite(timeFactor) ? WowMath.Clamp(timeFactor, 0.5, 1.5) : 1.0);
                return true;
            }

            // A strike refused (no stamina): a short wait all the same.
            public void Refused(Balance b) => _wait = b.FistCooldown * 0.6;

            public Striker Clone() => (Striker)MemberwiseClone();
        }
    }
}
