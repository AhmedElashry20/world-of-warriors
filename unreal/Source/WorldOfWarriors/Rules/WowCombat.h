// World of Warriors: input frames, movement, weapons, hit geometry, lag compensation, grenades,
// armour and the loadout, in standard C++ (no Unreal types). Ported from the Godot test bed
// (core/net: net_input, fps_movement, weapon_data, weapon_sim, hitscan, pose_history, grenade_sim,
// loadout; the vest and helmet of scenes/range). The server steps these with each input frame and
// decides every shot; the owning client steps identical copies only to predict.
//
// Units: metres, seconds, radians (angles in WeaponData are degrees, as tuned). Axes: WowMath.h.
#pragma once

#include "WowMath.h"
#include "WowRules.h"

#include <algorithm>
#include <deque>
#include <string>
#include <vector>

namespace Wow
{

// ---- One tick of player input: the only thing a client sends about itself ----------------
struct Input
{
	static constexpr uint32_t Jump = 1;
	static constexpr uint32_t Sprint = 2;
	static constexpr uint32_t Crouch = 4;
	static constexpr uint32_t Walk = 8;
	static constexpr uint32_t Fire = 16;
	static constexpr uint32_t Aim = 32;
	static constexpr uint32_t Reload = 64;
	static constexpr uint32_t Prone = 128;
	static constexpr uint32_t LeanLeft = 256;
	static constexpr uint32_t LeanRight = 512;
	static constexpr uint32_t Secondary = 1024;  // a level: the pistol in the hands
	static constexpr uint32_t Grenade = 2048;    // held: cooking; released: thrown
	static constexpr uint32_t Use = 4096;
	static constexpr uint32_t Smoke = 8192;      // with Grenade: a smoke
	static constexpr uint32_t Weapon2 = 16384;   // a level: the second long gun
	static constexpr uint32_t Heal = 32768;
	static constexpr uint32_t Flash = 65536;     // with Grenade: a stun grenade
	static constexpr uint32_t Melee = 131072;    // a strike with the fists (pressed)
	static constexpr uint32_t Boost = 262144;    // held: take pills (energy), at any health
	static constexpr uint32_t Holster = 524288;  // a level: the weapon put away, bare fists
	static constexpr uint32_t FireMode = 1048576;  // pressed: the weapon's next fire mode
	static constexpr uint32_t AllButtons = 2097151;
	static constexpr double PitchLimit = 1.45;

	uint32_t Seq = 0;
	Vec2 Move;  // x right, y back (-1 forward), at most unit length
	double Yaw = 0.0;
	double Pitch = 0.0;
	uint32_t Buttons = 0;
	// The server tick (fractional) the client was drawing others at: shots are tested there.
	double ViewTick = 0.0;

	bool Has(uint32_t B) const { return (Buttons & B) != 0; }

	// What the server does with every frame from a client: false for NaN / infinite numbers;
	// otherwise move clamped to unit length, yaw wrapped, pitch clamped, unknown buttons dropped.
	bool Sanitize();
};

// ---- Movement (shared by server simulation and client prediction) ------------------------
namespace Movement
{
	constexpr double AccelGround = 12.0;
	constexpr double AccelAir = 2.5;
	enum Stance : int { Stand = 0, Crouch = 1, Prone = 2, Slide = 3 };
	constexpr double ProneSpeed = 0.9;
	constexpr double SlideTime = 0.8;
	constexpr double SlideBoost = 1.15;
	constexpr double SlideFriction = 1.6;
	constexpr double SlideMinSpeed = 2.6;
	constexpr double LeanRate = 6.0;
	constexpr double LeanOffset = 0.35;
	constexpr double VaultMin = 0.45;
	constexpr double VaultMax = 1.35;
	constexpr double VaultTime = 0.42;
	constexpr double ClimbMax = 2.2;
	constexpr double ClimbTime = 0.85;
	constexpr double WindowTime = 0.75;
	constexpr double WindowSillMin = 0.7;
	constexpr double WindowSillMax = 1.4;
	constexpr double WindowRoom = 0.7;
	constexpr double VaultReach = 1.2;

