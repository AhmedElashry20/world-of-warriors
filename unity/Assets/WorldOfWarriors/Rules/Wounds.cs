// World of Warriors: what a hit leaves on the body (the Unreal rules' Wow::Wounds, the same numbers;
// the Godot test bed has the same since Nov 1). A body hit is in the torso, an arm or a leg: an arm
// or a leg takes a little less damage. A hard hit (BleedFrom or more) opens a wound that bleeds
// until a bandage, a first-aid kit or a syringe; a small one clots by itself. A hard hit in a leg
// (LimbFrom or more) leaves a limp, in an arm a shaky aim, until a kit. A fall past FallSafeSpeed
// hurts, past FallFractureSpeed it breaks a leg. Plain C#.
using System;

namespace Wow
{
    public enum Zone { Torso, Head, Arm, Leg }

    public static class Wounds
    {
        public static string ZoneName(Zone z)
        {
            switch (z)
            {
                case Zone.Head: return "head";
                case Zone.Arm: return "arm";
                case Zone.Leg: return "leg";
                default: return "torso";
            }
        }

        // Where on a body standing or crouched at `feet` (stance, facing `yaw`, leaning `lean`) the
        // point `at` on its surface is: below the hips a leg, out to the side above them an arm, else
        // the torso; lying or sliding, the back part of the body is the legs. (`head` from the hit
        // test wins.)
        public static Zone ZoneOf(Vec3 at, Vec3 feet, int stance, double yaw, double lean, bool head)
        {
            if (head)
            {
                return Zone.Head;
            }
            if (!WowMath.IsFinite(at.X) || !WowMath.IsFinite(at.Y) || !WowMath.IsFinite(at.Z))
            {
                return Zone.Torso;
            }
            Vec3 forward = WowMath.RotateYaw(new Vec3(0.0, 0.0, -1.0), yaw);
            if (stance == Movement.Prone)
            {
                // Lying: the head ahead, the legs behind the hips.
                return (at - feet).Dot(forward) < -0.3 ? Zone.Leg : Zone.Torso;
            }
            if (stance == Movement.Slide)
            {
                // Sliding: feet first.
                return (at - feet).Dot(forward) > 0.2 ? Zone.Leg : Zone.Torso;
            }
            double hips = stance == Movement.Crouch ? 0.5 : 0.9;
            if (at.Y - feet.Y < hips)
            {
                return Zone.Leg;
            }
            // The arms hang at the sides: round the body's axis (which leans with the body, as the
            // hit test's capsule) within ArmAngle of the side.
            const double ArmAngle = 35.0;
            Vec3 right = WowMath.RotateYaw(new Vec3(1.0, 0.0, 0.0), yaw);
            double top = stance == Movement.Crouch ? Hitscan.BodyTopCrouch : Hitscan.BodyTopStand;
            double up = WowMath.Clamp((at.Y - feet.Y - Hitscan.BodyBottom) / Math.Max(0.1, top - Hitscan.BodyBottom), 0.0, 1.0);
            Vec3 axis = feet + Movement.LeanOffsetFor(yaw, lean) * (0.7 * up);
            Vec3 off = at - axis;
            double side = Math.Abs(off.Dot(right));
            double front = Math.Abs(off.Dot(forward));
            return side > 0.05 && Math.Atan2(front, side) < WowMath.Radians(ArmAngle) ? Zone.Arm : Zone.Torso;
        }

        // The share of a hit's damage a zone takes (the head: 1, its weapon's multiplier apart).
        public static double DamageFactor(Zone z, Balance b)
        {
            switch (z)
            {
                case Zone.Arm: return WowMath.Clamp(b.WoundArmDamage, 0.1, 2.0);
                case Zone.Leg: return WowMath.Clamp(b.WoundLegDamage, 0.1, 2.0);
                default: return 1.0;
            }
        }

        // A hit of `damage` in `z`: the bleeding it opens, the limb it hurts.
        public static void OnHit(Character c, Zone z, double damage, Balance b)
        {
            if (!WowMath.IsFinite(damage) || damage < b.BleedFrom || z == Zone.Head)
            {
                return;
            }
            double opens = z == Zone.Torso ? b.BleedTorso : b.BleedLimb;
            c.BleedRate = Math.Min(Math.Max(0.0, b.BleedMax), Math.Max(0.0, c.BleedRate) + opens);
            if (damage >= b.LimbFrom)
            {
                c.LegWound = c.LegWound || z == Zone.Leg;
                c.ArmWound = c.ArmWound || z == Zone.Arm;
            }
        }

        // One step of bleeding: the health it takes now (the caller applies it, so a death is a
        // death) and the clotting of a small wound.
        public static double Bleed(Character c, double dt, Balance b)
        {
            if (!WowMath.IsFinite(c.BleedRate) || c.BleedRate <= 0.0 || !WowMath.IsFinite(dt) || dt <= 0.0)
            {
                c.BleedRate = WowMath.IsFinite(c.BleedRate) ? Math.Max(0.0, c.BleedRate) : 0.0;
                return 0.0;
            }
            double lost = c.BleedRate * dt;
            if (c.BleedRate <= b.BleedClotsBelow)
            {
                c.BleedRate = Math.Max(0.0, c.BleedRate - b.BleedClotPerSec * dt);
            }
            return lost;
        }

        // A bandage stops the bleeding; a first-aid kit stops it and mends the limbs.
        public static void Bandage(Character c) => c.BleedRate = 0.0;

        public static void Mend(Character c)
        {
            c.BleedRate = 0.0;
            c.LegWound = false;
            c.ArmWound = false;
        }

        // A fall landing at `impactSpeed` m/s down: the damage (the caller applies it).
        public static double Fall(Character c, double impactSpeed, Balance b)
        {
            if (!WowMath.IsFinite(impactSpeed) || impactSpeed <= b.FallSafeSpeed)
            {
                return 0.0;
            }
            if (impactSpeed > b.FallFractureSpeed)
            {
                c.LegWound = true;
            }
            return (impactSpeed - b.FallSafeSpeed) * Math.Max(0.0, b.FallDamagePerMps);
        }

        // On the body's speed (a leg: a limp) and on the aim's cone (an arm).
        public static double SpeedFactor(Character c, Balance b) => c.LegWound ? WowMath.Clamp(b.WoundLegSpeed, 0.3, 1.0) : 1.0;

        public static double AimFactor(Character c, Balance b) => c.ArmWound ? WowMath.Clamp(b.WoundArmAim, 1.0, 2.0) : 1.0;
    }
}
