// World of Warriors: how the first-person view moves (client presentation only), standard C++.
// What the player sees = the look + the weapon's recoil (the rules' WeaponSim, where the bullets
// go: the centre of the screen stays on the aim) + a short punch of each shot that springs back
// (only seen, never changes where a bullet goes) + the lean's roll and side step + the ADS zoom.
#pragma once

#include "WowCombat.h"
#include "WowRules.h"
#include "WowMath.h"

#include <cstdint>

namespace Wow::View
{

// Degrees: X pitch (up), Y yaw (positive turns left, as the recoil), Z roll (positive: right side down).
class Kick
{
public:
	static constexpr double Stiffness = 32.0;     // rad/s of the spring (critically damped)
	static constexpr double KickSpeed = 87.0;     // deg/s of punch per degree of CameraPunch (so high it jumps)
	static constexpr double SideSpeed = 50.0;     // deg/s aside per degree of RecoilSide
	static constexpr double RollSpeed = 60.0;     // deg/s of roll per degree of RecoilSide
	static constexpr double MaxAngle = 6.0;       // the punch never shows more than this
	static constexpr double MaxStep = 1.0 / 120.0;

	// One shot of `Data` at ADS amount `Ads` (0..1); `Seed` picks the roll's side (any value).
	void Shot(const WeaponData& Data, double Ads, uint64_t Seed);
	// Springs back; any frame time (long ones are split).
	void Step(double Dt);
	Vec3 Angles() const { return Pos; }
	void Reset() { Pos = {}; Vel = {}; }

private:
	Vec3 Pos;
	Vec3 Vel;
};

// The field of view at ADS amount `Ads`: the weapon's zoom (its data: a scope zooms more).
double Fov(double BaseFov, const WeaponData& Data, double Ads);

// The lean's camera roll, degrees (positive Lean: right, right side down).
constexpr double LeanRollMax = 9.0;
inline double LeanRoll(double Lean) { return LeanRollMax * Math::Clamp(Lean, -1.0, 1.0); }

// The hands and the weapon in the first-person view, and the small life of the camera: the hands
// lag a turn and spring back, bob with the steps (a figure of eight, less crouched, little aimed),
// drop and turn in a sprint; the camera rolls a little with each step and with a sidestep (a roll
// never moves the screen's centre: the aim); aimed, the breath sways the look itself (a slow
// figure of eight, wider and faster winded and tired: the owner's look, sent to the server as any
// look). Presentation: each machine draws its own; nothing here reaches the rules' shots.
struct HandsIn
{
	double Dt = 0.0;
	double LookPitch = 0.0;  // the look's turn this frame, degrees (up positive)
	double LookYaw = 0.0;    // degrees (left positive, as the rules' yaw)
	double Speed = 0.0;      // m/s over the ground
	double Strafe = 0.0;     // the share of the speed to the right (-1 .. 1)
	bool bGrounded = true;
	bool bSprinting = false;
	bool bCrouched = false;
	double Ads = 0.0;        // 0 .. 1
	double StaminaShare = 1.0;  // stamina over its most, 0 .. 1
	double Fatigue = 0.0;    // 0 .. 100
	bool bHoldBreath = false;  // the key to hold the breath is held (counts only aimed)
};

struct HandsOut
{
	Vec3 Offset;      // metres, view space (x right, y up, z back)
	Vec3 Angles;      // degrees: X pitch (up), Y yaw (left), Z roll (right side down)
	double CameraRoll = 0.0;   // degrees
	double BreathPitch = 0.0;  // degrees: the aimed breath's sway of the look, now
	double BreathYaw = 0.0;
	int BreathState = 0;       // 0 breathing, 1 held, 2 gasping (for the HUD)
};

class Hands
{
public:
	static constexpr double Stiffness = 14.0;  // rad/s of the sway's spring (critically damped)
	static constexpr double MaxStep = 1.0 / 120.0;

	// One frame (any length; a stall over a second starts again from rest).
	HandsOut Step(const HandsIn& In, const Balance& B);
	void Reset();

private:
	Vec3 SwayPos;  // degrees (pitch, yaw, -)
	Vec3 SwayVel;
	double StepPhase = 0.0;    // radians: one cycle is two steps
	double BobAmount = 0.0;    // 0 .. 1.5, eased
	double BreathPhase = 0.0;  // radians
	double BreathLeft = -1.0;  // seconds of held breath left (-1: not yet set, full)
	double Gasp = 0.0;         // seconds of gasping left
	bool bLetGo = false;       // after a gasp, the key must be let go first
	double BreathSize = 1.0;   // the sway's size, eased
	double SprintAmount = 0.0; // 0 .. 1, eased
	double RollNow = 0.0;      // the sidestep's roll, eased
};

}  // namespace Wow::View

