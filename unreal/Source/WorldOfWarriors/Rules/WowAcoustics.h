// World of Warriors: what a place does to a sound, standard C++ (client presentation only). From how far
// the walls stand round the ear (a few rays) comes the kind of place; from that, how a shot dies away in it
// (which tail is laid under the shot), how the steps ring, how much of the city comes in. The nearest walls
// throw a shot back by themselves: each a copy of it, late by the way it went, weaker and from the wall.
// - Loud things come first: a blast or a near shot pushes the city down for a moment (Duck), so that in a
//   fight one hears the fight. The numbers of the blast are the test bed's (data/audio/mix.json).
#pragma once

#include "WowMath.h"

#include <string>
#include <vector>

namespace Wow::Acoustics
{

enum class Place : int { Open, Square, Street, Lane, Covered, Room };
constexpr int PlaceKinds = 6;

constexpr int Rays = 16;               // round the ear, level
constexpr double FarRay = 75.0;        // metres
constexpr double LaneWide = 5.5;       // from wall to wall: narrower is a lane
constexpr double StreetWide = 24.0;    // ... narrower is a street
constexpr int SquareWalls = 5;         // of the rays: a place with houses round it, else open ground
constexpr double RoomWall = 12.5;      // metres: a wall of the room one is in

// What the rays met: metres to it, below 0 where they met nothing.
struct Look
{
	double Up = -1.0;
	double Side[Rays] = {-1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1};
};
Place PlaceOf(const Look& L);
const char* PlaceName(Place P);
// How shut in it is: 0 open .. 1 inside (Wow::Sound::EnclosureOf's measure, with the alley's 0.2).
double EnclosureOf(Place P);

enum class Weight : int { Light, Heavy, Boom };
// A pistol and a submachine gun are light; the rest heavy.
Weight WeightOf(const std::string& SoundKind);
std::string TailKey(Place P, Weight W, int Take);
// The tail's loudness (dB): one's own shot, or one `Distance` metres off (of a far shot the place's answer
// is most of what comes); a suppressed one leaves little.
double TailDb(Place P, Weight W, double Distance, bool bOwn, bool bSuppressed);

struct Echo
{
	Vec3 At;             // on the wall
	double Delay = 0.0;  // seconds after the shot itself
	double Db = 0.0;     // under it
};
constexpr double EchoAfter = 0.045;    // seconds: sooner than this it is one with the shot (the tail has it)
constexpr double EchoWall = 2.5;       // dB lost in the wall
// The slaps of the walls that throw a shot at `Source` back to `Ear` (L: the rays round the ear, the first
// along +X, turning towards +Z), the strongest first, none within 60 ms of another.
std::vector<Echo> Echoes(const Vec3& Ear, const Vec3& Source, const Look& L, int Most);

// How the steps and hands ring in a place (the engine's reverb): seconds to die, and how much of it (0 .. 1).
struct Ring
{
	double Seconds = 0.5;
	double Wet = 0.0;
	double Bright = 0.8;     // 0 .. 1: how much of the top the walls give back
};
Ring RingOf(Place P);

// How a shot falls with the way it comes (the test bed's voices, scenes/range/range_fx.gd): as one over the
// distance from ShotUnit on, out to its kind's own reach; the air takes the top first.
constexpr double ShotUnit = 12.0;          // metres
constexpr double SuppressedReach = 60.0;   // metres: a can keeps it a near sound
double ShotReach(const std::string& SoundKind);
// dB under the recording's own level (-80: past its reach).
double ShotDb(const std::string& SoundKind, double Distance, bool bSuppressed);
double BlastDb(double Distance);
// What is left of the top (Hz) after `Distance` metres of air.
double AirTop(double Distance);
// The body under one's own shot: the punch in the shoulder ("shot_body", _light, _heavy).
std::string BodyKey(const std::string& SoundKind);
// Which take of a shot is heard: the close or the far one (Wow::Sound), or the can's.
std::string SuppressedKey(const std::string& SoundKind);

// A bullet going by without a crack: where it is nearest the ear, when within `Within` metres of it (never
// its own shooter's beginning, nor where it struck).
bool Passing(const Vec3& From, const Vec3& To, const Vec3& Ear, double Within, Vec3& Where);
constexpr double WhizzWithin = 8.0;    // metres
constexpr int WhizzTakes = 6;
std::string WhizzKey(int Take);

// How far a shot silences those who live there (Wow::Ambience::Scene::Bang).
double Frightens(bool bSuppressed);

// Loud things push the city down and let it back.
class Duck
{
public:
	// Down by `Db` (negative), wholly for `Hold` seconds, then back over `Back` seconds.
	void Push(double Db, double Hold, double Back);
	double Step(double Dt);
	double Db() const { return Now; }

private:
	double Deep = 0.0;
	double Held = 0.0;
	double Over = 1.0;
	double Age = 1e9;
	double Now = 0.0;
};
// What a shot does to the city (dB): one's own the most, another's by its distance.
double DuckOfShot(double Distance, bool bOwn, bool bSuppressed);
constexpr double BlastDuckDb = -14.0;
constexpr double BlastDuckSeconds = 2.5;
constexpr double BlastRing = 14.0;         // metres: nearer, the ears ring
// The ringing after a blast (dB; -80: none), and after a stun grenade.
double RingAfterBlast(double Distance);
double RingAfterFlash(double Distance);

} // namespace Wow::Acoustics
