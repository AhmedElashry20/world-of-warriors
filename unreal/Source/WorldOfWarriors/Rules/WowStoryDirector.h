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
#include <set>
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
constexpr double TierSkill = 0.02;      // ... sharper by this share each tier of the campaign
constexpr double SearchApart = 14.0;    // m between a search's points, where the streets allow
constexpr double StealthSettles = 3.0;  // a stealth step's first seconds: nobody looks for the player yet
constexpr double HeardNear = 12.0;      // a sentry gone to look this near the player has noticed them
constexpr double PostApart = 30.0;      // no post this near where the player begins a stealth step
constexpr double ChaseNear = 38.0;      // the chase: from this far behind the player ...
constexpr double ChaseFar = 70.0;
constexpr double ChaseOffCar = 32.0;    // ... and this far off the car
constexpr double ChaseAgain = 12.0;     // its second half, this much later
constexpr double GuardsCome = 35.0;     // a rescue's guards, this long in, come for the player
constexpr double GuardsFlee = 65.0;     // ... and those still out of sight then have fled
// The one to keep alive: the share of a mercenary's hit it takes (less on the run to the car), and
// out of the fire this long it patches itself up, this much a second.
constexpr double EscortShare = 0.5;
constexpr double EscortDown = 0.3;
constexpr double EscortBreath = 4.0;
constexpr double EscortMend = 7.0;

struct Enemy
{
	int Id = 0;
	Vec3 At;
	bool bAlive = false;
	bool bInSight = true;  // the player has a clear line to it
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
	// Where to put the Spawn enemies (their feet), one each; bSentries: they are posts to stand at.
	std::vector<Vec3> Spots;
	bool bSentries = false;
	// Friendly bots to send at the start: how many, where they wait.
	int FriendsToSpawn = 0;
	std::string FriendsAt;
};

class Director
{
public:
	explicit Director(const Mission& InMission) : M(InMission) {}

	const Mission& GetMission() const { return M; }
	// The level's places and open street points (where guards, sentries and a search's points go;
	// without streets, rings round the place). Before Begin.
	void SetMap(const std::map<std::string, Vec3>& InPlaces, const std::vector<Vec3>& InStreets);
	// The briefing read: play starts (friends, the first step's enemies).
	Orders Begin();
	// One server tick. `Places` by name; the hero (the player: its feet, alive, holding Use); the
	// mission's enemies as they are now.
	Orders Tick(double Dt, const std::map<std::string, Vec3>& Places, const Vec3& Hero, bool bHeroAlive, bool bUsing,
		const std::vector<Enemy>& Enemies, bool bSpotted = false);
	// A sentry's post (null: it is none).
	void Stand(int Id, const Vec3& Post) { Posts[Id] = Post; }
	const Vec3* PostOf(int Id) const;
	// An ally (index in the mission's allies) fell in the step in play.
	void FriendDown(int Ally) { FriendsDown.insert(Ally); }
	// The share of an enemy's hit that ally takes (1 but for the one to keep alive).
	double AllyHitShare(int Ally) const;
	// The one to keep alive, `Hp` now: what it has after `Dt` of patching itself up.
	double Mend(double Dt, double Hp);
	// The points of the search in play (none otherwise).
	const std::vector<Vec3>& SearchPoints() const { return Points; }
	// The mercenaries' aim in this mission.
	double Skill() const { return EnemySkill * (1.0 + TierSkill * M.Tier); }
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
	Orders Enter(int AliveNow);
	// `N` street spots between `Near` and `Far` m from `At`, spread round it; `AvoidR` m kept from
	// `Avoid`, and the radius of each of `Clear` from its point, while that leaves some.
	std::vector<Vec3> SpotsAround(const Vec3& At, double Near, double Far, int N, const Vec3* Avoid = nullptr, double AvoidR = 0.0,
		const std::vector<std::pair<Vec3, double>>& Clear = {}) const;
	std::vector<Vec3> PickPoints(const Vec3& At, double Radius, int N) const;
	void Post(Orders& Out, const Step& St, const Vec3& At) const;
	std::map<std::string, Vec3> Known;  // the places
	std::vector<Vec3> Streets;
	std::vector<Vec3> Points;
	std::map<int, Vec3> Posts;
	std::set<int> FriendsDown;
	bool bGuards = false;   // mercenaries of this step withdraw when it is done
	int ChaseLeft = 0;
	double ChaseWait = 0.0;
	bool bHeroFell = false;
	double WardHp = 0.0;
	double WardSafe = 0.0;
	int AliveMine(const std::vector<Enemy>& Enemies) const;
	double StepElapsed() const { return Elapsed; }
	double Elapsed = 0.0;  // in the step in play
	Mission M;
	std::vector<int> Mine;
	std::map<int, double> Fallen;
	double WaveLeft = 0.0;
};

} // namespace Wow::Story