	bool IsSprinting(const Input& In);
	double WishSpeed(const Input& In, const Balance& B, double AdsFactor = 1.0);
	Vec3 WishDir(const Input& In);
	Vec3 StepVelocity(const Vec3& Vel, const Input& In, bool bOnFloor, double Dt, const Balance& B, double Gravity, double AdsFactor = 1.0);
	Vec3 SlideVelocity(const Vec3& Vel, bool bOnFloor, double Dt, double Gravity);
	double LeanToward(double Lean, const Input& In, double Dt, bool bAllowed);
	Vec3 LeanOffsetFor(double Yaw, double Lean);
	// What an obstacle `Height` metres over the feet allows: 0 none, 1 vault, 2 climb.
	int ObstacleMove(double Height);
}

// ---- A firearm's tunables (a Data Table row in Unreal) ------------------------------------
enum class FireMode : unsigned char
{
	Auto,
	Burst,
	Single,
};
// "auto burst single" (data/weapons/fire_modes.json, in its order: the first is the one it starts in).
std::vector<FireMode> FireModesOf(const std::string& Text);

struct WeaponData
{
	std::string Id = "rifle";
	std::string Category;
	int UnlockLevel = 1;
	// Damage
	double Damage = 25.0;
	double HeadshotMultiplier = 2.0;
	double FalloffStart = 30.0;
	double FalloffEnd = 70.0;
	double MinDamageFactor = 0.7;
	double MaxRange = 300.0;
	int Pellets = 1;
	double PelletSpread = 0.0;  // degrees
	// Handling
	bool bAutomatic = true;
	double RoundsPerMinute = 750.0;
	std::vector<FireMode> FireModes;  // none: automatic and single, or single alone (Modes)
	int BurstRounds = 3;
	double BurstRpm = 0.0;            // 0: the weapon's own rate
	int Magazine = 30;
	int Reserve = 120;
	double ReloadTime = 2.1;
	double ReloadEmptyTime = 2.6;
	bool bReloadPerRound = false;
	double AdsTime = 0.22;
	double AdsMoveFactor = 0.7;
	double SprintOutTime = 0.15;
	double EquipTime = 0.6;
	// Spread (degrees)
	double SpreadHip = 2.4;
	double SpreadAds = 0.12;
	double SpreadMove = 1.6;
	double SpreadAir = 3.0;
	double SpreadCrouchFactor = 0.75;
	double SpreadPerShot = 0.18;
	double SpreadMaxBloom = 1.8;
	double SpreadRecovery = 6.0;
	// Recoil (degrees)
	double RecoilUp = 0.55;
	double RecoilSide = 0.22;
	double RecoilAdsFactor = 0.75;
	double RecoilRecovery = 5.0;
	// Its burst's own way (data/weapons/recoil_patterns.json): how many shots go straight up, how much
	// it climbs after them, how wide and how fast it swings aside, to which side, and the chance in it.
	// Unset (-1 or 0) comes from the weapon's id.
	int PatternStraight = -1;
	double PatternClimb = 1.0;
	double PatternWidth = 0.0;
	double PatternPace = 0.0;
	int PatternSide = 0;
	double PatternJitter = -1.0;
	// Presentation (client only)
	bool bScope = false;
	double AdsFovFactor = 0.72;
	std::string Sound;        // the recording its shots use (empty: the id)
	double SoundPitch = 1.0;
	double KickBack = 0.045;     // metres the weapon jumps back in the hands
	double KickRot = 4.0;        // degrees its muzzle jumps
	double CameraPunch = 0.6;    // how hard a shot shakes the head
	// Weight (data/weapons/weights.json by category): the gun empty, one round.
	double WeightKg = 3.6;
	double RoundKg = 0.012;
	// The wind's push on its bullet (Ballistics::DriftAt; data/weapons/weights.json by category).
	double DriftK = 1.0e-6;
	// Its round's speed leaving the barrel (m/s) and the range the sights are set for (Ballistics::DropAt).
	double MuzzleSpeed = 900.0;
	double ZeroRange = 100.0;

	const std::string& SoundKind() const { return Sound.empty() ? Id : Sound; }

	double FireInterval() const { return 60.0 / RoundsPerMinute; }
	double BurstInterval() const { return BurstRpm > 0.0 ? 60.0 / BurstRpm : FireInterval(); }
	std::vector<FireMode> Modes() const;
	double DamageAt(double Distance, bool bHeadshot) const;

