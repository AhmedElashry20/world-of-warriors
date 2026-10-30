// World of Warriors: Life mode's survival in the world (see WowLife.h). Standard C++ only.
#include "WowLife.h"

#include <algorithm>
#include <cmath>

namespace Wow::Life
{

std::string Cookable(const Character& C)
{
	for (const auto& Supply : C.Supplies)
	{
		const ItemDef* Def = FindItem(Supply.first);
		if (Supply.second > 0 && Def && !Def->CooksTo.empty())
		{
			return Supply.first;
		}
	}
	return std::string();
}

bool Campfire::IsCooking() const
{
	const ItemDef* Def = OnFire.empty() ? nullptr : FindItem(OnFire);
	return Def && Def->bRaw;
}

std::string Campfire::PutOn(Character& C)
{
	if (!OnFire.empty())
	{
		return std::string();
	}
	const std::string Raw = Cookable(C);
	if (Raw.empty() || !Needs::TakeItem(C, Raw))
	{
		return std::string();
	}
	OnFire = Raw;
	T = 0.0;
	return Raw;
}

void Campfire::Step(double Dt, const Balance& B)
{
	if (OnFire.empty() || !(Dt > 0.0))
	{
		return;
	}
	T += Dt;
	const ItemDef* Def = FindItem(OnFire);
	if (!Def)
	{
		return;
	}
	if (Def->bRaw && !Def->CooksTo.empty() && T >= B.CookSeconds)
	{
		OnFire = Def->CooksTo;
		T = 0.0;
	}
	else if (!Def->bRaw && !Def->BurnsTo.empty() && Def->BurnsTo != OnFire && T >= B.BurnSeconds)
	{
		OnFire = Def->BurnsTo;
		T = 0.0;
	}
}

std::string Campfire::TakeOff(Character& C)
{
	if (OnFire.empty())
	{
		return std::string();
	}
	const std::string Out = OnFire;
	Needs::AddItem(C, Out);
	OnFire.clear();
	T = 0.0;
	return Out;
}

double Campfire::Progress(const Balance& B) const
{
	return IsCooking() && B.CookSeconds > 0.0 ? std::min(T / B.CookSeconds, 1.0) : 0.0;
}

Campfire::Prompt Campfire::PromptFor(const Character& C) const
{
	if (IsCooking())
	{
		return {"prompt.cooking", OnFire};
	}
	if (!OnFire.empty())
	{
		return {"prompt.take_from_fire", OnFire};
	}
	const std::string Raw = Cookable(C);
	return Raw.empty() ? Prompt{} : Prompt{"prompt.cook", Raw};
}

DrinkResult DrinkAt(Character& C, Water Source, const Balance& B)
{
	if (Source == Water::Sea)
	{
		return {false, "needs.err_sea_water", 0.0};
	}
	Needs::DrinkFromSource(C);
	const double Filled = Needs::RefillFlask(C, B);
	return {true, "toast.drank_full", Filled};
}

bool Daily::Available(const std::string& Source, int Day) const
{
	const auto It = LastDay.find(Source);
	return It == LastDay.end() || It->second != Day;
}

bool Daily::Take(const std::string& Source, int Day)
{
	if (!Available(Source, Day))
	{
		return false;
	}
	LastDay[Source] = Day;
	return true;
}

int Gather(Character& C, Daily& D, const std::string& Source, const std::string& Kind, int Day, const Balance& B)
{
	if ((Kind != "palm" && Kind != "rations") || !D.Take(Source, Day))
	{
		return 0;
	}
	if (Kind == "palm")
	{
		Needs::AddItem(C, "item.dates", B.DatesPerPalm);
		return B.DatesPerPalm;
	}
	int N = 0;
	for (const auto& R : B.DailyRations)
	{
		Needs::AddItem(C, R.first, R.second);
		N += R.second;
	}
	return N;
}

std::string BestFood(const Character& C)
{
	// The most hunger (and thirst) met without waste: the gap filled, less what spills over; raw
	// food last (it tires).
	const double Hungry = 100.0 - C.Hunger;
	const double Thirsty = 100.0 - C.Thirst;
	std::string Best;
	double BestScore = -1e300;
	bool bBestRaw = true;
	for (const auto& Supply : C.Supplies)
	{
		const ItemDef* Def = FindItem(Supply.first);
		if (Supply.second <= 0 || !Def || (Def->Food <= 0.0 && Def->Water <= 0.0))
		{
			continue;
		}
		const double Used = std::min(Def->Food, Hungry) + std::min(Def->Water, Thirsty);
		const double Waste = std::max(Def->Food - Hungry, 0.0) + std::max(Def->Water - Thirsty, 0.0);
		const double Score = Used - 0.5 * Waste;
		const bool bBetter = (bBestRaw && !Def->bRaw) || (bBestRaw == Def->bRaw && Score > BestScore);
		if (Best.empty() || bBetter)
		{
			Best = Supply.first;
			BestScore = Score;
			bBestRaw = Def->bRaw;
		}
	}
	return Best;
}

std::map<std::string, int> SupplyChanges(const std::map<std::string, int>& Written, const std::map<std::string, int>& Now)
{
	std::map<std::string, int> Out;
	for (const auto& N : Now)
	{
		const auto W = Written.find(N.first);
		const int Delta = N.second - (W == Written.end() ? 0 : W->second);
		if (Delta != 0)
		{
			Out[N.first] = Delta;
		}
	}
	for (const auto& W : Written)
	{
		if (Now.find(W.first) == Now.end() && W.second != 0)
		{
			Out[W.first] = -W.second;
		}
	}
	return Out;
}

bool IsDeep(double WaterDepth, const Balance& B)
{
	return WaterDepth > B.SwimDepth;
}

double SwimStep(Character& C, Vitals& Body, bool bMoving, double Dt, const Balance& B)
{
	if (!(Dt > 0.0))
	{
		return 0.0;
	}
	Body.Stamina = std::max(0.0, Body.Stamina - (bMoving ? B.SwimStaminaMovingPerSec : B.SwimStaminaStillPerSec) * Dt);
	// No breath back while swimming.
	Body.RegenCooldown = std::max(Body.RegenCooldown, 1.0);
	C.Fatigue = std::min(100.0, C.Fatigue + B.SwimFatiguePerSec * Dt);
	return Body.Stamina <= 0.0 ? B.DrownHealthPerSec * Dt : 0.0;
}

SleepPlan PlanSleep(const Character& C, double Hour, const Balance& B)
{
	if (!Needs::CanSleep(C, Hour, B))
	{
		return {false, "toast.not_tired", 0.0, 0.0};
	}
	return {true, "", B.SleepRealSeconds, Needs::HoursUntilWake(Hour, B)};
}

double GameHours(double RealSeconds, const Balance& B)
{
	return RealSeconds * B.GameSecondsPerRealSecond / 3600.0;
}

double HourAt(double WorldSeconds, const Balance& B)
{
	const double H = std::fmod(B.StartHour + GameHours(std::max(WorldSeconds, 0.0), B), 24.0);
	return H < 0.0 ? H + 24.0 : H;
}

int DayAt(double WorldSeconds, const Balance& B)
{
	return 1 + static_cast<int>(std::floor((B.StartHour + GameHours(std::max(WorldSeconds, 0.0), B)) / 24.0));
}

}  // namespace Wow::Life
