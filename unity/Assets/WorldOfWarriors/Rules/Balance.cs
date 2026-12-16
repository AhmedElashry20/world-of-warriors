// World of Warriors: every tunable number of the game rules, with the starting values of PROJECT_NOTES.md
// section 4 (the Unreal rules' Wow::Balance, the Godot test bed's core/balance_config.gd: the same
// names and values). In Unity a ScriptableObject fills it (data-driven, rule 5); the rules only
// read it. Plain C#: no UnityEngine types.
using System.Collections.Generic;

namespace Wow
{
    public class Balance
    {
        // Character start
        public int StartAge = 18;
        public double AttributeBase = 5.0;
        public int CreationPoints = 6;
        public double AttributeMaxAtCreation = 9.0;
        public double SkillStart = 50.0;
        // Caps
        public double AttributeCap = 20.0;
        public double SkillCap = 100.0;
        // Progression: XP to next level = round(XpLevelBase * level ^ XpLevelExponent).
        public double XpLevelBase = 100.0;
        public double XpLevelExponent = 1.5;
        public int MaxLevel = 60;
        public int AttributePointsPerLevel = 1;
        // Unspent points held at most (the backend's free_points 0..60 mirrors it).
        public int MaxFreePoints = 60;
        public double DiminishingPower = 1.3;
        public double DailySoftLimit = 8.0;
        public double XpPerTrainingUnit = 4.0;
        // Activity -> {skill -> base gain}. Skills only grow from their own activity.
        public Dictionary<string, Dictionary<string, double>> Activities = new Dictionary<string, Dictionary<string, double>>
        {
            ["sprint"] = new Dictionary<string, double> { ["fitness"] = 0.3 },
            ["jump"] = new Dictionary<string, double> { ["fitness"] = 0.05 },
            ["strike"] = new Dictionary<string, double> { ["melee"] = 1.5 },
            ["march"] = new Dictionary<string, double> { ["fitness"] = 0.15 },
            // A shot that lands on an enemy or on game.
            ["aimed_hit"] = new Dictionary<string, double> { ["marksmanship"] = 0.25 },
            // An operation carried out: a caravan brought through a raid, a story mission won.
            ["operation"] = new Dictionary<string, double> { ["tactics"] = 1.5 },
        };
        // Training units: one sprint's is these metres sprinted (times the effort); one march's, this
        // much effort over easy going ((effort - 1) x 4 per metre).
        public double SprintTrainingMeters = 25.0;
        public double MarchTrainingUnits = 20.0;
        // Time
        public double GameSecondsPerRealSecond = 60.0;
        public int DaysPerYear = 365;
        // Life mode's world ages everyone by its calendar, whether they play or not: a year every so
        // many world days (1800: 30 real days at 24 minutes a day), slower than DaysPerYear (the test
        // bed's, which counts only played time).
        public int WorldDaysPerYear = 1800;
        // Aging
        public int PhysicalDeclineAge = 28;
        public double PhysicalDeclinePerYear = 0.01;
        public double PhysicalFactorFloor = 0.8;
        public double WisdomPerYear = 0.008;
        public double WisdomMax = 0.15;
        // Vitals
        public double HealthBase = 80.0;
        public double HealthPerEndurance = 4.0;
        public double StaminaBase = 70.0;
        public double StaminaPerAttribute = 6.0;
        public double SprintStaminaPerSec = 16.0;
        public double JumpStaminaCost = 8.0;
        public double StrikeStaminaCost = 7.0;
        public double StaminaRegenPerSec = 12.0;
        public double StaminaRegenDelay = 1.0;
        public double FatiguePerExertion = 0.08;
        public double EnduranceFatigueReduction = 0.03;
        public double FatigueRecoveryPerSec = 0.25;
        public double RestingFatigueRecoveryPerSec = 3.0;
        public double FatigueStaminaPerPoint = 0.004;
        public double FatigueSpeedPenalty = 0.25;
        public double InjuryHealthFraction = 0.3;
        public double InjurySpeedPenalty = 0.25;
        public double CarryBase = 20.0;
        public double CarryPerStrength = 1.5;
        public double OverloadSpeedPenalty = 0.35;
        // Melee with the fists (the prototype's): damage x (1 + (Strength - 5) x 0.05) x (0.8 + Melee /
        // 250) x the physical factor; within reach (m) and a cone ahead (cos of its half angle).
        public double FistDamage = 14.0;
        public double FistReach = 2.2;
        public double FistCooldown = 0.5;
        public double FistStamina = 7.0;
        // Fatigue on top of the exertion's (0.08 a stamina point): about the prototype's 0.8 a strike.
        public double FistFatigue = 0.25;
        public double MeleeConeCos = 0.45;
        // Movement (metres per second)
        public double WalkSpeed = 1.6;
        public double RunSpeed = 3.8;
        public double SprintSpeed = 5.6;
        public double CrouchSpeed = 1.6;
        public double JumpVelocity = 3.2;
        public double AgilitySpeedPerPoint = 0.03;
        public double AgilityJumpPerPoint = 0.02;
        public double ReflexesStrikePerPoint = 0.02;
        // Needs (0..100, per in-game hour)
        public double FoodPerGameHour = 1.6;
        public double WaterPerGameHour = 3.2;
        public double WaterPerGameHourHot = 4.4;
        public double WaterPerGameHourNight = 2.0;
        public double HotStartHour = 10.0;
        public double HotEndHour = 17.0;
        public double NightStartHour = 19.0;
        public double NightEndHour = 5.5;
        public double SprintNeedsMultiplier = 1.8;
        public double SwimNeedsMultiplier = 1.5;
        public double NeedsLowThreshold = 25.0;
        public double LowFoodStaminaPenalty = 0.2;
        public double LowWaterRegenPenalty = 0.4;
        public double NeedsCriticalThreshold = 5.0;
        public double CriticalWaterHealthPerSec = 0.6;
        public double CriticalFoodHealthPerSec = 0.35;
        public double HealthRegenPerSec = 0.8;
        public double SleepNeedsRate = 0.5;
        public double WakeHour = 6.0;
        public double SleepMinFatigue = 35.0;
        public double FlaskCapacityMl = 1000.0;
        public double DrinkMl = 250.0;
        public double WaterPerMl = 0.1;
        public double RawFoodFatigue = 25.0;
        // A campfire: raw food cooks in CookSeconds; a cooked dish left on burns after BurnSeconds more.
        public double CookSeconds = 8.0;
        public double BurnSeconds = 15.0;
        // What the land gives once a day (balance_config.gd).
        public int DatesPerPalm = 3;
        // Life mode's death: evacuated to base, this share of the money lost, the gear kept.
        public int DeathMoneyPercent = 20;
        // Swimming (the prototype's numbers): deeper than SwimDepth metres the body swims, at a share of
        // its speed, spending stamina (more when moving) and tiring; with no stamina left it drowns.
        public double SwimDepth = 1.2;
        public double SwimSpeedFactor = 0.42;
        public double SwimStaminaMovingPerSec = 4.0;
        public double SwimStaminaStillPerSec = 1.5;
        public double SwimFatiguePerSec = 0.5;
        public double DrownHealthPerSec = 6.0;
        // Sleep in a shared world: the clock does not stop for one sleeper, so a night's sleep is a
        // short lie-down in a tent (this many real seconds, lying there for anyone to find), then the
        // night's effects on the body (Needs::Sleep).
        public double SleepRealSeconds = 30.0;
        // The hour a world starts at (the calendar's speed is GameSecondsPerRealSecond above).
        public double StartHour = 8.0;
        // Jobs (deliveries): how many a character may finish in one in-game day.
        public double JobsPerDay = 8.0;
        // Caravan escorts a character may finish in one in-game day.
        public double EscortsPerDay = 3.0;
        // ... and may start (a lost one counts: raids are not to be called up again and again).
        public double EscortStartsPerDay = 6.0;
        // A shop's purse (what it pays players for goods) is brought back up to this each world day.
        public double ShopPurseFloor = 20000.0;
        public Dictionary<string, int> DailyRations = new Dictionary<string, int> { ["item.meat_raw"] = 2, ["item.bread"] = 1 };
        // Terrain: surface -> {speed, stamina}
        public struct Surface
        {
            public double Speed;
            public double Stamina;

