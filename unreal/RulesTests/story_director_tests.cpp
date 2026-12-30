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
bool Near4(const Director& D) { return D.SearchPoints().size() == 4; }
bool Same2(double A, double B) { return std::abs(A - B) < 1e-9; }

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

namespace
{
// Streets every 5 m for 150 m round the landmark.
std::vector<Vec3> Grid()
{
	std::vector<Vec3> Out;
	for (int X = -30; X <= 30; ++X)
	{
		for (int Z = -30; Z <= 30; ++Z)
		{
			Out.push_back({X * 5.0, 0.0, Z * 5.0});
		}
	}
	return Out;
}

double Off(const Vec3& A, const Vec3& B) { return std::hypot(A.X - B.X, A.Z - B.Z); }

Director On(const std::string& Steps)
{
	Mission M;
	std::string Error;
	Check(Parse("id=t\ntitle=t\nmap=riyadh\ntier=5\nally=a\nally=b\n" + Steps + "step=extract\nat=extract\nradius=6\nchase=4\nobjective=o\n", M, Error), "reads (" + Error + ")");
	Director D(M);
	D.SetMap(Places, Grid());
	return D;
}

// The game mode's part: the spawns numbered, the sentries at their posts.
std::vector<Enemy> Take(Director& D, const Orders& O, int& Next)
{
	std::vector<Enemy> Out;
	for (const Vec3& P : O.Spots)
	{
		D.Sent(--Next);
		if (O.bSentries)
		{
			D.Stand(Next, P);
		}
		Out.push_back({Next, P, true});
	}
	return Out;
}
}

TEST(story_director_search)
{
	Director D = On("step=search\nat=landmark\nradius=70\ncount=4\nguards=3\nobjective=o\n");
	int Next = 0;
	const Orders B = D.Begin();
	const std::vector<Enemy> E = Take(D, B, Next);
	Check(E.size() == 3 && !B.bSentries && Near4(D), "three roam it, four points");
	const std::vector<Vec3> P = D.SearchPoints();
	bool bSpread = true;
	for (size_t I = 0; I < P.size(); ++I)
	{
		bSpread = bSpread && Off(P[I], Places.at("landmark")) <= 70.0;
		for (size_t J = I + 1; J < P.size(); ++J)
		{
			bSpread = bSpread && Off(P[I], P[J]) >= SearchApart;
		}
	}
	Check(bSpread, "spread, within the radius");
	D.Tick(1.0, Places, P[3], false, false, E);
	Check(D.GetMission().FoundCount() == 0, "a fallen player collects nothing");
	D.Tick(1.0, Places, P[3], true, false, E);
	D.Tick(1.0, Places, P[3], true, false, E);
	Check(D.GetMission().FoundCount() == 1 && D.GetMission().IsFound(3), "reached: once");
	Orders O;
	for (int I = 0; I < 3; ++I)
	{
		O = D.Tick(1.0, Places, P[static_cast<size_t>(I)], true, false, E);
	}
	Check(O.bStepDone && O.Remove.size() == 3 && D.SearchPoints().empty(), "all found: on, and its mercenaries withdraw");
	Check(Same2(D.Skill(), EnemySkill * 1.1), "a later mission's mercenaries aim better");
}

