// World of Warriors: enemy AI rules (PROJECT_NOTES.md section 4), standard C++.
// patrol -> investigate (a sound, a teammate's report) -> combat -> retreat (morale) -> search
// the last known place -> patrol. An enemy knows about a player only by sight (a cone and a
// clear line), by sound (shots, footsteps), by a teammate's report, or when the player is very
// close. Sight shrinks at night, against a crouched or prone player, and with the player's
// Tactical awareness.
//
// The brain decides intent (where to go, where to look, fire or not, crouch, sprint); the Unreal
// side turns that into the same Input frames a player sends, so a bot obeys exactly the movement
// and weapon rules a player does. Ported from the Godot test bed's scenes/range/bot_brain.gd
// (the numbers), with retreat by morale added (it was not in the test bed).
#pragma once

#include "WowMath.h"

#include <algorithm>
#include <vector>

namespace Wow::Ai
{

enum class State : int { Patrol, Investigate, Combat, Retreat, Search };
const char* StateName(State S);

struct Senses
{
	static constexpr double SightRange = 75.0;
	static constexpr double SightCone = 1.13;      // half-angle, radians (65 degrees)
	static constexpr double NoticeRange = 7.0;     // all round, any light
	static constexpr double Hearing = 45.0;        // a shot
	static constexpr double NightSight = 0.45;     // share of the range at night
	static constexpr double NightCone = 0.8;       // share of the cone at night
	static constexpr double CrouchSight = 0.7;
	static constexpr double ProneSight = 0.45;
	static constexpr double TacticalPerPoint = 0.03;  // each point of the player's Tactical above 5
	static constexpr double TacticalFloor = 0.6;
	// Footsteps heard within: sprinting, running / walking, crouched or prone.
	static constexpr double StepsSprint = 15.0;
	static constexpr double StepsRun = 6.0;
	static constexpr double StepsQuiet = 2.0;
};

// What the AI can know of one player this tick (the server fills it in).
struct Contact
{
	int Id = 0;
	Vec3 Position;          // feet
	double ChestHeight = 1.3;
	bool bAlive = true;
	int Stance = 0;         // Movement::Stand / Crouch / Prone
	double Speed = 0.0;
	bool bSprinting = false;
	double Tactical = 5.0;  // the player's Tactical awareness attribute
	bool bSpawnProtected = false;
};

class IAiWorld
{
public:
	virtual ~IAiWorld() = default;
	// True when nothing solid is between the two points.
	virtual bool Clear(const Vec3& From, const Vec3& To) const = 0;
};

// How far this observer can see `C` (0: not at all) and hear its footsteps. `SightScale`: the
// share of sight the air leaves (Weather::SightFactor: dust and sandstorms).
double SightRangeFor(const Contact& C, bool bNight, double SightScale = 1.0);
double StepsHeardWithin(const Contact& C);
// Whether an observer at `Eye` facing `Yaw` sees `C` now.
bool CanSee(const Vec3& Eye, double Yaw, const Contact& C, bool bNight, bool bAlreadyFighting, const IAiWorld& World,
	double SightScale = 1.0);

struct Intent
{
	State Mode = State::Patrol;
	bool bMove = false;
	Vec3 MoveTo;
	bool bLook = false;
	Vec3 LookAt;
	bool bFire = false;
	bool bAim = false;
	bool bReload = false;
	bool bCrouch = false;
	bool bSprint = false;
	int Target = 0;  // the contact's id in combat, 0 none
};

class Brain
{
public:
	static constexpr double Reaction = 0.75;        // seconds from first sight to first shot
	static constexpr double LoseAfter = 3.0;        // seconds unseen before searching
	static constexpr double SearchFor = 12.0;       // seconds of searching before patrol
	static constexpr double InvestigateFor = 15.0;
	static constexpr double ArriveWithin = 2.0;
	static constexpr double ReportRange = 60.0;
	// Morale 0..1: falls with wounds and fallen teammates, climbs back slowly; below RetreatBelow
	// (and hurt) the bot falls back, until it is back over RallyAbove.
	static constexpr double RetreatBelow = 0.3;
	static constexpr double RallyAbove = 0.6;
	static constexpr double MoraleRecovery = 0.04;  // per second
	static constexpr double WoundMorale = 1.2;      // times the share of health lost
	static constexpr double FriendDownMorale = 0.2;
	static constexpr double RetreatDistance = 25.0;
	static constexpr double RetreatMax = 12.0;      // seconds at most

	State Mode = State::Patrol;
	double Morale = 1.0;
	double Skill = 1.0;     // lower: slower reaction (easier enemies)
	double SightScale = 1.0;  // the share of sight the air leaves (dust, a sandstorm, rain)
	double HearScale = 1.0;   // the share of footsteps' range heard (rain covers them)
	// The patrol is the mode's objective (a flag, the hardpoint): run there while far.
	bool bObjective = false;
	static constexpr double HurryBeyond = 15.0;
	Vec3 LastKnown;
	int Target = 0;

