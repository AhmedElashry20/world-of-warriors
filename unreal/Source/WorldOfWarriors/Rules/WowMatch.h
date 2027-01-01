// World of Warriors: match rules (team match, the combat operation's shrinking circle,
// Domination, Hardpoint) in standard C++. Ported from the Godot test bed's core/match. All
// decided by the server; clients only draw what it sends (Unreal: replicated GameState).
#pragma once

#include "WowMath.h"

#include <array>
#include <map>
#include <vector>

namespace Wow
{

// A mode's numbers (a Data Asset in Unreal): data/modes/tdm.tres's values.
struct MatchRules
{
	int TeamSize = 4;
	int ScoreLimit = 30;
	double TimeLimit = 480.0;
	double Warmup = 5.0;
	double Results = 10.0;
	double RespawnTime = 3.0;
	bool bFriendlyFire = false;
};

struct Rect
{
	double X = 0.0;
	double Y = 0.0;
	double W = 0.0;
	double H = 0.0;

	Vec2 Center() const { return {X + W * 0.5, Y + H * 0.5}; }
	Vec2 End() const { return {X + W, Y + H}; }
	bool Has(Vec2 P, double Grow = 0.0) const
	{
		return P.X >= X - Grow && P.X <= X + W + Grow && P.Y >= Y - Grow && P.Y <= Y + H + Grow;
	}
};

// The teams, who is on which (players positive ids, bots negative), score, clock and phase. Two in the
// team modes; free for all is as many teams as men (SetTeamCount), each its own score.
class TeamMatch
{
public:
	enum class Phase : int { Warmup, Playing, Results };
	static constexpr int Teams = 2;
	static constexpr int Draw = -1;
	static constexpr int KillPoints = 100;
	static constexpr int HeadBonus = 50;
	static constexpr int CapturePoints = 150;
	static constexpr int TagPoints = 50;
	static constexpr int HoldPoints = 5;
	static constexpr int WinXp = 50;
	static constexpr int DrawXp = 25;
	static constexpr int LossXp = 15;

	struct Stats
	{
		int Kills = 0;
		int Deaths = 0;
		int Score = 0;
	};

	MatchRules Rules;
	Phase CurrentPhase = Phase::Warmup;
	double Clock = 0.0;
	std::vector<int> Scores{0, 0};
	std::map<int, int> TeamOf;
	std::map<int, Stats> PlayerStats;
	int Winner = Draw;
	bool bKillsScore = true;
	int ScoreLimitOverride = 0;
	int Round = 1;
	int TeamCount = Teams;
	// The last LastMinute seconds count every kill twice, so the side behind can still come back.
	bool bDoubleLast = false;
	static constexpr double LastMinute = 60.0;
	// A match won by holding places: from this share of the score to win on (either side's) the middle
	// flag or the zone pays double, and a fallen man's wait goes by who is ahead (0: neither).
	double StretchFrom = 0.0;
	// Level when the time runs out: this many seconds more, and the next point wins (the clock runs
	// under zero, which is how every side knows). Still level at its end: a draw.
	double Overtime = 0.0;
	// Bots a side has on top of the rules' team size (the war's chapters).
	std::array<int, 2> Extra{0, 0};

