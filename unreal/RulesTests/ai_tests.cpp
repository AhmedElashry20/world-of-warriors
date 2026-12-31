// Enemy AI rules (PROJECT_NOTES.md section 4): senses, the state machine, retreat by morale.
#include "../Source/WorldOfWarriors/Rules/WowAi.h"
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Ai;

namespace
{
struct Open : IAiWorld
{
	bool Clear(const Vec3&, const Vec3&) const override { return true; }
};
struct Wall : IAiWorld
{
	bool Clear(const Vec3&, const Vec3&) const override { return false; }
};

Contact At(double X, double Z, int Id = 1)
{
	Contact C;
	C.Id = Id;
	C.Position = {X, 0.0, Z};
	return C;
}

const Vec3 Eye{0.0, 1.6, 0.0};
const Vec3 Me{0.0, 0.0, 0.0};
}

TEST(ai_sight_ranges)
{
	Contact C = At(0, -50);
	Near(SightRangeFor(C, false), 75.0, "a standing average player is seen at 75 m by day");
	Near(SightRangeFor(C, true), 75.0 * 0.45, "less at night");
	C.Stance = 1;
	Near(SightRangeFor(C, false), 75.0 * 0.7, "less against a crouched player");
	C.Stance = 2;
	Near(SightRangeFor(C, false), 75.0 * 0.45, "less still against a prone one");
	C.Stance = 0;
	C.Tactical = 15.0;
	Near(SightRangeFor(C, false), 75.0 * 0.7, "a tactically aware player is harder to spot");
	C.Tactical = 50.0;
	Near(SightRangeFor(C, false), 75.0 * Senses::TacticalFloor, "but never invisible");
	C.bSpawnProtected = true;
	Check(SightRangeFor(C, false) == 0.0, "a player just back is left alone");
}

TEST(ai_sees_only_in_cone_and_line)
{
	const Open O;
	const Wall W;
	Check(CanSee(Eye, 0.0, At(0, -50), false, false, O), "ahead at 50 m: seen");
	Check(!CanSee(Eye, 0.0, At(0, 50), false, false, O), "behind at 50 m: not seen");
	Check(CanSee(Eye, 0.0, At(0, 5), false, false, O), "behind but within 7 m: noticed");
	Check(!CanSee(Eye, 0.0, At(0, -50), false, false, W), "a wall between: not seen");
	Check(!CanSee(Eye, 0.0, At(0, -50), true, false, O), "50 m at night: too far");
	Check(CanSee(Eye, 0.0, At(0, -30), true, false, O), "30 m at night: seen");
	Check(!CanSee(Eye, 0.0, At(60, -20), false, false, O), "far off to the side: outside the cone");
	Check(CanSee(Eye, 0.0, At(30, 10), false, true, O), "already fighting: kept in view out of the cone at close range");
}

TEST(ai_footsteps)
{
	Contact C = At(0, 10);
	C.Speed = 5.0;
	C.bSprinting = true;
	Near(StepsHeardWithin(C), 15.0, "sprinting is heard at 15 m");
	C.bSprinting = false;
	C.Stance = 1;
	Near(StepsHeardWithin(C), 2.0, "creeping only at 2 m");
	C.Speed = 0.0;
	Check(StepsHeardWithin(C) == 0.0, "standing still makes no sound");
}

