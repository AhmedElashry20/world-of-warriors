// World of Warriors: the combat operation's drop (PUBG's start), standard C++. Ported from the
// Godot test bed (scenes/range/range.gd _drop_in / _tick_plane, net_player.gd), same numbers.
// - Everyone walks up the ramp of a transport on a desert strip, rides it over the fighting area
//   260 m up, along a direction of the round's, passing near its middle. Over the area the ramp is
//   open: Jump or Use runs down the hold and leaps; anyone still aboard at the far edge is put out.
//   Bots jump each at its own point along the middle of the path.
// - Out of the plane: free fall. Looking level it glides across fast and falls slower; looking
//   down, or the stick pushed forward, it dives. The parachute opens by itself 80 m over whatever
//   is below, or on Jump once under 170 m.
// - Under the parachute: a slow fall, steered across with the movement keys (forward comes down
//   faster, back slower), flared over the last metres, until the feet touch.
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

constexpr double Height = 260.0;          // metres over the area's ground
constexpr double PlaneSpeed = 32.0;       // m/s
constexpr double PlaneOverrun = 40.0;     // metres flown beyond the area at each end
constexpr double PlaneCarry = 0.25;       // share of the plane's speed kept on jumping
constexpr double ExitLeap = 2.2;          // m/s up on leaving the ramp
constexpr double FallSlow = 12.0;         // m/s down, looking level
constexpr double FallFast = 30.0;         // m/s down, looking straight down
constexpr double GlideLevel = 24.0;       // m/s across, looking level
constexpr double GlideDiving = 10.0;      // m/s across, diving
constexpr double DivePitch = 1.2;         // radians down for a full dive
constexpr double ChuteOpen = 80.0;        // metres over the ground: opens by itself
constexpr double ChuteEarliest = 170.0;   // metres over the ground: Jump opens it from here
constexpr double ChuteFall = 3.5;         // m/s down under the parachute
constexpr double ChuteFallFast = 7.0;     // m/s down, the stick forward
constexpr double ChuteFallSlow = 2.4;     // m/s down, the stick back
constexpr double ChuteSpeed = 7.0;        // m/s across under the parachute
// The flare (how a square canopy is landed): from FlareHeight metres over whatever is below, both
// brakes pulled, the canopy turns its speed into lift.
constexpr double FlareHeight = 5.0;
// A canopy caught on a parapet or a wire: after SnagPush seconds without sinking its man kicks off from what holds him
// (KickSpeed m/s), after SnagCut he is cut loose and drops from there.
constexpr double SnagPush = 0.4;
constexpr double SnagCut = 2.0;
constexpr double KickSpeed = 2.5;
// The canopy again: who came by the plane keeps it on his back. Off a roof or a cliff Jump opens it as he falls
// (AgainSink m/s down by then, so that a hop is a hop), with AgainHeight metres or more under him.
constexpr double AgainHeight = 9.0;
constexpr double AgainSink = 2.0;
// The circle waits for the last one down, but no longer than this once nobody is aboard: the slowest fall there is
// takes some eighty seconds.
constexpr double HoldMost = 110.0;
constexpr double FlareSink = 1.0;         // m/s down as the feet touch
constexpr double FlareAcross = 0.45;      // share of the speed across kept
constexpr double FlareBrake = 14.0;       // m/s²
constexpr double BotJumpFirst = 0.15;     // bots jump between these shares of the path
constexpr double BotJumpLast = 0.8;

// The flight's own times (seconds), from its start over the area.
constexpr double Approach = 22.0;         // in the air before the area
constexpr double RollTime = 9.0;          // on the strip, gathering speed, before the cut to the approach
constexpr double DoorLead = 6.0;          // the ramp begins to open this long before the area
constexpr double DoorTime = 4.0;          // and takes this long
constexpr double FlyOff = 22.0;           // seen flying away after the area
constexpr double TurnGravity = 9.81;    // m/s²: what a bank turns by

// Where the plane is and how it lies in the air.
struct PlanePose
{
	Vec3 At;
	Vec3 Velocity;
	double Yaw = 0.0;    // radians, the rules' (0 looks along -Z, left positive)
	double Pitch = 0.0;  // nose up positive
	double Roll = 0.0;   // right wing down positive
};

// The plane's way across the area (rules ground: X, Z = the Rect's X, Y).
struct Flight
{
	Vec3 From;
	Vec3 Velocity;
	double Duration = 0.0;  // seconds from one end of the path over the area to the other
	double Turn = 1.0;      // which way it banks onto its line, and off it (1 or -1)

	// `Ground`: the area's ground height (metres, rules Y).
	static Flight For(const Rect& Area, double Ground, uint64_t Seed);
	Vec3 At(double Seconds) const { return From + Velocity * Seconds; }
	// 0 at the start, 1 at the far end (more after).
	double Share(double Seconds) const { return Duration > 0.0 ? Seconds / Duration : 1.0; }
	// The whole of it, `Seconds` from the area's edge (-Approach .. Duration + FlyOff): banked round
	// onto the line, straight over the area, banked off it climbing; and the air's trembling, the
	// same on every machine (what stands in the hold rides it).
	PlanePose PoseAt(double Seconds) const;
	// The bank (radians, right wing down positive) asked of it then.
	double BankAt(double Seconds) const;
};

// The run on the strip: metres gone and metres up, `Seconds` after the brakes are off.
double RollMetres(double Seconds);
double RollClimb(double Seconds);
double RollPitch(double Seconds);