	explicit TeamMatch(const MatchRules& R = MatchRules());
	// Plays with `N` teams (two at least).
	void SetTeamCount(int N);
	int Join(int Id);
	// Joins on `Team` (a squad kept together, somebody coming back); no such team: as Join.
	int JoinTeam(int Id, int Team);
	void Leave(int Id);
	struct BotChange
	{
		std::vector<int> Added;
		std::vector<int> Removed;
	};
	BotChange BalanceBots(int NextBotId);
	int TeamFor(int Id) const;
	bool Enemies(int A, int B) const;
	bool CanDamage(int Shooter, int Victim) const;
	static int MatchXp(int Score, int Winner, int Team);
	void AddScore(int Id, int Points);
	bool OnKill(int Killer, int Victim, bool bHead = false);
	// The phase that just started, or -1. An end between two ticks (a kill, points, a round) is told by the
	// next one: whoever records the results listens here alone.
	int Tick(double Dt);
	void EndRound(int Team);
	int Limit() const { return ScoreLimitOverride > 0 ? ScoreLimitOverride : Rules.ScoreLimit; }
	bool AddPoints(const std::array<int, 2>& Earned);
	// Points a kill is worth now.
	int Worth() const { return bDoubleLast && CurrentPhase == Phase::Playing && Clock <= LastMinute && Clock > 0.0 ? 2 : 1; }
	// Either side within the last stretch of the score to win.
	bool InStretch() const;
	bool IsOvertime() const { return CurrentPhase == Phase::Playing && Clock < 0.0; }
	// Seconds a fallen member of `Team` waits: the rules'; in a match won by holding places less for a
	// side `Behind` of the limit down and more for the one that far in front.
	static constexpr double Behind = 0.2;
	static constexpr double RespawnBehind = 2.0;
	static constexpr double RespawnAhead = 5.0;
	double RespawnWait(int Team) const;
	// The highest score, and the highest of anybody but `Team` (free for all: whom one is up against).
	int BestScore() const;
	int BestOther(int Team) const;
	int Count(int Team, bool bHumansOnly = false) const;

private:
	bool bUntold = false;
	void Finish();
	void Restart();
	int ABot(int Team, const std::vector<int>& Skip) const;
};

// The combat operation's safe circle (PUBG): waits, shows the next, closes; hurts outside. Eight
// phases, 25 minutes from the last landing in a match that keeps its people; one that loses them early
// closes sooner (Pace).
class ShrinkingZone
{
public:
	enum class State : int { Waiting, Shrinking, Done };
	struct PhaseSpec
	{
		double Wait;
		double Close;
		double Share;
		double DamagePerSecond;
	};
	static constexpr std::array<PhaseSpec, 8> Phases{{
		{180.0, 240.0, 0.65, 0.4},
		{150.0, 150.0, 0.65, 1.0},
		{120.0, 110.0, 0.6, 2.0},
		{100.0, 80.0, 0.6, 4.0},
		{90.0, 60.0, 0.55, 6.0},
		{70.0, 45.0, 0.5, 9.0},
		{45.0, 30.0, 0.5, 12.0},
		{15.0, 15.0, 0.0, 16.0},
	}};
	// The share of a match's people a full one still has standing in each phase; with fewer the waits and
	// the closes are cut, to WaitLeast and CloseLeast of their length at the least.
	static constexpr std::array<double, 8> Standing{{1.0, 0.6, 0.42, 0.3, 0.2, 0.13, 0.08, 0.05}};
	static constexpr double WaitLeast = 0.33;
	static constexpr double CloseLeast = 0.5;

	State CurrentState = State::Waiting;
	int PhaseIndex = 0;
	// While true the first wait does not count down: somebody is still aboard, falling or under a canopy.
	bool bHold = false;
	double Clock = 0.0;
	Vec2 Centre;
	double Radius = 0.0;
	Vec2 NextCentre;
	double NextRadius = 0.0;

	explicit ShrinkingZone(const Rect& Area = {-180, -180, 360, 360}, uint64_t Seed = 1);
	void Tick(double Dt);
	// Each tick, before Tick: `Up` of the `Lobby` who started are still standing.
	void Pace(int Up, int Lobby);
	// How crowded phase `P` is with that many: 1 as a full match or more, down to 0.
	static double CrowdAt(int P, int Up, int Lobby);
	bool Contains(Vec2 P) const { return (P - Centre).Length() <= Radius; }
	// The whole ground it closes on.
	const Rect& Ground() const { return Area; }
	double DamagePerSecond() const;

private:
	void PickNext();
	Rect Area;
	Math::Random Rng;
	Vec2 FromCentre;
	double FromRadius = 0.0;
	double Crowd = 1.0;
	double CloseTotal = 0.0;
};

// Call of Duty's Domination: three flags; standing alone at one takes it; held flags earn points.
class Domination
{
public:
	static constexpr double Radius = 6.0;
	static constexpr double CaptureTime = 8.0;
	static constexpr double PointsPerSecond = 1.0 / 3.0;

	struct Flag
	{
		Vec2 Position;
		int Owner = -1;          // -1 nobody, 0, 1
		double Progress = 0.0;   // -1 team 0 .. +1 team 1
	};
	std::vector<Flag> Flags;

