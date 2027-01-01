// How a bot goes about a fight and a map (Rules/WowTactics.h and the brain's use of it): its hands,
// cover, the push to a place, grenades, treating itself, a team match's rounds.
#include "../Source/WorldOfWarriors/Rules/WowAi.h"
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "harness.h"

#include <cmath>
#include <vector>

using namespace Wow;
using namespace Wow::Ai;

namespace
{
// A yard with boxes in it.
struct Yard : IAiWorld
{
	struct Box
	{
		Vec3 Lo, Hi;
	};
	std::vector<Box> All;

	bool Clear(const Vec3& A, const Vec3& B) const override
	{
		for (const Box& X : All)
		{
			double In = 0.0;
			double Out = 1.0;
			const double From[3] = {A.X, A.Y, A.Z};
			const double Way[3] = {B.X - A.X, B.Y - A.Y, B.Z - A.Z};
			const double Lo[3] = {X.Lo.X, X.Lo.Y, X.Lo.Z};
			const double Hi[3] = {X.Hi.X, X.Hi.Y, X.Hi.Z};
			bool bMiss = false;
			for (int K = 0; K < 3 && !bMiss; ++K)
			{
				if (std::fabs(Way[K]) < 1e-9)
				{
					bMiss = From[K] < Lo[K] || From[K] > Hi[K];
					continue;
				}
				const double T0 = (Lo[K] - From[K]) / Way[K];
				const double T1 = (Hi[K] - From[K]) / Way[K];
				In = std::max(In, std::min(T0, T1));
				Out = std::min(Out, std::max(T0, T1));
				bMiss = In > Out;
			}
			if (!bMiss)
			{
				return false;
			}
		}
		return true;
	}
};

Contact Foe(double X, double Z, int Id = 7)
{
	Contact C;
	C.Id = Id;
	C.Position = {X, 0.0, Z};
	return C;
}


// A body that does what its brain says, near enough: walks, turns, crouches.
struct Puppet
{
	Brain B;
	Vec3 At;
	double Yaw = 0.0;
	Intent I;
	double Fired = 0.0;

	explicit Puppet(uint64_t Seed, const Vec3& Where = {}) : B(Seed), At(Where) {}

	void Step(double Dt, const std::vector<Contact>& Foes, const std::vector<Vec3>& Patrol, const IAiWorld& W)
	{
		const double Eye = I.bProne ? 0.4 : (I.bCrouch ? 1.05 : 1.6);
		I = B.Think(Dt, At, At + Vec3{0.0, Eye, 0.0}, Yaw, B.Body.Health / 100.0, false, Foes, Patrol, W);
		if (I.bMove)
		{
			const Vec3 To{I.MoveTo.X - At.X, 0.0, I.MoveTo.Z - At.Z};
			const double Go = std::min(To.Length(), (I.bSprint ? 6.5 : 4.2) * Dt);
			At = At + To.Normalized() * Go;
			if (I.bAlong && To.Length() > 0.1)
			{
				Yaw = std::atan2(-To.X, -To.Z);
			}
		}
		if (I.bLook)
		{
			Yaw = std::atan2(-(I.LookAt.X - At.X), -(I.LookAt.Z - At.Z)) + I.AimYaw;
		}
		Fired += I.bFire ? Dt : 0.0;
	}
};
}

TEST(tactics_skill_levels)
{
	Check(SkillFor(Level::Easy, 0.0) < SkillFor(Level::Normal, 0.0) && SkillFor(Level::Normal, 0.0) < SkillFor(Level::Hard, 0.0), "a harder level is better");
	Near(SkillFor(Level::Normal, 0.0), 0.55, "the weakest of a normal match");
	Near(SkillFor(Level::Normal, 1.0), 0.95, "its best is no better than a good player");
	Check(SkillFor(Level::Easy, 0.79) < SkillFor(Level::Easy, 0.81), "the few good ones stand out");
	Check(std::isfinite(SkillFor(Level::Hard, NAN)), "nonsense is no skill at all, not a nonsense one");
}