TEST(ai_patrol_to_combat_to_search_to_patrol)
{
	const Open O;
	Brain B(5);
	const std::vector<Vec3> Patrol = {{0, 0, -20}, {20, 0, -20}};
	Intent I = B.Think(0.1, Me, Eye, 0.0, 1.0, false, {}, Patrol, O);
	Check(I.Mode == State::Patrol && I.bMove, "alone: it walks its patrol");
	// A player appears ahead.
	I = B.Think(0.1, Me, Eye, 0.0, 1.0, false, {At(0, -40, 7)}, Patrol, O);
	Check(I.Mode == State::Combat && I.Target == 7, "a player in sight: combat");
	Check(!I.bFire, "it does not fire before its reaction time");
	bool bFired = false;
	for (int K = 0; K < 20; ++K)
	{
		I = B.Think(0.1, Me, Eye, 0.0, 1.0, false, {At(0, -40, 7)}, Patrol, O);
		bFired = bFired || I.bFire;
	}
	Check(bFired && B.SeenFor() >= Brain::Reaction, "after the reaction time it fires");
	// The player ducks out of sight.
	const Wall W;
	for (int K = 0; K < 25; ++K)
	{
		I = B.Think(0.1, Me, Eye, 0.0, 1.0, false, {At(0, -40, 7)}, Patrol, W);
	}
	Check(I.Mode == State::Combat, "unseen for 2.5 s it is still fighting");
	for (int K = 0; K < 10; ++K)
	{
		I = B.Think(0.1, Me, Eye, 0.0, 1.0, false, {At(0, -40, 7)}, Patrol, W);
	}
	Check(I.Mode == State::Search, "unseen past 3 s it searches");
	Check(I.bMove && (I.MoveTo - Vec3{0, 0, -40}).Length() < 8.5, "round where the player was last seen");
	// (Twelve seconds of it once it is there, and it has forty metres to go.)
	for (int K = 0; K < 210; ++K)
	{
		I = B.Think(0.1, Me, Eye, 0.0, 1.0, false, {}, Patrol, W);
	}
	Check(I.Mode == State::Patrol, "found nobody: back to patrol");
}

TEST(ai_hears_and_investigates)
{
	const Wall W;
	Brain B(9);
	B.HearShot({0, 0, -60}, Me);
	Check(B.Mode == State::Patrol, "a shot 60 m away is out of hearing");
	B.HearShot({30, 0, 0}, Me);
	Check(B.Mode == State::Investigate, "a shot 30 m away: it goes to look");
	const Intent I = B.Think(0.1, Me, Eye, 0.0, 1.0, false, {}, {}, W);
	Check(I.bMove && I.MoveTo.X == 30.0 && I.bSprint, "running towards where it came from");
	Brain Quiet(3);
	Contact Sneak = At(0, 3);
	Sneak.Speed = 1.0;
	Sneak.Stance = 1;
	Quiet.Think(0.1, Me, Eye, 0.0, 1.0, false, {Sneak}, {}, W);
	Check(Quiet.Mode == State::Patrol, "a crouched player 3 m behind a wall is not heard");
	Contact Runner = At(0, 10);
	Runner.Speed = 5.6;
	Runner.bSprinting = true;
	Quiet.Think(0.1, Me, Eye, 0.0, 1.0, false, {Runner}, {}, W);
	Check(Quiet.Mode == State::Investigate, "a sprinting one 10 m off is");
}

TEST(ai_teammate_reports)
{
	Brain B(1);
	Check(!B.HearReport({0, 0, -100}, Me), "a report 100 m away is not acted on");
	Check(B.HearReport({0, 0, -40}, Me) && B.Mode == State::Investigate, "one 40 m away is");
	Check(B.LastKnown.Z == -40.0, "it goes where it was told");
}

TEST(ai_no_knowledge_without_senses)
{
	// A player standing in plain view of nobody: behind a wall, out of earshot, no report.
	const Wall W;
	Brain B(2);
	for (int K = 0; K < 100; ++K)
	{
		B.Think(0.1, Me, Eye, 0.0, 1.0, false, {At(0, -20, 4)}, {}, W);
	}
	Check(B.Mode == State::Patrol && B.Target == 0, "it never learns of the player");
}

