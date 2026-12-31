// World of Warriors: the player's own arms and the weapon in them, as he sees them (standard C++
// only; drawing alone, nothing here decides a shot). Each frame it is told what the soldier does and
// answers where the weapon, its moving parts and every bone of both arms are, in the eye's own space
// (WowMath.h: X right, Y up, -Z ahead, metres).
// The weapon is placed first (hip, sights, sprint, a wall, a reload ...), then the springs of the
// kick, the turn and the landing move it, then each hand is put where it belongs on it (the grips
// Tools/solve_grips.py found, the fingers closed on the thing) and the arm is bent to reach there.
#pragma once

#include "WowJson.h"
#include "WowSpace.h"

#include <array>
#include <map>
#include <string>
#include <vector>

namespace Wow::Arms
{

constexpr int Left = 0;
constexpr int Right = 1;
constexpr double LetsGo = 0.13;  // seconds from the throw to the hand's letting go, as it is seen
constexpr int Joints = 15;  // point, middle, ring, pink, thumb: three each

using Fingers = std::array<Quat, Joints>;

// A hand on a thing: the hand's bone in the thing's own space, and every finger joint's own turn.
struct Grip
{
	int Side = Right;
	Xf Hand;
	Fingers Bend;
};

// One weapon (or a grenade, a bandage ...), in its own space.
struct Thing
{
	std::string Key;
	Vec3 Muzzle;
	Vec3 Sight;      // the middle of its sight's window (or its front blade)
	Vec3 Mag;
	Vec3 Eject;
	Vec3 Trigger;
	bool bSight = false;
	std::vector<std::string> Parts;
	std::map<std::string, Vec3> Middle;  // of each part
	std::map<std::string, Vec3> Size;
};

struct Bone
{
	std::string Name;
	int Parent = -1;
	Xf Rest;   // in the arms' space, as they were modelled
	Xf Local;  // from its parent
};

// The arms' bones, and which is which.
struct Rig
{
	std::vector<Bone> Bones;
	struct Arm
	{
		int Upper = -1;
		int Elbow = -1;
		int Fore = -1;
		int Hand = -1;
		std::array<int, Joints> Finger{};
		double UpperLength = 0.0;
		double ForeLength = 0.0;
		// The hand's own way back to the elbow, and the elbow's bend, as modelled (the hand's space).
		Vec3 Back;
	};
	std::array<Arm, 2> Arms;
	bool IsWhole() const;
};

// All that Tools/import_weapons.py says of the weapons, the hands and the arms.
struct Book
{
	Rig Skeleton;
	std::map<std::string, Thing> Things;
	std::map<std::string, Grip> Grips;  // "ak47.fore", "frag.hold" ...

	bool Read(const Json::Value& From, std::string* Error = nullptr);
	const Thing* Find(const std::string& Key) const;
	const Grip* GripOf(const std::string& Name) const;
};

// The weapon's key among the models, from its row in the weapon table (Model, Category, bScope).
std::string KeyOf(const std::string& Model, const std::string& Category, bool bScope);

// What the soldier does this frame.
struct In
{
	double Dt = 0.0;
	// The look: how far it turned this frame (radians; up, left) and where it is.
	double TurnPitch = 0.0;
	double TurnYaw = 0.0;
	double Pitch = 0.0;
	Vec3 Velocity;  // m/s along the body's right, up and back
	bool bGrounded = true;
	bool bSprinting = false;
	bool bCrouched = false;
	bool bProne = false;
	double Lean = 0.0;
	double Tired = 0.0;       // 0 fresh .. 1 out of breath
	bool bBreathHeld = false;
	double Free = 10.0;       // metres clear ahead of the eye

	// The weapon in the hands ("" none).
	std::string Gun;
	unsigned Pull = 0;        // changes when another weapon comes into the hands
	double EquipTime = 0.5;
	double Ads = 0.0;
	bool bScope = false;      // its glass covers the screen once aimed
	bool bTrigger = false;
	unsigned Shots = 0;       // fired so far
	int Ammo = 1;
	double Interval = 0.1;    // between its shots, seconds
	double KickBack = 0.045;  // metres (data/weapons: kick_back)
	double KickRot = 4.0;     // degrees (kick_rot)
	bool bReloading = false;
	bool bPerRound = false;   // a shell at a time
	bool bEmptied = false;    // it was run dry before the reload
	double ReloadShare = 0.0; // of its time (of a shell's), 0 .. 1
	double ReloadTime = 2.0;