	// The four built-in weapons (data/weapons/*.tres in the test bed).
	static WeaponData Rifle();
	static WeaponData Marksman();
	static WeaponData Pistol();
	static WeaponData Shotgun();
};

// A shot's direction: yaw and pitch, radians.
struct ShotDir
{
	double Yaw = 0.0;
	double Pitch = 0.0;
};

struct WeaponStepResult
{
	std::vector<ShotDir> Shots;  // one per pellet
	int Fired = 0;               // trigger shots
	bool bReloadStarted = false;
	bool bReloadDone = false;
	bool bRoundIn = false;
	bool bDry = false;
	bool bModeChanged = false;
};

// ---- One held firearm: ammo, timing, reload, aim, spread, recoil --------------------------
// Random spread comes from a seed both sides know (player, input seq, shot number), so the
// shooter's predicted tracers match the server's bullets. Recoil is added to the look on both
// machines, so a modified client cannot remove it.
struct WeaponSim
{
	static constexpr double MaxRecoilUp = 9.0;
	static constexpr double MaxRecoilSide = 4.0;
	static constexpr double PatternJitter = 0.25;
	// The trigger pulled out of a run brings the gun up in this share of its wait.
	static constexpr double TriggerSprintOut = 1.0 / 6.0;
	static constexpr int PatternStraight = 3;

	WeaponData Data;
	int Ammo = 0;
	int Reserve = 0;
	double Cooldown = 0.0;
	double ReloadLeft = 0.0;
	double Ads = 0.0;
	double Bloom = 0.0;
	Vec2 Recoil;  // degrees: X up, Y side (positive turns left)
	int Burst = 0;
	double SprintOut = 0.0;
	int Mode = 0;            // which of the weapon's fire modes is set
	bool bModeHeld = false;
	int BurstLeft = 0;       // rounds of a burst still to come
	// The shooter's own steadiness on the cone (Vitals::AimFactor: Marksmanship, Reflexes,
	// fatigue; 1 average). Set by the loadout each step.
	double AimScale = 1.0;
	// On its kick (Wounds::KickFactor: a hurt arm cannot hold it down).
	double KickScale = 1.0;

	FireMode ModeNow() const;
	explicit WeaponSim(const WeaponData& D = WeaponData());
	void Refill();
	bool IsReloading() const { return ReloadLeft > 0.0; }
	// Cone half-angle, degrees.
	double Spread(double Speed, bool bGrounded, bool bCrouching, double RunSpeed, double SkillFactor = 1.0) const;
	WeaponStepResult Step(const Input& In, double Dt, double Speed, bool bGrounded, bool bSprinting, double RunSpeed, uint64_t SeedBase);
	// The side kick (in RecoilSide units) of shot `Burst` (1: the first) of a burst: each weapon
	// its own swing, the same every burst, so a player learns to pull against it.
	static double PatternSide(const WeaponData& D, int Burst);
	// How many of its shots go straight up before it swings aside.
	static int StraightOf(const WeaponData& D);
};

// ---- Hit geometry (lag compensation tests past poses without moving physics bodies) -------
struct Hit
{
	bool bHit = false;
	double Dist = 0.0;
	bool bHead = false;
};

namespace Hitscan
{
	constexpr double HeadRadius = 0.13;
	constexpr double HeadStand = 1.66;
	constexpr double HeadCrouch = 1.0;
	constexpr double HeadCrouchAhead = 0.25;
	constexpr double BodyRadius = 0.27;
	constexpr double BodyBottom = 0.12;
	constexpr double BodyTopStand = 1.28;
	constexpr double BodyTopCrouch = 0.8;
	constexpr double ProneRadius = 0.22;
	const Vec3 ProneHead{0.0, 0.24, -0.6};
	const Vec3 ProneBodyBack{0.0, 0.18, 0.85};
	const Vec3 ProneBodyFront{0.0, 0.2, -0.4};
	const Vec3 SlideHead{0.0, 0.68, 0.3};
	const Vec3 SlideBodyFeet{0.0, 0.15, -0.72};
	const Vec3 SlideBodyBack{0.0, 0.36, 0.12};

