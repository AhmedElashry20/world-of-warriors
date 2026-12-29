// World of Warriors: the game rules, engine-neutral (standard C++ only, no Unreal types), so the
// same code runs on the dedicated server, in the client and in plain unit tests
// (unreal/RulesTests, built with any C++17 compiler). Ported from the Godot test bed's core/
// (attribute_rules, progression, needs, vitals, wind, terrain, name_rules) with the same numbers
// (PROJECT_NOTES.md section 4) and the same tests.
//
// The Unreal side wraps these: a UPrimaryDataAsset fills Wow::Balance (data-driven, rule 5) and
// the server-authoritative components call these functions. Nothing here trusts a client.
#pragma once

#include "WowMath.h"

#include <array>
#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace Wow
{

// Every tunable number, with the starting values of PROJECT_NOTES.md section 4 (core/balance_config.gd).
struct Balance
{
	// Character start
	int StartAge = 18;
	double AttributeBase = 5.0;
	int CreationPoints = 6;
	double AttributeMaxAtCreation = 9.0;
	double SkillStart = 50.0;
	// Caps
	double AttributeCap = 20.0;
	double SkillCap = 100.0;
	// Progression: XP to next level = round(XpLevelBase * level ^ XpLevelExponent).
	double XpLevelBase = 100.0;
	double XpLevelExponent = 1.5;
	int MaxLevel = 60;
	int AttributePointsPerLevel = 1;
	// Unspent points held at most (the backend's free_points 0..60 mirrors it).
	int MaxFreePoints = 60;
	double DiminishingPower = 1.3;
	double DailySoftLimit = 8.0;
	double XpPerTrainingUnit = 4.0;
	// Activity -> {skill -> base gain}. Skills only grow from their own activity.
	std::map<std::string, std::map<std::string, double>> Activities = {
		{"sprint", {{"fitness", 0.3}}},
		{"jump", {{"fitness", 0.05}}},
		{"strike", {{"melee", 1.5}}},
		{"march", {{"fitness", 0.15}}},
		// A shot that lands on an enemy or on game (not in the Godot test bed: its range had no
		// marksmanship training).
		{"aimed_hit", {{"marksmanship", 0.25}}},
		// An operation carried out: a caravan brought through a raid, a story mission won (Tactics
		// had no activity in the test bed).
		{"operation", {{"tactics", 1.5}}},
	};
	// Training units: one sprint's is these metres sprinted (times the effort); one march's, this
	// much effort over easy going ((effort - 1) x 4 per metre).
	double SprintTrainingMeters = 25.0;
	double MarchTrainingUnits = 20.0;
	// Time
	double GameSecondsPerRealSecond = 60.0;
	int DaysPerYear = 365;
	// Life mode's world ages everyone by its calendar, whether they play or not: a year every so
	// many world days (1800: 30 real days at 24 minutes a day), slower than DaysPerYear (the test
	// bed's, which counts only played time).
	int WorldDaysPerYear = 1800;
	// Aging
	int PhysicalDeclineAge = 28;
	double PhysicalDeclinePerYear = 0.01;
	double PhysicalFactorFloor = 0.8;
	double WisdomPerYear = 0.008;
	double WisdomMax = 0.15;
	// Vitals
	double HealthBase = 80.0;
	double HealthPerEndurance = 4.0;
	double StaminaBase = 70.0;
	double StaminaPerAttribute = 6.0;
	double SprintStaminaPerSec = 16.0;
	double JumpStaminaCost = 8.0;
	double StrikeStaminaCost = 7.0;
	double StaminaRegenPerSec = 12.0;
	double StaminaRegenDelay = 1.0;
	double FatiguePerExertion = 0.08;
	double EnduranceFatigueReduction = 0.03;
	double FatigueRecoveryPerSec = 0.25;
	double RestingFatigueRecoveryPerSec = 3.0;
	double FatigueStaminaPerPoint = 0.004;
	double FatigueSpeedPenalty = 0.25;
	double InjuryHealthFraction = 0.3;
	double InjurySpeedPenalty = 0.25;
	double CarryBase = 20.0;
	double CarryPerStrength = 1.5;
	double OverloadSpeedPenalty = 0.35;
	// Melee with the fists (the prototype's): damage x (1 + (Strength - 5) x 0.05) x (0.8 + Melee /
	// 250) x the physical factor; within reach (m) and a cone ahead (cos of its half angle).
	double FistDamage = 14.0;
	double FistReach = 2.2;
	double FistCooldown = 0.5;
	double FistStamina = 7.0;
	// Fatigue on top of the exertion's (0.08 a stamina point): about the prototype's 0.8 a strike.
	double FistFatigue = 0.25;
	double MeleeConeCos = 0.45;
	// Movement (metres per second)
	double WalkSpeed = 1.6;
	double RunSpeed = 3.8;
	double SprintSpeed = 5.6;
	double CrouchSpeed = 1.6;
	double JumpVelocity = 3.2;
	double AgilitySpeedPerPoint = 0.03;
	double AgilityJumpPerPoint = 0.02;
	double ReflexesStrikePerPoint = 0.02;
	// Needs (0..100, per in-game hour)
	double FoodPerGameHour = 1.6;
	double WaterPerGameHour = 3.2;
	double WaterPerGameHourHot = 4.4;
	double WaterPerGameHourNight = 2.0;
	double HotStartHour = 10.0;
	double HotEndHour = 17.0;
	double NightStartHour = 19.0;
	double NightEndHour = 5.5;
	double SprintNeedsMultiplier = 1.8;
	double SwimNeedsMultiplier = 1.5;
	double NeedsLowThreshold = 25.0;
	double LowFoodStaminaPenalty = 0.2;
	double LowWaterRegenPenalty = 0.4;
	double NeedsCriticalThreshold = 5.0;
	double CriticalWaterHealthPerSec = 0.6;
	double CriticalFoodHealthPerSec = 0.35;
	double HealthRegenPerSec = 0.8;
	double SleepNeedsRate = 0.5;
	double WakeHour = 6.0;
	double SleepMinFatigue = 35.0;
	double FlaskCapacityMl = 1000.0;
	double DrinkMl = 250.0;
	double WaterPerMl = 0.1;
	double RawFoodFatigue = 25.0;
	// A campfire: raw food cooks in CookSeconds; a cooked dish left on burns after BurnSeconds more.
	double CookSeconds = 8.0;
	double BurnSeconds = 15.0;
	// What the land gives once a day (balance_config.gd).
	int DatesPerPalm = 3;
	// Life mode's death: evacuated to base, this share of the money lost, the gear kept.
	int DeathMoneyPercent = 20;
	// Swimming (the prototype's numbers): deeper than SwimDepth metres the body swims, at a share of
	// its speed, spending stamina (more when moving) and tiring; with no stamina left it drowns.
	double SwimDepth = 1.2;
	double SwimSpeedFactor = 0.42;
	double SwimStaminaMovingPerSec = 4.0;
	double SwimStaminaStillPerSec = 1.5;
	double SwimFatiguePerSec = 0.5;
	double DrownHealthPerSec = 6.0;
	// Sleep in a shared world: the clock does not stop for one sleeper, so a night's sleep is a
	// short lie-down in a tent (this many real seconds, lying there for anyone to find), then the
	// night's effects on the body (Needs::Sleep).
	double SleepRealSeconds = 30.0;
	// The hour a world starts at (the calendar's speed is GameSecondsPerRealSecond above).
	double StartHour = 8.0;
	// Jobs (deliveries): how many a character may finish in one in-game day.
	double JobsPerDay = 8.0;
	// Caravan escorts a character may finish in one in-game day.
	double EscortsPerDay = 3.0;
	// ... and may start (a lost one counts: raids are not to be called up again and again).
	double EscortStartsPerDay = 6.0;
	// A shop's purse (what it pays players for goods) is brought back up to this each world day.
	double ShopPurseFloor = 20000.0;
	std::map<std::string, int> DailyRations = {{"item.meat_raw", 2}, {"item.bread", 1}};
	// Terrain: surface -> {speed, stamina}
	struct Surface
	{
		double Speed;
		double Stamina;
	};
	std::map<std::string, Surface> Surfaces = {
		{"road", {1.0, 1.0}}, {"gravel", {0.95, 1.05}}, {"grass", {0.95, 1.0}},
		{"rock", {0.9, 1.15}}, {"sand", {0.86, 1.25}}, {"water", {0.7, 1.3}},
	};
	double UphillSpeedPenalty = 1.8;
	double MaxUphillPenalty = 0.65;
	double DownhillSpeedPerGrade = 0.5;
	double DownhillSpeedBonus = 0.12;
	double UphillStamina = 2.0;
	double MaxUphillEffort = 1.2;
	double StrainFatiguePerSec = 0.5;
	// Wind (m/s)
	double WindMinSpeed = 3.0;
	double WindMaxSpeed = 17.0;
	double WindCalmStrength = 0.12;
	double WindGustStrength = 0.6;
	double WindGustPeriod = 9.0;
	double WindDirectionDrift = 0.015;
	double WindHeadwindMaxPenalty = 0.32;
	double WindTailwindMaxBonus = 0.06;
	double WindMaxEffort = 0.6;
	// Weather (Wow::Weather): each period of the calendar is clear, dusty or a sandstorm.
	double WeatherPeriod = 1800.0;
	double WeatherBlend = 120.0;
	double WeatherDustyChance = 0.22;
	double WeatherStormChance = 0.08;
	double WeatherDustyDust = 0.35;
	double WeatherStormSight = 0.3;
	double WeatherStormWind = 14.0;
	double WeatherStormThirst = 1.3;
	double WeatherStormFog = 0.06;
	// Rain (Wow::Weather: a period of rain, from the clear share): its chance; the sight left in a
	// full rain, the thirst's rate (cool air), the fog, the share of footsteps heard (the rain's noise
	// covers them); seconds to soak the ground, seconds to dry it after.
	double WeatherRainChance = 0.06;
	double WeatherRainSight = 0.65;
	double WeatherRainThirst = 0.75;
	double WeatherRainFog = 0.03;
	double WeatherRainHearing = 0.6;
	double WeatherWetTime = 300.0;
	double WeatherDryTime = 1200.0;
	// Wounds (Wow::Wounds): the share of damage an arm, a leg takes; a hit this hard opens a wound
	// that bleeds (health a second: the torso's, a limb's; at most), one this hard hurts the limb;
	// a wound bleeding this little or less clots, this fast; a hurt leg's speed, a hurt arm's cone.
	double WoundArmDamage = 0.8;
	double WoundLegDamage = 0.85;
	double BleedFrom = 10.0;
	double LimbFrom = 15.0;
	double BleedTorso = 0.25;
	double BleedLimb = 0.18;
	double BleedMax = 1.5;
	double BleedClotsBelow = 0.2;
	double BleedClotPerSec = 0.002;
	double WoundLegSpeed = 0.72;
	double WoundArmAim = 1.6;
	double WoundArmKick = 1.3;  // on every weapon's recoil
	// Fight (Movement::FightBreath: the arena's matches): the breath, a second's sprint and a jump's
	// cost, its return and the rest before it; run out, no sprint until this much is back; under
	// this the hands shake, by this on the cone.
	double FightStamina = 100.0;
	double FightSprintPerSec = 2.5;
	double FightJumpCost = 4.0;
	double FightRegenPerSec = 18.0;
	double FightRegenDelay = 0.8;
	double FightStaminaBack = 25.0;
	double FightStaminaShaky = 20.0;
	double FightStaminaAim = 1.15;
	// Falls (Wow::Wounds::Fall, m/s on landing): safe up to, health a m/s past it, a broken leg past.
	double FallSafeSpeed = 8.0;
	double FallDamagePerMps = 12.0;
	double FallFractureSpeed = 10.0;
	// Aim (Vitals::AimFactor): the cone from Marksmanship 0 to 100 (1.25 .. 0.75), per point of
	// Reflexes over the base, at full fatigue, the fatigue's steps.
	double AimSkillSpan = 0.5;
	double AimReflexesPerPoint = 0.015;
	double AimFatigueMax = 0.3;
	double AimFatigueStep = 5.0;
	// Sun (Wow::Weather::Sun): degrees at midday, below the horizon at midnight, full light from;
	// the night's (the moon's) share of the sunlight and its height.
	double SunHighest = 70.0;
	double SunLowest = 30.0;
	double SunFullAbove = 12.0;
	double SunNightLight = 0.04;
	double SunMoonHeight = 25.0;
	// View feel (Wow::View::Hands, presentation only: never where a bullet goes, except the aimed
	// breath, which moves the owner's own look): the hands' lag behind a turn (degrees per degree a
	// second, at most), the step's bob (metres, metres a cycle of two steps), the camera's roll with
	// a step and with a sidestep (degrees), the aimed breath's sway rested and winded (degrees) and
	// its pace rested and winded (breaths a second), the sprint's lowered weapon (degrees). The bob
	// and the step's roll are at a walk (4 m/s); faster they grow, to 1.5 times at 6 m/s.
	double ViewSwayPerDegSec = 0.012;
	double ViewSwayMax = 4.0;
	double ViewBobM = 0.012;
	double ViewStrideM = 1.5;
	double ViewStepRoll = 0.35;
	double ViewStrafeRoll = 1.2;
	double ViewBreathDeg = 0.06;
	double ViewBreathTiredDeg = 0.4;
	double ViewBreathRestHz = 0.22;
	double ViewBreathTiredHz = 0.6;
	// Holding the breath aimed (the sprint key, standing still): the sway's share while held, how
	// long it holds, the gasp after it (its sway times this, for this long; the key let go before the
	// next), and the breath back (seconds a second while not held). The test bed's ScopeBreath.
	double ViewBreathHeldShare = 0.12;
	double ViewBreathHoldSeconds = 4.0;
	double ViewBreathGaspScale = 2.4;
	double ViewBreathGaspSeconds = 2.0;
	double ViewBreathRefill = 0.7;
	double ViewSprintTilt = 22.0;
	// Night vision (Wow::NightVision, presentation of the light; owning the goggles is the server's):
	// the most the tube amplifies, the light it aims to show, the grain at the most gain, the
	// daylight above which it washes out.
	double NvgGainMax = 12.0;
	double NvgTargetLight = 0.4;
	double NvgGrainMax = 0.6;
	double NvgWashAbove = 0.35;
	// Living World (Wow::Living, docs/LIVING_WORLD.md): how near to talk (m), how long after being
	// hurt or firing before talking (s), the least time between lines (s), the most characters of
	// a line sent; the in-game hours a mission from a conversation has (delivery, hunt, clear, and an
	// escort to be started at its post and brought in; going somewhere or talking to someone), and
	// how near the place a raider must fall to count for a clear (m).
	double LivingTalkRange = 3.0;
	double LivingCalmSeconds = 10.0;
	double LivingTalkCooldown = 2.0;
	int LivingMaxChars = 300;
	double LivingDeliveryHours = 6.0;
	double LivingHuntHours = 8.0;
	double LivingClearHours = 4.0;
	double LivingEscortHours = 8.0;
	double LivingStepHours = 2.0;
	double LivingClearRadius = 60.0;
};

// The six attributes and four skills, in a fixed order (save files and the network use the index).
enum class Attr : uint8_t { Strength, Endurance, Agility, Reflexes, Stamina, Tactical, Count };
enum class Skill : uint8_t { Melee, Marksmanship, Tactics, Fitness, Count };
using Attributes = std::array<double, static_cast<size_t>(Attr::Count)>;
using Skills = std::array<double, static_cast<size_t>(Skill::Count)>;

const char* AttrKey(Attr A);
const char* SkillKey(Skill S);
bool SkillFromKey(const std::string& Key, Skill& Out);

// One item definition (core/item_catalog.gd).
struct ItemDef
{
	double Food = 0.0;
	double Water = 0.0;
	double WeightKg = 0.0;
	bool bRaw = false;
	std::string CooksTo;  // on a campfire: what it becomes (raw food)
	std::string BurnsTo;  // left on too long
	int MaxCarry = 999;   // the most one body carries (gear worn: one)
};
const ItemDef* FindItem(const std::string& Id);

// The persistent state of one character (core/character_data.gd), owned by the server.
struct Character
{
	int LastBirthdayAge = 18;
	// The world calendar's day the character was made on, at StartAge (-1: not known; no aging).
	int StartDay = -1;
	Attributes Attrs{};
	Skills Skl{};
	double Xp = 0.0;
	int Level = 1;
	int FreePoints = 0;
	double Health = 100.0;
	double Fatigue = 0.0;
	double Hunger = 100.0;  // 100 = fed
	double Thirst = 100.0;  // 100 = hydrated
	double FlaskMl = 0.0;
	std::map<std::string, int> Supplies;
	// Gear carried (item ids), counted in the load.
	std::vector<std::string> Inventory;
	// Goods carried for a job (a parcel: Wow::Jobs), counted in the load; not an item of its own.
	double JobKg = 0.0;
	// The guns, rounds, throwables, kits and armour carried (Loadout::WeightKg, Armour::WeightKg),
	// counted in the load.
	double GearKg = 0.0;
	// Wounds (Wow::Wounds): health lost a second to bleeding; a hurt leg (a limp), a hurt arm.
	double BleedRate = 0.0;
	bool bLegWound = false;
	bool bArmWound = false;
	struct Practice
	{
		int Day = -1;
		double Amount = 0.0;
	};
	std::map<std::string, Practice> Practices;
	double Meals = 0.0;
	double NightsSlept = 0.0;

	double Attr(Wow::Attr A) const { return Attrs[static_cast<size_t>(A)]; }
	double& Attr(Wow::Attr A) { return Attrs[static_cast<size_t>(A)]; }
	double Skill(Wow::Skill S) const { return Skl[static_cast<size_t>(S)]; }
	double& Skill(Wow::Skill S) { return Skl[static_cast<size_t>(S)]; }

	// 0.35 Melee + 0.40 Marksmanship + 0.25 Tactics. A measure of training, not a win chance.
	double CombatProficiency() const;
};

// The base everywhere, the creation points dealt out in attribute order (a valid spread).
Attributes DefaultAttributes(const Balance& B);
// A new character from valid inputs: full health, skills at the start value, starter supplies.
Character NewCharacter(const Attributes& A, const Balance& B);

// ---- Character creation ------------------------------------------------------------------
namespace AttributeRules
{
	double TotalBudget(const Balance& B);
	double FreePoints(const Attributes& A, const Balance& B);
	bool CanAdjust(const Attributes& A, Attr Key, double Delta, const Balance& B);
	// "" when valid, otherwise a localization key.
	std::string Validate(const Attributes& A, const Balance& B);
}

namespace NameRules
{
	constexpr int MinLen = 2;
	constexpr int MaxLen = 16;
	// Trims spaces; `Utf8` in, UTF-8 out.
	std::string Normalize(const std::string& Utf8);
	// "" when acceptable, otherwise a localization key. Arabic and Latin letters, Arabic-Indic and
	// Latin digits, space, "_" and "-"; at least one letter; no double spaces; no tatweel.
	std::string Validate(const std::string& Utf8);
}

// ---- Progression and aging ---------------------------------------------------------------
namespace Progression
{
	double XpForLevel(int Level, const Balance& B);
	int AddXp(Character& C, double Amount, const Balance& B);
	bool SpendPoint(Character& C, Attr Key, const Balance& B);
	double PracticeMultiplier(const Character& C, const std::string& Activity, int Day, const Balance& B);
	double GainFor(double Value, double Base, double Intensity, double Multiplier, double Cap, const Balance& B);
	struct TrainResult
	{
		std::map<std::string, double> Gains;
		int Levels = 0;
		double Xp = 0.0;  // the experience the training gave (added to the character)
	};
	TrainResult Train(Character& C, const std::string& Activity, double Intensity, int Day, const Balance& B);
	double PhysicalFactor(const Character& C, const Balance& B);
	double WisdomBonus(const Character& C, const Balance& B);
	void ApplyBirthday(Character& C, int NewAge, const Balance& B);
	// The age on world day `Day` (StartAge on its first day, a year more each DaysPerYear days; never
	// below StartAge; StartAge when StartDay is not known).
	int AgeOnDay(const Character& C, int Day, const Balance& B);
	// Every birthday up to `Day` not yet had: the ages reached (ApplyBirthday for each).
	std::vector<int> CatchUpBirthdays(Character& C, int Day, const Balance& B);
}

// ---- Needs -------------------------------------------------------------------------------
namespace Needs
{
	// `ThirstScale`: on water's rate alone (Weather::ThirstIn: the dust faster, rain slower; 0.5 .. 3).
	void Tick(Character& C, double GameHours, double Activity, double Hour, bool bSleeping, const Balance& B, double ThirstScale = 1.0);
	double WaterRate(double Hour, const Balance& B);
	bool IsNight(double Hour, const Balance& B);
	void TickHealth(Character& C, double Dt, const Balance& B);
	double StaminaFactor(const Character& C, const Balance& B);
	double RegenFactor(const Character& C, const Balance& B);
	void AddItem(Character& C, const std::string& Id, int Count = 1);
	bool TakeItem(Character& C, const std::string& Id, int Count = 1);
	struct EatResult
	{
		bool bOk = false;
		std::string Error;
		bool bSick = false;
	};
	EatResult Eat(Character& C, const std::string& Id, const Balance& B);
	double DrinkFlask(Character& C, const Balance& B);
	void DrinkFromSource(Character& C);
	double RefillFlask(Character& C, const Balance& B);
	bool CanSleep(const Character& C, double Hour, const Balance& B);
	double HoursUntilWake(double Hour, const Balance& B);
	void Sleep(Character& C, double Hours, const Balance& B);
}

// ---- Vitals ------------------------------------------------------------------------------
struct Vitals
{
	double Stamina = 0.0;
	double RegenCooldown = 0.0;

	static double MaxStamina(const Character& C, const Balance& B);
	static double MaxHealth(const Character& C, const Balance& B);
	static double EnduranceFactor(const Character& C, const Balance& B);
	static double FatigueRate(const Character& C, const Balance& B);
	static double SprintCostFactor(const Character& C);
	static double CarryCapacity(const Character& C, const Balance& B);
	static double LoadKg(const Character& C);
	static bool IsOverloaded(const Character& C, const Balance& B);
	static double SpeedFactor(const Character& C, const Balance& B);
	static double InjuryThreshold(const Character& C, const Balance& B);
	static bool IsInjured(const Character& C, const Balance& B);
	static double JumpFactor(const Character& C, const Balance& B);
	static double StrikeTimeFactor(const Character& C, const Balance& B);
	// The cone a shooter holds a gun in (on every weapon's spread; 1 at Marksmanship 50, Reflexes 5,
	// rested): steadier with Marksmanship and Reflexes, wider with fatigue (counted in steps of
	// AimFatigueStep, so the shooter's machine and the server agree as it changes).
	static double AimFactor(double Marksmanship, double Reflexes, double Fatigue, const Balance& B);
	// Out of breath (the test bed's Player.winded and NetPlayer.winded): from below BreathShort of
	// the most stamina until it is back over BreathBack; the hard breathing is heard meanwhile.
	static constexpr double BreathShort = 0.2;
	static constexpr double BreathBack = 0.45;
	static constexpr double BreathEvery = 1.35;  // seconds between breaths
	static bool WindedAfter(bool bWas, double StaminaShare);

	void Reset(const Character& C, const Balance& B);
	bool Spend(Character& C, double Amount, const Balance& B);
	bool Drain(Character& C, double Amount, const Balance& B);
	void Strain(Character& C, double Effort, double Dt, const Balance& B);
	void Tick(Character& C, double Dt, bool bResting, const Balance& B, double RegenScale = 1.0);

private:
	void Exert(Character& C, double Amount, const Balance& B);
};

// ---- Ground and wind ---------------------------------------------------------------------
namespace Terrain
{
	Balance::Surface Spec(const std::string& Surface, const Balance& B);
	double Grade(const Vec3& MoveDir, const Vec3& FloorNormal);
	double SpeedFactor(const std::string& Surface, double Grade, const Balance& B);
	double Effort(const std::string& Surface, double Grade, const Balance& B);
}

// Deterministic: the same time gives the same wind, so server and clients agree without syncing.
struct Wind
{
	double Time = 0.0;
	double Seed = 0.37;

	void Advance(double Dt);
	void SetFixed(Vec2 BlowingTo);
	void Release();
	double Angle(const Balance& B) const;
	double Gust(const Balance& B) const;
	double Speed(const Balance& B) const;
	Vec2 Vector(const Balance& B) const;

	static double Along(const Vec3& MoveDir, Vec2 W);
	static double Strength(Vec2 W, const Balance& B);
	static double AlongStrength(const Vec3& MoveDir, Vec2 W, const Balance& B);
	static double MoveFactor(const Vec3& MoveDir, Vec2 W, const Balance& B);
	static double Effort(const Vec3& MoveDir, Vec2 W, const Balance& B);

private:
	bool bOverride = false;
	Vec2 Fixed;
};

} // namespace Wow