TEST(ai_retreats_by_morale_and_rallies)
{
	const Open O;
	Brain B(4);
	B.Think(0.1, Me, Eye, 0.0, 1.0, false, {At(0, -20, 7)}, {}, O);
	Check(B.Mode == State::Combat, "fighting");
	B.TakeDamage(45.0, 100.0, {0, 0, -20});
	B.FriendDown({3, 0, 0}, Me);
	Intent I = B.Think(0.1, Me, Eye, 0.0, 0.55, false, {At(0, -20, 7)}, {}, O);
	Check(I.Mode == State::Combat, "hurt and shaken but over half health: it fights on");
	B.TakeDamage(20.0, 100.0, {0, 0, -20});
	I = B.Think(0.1, Me, Eye, 0.0, 0.35, false, {At(0, -20, 7)}, {}, O);
	Check(I.Mode == State::Retreat, "low morale and badly hurt: it falls back");
	Check(I.bMove && I.bSprint && I.MoveTo.Z > 20.0, "away from the enemy, running");
	Check(!I.bFire, "not shooting at someone 20 m off while running");
	for (int K = 0; K < 130; ++K)
	{
		I = B.Think(0.1, Me, Eye, 0.0, 0.35, false, {}, {}, O);
	}
	Check(I.Mode == State::Search || I.Mode == State::Patrol, "after a while it comes back to look for the player");
	Check(B.Morale > 0.0, "morale recovers with time");
}

TEST(ai_easier_enemies_react_slower)
{
	const Open O;
	auto FirstShot = [&O](double Skill) {
		Brain B(11);
		B.Skill = Skill;
		for (int K = 0; K < 100; ++K)
		{
			if (B.Think(0.05, Me, Eye, 0.0, 1.0, false, {At(0, -40, 7)}, {}, O).bFire)
			{
				return K * 0.05;
			}
		}
		return 99.0;
	};
	Check(FirstShot(0.5) > FirstShot(1.0) + 0.5, "a skill of 0.5 takes twice as long to open fire");
}

TEST(ai_blinded_by_a_stun_grenade)
{
	const Open O;
	Brain B(6);
	for (int K = 0; K < 20; ++K)
	{
		B.Think(0.1, Me, Eye, 0.0, 1.0, false, {At(0, -30, 7)}, {}, O);
	}
	Check(B.Mode == State::Combat, "fighting");
	B.Blind(Throwables::FlashMax);
	bool bFired = false;
	for (int K = 0; K < 40; ++K)
	{
		bFired = bFired || B.Think(0.1, Me, Eye, 0.0, 1.0, false, {At(0, -30, 7)}, {}, O).bFire;
	}
	Check(!bFired && B.Mode == State::Search, "blinded: it stops firing and loses the player");
	for (int K = 0; K < 10; ++K)
	{
		B.Think(0.1, Me, Eye, 0.0, 1.0, false, {At(0, -30, 7)}, {}, O);
	}
	Check(!B.IsBlind() && B.Mode == State::Combat, "its sight back, it sees the player again");
}

TEST(ai_skill_by_level)
{
	using Ai::Level;
	Near(Ai::SkillFor(Level::Easy, 0.0), 0.5, "the weakest of the easy", 1e-9);
	Near(Ai::SkillFor(Level::Hard, 1.0), 1.15, "the best of the hard", 1e-9);
	for (int I = 0; I <= 20; ++I)
	{
		const double Roll = I / 20.0;
		Check(Ai::SkillFor(Level::Easy, Roll) < Ai::SkillFor(Level::Hard, Roll), "hard is harder, whoever comes up");
	}
	Check(Ai::SkillFor(Level::Normal, 0.69) < Ai::SkillFor(Level::Normal, 0.71), "the good ones are better than the rest");
}

