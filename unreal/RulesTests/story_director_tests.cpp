// Running a story mission: the friends and the first enemies at the start, a square to clear filled
// with its count, the fled and the fallen taken away, the stragglers, the hold's waves (capped),
// the checkpoint, and what was planted going up when it is won.
#include "../Source/WorldOfWarriors/Rules/WowStoryDirector.h"
#include "harness.h"

#include <cmath>

using namespace Wow;
using namespace Wow::Story;

namespace
{
Mission Simple()
{
	Mission M;
	std::string Error;
	Parse("id=t\ntitle=t\nmap=riyadh\n"
		  "step=goto\nat=landmark_approach\nradius=8\nobjective=o\nline=who|say|1\n"
		  "step=clear\nat=landmark\nradius=40\ncount=3\nobjective=o\n"
		  "step=hold\nat=landmark\nradius=12\nseconds=60\nobjective=o\n"
		  "step=plant\nat=landmark\nradius=4\nseconds=5\nobjective=o\n"
		  "step=extract\nat=extract\nradius=6\nobjective=o\n",
		M, Error);
	return M;
}

const std::map<std::string, Vec3> Places = {
	{"start", {0.0, 0.0, 130.0}}, {"landmark_approach", {0.0, 0.0, 25.0}}, {"landmark", {0.0, 0.0, 0.0}}, {"extract", {40.0, 0.0, 0.0}}};
}

TEST(story_director_runs_a_mission)
{
	Director D(Simple());
	Check(D.Checkpoint() == "start", "before anything: the start");
	Orders O = D.Begin();
	Check(O.FriendsToSpawn == Friends && O.FriendsAt == "landmark" && O.Spawn == 0, "friends at the gate; reaching sends nobody");
	O = D.Tick(1.5, Places, Places.at("start"), true, false, {});
	Check(O.Lines.size() == 1 && !O.bStepDone, "the radio line at its time");
	O = D.Tick(0.1, Places, Places.at("landmark_approach"), true, false, {});
	Check(O.bStepDone && O.Spawn == 3 && O.SpawnAt == "landmark" && O.SpawnNear == 12.0 && O.SpawnFar == 32.0, "reached: the square filled with three");
	Check(D.Checkpoint() == "landmark_approach", "the checkpoint: where the last step led");
	for (int Id = -1; Id >= -3; --Id)
	{
		D.Sent(Id);
	}
	std::vector<Enemy> E = {{-1, {5.0, 0.0, 5.0}, true}, {-2, {10.0, 0.0, 0.0}, true}, {-3, {100.0, 0.0, 0.0}, true}};
	O = D.Tick(1.0, Places, Places.at("landmark_approach"), true, false, E);
	Check(O.Remove == std::vector<int>{-3} && !D.IsEnemy(-3), "one 100 m off has fled: taken away");
	E.pop_back();
	E[0].bAlive = false;
	D.Down(-1);
	O = D.Tick(1.0, Places, Places.at("landmark"), true, false, E);
	Check(!O.bStepDone, "one still up: not clear");
	Check(D.StragglersCome(E) == false, "not yet: too early for stragglers");
	for (int I = 0; I < 30; ++I)
	{
		O = D.Tick(1.0, Places, Places.at("landmark"), true, false, E);
	}
	Check(D.StragglersCome(E), "half a minute in, one left: it comes for the player");
	Check(!D.IsEnemy(-1), "the fallen one lay its time and went");
	E[1].bAlive = false;
	D.Down(-2);
	O = D.Tick(1.0, Places, Places.at("landmark"), true, false, E);
	Check(O.bStepDone && O.Spawn == 0, "clear: on to holding (the first wave a little later)");
	int Waves = 0;
	int Sent = 0;
	O = Orders();
	for (int I = 0; I < 61 && !O.bStepDone; ++I)
	{
		O = D.Tick(1.0, Places, Places.at("landmark"), true, false, {});
		if (O.Spawn > 0)
		{
			++Waves;
			Sent += O.Spawn;
			Check(O.SpawnNear == HoldNear && O.SpawnFar == HoldFar, "a wave from 55-85 m off");
		}
	}
	Check(O.bStepDone && Waves >= 3 && Sent == Waves * HoldWave, "held a minute through waves of two");
	O = D.Tick(5.5, Places, Places.at("landmark"), true, true, {});
	Check(O.bStepDone, "the charge set");
	O = D.Tick(0.1, Places, Places.at("extract"), true, false, {});
	Check(O.bWon && O.Blasts == std::vector<std::string>{"landmark"}, "won: what was planted goes up");
}

TEST(story_director_hold_cap_and_flee_late)
{
	Director D(Simple());
	D.Begin();
	D.Tick(0.1, Places, Places.at("landmark_approach"), true, false, {});
	// Clearing a minute with two left: they have fled.
	D.Sent(-1);
	D.Sent(-2);
	D.Sent(-3);
	std::vector<Enemy> E = {{-1, {5.0, 0.0, 0.0}, true}, {-2, {6.0, 0.0, 0.0}, true}, {-3, {7.0, 0.0, 0.0}, false}};
	Orders O;
	for (int I = 0; I < 62 && !O.bStepDone; ++I)
	{
		O = D.Tick(1.0, Places, Places.at("landmark"), true, false, E);
	}
	Check(O.bStepDone && !D.IsEnemy(-1) && !D.IsEnemy(-2), "a minute in, the last two have fled: clear");
	// Holding with four alive: no more come.
	for (int Id = -10; Id > -14; --Id)
	{
		D.Sent(Id);
	}
	const std::vector<Enemy> Four = {{-10, {60.0, 0.0, 0.0}, true}, {-11, {60.0, 0.0, 0.0}, true}, {-12, {60.0, 0.0, 0.0}, true}, {-13, {60.0, 0.0, 0.0}, true}};
	int Sent = 0;
	for (int I = 0; I < 40; ++I)
	{
		Sent += D.Tick(1.0, Places, Places.at("landmark"), true, false, Four).Spawn;
	}
	Check(Sent == 0, "four alive: the waves wait");
	Director Dead(Simple());
	Dead.Begin();
	Check(!Dead.Tick(1.0, Places, Places.at("landmark_approach"), false, false, {}).bStepDone, "a dead hero reaches nothing");
}