// How far the ramp is open (0 shut, 1 level) over the area's start and end.
double DoorAt(double Seconds, double Duration);

// Where along the path (share 0..1) a bot jumps.
double BotJumpShare(uint64_t Seed);

// How steeply the fall dives for a look `Pitch` (radians, down negative): 0 level, 1 down.
double Steepness(double Pitch);
// How far into the flare `Below` metres over the ground is: 0 above FlareHeight, 1 touching.
double Flare(double Below);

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
// most unit length), the look's pitch, whether Jump is held, and how far the stick is pushed
// `Ahead` of the look (-1 back .. 1 forward).
StepResult Step(Phase Now, const Vec3& Velocity, const Vec3& Wish, double Pitch, bool bJump, double Below, double Gravity,
	double Dt, const Vec3& PlaneVelocity = {}, double Ahead = 0.0);

// Whether a soldier falling at `Up` m/s (down negative) with `Below` metres under him opens it again now.
bool OpensAgain(bool bJump, double Below, double Up);

// The velocity on leaving the plane (a little of its speed, and the leap).
Vec3 LeaveVelocity(const Vec3& PlaneVelocity);

inline bool InAir(Phase P) { return P != Phase::Ground; }
// The weapon is put away (no firing, aiming or throwing) until the feet are down.
inline bool HandsBusy(Phase P) { return P != Phase::Ground; }
// The buttons dropped from every frame while the hands are busy (the server does it too).
constexpr uint32_t HandButtons = Input::Fire | Input::Aim | Input::Reload | Input::Grenade | Input::Heal | Input::Use | Input::Melee
	| Input::Smoke | Input::Flash;

// ---- Aboard ------------------------------------------------------------------------------
// The hold, in the plane's own space (metres: x to its right, y up, z towards its tail; the origin
// on the hold's floor under the wing). The model is built to these numbers (Tools/make_plane.py).
namespace Hold
{
constexpr double Front = -6.4;       // the forward wall
constexpr double Hinge = 5.4;        // where the ramp hangs
constexpr double RampLong = 3.4;
constexpr double Half = 1.55;        // the walls
constexpr double Tall = 2.6;
constexpr double Sill = 1.12;        // the floor over the ground, standing on its wheels
constexpr double RampDown = -0.336;  // its slope (radians) on the ground, level, and shut
constexpr double RampShut = 0.44;
constexpr double SeatX = 1.32;       // a sitter's hips
constexpr double SeatFirst = -5.7;   // the row, both sides alike
constexpr double SeatGap = 0.66;
constexpr int SeatsASide = 15;
constexpr double Clear = 0.98;       // the aisle's half width: past it one is among the seats
constexpr double WalkSpeed = 1.7;    // m/s, and Sprint's
constexpr double HurrySpeed = 3.2;
constexpr double RunOut = 4.8;       // the run down the hold to the leap
constexpr double ApronHalf = 5.5;    // the ground between the hall and the ramp one may walk on
// The hall the squad comes out of, its double door towards the plane (Tools/make_plane.py builds it).
constexpr double HallFront = 27.0;   // the wall the door is in
constexpr double HallBack = 40.0;
constexpr double HallHalf = 4.6;
constexpr double HallFloor = 0.04;   // its floor over the ground
constexpr double DoorHalf = 1.4;
constexpr double BenchDeep = 1.4;    // what stands along its walls
constexpr double ChiefRound = 0.65;  // nobody walks through the commander

// What the hold is like now.
struct State
{
	double Ramp = RampShut;     // its slope
	bool bApron = false;        // on the ground, the ramp down: one may walk to it from the hall, and off it again
	bool bOut = false;          // over the area with the ramp open: one may leap
};

struct Walked
{
	Vec3 At;
	Vec3 Velocity;     // in the plane's space
	bool bOut = false; // off the ramp's end
};

// Seat `I` (0 the foremost left, 1 the foremost right, ...): the hips' place on the floor.
Vec3 Seat(int I);
int SeatCount();
// The seat whose place `At` is (somebody still there sits), or -1.
int SeatNear(const Vec3& At);
// Where soldier `I` of the squad stands ready in the hall, the first by its door.
Vec3 Queue(int I);
// Where the commander stands, facing them, and where soldier `I` stands to hear him (the first before him).
Vec3 Chief();
Vec3 Muster(int I);
// The floor's height under (x, z): the hold, the ramp as it lies, the ground behind it.
double Floor(double X, double Z, const State& S);
// One tick on foot: `Wish` in the plane's space, at most unit length. `bRun`: the run out to the leap.
Walked Step(const Vec3& At, const Vec3& Velocity, const Vec3& Wish, bool bHurry, bool bRun, const State& S, double Dt);
}  // namespace Hold

// What the commander tells them between the hall and the plane, a line at a time.
namespace Talk
{
enum Line { Nothing = -1, Gather, Where, Ground, Job, Storm, Go };
constexpr double Start = 2.4;    // seconds from the round's beginning to his first word
constexpr int Jobs = 3;          // the round's task, one of these
double Takes(Line Of);
// When "to the plane" comes if nobody hurries him (seconds from the beginning).
double GoAfter();
// The line `T` seconds in, `GoAt` being when he sends them aboard; `Into`: how far into it.
Line LineAt(double T, double GoAt, double& Into);
}  // namespace Talk

}  // namespace Wow::Drop
