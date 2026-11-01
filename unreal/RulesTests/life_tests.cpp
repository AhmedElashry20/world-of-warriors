// Life mode's survival: the campfire cooks raw meat in 8 s and burns it 15 s later, one dish at a
// time; wells refill, the sea does not; palms and rations once a day each; quick eat picks well.
#include "../Source/WorldOfWarriors/Rules/WowLife.h"
#include "harness.h"

#include <cmath>

using namespace Wow;
using namespace Wow::Life;

namespace
{
Character Fresh()
{
	// A new character carries starting food: emptied here, so each test says what it has.
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	C.Supplies.clear();
	return C;
}

int Count(const Character& C, const std::string& Id)
{
	const auto It = C.Supplies.find(Id);
	return It == C.Supplies.end() ? 0 : It->second;
}
}

TEST(life_campfire_cooks_and_burns)
{
	const Balance B;
	Character C = Fresh();
	Campfire F;
	Check(F.PutOn(C).empty() && F.PromptFor(C).Key.empty(), "nothing raw: nothing to cook, no prompt");
	Needs::AddItem(C, "item.meat_raw", 2);
	Eq(F.PromptFor(C).Key, "prompt.cook", "raw meat: the cook prompt");
	Eq(F.PutOn(C), "item.meat_raw", "on the fire");
	Check(Count(C, "item.meat_raw") == 1 && F.IsCooking(), "one taken from the supplies, cooking");
	Check(F.PutOn(C).empty(), "one dish at a time");
	F.Step(4.0, B);
	Near(F.Progress(B), 0.5, "half way at 4 s", 1e-12);
	Eq(F.PromptFor(C).Key, "prompt.cooking", "the progress prompt");
	F.Step(4.0, B);
	Eq(F.Dish(), "item.meat_cooked", "cooked at 8 s");
	Eq(F.PromptFor(C).Key, "prompt.take_from_fire", "ready to take");
	Eq(F.TakeOff(C), "item.meat_cooked", "taken off");
	Check(Count(C, "item.meat_cooked") == 1 && F.Dish().empty(), "into the supplies, the fire free");
	F.PutOn(C);
	F.Step(8.0, B);
	F.Step(14.9, B);
	Eq(F.Dish(), "item.meat_cooked", "not burnt before 15 s");
	F.Step(0.2, B);
	Eq(F.Dish(), "item.meat_burnt", "left on too long: burnt");
	F.Step(100.0, B);
	Eq(F.Dish(), "item.meat_burnt", "and it stays burnt");
	Check(F.TakeOff(C) == "item.meat_burnt" && F.TakeOff(C).empty(), "taken once");
}

TEST(life_water_sources)
{
	const Balance B;
	Character C = Fresh();
	C.Thirst = 20.0;
	C.FlaskMl = 100.0;
	const DrinkResult Sea = DrinkAt(C, Water::Sea, B);
	Check(!Sea.bOk && Sea.Key == "needs.err_sea_water" && C.Thirst == 20.0 && C.FlaskMl == 100.0, "sea water: refused, nothing changes");
	const DrinkResult Well = DrinkAt(C, Water::Well, B);
	Check(Well.bOk && C.Thirst == 100.0 && C.FlaskMl == B.FlaskCapacityMl, "a well: drunk your fill and the flask full");
	Near(Well.FilledMl, B.FlaskCapacityMl - 100.0, "the flask topped up by what it lacked", 1e-9);
	C.Thirst = 50.0;
	Check(DrinkAt(C, Water::River, B).bOk && C.Thirst == 100.0, "a river too");
}

TEST(life_daily_gathering)
{
	const Balance B;
	Character C = Fresh();
	Daily D;
	Check(Gather(C, D, "palm_3", "palm", 1, B) == 3 && Count(C, "item.dates") == 3, "a palm: three dates");
	Check(Gather(C, D, "palm_3", "palm", 1, B) == 0 && Count(C, "item.dates") == 3, "not twice the same day");
	Check(Gather(C, D, "palm_4", "palm", 1, B) == 3, "another palm is another source");
	Check(Gather(C, D, "palm_3", "palm", 2, B) == 3, "the next day it gives again");
	Check(Gather(C, D, "camp", "rations", 1, B) == 3 && Count(C, "item.meat_raw") == 2 && Count(C, "item.bread") == 1,
		"rations: two raw meat and a bread");
	Check(Gather(C, D, "camp", "well", 1, B) == 0, "a well gives no items");
	Daily Other;
	Character C2 = Fresh();
	Check(Gather(C2, Other, "palm_3", "palm", 1, B) == 3, "each character has its own day (another player picks too)");
}