TEST(tactics_hands_close_in_and_wander)
{
	Math::Random Rng(3);
	double First = 0.0;
	double Later = 0.0;
	double Weak = 0.0;
	for (int N = 0; N < 200; ++N)
	{
		Hands Good, Bad;
		Good.Meet(30.0, 1.0, Rng);
		Bad.Meet(30.0, 0.6, Rng);
		First += std::fabs(Good.Yaw());
		for (int K = 0; K < 40; ++K)
		{
			Good.Step(0.05, 30.0, 0.0, 0.0, 1.0, Rng);
			Bad.Step(0.05, 30.0, 0.0, 0.0, 0.6, Rng);
		}
		Later += std::fabs(Good.Yaw());
		Weak += std::fabs(Bad.Yaw());
	}
	Check(First / 200.0 > 0.05, "the first aim is well off");
	Check(Later < First * 0.3, "it closes while he is held in view");
	Check(Later > 0.0, "and is never dead on");
	Check(Weak > Later * 1.5, "a weaker shot takes longer");
	Check(Hands::SwayFor(20.0, 5.0, 0.0, 1.0) > Hands::SwayFor(20.0, 0.0, 0.0, 1.0) * 3.0, "a runner is hard to hold");
}

TEST(tactics_kinds_of_cover)
{
	Yard Y;
	Y.All.push_back({{-1.0, 0.0, -2.2}, {1.0, 1.2, -2.0}});    // a low wall ahead of the first place
	Y.All.push_back({{8.0, 0.0, -2.2}, {10.05, 3.0, -2.0}});   // a high one, its corner just right of the second
	const Vec3 Enemy{0.0, 0.0, -20.0};
	Check(Cover::Of({0.0, 0.0, -1.5}, Enemy, Y) == Cover::Kind::Low, "behind a wall to the chest: low cover");
	Check(Cover::Of({5.0, 0.0, -1.5}, Enemy, Y) == Cover::Kind::None, "beside it: none");
	Check(Cover::Of({9.9, 0.0, -1.5}, {9.9, 0.0, -20.0}, Y) == Cover::Kind::LeanRight, "at a high wall's corner: leaning out to the right");
	Check(Cover::Of({9.0, 0.0, -1.5}, {9.0, 0.0, -20.0}, Y) == Cover::Kind::None, "in the middle of it: hidden, but no use to shoot from");
}

TEST(tactics_fights_from_cover)
{
	Yard Y;
	Y.All.push_back({{-5.0, 0.0, -2.2}, {-1.0, 1.2, -2.0}});
	Puppet P(12);
	P.B.Skill = 1.0;
	const std::vector<Contact> Foes = {Foe(0.0, -25.0)};
	bool bReached = false;
	double Low = 0.0;
	double Up = 0.0;
	double LowFire = 0.0;
	bool bLeft = false;
	double Kept = 0.0;
	for (double T = 0.0; T < 30.0; T += 1.0 / 60.0)
	{
		const double Before = P.Fired;
		P.Step(1.0 / 60.0, Foes, {}, Y);
		bReached = bReached || P.B.InCover();
		if (P.B.InCover())
		{
			(P.I.bCrouch ? Low : Up) += 1.0 / 60.0;
			LowFire += P.I.bCrouch ? P.Fired - Before : 0.0;
			Kept += 1.0 / 60.0;
		}
		else if (bReached)
		{
			bLeft = true;
		}
	}
	Check(bReached, "it goes to the wall that hides it");
	Check(Low > 2.0 && Up > 3.0, "hides and looks over in turn");
	Check(LowFire == 0.0, "without firing into the wall while down");
	Check(P.Fired > 1.0, "but well when up");
	Check(bLeft && Kept < 26.0, "and does not stay there for good: out and at him");
}