	// A grenade: 0 none, else 1 frag, 2 smoke, 3 flash; seconds held; and thrown so far.
	int Grenade = 0;
	double Cooked = 0.0;
	unsigned Throws = 0;
	// Healing with "bandage", "kit", "syringe" or "pills": how far through it.
	std::string Heal;
	double HealShare = 0.0;
	double HealTime = 4.0;
	bool bAway = false;       // the weapon is put away: bare fists
	bool bBusy = false;       // no hands to see (swimming, the parachute)
	unsigned Strikes = 0;     // blows struck so far
	unsigned Looks = 0;       // asked to look the weapon over
	unsigned Pushes = 0;      // doors pushed so far
};

struct PartAt
{
	std::string Name;
	Xf At;
	bool bShown = true;
};

struct Out
{
	std::string Gun;               // the weapon to draw now ("" none): it changes at the bottom of a switch
	Xf GunAt;
	std::vector<PartAt> Parts;     // of the weapon, in the eye's space
	std::string Prop;              // what else is in the hands ("frag", "bandage" ...)
	std::vector<PartAt> PropParts;
	std::vector<Xf> Bones;         // the arms' (as Rig::Bones)
	bool bArms = true;
	double Aim = 0.0;              // 0 hip .. 1 at the sights, eased
	Vec3 Camera;                   // what the hands do to the head: degrees, pitch up, yaw left, roll right side down
	Xf Hands[2];
};

// A spring that is pushed and comes back.
struct Spring
{
	Vec3 At;
	Vec3 Speed;
	void Step(double Dt, double Stiff, double Damp, const Vec3& To = {});
};

// How a weapon is held and what moves on it (the numbers of the Godot view model, by weapon).
struct Style
{
	const char* Key;
	// The right hand's palm at the hip and how the weapon is turned there (pitch, yaw, roll).
	Vec3 Hip;
	Vec3 HipTurn;
	double Relief;       // the eye to the sight when aimed, metres
	Vec3 Shoulder;       // what it turns about when it kicks
	const char* Bolt;    // the part each shot throws back ("" none)
	double BoltTravel;
	const char* Handle;  // the part the left hand cocks it by
	double HandleTravel;
	Vec3 MagWay;         // the way its magazine comes out
	double MagRock;      // and how far it tips doing so (radians)
	bool bPistol;        // one hand's weight: kicks up, its slide stays open when dry
	double Heavy;        // how slow it is to swing (1 a rifle)
};
const Style& StyleOf(const std::string& Key);

class Motion
{
public:
	explicit Motion(const Book& B) : The(&B) {}
	void Reset();
	const Out& Step(const In& I);
	// Where the held weapon rests at the hip and at the eye (for the tests).
	Xf HipOf(const std::string& Gun) const;
	Xf AimOf(const std::string& Gun) const;

	struct HandAt
	{
		Xf At;
		Fingers Bend;
	};
	// Where a hand is at a moment of what it does.
	struct HandKey
	{
		double T;
		HandAt At;
		Vec3 Bulge;  // off the straight way on the way to it, metres
	};

private:
	// One hand's doing: what it was at when that changed, and how far it has come since.
	struct Reach
	{
		int Doing = 0;
		HandAt Was;       // in the weapon's space
		double Since = 10.0;
	};

	void Place(const In& I);
	void Feel(const In& I);
	void Act(const In& I);
	void Arm(int Side, const HandAt& To);
	Vec3 Bob(const In& I, Vec3& Turn);
	HandAt On(const std::string& GripName, const Xf& Of) const;
	HandAt Loose(int Side, const Vec3& At, const Vec3& Along, const Vec3& Palm, const char* Shape) const;
	HandAt Swung(int Side) const;
	void Set(int Side, int Doing, const HandAt& To, double Over = 0.22);
	PartAt& Part(const std::string& Name);

	void Reload(const In& I);
	void Shells(const In& I);
	void Throw();
	void Mend(const In& I);
	void Empty();
	void Hold(const In& I);

	const Book* The;
	Out Frame;
	bool bStarted = false;
	const Style* How = nullptr;
	const Thing* Gun = nullptr;
	std::string Shown;
	unsigned SeenPull = 0;
	double Drawn = 0.0;         // 0 put away below .. 1 up
	bool bLeaving = false;      // on its way down
	double Clock = 0.0;
	double LastDt = 0.0;

	double Aim = 0.0;
	double Sprint = 0.0;
	double SprintFor = 0.0;
	double Tactical = 0.0;
	double Crouch = 0.0;
	double Prone = 0.0;
	double Wall = 0.0;
	double Lowered = 0.0;       // the weapon let down for the hands' other work
	double Trigger = 0.0;       // the finger on it
	double Lean = 0.0;

	Spring Kick, KickTurn;      // a shot
	Spring Climb;
	Spring Sway;                // a turn of the look
	Spring Land;
	Spring Drag;                // the body's starts and stops
	Spring Work, WorkTurn;      // what the hands do to the weapon
	Vec3 WorkTo, WorkTurnTo;
	double Heat = 0.0;
	unsigned SeenShots = 0;
	double SinceShot = 10.0;
	bool bWasGrounded = true;
	double Fell = 0.0;
	double Steps = 0.0;
	double Pace = 0.0;
	Vec3 LastVelocity;

	Reach Hand[2];
	double ReloadWas = -1.0;
	double DropFor = -1.0;      // the spent magazine's fall
	Xf DropFrom;
	Vec3 DropSpeed;
	unsigned SeenThrows = 0;
	double ThrowFor = -1.0;
	HandAt ThrowFrom;
	double GrenadeFor = -1.0;
	int GrenadeKind = 1;
	std::string MendWith;
	double MendIn = 0.0;
	unsigned SeenStrikes = 0;
	double StrikeFor = -1.0;
	int StrikeHand = Right;
	unsigned SeenPushes = 0;
	double PushFor = -1.0;      // a door: seconds since the hand went out to it
	unsigned SeenLooks = 0;
	double LookFor = -1.0;
	double AwayBy = 0.0;
	Vec3 Head;                  // degrees
};

} // namespace Wow::Arms
