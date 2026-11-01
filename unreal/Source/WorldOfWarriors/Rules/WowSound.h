// World of Warriors: which sound plays when (client presentation only), standard C++. Ported from
// the Godot test bed (scenes/range/range.gd _footsteps / near misses, range_fx.gd), same numbers,
// plus the time sound takes to arrive (a far shot is heard after its flash).
// - Footsteps: one each stride (0.7 m + 0.08 m per m/s of speed), louder sprinting, quieter
//   walking, crouched and prone; our own well under the others' (an enemy's are what matter).
//   Boots on hard ground (road, rock, gravel, metal), gravel crunch on sand and grass, tile
//   indoors; a landing after a fall of more than 3 m/s thumps and throws up dust in the sand.
// - Gunshots: our own close; others' close within 45 m, the far recording beyond it.
// - A near miss: a bullet passing within 2.5 m of the ear cracks where it passed closest.
// The names are the sound set's keys (the files under assets/audio/, see docs/ASSETS.md).
#pragma once

#include "WowCombat.h"
#include "WowMath.h"

#include <cstdint>
#include <string>
#include <vector>

namespace Wow::Sound
{

constexpr double FarShot = 45.0;          // metres: beyond, the far recording
constexpr double SpeedOfSound = 343.0;    // m/s, dry air at 20 °C
constexpr double CrackWithin = 2.5;       // metres from the ear
constexpr double LandingFall = 3.0;       // m/s down on touching the ground: a landing thump
constexpr double RunDustSpeed = 4.0;      // m/s: running in sand kicks some up
constexpr double TeleportStep = 2.0;      // metres in one update: moved, not walked (no step)
constexpr int BootTakes = 9;
constexpr int GravelTakes = 10;
constexpr int TileTakes = 9;
constexpr int CrackTakes = 3;

enum class Ground : int { Soft = 0, Hard = 1, Indoor = 2 };

// Hard under the boots: the rules' surface names ("road", "rock" ...; "metal" too).
Ground GroundFor(const std::string& Surface, bool bIndoor);

struct Step
{
	bool bStep = false;
	bool bLanding = false;
	double VolumeDb = 0.0;
	double Dust = 0.0;   // 0 none; else the strength of the cloud (sand only)
};

// One walker's footsteps, updated as it moves (any rate).
class Strider
{
public:
	// `Feet` metres; `Velocity` m/s; `Stance` Movement's (0 stand, 1 crouch, 2 prone); `bOwn`: the
	// listener's own body.
	Step Update(const Vec3& Feet, const Vec3& Velocity, bool bGrounded, bool bAlive, int Stance, bool bSprinting, Ground Under,
		bool bOwn);

private:
	bool bStarted = false;
	Vec3 Last;
	double Walked = 0.0;
	double Fall = 0.0;
};

double StrideLength(double Speed);
double StepVolumeDb(int Stance, bool bSprinting, bool bOwn);

// Sound set keys. `Take` picks among the recordings (any number; wrapped).
std::string StepKey(Ground Under, int Take);
std::string GunshotKey(const std::string& Kind, double Distance, bool bOwn);
std::string CrackKey(int Take);

// Seconds a sound takes to reach an ear `Distance` metres away.
inline double Delay(double Distance) { return Distance > 0.0 ? Distance / SpeedOfSound : 0.0; }

// The weapon's handling heard by its holder (range.gd _local_effects): the magazine out at the
// start of a reload and in at 55% of it, the bolt at 85% when it was empty; the click of an empty
// gun; a weapon drawn; a grenade's pin; a shotgun shell going in; the pump 0.28 s after each shot of
// a pump gun. `Held` is the weapon after the step (its reload time left, its ammo).
struct Cue
{
	std::string Key;
	double Delay = 0.0;
	double VolumeDb = 0.0;
};
std::vector<Cue> Handling(const LoadoutStepResult& Step, const WeaponSim& Held);
// The hit marker's sound for the shooter (range_hud.gd): a kill, else a head, else a body.
Cue HitCue(bool bHead, bool bKilled);

// Whether a bullet from `From` to `To` passes close to `Ear` (not its own shooter's: it must have
// travelled a little first, and not end at the ear); `Where` the closest point on its way.
bool NearMiss(const Vec3& From, const Vec3& To, const Vec3& Ear, Vec3& Where);

// Whether a ray from the ear towards a sound (its source SourceLift over the ground at `At`) that
// stopped `HitToSource` metres short of it, at height `HitY`, means the sound is muffled: past
// GroundMargin it is a wall; within it, the ground the sound stands on, except seen from below, a
// floor (a house's floor is one face, SourceLift under a step): steps upstairs are heard through it
// muffled (the test bed's RangeFx.occluded).
constexpr double SourceLift = 0.4;
constexpr double GroundMargin = 0.6;
bool Muffled(double HitToSource, double HitY, double EarY, double AtY);

// The place round the listener (scenes/range/ambience.gd): open (no roof over it), covered (a
// roof, open sides: a souq), inside (a roof and walls nearly all round: WallsRound of WallRays rays
// meet a wall). Its enclosure: 0, 0.35, 1.
constexpr double RoofRay = 10.0;       // metres up for a roof
constexpr double WallRay = 12.5;       // metres round for a wall
constexpr int WallRays = 8;
constexpr int WallsRound = 7;
constexpr double WallHeights[2] = {-0.7, 1.0};  // from the eye: under sills, over lintels
constexpr double PlaceEvery = 0.25;    // seconds between looks
double EnclosureOf(bool bRoof, int WallsHit);
// The wind's loop (dB): -8 in the open as the test bed, -20 heard through walls; quieter in a calm
// (-6 dB), louder in a gale (+2 dB) and a sandstorm (+4 dB more). `Strength` Wind::Strength 0..1.
double WindDb(double Enclosure, double Strength, double Dust);

}  // namespace Wow::Sound
