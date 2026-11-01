// World of Warriors: running a story mission on the server (the test bed's
// scenes/range/story_director.gd, its rules without the map): which enemies each step sends and
// where from, the hold's waves, enemies that fled a square or fell, the stragglers who come for the
// player, the checkpoint a fallen player comes back at, and what the clients are told. The level
// gives the places by name ("start", "landmark", "landmark_approach", "extract", or any a mission
// names); the game mode spawns, removes and steers the bots as it is told. Standard C++.
#pragma once

#include "WowMath.h"
#include "WowStory.h"

#include <map>
#include <string>
#include <vector>

namespace Wow::Story
{

// The test bed's numbers.
constexpr double HoldEvery = 18.0;      // a wave every so many seconds while holding
constexpr int HoldWave = 2;             // of so many
constexpr double HoldNear = 55.0;       // from between these distances (m) off the place
constexpr double HoldFar = 85.0;
constexpr int HoldMax = 4;              // never more alive at once
constexpr double FledBeyond = 1.5;      // clearing: further than this x the radius has fled
constexpr double BodyTime = 6.0;        // a fallen enemy lies so long, then goes
constexpr int Stragglers = 2;           // clearing, STRAGGLE_AFTER s in, so few left: they come
constexpr double StraggleAfter = 25.0;
constexpr double StragglersFlee = 60.0; // ... and a minute in, they have fled
constexpr int Friends = 2;              // friendly bots with the player
constexpr double EnemySkill = 0.6;      // the mercenaries' aim (bots' Skill)

struct Enemy
{
	int Id = 0;
	Vec3 At;
	bool bAlive = false;
};

// What the game mode is to do after a step of the director.
struct Orders
{
	// Enemies to send: how many, around which place, between which distances.
	int Spawn = 0;
	std::string SpawnAt;
	double SpawnNear = 0.0;
	double SpawnFar = 0.0;
	std::vector<int> Remove;      // bots to take away (fled, fallen a while, stragglers gone)
	std::vector<Line> Lines;      // radio lines to show now
	bool bStepDone = false;
	bool bWon = false;
	bool bFailed = false;
	std::vector<std::string> Blasts;  // won: what was planted goes up (the places)
	// Friendly bots to send at the start: how many, where they wait.
	int FriendsToSpawn = 0;
	std::string FriendsAt;
};

class Director
{
public:
	explicit Director(const Mission& InMission) : M(InMission) {}

	const Mission& GetMission() const { return M; }
	// The briefing read: play starts (friends, the first step's enemies).
	Orders Begin();
	// One server tick. `Places` by name; the hero (the player: its feet, alive, holding Use); the
	// mission's enemies as they are now.
	Orders Tick(double Dt, const std::map<std::string, Vec3>& Places, const Vec3& Hero, bool bHeroAlive, bool bUsing,
		const std::vector<Enemy>& Enemies);
	// The game mode sent an enemy (its bot id), and one of them fell.
	void Sent(int Id) { Mine.push_back(Id); }
	void Down(int Id);
	bool IsEnemy(int Id) const;

	// Where a fallen player comes back: the start for the first step, else where the last one led.
	std::string Checkpoint() const;
	// Where the step's enemies head for (the place, or the player once only stragglers are left),
	// and where the HUD's marker points.
	bool StragglersCome(const std::vector<Enemy>& Enemies) const;
	std::string Place() const;

private:
	Orders Enter();
	int AliveMine(const std::vector<Enemy>& Enemies) const;
	double StepElapsed() const { return Elapsed; }
	double Elapsed = 0.0;  // in the step in play
	Mission M;
	std::vector<int> Mine;
	std::map<int, double> Fallen;
	double WaveLeft = 0.0;
};

} // namespace Wow::Story
