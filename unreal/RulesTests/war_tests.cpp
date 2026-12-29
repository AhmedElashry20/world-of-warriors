// The war of armies (Rules/WowWar.h) and the training round (Rules/WowDrill.h).
#include "../Source/WorldOfWarriors/Rules/WowDrill.h"
#include "../Source/WorldOfWarriors/Rules/WowWar.h"
#include "harness.h"

using namespace Wow;

TEST(war_chapters)
{
	Check(War::Limit(1) == 100 && War::Limit(3) == 150 && War::Limit(5) == 200 && War::Limit(9) == 200, "each chapter's score to win");
	Check(War::Extra(1, false)[0] == 0 && War::Extra(1, true)[0] == 1, "help for our side near the end of the first");
	Check(War::Extra(2, false)[1] == 1 && War::Extra(4, false)[1] == 1, "more of the Legion");
	Near(War::LegionWait(3, 100.0, War::Shield), War::CutWait, "supplies cut");
	Near(War::LegionWait(3, 100.0, War::Legion), War::FedWait, "supplies coming in");
	Check(War::LegionWait(3, 100.0, War::Front::Nobody) < 0.0 && War::LegionWait(1, 100.0, War::Shield) < 0.0, "else as in any match");
	Near(War::LegionWait(2, 100.0, War::Shield, true), War::RoofWait, "a marksman on a roof");
	for (double Clock = 200.0; Clock > -20.0; Clock -= 0.7)
	{
		const double W = War::LegionWait(4, Clock, War::Front::Nobody);
		Check(W >= War::WaveLeast && W < War::Wave + War::WaveLeast, "waves: not at once, not for ever");
		Near(std::fmod(War::ToWave(Clock - W) + War::Wave, War::Wave), 0.0, "and they come in on the wave", 1e-6);
	}
}

TEST(war_campaign_progress)
{
	const std::string P = "cairo:2, riyadh:5,bad,x:y,dubai:9";
	Check(War::WonIn(P, "cairo") == 2 && War::WonIn(P, "dubai") == 5 && War::WonIn(P, "x") == 0, "read, the bad parts skipped");
	Check(War::NextChapter(P, "cairo") == 3 && War::NextChapter(P, "riyadh") == 5 && War::NextChapter(P, "amman") == 1, "the next chapter");
	Check(War::Liberated(P, "riyadh") && !War::Liberated(P, "cairo"), "a city taken back");
	Check(War::WonIn(War::AfterWin(P, "cairo", 3), "cairo") == 3, "the next one won moves it on");
	Check(War::WonIn(War::AfterWin(P, "cairo", 2), "cairo") == 2, "a replay does not");
	Eq(War::Dump(War::Parse("riyadh:1,cairo:2")), "cairo:2,riyadh:1", "written in order");
}

TEST(war_front_moves)
{
	War::Front F({{0, 0}, {50, 0}, {100, 0}, {150, 0}, {200, 0}});
	Check(F.At == 2 && F.OwnerOf(0) == War::Shield && F.OwnerOf(4) == War::Legion && F.OwnerOf(2) == War::Front::Nobody, "it starts in the middle");
	int Moved = -1;
	int Points = 0;
	int Ticks = 0;
	while (Moved < 0 && Ticks < 10000)
	{
		Points += F.Tick(0.1, 2, 0, Moved)[0];
		++Ticks;
	}
	Near(Ticks * 0.1, War::Front::TakeTime * 0.5, "two take a place in half the time", 0.2);
	Check(Moved == War::Shield && F.At == 3 && F.Position().X == 150.0, "and the front moves on towards the Legion");
	Check(Points >= 19 && Points <= 20, "a point a second while they hold it");
	const double Before = F.Progress;
	F.Tick(5.0, 1, 1, Moved);
	Check(F.Holder == War::Front::Contested && F.Progress == Before, "contested: nothing moves");
	for (int I = 0; I < 2000 && F.Winner == War::Front::Nobody; ++I)
	{
		F.Tick(0.1, 3, 0, Moved);
	}
	Check(F.Winner == War::Shield && F.At == 4, "the last place taken wins the battle");
	// And back the other way.
	War::Front B({{0, 0}, {50, 0}, {100, 0}});
	for (int I = 0; I < 2000 && B.Winner == War::Front::Nobody; ++I)
	{
		B.Tick(0.1, 0, 1, Moved);
	}
	Check(B.Winner == War::Legion && B.At == 0, "or the Legion takes them all");
}

TEST(drill_from_the_first_target_to_the_count)
{
	Drill D;
	Check(D.Tick(100.0, 0) == 0 && D.CurrentPhase == Drill::Phase::Free, "quiet until a target falls");
	D.TargetDown();
	D.Tick(1.0, 0);
	D.TargetDown();
	Check(D.Points == Drill::Target * 2 + Drill::ChainMore && D.Steel == 2, "two targets, the second soon after");
	D.Tick(Drill::SteelFor, 0);
	Check(D.CurrentPhase == Drill::Phase::Breath, "then a breath");
	int Sent = D.Tick(Drill::BreathFor, 0);
	Check(Sent == 1 && D.IsRaiding(), "the first wave is one man");
	D.SoldierDown(true);
	D.Tick(0.1, 0);
	Check(D.CurrentPhase == Drill::Phase::Breath, "cleared");
	Sent = D.Tick(Drill::BreathFor, 0);
	Check(Sent == 2, "the second is two");
	Check(D.Tick(Drill::WaveLimit, 1) == 3, "one hiding holds nothing up: the third comes");
	D.PlayerDown();
	Check(D.Lives == 1 && D.IsRaiding(), "a life gone");
	D.Tick(0.1, 0);
	Sent = D.Tick(Drill::BreathFor, 0);
	Check(Sent == 4 && D.IsLastWave(), "the last");
	D.Tick(0.1, 0);
	Check(D.CurrentPhase == Drill::Phase::Done && D.bWon && D.Stars() == 3 && D.bRecord && D.Best == D.Points, "all of them: three stars and the best so far");
	D.Tick(Drill::DoneFor, 0);
	Check(D.CurrentPhase == Drill::Phase::Free, "and the range is quiet again");
	D.TargetDown();
	D.PlayerDown();
	D.PlayerDown();
	Check(D.CurrentPhase == Drill::Phase::Done && !D.bWon && D.Stars() == 0, "both lives gone in the steel: no star");
}
