// World of Warriors: stamina, health, fatigue, carry load and the body's speed (the Unreal rules'
// Wow::Vitals, the Godot test bed's core/vitals.gd: the same numbers, PROJECT_NOTES.md section 4). Plain C#.
using System;

namespace Wow
{
    public class Vitals
    {
        public double Stamina;
        public double RegenCooldown;

        // (70 + 6 x Stamina) x the physical factor x (1 - fatigue x 0.004) x (food < 25 ? 0.8 : 1).
        public static double MaxStamina(Character c, Balance b)
        {
            double baseStamina = b.StaminaBase + c.Get(Attr.Stamina) * b.StaminaPerAttribute;
            return baseStamina * Progression.PhysicalFactor(c, b) * Math.Max(0.0, 1.0 - c.Fatigue * b.FatigueStaminaPerPoint)
                * Needs.StaminaFactor(c, b);
        }

        // 80 + 4 x Endurance.
        public static double MaxHealth(Character c, Balance b) => b.HealthBase + c.Get(Attr.Endurance) * b.HealthPerEndurance;

        public static double EnduranceFactor(Character c, Balance b) =>
            WowMath.Clamp(1.0 - (c.Get(Attr.Endurance) - b.AttributeBase) * b.EnduranceFatigueReduction, 0.4, 1.5);

        public static double FatigueRate(Character c, Balance b) => b.FatiguePerExertion * EnduranceFactor(c, b);

        public static double SprintCostFactor(Character c) => 1.25 - c.Get(Skill.Fitness) / 200.0;

        // 20 + 1.5 x Strength kg.
        public static double CarryCapacity(Character c, Balance b) => b.CarryBase + c.Get(Attr.Strength) * b.CarryPerStrength;

        public static double LoadKg(Character c)
        {
            double kg = c.FlaskMl / 1000.0 + Math.Max(0.0, c.JobKg) + (WowMath.IsFinite(c.GearKg) ? Math.Max(0.0, c.GearKg) : 0.0);
            foreach (string id in c.Inventory)
            {
                var d = Items.Find(id);
                if (d != null)
                {
                    kg += d.WeightKg;
                }
            }
            foreach (var kv in c.Supplies)
            {
                var d = Items.Find(kv.Key);
                if (d != null)
                {
                    kg += d.WeightKg * kv.Value;
                }
            }
            return kg;
        }

        public static bool IsOverloaded(Character c, Balance b) => LoadKg(c) > CarryCapacity(c, b);

        public static double SpeedFactor(Character c, Balance b)
        {
            double f = 1.0 + (c.Get(Attr.Agility) - b.AttributeBase) * b.AgilitySpeedPerPoint;
            f *= Progression.PhysicalFactor(c, b);
            f *= 1.0 - c.Fatigue / 100.0 * b.FatigueSpeedPenalty;
            if (IsInjured(c, b))
            {
                f *= 1.0 - b.InjurySpeedPenalty;
            }
            // A hurt leg: a limp until a first-aid kit.
            return f * Wounds.SpeedFactor(c, b);
        }

        public static double InjuryThreshold(Character c, Balance b) => MaxHealth(c, b) * b.InjuryHealthFraction;

        // At the threshold too: natural healing stops there, and so a body healed back to it stays
        // injured until a medkit.
        public static bool IsInjured(Character c, Balance b) => c.Health <= InjuryThreshold(c, b);

        // The cone a shooter holds a gun in (1 at Marksmanship 50, Reflexes 5, rested).
        public static double AimFactor(double marksmanship, double reflexes, double fatigue, Balance b)
        {
            double m = WowMath.IsFinite(marksmanship) ? WowMath.Clamp(marksmanship, 0.0, b.SkillCap) / Math.Max(1.0, b.SkillCap) : 0.5;
            double skill = 1.0 + b.AimSkillSpan * (0.5 - m);
            double r = WowMath.IsFinite(reflexes) ? reflexes : b.AttributeBase;
            double quick = WowMath.Clamp(1.0 - (r - b.AttributeBase) * b.AimReflexesPerPoint, 0.85, 1.1);
            double step = Math.Max(1.0, b.AimFatigueStep);
            double f = WowMath.IsFinite(fatigue) ? Math.Floor(WowMath.Clamp(fatigue, 0.0, 100.0) / step) * step : 0.0;
            double tired = 1.0 + f / 100.0 * b.AimFatigueMax;
            return WowMath.Clamp(skill * quick * tired, 0.5, 1.6);
        }

        public static double JumpFactor(Character c, Balance b) => 1.0 + (c.Get(Attr.Agility) - b.AttributeBase) * b.AgilityJumpPerPoint;

        public static double StrikeTimeFactor(Character c, Balance b) =>
            WowMath.Clamp(1.0 - (c.Get(Attr.Reflexes) - b.AttributeBase) * b.ReflexesStrikePerPoint, 0.6, 1.2);

        public void Reset(Character c, Balance b)
        {
            Stamina = MaxStamina(c, b);
            RegenCooldown = 0.0;
        }

        public bool Spend(Character c, double amount, Balance b)
        {
            if (Stamina < amount)
            {
                return false;
            }
            Exert(c, amount, b);
            return true;
        }

        public bool Drain(Character c, double amount, Balance b)
        {
            Exert(c, Math.Min(Stamina, amount), b);
            return Stamina > 0.0;
        }

        public void Strain(Character c, double effort, double dt, Balance b)
        {
            if (effort > 1.0)
            {
                c.Fatigue = Math.Min(100.0, c.Fatigue + (effort - 1.0) * b.StrainFatiguePerSec * dt * EnduranceFactor(c, b));
            }
        }

        public void Tick(Character c, double dt, bool resting, Balance b, double regenScale = 1.0)
        {
            double recovery = resting ? b.RestingFatigueRecoveryPerSec : b.FatigueRecoveryPerSec;
            c.Fatigue = Math.Max(0.0, c.Fatigue - recovery * dt);
            // Time left after the regen delay expires still counts towards regeneration.
            double waited = Math.Min(RegenCooldown, dt);
            RegenCooldown -= waited;
            Stamina += b.StaminaRegenPerSec * (resting ? 2.0 : 1.0) * regenScale * (dt - waited);
            Stamina = WowMath.Clamp(Stamina, 0.0, MaxStamina(c, b));
        }

        void Exert(Character c, double amount, Balance b)
        {
            Stamina -= amount;
            c.Fatigue = Math.Min(100.0, c.Fatigue + amount * FatigueRate(c, b));
            RegenCooldown = b.StaminaRegenDelay;
        }
    }
}
