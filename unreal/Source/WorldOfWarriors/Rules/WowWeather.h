// World of Warriors: the air and the ground under a soldier's feet (PROJECT_NOTES.md section 4: wind,
// surfaces, slopes; section 3: sandstorms), standard C++.
//
// Weather: the calendar is cut into periods (Balance::WeatherPeriod seconds); each period is clear,
// dusty or a sandstorm, picked by a hash of the world's seed and the period's number. So the server
// and every client know the weather from the clock alone, as they know the wind; the change from
// one period to the next is blended over WeatherBlend seconds. A seed of 0 is always clear (the
// team match: the same air for both sides every round).
//
// The dust (0 clear .. 1 a full storm) shortens the enemy's sight, holds the wind up to a storm's
// strength, makes a body thirstier and thickens the fog the client draws.
//
// Going: the ground and the wind together for one step: how fast (a factor on the gait's speed)
// and how hard (the effort: above 1 tires the body and costs a sprint more stamina), as the Godot
// test bed's player does (scenes/player/player.gd).
#pragma once

#include "WowRules.h"

#include <cstdint>
#include <string>
#include <vector>

namespace Wow::Weather
{

enum class Kind : int { Clear, Dusty, Storm, Rain };
const char* KindName(Kind K);

// The period's weather (Seed 0: always clear). Rain comes out of the clear share, so the storms and
// the dust of a seed are where they always were.
Kind KindOf(uint32_t Seed, int64_t Period, const Balance& B);
double DustOf(Kind K, const Balance& B);

struct Sky
{
	Kind Now = Kind::Clear;
	Kind Was = Kind::Clear;    // the period before (still blending in its first WeatherBlend seconds)
	Kind Next = Kind::Clear;   // the period after
	double Dust = 0.0;         // 0 .. 1
	double Rain = 0.0;         // 0 .. 1 (how hard it rains: blended as the dust)
	double Wet = 0.0;          // 0 .. 1 (how wet the ground is: soaks in the rain, dries after)
	double NextIn = 0.0;       // seconds until the next period
};
Sky At(double Seconds, uint32_t Seed, const Balance& B);

// The share of the enemy's sight left in this dust (1 clear, WeatherStormSight in a full storm).
double SightFactor(double Dust, const Balance& B);
// The wind in this dust: no weaker than Dust x WeatherStormWind m/s (its direction kept).
Vec2 WindIn(Vec2 Base, double Dust, const Balance& B);
// Thirst's rate in this dust (1 clear .. WeatherStormThirst).
double ThirstFactor(double Dust, const Balance& B);
// The fog's density the client draws: the map's own (`ClearDensity`, the art's clear air) thickening
// to WeatherStormFog in a full storm (never thinner than the map's).
double FogDensity(double Dust, double ClearDensity, const Balance& B);

// The light of the sky at an hour of the day: the sun, up from NightEndHour to NightStartHour (the
// needs' night), at most SunHighest degrees at midday, across the sky from the east (-90 degrees
// from its midday bearing) to the west (+90); full light from SunFullAbove degrees up, none on the
// horizon. In the twilight (the sun less than 6 degrees down) the light is out; deeper in the night
// the light is the moon's, SunMoonHeight up, opposite the sun, at SunNightLight (rising to it as the
// twilight ends). Dust halves it in a full storm.
struct SunAt
{
	double Elevation = 0.0;  // where the light comes from: degrees above the horizon
	double Azimuth = 0.0;    // degrees from the sun's midday bearing
	double Light = 1.0;      // the share of the map's sunlight, 0 .. 1
	bool bMoon = false;      // the night's light, not the sun's
	double SunElevation = 0.0;  // the sun itself (below the horizon at night)
};
SunAt Sun(double Hour, double Dust, const Balance& B);

// The times of day a match is offered in, by the names the Godot version gives them (morning, noon,
// sunset, night, rain, night_rain): the hour, and whether it rains. False: no such name.
struct TimeOfDay
{
	double Hour = 12.0;
	bool bRain = false;
};
bool TimeNamed(const std::string& Name, const Balance& B, TimeOfDay& Out);

// The whole sky's air together (dust and rain): the sight left, thirst's rate, the fog's density
// (the thicker of the dust's and the rain's), the share of footsteps heard.
double SightIn(const Sky& S, const Balance& B);
double ThirstIn(const Sky& S, const Balance& B);
double FogIn(const Sky& S, double ClearDensity, const Balance& B);
double HearingIn(const Sky& S, const Balance& B);
// ---- How a sandstorm comes: a wall of dust seen for minutes, rolling in from the desert, over the
// map in the first half of the change and past it before the storm is full. From the clock alone, as
// the weather is.
constexpr double FrontSpeed = 12.0;      // m/s
constexpr double FrontSeen = 260.0;      // seconds before the change it stands on the horizon
// How far (metres) the wall still is from the map's middle: less than none once it has passed; very
// far (1e9, or -1e9 in a storm that was there before) when there is none to see.
double StormFront(const Sky& S, const Balance& B);
// How thick the dust hangs for the eye: the share of light lost a metre (natural), so that a man as far
// off as the enemy's sight reaches in it is all but gone from view too: a storm hides both sides alike.
double DustHaze(double Dust, const Balance& B);
// The rain of a kind (1 for rain, else 0).
double RainOf(Kind K);
// A sky that is always `K` (the development option -WowWeather=): no blending, the ground as wet as
// the weather leaves it.
Sky Held(Kind K, const Balance& B);

} // namespace Wow::Weather