	double RaySphere(const Vec3& O, const Vec3& D, const Vec3& C, double R);
	double RayCapsule(const Vec3& O, const Vec3& D, const Vec3& A, const Vec3& B, double R);
	Hit HitPose(const Vec3& O, const Vec3& D, const Vec3& Feet, int Stance, double Yaw, double Lean, double MaxDist);
	inline Hit HitPlayer(const Vec3& O, const Vec3& D, const Vec3& Feet, bool bCrouching, double MaxDist)
	{
		return HitPose(O, D, Feet, bCrouching ? Movement::Crouch : Movement::Stand, 0.0, 0.0, MaxDist);
	}
}

// Where one player was, tick by tick, for the last second.
struct Pose
{
	Vec3 Feet;
	int Stance = Movement::Stand;
	bool bAlive = true;
	double Yaw = 0.0;
	double Lean = 0.0;
};

class PoseHistory
{
public:
	static constexpr int MaxTicks = 60;

	void Record(double Tick, const Pose& P);
	void Clear();
	// Interpolated at a fractional tick, clamped to what is stored; false when empty.
	bool Sample(double AtTick, Pose& Out) const;
	double OldestTick() const { return Ticks.empty() ? -1.0 : Ticks.front(); }

private:
	std::deque<double> Ticks;
	std::deque<Pose> Poses;
};

// ---- Armour (PROJECT_NOTES.md: vest -35% and wears per hit; a helmet for the head) --------------
// Vests and helmets come in three levels (the owner, Nov 1: "from the weakest to the strongest",
// as PUBG's; the test bed's NetPlayer.VEST_SHARES): each its own share of a hit and its own wear.
// Level 2 is the vest and helmet of PROJECT_NOTES.md (35%, 30%); a level of 0 with a condition (armour
// from before the levels, a Life-mode kit) is read as level 2.
struct Armour
{
	static constexpr double VestShare = 0.35;
	static constexpr double VestWear = 12.0;
	static constexpr double HelmetShare = 0.3;
	static constexpr double HelmetWear = 25.0;
	static constexpr int Levels = 3;
	static constexpr double VestShares[Levels] = {0.25, 0.35, 0.5};
	static constexpr double VestWears[Levels] = {15.0, 12.0, 9.0};
	static constexpr double HelmetShares[Levels] = {0.2, 0.3, 0.45};
	static constexpr double HelmetWears[Levels] = {30.0, 25.0, 18.0};
	// The level whose numbers a worn `Level` uses (1..3; anything else: 2).
	static int LevelOf(int Level) { return Level >= 1 && Level <= Levels ? Level : 2; }
	// Whether a vest or helmet of `Level` in `Condition` is better than the one worn (`WornLevel`
	// in `Worn`; 0: none): a higher level, or the same in better condition.
	static bool Better(int Level, double Condition, int WornLevel, double Worn)
	{
		return Worn <= 0.0 || LevelOf(Level) > LevelOf(WornLevel) || (LevelOf(Level) == LevelOf(WornLevel) && Condition > Worn);
	}

	static constexpr double VestKg = 6.0;  // a carrier with light plates (it stops 35%)
	static constexpr double HelmetKg = 1.4;

	double Vest = 0.0;    // condition 0..100 (0: none)
	double Helmet = 0.0;
	int VestLevel = 0;    // 1..3 (0: read as 2, see LevelOf)
	int HelmetLevel = 0;

	// What is worn weighs (a vest or a helmet with any condition left).
	double WeightKg() const { return (Vest > 0.0 ? VestKg : 0.0) + (Helmet > 0.0 ? HelmetKg : 0.0); }

	// The damage that gets through a hit from a weapon, wearing what took it. The vest does not
	// cover the head; the shrinking zone ignores both (bFromWeapon false).
	double Absorb(double Damage, bool bHead, bool bFromWeapon);
};

// ---- A thrown fragmentation grenade ------------------------------------------------------
struct RayHit
{
	bool bHit = false;
	Vec3 Position;
	Vec3 Normal;
};

class IRayWorld
{
public:
	virtual ~IRayWorld() = default;
	// The first static surface between From and To.
	virtual RayHit Ray(const Vec3& From, const Vec3& To) const = 0;
};

struct GrenadeSim
{
	static constexpr double Fuse = 3.5;
	static constexpr double ThrowSpeed = 18.0;
	static constexpr double ThrowLift = 0.12;
	static constexpr double Radius = 0.05;
	static constexpr double Restitution = 0.35;
	static constexpr double SurfaceKeep = 0.6;
	static constexpr double RollDrag = 2.5;
	static constexpr double MaxDamage = 150.0;
	static constexpr double Inner = 1.2;
	static constexpr double Outer = 7.0;

