// Match rules: the Godot test bed's test_tdm.gd, test_zone.gd, test_domination.gd and
// test_hardpoint.gd, ported (Godot-only parts, the uniforms and the HUD, left out).
#include <cmath>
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
	M.Tick(0.01);
	M.Tick(R.Results + 0.01);
	Check(M.CurrentPhase == TeamMatch::Phase::Warmup && M.Scores[0] == 0 && M.Round == 2, "a new match starts after the results");
	M.Tick(R.Warmup + 0.01);
	M.Tick(R.TimeLimit + 0.01);
	Check(M.CurrentPhase == TeamMatch::Phase::Results && M.Winner == TeamMatch::Draw, "time up with no score is a draw");
}

// Whoever records the results listens to Tick alone: it has to say so, once, however the match ended.
TEST(every_way_a_match_ends_is_told_once)
{
	enum class End { Clock, Kill, Points, Round, LateKill };
	for (const End How : {End::Clock, End::Kill, End::Points, End::Round, End::LateKill})
	{
		TeamMatch M;
		M.ScoreLimitOverride = How == End::Kill ? 1 : 50;
		M.Overtime = 30.0;
		M.Join(1);
		M.BalanceBots(-1);
		const int A = M.TeamFor(1);
		const int Foe = FirstWhere(M, false, A, false);
		while (M.CurrentPhase != TeamMatch::Phase::Playing)
		{
			M.Tick(1.0);
		}
		int Told = 0;
		switch (How)
		{
		case End::Clock:
			M.Scores[0] = 1;
			break;
		case End::Kill:
			M.OnKill(1, Foe);
			break;
		case End::Points:
			M.AddPoints({50, 0});
			break;
		case End::Round:
			M.EndRound(A);
			break;
		case End::LateKill:
			while (!M.IsOvertime())
			{
				M.Tick(1.0);
			}
			M.OnKill(1, Foe);
			break;
		}
		const int Round = M.Round;
		double Shown = 0.0;
		for (int I = 0; I < 100000 && M.Round == Round; ++I)
		{
			Told += M.Tick(0.1) == static_cast<int>(TeamMatch::Phase::Results) ? 1 : 0;
			Shown += M.CurrentPhase == TeamMatch::Phase::Results ? 0.1 : 0.0;
		}
		Check(Told == 1, "the end is told once");
		Check(std::abs(Shown - M.Rules.Results) < 0.25, "the results stay up as long as the rules say");
	}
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

TEST(operation_part_of_the_ground)
{
	const Rect Whole{-500.0, -400.0, 1000.0, 1000.0};
	const Rect Full = Objective::PartOf(Whole, 24, 3);
	Check(Full.W == Whole.W && Full.H == Whole.H && Full.X == Whole.X && Full.Y == Whole.Y, "a full house has all of it");
	double WestMost = 1.0e9, EastMost = -1.0e9;
	for (int Round = 1; Round < 40; ++Round)
	{
		for (const int People : {2, 8, 16, 24, 60})
		{
			const Rect P = Objective::PartOf(Whole, People, Round);
			Check(P.W >= Objective::PartLeast - 1e-9 && P.X >= Whole.X - 1e-9 && P.Y >= Whole.Y - 1e-9 && P.End().X <= Whole.End().X + 1e-9 && P.End().Y <= Whole.End().Y + 1e-9, "inside it, and not too small");
		}
		const Rect Few = Objective::PartOf(Whole, 8, Round);
		Near(Few.W, Objective::PartLeast, "few people: the least", 1e-9);
		WestMost = std::min(WestMost, Few.X);
		EastMost = std::max(EastMost, Few.X);
	}
	Check(EastMost - WestMost > 200.0, "another part of it each round");
	Near(Objective::PartOf(Whole, 16, 1).W, 840.0, "half way between them, half way in size", 1e-9);
	const Rect Old{-180.0, -150.0, 360.0, 700.0};
	const Rect Kept = Objective::PartOf(Old, 4, 5);
	Check(Kept.W == 360.0 && Kept.H == 680.0, "a small ground is not made smaller");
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

TEST(match_last_minute_and_overtime)
{
	MatchRules R;
	R.ScoreLimit = 30;
	R.TimeLimit = 100.0;
	TeamMatch M(R);
	M.bDoubleLast = true;
	M.Overtime = 90.0;
	const int A = M.Join(1);
	M.BalanceBots(-1);
	const int Foe = FirstWhere(M, false, A, false);
	M.Tick(R.Warmup + 0.01);
	M.OnKill(1, Foe);
	Check(M.Scores[static_cast<size_t>(A)] == 1, "a kill is one point before the last minute");
	M.Tick(45.0);
	M.OnKill(1, Foe);
	Check(M.Scores[static_cast<size_t>(A)] == 3, "and two in it");
	for (int I = 0; I < 3; ++I)
	{
		M.OnKill(Foe, 1);
	}
	M.OnKill(1, Foe);
	M.Tick(56.0);
	Check(M.CurrentPhase == TeamMatch::Phase::Results, "not level at the end of the time: over");

	TeamMatch L(R);
	L.Overtime = 90.0;
	L.Join(1);
	L.BalanceBots(-1);
	L.Tick(R.Warmup + 0.01);
	Check(L.Tick(R.TimeLimit + 0.01) == -1 && L.IsOvertime(), "level at the end of the time: overtime");
	Check(L.OnKill(1, FirstWhere(L, false, L.TeamFor(1), false)) && L.Winner == L.TeamFor(1), "the next kill wins it");

	TeamMatch D(R);
	D.Overtime = 90.0;
	D.Tick(R.Warmup + 0.01);
	D.Tick(R.TimeLimit + 0.01);
	Check(D.IsOvertime(), "level again");
	D.Tick(90.1);
	Check(D.CurrentPhase == TeamMatch::Phase::Results && D.Winner == TeamMatch::Draw, "still level at its end: a draw");
}

TEST(match_free_for_all)
{
	MatchRules R;
	R.TeamSize = 1;
	R.ScoreLimit = 2;
	TeamMatch M(R);
	M.SetTeamCount(6);
	const int A = M.Join(1);
	const int B = M.Join(2);
	Check(A != B, "two people are on two sides");
	const auto Bots = M.BalanceBots(-1);
	Check(Bots.Added.size() == 4 && M.TeamOf.size() == 6, "bots make up six");
	Check(M.Enemies(Bots.Added[0], Bots.Added[1]) && M.Enemies(1, Bots.Added[2]), "everybody is everybody's enemy");
	M.Tick(R.Warmup + 0.01);
	M.OnKill(1, 2);
	M.OnKill(Bots.Added[0], 1);
	Check(M.BestOther(A) == 1 && M.BestScore() == 1, "whom one is up against");
	Check(M.OnKill(1, 2) && M.Winner == A, "the first to the limit wins");
	M.Tick(0.01);
	M.Tick(R.Results + 0.01);
	Check(M.Scores.size() == 6 && M.BestScore() == 0, "and the next match starts from nothing for all");
}

TEST(match_places_waits_and_stretch)
{
	MatchRules R;
	R.ScoreLimit = 150;
	TeamMatch M(R);
	M.StretchFrom = 0.66;
	M.Tick(R.Warmup + 0.01);
	Near(M.RespawnWait(0), R.RespawnTime, "level: the rules' wait");
	M.AddPoints({40, 0});
	Near(M.RespawnWait(1), TeamMatch::RespawnBehind, "well behind: sooner back");
	Near(M.RespawnWait(0), TeamMatch::RespawnAhead, "well in front: later");
	Check(!M.InStretch(), "not yet the last stretch");
	M.AddPoints({59, 0});
	Check(M.InStretch(), "from two thirds of the score on it is");
}

TEST(match_extra_bots)
{
	TeamMatch M;
	M.Extra = {0, 1};
	M.BalanceBots(-1);
	Check(M.Count(0) == M.Rules.TeamSize && M.Count(1) == M.Rules.TeamSize + 1, "one more for the Legion");
	M.Extra = {0, 0};
	Check(M.BalanceBots(-20).Removed.size() == 1 && M.Count(1) == M.Rules.TeamSize, "and gone again");
}

TEST(zone_hold_and_pace)
{
	ShrinkingZone Z({-180, -180, 360, 360}, 5);
	Z.bHold = true;
	Z.Tick(60.0);
	Near(Z.Clock, ShrinkingZone::Phases[0].Wait, "nobody down yet: the wait has not begun");
	Z.bHold = false;
	Z.Pace(8, 8);
	Near(Z.Clock, ShrinkingZone::Phases[0].Wait, "all standing: the whole wait");
	Z.Pace(2, 8);
	Near(Z.Clock, ShrinkingZone::Phases[0].Wait * ShrinkingZone::WaitLeast, "most gone: a third of it", 0.01);
	double All = 0.0;
	for (const auto& P : ShrinkingZone::Phases)
	{
		All += P.Wait + P.Close;
	}
	Near(All, 1500.0, "twenty-five minutes in all");
}

TEST(domination_closing_and_the_middle)
{
	Domination D;
	D.Flags[1].Owner = 0;
	int Plain = 0;
	int Heavy = 0;
	Domination E = D;
	for (int I = 0; I < 300; ++I)
	{
		const std::vector<std::array<int, 2>> None(3, {0, 0});
		Plain += D.Tick(0.1, None)[0];
		Heavy += E.Tick(0.1, None, Domination::Middle)[0];
	}
	Check(Plain >= 9 && Plain <= 10 && Heavy >= 19 && Heavy <= 20, "the middle flag pays double in the last stretch");
	Check(D.Closing({5, 0}, {147, 100}, 150)[0] == 2, "with one flag a side stops a point before the end");
	D.Flags[0].Owner = 0;
	Check(D.Closing({5, 0}, {147, 100}, 150)[0] == 5, "with two it may win");
}

TEST(hardpoint_next_place_nearer_the_side_behind)
{
	Hardpoint H({0, 0, 400, 100});
	const Vec2 Here = H.Position();
	const bool bMoved = H.ChooseNext({400, 100});
	Check((H.NextPosition() - Vec2{400, 100}).Length() < 180.0, "the next place is the one nearest the side behind");
	Check(H.Position().X == Here.X && H.Position().Y == Here.Y, "the place of now stays");
	Check(bMoved, "and the order changed");
	H.Clock = Hardpoint::Warn + 1.0;
	Check(!H.IsWarning(), "no warning yet");
	H.Clock = Hardpoint::Warn - 1.0;
	Check(H.IsWarning(), "a warning before it moves");
}

TEST(domination_pairs_choose)
{
	Domination D({0, 0, 300, 100});
	const std::vector<std::array<int, 2>> None(3, {0, 0});
	const int First = Objective::ChooseFlag(D, 0, {0, 50}, None, None, -1, false);
	Check(First == 0, "the first pair goes to the nearest");
	std::vector<std::array<int, 2>> Going = None;
	Going[0][0] = 2;
	Check(Objective::ChooseFlag(D, 0, {80, 50}, Going, None, -1, false) == 1, "the second to the one after");
	D.Flags[0].Owner = 0;
	Check(Objective::ChooseFlag(D, 0, {70, 50}, None, None, 0, false) == 1, "one's own and quiet: on to the next");
	D.Flags[1].Owner = 0;
	Check(Objective::ChooseFlag(D, 0, {70, 50}, None, None, 0, false) == 0, "with enough of them held: he guards it");
	D.Flags[1].Owner = -1;
	std::vector<std::array<int, 2>> Here = None;
	Here[0][1] = 1;
	Check(Objective::ChooseFlag(D, 0, {60, 50}, None, Here, 0, false) == 0, "an enemy at it: back");
	// The same, with the flags twice and three times as far apart.
	for (const double Times : {2.0, 3.0})
	{
		Domination Big = D;
		for (Domination::Flag& F : Big.Flags)
		{
			F.Position = F.Position * Times;
			F.Owner = -1;
		}
		Big.Flags[0].Owner = 0;
		Big.Flags[1].Owner = Big.Flags[2].Owner = 1;
		Check(Objective::ChooseFlag(Big, 0, Big.Flags[0].Position, None, None, 0, false) == 1, "far apart, and one of three held: on to the next all the same");
	}
}