TEST(tactics_bounds_from_cover_to_cover)
{
	// Low walls every dozen metres, the enemy sixty off: it works its way up to him by them.
	Yard Y;
	for (int K = 0; K < 5; ++K)
	{
		const double Z = -2.0 - 11.0 * K;
		Y.All.push_back({{-6.0 + 3.0 * (K % 2), 0.0, Z - 0.2}, {-2.0 + 3.0 * (K % 2), 1.2, Z}});
	}
	int Came = 0;
	double Safe = 0.0;
	double Whole = 0.0;
	for (uint64_t Seed = 1; Seed <= 10; ++Seed)
	{
		Puppet P(Seed);
		P.B.Skill = 1.0;
		for (double T = 0.0; T < 40.0; T += 1.0 / 60.0)
		{
			P.Step(1.0 / 60.0, {Foe(0.0, -62.0)}, {}, Y);
			Safe += P.B.InCover() ? 1.0 / 60.0 : 0.0;
			Whole += 1.0 / 60.0;
		}
		Came += Flat(P.At, {0.0, 0.0, -62.0}) < 35.0 ? 1 : 0;
	}
	Check(Came >= 7, "it does not stay sixty metres off");
	Check(Safe > Whole * 0.35, "and is behind something much of the way");
}

TEST(tactics_leaves_a_cover_with_none_after_it)
{
	// One good wall and sixty bare metres to an enemy who stays: not a match-long duel from there.
	Yard Y;
	Y.All.push_back({{-3.0, 0.0, -2.2}, {3.0, 1.2, -2.0}});
	int Came = 0;
	int CameHurt = 0;
	for (uint64_t Seed = 1; Seed <= 10; ++Seed)
	{
		for (const double Health : {100.0, 30.0})
		{
			Puppet P(Seed);
			P.B.Skill = 1.0;
			P.B.Body.Health = Health;
			for (double T = 0.0; T < (Health > 50.0 ? 25.0 : 40.0); T += 1.0 / 60.0)
			{
				P.Step(1.0 / 60.0, {Foe(0.0, -60.0)}, {}, Y);
			}
			(Health > 50.0 ? Came : CameHurt) += Flat(P.At, {0.0, 0.0, -60.0}) < 50.0 ? 1 : 0;
		}
	}
	Check(Came >= 8, "out of it and at him before long");
	Check(CameHurt >= 6, "later when badly hurt, not never");
}

TEST(tactics_open_ground)
{
	const Yard Y;
	Puppet P(5);
	double Moved = 0.0;
	double Far = 0.0;
	for (double T = 0.0; T < 12.0; T += 1.0 / 60.0)
	{
		const Vec3 Was = P.At;
		P.Step(1.0 / 60.0, {Foe(0.0, -20.0)}, {}, Y);
		Moved += Flat(Was, P.At);
		Far = std::max(Far, Flat(P.At, {}));
	}
	Check(Moved > 6.0, "no cover: it does not stand still to be shot");
	Check(Far < 16.0, "nor runs off");
	Check(P.Fired > 1.0, "and fires");
	int Lay = 0;
	for (uint64_t Seed = 1; Seed <= 12; ++Seed)
	{
		Puppet L(Seed);
		for (double T = 0.0; T < 6.0 && !L.I.bProne; T += 1.0 / 60.0)
		{
			L.Step(1.0 / 60.0, {Foe(0.0, -60.0)}, {}, Y);
		}
		Lay += L.I.bProne ? 1 : 0;
	}
	Check(Lay >= 3 && Lay <= 11, "a long shot is now and then taken lying down");
}

TEST(tactics_pushes_to_the_place)
{
	const Yard Y;
	Puppet P(8);
	P.B.bObjective = true;
	P.B.Body.Health = 100.0;
	const std::vector<Vec3> Flag = {{0.0, 0.0, -60.0}};
	double Got = -1.0;
	for (double T = 0.0; T < 30.0 && Got < 0.0; T += 1.0 / 60.0)
	{
		P.Step(1.0 / 60.0, {Foe(25.0, -60.0)}, Flag, Y);
		Got = Flat(P.At, Flag[0]) < P.B.ObjectiveWithin ? T : -1.0;
	}
	Check(Got > 0.0 && Got < 20.0, "with an enemy in sight it still gets to the flag");
	Check(P.Fired > 0.5, "firing on the way");
	// Badly hurt it does not walk into it.
	Puppet H(8);
	H.B.bObjective = true;
	H.B.Body.Health = 25.0;
	for (double T = 0.0; T < 5.0; T += 1.0 / 60.0)
	{
		H.Step(1.0 / 60.0, {Foe(5.0, -25.0)}, Flag, Y);
	}
	Check(Flat(H.At, {}) < 15.0, "hurt it fights where it is");
}