	Vec3 Position;
	Vec3 Velocity;
	double FuseLeft = Fuse;
	bool bResting = false;
	double Gravity = 9.8;

	static Vec3 ThrowVelocity(double Yaw, double Pitch, const Vec3& Carried);
	// {pitch, flight seconds, 1} for a throw landing at `To` (low arc, or the high lob), or all
	// zero when out of reach.
	static Vec3 AimToLand(const Vec3& From, const Vec3& To, double Gravity = 9.8, bool bHigh = false);
	static std::vector<Vec3> FlightPoints(const Vec3& From, double Yaw, double Pitch, double Seconds, int N, double Gravity = 9.8);
	static double DamageAt(double Distance);
	// Advances; true when the fuse has run out (explode now).
	bool Step(double Dt, const IRayWorld& World);
};

// ---- Parked cars and market stalls under fire -------------------------------------------
// A parked car takes ten shots, whoever fires them and with whatever: it smokes, burns, and with the tenth
// goes up as a grenade does (GrenadeSim's own numbers). A grenade beside it counts for as many shots as
// it does harm there.
struct CarHarm
{
	static constexpr double Shots = 10.0;
	static constexpr double SmokesAt = 5.0;
	static constexpr double BurnsAt = 8.0;
	static constexpr double FruitReach = 4.5;   // metres a blast empties a stall at
	enum class Stage : int { Whole = 0, Smokes = 1, Burns = 2, Gone = 3 };

	double Taken = 0.0;

	// One pellet of a shot that sends `Pellets` (a shotgun's whole shell is one shot).
	Stage Pellet(int Pellets) { return Take(1.0 / (Pellets > 1 ? Pellets : 1)); }
	Stage Blast(double Metres) { return Take(Shots * GrenadeSim::DamageAt(Metres) / GrenadeSim::MaxDamage); }
	Stage Now() const
	{
		// (Eight eighths of ten shells are ten, whatever the last binary digit says.)
		constexpr double Hair = 1.0e-6;
		return Taken >= Shots - Hair ? Stage::Gone : Taken >= BurnsAt - Hair ? Stage::Burns : Taken >= SmokesAt - Hair ? Stage::Smokes : Stage::Whole;
	}

private:
	Stage Take(double Share)
	{
		Taken += Share;
		return Now();
	}
};

// Fire a man stands in: a burning car's, and the fuel's that ran out under it. A vest does not help.
struct Flames
{
	static constexpr double PerSecond = 12.0;   // health
	static constexpr double Every = 0.5;        // seconds from one bite of it to the next
	// What is seen of it on him (it takes no more of his health than the flames he stands in do).
	static constexpr double CatchesIn = 0.6;    // seconds in the flames until his clothes burn
	static constexpr double GoesOutIn = 2.4;    // ... out of them until they are out
	static constexpr double BlackIn = 6.0;      // ... in them until he is black with soot, which stays

	// How far his clothes burn (0..1) and how black they are (0..1), `Dt` seconds on.
	static double Burning(double Was, bool bIn, double Dt) { return std::clamp(Was + (bIn ? Dt / CatchesIn : -Dt / GoesOutIn), 0.0, 1.0); }
	static double Blackened(double Was, double Burning, double Dt) { return std::min(1.0, Was + Burning * Dt / BlackIn); }

	// Whether who stands `Flat` metres (level) from the middle of a flame's foot, his feet `Over` metres above it, is in it.
	// `Wide`: the flame's whole breadth, of which the middle half burns from top to bottom.
	static bool Holds(double Flat, double Over, double Wide) { return Flat < Wide * 0.28 + 0.25 && Over > -1.2 && Over < 1.3; }
};

// ---- Smoke and stun grenades (the test bed's range.gd) ----------------------------------
namespace Throwables
{
	enum Kind : int { Frag = 0, Smoke = 1, Flash = 2 };
	constexpr double SmokeTime = 25.0;    // seconds a cloud stands
	constexpr double SmokeRadius = 3.2;   // metres, once spread
	constexpr double SmokeSpread = 2.5;   // seconds to spread to it
	constexpr double SmokeHeight = 1.2;   // the cloud's middle over the ground
	constexpr double FlashRange = 20.0;
	constexpr double FlashMax = 4.5;      // seconds blinded at full strength

