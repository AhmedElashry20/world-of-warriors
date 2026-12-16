// World of Warriors: the game rules (see WowRules.h). Standard C++ only.
#include "WowRules.h"
#include "WowWounds.h"

#include <algorithm>
#include <cmath>

namespace Wow
{
namespace
{
	constexpr double Tau = 6.283185307179586;

	double Clamp(double V, double Lo, double Hi) { return std::min(std::max(V, Lo), Hi); }
	double Lerp(double A, double B, double T) { return A + (B - A) * T; }
	double InverseLerp(double A, double B, double V) { return (V - A) / (B - A); }
	double PosMod(double V, double M)
	{
		const double R = std::fmod(V, M);
		return R < 0.0 ? R + M : R;
	}

	const char* const AttrKeys[] = {"strength", "endurance", "agility", "reflexes", "stamina", "tactical"};
	const char* const SkillKeys[] = {"melee", "marksmanship", "tactics", "fitness"};

	// core/item_catalog.gd. (In Unreal: a Data Table; this is the default content.)
	const std::map<std::string, ItemDef>& Items()
	{
		static const std::map<std::string, ItemDef> Table = {
			{"item.dates", {12.0, 2.0, 0.2, false, "", ""}},
			{"item.bread", {22.0, 0.0, 0.4, false, "", ""}},
			{"item.canned", {30.0, 6.0, 0.45, false, "", ""}},
			{"item.meat_raw", {10.0, 0.0, 0.6, true, "item.meat_cooked", "item.meat_burnt"}},
			// (Burns when left on the fire: the test bed lists burns_to on the raw meat only, so its
			// cooked meat never burnt.)
			{"item.meat_cooked", {42.0, 2.0, 0.5, false, "", "item.meat_burnt"}},
			{"item.meat_burnt", {8.0, 0.0, 0.4, false, "", ""}},
			{"item.clothes_basic", {0.0, 0.0, 1.5, false, "", ""}},
			{"item.hand_wraps", {0.0, 0.0, 0.1, false, "", ""}},
			{"item.water_flask", {0.0, 0.0, 0.3, false, "", ""}},
			// Night-vision goggles (Wow::NightVision): worn on the helmet's mount, 0.6 kg.
			{"item.nvg", {0.0, 0.0, 0.6, false, "", "", 1}},
		};
		return Table;
	}

	// Decodes UTF-8 to code points; false on malformed input.
	bool Decode(const std::string& In, std::u32string& Out)
	{
		Out.clear();
		size_t I = 0;
		while (I < In.size())
		{
			const unsigned char C = static_cast<unsigned char>(In[I]);
			char32_t Cp = 0;
			size_t Extra = 0;
			if (C < 0x80) { Cp = C; }
			else if ((C & 0xE0) == 0xC0) { Cp = C & 0x1F; Extra = 1; }
			else if ((C & 0xF0) == 0xE0) { Cp = C & 0x0F; Extra = 2; }
			else if ((C & 0xF8) == 0xF0) { Cp = C & 0x07; Extra = 3; }
			else { return false; }
			for (size_t K = 1; K <= Extra; ++K)
			{
				if (I + K >= In.size()) { return false; }
				const unsigned char N = static_cast<unsigned char>(In[I + K]);
				if ((N & 0xC0) != 0x80) { return false; }
				Cp = (Cp << 6) | (N & 0x3F);
			}
			Out.push_back(Cp);
			I += Extra + 1;
		}
		return true;
	}

