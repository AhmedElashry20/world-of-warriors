// World of Warriors: how a soldier's body is held, seen from outside (standard C++ only). From what
// he is doing now (his pace, his stance, where he looks, what he holds) it says which clips to play
// and how much of each, and then sets the bones the clips gave: the weapon's butt in the shoulder
// and its muzzle on what he looks at, the hands on its grips and the fingers round them, the cheek
// to the stock when he aims, the feet on the ground under them and stepping when he turns, kneeling,
// lying, crawling, leaning, taking a hit. Drawing only: the rules know nothing of it.
//
// Axes: WowMath.h (metres, Y up); in the body's own space he stands at the origin and faces -Z, his
// right is +X. The Unreal side (Player/WowLookAnim.cpp) turns its bones into these and back; the
// bench (Tools/pose) draws them without the engine.
#pragma once

#include "WowPose.h"

#include <array>
#include <cstdint>
#include <string>
#include <vector>

namespace Wow::Body
{

enum Side : int { L = 0, R = 1 };

// ---- The skeleton (a Character Creator one: CC_Base_*) --------------------------------------
struct Rig
{
	std::vector<int> Parent;                 // parents come before their children
	std::vector<Place> Rest;                 // in the parent
	std::vector<Place> RestIn;               // in the body: stood up, facing -Z, its soles on the ground
	std::vector<std::vector<int>> Under;     // for the bones turned here: itself and all under it

	int Root = -1, Hip = -1, Pelvis = -1, Head = -1;
	int Spine[3] = {-1, -1, -1};             // waist, spine, chest
	int Neck[2] = {-1, -1};
	int Clavicle[2] = {-1, -1}, Arm[2] = {-1, -1}, Fore[2] = {-1, -1}, Hand[2] = {-1, -1};
	int ArmTwist[2][2] = {{-1, -1}, {-1, -1}}, ForeTwist[2][2] = {{-1, -1}, {-1, -1}};
	int Thigh[2] = {-1, -1}, Calf[2] = {-1, -1}, Foot[2] = {-1, -1}, Toe[2] = {-1, -1};
	int Finger[2][5][3] = {};                // thumb, index, middle, ring, little
	int Weapon = -1, Mag = -1;

	double ArmLong[2] = {}, ForeLong[2] = {}, ThighLong[2] = {}, CalfLong[2] = {};
	double FootLong = 0.19;                  // from the foot bone to the toes'
	// A limb's bones, each in its own space: which way it runs, and the axis its joint bends about.
	Vec3 ArmAlong[2], ForeAlong[2], ThighAlong[2], CalfAlong[2];
	Vec3 ElbowHinge[2], ForeHinge[2], KneeHinge[2], CalfHinge[2];
	Vec3 HandAcross[2];                      // out of the palm, in the hand's own space (its fingers +Y, its thumb +Z)
	Vec3 HeadAhead, HeadUp, HeadEye;         // in the head bone's own space
	Quat FootFlat[2];                        // the foot bone's turn standing flat, toes ahead
	Quat ToeRest[2];
	double AnkleHigh = 0.1;                  // the foot bone over the ground, standing

