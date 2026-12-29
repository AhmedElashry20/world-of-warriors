// Match rules: the Godot test bed's test_tdm.gd, test_zone.gd, test_domination.gd and
// test_hardpoint.gd, ported (Godot-only parts, the uniforms and the HUD, left out).
#include "../Source/WorldOfWarriors/Rules/WowMatch.h"
#include "harness.h"

using namespace Wow;

namespace
{
int FirstWhere(const TeamMatch& M, bool bSameTeamAs, int Team, bool bBotsOnly)
{
	for (const auto& [Id, T] : M.TeamOf)
	{
		if ((T == Team) == bSameTeamAs && (!bBotsOnly || Id < 0))
		{
			return Id;
		}
	}
	return 0;
}
}

TEST(teams_fill_with_bots)
{
	TeamMatch M;
	const int A = M.Join(11);
	const int B = M.Join(22);
	Check(A != B, "two players go to different teams");
	auto Change = M.BalanceBots(-1);
	Check(Change.Added.size() == 6, "six bots make it 4 v 4");
	Check(M.Count(0) == 4 && M.Count(1) == 4, "four a side");
	M.Join(33);
	Change = M.BalanceBots(-100);
	Check(Change.Removed.size() == 1, "a third player takes a bot's place");
	Check(M.Count(0) == 4 && M.Count(1) == 4, "still 4 v 4");
	M.Leave(11);
	Change = M.BalanceBots(-200);
	Check(M.Count(0) == 4 && M.Count(1) == 4 && Change.Added.size() == 1, "a bot fills the place of a player who left");
}

TEST(scoring_and_friendly_fire)
{
	TeamMatch M;
	const int A = M.Join(1);
	M.BalanceBots(-1);
	const int Mate = FirstWhere(M, true, A, true);
	const int Foe = FirstWhere(M, false, A, false);
	Check(!M.CanDamage(1, Foe), "nobody can be hurt during warm-up");
	M.Tick(M.Rules.Warmup + 0.01);
	Check(M.CurrentPhase == TeamMatch::Phase::Playing, "play starts after the warm-up");
	Check(M.CanDamage(1, Foe) && !M.CanDamage(1, Mate), "enemies can be hurt, teammates cannot");
	M.OnKill(1, Foe);
	Check(M.Scores[static_cast<size_t>(A)] == 1, "a kill scores for the killer's team");
	Check(M.PlayerStats[1].Kills == 1 && M.PlayerStats[Foe].Deaths == 1, "kills and deaths count");
	M.OnKill(Foe, Foe);
	Check(M.Scores[static_cast<size_t>(1 - A)] == 0, "dying by your own hand scores nothing");
	Check(M.PlayerStats[1].Score == TeamMatch::KillPoints, "a kill adds to the killer's own score");
	M.OnKill(1, Foe, true);
	Check(M.PlayerStats[1].Score == TeamMatch::KillPoints * 2 + TeamMatch::HeadBonus, "a headshot kill adds the bonus");
	M.OnKill(1, Mate);
	Check(M.PlayerStats[1].Score == TeamMatch::KillPoints * 2 + TeamMatch::HeadBonus, "killing a teammate adds nothing");
	M.AddScore(1, TeamMatch::TagPoints);
	Check(M.PlayerStats[1].Score == TeamMatch::KillPoints * 2 + TeamMatch::HeadBonus + TeamMatch::TagPoints, "a mode's points add to the score");
}

TEST(match_ends_and_restarts)
{
	MatchRules R;
	R.ScoreLimit = 3;
	TeamMatch M(R);
	const int A = M.Join(1);
	M.BalanceBots(-1);
	const int Foe = FirstWhere(M, false, A, false);
	M.Tick(R.Warmup + 0.01);
	bool bEnded = false;
	for (int I = 0; I < 3; ++I)
	{
		bEnded = M.OnKill(1, Foe);
	}
	Check(bEnded && M.CurrentPhase == TeamMatch::Phase::Results && M.Winner == A, "the score limit ends the match with a winner");
	Check(!M.OnKill(1, Foe) && M.Scores[static_cast<size_t>(A)] == 3, "no scoring on the results screen");
	M.Tick(R.Results + 0.01);
	Check(M.CurrentPhase == TeamMatch::Phase::Warmup && M.Scores[0] == 0 && M.Round == 2, "a new match starts after the results");
	M.Tick(R.Warmup + 0.01);
	M.Tick(R.TimeLimit + 0.01);
	Check(M.CurrentPhase == TeamMatch::Phase::Results && M.Winner == TeamMatch::Draw, "time up with no score is a draw");
}