TEST(tactics_runs_from_a_grenade)
{
	const Yard Y;
	Puppet P(4);
	P.Step(0.1, {Foe(0.0, -20.0)}, {}, Y);
	P.B.Dangers = {{1.0, 0.0, -1.0}};
	P.Step(0.1, {Foe(0.0, -20.0)}, {}, Y);
	Check(P.I.bMove && P.I.bSprint && !P.I.bFire, "a grenade at its feet: it runs");
	Check(Flat(P.I.MoveTo, {1.0, 0.0, -1.0}) > 6.0, "away from it");
	P.B.Dangers = {{0.0, 0.0, -12.0}};
	P.Step(0.1, {Foe(0.0, -20.0)}, {}, Y);
	Check(!P.I.bSprint, "one twelve metres off is left alone");
}

TEST(tactics_gets_out_of_a_corner)
{
	// A car's side and a wall: the only ground is a strip, four metres of it, and it leads past the danger.
	class Corner final : public IAiWorld
	{
	public:
		bool Clear(const Vec3&, const Vec3&) const override { return true; }
		bool Stand(const Vec3& Near, double, Vec3& Out) const override
		{
			Out = Near;
			return std::abs(Near.X) < 2.0 && Near.Z > -4.0 && Near.Z < 0.5;
		}
	};
	const Corner C;
	Puppet P(4);
	P.B.Dangers = {{0.0, 0.0, -0.3}};
	P.Step(0.1, {}, {}, C);
	Check(P.I.bMove && P.I.bSprint, "there is one way out, short and past it: it takes that");
	Check(Flat(P.I.MoveTo, {0.0, 0.0, -0.3}) > 1.5, "and is further from it there");
}

TEST(tactics_treats_itself)
{
	Yard Y;
	Brain B(2);
	B.Body.Health = 45.0;
	B.Body.bHasCure = true;
	Intent I = B.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 0.45, false, {}, {}, Y);
	Check(I.bHeal && I.bCrouch && !I.bMove, "hurt, nobody about: a bandage, low");
	Brain F(2);
	F.Body = B.Body;
	I = F.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 0.45, false, {Foe(0.0, -20.0)}, {}, Y);
	Check(!I.bHeal, "not with an enemy in sight");
	F.Body.bHasCure = false;
	F.Body.Health = 100.0;
	I = F.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, {}, Y);
	Check(!I.bHeal, "nor when there is nothing to do it with");
}

TEST(tactics_flash_and_rush)
{
	const Yard Y;
	Brain B(5);
	B.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {Foe(0.0, -12.0)}, {}, Y);
	for (int K = 0; K < 15; ++K)
	{
		B.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, {}, Y);
	}
	Thrower T(1);
	ThrowPlan P;
	for (int K = 0; K < 600 && !P.bThrow; ++K)
	{
		P = T.Decide(0.1, B, {0.0, 1.45, 0.0}, 0, {}, Y, 1);
	}
	Check(P.bThrow && P.Kind == ThrowKind::Flash, "no frag left and he hides near: the stun grenade");
	B.Flashed(1.0);
	Intent I = B.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, {}, Y);
	Check(I.bLook && I.LookAt.Z > 1.0 && !I.bMove, "it turns its back to it");
	for (int K = 0; K < 14; ++K)
	{
		I = B.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, {}, Y);
	}
	Check(I.bMove && I.bSprint && I.MoveTo.Z < -11.0, "then rushes him");
}

TEST(tactics_smoke_when_hurt)
{
	const Yard Y;
	Brain B(5);
	B.Body.Health = 40.0;
	B.Body.bHasCure = true;
	B.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 0.8, false, {Foe(0.0, -30.0)}, {}, Y);
	Thrower T(1);
	const ThrowPlan P = T.Decide(0.1, B, {0.0, 1.45, 0.0}, 2, {}, Y, 1, 1);
	Check(P.bThrow && P.Kind == ThrowKind::Smoke, "badly hurt under fire: a smoke");
	Check(P.At.Z < -10.0 && P.At.Z > -20.0, "between the two");
	Check(!T.Decide(0.1, B, {0.0, 1.45, 0.0}, 0, {}, Y, 0, 1).bThrow, "not another at once");
}