	// The cloud's radius `Age` seconds after it went off (0 once it has cleared).
	double SmokeRadiusAt(double Age);
	// Whether the cloud (on the ground at `At`, `Age` seconds old) stands between A and B.
	bool SmokeBlocks(const Vec3& At, double Age, const Vec3& A, const Vec3& B);
	// How blinding a stun grenade at `At` is for eyes at `Eye` looking along `Forward`: 0 beyond
	// FlashRange, up to 1 close and looking at it; looking away still takes a quarter. (The line
	// of sight is the caller's to check.)
	double FlashStrength(const Vec3& Eye, const Vec3& Forward, const Vec3& At);
}

// ---- The weapons a player carries -------------------------------------------------------
struct LoadoutStepResult : WeaponStepResult
{
	bool bSwitched = false;
	std::string Healed;    // "bandage" / "kit" / "syringe" / "pills" on the tick one is used
	double Throw = -1.0;   // seconds cooked, on the tick a grenade leaves the hand
	bool bThrowSmoke = false;
	bool bThrowFlash = false;
	bool bPin = false;
};

struct Dropped
{
	std::string Kind;  // "gun" / "bandage" / "kit" / "syringe" / "pills" / "" nothing
	int Index = -1;    // the gun's catalog index
	int Ammo = 0;
	int Reserve = 0;
	int Count = 0;
};

// Slot 0 the primary (a catalog long gun), slot 1 the pistol (catalog entry 1), slot 2 a second
// long gun picked up. Switching takes the new weapon's equip time; grenades are cooked while held.
class Loadout
{
public:
	static constexpr int Grenades = 2;
	static constexpr int Smokes = 1;
	static constexpr int Flashes = 1;
	static constexpr double ThrowRecover = 0.45;
	static constexpr double HealBandage = 15.0;
	static constexpr double BandageTime = 4.0;
	static constexpr double KitTime = 6.0;
	static constexpr double HealCap = 75.0;
	static constexpr int MaxBandages = 10;
	static constexpr int MaxGrenades = 4;
	static constexpr int MaxSmokes = 3;
	static constexpr int MaxFlashes = 3;
	static constexpr int MaxKits = 3;
	static constexpr int StartBandages = 2;
	static constexpr int BandageDrop = 3;
	// A syringe (the owner, Nov 1: "if the blood is low, the cure is a syringe that raises it"):
	// HEAL takes it first while below full health (HpMax), in SyringeTime, up to full health.
	static constexpr int MaxSyringes = 2;
	static constexpr double SyringeTime = 5.0;
	// Pills ("boosters he takes any time, that raise his energy"): BOOST at any health, in
	// PillTime, PillBoost energy each (0..BoostMax, PUBG's boost bar). The energy runs down by
	// BoostDrain a second and heals BoostRegen a second while there is any; above BoostFast the
	// run is BoostSpeed faster.
	static constexpr int MaxPills = 5;
	static constexpr int PillDrop = 2;
	static constexpr double PillTime = 2.0;
	static constexpr double PillBoost = 40.0;
	static constexpr double BoostMax = 100.0;
	static constexpr double BoostDrain = 0.6;
	static constexpr double BoostRegen = 0.5;
	static constexpr double BoostFast = 60.0;
	static constexpr double BoostSpeed = 1.06;
	// A backpack (levels 1..3, 0 none): each level carries more of each thing, on top of the Max
	// counts (MaxOf).
	static constexpr int PackLevels = 3;

	std::vector<WeaponSim> Weapons;
	int Slot = 0;
	int Primary = 0;
	int Primary2 = -1;
	int AskedLast = 0;
	int NextPrimary = -1;
	int ClassPrimary = 0;
	double EquipLeft = 0.0;
	int GrenadeCount = Grenades;
	int SmokeCount = Smokes;
	int FlashCount = Flashes;
	bool bCookFlash = false;
	bool bCookSmoke = false;
	int Bandages = StartBandages;
	int Kits = 0;
	int Syringes = 0;
	int Pills = 0;
	double Boost = 0.0;  // the pills' energy, 0..BoostMax
	int Backpack = 0;    // the backpack's level (0: none)
	double HealLeft = 0.0;
	std::string HealKind;
	// The one asked for by its name (its own key; HEAL picks for itself): begun at the next step if it is
	// carried and would do anything.
	std::string HealAsk;
	double HpNow = 100.0;
	double HpMax = 100.0;  // full health (a syringe's end), set by the body before each step
	double HealedTo = -1.0;  // set on the tick a bandage or kit finishes: the new health
	double AimFactor = 1.0;  // the shooter's steadiness (Vitals::AimFactor), on every weapon's cone
	double KickFactor = 1.0;  // a hurt arm's, on every weapon's recoil (Wounds::KickFactor)
	// The body's wounds (the server's, each step): a bandage is worth using to stop a bleeding even
	// at full health, a first-aid kit to mend a hurt limb.
	bool bBleeding = false;
	bool bLimbHurt = false;
	bool bAway = false;      // the weapon put away: the hands are free (Input::Holster)
	double Cook = 0.0;       // seconds cooking (0 none; -1 the button must be released first)
	double ThrowLeft = 0.0;

