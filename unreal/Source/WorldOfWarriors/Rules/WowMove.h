// World of Warriors: how a soldier's body moves beyond the speeds (WowCombat.h's Movement): the
// weight of starting, stopping and turning, going down to crouch and prone and up again, the slide,
// climbing over what is in the way, the breath a fight costs, being knocked down and raised again.
// Standard C++; metres, seconds, radians, the axes of WowMath.h. The Unreal movement component
// steps these on the owning client and on the server alike, from the same moves.
#pragma once

#include "WowCombat.h"
#include "WowMath.h"
#include "WowRules.h"

namespace Wow::Movement
{

// ---- Weight ---------------------------------------------------------------------------------
// A body with kit does not reach its pace at once, nor stop on the spot: a run takes about a
// quarter of a second to gather and to lose, a sprint about twice that.
constexpr double StartAccel = 15.0;    // m/s2 up to the run's pace
constexpr double SprintAccel = 5.0;    // from there to the sprint's
constexpr double ProneAccel = 4.0;     // dragging itself along
constexpr double StopDecel = 8.0;      // letting go: this,
constexpr double StopDrag = 3.0;       // and this times the speed (1/s)
constexpr double TurnGrip = 24.0;      // m/s2 the feet can turn the body with at a run
constexpr double SprintGrip = 15.0;    // at a sprint

// One step over the ground: from `Vel` towards `Wish` (the stick turned by the look, at most unit
// length) at `MaxSpeed`; `RunSpeed` is where a sprint's slower gathering begins. Level: Y is kept.
Vec3 GroundVelocity(const Vec3& Vel, const Vec3& Wish, double MaxSpeed, double RunSpeed, double Dt, bool bProne = false);
// The share of the speed across the ground a landing keeps, coming down at `Down` m/s: all of it off
// a jump, less the harder it is.
double LandKeep(double Down);

// ---- Going down and getting up ----------------------------------------------------------------
constexpr double EyeStand = 1.62;
constexpr double EyeCrouch = 1.1;
constexpr double EyeSlide = 0.85;
constexpr double EyeProne = 0.42;
constexpr double ProneEyeAhead = 0.6;   // lying, the eye is out in front of the body's middle
// Half the height of the body's capsule.
constexpr double HalfStand = 0.9;
constexpr double HalfCrouch = 0.6;
constexpr double HalfProne = 0.3;

constexpr double CrouchTime = 0.26;
constexpr double RiseTime = 0.3;
constexpr double DownTime = 0.8;        // onto the ground: knees first, then the chest
constexpr double UpTime = 0.7;
constexpr double KneesAt = 0.45;        // the first of the two moves ends here,
constexpr double DownKnees = 0.55;      // this far down
constexpr double SlideDownTime = 0.16;

// The body's posture on its way between standing, crouched and lying. The rules' stance (how fast it
// goes, where it is hit) follows it: lying from the moment the chest is on the ground.
struct Posture
{
	double Low = 0.0;     // 0 standing .. 1 crouched
	double Lying = 0.0;   // 0 off the ground .. 1 flat
	bool bDown = false;   // the way it is going: to the ground

	void Step(bool bCrouch, bool bProne, bool bSlide, double Dt);
	bool Settled() const { return (Low <= 0.0 || Low >= 1.0) && (Lying <= 0.0 || Lying >= 1.0); }
	// On its way to the ground or up from it (slow, and the weapon is not held to fire).
	bool Busy() const { return Lying > 0.0 && Lying < 1.0; }
	// The rules' stance: Prone once the chest is down, crouched while it goes there.
	int Stance(bool bSlide) const;
	// The eye over the feet, and how far ahead of the body's middle.
	double Eye(bool bSlide) const;
	double Ahead() const;
};
// How far down (0 .. 1) the eye is `P` of the way to the ground, in the two moves.
double ProneHeight(double P);
// The view on the way: the head dips forward as the chest goes down and lifts getting up, and rolls a
// little to the side it goes down on (degrees); how far the weapon is put out of the way (0 .. 1).
double PronePitch(double P, bool bGoingDown);
double ProneRoll(double P);
double ProneAway(double P);

// ---- The slide ----------------------------------------------------------------------------------
// Crouching while faster than a run starts one (SlideTime, SlideBoost); it ends when it has slowed to
// SlideMinSpeed, its time is up or the crouch is let go. A slope carries it on or stops it.
bool SlideStarts(double Speed, bool bGrounded, const Balance& B);
Vec3 SlideStep(const Vec3& Vel, const Vec3& FloorNormal, double Gravity, double Dt);

// ---- Over, onto and through ----------------------------------------------------------------------
enum class Traverse : int { None, Vault, Climb, Over, Window };
constexpr double OverTime = 0.75;
constexpr double OverBeyond = 0.42;     // set down this far past a thin wall's far face
constexpr double OverThickest = 0.8;    // (what is thicker is vaulted onto)
constexpr double OverDown = 1.25;       // and at most this far below its top: the rest it drops
constexpr double LegsDrawn = 0.2;       // the way over a thin wall passes this far under its top
constexpr double TraverseExit = 1.5;    // m/s ahead on coming out of one
constexpr double BodyRadius = 0.3;
constexpr double BodyHeight = 1.8;

struct TraversePath
{
	Traverse Kind = Traverse::None;
	Vec3 From;
	Vec3 To;
	double Peak = 0.0;     // the arc's rise over the straight way (over a wall: the top's over the feet)
	double Total = 0.0;
	double Left = 0.0;

