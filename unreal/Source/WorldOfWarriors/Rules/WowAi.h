// World of Warriors: enemy AI rules (PROJECT_NOTES.md section 4), standard C++. (How a bot aims, takes
// cover and goes over a map: WowTactics.h.)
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
//
// In a fight it goes to cover where there is some, hides and looks out in turn, and comes out of it
// when that has gone on too long; in the open it sidesteps, or lies down for a long shot; it runs
// from a grenade; hurt and out of sight it treats itself; with a place to take (a flag, the zone) it
// pushes on there through a fight.
#pragma once

#include "WowMath.h"
#include "WowTactics.h"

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
	static constexpr double FlashNight = 1.0;      // a muzzle's flash gives its owner away at night too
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
	double EyeHeight = 1.55;
	bool bAlive = true;
	int Stance = 0;         // Movement::Stand / Crouch / Prone
	double Speed = 0.0;
	bool bSprinting = false;
	double Tactical = 5.0;  // the player's Tactical awareness attribute
	bool bSpawnProtected = false;
	bool bFiring = false;   // shooting just now, the flash to be seen
	bool bBot = false;      // no player (see DuelSkill)
	bool bHelpless = false;  // knocked down: whoever still stands comes first
};

// What the bot knows of itself this tick.
struct Self
{
	double Health = 100.0;
	double Speed = 0.0;
	int Ammo = 30;
	int Magazine = 30;
	bool bReloading = false;
	bool bBleeding = false;
	bool bLimbHurt = false;
	bool bHasCure = false;   // something to treat itself with
	bool bTreating = false;  // at it now
	int Pills = 0;
	double Boost = 0.0;
	bool bBusy = false;      // the hands are at something else
};

// How far this observer can see `C` (0: not at all) and hear its footsteps. `SightScale`: the
// share of sight the air leaves (Weather::SightFactor: dust and sandstorms).
double SightRangeFor(const Contact& C, bool bNight, double SightScale = 1.0);
double StepsHeardWithin(const Contact& C);
// Whether an observer at `Eye` facing `Yaw` sees `C` now.
// (`Height`: what of him it sees, over his feet: the chest, or the eyes over some cover.)
bool CanSee(const Vec3& Eye, double Yaw, const Contact& C, bool bNight, bool bAlreadyFighting, const IAiWorld& World,
	double SightScale = 1.0, double* Height = nullptr);

// A sentry makes somebody out little by little, not at once: the longer the further off, the slower he
// moves and the lower he keeps, and it forgets him when he is gone from sight. Footsteps alone turn its
// head, no more. Full: it has him (what it does then is the brain's as ever).
class Notice
{
public:
	static constexpr double Quickest = 0.6;   // seconds, within Senses::NoticeRange
	static constexpr double Slowest = 5.0;    // at the end of its sight
	static constexpr double ByEar = 1.6;      // seconds of footsteps until it looks round as far as it will
	static constexpr double EarMost = 0.6;
	static constexpr double Forgets = 6.0;    // from full to nothing
	static constexpr double Turns = 0.35;     // from here on it looks to where he was

	void Tick(double Dt, const Vec3& Eye, double Yaw, const Contact& C, bool bNight, const IAiWorld& World, double SightScale = 1.0, double HearScale = 1.0);
	double Share() const { return S; }
	bool IsFull() const { return S >= 1.0; }
	bool IsWary() const { return S >= Turns; }
	const Vec3& Where() const { return At; }

private:
	double S = 0.0;
	Vec3 At;
};

struct Intent
{
	State Mode = State::Patrol;
	bool bMove = false;
	Vec3 MoveTo;
	// MoveTo is a step or two away: straight there, no way to be looked for.
	bool bStep = false;
	bool bLook = false;
	Vec3 LookAt;
	// Facing the way it goes, turned off it by `Glance` (radians, left positive).
	bool bAlong = false;
	double Glance = 0.0;
	// How far off the aim is (radians), to be added to the way to LookAt.
	double AimYaw = 0.0;
	double AimPitch = 0.0;
	bool bFire = false;
	bool bAim = false;
	bool bReload = false;
	bool bCrouch = false;
	bool bProne = false;
	bool bSprint = false;
	int Lean = 0;    // -1 left, 1 right
	bool bHeal = false;
	bool bPills = false;
	int Target = 0;  // the contact's id in combat, 0 none
};