	explicit Brain(uint64_t Seed = 1);

	// Events from the server.
	void HearShot(const Vec3& From, const Vec3& Me);
	bool HearReport(const Vec3& At, const Vec3& Me);
	void TakeDamage(double Amount, double MaxHealth, const Vec3& From);
	void FriendDown(const Vec3& Where, const Vec3& Me);
	// A stun grenade: sees nobody new and fires at nothing for `Seconds`.
	void Blind(double Seconds) { BlindLeft = std::max(BlindLeft, Seconds); }
	bool IsBlind() const { return BlindLeft > 0.0; }

	// One decision. `Patrol`: places to walk between (empty: stand guard).
	Intent Think(double Dt, const Vec3& Me, const Vec3& Eye, double Yaw, double HealthShare, bool bNight,
		const std::vector<Contact>& Enemies, const std::vector<Vec3>& Patrol, const IAiWorld& World);

	double SeenFor() const { return Seen; }
	// Seconds since the target was last in sight (in combat).
	double UnseenFor() const { return Unseen; }

private:
	void SetState(State S);
	Math::Random Rng;
	double Seen = 0.0;
	double Unseen = 0.0;
	double InState = 0.0;
	double FireLeft = 0.0;
	double Pause = 0.0;
	size_t PatrolIndex = 0;
	double Wait = 0.0;
	Vec3 RetreatTo;
	Vec3 SearchAt;
	double BlindLeft = 0.0;
};

// When a fighting bot throws a fragmentation grenade where its target was last seen (gone
// behind cover), and how: the bot then holds the grenade button for `Cook` seconds looking along
// {Yaw, Pitch} and lets go, so the throw itself obeys a player's rules.
struct ThrowPlan
{
	bool bThrow = false;
	double Yaw = 0.0;
	double Pitch = 0.0;
	double Cook = 0.0;     // seconds to hold before letting go
	double Flight = 0.0;   // seconds in the air
	Vec3 At;               // where it should land
};

class Thrower
{
public:
	static constexpr double MinRange = 9.0;      // beyond its own blast (GrenadeSim::Outer)
	static constexpr double MaxRange = 26.0;
	static constexpr double HiddenFor = 1.5;     // seconds the target has been out of sight
	static constexpr double Cooldown = 15.0;     // seconds between two throws of one bot
	static constexpr double Rate = 0.35;         // chance per second once everything holds
	static constexpr double FriendClear = 8.0;   // no teammate this close to where it lands
	static constexpr double FuseAtLanding = 0.8; // a full cook leaves this much fuse when it lands
	static constexpr double MaxCook = 2.0;

	explicit Thrower(uint64_t Seed = 1);

	// One decision a tick. `Hand`: where the grenade leaves; `Friends`: teammates' feet.
	ThrowPlan Decide(double Dt, const Brain& B, const Vec3& Hand, int Grenades, const std::vector<Vec3>& Friends,
		const IAiWorld& World);
	// The low arc or, when something is in its way, the high lob; bThrow false when neither is clear.
	static ThrowPlan Aim(const Vec3& Hand, const Vec3& At, const IAiWorld& World, double Skill);

private:
	Math::Random Rng;
	double Wait = 0.0;
};

// Looking after itself (the test bed's bot_brain.gd _wants_heal / _wants_pills): out of an enemy's
// sight (not fighting, or none seen for HealHidden seconds), a bot heals below HealBelow health,
// and binds a bleeding or mends a hurt limb at any health, when it carries something for it; it
// takes pills when it has some and the energy is under PillsBelow, hurt under PillsHurt or in a
// fight or a search.
namespace Care
{
	constexpr double HealBelow = 60.0;
	constexpr double HealHidden = 3.0;
	constexpr double PillsBelow = 30.0;
	constexpr double PillsHurt = 85.0;

	bool WantsHeal(double Health, bool bBleeding, bool bLimbHurt, bool bHasCure, bool bBusy, State S, double UnseenFor);
	bool WantsPills(int Pills, double Boost, bool bBusy, bool bEnemyInSight, double Health, State S, double UnseenFor);
}

// How well a bot fights at the level the player chose in the lobby (the test bed's LEVEL_SKILL): most
// of a side are ordinary, the rest are its good ones. `Roll` 0..1 picks which; 1 is a bot as strong as
// a player, what every bot is when no level was asked for.
enum class Level : int { Easy, Normal, Hard };
double SkillFor(Level L, double Roll);

} // namespace Wow::Ai