TEST(match_xp)
{
	Check(TeamMatch::MatchXp(450, 0, 0) == 45 + TeamMatch::WinXp, "a win: score / 10 and the win bonus");
	Check(TeamMatch::MatchXp(450, 1, 0) == 45 + TeamMatch::LossXp, "a loss: the smaller bonus");
	Check(TeamMatch::MatchXp(0, TeamMatch::Draw, 1) == TeamMatch::DrawXp, "a draw with no score");
	Check(TeamMatch::MatchXp(-50, 1, 1) == TeamMatch::WinXp, "never less than the bonus");
}

TEST(zone_starts_round_the_whole_area)
{
	const Rect Area{-180, -180, 360, 360};
	const ShrinkingZone Z(Area, 7);
	for (const Vec2 C : {Vec2{Area.X, Area.Y}, Area.End(), Vec2{Area.X, Area.Y + Area.H}, Vec2{Area.X + Area.W, Area.Y}})
	{
		Check(Z.Contains(C), "a corner is inside the first circle");
	}
	Check(Z.CurrentState == ShrinkingZone::State::Waiting, "it waits first");
}

TEST(zone_next_circles_nest)
{
	const Rect Area{100, -300, 360, 360};
	ShrinkingZone Z(Area, 3);
	int Phases = 0;
	while (Z.CurrentState != ShrinkingZone::State::Done && Phases < 10)
	{
		Check((Z.NextCentre - Z.Centre).Length() + Z.NextRadius <= Z.Radius + 0.01, "the next circle lies inside this one");
		Check(Area.Has(Z.NextCentre, 0.5), "its centre is inside the area");
		const int Was = Z.PhaseIndex;
		while (Z.PhaseIndex == Was && Z.CurrentState != ShrinkingZone::State::Done)
		{
			Z.Tick(0.5);
		}
		++Phases;
	}
	Check(Z.CurrentState == ShrinkingZone::State::Done, "after the last phase it is over");
	Near(Z.Radius, 0.0, "it ends at nothing");
}

TEST(zone_closes_smoothly_and_hurts_outside)
{
	ShrinkingZone Z({-180, -180, 360, 360}, 11);
	const double R0 = Z.Radius;
	Z.Tick(ShrinkingZone::Phases[0].Wait + 0.01);
	Check(Z.CurrentState == ShrinkingZone::State::Shrinking, "after the wait it closes");
	Z.Tick(ShrinkingZone::Phases[0].Close * 0.5);
	Near(Z.Radius, Math::Lerp(R0, Z.NextRadius, 0.5), "half way through the close, half way in radius", 0.5);
	Check(!Z.Contains(Z.Centre + Vec2{Z.Radius + 5.0, 0}) && Z.Contains(Z.Centre), "outside is outside, the middle is safe");
	Check(Z.DamagePerSecond() > 0.0, "outside hurts");
	Check(ShrinkingZone::Phases.back().DamagePerSecond > Z.DamagePerSecond(), "later phases hurt more");
}

TEST(zone_same_seed_same_circles)
{
	ShrinkingZone A({0, 0, 300, 300}, 42);
	ShrinkingZone B({0, 0, 300, 300}, 42);
	ShrinkingZone C({0, 0, 300, 300}, 43);
	for (int I = 0; I < 300; ++I)
	{
		A.Tick(0.25);
		B.Tick(0.25);
		C.Tick(0.25);
	}
	Check(A.Centre.X == B.Centre.X && A.Centre.Y == B.Centre.Y && A.Radius == B.Radius && A.NextCentre.X == B.NextCentre.X,
		"the same seed gives the same circles");
	Check(A.NextCentre.X != C.NextCentre.X || A.NextCentre.Y != C.NextCentre.Y, "another seed, other circles");
}

TEST(domination_flags_across_the_area)
{
	const Domination D({0, 0, 300, 100});
	Check(D.Flags.size() == 3, "three flags");
	Check(D.Flags[0].Position.X < D.Flags[1].Position.X && D.Flags[1].Position.X < D.Flags[2].Position.X && D.Flags[1].Position.Y == 50.0,
		"A, B, C along the long side");
}

