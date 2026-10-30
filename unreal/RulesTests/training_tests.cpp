// Training: the moving activities' meters (as the Godot test bed's player) and what one unit of
// training gives (the experience it reports).
#include "../Source/WorldOfWarriors/Rules/WowTraining.h"
#include "harness.h"

using namespace Wow;

TEST(training_meters)
{
	const Balance B;
	Training::Meters M;
	int Sprints = 0;
	for (int I = 0; I < 100; ++I)
	{
		Sprints += static_cast<int>(M.Step(0.5, true, 1.0, B).size());
	}
	Check(Sprints == 2, "50 m sprinted on a road: two units of 25 m");
	Training::Meters Sand;
	int Hard = 0;
	for (int I = 0; I < 100; ++I)
	{
		Hard += static_cast<int>(Sand.Step(0.5, true, 1.25, B).size());
	}
	Check(Hard == 2 && Sand.Sprint > 10.0, "in sand a sprint trains sooner (62.5 units of effort)");
	Training::Meters Easy;
	int Marches = 0;
	for (int I = 0; I < 1000; ++I)
	{
		Marches += static_cast<int>(Easy.Step(0.5, false, 1.04, B).size());
	}
	Check(Marches == 0 && Easy.March == 0.0, "easy going is no march");
	Training::Meters Up;
	std::vector<std::string> Last;
	for (int I = 0; I < 40; ++I)
	{
		const std::vector<std::string> D = Up.Step(0.5, false, 1.5, B);
		Last.insert(Last.end(), D.begin(), D.end());
	}
	Check(Last.size() == 2 && Last[0] == "march", "20 m at effort 1.5: 40 units, two marches");
	Training::Meters Odd;
	Check(Odd.Step(std::nan(""), true, 1.0, B).empty() && Odd.Step(1.0, true, std::nan(""), B).empty()
			&& Odd.Step(-3.0, true, 1.0, B).empty() && Odd.Sprint == 0.0,
		"no number, or backwards: nothing");
	Check(Odd.Step(1e9, true, 1.0, B).empty() && Odd.Sprint == 2.0, "a jump across the map counts as one stride");
}

TEST(training_reports_its_experience)
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	const double Before = C.Skill(Skill::Marksmanship);
	const Progression::TrainResult R = Progression::Train(C, "aimed_hit", 1.0, 3, B);
	Check(R.Gains.count("marksmanship") == 1 && C.Skill(Skill::Marksmanship) > Before, "a landed shot trains marksmanship");
	Check(C.Skill(Skill::Melee) == 50.0 && C.Skill(Skill::Fitness) == 50.0, "and nothing else");
	Near(R.Xp, B.XpPerTrainingUnit, "the first unit of the day: full experience");
	const Progression::TrainResult Again = Progression::Train(C, "aimed_hit", 1.0, 3, B);
	Near(Again.Xp, B.XpPerTrainingUnit / (1.0 + 1.0 / B.DailySoftLimit), "the day's practice lowers it");
	Check(Progression::Train(C, "aimed_hit", std::nan(""), 3, B).Gains.empty(), "no number: no training");
	Check(Progression::Train(C, "nothing", 1.0, 3, B).Xp == 0.0, "an unknown activity gives nothing");
}

TEST(training_merge_keeps_what_was_learned)
{
	const Balance B;
	Character Old = NewCharacter(DefaultAttributes(B), B);
	Old.Practices["sprint"] = {5, 3.0};
	Old.Practices["strike"] = {6, 1.0};
	Character Body = Old;
	Body.Skill(Skill::Fitness) = 51.0;
	Body.Practices["sprint"] = {5, 4.0};
	Body.Practices["strike"] = {4, 9.0};
	Body.Practices["jump"] = {6, 1.0};
	Old.Skill(Skill::Melee) = 52.0;
	Training::Merge(Old, Body, B);
	Near(Old.Skill(Skill::Fitness), 51.0, "the body's newer fitness");
	Near(Old.Skill(Skill::Melee), 52.0, "the record's higher melee stays");
	Check(Old.Practices["sprint"].Amount == 4.0, "the same day: the larger practice");
	Check(Old.Practices["strike"].Day == 6 && Old.Practices["strike"].Amount == 1.0, "an older day's leaves it");
	Check(Old.Practices["jump"].Day == 6, "a new activity is taken");
	Character Bad = Body;
	Bad.Skl[0] = std::nan("");
	Training::Merge(Old, Bad, B);
	Check(std::isfinite(Old.Skl[0]), "no number never replaces one");
}