	explicit Domination(const Rect& Area = {-180, -180, 360, 360});
	// Where the flags stand round `At`: along the line between the two sides' starts, `Gap` apart.
	static constexpr double Gap = 80.0;
	static std::array<Vec2, 3> Line(const Vec2& At, const Vec2& Side0, const Vec2& Side1, double Apart = Gap);
	// The flag in the middle, which pays double in the last stretch, and how many flags a side must hold
	// to win: the last point waits for them, so a match is closed by taking ground.
	static constexpr int Middle = 1;
	static constexpr int ToClose = 2;
	// AtFlags[i] = {count of team 0, count of team 1} at flag i; `Heavy`: the flag that pays double now
	// (-1: none). Whole points earned this tick.
	std::array<int, 2> Tick(double Dt, const std::vector<std::array<int, 2>>& AtFlags, int Heavy = -1);
	int Held(int Team) const;
	// `Earned` as it counts for sides on `Scores` out of `Limit`: a side short of ToClose flags stops a
	// point before the end.
	std::array<int, 2> Closing(std::array<int, 2> Earned, const std::vector<int>& Scores, int Limit) const;

private:
	std::array<double, 2> Points{0.0, 0.0};
};

// Call of Duty's Hardpoint: one zone moving every RotateTime; one team alone in it earns.
class Hardpoint
{
public:
	static constexpr double Radius = 7.0;
	static constexpr double RotateTime = 60.0;
	static constexpr double PointsPerSecond = 1.0;
	// In a city its places are within this of the landmark, each way (over a whole district it moved
	// on before most got there).
	static constexpr double Reach = 90.0;
	static constexpr int Nobody = -1;
	static constexpr int Contested = 2;

	std::vector<Vec2> Places;
	int Index = 0;
	double Clock = RotateTime;
	int Holder = Nobody;

	explicit Hardpoint(const Rect& Area = {-180, -180, 360, 360});
	// The next place is settled and called this long before the zone moves: time to get there first.
	static constexpr double Warn = 20.0;

	Vec2 Position() const;
	Vec2 NextPosition() const;
	// The place after this one chosen: of those neither here nor the one before, the nearest to `Near` (the
	// start of the side behind), put next in the order. (In a fixed order a side that held the first
	// places ran away with it.) True when the order changed.
	bool ChooseNext(const Vec2& Near);
	bool IsWarning() const { return Clock <= Warn; }
	std::array<int, 2> Tick(double Dt, int N0, int N1);

private:
	std::array<double, 2> Points{0.0, 0.0};
};

// Where a bot goes when nothing else is going on, in the objective modes (the brain's patrol).
namespace Objective
{
	// Domination, for a whole pair at a time: what a flag costs in metres of walking, for each of the side
	// already going there, for being one's own and quiet, for being one's own with an enemy at it; the
	// middle one draws them in the last stretch; the one they are on their way to is kept unless another is
	// this much better. (Each going for the nearest at that thought walked to and fro between two.)
	constexpr double Crowded = 45.0;
	constexpr double Guard = 90.0;
	constexpr double Trouble = 10.0;
	constexpr double Double = 40.0;
	constexpr double Keep = 40.0;
	// Those are for flags this far apart (metres); on a bigger ground the walking counts for as much less.
	// (Al-Dirah's stand 120 m apart: a side with one flag of three sat at it to the end, and nobody met.)
	constexpr double Near = 60.0;
	double Between(const Domination& D);
	// `Going[i]`, `Here[i]`: each side's men sent to and standing at flag i; `Had`: theirs now, or -1.
	int ChooseFlag(const Domination& D, int Team, const Vec2& At, const std::vector<std::array<int, 2>>& Going,
		const std::vector<std::array<int, 2>>& Here, int Had, bool bStretch);
	// Domination: the nearest flag its team does not hold; all held: the nearest one being taken
	// back (progress against it), else the nearest. One in five of a side (by `Id`) stays with a flag
	// it holds instead, the one nearest the enemy's; with all of them held they share them out.
	Vec2 ForDomination(const Domination& D, int Team, const Vec2& Me, int Id = 1);
	// Hardpoint: the zone; in its last `Soon` seconds, the next one (to be there first).
	constexpr double HardpointSoon = 10.0;
	Vec2 ForHardpoint(const Hardpoint& H);
	// The part of a ground that a round of the operation is fought over: all of it with FullHouse people or more; with
	// fewer a part of it, no less than PartLeast each way for FewPeople, and another one each round.
	constexpr int FullHouse = 24;
	constexpr int FewPeople = 8;
	constexpr double PartLeast = 680.0;
	Rect PartOf(const Rect& Whole, int People, int Round);
	// A place to stand inside a circle of `Radius` round `Centre`, spread by `Id` (bots do not
	// stack on one spot), within 60% of the radius.
	Vec2 SpotIn(const Vec2& Centre, double Radius, int Id);
}

} // namespace Wow
