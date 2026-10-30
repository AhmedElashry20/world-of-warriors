// World of Warriors: how shots, impacts, dust and blasts look (client presentation only), standard
// C++. Ported from the Godot test bed (scenes/range/range_fx.gd), same numbers. The engine draws them
// with one generic puff effect driven by these numbers, a beam for the tracer, decals for holes and
// scorch marks, and a short light for the muzzle flash.
#pragma once

#include "WowMath.h"

#include <array>
#include <string>

namespace Wow::Fx
{

// ---- Tracers: a streak flying at TracerSpeed from a little ahead of the muzzle ----------------
constexpr double TracerSpeed = 420.0;   // m/s (slower than a bullet, so the eye can follow it)
constexpr double TracerLength = 2.2;    // metres
constexpr double TracerStart = 1.5;     // metres ahead of the muzzle (not over the sight)
constexpr int MaxTracers = 24;

class Tracer
{
public:
	// False when the shot is shorter than a metre (nothing to draw).
	bool Start(const Vec3& From, const Vec3& To);
	// Moves it on; false once it has gone past its end (hide it). `Head`/`Tail`: the streak now.
	bool Step(double Dt, Vec3& Head, Vec3& Tail);
	bool Active() const { return bActive; }

private:
	Vec3 From;
	Vec3 Dir;
	double Travelled = 0.0;
	double Total = 0.0;
	bool bActive = false;
};

// ---- Impacts ------------------------------------------------------------------------------
enum class Surface : int { None = 0, Sand = 1, Concrete = 2, Flesh = 3, Metal = 4 };

// What a bullet struck, by the rules' surface names (a character: Flesh).
Surface SurfaceFor(const std::string& Name);

struct Colour
{
	double R = 1.0, G = 1.0, B = 1.0, A = 1.0;
};

// One burst of the generic puff: `Count` cards living `Life` s, thrown out at SpeedMin..SpeedMax m/s
// within `Spread` degrees of the direction, `Size` metres, pulled by `Gravity` (m/s², up +).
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
	bool bAdditive = false;
	double Flat = 0.0;  // > 0 keeps it near the ground (a ring rolling outwards)
};

struct Impact
{
	Puff Look;
	std::string SoundStem;  // "impact_sand" -> impact_sand_1 .. _<Takes>
	int SoundTakes = 0;
	double VolumeDb = 0.0;
	bool bHole = false;     // a bullet hole decal (not in flesh)
};

Impact ImpactFor(Surface S);
std::string ImpactSoundKey(const Impact& I, int Take);

constexpr int MaxHoles = 64;
constexpr double HoleSize = 0.09;  // metres across

// A ring of `N` slots reused oldest first (bullet holes, puffs).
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

// ---- Dust: feet in the sand, a landing, carried by the wind ------------------------------
constexpr double WindPush = 0.8;  // m/s² of drift per m/s of wind
Puff Dust(double Strength, const Vec3& Carried, const Vec3& Wind);

// ---- The muzzle flash: a short light (and a flash card) ---------------------------------
constexpr double FlashTime = 0.05;      // seconds
constexpr double FlashSize = 0.35;      // metres
constexpr double FlashLightTime = 0.06; // seconds the light lasts
constexpr double FlashLightRange = 4.0; // metres it lights

// ---- A grenade's blast: four layers, a flash, three lights and a scorch mark ---------------
struct BlastLayer
{
	double Height = 0.0;   // metres over the point
	Puff Look;
	bool bWindCarried = false;
};
std::array<BlastLayer, 4> BlastLayers(const Vec3& Wind);
constexpr double BlastFlashSize = 6.0;
constexpr double BlastFlashTime = 0.1;
constexpr double ScorchTime = 30.0;
constexpr double ScorchSize = 3.2;
// How dark the scorch mark still is `Age` seconds on (full for half its time, then fading).
double ScorchAlpha(double Age);

}  // namespace Wow::Fx