	// From the bones' names, parents and rest places. False: not this skeleton.
	bool Learn(const std::vector<std::string>& Names, const std::vector<int>& Parents, const std::vector<Place>& InRest);
	bool IsKnown() const { return Head >= 0; }
};

// ---- What he holds ---------------------------------------------------------------------------
enum class Hold : int { Rifle, Marksman, Shotgun, Pistol, Bare };
Hold HoldOf(const std::string& Name);

// A place a hand closes on: a bar through `At` along `Bar` (toward the thumb's side), the palm
// facing `Palm`, held at `Slant` across the palm (radians). `Thick` is half of it the way the palm
// faces, `Wide` half of it across that. The fingers close until they touch it (Mover::Fit).
struct Grip
{
	Vec3 At;
	Vec3 Bar;
	Vec3 Palm;
	double Slant = 0.3;
	double Thick = 0.018;
	double Wide = 0.018;
	double Along = 0.082;   // from the wrist to the middle of the bar, along the hand
	bool bThumbOver = true; // the thumb goes round it; else it lies up its side
};

// A weapon in its own space: the muzzle toward -Z, its top +Y, its right +X.
struct Gun
{
	Hold Kind = Hold::Rifle;
	double Size = 1.0;      // drawn this much larger than its model
	Vec3 Butt;              // the middle of what goes into the shoulder (a pistol: none)
	Vec3 Sight;             // on the line the eye looks along, where the rear sight is
	double Relief = 0.08;   // the eye behind it
	Vec3 Muzzle;
	Grip Right, Left;
	Vec3 Trigger;
	Vec3 Magazine;          // where a hand holds its magazine
	bool bShouldered = true;
};
const Gun& GunOf(Hold Kind);
// A model of its own (Wow::Arms::KeyOf: "ak47", "mp5" ...); one not known here: as its kind is held.
const Gun& GunOf(Hold Kind, const std::string& Key);

// ---- Clips -----------------------------------------------------------------------------------
// How a clip steps (Tools/import_epic.py measures it).
struct ClipFacts
{
	double Seconds = 0.0;
	double Pace = 0.0;      // m/s; 0: it does not step
	double Cycles = 1.0;
	double At = 0.0;        // where in its first cycle the left foot comes down
};
// The clips there are: facts by name; false: there is none of that name.
class IClips
{
public:
	virtual ~IClips() = default;
	virtual bool Find(const std::string& Name, ClipFacts& Out) const = 0;
};
struct Played
{
	std::string Name;
	double Time = 0.0;      // seconds in it
	double Weight = 0.0;
};

// ---- What he is doing ------------------------------------------------------------------------
struct Order
{
	Vec3 Feet;              // where he stands, in the world
	double Yaw = 0.0;       // the way he faces (the rules': left positive)
	Vec3 Velocity;          // in the world, m/s
	int Stance = 0;         // Movement::Stance
	bool bGrounded = true;
	bool bSprinting = false;
	bool bThreat = true;    // (a fight now, or a moment ago): the weapon up; else at ease
	double Ads = 0.0;       // 0 .. 1 sights to the eye
	double Pitch = 0.0;     // where he looks, up positive
	double Lean = 0.0;      // -1 left .. 1 right
	Hold Kind = Hold::Rifle;
	std::string Key;        // which model it is ("": its kind's own)
	bool bHandsFree = false;  // nothing in the hands
	bool bBends = false;    // over somebody on the ground before him, both hands down to him
	bool bHurt = false;     // knocked down: he drags himself on one arm, the other hand on his wound
	uint32_t Shots = 0;     // fired so far
	double Reload = -1.0;   // the share of a reload that is done; -1: none
	// Where the movement tells how far down he is (0 .. 1 crouched, 0 .. 1 lying); -1: by the stance alone.
	double Low = -1.0, Lying = -1.0;
	// Going over (1), up (2), over a thin wall (3) or through a window (4), and how far through it (0 .. 1).
	int Over = 0;
	double OverShare = 0.0;
	bool bSwims = false;    // in water too deep to stand in
	int Does = 0;           // with his hands: 1 a grenade held ready, 2 treats a wound
	uint32_t Throws = 0, Strikes = 0;   // grenades thrown and blows struck so far
	uint32_t Pushes = 0;    // doors pushed so far
	Vec3 PushAt;            // where on the last one, in the world
	bool bGone = false;     // seen for the first time, or moved at a stroke: take the pose at once
	// The ground under each foot (left, right): how high over `Feet`, and the way it faces.
	double Floor[2] = {0.0, 0.0};
	Vec3 FloorUp[2] = {{0.0, 1.0, 0.0}, {0.0, 1.0, 0.0}};
};

// A blow taken: where on the body (its own space), the way it pushes, how hard (1: a rifle's hit).
struct Blow
{
	Vec3 At;
	Vec3 Push;
	double Hard = 1.0;
};

// A thing that is led to a value and springs about it.
struct Spring
{
	double At = 0.0, Speed = 0.0;
	void Step(double To, double Dt, double Rate, double Damp = 1.0);
};
struct Spring3
{
	Vec3 At, Speed;
	void Step(const Vec3& To, double Dt, double Rate, double Damp = 1.0);
};

// A whole stance in a few numbers: what the legs, the hips and the back do. The clips give one, and
// kneeling, lying and the rest are others; they are mixed, and the bones follow.
struct Shape
{
	Place Hip;              // where the hips are; every turn here is against the one standing straight
	Quat Chest;
	Place Foot[2];          // the foot bones
	Vec3 Knee[2];           // the way each knee points
	Quat Toe[2];            // the toes in the foot
	Shape Toward(const Shape& To, double T) const;
};

// ---- One soldier's body, from frame to frame --------------------------------------------------
class Mover
{
public:
	// Goes on by Dt: what is eased, how far the steps have come.
	void Step(const Order& In, double Dt, const IClips& Clips);
	void Hit(const Blow& B);
	// The clips to be laid over each other, by weight (they sum to 1).
	const std::vector<Played>& Clips() const { return Mix; }