TEST(tactics_rounds_of_a_team_match)
{
	const Yard Y;
	const Vec3 A{0.0, 0.0, 70.0};
	const Vec3 B{0.0, 0.0, -70.0};
	// Two sides of five, each in its lanes: how long until any two are within sight of each other.
	double Met = -1.0;
	std::vector<Puppet> All;
	for (int K = 0; K < 10; ++K)
	{
		const bool bFirst = K < 5;
		All.emplace_back(static_cast<uint64_t>(K + 1), (bFirst ? A : B) + Vec3{(K % 5 - 2) * 2.0, 0.0, 0.0});
		All.back().B.Round.Begin(bFirst ? A : B, bFirst ? B : A, (K % 5 - 2) / 2.0);
	}
	double Widest = 0.0;
	double Ends[2] = {1e9, 1e9};
	for (double T = 0.0; T < 90.0; T += 1.0 / 20.0)
	{
		for (Puppet& P : All)
		{
			P.Step(1.0 / 20.0, {}, {}, Y);
			Widest = std::max(Widest, std::fabs(P.At.X));
		}
		for (int I = 0; I < 5; ++I)
		{
			Ends[0] = std::min(Ends[0], Flat(All[static_cast<size_t>(I)].At, B));
			for (int J = 5; J < 10; ++J)
			{
				Ends[1] = std::min(Ends[1], Flat(All[static_cast<size_t>(J)].At, A));
				if (Met < 0.0 && Flat(All[static_cast<size_t>(I)].At, All[static_cast<size_t>(J)].At) < 30.0)
				{
					Met = T;
				}
			}
		}
	}
	Check(Met > 0.0 && Met < 25.0, "the two sides meet within half a minute");
	Check(Widest > 20.0 && Widest < 50.0, "over the breadth of the ground, not off it");
	Check(Ends[0] < 45.0 && Ends[1] < 45.0, "and each gets to the other's end");
}

TEST(tactics_marches_to_the_guns)
{
	const Yard Y;
	int Came = 0;
	for (uint64_t Seed = 1; Seed <= 20; ++Seed)
	{
		Puppet P(Seed);
		P.B.Round.Begin({}, {0.0, 0.0, -140.0}, 0.0);
		P.Step(0.05, {}, {}, Y);
		P.B.HearShot({110.0, 0.0, -20.0}, P.At);
		Check(P.B.Mode == State::Patrol, "a shot a hundred metres off is no contact");
		for (double T = 0.0; T < 27.0; T += 0.05)
		{
			P.Step(0.05, {}, {}, Y);
			if (Flat(P.At, {110.0, 0.0, -20.0}) < 32.0)
			{
				++Came;
				break;
			}
		}
	}
	Check(Came >= 8 && Came <= 18, "but most go to see");
	Brain Mate(2);
	Mate.Round.Begin({}, {0.0, 0.0, -140.0}, 0.0);
	Mate.HearShot({20.0, 0.0, 0.0}, {}, true);
	Check(Mate.Mode == State::Patrol, "a teammate's own shots are not hunted");
}

TEST(tactics_gives_up_a_way)
{
	// A world with no ground at the place asked for.
	struct NoGround : Yard
	{
		bool Stand(const Vec3& Near, double, Vec3& Out) const override
		{
			Out = Near;
			return Near.Z > -30.0;
		}
	};
	const NoGround W;
	Brain B(3);
	B.HearReport({0.0, 0.0, -40.0}, {});
	Intent I = B.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, {}, W);
	Check(B.Mode == State::Search, "no way to where it was told: it looks about");
	Brain S(3);
	S.HearReport({0.0, 0.0, -28.0}, {});
	I = S.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, {}, W);
	Check(I.bMove, "one it can reach it goes to");
	S.GiveUpWay();
	I = S.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {}, {}, W);
	Check(S.Mode == State::Search && !I.bMove, "stuck on the way: it looks round from where it is");
}

TEST(tactics_a_flash_at_night)
{
	Contact C = Foe(0.0, -60.0);
	Check(SightRangeFor(C, true) < 40.0, "by night a man is not seen at sixty metres");
	C.bFiring = true;
	Near(SightRangeFor(C, true), Senses::SightRange, "but his muzzle's flash is");
}