namespace Wow
{

struct Going
{
	double Speed = 1.0;   // on the gait's speed
	double Effort = 1.0;  // 1 easy going
};
// One step on `Surface` with `Grade` (Terrain::Grade) moving along `MoveDir` (any length: under
// 0.05 is standing, which is easy) in wind `W` (m/s).
Going GoingFor(const std::string& Surface, double Grade, const Vec3& MoveDir, Vec2 W, const Balance& B);

} // namespace Wow

namespace Wow::Ballistics
{

// The wind's sideways push on a bullet (PROJECT_NOTES.md section 3: long-range drift): Didion's lag-time
// form with the lag growing as the square of the range, so it drifts DriftK x crosswind x d^2
// metres at d metres (a rifle round, 1e-6: 0.9 m at 300 m in a 10 m/s crosswind; 1 cm at 30 m).
// The crosswind is the wind across the shot, level; the drift is level too.
double DriftAt(const Vec3& Dir, Vec2 Wind, double Distance, double DriftK);
// The way to aim a straight hit test so it meets what the drifting bullet would at `Distance`
// (the angle that drift is from there; at most 3 degrees).
Vec3 Drifted(const Vec3& Dir, Vec2 Wind, double Distance, double DriftK);

// The drop at `Distance` below the line of sight, for a round leaving at `MuzzleSpeed` from sights
// set for `ZeroRange` (gravity `G`): 0.5 G / v^2 x (d^2 - d x zero), so a little high before the
// zero, on it at the zero, below after (a rifle at 900 m/s set for 100 m: 36 cm low at 300 m).
// (Flight at the muzzle's speed: no drag, so a long shot drops a little less than a real one.)
double DropAt(double Distance, double MuzzleSpeed, double ZeroRange, double G = 9.8);
// The way to aim a straight hit test so it meets what the falling bullet would at `Distance`
// (at most 3 degrees).
Vec3 Dropped(const Vec3& Dir, double Distance, double MuzzleSpeed, double ZeroRange, double G = 9.8);
// The bullet's way itself, as points from the eye: at distance d along the aimed line, pushed
// DriftAt(d) downwind and DropAt(d) x cos(pitch) below the line (the rifleman's rule: gravity across
// the line of sight). `Segments`+1 points out to `Range` (0 a straight line: two points). A shot is
// tested segment by segment, so it meets what the curved bullet meets whatever is behind it, and a
// hold-over or a hold into the wind works.
std::vector<Vec3> Path(const Vec3& Eye, const Vec3& Dir, Vec2 Wind, double Range, double DriftK, double MuzzleSpeed, double ZeroRange,
	int Segments);
// How far the bullet strays from the aimed line at most over `Range` (to tell whether to bother).
double MostStray(const Vec3& Dir, Vec2 Wind, double Range, double DriftK, double MuzzleSpeed, double ZeroRange);
// Where to aim so the bullet meets `Target` from `Eye` (the inverse, for bots): the target raised by
// the drop and moved against the drift at its distance.
Vec3 AimFor(const Vec3& Eye, const Vec3& Target, Vec2 Wind, double DriftK, double MuzzleSpeed, double ZeroRange);

// The scope's reading for a shot along `Dir` at something `Range` metres off (its rangefinder):
// how far to hold over and into the wind, in milliradians (a metre at 1000 m), as a marksman's
// scope shows it. Elevation positive: hold high (beyond the zero); negative: low (before it, where
// the bullet still rises). Wind positive: hold right (the wind pushes left). Taken as the server
// takes the shot (Path: gravity across the line by the slope's cosine), so it holds on a slope too.
struct Hold
{
	double Range = 0.0;     // metres
	double DropM = 0.0;     // below the line of sight, metres (negative: above)
	double DriftM = 0.0;    // to the right, metres
	double ElevationMil = 0.0;
	double WindMil = 0.0;
};
Hold HoldFor(const Vec3& Dir, Vec2 Wind, double Range, double DriftK, double MuzzleSpeed, double ZeroRange);

} // namespace Wow::Ballistics