TEST(domination_flags_on_the_line_between_the_sides)
{
	const auto L = Domination::Line({10, 20}, {10, -100}, {10, 140});
	Near(L[0].X, 10.0, "the first flag, across");
	Near(L[0].Y, 20.0 - Domination::Gap, "the first flag, along");
	Near(L[1].Y, 20.0, "the middle flag at the landmark");
	Near(L[2].Y, 20.0 + Domination::Gap, "the last flag, along");
	// Both sides from one place: along X, not a division by nothing.
	const auto Same = Domination::Line({0, 0}, {5, 5}, {5, 5}, 30.0);
	Near(Same[0].X, -30.0, "one place: along X");
	Near(Same[2].X, 30.0, "one place: along X, the other way");
}

TEST(domination_capture_contest_and_points)
{
	Domination D;
	const int CaptureTicks = static_cast<int>(Domination::CaptureTime * 10.0) + 1;
	for (int I = 0; I < CaptureTicks; ++I)
	{
		D.Tick(0.1, {{1, 0}, {0, 0}, {0, 0}});
	}
	Check(D.Flags[0].Owner == 0, "one player alone takes a neutral flag in CAPTURE_TIME");
	Domination D2;
	for (int I = 0; I < static_cast<int>(Domination::CaptureTime * 5.0) + 1; ++I)
	{
		D2.Tick(0.1, {{2, 0}, {0, 0}, {0, 0}});
	}
	Check(D2.Flags[0].Owner == 0, "two take it in half the time");
	const double Before = D.Flags[1].Progress;
	for (int I = 0; I < 50; ++I)
	{
		D.Tick(0.1, {{0, 0}, {1, 1}, {0, 0}});
	}
	Near(D.Flags[1].Progress, Before, "a contested flag does not move");
	int Points = 0;
	for (int I = 0; I < 300; ++I)
	{
		Points += D.Tick(0.1, {{0, 0}, {0, 0}, {0, 0}})[0];
	}
	Check(Points == 10, "one flag held for 30 s earns 10 points (" + std::to_string(Points) + ")");
}

TEST(domination_taking_an_enemy_flag)
{
	Domination D;
	for (int I = 0; I < 100; ++I)
	{
		D.Tick(0.1, {{0, 0}, {0, 0}, {0, 1}});
	}
	Check(D.Flags[2].Owner == 1, "team 1 holds C");
	for (int I = 0; I < static_cast<int>(Domination::CaptureTime * 10.0 * 1.2); ++I)
	{
		D.Tick(0.1, {{0, 0}, {0, 0}, {1, 0}});
	}
	Check(D.Flags[2].Owner == -1, "pulled past the middle by team 0, C is nobody's");
}

TEST(hardpoint_places_over_the_area)
{
	const Rect Area{0, 0, 300, 100};
	const Hardpoint H(Area);
	Check(H.Places.size() == 4, "four places");
	Check(H.Position().X == 150.0 && H.Position().Y == 50.0, "the first is the middle");
	bool bInside = true;
	for (const Vec2 P : H.Places)
	{
		bInside = bInside && Area.Has(P);
	}
	Check(bInside && std::fabs(H.Places[1].X - H.Places[2].X) > 100.0, "all inside, spread along the long side");
}

TEST(hardpoint_hold_contest_and_move)
{
	Hardpoint H;
	std::array<int, 2> Points{0, 0};
	for (int I = 0; I < 101; ++I)
	{
		const auto E = H.Tick(0.1, 1, 0);
		Points[0] += E[0];
		Points[1] += E[1];
	}
	Check(Points[0] == 10, "one team alone for 10 s earns 10 points");
	Check(H.Holder == 0, "and holds it");
	std::array<int, 2> E2{0, 0};
	for (int I = 0; I < 50; ++I)
	{
		const auto E = H.Tick(0.1, 2, 1);
		E2[0] += E[0];
		E2[1] += E[1];
	}
	Check(E2[0] == 0 && E2[1] == 0 && H.Holder == Hardpoint::Contested, "contested: nobody earns");
	H.Tick(0.1, 0, 0);
	Check(H.Holder == Hardpoint::Nobody, "empty: nobody holds it");
	const Vec2 First = H.Position();
	const Vec2 Next = H.NextPosition();
	int Ticks = 0;
	while (H.Position().X == First.X && H.Position().Y == First.Y && Ticks < 1000)
	{
		H.Tick(0.1, 0, 0);
		++Ticks;
	}
	Check(H.Position().X == Next.X && H.Position().Y == Next.Y, "when its time is up it moves to the next place");
	Check(std::fabs(Ticks * 0.1 + 15.2 - Hardpoint::RotateTime) < 0.15, "after ROTATE_TIME in all");
	Check(H.Clock > Hardpoint::RotateTime - 0.15, "with a fresh clock");
}