class Brain
{
public:
	static constexpr double Reaction = 0.75;        // seconds from first sight to first shot, at most
	static constexpr double ReactionLeast = 0.45;
	static constexpr double LoseAfter = 3.0;        // seconds unseen before searching
	static constexpr double SearchFor = 12.0;       // seconds of searching before patrol
	static constexpr double InvestigateFor = 25.0;
	static constexpr double ArriveWithin = 2.0;
	static constexpr double ReportRange = 60.0;
	static constexpr double LookEvery = 0.06;       // seconds between two looks round (rays cost)
	// The band of distances kept in the open.
	static constexpr double Near = 9.0;
	static constexpr double Far = 30.0;
	static constexpr double AimBeyond = 14.0;       // sights to the eye from here on
	// Cover: held this long at most, then out of it and at them.
	static constexpr double HoldMost = 11.0;
	static constexpr double HoldHurt = 24.0;        // badly hurt (below PushHurt): longer, not for good
	static constexpr double PressFor = 5.0;
	// Far off it gets nowhere by looking out: sooner on to the next cover nearer to him, at a run.
	static constexpr double BoundBeyond = 26.0;
	static constexpr double BoundAfter = 5.5;
	// A place to be taken: pushed on to unless the enemy is this near or it is this badly hurt; a
	// fight that stays near is broken off after a while; firing on the walk, by turns.
	static constexpr double PushNear = 12.0;
	static constexpr double PushHurt = 40.0;
	static constexpr double PushFightMax = 6.0;
	static constexpr double PushBreak = 8.0;
	static constexpr double PushFire = 45.0;
	static constexpr double PushBeat = 2.5;
	static constexpr double GrenadeFlee = 7.5;
	static constexpr double RushFor = 3.0;          // after its stun grenade has gone off
	static constexpr double ProneBeyond = 42.0;     // a long shot in the open may be taken lying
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
	double Skill = 1.0;     // lower: slower reaction, a less steady aim (easier enemies)
	double SightScale = 1.0;  // the share of sight the air leaves (dust, a sandstorm, rain)
	double HearScale = 1.0;   // the share of footsteps' range heard (rain covers them)
	// The patrol is the mode's objective (a flag, the hardpoint): run there while far, and on through a
	// fight until within `ObjectiveWithin`.
	bool bObjective = false;
	double ObjectiveWithin = 5.0;
	static constexpr double HurryBeyond = 15.0;
	Vec3 LastKnown;
	int Target = 0;
	// Standing at its place, something caught its eye or ear there: it looks that way.
	bool bWary = false;
	Vec3 WaryAt;
	// On guard over `GuardAt`: it stands with its back to it and looks from side to side, slowly and always the
	// same way, so that whoever watches it knows when to go by. (Any other bot looks about as in a fight.)
	bool bGuard = false;
	Vec3 GuardAt;
	static constexpr double WatchHalf = 0.87;       // so far to each side, radians (50 degrees)
	static constexpr double WatchTurn = 2.6;        // seconds from one side to the other
	static constexpr double WatchRest = 1.9;        // seconds at each
	static double WatchOff(double Clock);           // how far off straight ahead it looks, `Clock` seconds on
	// A team match's rounds (none set: the patrol's places in turn).
	Rounds Round;
	// What it knows of itself, and the live grenades it sees or hears drop: set before each Think.
	Self Body;
	std::vector<Vec3> Dangers;

	explicit Brain(uint64_t Seed = 1);

	// Back in the fight with a new body: what was going on is over.
	void Fresh();

	// Events from the server. `bMate`: a teammate's shot (not gone after, but worth coming nearer).
	void HearShot(const Vec3& From, const Vec3& Me, bool bMate = false);
	bool HearReport(const Vec3& At, const Vec3& Me);
	void TakeDamage(double Amount, double MaxHealth, const Vec3& From);
	void FriendDown(const Vec3& Where, const Vec3& Me);
	// A stun grenade: sees nobody new and fires at nothing for `Seconds`.
	void Blind(double Seconds) { BlindLeft = std::max(BlindLeft, Seconds); }
	bool IsBlind() const { return BlindLeft > 0.0; }
	// Its own stun grenade is on its way, to go off in `Fuse` seconds: it looks away, then rushes.
	void Flashed(double Fuse);
	// Its own smoke is on its way to `At`: it goes behind it.
	void Smoked(const Vec3& At);
	// The place it is going to cannot be reached (it is stuck): something else.
	void GiveUpWay();

	// One decision. `Patrol`: places to walk between (empty: stand guard).
	Intent Think(double Dt, const Vec3& Me, const Vec3& Eye, double Yaw, double HealthShare, bool bNight,
		const std::vector<Contact>& Enemies, const std::vector<Vec3>& Patrol, const IAiWorld& World);

	double SeenFor() const { return Seen; }
	// Seconds since the target was last in sight (in combat); hiding on purpose does not count.
	double UnseenFor() const { return Unseen; }
	// Seconds since any enemy was in sight, whatever it is doing.
	double QuietFor() const { return Quiet; }
	bool InCover() const { return bCovered && !bOnWay; }

private:
	void SetState(State S);
	void Look(const Vec3& Me, const Vec3& Eye, double Yaw, bool bNight, const std::vector<Contact>& Enemies, const IAiWorld& World);
	void Fight(double Dt, const Vec3& Me, const Vec3& Eye, double Yaw, const Vec3* Goal, const IAiWorld& World, Intent& Out);
	void Shoot(double Dt, const Vec3& Me, const Vec3& Eye, double Yaw, Intent& Out);
	void Hold(double Dt, const Vec3& Eye, const IAiWorld& World, Intent& Out);
	bool Go(const Vec3& Me, const Vec3& To, const IAiWorld& World, Intent& Out, double Within = ArriveWithin);
	double Aiming() const { return bFoeBot ? std::max(Skill, DuelSkill) : Skill; }