TEST(story_director_sentries)
{
	Director D = On("step=search\nat=landmark\nradius=60\ncount=3\nguards=3\nunseen=1\nobjective=o\n");
	int Next = 0;
	const Orders B = D.Begin();
	const std::vector<Enemy> E = Take(D, B, Next);
	bool bClear = B.bSentries && E.size() == 3;
	for (const Enemy& S : E)
	{
		bClear = bClear && Off(S.At, Places.at("start")) >= PostApart && D.PostOf(S.Id) != nullptr;
		for (const Vec3& P : D.SearchPoints())
		{
			bClear = bClear && Off(S.At, P) >= 10.0 + SearchReach;
		}
	}
	Check(bClear, "posted clear of the points and of where the player begins");
	const Orders O = D.Tick(1.0, Places, Places.at("start"), true, false, E, true);
	Check(O.bFailed && D.GetMission().FailKey() == "story.lost_spotted", "seen: lost");

	Director G = On("step=goto\nat=landmark\nradius=6\nguards=2\nguard_near=22\nguard_radius=60\nunseen=1\nobjective=o\n");
	const Orders R = G.Begin();
	Check(R.bSentries && R.Spots.size() == 2 && Off(R.Spots[0], Places.at("landmark")) >= 22.0 && Off(R.Spots[0], Places.at("landmark")) <= 48.0,
		"a reach's sentries stand in their ring");
}

TEST(story_director_rescue_escort_chase)
{
	Director D = On("step=rescue\nat=landmark\nradius=6\nally_index=1\ncount=4\nguard_radius=35\nobjective=o\n"
					"step=hold\nat=landmark\nradius=12\nseconds=20\nescort=1|story.m7.escort_lost\nobjective=o\n");
	int Next = 0;
	std::vector<Enemy> E = Take(D, D.Begin(), Next);
	Check(E.size() == 4 && Off(E[0].At, Places.at("landmark")) <= 28.0, "four guards round the captive");
	Check(!D.Tick(1.0, Places, Places.at("landmark"), true, false, E).bStepDone && !D.StragglersCome(E), "guards up: not freed");
	for (int I = 0; I < 35; ++I)
	{
		D.Tick(1.0, Places, Places.at("start"), true, false, E);
	}
	Check(D.StragglersCome(E), "called: they come");
	E[0].bInSight = false;
	Orders O;
	for (int I = 0; I < 31; ++I)
	{
		O = D.Tick(1.0, Places, Places.at("start"), true, false, E);
		if (!O.Remove.empty())
		{
			break;
		}
	}
	Check(O.Remove == std::vector<int>{E[0].Id}, "the one out of sight has fled");
	for (Enemy& G : E)
	{
		G.bAlive = false;
	}
	Check(D.Tick(1.0, Places, Places.at("landmark"), true, false, E).bStepDone, "guards down, at the captive: freed");
	Check(Same2(D.AllyHitShare(1), EscortShare) && Same2(D.AllyHitShare(0), 1.0), "the one to keep alive takes less");
	double Hp = 40.0;
	D.Mend(1.0, Hp);
	for (int I = 0; I < 6; ++I)
	{
		Hp = D.Mend(1.0, Hp);
	}
	Check(Hp > 40.0, "and patches itself up out of the fire");
	// The hold done: the way out, half the chase at once from behind, the rest later.
	for (int I = 0; I < 25 && !O.bStepDone; ++I)
	{
		O = D.Tick(1.0, Places, Places.at("landmark"), true, false, {});
	}
	O = D.Tick(0.1, Places, Places.at("landmark"), true, false, {});
	Check(O.Spawn == 2 && O.Spots.size() == 2 && Off(O.Spots[0], Places.at("landmark")) >= ChaseNear && Off(O.Spots[0], Places.at("extract")) >= ChaseOffCar,
		"two after the player, off the car");
	int Sent = 0;
	for (int I = 0; I < 13; ++I)
	{
		Sent += D.Tick(1.0, Places, Places.at("landmark"), true, false, {}).Spawn;
	}
	Check(Sent == 2, "the other two later");

	Director F = On("step=hold\nat=landmark\nradius=12\nseconds=20\nescort=0|story.m2.escort_lost\nobjective=o\n");
	F.Begin();
	F.FriendDown(1);
	Check(!F.Tick(1.0, Places, Places.at("landmark"), true, false, {}).bFailed, "the other one falling loses nothing");
	F.FriendDown(0);
	Check(F.Tick(1.0, Places, Places.at("landmark"), true, false, {}).bFailed, "the escorted one falling loses it");
}
