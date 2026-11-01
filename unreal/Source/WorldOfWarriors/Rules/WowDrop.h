// World of Warriors: the combat operation's drop (PUBG's start), standard C++. Ported from the
// Godot test bed (scenes/range/range.gd _drop_in / _tick_plane, net_player.gd), same numbers.
// - A plane crosses the fighting area 220 m up, along a direction of the round's, passing near
//   its middle; everyone rides it. Jump leaves it; anyone still aboard at the far edge is put out.
//   Bots jump each at its own point along the middle of the path.
// - Out of the plane: free fall. Looking level it glides across fast and falls slower; looking
//   down it dives. The parachute opens by itself 55 m over whatever is below, or on Jump once
//   under 150 m.
// - Under the parachute: a slow fall, steered across with the movement keys, until the feet touch.
// No shooting from the plane to the ground (the weapon is put away until landing).
// The server owns the phase; the movement is predicted by the owner like any other movement.
#pragma once

#include "WowCombat.h"
#include "WowMatch.h"
#include "WowMath.h"

#include <cstdint>

namespace Wow::Drop
{

enum class Phase : int { Ground = 0, Plane = 1, FreeFall = 2, Chute = 3 };

constexpr double Height = 220.0;          // metres over the area's ground
constexpr double PlaneSpeed = 32.0;       // m/s
constexpr double PlaneOverrun = 40.0;     // metres flown beyond the area at each end
constexpr double PlaneCarry = 0.25;       // share of the plane's speed kept on jumping
constexpr double FallSlow = 22.0;         // m/s down, looking level
constexpr double FallFast = 48.0;         // m/s down, looking straight down
constexpr double GlideLevel = 24.0;       // m/s across, looking level
constexpr double GlideDiving = 10.0;      // m/s across, diving
constexpr double DivePitch = 1.2;         // radians down for a full dive
constexpr double ChuteOpen = 55.0;        // metres over the ground: opens by itself
constexpr double ChuteEarliest = 150.0;   // metres over the ground: Jump opens it from here
constexpr double ChuteFall = 5.5;         // m/s down under the parachute
constexpr double ChuteSpeed = 7.0;        // m/s across under the parachute
constexpr double BotJumpFirst = 0.15;     // bots jump between these shares of the path
constexpr double BotJumpLast = 0.8;

// The plane's way across the area (rules ground: X, Z = the Rect's X, Y).
struct Flight
{
	Vec3 From;
	Vec3 Velocity;
	double Duration = 0.0;  // seconds from one end of the path over the area to the other

	// `Ground`: the area's ground height (metres, rules Y).
	static Flight For(const Rect& Area, double Ground, uint64_t Seed);
	Vec3 At(double Seconds) const { return From + Velocity * Seconds; }
	// 0 at the start, 1 at the far end (more after).
	double Share(double Seconds) const { return Duration > 0.0 ? Seconds / Duration : 1.0; }
};

// Where along the path (share 0..1) a bot jumps.
double BotJumpShare(uint64_t Seed);

// How steeply the fall dives for a look `Pitch` (radians, down negative): 0 level, 1 down.
double Steepness(double Pitch);

struct StepResult
{
	Phase Next = Phase::Ground;
	Vec3 Velocity;
};

// One tick in the air. `Below`: metres down to whatever is under the feet. Plane: the velocity is
// the plane's, and Jump leaves it. Landing (the feet touching) is the movement's to tell:
// Landed() then.
StepResult Step(Phase Now, const Vec3& Velocity, const Input& In, double Below, double Gravity, double Dt,
	const Vec3& PlaneVelocity = {});
// The same from what the movement already has: `Wish` the world direction the stick asks for (at
// most unit length), the look's pitch and whether Jump is held.
StepResult Step(Phase Now, const Vec3& Velocity, const Vec3& Wish, double Pitch, bool bJump, double Below, double Gravity,
	double Dt, const Vec3& PlaneVelocity = {});

// The velocity on leaving the plane (a little of its speed, none of its height).
Vec3 LeaveVelocity(const Vec3& PlaneVelocity);

inline bool InAir(Phase P) { return P != Phase::Ground; }
// The weapon is put away (no firing, aiming or throwing) until the feet are down.
inline bool HandsBusy(Phase P) { return P != Phase::Ground; }
// The buttons dropped from every frame while the hands are busy (the server does it too).
constexpr uint32_t HandButtons = Input::Fire | Input::Aim | Input::Reload | Input::Grenade | Input::Heal | Input::Use | Input::Melee
	| Input::Smoke | Input::Flash;

}  // namespace Wow::Drop