	explicit Loadout(const std::vector<WeaponData>& Catalog);
	WeaponSim& Current() { return Weapons[static_cast<size_t>(HeldIndex())]; }
	const WeaponSim& Current() const { return Weapons[static_cast<size_t>(HeldIndex())]; }
	int HeldIndex() const;
	void ChoosePrimary(int Index);
	bool IsEquipping() const { return EquipLeft > 0.0; }
	bool IsBusy() const { return EquipLeft > 0.0 || Cook > 0.0 || ThrowLeft > 0.0 || HealLeft > 0.0; }
	std::string HealChoice() const;
	// Whether `Kind` ("bandage", "kit", "syringe", "pills") is carried and worth using now.
	bool MayUse(const std::string& Kind) const;
	// The most of `What` ("bandages", "kits", "grenades", "smokes", "flashes", "syringes",
	// "pills") carried with the backpack worn; -1 for anything else.
	int MaxOf(const std::string& What) const;
	// How long using `Kind` ("bandage", "kit", "syringe", "pills") takes.
	static double UseTime(const std::string& Kind);
	// The energy runs down over `Dt`; returns the health it gives back meanwhile.
	double StepBoost(double Dt);
	// The run's speed factor the energy gives.
	double BoostSpeedFactor() const { return Boost > BoostFast ? BoostSpeed : 1.0; }
	void Refill();
	LoadoutStepResult Step(const Input& In, double Dt, double Speed, bool bGrounded, bool bSprinting, double RunSpeed, uint64_t SeedBase);
	void StripPrimary();
	Dropped Drop(const std::string& What);
	bool PrimaryEmpty() const { return Empty(Primary); }

	// What a soldier carries, by weapon id, to be given back to a new body (Life mode keeps the
	// gear through a death): the guns and their rounds, the throwables, the bandages and kits.
	struct Kit
	{
		struct Gun
		{
			std::string Id;
			int Ammo = 0;
			int Reserve = 0;
		};
		Gun Primary;
		Gun Pistol;
		Gun Primary2;  // Id empty: none
		int Slot = 0;
		int Grenades = 0;
		int Smokes = 0;
		int Flashes = 0;
		int Bandages = 0;
		int Kits = 0;
		int Syringes = 0;
		int Pills = 0;
		int Backpack = 0;
	};
	Kit Pack() const;
	// What it all weighs (the carry load): the guns carried (the pistol and a second long gun
	// always; the first long gun while it has rounds: a stripped one is not carried) with their
	// rounds, the throwables, the bandages and kits.
	static constexpr double GrenadeKg = 0.45;
	static constexpr double SmokeKg = 0.5;
	static constexpr double FlashKg = 0.4;
	static constexpr double BandageKg = 0.05;
	static constexpr double KitKg = 0.4;
	static constexpr double SyringeKg = 0.05;
	static constexpr double PillKg = 0.01;
	static constexpr double BackpackKg[PackLevels] = {0.8, 1.3, 2.0};
	double WeightKg() const;
	// Puts `K` back (a weapon the catalog lacks is skipped; rounds and counts kept within the
	// weapon's and the loadout's limits). False when something had to be dropped or cut.
	bool Unpack(const Kit& K);
	// Picks up catalog weapon `Kind` with `Ammo` / `Reserve`; returns the gun it replaced.
	Dropped Take(int Kind, int Ammo, int Reserve);

private:
	bool Empty(int Index) const;
	std::string StepHeal(const Input& In, double Dt, bool bSprinting);
};

} // namespace Wow