	bool Active() const { return Kind != Traverse::None && Left > 0.0; }
	double Share() const { return Total > 0.0 ? Math::Clamp(1.0 - Left / Total, 0.0, 1.0) : 1.0; }
	// The feet at `T` (0 .. 1) of the way.
	Vec3 At(double T) const;
};

// The eye of a body bent over what it climbs: how far under a standing one's, and ahead of it (metres).
struct EyeOver
{
	double Down = 0.0;
	double Ahead = 0.0;
};
EyeOver OverEye(Traverse Kind, double Share);

// What the search asks of the world: the solid things that do not move.
class ISolid
{
public:
	virtual ~ISolid() = default;
	virtual bool Ray(const Vec3& From, const Vec3& To, Vec3& OutHit) const = 0;
	// Whether a body `Height` tall fits with its feet at `Feet`.
	virtual bool Room(const Vec3& Feet, double Height) const = 0;
};
// The way over, onto or through what is right ahead of a body standing at `Feet` looking `Yaw`:
// a low edge is vaulted, a higher one climbed, a thin wall gone over, an opening dived through.
// False: nothing that can be. The same world gives the same way on the client and the server.
bool FindTraverse(const ISolid& World, const Vec3& Feet, double Yaw, TraversePath& Out);

// ---- The breath of a fight ------------------------------------------------------------------------
// In the arena's matches (no hunger, no training): sprinting and jumping spend it, it comes back after
// a rest; run right out, there is no sprint until FightStaminaBack is back.
struct FightBreath
{
	double Stamina = 0.0;
	double Wait = 0.0;
	bool bWinded = false;

	void Reset(const Balance& B);
	// `Effort` the going's (Wow::Going); `bBoosted` the pills' energy.
	void Step(bool bSprinting, double Effort, bool bBoosted, double Dt, const Balance& B);
	bool Jump(const Balance& B);
	// On the aim's cone: short of breath the hands shake.
	double AimFactor(const Balance& B) const;
};

}  // namespace Wow::Movement

// Knocked down in a squad's fight (the combat operation): the first time health runs out while a mate
// still stands, the body falls and crawls instead of dying; it bleeds out in BleedHp / BleedRate
// seconds unless a mate at its side holds Use for ReviveTime.
namespace Wow::Downed
{

constexpr double BleedHp = 100.0;
constexpr double BleedRate = 4.0;
constexpr double ReviveReach = 1.6;
constexpr double ReviveTime = 5.0;
constexpr double RevivedHp = 25.0;
constexpr double CrawlFactor = 0.5;

struct State
{
	bool bDown = false;
	bool bUsed = false;     // knocked once already this life: the next time is the end
	double Hp = 0.0;
	double Revive = 0.0;    // seconds of help so far

	// Whether running out of health knocks it down rather than kills.
	bool Falls(bool bMateStands) const { return bMateStands && !bDown && !bUsed; }
	void Knock();
	// One step: `bHelped` a mate at its side is helping. Returns 0 going on, 1 raised, -1 bled out.
	int Step(bool bHelped, double Dt);
	// A hit while down: false when it was the last.
	bool Hurt(double Damage);
	double Share() const { return Math::Clamp(Revive / ReviveTime, 0.0, 1.0); }
};

}  // namespace Wow::Downed