TEST(ai_a_sentry_makes_out_little_by_little)
{
	const Open O;
	const Wall W;
	// Seconds until a sentry at the origin facing -Z has him.
	const auto Until = [](Contact C, const IAiWorld& World, bool bNight, double Yaw = 0.0) {
		Notice N;
		double T = 0.0;
		for (; T < 30.0 && !N.IsFull(); T += 0.05)
		{
			N.Tick(0.05, Eye, Yaw, C, bNight, World);
		}
		return N.IsFull() ? T : -1.0;
	};
	Contact Walks = At(0, -40);
	Walks.Speed = 3.0;
	Contact Runs = Walks, Still = Walks, Low = Walks, Close = At(0, -5);
	Runs.bSprinting = true;
	Runs.Speed = 6.0;
	Still.Speed = 0.0;
	Low.Stance = 1;
	Close.Speed = 3.0;
	Check(Until(Close, O, false) < 0.8, "at arm's length: at once");
	Check(Until(Walks, O, false) > 2.0 && Until(Walks, O, false) < 4.0, "walking at 40 m: a few seconds");
	Check(Until(Runs, O, false) < Until(Walks, O, false) && Until(Still, O, false) > Until(Walks, O, false), "running shows, standing still hides");
	Check(Until(Low, O, false) > Until(Walks, O, false), "keeping low takes longer");
	Check(Until(Walks, O, true) < 0.0, "at night he is too far");
	Check(Until(Walks, W, false) < 0.0, "behind a wall never");
	Check(Until(Walks, O, false, Math::Pi) < 0.0, "behind its back never");

	// Footsteps behind its back turn its head, no more; gone, it forgets.
	Contact Steps = At(0, 12);
	Steps.bSprinting = true;
	Steps.Speed = 6.0;
	Notice N;
	for (int K = 0; K < 200; ++K)
	{
		N.Tick(0.05, Eye, 0.0, Steps, false, O);
	}
	Near(N.Share(), Notice::EarMost, "heard, not seen");
	Check(N.IsWary() && !N.IsFull() && N.Where().Z == 12.0, "it knows where from");
	Brain B(5);
	const std::vector<Vec3> Post{Me};
	B.bObjective = true;
	B.bWary = true;
	B.WaryAt = N.Where();
	Intent I;
	for (int K = 0; K < 20; ++K)
	{
		I = B.Think(0.05, Me, Eye, 0.0, 1.0, false, {}, Post, O);
	}
	Check(I.Mode == State::Patrol && I.bLook && !I.bMove && I.LookAt.Z > 10.0, "it looks there from its post");
	for (int K = 0; K < 130; ++K)
	{
		N.Tick(0.05, Eye, 0.0, At(0, 100), false, O);
	}
	Check(N.Share() == 0.0, "nothing more: forgotten");
}

TEST(ai_a_guard_watches_from_side_to_side)
{
	const Open O;
	// What it guards lies behind it, to the south (+Z): it looks north.
	Brain B(9);
	B.bObjective = true;
	B.bGuard = true;
	B.GuardAt = {0.0, 0.0, 15.0};
	const std::vector<Vec3> Post{Me};
	const auto OffNorth = [](const Intent& I) { return std::atan2(I.LookAt.X - Eye.X, -(I.LookAt.Z - Eye.Z)); };
	double Least = 9.0, Most = -9.0, Jump = 0.0, Before = 0.0;
	bool bStands = true;
	for (int K = 0; K < 600; ++K)
	{
		const Intent I = B.Think(0.05, Me, Eye, 0.0, 1.0, false, {}, Post, O);
		const double Off = OffNorth(I);
		Jump = K ? std::max(Jump, std::abs(Off - Before)) : 0.0;
		Before = Off;
		Least = std::min(Least, Off);
		Most = std::max(Most, Off);
		bStands = bStands && I.bLook && !I.bMove && !I.bCrouch;
	}
	Check(bStands, "on its feet, at its post");
	Near(Least, -Brain::WatchHalf, "as far to the one side", 1e-6);
	Near(Most, Brain::WatchHalf, "as to the other", 1e-6);
	Check(Jump < 0.06, "slowly: nobody is caught by a sudden look");
	Check(Brain::WatchHalf + Senses::SightCone < 2.3, "and never behind it");
	Near(Brain::WatchOff(0.0), Brain::WatchOff(2.0 * (Brain::WatchTurn + Brain::WatchRest)), "the same round over and over", 1e-9);

	// Something caught its eye behind it: there it looks, and then on with its round.
	B.bWary = true;
	B.WaryAt = {0.0, 0.0, 10.0};
	Intent I = B.Think(0.05, Me, Eye, 0.0, 1.0, false, {}, Post, O);
	Check(I.LookAt.Z > 5.0, "it looks to where it heard him");
	B.bWary = false;
	for (int K = 0; K < 40; ++K)
	{
		I = B.Think(0.05, Me, Eye, 0.0, 1.0, false, {}, Post, O);
	}
	Check(I.LookAt.Z < 0.0, "nobody there: back to its round");
}
