// World of Warriors: what a soldier who is not a player does in a fight and between fights
// (PROJECT_NOTES.md section 4), standard C++. Wow::Ai::Brain (WowAi.h) decides what is going on; the
// pieces here are how it goes about it: how steady its hands are, what is cover and where, and the
// way it goes over a map when nobody has been found yet. Ported from the Godot test bed's
// scenes/range/bot_brain.gd (the numbers are its), the rounds of a team match made anew: the test bed
// sent its bots to where an enemy really was; here they know the two sides' starts, as a player
// does, and march to the sound of guns.
#pragma once

#include "WowMath.h"

#include <cmath>

namespace Wow::Ai
{
// How far apart two places are on the map, whatever their heights.
inline double Flat(const Vec3& A, const Vec3& B) { return std::hypot(A.X - B.X, A.Z - B.Z); }

// What a bot asks of the world.
class IAiWorld
{
public:
	virtual ~IAiWorld() = default;
	// True when nothing solid is between the two points.
	virtual bool Clear(const Vec3& From, const Vec3& To) const = 0;
	// The nearest ground to `Near` that can be stood on and walked to, within `Within` metres; false:
	// none. (A world that knows no better takes every place.)
	virtual bool Stand(const Vec3& Near, double Within, Vec3& Out) const
	{
		(void)Within;
		Out = Near;
		return true;
	}
};

// How well a bot shoots and how fast it reacts: 1 as a good player. Of each level most are weaker and
// a few better (the test bed's LEVEL_SKILL); `Roll` 0..1, one for each bot.
enum class Level : int { Easy, Normal, Hard };
double SkillFor(Level L, double Roll);
// Two bots who fight each other aim at least this well (never at a player): easy ones missed each
// other for twenty seconds at ten metres.
constexpr double DuelSkill = 1.0;

// ---- The hands ------------------------------------------------------------------------------
// The aim is never dead on: the first one is off by more the further away the target is, and closes
// while it is held in view; it wanders always, more when either of the two is moving; the first
// shots of a burst go wide.
class Hands
{
public:
	static constexpr double SwayEvery = 0.25;
	static constexpr double KickSettle = 7.0;
	// The share of the weapon's recoil that is pulled back down, as a player's mouse does.
	static constexpr double RecoilControl = 0.7;

	// Somebody new in sight, `Distance` metres off.
	void Meet(double Distance, double Skill, Math::Random& Rng);
	// The start of a burst.
	void Burst(double Distance, double Skill, Math::Random& Rng);
	void Step(double Dt, double Distance, double TargetSpeed, double OwnSpeed, double Skill, Math::Random& Rng);
	// How far off the aim is now (radians: yaw left positive, pitch up).
	double Yaw() const { return Error.X + Sway.X + Kick.X; }
	double Pitch() const { return Error.Y + Sway.Y + Kick.Y; }
	// One standard deviation of the wander (radians).
	static double SwayFor(double Distance, double TargetSpeed, double OwnSpeed, double Skill);

private:
	Vec2 Error, Sway, SwayGoal, Kick;
	double SwayLeft = 0.0;
};

// ---- Cover -----------------------------------------------------------------------------------
namespace Cover
{
	constexpr double HiddenHeight = 1.05;  // a crouched head
	constexpr double PeekHeight = 1.55;    // a standing eye
	constexpr double Rings[4] = {2.5, 4.5, 7.0, 10.0};
	constexpr int Directions = 12;

	enum class Kind : int { None, Low, LeanLeft, LeanRight };
	// What `Spot` is against somebody at `Enemy` (feet): low cover (a crouched head behind something,
	// a standing eye over it), a corner (a standing eye behind something, one leaned out to that side
	// not), or none.
	Kind Of(const Vec3& Spot, const Vec3& Enemy, const IAiWorld& World);
	// The nearest cover round `Me` with a clear way to it, not across the open towards the enemy.
	bool Find(const Vec3& Me, const Vec3& Enemy, const IAiWorld& World, Vec3& Out, Kind& OutKind);
}

// ---- Over the map ----------------------------------------------------------------------------
// A team match's rounds. The ground between the two sides' starts is a band with a width: each bot
// goes forward in a lane of its own, stops a moment at places on the way, reaches the other side's
// end, then turns about the band by other lanes. A gunfight heard far off draws it there, coming in
// from a side rather than straight.
class Rounds
{
public:
	static constexpr double Width = 32.0;      // half the band
	static constexpr double There = 3.5;       // this near a place counts as there
	static constexpr double FarShot = 260.0;   // a gunshot carries this far, vaguely
	static constexpr double RumourError = 0.12;  // off by this share of its distance
	static constexpr double RumourFor = 28.0;  // seconds a rumour is worth going after
	static constexpr double RumourRest = 9.0;  // and between listening to two

	// The two sides' ends (its own first) and its lane, -1 left .. 1 right.
	void Begin(const Vec3& InHome, const Vec3& InAway, double InLane);
	bool IsSet() const { return bSet; }
	// Where to go now; false: it stands and looks about (`Wait` left).
	bool Where(const Vec3& Me, double Dt, const IAiWorld& World, Math::Random& Rng, Vec3& Out);
	// A shot far off. Not everybody runs to every shot.
	void HearFar(const Vec3& From, const Vec3& Me, Math::Random& Rng);
	bool OnRumour() const { return RumourLeft > 0.0; }
	// That place is not to be reached: another.
	void Drop();
	// Watching from where it stopped, low.
	bool IsWatching() const { return Wait > 0.0 && bWatch; }

private:
	void Next(const Vec3& Me, const IAiWorld& World, Math::Random& Rng);
	bool bSet = false;
	Vec3 Home, Away;
	double Lane = 0.0;
	int Leg = 0;
	bool bGoal = false;
	Vec3 Goal;
	double Wait = 0.0;
	bool bWatch = false;
	Vec3 Rumour, Flank;
	double RumourLeft = 0.0, Deaf = 0.0;
	bool bFlanked = false;
};

} // namespace Wow::Ai