	// `Pose`: every bone in its parent, as the clips mixed left them (the root at rest); set in place.
	void Solve(const Rig& Rig, std::vector<Place>& Pose);

	// Where the weapon came to be, in the body, and its magazine (after Solve; its bones are there too).
	Place WeaponAt, MagazineAt;
	double WeaponSize = 1.0;
	bool bMagazineShown = true;
	// Where each foot stands, in the world: what the ground is looked for under (after Solve).
	Vec3 FootAt[2];

private:
	struct Work;
	void Gait(double Dt, const IClips& Clips);
	void Plant(double Dt);
	// The stances there is no clip of.
	Shape Kneel(const Rig& G) const;
	Shape CrouchGo(const Shape& Walk) const;
	Shape AllFours(const Rig& G) const;
	Shape Lie(const Rig& G) const;
	Shape Crawl(const Rig& G) const;
	Shape SlideDown(const Rig& G) const;
	Shape GoOver(const Rig& G) const;
	Shape Swim() const;
	void Arms(Work& W, double HandDown);
	// The left hand through a reload, and the magazine with it.
	Place Loading(const Work& W, const Gun& Of, const Place& At, const Place& Belt, double& Open);
	void Fit(const Rig& G);
	// What a hand does off the weapon (a throw, a blow, a dressing): where it is then, how far closed,
	// and how much of that it is in (0 .. 1). `By`: the shoulders' middle.
	double Doing(const Rig& G, int S, const Vec3& By, Place& At, double& Shut) const;

	Order Now;
	double Dt_ = 0.0;
	std::vector<Played> Mix;
	double Clock = 0.0;
	double Strides = 0.0;     // whole strides gone (wraps at 12)
	double StrideSize = 1.0;  // against the clips' own
	Vec3 Going;               // the velocity in his own space, eased
	Vec3 Pull;                // the change in it, eased: he leans into it
	double Moving = 0.0;
	double Hurts = 0.0, Bends = 0.0;
	double Low = 0.0, Flat = 0.0, Sliding = 0.0, Air = 0.0, Landing = 0.0, FallSpeed = 0.0;
	double Up = 1.0, Aimed = 0.0, Port = 0.0, Loads = 0.0, LoadAt = 0.0;
	double PitchNow = 0.0, LeanNow = 0.0;
	int OverKind = 0;         // what he last went over, how far, and how much of that pose he is in
	double OverAt = 0.0, OverNow = 0.0;
	double Cocked = 0.0, ThrowFor = -1.0, StrikeFor = -1.0, Treats = 0.0, PushFor = -1.0;
	int StrikeSide = R;
	uint32_t SeenThrows = 0, SeenStrikes = 0, SeenPushes = 0;
	double Swims = 0.0, Stroke = 0.0;   // how much he swims, and the strokes gone
	double Twist = 0.0;       // the hips' yaw off the way he faces
	double Drop[2] = {0.0, 0.0}, HipDrop = 0.0;
	Vec3 FloorNow[2] = {{0.0, 1.0, 0.0}, {0.0, 1.0, 0.0}};
	// Standing, each foot stays where it is until it is too far off, then steps.
	struct Planted
	{
		Vec3 At;              // in the world (its height is the pose's)
		double Yaw = 0.0;
		Vec3 From;
		double FromYaw = 0.0;
		double Stepping = -1.0;   // seconds into a step; -1: it stands
		double For = 0.3;
	};
	Planted Stands[2];
	double Held = 0.0;        // how much the feet are held where they were planted
	double Still = 0.0;       // seconds since the last step
	Vec3 Ideal[2];            // where the pose would have them, in the body
	double IdealYaw[2] = {0.0, 0.0};
	Vec3 Been[2];             // where they were last drawn, in the world
	double BeenYaw[2] = {0.0, 0.0};
	uint32_t SeenShots = 0;
	Spring Kick;
	Spring3 Jolt, JoltHead;   // a hit's turns: the back, the head
	Spring3 Shove;            // and its push at the hips
	// How far each finger's joints close on the weapon he holds now (found once for each weapon).
	const Gun* Fitted = nullptr;
	double Fingers[2][5][3] = {};
	double Trigger[2][4] = {};  // the first finger: along the guard, on the trigger (three joints, and aside)
	bool bFirst = true;
	bool bPosed = false;
};

} // namespace Wow::Body
