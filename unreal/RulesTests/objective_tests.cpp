// Where bots go in the objective modes: the flags their team lacks, the hardpoint (the next one
// just before it moves), spread over the zone.
#include "../Source/WorldOfWarriors/Rules/WowAi.h"
#include "../Source/WorldOfWarriors/Rules/WowMatch.h"
#include "harness.h"

#include <cmath>
#include <set>

using namespace Wow;

TEST(objective_domination)
{
	Domination D;
	Check(D.Flags.size() == 3, "three flags");
	const Vec2 Me = D.Flags[0].Position + Vec2{1.0, 0.0};
	Check((Objective::ForDomination(D, 0, Me) - D.Flags[0].Position).Length() < 1e-9, "none held: the nearest flag");
	D.Flags[0].Owner = 0;
	D.Flags[0].Progress = -1.0;
	const Vec2 Next = Objective::ForDomination(D, 0, Me);
	Check((Next - D.Flags[0].Position).Length() > 1.0, "ours: on to one we lack");
	const double D1 = (D.Flags[1].Position - Me).Length();
	const double D2 = (D.Flags[2].Position - Me).Length();
	Check((Next - D.Flags[D1 < D2 ? 1 : 2].Position).Length() < 1e-9, "the nearer of the two");
	Check((Objective::ForDomination(D, 1, Me) - D.Flags[0].Position).Length() < 1e-9, "the other team goes for ours");
	for (Domination::Flag& F : D.Flags)
	{
		F.Owner = 0;
		F.Progress = -1.0;
	}
	D.Flags[2].Progress = -0.4;  // being taken
	Check((Objective::ForDomination(D, 0, Me) - D.Flags[2].Position).Length() < 1e-9, "all ours: defend the one being taken");
	D.Flags[2].Progress = -1.0;
	for (int Id = 0; Id < 6; ++Id)
	{
		Check((Objective::ForDomination(D, 0, Me, -Id) - D.Flags[static_cast<size_t>(Id % 3)].Position).Length() < 1e-9, "all safe: they are shared out");
	}
	D.Flags[2].Owner = 1;
	D.Flags[2].Progress = 1.0;
	Check((Objective::ForDomination(D, 0, Me, 5) - D.Flags[1].Position).Length() < 1e-9, "one in five stays with ours nearest theirs");
	Check((Objective::ForDomination(D, 0, Me, 6) - D.Flags[2].Position).Length() < 1e-9, "the others go for theirs");
	Check((Objective::ForDomination(D, 1, Me, 5) - D.Flags[2].Position).Length() < 1e-9, "theirs with their only one");
	Domination None;
	None.Flags.clear();
	Check((Objective::ForDomination(None, 0, Me) - Me).Length() < 1e-9, "no flags: stay");
}

TEST(objective_hardpoint)
{
	Hardpoint H;
	Check((Objective::ForHardpoint(H) - H.Position()).Length() < 1e-9, "the zone");
	H.Tick(Hardpoint::RotateTime - Objective::HardpointSoon + 0.1, 0, 0);
	Check((Objective::ForHardpoint(H) - H.NextPosition()).Length() < 1e-9, "its last seconds: the next one");
	H.Tick(Objective::HardpointSoon, 0, 0);
	Check(H.Index == 1 && (Objective::ForHardpoint(H) - H.Position()).Length() < 1e-9, "moved: there");
}

TEST(objective_spots)
{
	const Vec2 C{10.0, -4.0};
	std::set<std::pair<long, long>> Seen;
	double Closest = 1e9;
	for (int Id = 0; Id < 16; ++Id)
	{
		const Vec2 S = Objective::SpotIn(C, 7.0, Id);
		Check((S - C).Length() <= 7.0 * 0.6 + 1e-9, "inside the zone");
		for (int Other = 0; Other < Id; ++Other)
		{
			Closest = std::min(Closest, (S - Objective::SpotIn(C, 7.0, Other)).Length());
		}
		Seen.insert({std::lround(S.X * 100), std::lround(S.Y * 100)});
	}
	Check(Seen.size() == 16 && Closest > 0.6, "sixteen bots, sixteen spots, none on top of another");
	Check((Objective::SpotIn(C, 7.0, 3) - Objective::SpotIn(C, 7.0, 3)).Length() == 0.0, "the same id, the same spot");
	Check(std::isfinite(Objective::SpotIn(C, 7.0, -5).X), "any id");
}

TEST(objective_bots_run_there)
{
	struct Sky : Ai::IAiWorld
	{
		bool Clear(const Vec3&, const Vec3&) const override { return true; }
	} W;
	Ai::Brain Calm(1);
	Ai::Brain Keen(1);
	Keen.bObjective = true;
	const std::vector<Vec3> Far{{0.0, 0.0, -40.0}};
	const Ai::Intent A = Calm.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, Far, W);
	const Ai::Intent B = Keen.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, Far, W);
	Check(A.bMove && !A.bSprint, "a patrol walks");
	Check(B.bMove && B.bSprint, "to an objective far away it runs");
	Ai::Brain Near(1);
	Near.bObjective = true;
	const Ai::Intent C = Near.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, {{0.0, 0.0, -8.0}}, W);
	Check(C.bMove && !C.bSprint, "close by it walks in");
}
