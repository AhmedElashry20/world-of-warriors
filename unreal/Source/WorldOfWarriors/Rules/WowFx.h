// World of Warriors: how shots, impacts, blood, dust and blasts look (client presentation only),
// standard C++. The numbers the Godot test bed has are its own (scenes/range/range_fx.gd): the
// tracers, which rounds are tracers, the ricochets, the sounds, the dust at the feet; what is
// drawn with them is Fx/WowFxSubsystem's.
#pragma once

#include "WowMath.h"

#include <string>

namespace Wow::Fx
{

struct Colour
{
	double R = 1.0, G = 1.0, B = 1.0, A = 1.0;
};

// ---- Tracers: a streak flying at TracerSpeed from a little ahead of the muzzle ----------------
constexpr double TracerSpeed = 420.0;   // m/s (slower than a bullet, so the eye can follow it)
constexpr double TracerLength = 4.0;    // metres
constexpr double TracerStart = 1.5;     // metres ahead of the muzzle (not over the sight)
constexpr int MaxTracers = 24;
constexpr int TracerEvery = 4;          // one round in four glows (a belt's or a magazine's tracers)
// Whether a shooter's round `N` (1 the first) is a tracer.
bool IsTracerRound(int N);

class Tracer
{
public:
	// False when the shot is shorter than a metre (nothing to draw).
	bool Start(const Vec3& From, const Vec3& To, double InSpeed = TracerSpeed, double InLength = TracerLength);
	// Moves it on; false once it has gone past its end (hide it). `Head`/`Tail`: the streak now.
	bool Step(double Dt, Vec3& Head, Vec3& Tail);
	bool Active() const { return bActive; }

private:
	Vec3 From;
	Vec3 Dir;
	double Speed = TracerSpeed;
	double Length = TracerLength;
	double Travelled = 0.0;
	double Total = 0.0;
	bool bActive = false;
};

// ---- Impacts ------------------------------------------------------------------------------
enum class Surface : int
{
	None = 0,
	Sand,
	Concrete,
	Flesh,
	Metal,
	Plaster,
	Limestone,
	Mud,
	Asphalt,
	Wood,
	Glass,
	Water,
	Cloth,
	Tile,
	Count
};

// What a bullet struck, by the rules' surface names (a character: Flesh).
Surface SurfaceFor(const std::string& Name);

enum class Chip : int { Stone, Splinter, Shard, Drop };

struct Impact
{
	// The jet of dust out of the wall: how plain (0 .. 1), how far it stands out (metres), how long
	// it hangs (seconds).
	Colour Dust;
	double DustAmount = 0.0;
	double DustSize = 0.0;
	double DustLife = 0.0;
	// What is broken off: how many, how large (metres), their colour.
	Chip ChipKind = Chip::Stone;
	int Chips = 0;
	double ChipSize = 0.0;
	Colour ChipTint;
	int Sparks = 0;
	// The hole: the cells of the holes' sheet it is picked from, its size (metres), its tint.
	int HoleFirst = 0;
	int HoleCount = 0;
	double HoleSize = 0.0;
	Colour HoleTint;
	bool Hole() const { return HoleCount > 0; }
	// "impact_sand" -> impact_sand_1 .. _<Takes>
	std::string SoundStem;
	int SoundTakes = 0;
	double VolumeDb = 0.0;
	// The odds of a round glancing off: struck flat, struck square.
	double GrazeOdds = 0.0;
	double SquareOdds = 0.0;
};

Impact ImpactFor(Surface S);
std::string ImpactSoundKey(const Impact& I, int Take);

constexpr int MaxHoles = 64;

// ---- Ricochets
constexpr double RicochetGraze = 0.45;   // |cosine| to the wall's normal under which a round glances
constexpr double RicochetHeard = 70.0;   // metres
constexpr double RicochetSpeed = 110.0;  // m/s
constexpr int RicochetTakes = 4;
double RicochetOdds(Surface S, const Vec3& Dir, const Vec3& Normal);
// Where it goes on: mirrored in the wall, flattened toward it, off by `Wobble`.
Vec3 RicochetDir(const Vec3& Dir, const Vec3& Normal, const Vec3& Wobble);

// A ring of `N` slots reused oldest first (bullet holes, stains).
class Ring
{
public:
	explicit Ring(int InN) : N(InN > 0 ? InN : 1) {}
	int Next()
	{
		const int I = At;
		At = (At + 1) % N;
		return I;
	}

private:
	int N;
	int At = 0;
};

// ---- Blood --------------------------------------------------------------------------------
// A wound's mist and drops by what the bullet took off (`Amount`, health points of 100).
struct Wound
{
	int Drops = 0;         // thrown on along the bullet's way
	int BackDrops = 0;     // out of the entry, back toward the shooter
	double Mist = 0.0;     // metres across at its largest
	double MistLife = 0.0; // seconds
	double Speed = 0.0;    // m/s of the fastest drops
	double Spatter = 0.0;  // metres across, on a wall right behind (0: none)
};
Wound WoundFor(double Amount, bool bKilled);
constexpr double SpatterWithin = 2.2;    // metres behind the man a wall still takes it
constexpr double PoolSize = 1.5;         // metres across at the end
constexpr double DownPoolSize = 0.85;    // ... under one who is only knocked down
constexpr double PoolTime = 26.0;        // seconds until it has all but stopped spreading
constexpr double DryTime = 90.0;         // seconds until blood has dried dark
// How much of the pool there is `Age` seconds after the death (0 .. 1), and how dry it is.
double PoolShare(double Age);
double Dryness(double Age);
// Drips from a wounded man: seconds between two, by his health's share (0: he does not drip) and his
// speed (m/s). A man who runs leaves more of them, farther apart.
double DripEvery(double HealthShare, double Speed);

// ---- Dust: feet in the sand, a landing, carried by the wind ------------------------------
constexpr double WindPush = 0.8;  // m/s² of drift per m/s of wind
struct Puff
{
	int Count = 0;
	double Life = 0.0;
	Colour From;
	Colour To;
	double SpeedMin = 0.0;
	double SpeedMax = 0.0;
	double Size = 0.0;
	double Spread = 35.0;
	Vec3 Gravity{0.0, -6.0, 0.0};
	double Flat = 0.0;  // > 0 keeps it near the ground (a ring rolling outwards)
};
Puff Dust(double Strength, const Vec3& Carried, const Vec3& Wind);

// ---- The muzzle: its flash, its gas, its spent case, by how the weapon is held --------------
struct Muzzle
{
	double Flash = 0.0;      // metres across, seen from the front
	double Side = 0.0;       // metres the flame reaches out ahead
	double Light = 0.0;      // the light on what is around (0 .. 1)
	double Gas = 0.0;        // metres the gas puff grows to
	double Heat = 0.0;       // what one round leaves in the barrel (0 .. 1: smoking hot)
	int Case = 0;            // 0 none, 1 rifle, 2 pistol, 3 shotgun shell
	double CaseSpeed = 0.0;  // m/s out of the port
	double CaseDelay = 0.0;  // seconds after the shot (a pump gun's comes with its slide)
};
Muzzle MuzzleFor(const std::string& Hold, bool bSuppressed);
constexpr double FlashTime = 0.045;     // seconds
constexpr double FlashLightTime = 0.05; // seconds the light lasts
constexpr double FlashLightRange = 7.0; // metres it lights
constexpr double BarrelCools = 0.16;    // of the heat, a second

// ---- A grenade's blast
constexpr double BlastHigh = 7.5;        // metres its column stands
constexpr double BlastTime = 5.5;        // seconds it is seen
constexpr double BlastFlashTime = 0.09;
constexpr double ScorchTime = 90.0;
constexpr double ScorchSize = 4.4;
// How dark the scorch mark still is `Age` seconds on (full for half its time, then fading).
double ScorchAlpha(double Age);
// How hard a blast shakes one `Distance` metres off (0 .. 1).
double BlastShake(double Distance);

// ---- What a hurt man sees ------------------------------------------------------------------
class Hurt
{
public:
	// Struck: `Amount` health points, from `Right` / `Ahead` in his own view (a unit's parts; both 0:
	// from nowhere in particular).
	void Struck(double Amount, double Right, double Ahead);
	// `Health` the share left, `bDead`.
	void Step(double Dt, double Health, bool bDead);
	void Clear() { *this = Hurt(); }

