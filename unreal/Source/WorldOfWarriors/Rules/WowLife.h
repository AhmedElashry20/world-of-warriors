// World of Warriors: Life mode's survival in the world (PROJECT_NOTES.md section 4), standard C++, the
// server's. Ported from the Godot test bed (scenes/world/campfire.gd, test_world.gd), same numbers.
// - A campfire cooks one dish: raw food put on becomes its cooked self after CookSeconds; a cooked
//   dish left on burns after BurnSeconds more. Taken off, it goes to the taker's supplies.
// - Wells and rivers: drink your fill and refill the flask. The sea is salt: undrinkable.
// - Once a day per character: a date palm gives DatesPerPalm dates, the camp's crate the rations.
// - Quick eat: the food that does the most for the hunger without waste; raw only when nothing
//   else is left.
#pragma once

#include "WowRules.h"

#include <map>
#include <string>

namespace Wow::Life
{

class Campfire
{
public:
	// Puts the first cookable item of `C`'s supplies on the fire (empty: none, or the fire is busy).
	std::string PutOn(Character& C);
	void Step(double Dt, const Balance& B);
	// Takes the dish off into `C`'s supplies (empty: nothing on it).
	std::string TakeOff(Character& C);

	const std::string& Dish() const { return OnFire; }
	bool IsCooking() const;
	// 0..1 of the cooking (0 when nothing raw is on).
	double Progress(const Balance& B) const;
	double Time() const { return T; }

	// What the fire would do for `C` now: the prompt's key and its item.
	struct Prompt
	{
		std::string Key;   // prompt.cook / prompt.cooking / prompt.take_from_fire / "" nothing
		std::string Item;
	};
	Prompt PromptFor(const Character& C) const;

private:
	std::string OnFire;
	double T = 0.0;
};

// The first item of `C`'s supplies that cooks (empty: none).
std::string Cookable(const Character& C);

enum class Water : int { Well = 0, River = 1, Sea = 2 };

struct DrinkResult
{
	bool bOk = false;
	std::string Key;   // the toast, or the refusal's key
	double FilledMl = 0.0;
};
// Drinks at a source: thirst to full and the flask filled (not at the sea).
DrinkResult DrinkAt(Character& C, Water Source, const Balance& B);

// Once-a-day takes (a palm, the rations crate), per character, by in-game day.
class Daily
{
public:
	bool Available(const std::string& Source, int Day) const;
	// Marks it taken today; false when it was already.
	bool Take(const std::string& Source, int Day);
	// Each source and the day it was last taken (saved with the character).
	const std::map<std::string, int>& Days() const { return LastDay; }
	void SetDays(const std::map<std::string, int>& D) { LastDay = D; }

private:
	std::map<std::string, int> LastDay;
};

// A palm's dates or the camp's rations into `C`'s supplies, once a day (`Kind` "palm" / "rations").
// The number of items given (0: not today).
int Gather(Character& C, Daily& D, const std::string& Source, const std::string& Kind, int Day, const Balance& B);

// The supply to eat now (empty: nothing edible).
std::string BestFood(const Character& C);

// What changed in the supplies since they were last written to the backend: item -> +gained /
// -used (none: an empty map). The backend's items follow by one transaction of these.
std::map<std::string, int> SupplyChanges(const std::map<std::string, int>& Written, const std::map<std::string, int>& Now);

// Swimming: one tick of a body in deep water. Its stamina goes (no regeneration meanwhile), it
// tires, and with none left it drowns: the health it loses this tick (0 while it can still swim).
bool IsDeep(double WaterDepth, const Balance& B);
double SwimStep(Character& C, Vitals& Body, bool bMoving, double Dt, const Balance& B);

// A night's sleep: false (and the refusal's key) when the body is not tired and it is not night;
// else the real seconds of the lie-down and the in-game hours it counts for (until the wake hour).
struct SleepPlan
{
	bool bOk = false;
	std::string Key;  // toast.not_tired
	double RealSeconds = 0.0;
	double Hours = 0.0;
};
SleepPlan PlanSleep(const Character& C, double Hour, const Balance& B);

// The in-game calendar from the world's (server's) clock: the hour (0..24) and the day (from 1).
double HourAt(double WorldSeconds, const Balance& B);
int DayAt(double WorldSeconds, const Balance& B);
// In-game hours in `RealSeconds` of play.
double GameHours(double RealSeconds, const Balance& B);

}  // namespace Wow::Life