TEST(life_best_food)
{
	Character C = Fresh();
	Check(BestFood(C).empty(), "nothing: nothing to eat");
	Needs::AddItem(C, "item.meat_raw");
	Eq(BestFood(C), "item.meat_raw", "only raw: raw it is");
	Needs::AddItem(C, "item.dates");
	Needs::AddItem(C, "item.meat_cooked");
	C.Hunger = 85.0;
	Eq(BestFood(C), "item.dates", "a little hungry: the dates (no waste)");
	C.Hunger = 40.0;
	Eq(BestFood(C), "item.meat_cooked", "very hungry: the grilled meat");
	Needs::AddItem(C, "item.water_flask");
	Check(BestFood(C) != "item.water_flask", "a flask is not food");
	C.Supplies.erase("item.dates");
	C.Supplies.erase("item.meat_cooked");
	C.Hunger = 99.0;
	Eq(BestFood(C), "item.meat_raw", "raw only when nothing else is left");
}

TEST(life_calendar)
{
	const Balance B;
	Near(HourAt(0.0, B), 8.0, "a world starts at 08:00", 1e-12);
	Near(HourAt(60.0, B), 9.0, "a real minute is an in-game hour", 1e-12);
	Check(DayAt(0.0, B) == 1 && DayAt(15.9 * 60.0, B) == 1 && DayAt(16.0 * 60.0, B) == 2, "day 2 at midnight (16 real minutes in)");
	Near(HourAt(16.0 * 60.0, B), 0.0, "midnight", 1e-9);
	Near(GameHours(30.0, B), 0.5, "half an hour in 30 s", 1e-12);
	Check(DayAt(-5.0, B) == 1, "never before day 1");
}

TEST(life_supply_changes)
{
	const std::map<std::string, int> Written{{"item.dates", 3}, {"item.bread", 1}};
	Check(SupplyChanges(Written, Written).empty(), "nothing changed: nothing to write");
	const auto D = SupplyChanges(Written, {{"item.dates", 1}, {"item.meat_raw", 2}});
	Check(D.size() == 3 && D.at("item.dates") == -2 && D.at("item.meat_raw") == 2 && D.at("item.bread") == -1,
		"two dates eaten, two meats gained, the bread gone");
	Check(SupplyChanges({}, {{"item.dates", 0}}).empty(), "a zero count is no change");
}

TEST(life_swimming_and_drowning)
{
	const Balance B;
	Character C = Fresh();
	Vitals Body;
	Body.Reset(C, B);
	Check(!IsDeep(1.1, B) && IsDeep(1.3, B), "deeper than 1.2 m: swimming");
	const double Start = Body.Stamina;
	Check(SwimStep(C, Body, true, 1.0, B) == 0.0, "with stamina: no harm");
	Near(Start - Body.Stamina, 4.0, "4 stamina a second swimming", 1e-9);
	SwimStep(C, Body, false, 1.0, B);
	Near(Start - Body.Stamina, 5.5, "1.5 a second floating", 1e-9);
	Near(C.Fatigue, 1.0, "tiring 0.5 a second", 1e-9);
	Body.Tick(C, 0.5, false, B);
	Near(Start - Body.Stamina, 5.5, "no breath back while swimming", 1e-9);
	double Lost = 0.0;
	for (int I = 0; I < 600 && Lost == 0.0; ++I)
	{
		Lost = SwimStep(C, Body, true, 0.1, B);
	}
	Check(Body.Stamina == 0.0 && std::fabs(Lost - 0.6) < 1e-9, "out of stamina: drowning, 6 health a second");
	Check(SwimStep(C, Body, true, -1.0, B) == 0.0, "a bad frame does nothing");
}

TEST(life_sleep_plan)
{
	const Balance B;
	Character C = Fresh();
	C.Fatigue = 0.0;
	const SleepPlan Noon = PlanSleep(C, 12.0, B);
	Check(!Noon.bOk && Noon.Key == "toast.not_tired", "rested at noon: not tired enough");
	C.Fatigue = 50.0;
	const SleepPlan Tired = PlanSleep(C, 12.0, B);
	Check(Tired.bOk && std::fabs(Tired.Hours - 18.0) < 1e-9 && Tired.RealSeconds == B.SleepRealSeconds,
		"tired at noon: sleeps until 06:00 (18 h), a 30 s lie-down");
	C.Fatigue = 0.0;
	const SleepPlan Night = PlanSleep(C, 22.0, B);
	Check(Night.bOk && std::fabs(Night.Hours - 8.0) < 1e-9, "at 22:00 anyone may sleep: 8 h until 06:00");
}