	double Left = 0.0, RightSide = 0.0, Top = 0.0, Bottom = 0.0;  // blood at the view's edges
	double Blur = 0.0;
	double Grey = 0.0;
	double Beat = 0.0;   // the heart, at the rim (0 .. 1, a pulse)
	double Dark = 0.0;
	bool bBeat = false;  // a beat fell in this step (its sound)
	bool Any() const;

private:
	double Clock = 0.0;
	double Shock = 0.0;
	double DeadFor = 0.0;
};
constexpr double HurtLow = 0.35;  // the health's share under which the heart is heard

// ---- Lightning: when the next bolt of a rainstorm strikes, from the calendar alone, so that everyone
// sees the same one.
struct Bolt
{
	double At = 0.0;        // seconds of the calendar
	double Bearing = 0.0;   // radians
	double Distance = 0.0;  // metres
	uint32_t Seed = 0;
};
constexpr double BoltEvery = 14.0;  // seconds, on average
constexpr double SoundSpeed = 343.0;
// The bolt of the stretch of BoltEvery seconds that holds `Seconds`.
Bolt BoltAt(double Seconds, uint32_t Seed);
// How bright its flash is `Age` seconds on (0 .. 1): it flickers, three or four strokes down one way.
double BoltLight(double Age, uint32_t Seed);

}  // namespace Wow::Fx