            public Surface(double speed, double stamina)
            {
                Speed = speed;
                Stamina = stamina;
            }
        }
        public Dictionary<string, Surface> Surfaces = new Dictionary<string, Surface>
        {
            ["road"] = new Surface(1.0, 1.0), ["gravel"] = new Surface(0.95, 1.05), ["grass"] = new Surface(0.95, 1.0),
            ["rock"] = new Surface(0.9, 1.15), ["sand"] = new Surface(0.86, 1.25), ["water"] = new Surface(0.7, 1.3),
        };
        public double UphillSpeedPenalty = 1.8;
        public double MaxUphillPenalty = 0.65;
        public double DownhillSpeedPerGrade = 0.5;
        public double DownhillSpeedBonus = 0.12;
        public double UphillStamina = 2.0;
        public double MaxUphillEffort = 1.2;
        public double StrainFatiguePerSec = 0.5;
        // Wind (m/s)
        public double WindMinSpeed = 3.0;
        public double WindMaxSpeed = 17.0;
        public double WindCalmStrength = 0.12;
        public double WindGustStrength = 0.6;
        public double WindGustPeriod = 9.0;
        public double WindDirectionDrift = 0.015;
        public double WindHeadwindMaxPenalty = 0.32;
        public double WindTailwindMaxBonus = 0.06;
        public double WindMaxEffort = 0.6;
        // Weather (Wow::Weather): each period of the calendar is clear, dusty or a sandstorm.
        public double WeatherPeriod = 1800.0;
        public double WeatherBlend = 120.0;
        public double WeatherDustyChance = 0.22;
        public double WeatherStormChance = 0.08;
        public double WeatherDustyDust = 0.35;
        public double WeatherStormSight = 0.3;
        public double WeatherStormWind = 14.0;
        public double WeatherStormThirst = 1.3;
        public double WeatherStormFog = 0.06;
        // Rain (Wow::Weather: a period of rain, from the clear share): its chance; the sight left in a
        // full rain, the thirst's rate (cool air), the fog, the share of footsteps heard (the rain's noise
        // covers them); seconds to soak the ground, seconds to dry it after.
        public double WeatherRainChance = 0.06;
        public double WeatherRainSight = 0.65;
        public double WeatherRainThirst = 0.75;
        public double WeatherRainFog = 0.03;
        public double WeatherRainHearing = 0.6;
        public double WeatherWetTime = 300.0;
        public double WeatherDryTime = 1200.0;
        // Wounds (Wow::Wounds): the share of damage an arm, a leg takes; a hit this hard opens a wound
        // that bleeds (health a second: the torso's, a limb's; at most), one this hard hurts the limb;
        // a wound bleeding this little or less clots, this fast; a hurt leg's speed, a hurt arm's cone.
        public double WoundArmDamage = 0.8;
        public double WoundLegDamage = 0.85;
        public double BleedFrom = 10.0;
        public double LimbFrom = 15.0;
        public double BleedTorso = 0.25;
        public double BleedLimb = 0.18;
        public double BleedMax = 1.5;
        public double BleedClotsBelow = 0.2;
        public double BleedClotPerSec = 0.002;
        public double WoundLegSpeed = 0.8;
        public double WoundArmAim = 1.3;
        // Falls (Wow::Wounds::Fall, m/s on landing): safe up to, health a m/s past it, a broken leg past.
        public double FallSafeSpeed = 8.0;
        public double FallDamagePerMps = 12.0;
        public double FallFractureSpeed = 10.0;
        // Aim (Vitals::AimFactor): the cone from Marksmanship 0 to 100 (1.25 .. 0.75), per point of
        // Reflexes over the base, at full fatigue, the fatigue's steps.
        public double AimSkillSpan = 0.5;
        public double AimReflexesPerPoint = 0.015;
        public double AimFatigueMax = 0.3;
        public double AimFatigueStep = 5.0;
        // Sun (Wow::Weather::Sun): degrees at midday, below the horizon at midnight, full light from;
        // the night's (the moon's) share of the sunlight and its height.
        public double SunHighest = 70.0;
        public double SunLowest = 30.0;
        public double SunFullAbove = 12.0;
        public double SunNightLight = 0.04;
        public double SunMoonHeight = 25.0;
        // View feel (Wow::View::Hands, presentation only: never where a bullet goes, except the aimed
        // breath, which moves the owner's own look): the hands' lag behind a turn (degrees per degree a
        // second, at most), the step's bob (metres, metres a cycle of two steps), the camera's roll with
        // a step and with a sidestep (degrees), the aimed breath's sway rested and winded (degrees) and
        // its pace rested and winded (breaths a second), the sprint's lowered weapon (degrees). The bob
        // and the step's roll are at a walk (4 m/s); faster they grow, to 1.5 times at 6 m/s.
        public double ViewSwayPerDegSec = 0.012;
        public double ViewSwayMax = 4.0;
        public double ViewBobM = 0.012;
        public double ViewStrideM = 1.5;
        public double ViewStepRoll = 0.35;
        public double ViewStrafeRoll = 1.2;
        public double ViewBreathDeg = 0.06;
        public double ViewBreathTiredDeg = 0.4;
        public double ViewBreathRestHz = 0.22;
        public double ViewBreathTiredHz = 0.6;
        // Holding the breath aimed (the sprint key, standing still): the sway's share while held, how
        // long it holds, the gasp after it (its sway times this, for this long; the key let go before the
        // next), and the breath back (seconds a second while not held). The test bed's ScopeBreath.
        public double ViewBreathHeldShare = 0.12;
        public double ViewBreathHoldSeconds = 4.0;
        public double ViewBreathGaspScale = 2.4;
        public double ViewBreathGaspSeconds = 2.0;
        public double ViewBreathRefill = 0.7;
        public double ViewSprintTilt = 22.0;
        // Night vision (Wow::NightVision, presentation of the light; owning the goggles is the server's):
        // the most the tube amplifies, the light it aims to show, the grain at the most gain, the
        // daylight above which it washes out.
        public double NvgGainMax = 12.0;
        public double NvgTargetLight = 0.4;
        public double NvgGrainMax = 0.6;
        public double NvgWashAbove = 0.35;
        // Living World (Wow::Living, docs/LIVING_WORLD.md): how near to talk (m), how long after being
        // hurt or firing before talking (s), the least time between lines (s), the most characters of
        // a line sent; the in-game hours a mission from a conversation has (delivery, hunt, clear, and an
        // escort to be started at its post and brought in; going somewhere or talking to someone), and
        // how near the place a raider must fall to count for a clear (m).
        public double LivingTalkRange = 3.0;
        public double LivingCalmSeconds = 10.0;
        public double LivingTalkCooldown = 2.0;
        public int LivingMaxChars = 300;
        public double LivingDeliveryHours = 6.0;
        public double LivingHuntHours = 8.0;
        public double LivingClearHours = 4.0;
        public double LivingEscortHours = 8.0;
        public double LivingStepHours = 2.0;
        public double LivingClearRadius = 60.0;

        // A copy of its own (the C++ Balance is copied by value: a test tunes a copy).
        public Balance Clone()
        {
            var o = (Balance)MemberwiseClone();
            o.Activities = new Dictionary<string, Dictionary<string, double>>();
            foreach (var kv in Activities)
            {
                o.Activities[kv.Key] = new Dictionary<string, double>(kv.Value);
            }
            o.DailyRations = new Dictionary<string, int>(DailyRations);
            o.Surfaces = new Dictionary<string, Surface>(Surfaces);
            return o;
        }
    }
}