// How a magazine reload looks, step by step, from how far into it the weapon is (0 .. 1 of its
// reload time). Seen only: the rules (WeaponSim) decide when the rounds go in. The Godot game's
// ReloadAnim, checked against its answers (RulesTests/data/reload_poses.tsv).
// Tactical (rounds left): cant, magazine out in the hand, stowed and a full one fetched, in, back.
// Empty: the same quicker, the spent magazine let fall, then the charging handle pulled and let go.
namespace Wow::Reload
{

constexpr double MagDown = 0.16;      // metres the magazine comes down out of the magwell
constexpr double MagFall = 0.9;       // metres a spent one falls before it is out of sight
constexpr double TiltRoll = -0.62;    // radians: the magwell turned up towards the eye
constexpr double TiltPitch = 0.18;    // radians: the muzzle a little up
constexpr double HandleTravel = 0.07; // metres

enum class Phase { None, Tilt, Out, Fetch, In, Reach, Pull, Release, Back };

struct PhaseAt
{
	Phase Which = Phase::None;
	double Through = 0.0;  // 0 .. 1
};
PhaseAt At(double T, bool bEmpty);

// Where the left hand is, as weights summing to 1.
struct Pose
{
	double Tilt = 0.0;        // 0 .. 1 of the cant
	double HandFore = 1.0;    // on the handguard
	double HandMag = 0.0;     // under the magazine
	double HandPouch = 0.0;   // at the pouch
	double HandHandle = 0.0;  // on the charging handle
	double MagDrop = 0.0;     // metres down from seated
	bool bMagShown = true;
	bool bMagWithHand = false;  // in the hand, away from the magwell
	double Handle = 0.0;      // the charging handle's pull, 0 .. 1
};
Pose PoseAt(double T, bool bEmpty);

// The sounds whose moment falls in (From, To]: bit 1 the magazine leaving, 2 the new one seating,
// 4 the bolt running home.
constexpr int SoundMagOut = 1;
constexpr int SoundMagIn = 2;
constexpr int SoundBolt = 4;
int SoundsBetween(double From, double To, bool bEmpty);

}  // namespace Wow::Reload

// A jump seen from outside: how far the knees are drawn up (a share of the crouch) moving at Vy
// m/s up: most over the top, a fifth of that leaving the ground or falling fast (NetPlayer.jump_tuck).
namespace Wow::Jump
{
constexpr double Tuck = 0.5;
constexpr double LongAt = 4.5;
double TuckAt(double Vy);
}  // namespace Wow::Jump

// The crouch seen from outside and from the third person camera (SoldierModel.crouch_walk_upright,
// NetPlayer.tpp_lift): the crouch walk's clip curls the back over, the head's crown under the
// pack's top, so walking crouched the back is straightened by WalkUpright radians more than the
// still crouch's Upright; and crouched the third person camera sits TppLift metres higher.
namespace Wow::Crouch
{
constexpr double Upright = 0.4;
constexpr double WalkUpright = 0.5;
constexpr double TppLift = 0.18;
// Radians of the back straightened, at Crouch (0..1) and Speed m/s, sliding by Slide (0..1).
double WalkUprightAt(double Crouch, double Speed, double Slide);
// Metres the third person camera rises over its offset at Crouch (0 standing, 1 down).
double TppLiftAt(double Crouch);
}  // namespace Wow::Crouch

namespace Wow::NightVision
{

// The goggles' item id (in the character's supplies: bought, carried, saved as any supply).
constexpr const char* Item = "item.nvg";
bool Owns(const Character& C);

// How the view looks through the tube in a scene lit `Light` (the share of the map's sunlight,
// Weather::Sun's Light: about 0.04 under the moon): the exposure added in stops (the gain), the
// film grain (more the harder it works) and how washed out it is (daylight floods the tube).
struct Look
{
	double ExposureStops = 0.0;
	double Grain = 0.0;   // 0 .. 1
	double Wash = 0.0;    // 0 .. 1
};
Look For(double Light, const Balance& B);

}  // namespace Wow::NightVision