	Math::Random Rng;
	Hands Aim;
	double Seen = 0.0;
	double Unseen = 0.0;
	double Quiet = 100.0;
	double InState = 0.0;
	double FireLeft = 0.0;
	double Pause = 0.0;
	size_t PatrolIndex = 0;
	double Wait = 0.0;
	Vec3 RetreatTo;
	Vec3 SearchAt;
	double BlindLeft = 0.0;
	double LookLeft = 0.0;
	bool bVisible = false;
	bool bFoeBot = false;
	double FoeSpeed = 0.0;
	double FoeChest = 1.3;
	double React = Reaction;
	bool bCareless = false;
	// Cover in this fight, whether it is still going there, the turns of hiding and looking out.
	bool bCovered = false;
	bool bOnWay = false;
	Vec3 CoverAt;
	Cover::Kind CoverIs = Cover::Kind::None;
	double CoverCheck = 0.0;
	double Peek = 0.0;
	bool bHiding = false;
	double Held = 0.0;
	double BoundRest = 0.0;  // before the next look for a cover further on
	double Press = 0.0;
	bool bPressFlank = false;
	bool bBound = false;     // on the run to the next cover
	Vec3 PressVia;
	double Prone = 0.0;
	double StrafeLeft = 0.0;
	bool bStrafe = false;
	Vec3 StrafeTo;
	double PushClock = 0.0;
	double CloseFight = 0.0;
	double BreakLeft = 0.0;
	double AwayLeft = 0.0;
	double Rush = 0.0;
	double HideLeft = 0.0;
	Vec3 HideAt;
	// Where it looks while it stands (Hold).
	double HoldLeft = 0.0;
	Vec3 HoldLook;
	bool bWatch = false;     // the guard's own way to look is chosen, for this post and place
	Vec3 WatchWay;
	Vec3 WatchFrom;
	Vec3 WatchOf;
	double WatchClock = 0.0;
	bool bVia = false;
	bool bPlanned = false;
	Vec3 Via;
	double SearchMost = SearchFor;
	bool bStay = false;
	// The last place looked up on the ground, and what came of it (Go).
	Vec3 Asked;
	Vec3 Found;
	bool bAsked = false;
	bool bFound = false;
};

// When a fighting bot throws a grenade where its target was last seen (gone behind cover), and
// how: the bot then holds the grenade button for `Cook` seconds looking along {Yaw, Pitch} and lets
// go, so the throw itself obeys a player's rules. Near, or with nothing else, it is a stun grenade,
// and the bot rushes in behind it; badly hurt with the enemy still about, a smoke between the two.
enum class ThrowKind : int { Frag, Smoke, Flash };
struct ThrowPlan
{
	bool bThrow = false;
	ThrowKind Kind = ThrowKind::Frag;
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
	static constexpr double HiddenFor = 1.2;     // seconds the target has been out of sight
	static constexpr double Cooldown = 13.0;     // seconds between two throws of one bot
	static constexpr double Rate = 0.35;         // chance per second once everything holds
	static constexpr double FriendClear = 8.0;   // no teammate this close to where it lands
	static constexpr double FuseAtLanding = 0.8; // a full cook leaves this much fuse when it lands
	static constexpr double MaxCook = 2.0;
	// A stun grenade between these distances, that often when there is a frag as well.
	static constexpr double FlashNear = 5.0;
	static constexpr double FlashFar = 18.0;
	static constexpr double FlashShare = 0.4;
	// A smoke: below this health, the enemy between these distances, landing halfway.
	static constexpr double SmokeBelow = 60.0;
	static constexpr double SmokeNear = 18.0;
	static constexpr double SmokeFar = 45.0;
	static constexpr double SmokeShort = 10.5;
	static constexpr double SmokeEvery = 20.0;

	explicit Thrower(uint64_t Seed = 1);

	// One decision a tick. `Hand`: where the grenade leaves; `Friends`: teammates' feet.
	ThrowPlan Decide(double Dt, const Brain& B, const Vec3& Hand, int Grenades, const std::vector<Vec3>& Friends,
		const IAiWorld& World, int Flashes = 0, int Smokes = 0);
	// The low arc or, when something is in its way, the high lob; bThrow false when neither is clear.
	static ThrowPlan Aim(const Vec3& Hand, const Vec3& At, const IAiWorld& World, double Skill);

private:
	Math::Random Rng;
	double Wait = 0.0;
	double SmokeWait = 0.0;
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

} // namespace Wow::Ai
