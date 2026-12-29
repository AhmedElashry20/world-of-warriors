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

// Two teams, who is on which (players positive ids, bots negative), score, clock and phase.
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
	std::array<int, 2> Scores{0, 0};
	std::map<int, int> TeamOf;
	std::map<int, Stats> PlayerStats;
	int Winner = Draw;
	bool bKillsScore = true;
	int ScoreLimitOverride = 0;
	int Round = 1;

	explicit TeamMatch(const MatchRules& R = MatchRules());
	int Join(int Id);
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
	// The phase that just started, or -1.
	int Tick(double Dt);
	void EndRound(int Team);
	int Limit() const { return ScoreLimitOverride > 0 ? ScoreLimitOverride : Rules.ScoreLimit; }
	bool AddPoints(const std::array<int, 2>& Earned);
	int Count(int Team, bool bHumansOnly = false) const;

private:
	void Finish();
	void Restart();
	int ABot(int Team, const std::vector<int>& Skip) const;
};

// The combat operation's safe circle (PUBG): waits, shows the next, closes; hurts outside.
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
	static constexpr std::array<PhaseSpec, 5> Phases{{
		{40.0, 30.0, 0.6, 2.0},
		{30.0, 25.0, 0.6, 4.0},
		{25.0, 20.0, 0.55, 6.0},
		{20.0, 15.0, 0.5, 9.0},
		{15.0, 15.0, 0.0, 14.0},
	}};

	State CurrentState = State::Waiting;
	int PhaseIndex = 0;
	double Clock = 0.0;
	Vec2 Centre;
	double Radius = 0.0;
	Vec2 NextCentre;
	double NextRadius = 0.0;

	explicit ShrinkingZone(const Rect& Area = {-180, -180, 360, 360}, uint64_t Seed = 1);
	void Tick(double Dt);
	bool Contains(Vec2 P) const { return (P - Centre).Length() <= Radius; }
	double DamagePerSecond() const;

private:
	void PickNext();
	Rect Area;
	Math::Random Rng;
	Vec2 FromCentre;
	double FromRadius = 0.0;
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
	// AtFlags[i] = {count of team 0, count of team 1} at flag i. Whole points earned this tick.
	std::array<int, 2> Tick(double Dt, const std::vector<std::array<int, 2>>& AtFlags);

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
	Vec2 Position() const;
	Vec2 NextPosition() const;
	std::array<int, 2> Tick(double Dt, int N0, int N1);

private:
	std::array<double, 2> Points{0.0, 0.0};
};

// Where a bot goes when nothing else is going on, in the objective modes (the brain's patrol).
namespace Objective
{
	// Domination: the nearest flag its team does not hold; all held: the nearest one being taken
	// back (progress against it), else the nearest. One in five of a side (by `Id`) stays with a flag
	// it holds instead, the one nearest the enemy's; with all of them held they share them out.
	Vec2 ForDomination(const Domination& D, int Team, const Vec2& Me, int Id = 1);
	// Hardpoint: the zone; in its last `Soon` seconds, the next one (to be there first).
	constexpr double HardpointSoon = 10.0;
	Vec2 ForHardpoint(const Hardpoint& H);
	// A place to stand inside a circle of `Radius` round `Centre`, spread by `Id` (bots do not
	// stack on one spot), within 60% of the radius.
	Vec2 SpotIn(const Vec2& Centre, double Radius, int Id);
}

} // namespace Wow