	std::string Encode(const std::u32string& In)
	{
		std::string Out;
		for (const char32_t Cp : In)
		{
			if (Cp < 0x80) { Out += static_cast<char>(Cp); }
			else if (Cp < 0x800)
			{
				Out += static_cast<char>(0xC0 | (Cp >> 6));
				Out += static_cast<char>(0x80 | (Cp & 0x3F));
			}
			else if (Cp < 0x10000)
			{
				Out += static_cast<char>(0xE0 | (Cp >> 12));
				Out += static_cast<char>(0x80 | ((Cp >> 6) & 0x3F));
				Out += static_cast<char>(0x80 | (Cp & 0x3F));
			}
			else
			{
				Out += static_cast<char>(0xF0 | (Cp >> 18));
				Out += static_cast<char>(0x80 | ((Cp >> 12) & 0x3F));
				Out += static_cast<char>(0x80 | ((Cp >> 6) & 0x3F));
				Out += static_cast<char>(0x80 | (Cp & 0x3F));
			}
		}
		return Out;
	}

	bool IsSpace(char32_t C) { return C == U' ' || C == U'\t' || C == U'\n' || C == U'\r' || C == U'\v' || C == U'\f'; }
	bool IsArabicLetter(char32_t C) { return (C >= 0x0621 && C <= 0x063A) || (C >= 0x0641 && C <= 0x064A); }
	bool IsLatinLetter(char32_t C) { return (C >= U'A' && C <= U'Z') || (C >= U'a' && C <= U'z'); }
	bool IsAllowed(char32_t C)
	{
		return IsArabicLetter(C) || IsLatinLetter(C) || (C >= 0x0660 && C <= 0x0669) || (C >= U'0' && C <= U'9')
			|| C == U' ' || C == U'_' || C == U'-';
	}
} // namespace

const char* AttrKey(Attr A) { return AttrKeys[static_cast<size_t>(A)]; }
const char* SkillKey(Skill S) { return SkillKeys[static_cast<size_t>(S)]; }

bool SkillFromKey(const std::string& Key, Skill& Out)
{
	for (size_t I = 0; I < static_cast<size_t>(Skill::Count); ++I)
	{
		if (Key == SkillKeys[I])
		{
			Out = static_cast<Skill>(I);
			return true;
		}
	}
	return false;
}

const ItemDef* FindItem(const std::string& Id)
{
	const auto It = Items().find(Id);
	return It == Items().end() ? nullptr : &It->second;
}

double Character::CombatProficiency() const
{
	return Skill(Skill::Melee) * 0.35 + Skill(Skill::Marksmanship) * 0.4 + Skill(Skill::Tactics) * 0.25;
}

Attributes DefaultAttributes(const Balance& B)
{
	Attributes Out{};
	const int N = static_cast<int>(Attr::Count);
	for (int I = 0; I < N; ++I)
	{
		const int Share = B.CreationPoints / N + (I < B.CreationPoints % N ? 1 : 0);
		Out[static_cast<size_t>(I)] = B.AttributeBase + Share;
	}
	return Out;
}

Character NewCharacter(const Attributes& A, const Balance& B)
{
	Character C;
	C.LastBirthdayAge = B.StartAge;
	C.Attrs = A;
	C.Skl.fill(B.SkillStart);
	C.Health = Vitals::MaxHealth(C, B);
	C.Inventory = {"item.clothes_basic", "item.hand_wraps", "item.water_flask"};
	C.Supplies = {{"item.dates", 3}, {"item.bread", 1}};
	C.FlaskMl = B.FlaskCapacityMl;
	return C;
}

// ---- Character creation ------------------------------------------------------------------

double AttributeRules::TotalBudget(const Balance& B)
{
	return B.AttributeBase * static_cast<double>(Attr::Count) + B.CreationPoints;
}

double AttributeRules::FreePoints(const Attributes& A, const Balance& B)
{
	double Spent = 0.0;
	for (const double V : A)
	{
		Spent += V;
	}
	return TotalBudget(B) - Spent;
}

bool AttributeRules::CanAdjust(const Attributes& A, Attr Key, double Delta, const Balance& B)
{
	const double Next = A[static_cast<size_t>(Key)] + Delta;
	if (Next < B.AttributeBase || Next > B.AttributeMaxAtCreation)
	{
		return false;
	}
	return Delta <= 0.0 || FreePoints(A, B) >= Delta;
}

std::string AttributeRules::Validate(const Attributes& A, const Balance& B)
{
	for (const double V : A)
	{
		if (!std::isfinite(V) || V != std::round(V) || V < B.AttributeBase || V > B.AttributeMaxAtCreation)
		{
			return "create.err_attributes";
		}
	}
	if (std::fabs(FreePoints(A, B)) > 1e-6)
	{
		return "create.err_points_left";
	}
	return "";
}

std::string NameRules::Normalize(const std::string& Utf8)
{
	std::u32string S;
	if (!Decode(Utf8, S))
	{
		return "";
	}
	size_t Lo = 0;
	size_t Hi = S.size();
	while (Lo < Hi && IsSpace(S[Lo])) { ++Lo; }
	while (Hi > Lo && IsSpace(S[Hi - 1])) { --Hi; }
	return Encode(S.substr(Lo, Hi - Lo));
}

std::string NameRules::Validate(const std::string& Utf8)
{
	std::u32string S;
	// (Malformed UTF-8 is refused before trimming, which would turn it into "".)
	if (!Decode(Utf8, S) || !Decode(Normalize(Utf8), S))
	{
		return "create.err_name_chars";
	}
	if (static_cast<int>(S.size()) < MinLen)
	{
		return "create.err_name_short";
	}
	if (static_cast<int>(S.size()) > MaxLen)
	{
		return "create.err_name_long";
	}
	bool bLetter = false;
	for (size_t I = 0; I < S.size(); ++I)
	{
		if (!IsAllowed(S[I]) || (I > 0 && S[I] == U' ' && S[I - 1] == U' '))
		{
			return "create.err_name_chars";
		}
		bLetter = bLetter || IsArabicLetter(S[I]) || IsLatinLetter(S[I]);
	}
	return bLetter ? "" : "create.err_name_chars";
}

// ---- Progression and aging ---------------------------------------------------------------

double Progression::XpForLevel(int Level, const Balance& B)
{
	return std::round(B.XpLevelBase * std::pow(static_cast<double>(Level), B.XpLevelExponent));
}

int Progression::AddXp(Character& C, double Amount, const Balance& B)
{
	if (Amount <= 0.0 || C.Level >= B.MaxLevel)
	{
		return 0;
	}
	C.Xp += Amount;
	int Gained = 0;
	while (C.Level < B.MaxLevel && C.Xp >= XpForLevel(C.Level, B))
	{
		C.Xp -= XpForLevel(C.Level, B);
		++C.Level;
		++Gained;
	}
	if (C.Level >= B.MaxLevel)
	{
		C.Xp = 0.0;
	}
	C.FreePoints = std::min(B.MaxFreePoints, C.FreePoints + Gained * B.AttributePointsPerLevel);
	return Gained;
}

bool Progression::SpendPoint(Character& C, Attr Key, const Balance& B)
{
	if (C.FreePoints <= 0 || C.Attr(Key) + 1.0 > B.AttributeCap)
	{
		return false;
	}
	C.Attr(Key) += 1.0;
	--C.FreePoints;
	return true;
}

double Progression::PracticeMultiplier(const Character& C, const std::string& Activity, int Day, const Balance& B)
{
	double Amount = 0.0;
	const auto It = C.Practices.find(Activity);
	if (It != C.Practices.end() && It->second.Day == Day)
	{
		Amount = It->second.Amount;
	}
	return 1.0 / (1.0 + Amount / B.DailySoftLimit);
}

double Progression::GainFor(double Value, double Base, double Intensity, double Multiplier, double Cap, const Balance& B)
{
	const double Remaining = Clamp((Cap - Value) / Cap, 0.0, 1.0);
	return Base * Intensity * std::pow(Remaining, B.DiminishingPower) * Multiplier;
}

Progression::TrainResult Progression::Train(Character& C, const std::string& Activity, double Intensity, int Day, const Balance& B)
{
	TrainResult Result;
	const auto Spec = B.Activities.find(Activity);
	if (Spec == B.Activities.end() || Spec->second.empty() || !(Intensity > 0.0) || !std::isfinite(Intensity))
	{
		return Result;
	}
	const double Mult = PracticeMultiplier(C, Activity, Day, B);
	for (const auto& [Key, Base] : Spec->second)
	{
		Wow::Skill S;
		if (!SkillFromKey(Key, S))
		{
			continue;
		}
		const double V = C.Skill(S);
		const double M = S == Wow::Skill::Tactics ? Mult * (1.0 + WisdomBonus(C, B)) : Mult;
		const double G = std::min(GainFor(V, Base, Intensity, M, B.SkillCap, B), B.SkillCap - V);
		C.Skill(S) = V + G;
		Result.Gains[Key] = G;
	}
	Character::Practice& P = C.Practices[Activity];
	const double Today = P.Day == Day ? P.Amount : 0.0;
	P = {Day, Today + Intensity};
	Result.Xp = B.XpPerTrainingUnit * Intensity * Mult;
	Result.Levels = AddXp(C, Result.Xp, B);
	return Result;
}

double Progression::PhysicalFactor(const Character& C, const Balance& B)
{
	const int Over = C.LastBirthdayAge - B.PhysicalDeclineAge;
	if (Over <= 0)
	{
		return 1.0;
	}
	return std::max(B.PhysicalFactorFloor, 1.0 - Over * B.PhysicalDeclinePerYear);
}

double Progression::WisdomBonus(const Character& C, const Balance& B)
{
	return std::min(B.WisdomMax, std::max(0.0, static_cast<double>(C.LastBirthdayAge - B.StartAge)) * B.WisdomPerYear);
}

void Progression::ApplyBirthday(Character& C, int NewAge, const Balance&)
{
	C.LastBirthdayAge = NewAge;
}

int Progression::AgeOnDay(const Character& C, int Day, const Balance& B)
{
	if (C.StartDay < 0 || Day <= C.StartDay)
	{
		return B.StartAge;
	}
	const int PerYear = std::max(1, B.WorldDaysPerYear);
	return B.StartAge + (Day - C.StartDay) / PerYear;
}

std::vector<int> Progression::CatchUpBirthdays(Character& C, int Day, const Balance& B)
{
	std::vector<int> Had;
	const int Age = std::min(AgeOnDay(C, Day, B), 150);
	while (C.LastBirthdayAge < Age)
	{
		ApplyBirthday(C, C.LastBirthdayAge + 1, B);
		Had.push_back(C.LastBirthdayAge);
	}
	return Had;
}

// ---- Needs -------------------------------------------------------------------------------

void Needs::Tick(Character& C, double GameHours, double Activity, double Hour, bool bSleeping, const Balance& B, double ThirstScale)
{
	if (GameHours <= 0.0)
	{
		return;
	}
	const double K = GameHours * Activity * (bSleeping ? B.SleepNeedsRate : 1.0);
	C.Hunger = std::max(0.0, C.Hunger - B.FoodPerGameHour * K);
	// Half (the cool of rain) to three times (a sandstorm); no number or none at all: as it is.
	const double Dry = std::isfinite(ThirstScale) && ThirstScale > 0.0 ? Clamp(ThirstScale, 0.5, 3.0) : 1.0;
	C.Thirst = std::max(0.0, C.Thirst - WaterRate(Hour, B) * K * Dry);
}

double Needs::WaterRate(double Hour, const Balance& B)
{
	if (Hour >= B.HotStartHour && Hour < B.HotEndHour)
	{
		return B.WaterPerGameHourHot;
	}
	return IsNight(Hour, B) ? B.WaterPerGameHourNight : B.WaterPerGameHour;
}

bool Needs::IsNight(double Hour, const Balance& B)
{
	return Hour < B.NightEndHour || Hour >= B.NightStartHour;
}

void Needs::TickHealth(Character& C, double Dt, const Balance& B)
{
	if (Dt <= 0.0)
	{
		return;
	}
	double Drain = 0.0;
	if (C.Thirst < B.NeedsCriticalThreshold)
	{
		Drain += B.CriticalWaterHealthPerSec;
	}
	if (C.Hunger < B.NeedsCriticalThreshold)
	{
		Drain += B.CriticalFoodHealthPerSec;
	}
	if (Drain > 0.0)
	{
		C.Health = std::max(1.0, C.Health - Drain * Dt);
	}
	// (A bleeding body does not heal by itself: Wow::Wounds.)
	else if (C.Hunger > B.NeedsLowThreshold && C.Thirst > B.NeedsLowThreshold && !(C.BleedRate > 0.0))
	{
		// Injured (at or below the threshold): natural healing stops there until a medkit (PROJECT_NOTES.md
		// section 4). At it, not only below it: else the next tick would heal on past it.
		const double Limit = Vitals::InjuryThreshold(C, B);
		const double Cap = C.Health <= Limit ? Limit : Vitals::MaxHealth(C, B);
		if (C.Health < Cap)
		{
			C.Health = std::min(Cap, C.Health + B.HealthRegenPerSec * Dt);
		}
	}
}

double Needs::StaminaFactor(const Character& C, const Balance& B)
{
	return C.Hunger < B.NeedsLowThreshold ? 1.0 - B.LowFoodStaminaPenalty : 1.0;
}

double Needs::RegenFactor(const Character& C, const Balance& B)
{
	return C.Thirst < B.NeedsLowThreshold ? 1.0 - B.LowWaterRegenPenalty : 1.0;
}

void Needs::AddItem(Character& C, const std::string& Id, int Count)
{
	if (Count > 0)
	{
		const ItemDef* D = FindItem(Id);
		C.Supplies[Id] = std::min(C.Supplies[Id] + Count, D ? std::max(1, D->MaxCarry) : 999);
	}
}

bool Needs::TakeItem(Character& C, const std::string& Id, int Count)
{
	const auto It = C.Supplies.find(Id);
	const int Have = It == C.Supplies.end() ? 0 : It->second;
	if (Count <= 0 || Have < Count)
	{
		return false;
	}
	if (Have == Count)
	{
		C.Supplies.erase(It);
	}
	else
	{
		It->second = Have - Count;
	}
	return true;
}

Needs::EatResult Needs::Eat(Character& C, const std::string& Id, const Balance& B)
{
	const ItemDef* Def = FindItem(Id);
	if (Def == nullptr || (Def->Food <= 0.0 && Def->Water <= 0.0))
	{
		return {false, "needs.err_not_food", false};
	}
	if (!TakeItem(C, Id))
	{
		return {false, "needs.err_none_left", false};
	}
	C.Hunger = std::min(100.0, C.Hunger + Def->Food);
	C.Thirst = std::min(100.0, C.Thirst + Def->Water);
	C.Meals += 1.0;
	if (Def->bRaw)
	{
		C.Fatigue = std::min(100.0, C.Fatigue + B.RawFoodFatigue);
	}
	return {true, "", Def->bRaw};
}

double Needs::DrinkFlask(Character& C, const Balance& B)
{
	const double Ml = std::min(B.DrinkMl, C.FlaskMl);
	if (Ml <= 0.0)
	{
		return 0.0;
	}
	C.FlaskMl -= Ml;
	C.Thirst = std::min(100.0, C.Thirst + Ml * B.WaterPerMl);
	return Ml;
}

void Needs::DrinkFromSource(Character& C) { C.Thirst = 100.0; }

double Needs::RefillFlask(Character& C, const Balance& B)
{
	const double Added = B.FlaskCapacityMl - C.FlaskMl;
	C.FlaskMl = B.FlaskCapacityMl;
	return Added;
}

bool Needs::CanSleep(const Character& C, double Hour, const Balance& B)
{
	return Hour >= 20.0 || Hour < B.WakeHour - 1.0 || C.Fatigue >= B.SleepMinFatigue;
}

double Needs::HoursUntilWake(double Hour, const Balance& B)
{
	const double H = PosMod(B.WakeHour - Hour, 24.0);
	return H >= 1.0 ? H : H + 24.0;
}

void Needs::Sleep(Character& C, double Hours, const Balance& B)
{
	Tick(C, Hours, 1.0, 0.0, true, B);
	TickHealth(C, Hours * 3600.0 / std::max(1.0, B.GameSecondsPerRealSecond), B);
	C.Fatigue = 0.0;
	C.NightsSlept += 1.0;
}

// ---- Vitals ------------------------------------------------------------------------------

double Vitals::MaxStamina(const Character& C, const Balance& B)
{
	const double Base = B.StaminaBase + C.Attr(Attr::Stamina) * B.StaminaPerAttribute;
	return Base * Progression::PhysicalFactor(C, B) * std::max(0.0, 1.0 - C.Fatigue * B.FatigueStaminaPerPoint)
		* Needs::StaminaFactor(C, B);
}

double Vitals::MaxHealth(const Character& C, const Balance& B)
{
	return B.HealthBase + C.Attr(Attr::Endurance) * B.HealthPerEndurance;
}

double Vitals::EnduranceFactor(const Character& C, const Balance& B)
{
	return Clamp(1.0 - (C.Attr(Attr::Endurance) - B.AttributeBase) * B.EnduranceFatigueReduction, 0.4, 1.5);
}

double Vitals::FatigueRate(const Character& C, const Balance& B)
{
	return B.FatiguePerExertion * EnduranceFactor(C, B);
}

double Vitals::SprintCostFactor(const Character& C)
{
	return 1.25 - C.Skill(Skill::Fitness) / 200.0;
}

double Vitals::CarryCapacity(const Character& C, const Balance& B)
{
	return B.CarryBase + C.Attr(Attr::Strength) * B.CarryPerStrength;
}

double Vitals::LoadKg(const Character& C)
{
	double Kg = C.FlaskMl / 1000.0 + std::max(0.0, C.JobKg) + (std::isfinite(C.GearKg) ? std::max(0.0, C.GearKg) : 0.0);
	for (const std::string& Id : C.Inventory)
	{
		if (const ItemDef* D = FindItem(Id))
		{
			Kg += D->WeightKg;
		}
	}
	for (const auto& [Id, Count] : C.Supplies)
	{
		if (const ItemDef* D = FindItem(Id))
		{
			Kg += D->WeightKg * Count;
		}
	}
	return Kg;
}

bool Vitals::IsOverloaded(const Character& C, const Balance& B)
{
	return LoadKg(C) > CarryCapacity(C, B);
}

double Vitals::SpeedFactor(const Character& C, const Balance& B)
{
	double F = 1.0 + (C.Attr(Attr::Agility) - B.AttributeBase) * B.AgilitySpeedPerPoint;
	F *= Progression::PhysicalFactor(C, B);
	F *= 1.0 - C.Fatigue / 100.0 * B.FatigueSpeedPenalty;
	if (IsInjured(C, B))
	{
		F *= 1.0 - B.InjurySpeedPenalty;
	}
	// A hurt leg: a limp until a first-aid kit.
	return F * Wounds::SpeedFactor(C, B);
}

double Vitals::InjuryThreshold(const Character& C, const Balance& B)
{
	return MaxHealth(C, B) * B.InjuryHealthFraction;
}

bool Vitals::WindedAfter(bool bWas, double StaminaShare)
{
	if (!std::isfinite(StaminaShare))
	{
		return bWas;
	}
	return StaminaShare < BreathShort || (bWas && StaminaShare < BreathBack);
}

bool Vitals::IsInjured(const Character& C, const Balance& B)
{
	// At the threshold too: natural healing stops there (Needs::TickHealth), and so the body that
	// healed back to it stays injured until a medkit.
	return C.Health <= InjuryThreshold(C, B);
}

double Vitals::AimFactor(double Marksmanship, double Reflexes, double Fatigue, const Balance& B)
{
	const double M = std::isfinite(Marksmanship) ? Clamp(Marksmanship, 0.0, B.SkillCap) / std::max(1.0, B.SkillCap) : 0.5;
	const double Skill = 1.0 + B.AimSkillSpan * (0.5 - M);
	const double R = std::isfinite(Reflexes) ? Reflexes : static_cast<double>(B.AttributeBase);
	const double Quick = Clamp(1.0 - (R - B.AttributeBase) * B.AimReflexesPerPoint, 0.85, 1.1);
	const double Step = std::max(1.0, B.AimFatigueStep);
	const double F = std::isfinite(Fatigue) ? std::floor(Clamp(Fatigue, 0.0, 100.0) / Step) * Step : 0.0;
	const double Tired = 1.0 + F / 100.0 * B.AimFatigueMax;
	return Clamp(Skill * Quick * Tired, 0.5, 1.6);
}

double Vitals::JumpFactor(const Character& C, const Balance& B)
{
	return 1.0 + (C.Attr(Attr::Agility) - B.AttributeBase) * B.AgilityJumpPerPoint;
}

double Vitals::StrikeTimeFactor(const Character& C, const Balance& B)
{
	return Clamp(1.0 - (C.Attr(Attr::Reflexes) - B.AttributeBase) * B.ReflexesStrikePerPoint, 0.6, 1.2);
}

void Vitals::Reset(const Character& C, const Balance& B)
{
	Stamina = MaxStamina(C, B);
	RegenCooldown = 0.0;
}

bool Vitals::Spend(Character& C, double Amount, const Balance& B)
{
	if (Stamina < Amount)
	{
		return false;
	}
	Exert(C, Amount, B);
	return true;
}

bool Vitals::Drain(Character& C, double Amount, const Balance& B)
{
	Exert(C, std::min(Stamina, Amount), B);
	return Stamina > 0.0;
}

void Vitals::Strain(Character& C, double Effort, double Dt, const Balance& B)
{
	if (Effort > 1.0)
	{
		C.Fatigue = std::min(100.0, C.Fatigue + (Effort - 1.0) * B.StrainFatiguePerSec * Dt * EnduranceFactor(C, B));
	}
}

void Vitals::Tick(Character& C, double Dt, bool bResting, const Balance& B, double RegenScale)
{
	const double Recovery = bResting ? B.RestingFatigueRecoveryPerSec : B.FatigueRecoveryPerSec;
	C.Fatigue = std::max(0.0, C.Fatigue - Recovery * Dt);
	// Time left after the regen delay expires still counts towards regeneration.
	const double Waited = std::min(RegenCooldown, Dt);
	RegenCooldown -= Waited;
	Stamina += B.StaminaRegenPerSec * (bResting ? 2.0 : 1.0) * RegenScale * (Dt - Waited);
	Stamina = Clamp(Stamina, 0.0, MaxStamina(C, B));
}

void Vitals::Exert(Character& C, double Amount, const Balance& B)
{
	Stamina -= Amount;
	C.Fatigue = std::min(100.0, C.Fatigue + Amount * FatigueRate(C, B));
	RegenCooldown = B.StaminaRegenDelay;
}

// ---- Ground and wind ---------------------------------------------------------------------

Balance::Surface Terrain::Spec(const std::string& Surface, const Balance& B)
{
	auto It = B.Surfaces.find(Surface);
	if (It == B.Surfaces.end())
	{
		It = B.Surfaces.find("sand");
	}
	return It == B.Surfaces.end() ? Balance::Surface{1.0, 1.0} : It->second;
}

double Terrain::Grade(const Vec3& MoveDir, const Vec3& FloorNormal)
{
	const double Len = std::hypot(MoveDir.X, MoveDir.Z);
	if (Len < 0.01 || FloorNormal.Y < 0.05)
	{
		return 0.0;
	}
	return -(MoveDir.X / Len * FloorNormal.X + MoveDir.Z / Len * FloorNormal.Z) / FloorNormal.Y;
}

double Terrain::SpeedFactor(const std::string& Surface, double G, const Balance& B)
{
	double F = Spec(Surface, B).Speed;
	if (G > 0.0)
	{
		F *= 1.0 - std::min(B.MaxUphillPenalty, G * B.UphillSpeedPenalty);
	}
	else
	{
		F *= 1.0 + std::min(B.DownhillSpeedBonus, -G * B.DownhillSpeedPerGrade);
	}
	return F;
}

double Terrain::Effort(const std::string& Surface, double G, const Balance& B)
{
	return Spec(Surface, B).Stamina * (1.0 + Clamp(G * B.UphillStamina, 0.0, B.MaxUphillEffort));
}

void Wind::Advance(double Dt) { Time += std::max(0.0, Dt); }

void Wind::SetFixed(Vec2 BlowingTo)
{
	bOverride = true;
	Fixed = BlowingTo;
}

void Wind::Release() { bOverride = false; }

double Wind::Angle(const Balance& B) const
{
	if (bOverride)
	{
		return std::atan2(Fixed.Y, Fixed.X);
	}
	return Seed * Tau + 0.9 * std::sin(Time * B.WindDirectionDrift)
		+ 0.35 * std::sin(Time * B.WindDirectionDrift * 3.7 + 1.1);
}

double Wind::Gust(const Balance& B) const
{
	const double P = Tau / std::max(0.1, B.WindGustPeriod);
	const double G = 0.6 * std::sin(Time * P + Seed * 10.0) + 0.4 * std::sin(Time * P * 2.7 + 1.3);
	return Clamp(G, 0.0, 1.0);
}

double Wind::Speed(const Balance& B) const
{
	if (bOverride)
	{
		return std::hypot(Fixed.X, Fixed.Y);
	}
	const double S = Clamp(B.WindCalmStrength + B.WindGustStrength * Gust(B), 0.0, 1.0);
	return Lerp(B.WindMinSpeed, B.WindMaxSpeed, S);
}

Vec2 Wind::Vector(const Balance& B) const
{
	if (bOverride)
	{
		return Fixed;
	}
	const double A = Angle(B);
	const double S = Speed(B);
	return {std::cos(A) * S, std::sin(A) * S};
}

double Wind::Along(const Vec3& MoveDir, Vec2 W)
{
	const double Len = std::hypot(MoveDir.X, MoveDir.Z);
	if (Len < 0.01)
	{
		return 0.0;
	}
	return MoveDir.X / Len * W.X + MoveDir.Z / Len * W.Y;
}

double Wind::Strength(Vec2 W, const Balance& B)
{
	return Clamp(InverseLerp(B.WindMinSpeed, B.WindMaxSpeed, std::hypot(W.X, W.Y)), 0.0, 1.0);
}

double Wind::AlongStrength(const Vec3& MoveDir, Vec2 W, const Balance& B)
{
	const double Len = std::hypot(W.X, W.Y);
	if (Len < 0.001)
	{
		return 0.0;
	}
	return Along(MoveDir, W) / Len * Strength(W, B);
}

double Wind::MoveFactor(const Vec3& MoveDir, Vec2 W, const Balance& B)
{
	const double A = AlongStrength(MoveDir, W, B);
	return A < 0.0 ? 1.0 + A * B.WindHeadwindMaxPenalty : 1.0 + A * B.WindTailwindMaxBonus;
}

double Wind::Effort(const Vec3& MoveDir, Vec2 W, const Balance& B)
{
	return 1.0 + std::max(0.0, -AlongStrength(MoveDir, W, B)) * B.WindMaxEffort;
}

} // namespace Wow