TEST(training_pending_batches)
{
	Training::Pending P;
	Progression::TrainResult Sprint;
	Sprint.Gains["fitness"] = 0.2;
	Sprint.Xp = 4.0;
	for (int I = 0; I < 10; ++I)
	{
		Check(P.Add("sprint", 1.0, 7, Sprint).empty(), "ten units fit one event");
	}
	Progression::TrainResult Strike;
	Strike.Gains["melee"] = 1.5;
	Check(P.Add("strike", 1.0, 7, Strike).empty() && P.Batches.size() == 2, "another activity: its own batch");
	const std::vector<Training::Batch> Over = P.Add("sprint", 1.0, 7, Sprint);
	Check(Over.size() == 1 && Over[0].Activity == "sprint", "the eleventh would pass 10 of intensity: the ten go");
	Near(Over[0].Intensity, 10.0, "with their intensity");
	Near(Over[0].Gains.at("fitness"), 2.0, "their gains");
	Near(Over[0].Xp, 40.0, "and their experience");
	Check(P.Add("strike", 1.0, 7, Strike).empty() && P.Add("strike", 1.0, 7, Strike).empty(), "4.5 of melee held");
	Check(P.Add("strike", 1.0, 7, Strike).size() == 1, "6 would pass 5 of a gain: the three go");
	Check(P.Add("sprint", 1.0, 8, Sprint).size() == 1, "a new day: the old day's go");
	const std::vector<Training::Batch> All = P.TakeAll();
	Check(All.size() == 2 && P.Empty(), "all taken, none left");
	int Units = 0;
	for (const Training::Batch& B : All)
	{
		Units += static_cast<int>(B.Intensity);
	}
	Check(Units == 2, "the units since the last batches went: one sprint (day 8), one strike");
	Progression::TrainResult None;
	Check(P.Add("sprint", 1.0, 8, None).empty() && P.Empty(), "no gains: nothing held");
	Check(P.Add("sprint", std::nan(""), 8, Sprint).empty() && P.Empty(), "no number: nothing held");
}

TEST(training_merge_keeps_levels_not_attributes)
{
	const Balance B;
	Character Record = NewCharacter(DefaultAttributes(B), B);
	Record.Attr(Attr::Strength) = 8.0;
	Record.FreePoints = 2;
	// A body not yet built from this character (the defaults): its attributes are not taken.
	Character Guest = NewCharacter(DefaultAttributes(B), B);
	Character Kept = Record;
	Training::Merge(Kept, Guest, B);
	Near(Kept.Attr(Attr::Strength), 8.0, "the record's attribute");
	Near(Kept.Attr(Attr::Agility), Record.Attr(Attr::Agility), "none invented");
	Check(Kept.FreePoints == 2 && Kept.Level == Record.Level, "points and level as they were");
	// The body levelled up by training: the record follows, with the level's point.
	Character Body = Record;
	Progression::AddXp(Body, Progression::XpForLevel(1, B) + 5.0, B);
	Check(Body.Level == 2 && Body.FreePoints == 3, "a level up on the body");
	Character Old = Record;
	Training::Merge(Old, Body, B);
	Check(Old.Level == 2 && Old.FreePoints == 3, "the record keeps the level and its point");
	Near(Old.Xp, 5.0, "and the experience");
	Character Newer = Old;
	Newer.Xp = 50.0;
	Training::Merge(Newer, Body, B);
	Check(Newer.Level == 2 && Newer.FreePoints == 3 && Newer.Xp == 50.0, "a copy further on keeps its own");
}

TEST(aging_by_the_world_calendar)
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	Check(Progression::AgeOnDay(C, 9000, B) == B.StartAge, "a day not known: no aging");
	Check(Progression::CatchUpBirthdays(C, 9000, B).empty() && C.LastBirthdayAge == B.StartAge, "and no birthdays");
	C.StartDay = 7000;
	Check(Progression::AgeOnDay(C, 7000, B) == B.StartAge, "made today: StartAge");
	Check(Progression::AgeOnDay(C, 6000, B) == B.StartAge, "before it: never younger");
	Check(Progression::AgeOnDay(C, 7000 + B.WorldDaysPerYear - 1, B) == B.StartAge, "a day short of a year");
	Check(Progression::AgeOnDay(C, 7000 + B.WorldDaysPerYear, B) == B.StartAge + 1, "a year on: a birthday");
	const std::vector<int> Had = Progression::CatchUpBirthdays(C, 7000 + 11 * B.WorldDaysPerYear, B);
	Check(Had.size() == 11 && Had.front() == 19 && Had.back() == 29 && C.LastBirthdayAge == 29, "eleven years away: each birthday had");
	Check(Progression::CatchUpBirthdays(C, 7000 + 11 * B.WorldDaysPerYear + 3, B).empty(), "none twice");
	Near(Progression::PhysicalFactor(C, B), 0.99, "at 29 the body starts to slow (1% a year past 28)");
	Check(Progression::WisdomBonus(C, B) > 0.0, "and wisdom has grown");
	Check(Progression::CatchUpBirthdays(C, 2000000000, B).size() <= 150, "a broken clock never loops for ever");
}
