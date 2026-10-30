// The game rules' tests outside Unreal: the same checks as the Godot test bed's tests/unit
// (test_progression, test_rules, test_needs, test_environment), so both ports agree on the numbers.
//   cmake -S unreal/RulesTests -B build/rules && cmake --build build/rules && build/rules/wow_rules_tests
// (In Unreal the same checks run as Automation tests: Source/WorldOfWarriors/Tests.)
#include "../Source/WorldOfWarriors/Rules/WowRules.h"

#include <cmath>
#include <cstdio>
#include <string>

using namespace Wow;

static int GChecks = 0;
static int GFailed = 0;
static const char* GTest = "";

static void Check(bool bOk, const std::string& What)
{
	++GChecks;
	if (!bOk)
	{
		++GFailed;
		std::printf("FAIL [%s] %s\n", GTest, What.c_str());
	}
}

static void Near(double A, double B, const std::string& What, double Eps = 1e-4)
{
	char Buf[256];
	std::snprintf(Buf, sizeof(Buf), "%s (got %.6f, want %.6f)", What.c_str(), A, B);
	Check(std::fabs(A - B) <= Eps, Buf);
}

static void Eq(const std::string& A, const std::string& B, const std::string& What)
{
	Check(A == B, What + " (got \"" + A + "\", want \"" + B + "\")");
}

static Character Make(const Balance& B) { return NewCharacter(DefaultAttributes(B), B); }

#define TEST(Name) static void Name(); struct Reg_##Name { Reg_##Name() { Tests()[#Name] = Name; } } GReg_##Name; static void Name()
#include <map>
static std::map<std::string, void (*)()>& Tests()
{
	static std::map<std::string, void (*)()> T;
	return T;
}

// ---- test_progression.gd ------------------------------------------------------------------

TEST(training_raises_skill_and_xp)
{
	Balance B;
	Character C = Make(B);
	const auto R = Progression::Train(C, "strike", 1.0, 0, B);
	Check(C.Skill(Skill::Melee) > 50.0, "melee improved");
	Near(R.Gains.at("melee"), 1.5 * std::pow(0.5, 1.3), "gain = base x (1 - skill/100)^1.3");
	Check(C.Xp > 0.0, "xp gained");
	Near(C.CombatProficiency(), 50.0 + R.Gains.at("melee") * 0.35, "proficiency follows melee at 35%");
	Near(C.Attr(Attr::Strength), DefaultAttributes(B)[0], "training never raises attributes");
}

TEST(unknown_activity_does_nothing)
{
	Balance B;
	Character C = Make(B);
	const auto R = Progression::Train(C, "teleport", 1.0, 0, B);
	Check(R.Gains.empty(), "no gains");
	Near(C.Xp, 0.0, "no xp");
}

TEST(daily_soft_limit)
{
	Balance B;
	Character C = Make(B);
	const double First = Progression::Train(C, "jump", 1.0, 0, B).Gains.at("fitness");
	for (int I = 0; I < 30; ++I)
	{
		Progression::Train(C, "jump", 1.0, 0, B);
	}
	const double Tired = Progression::Train(C, "jump", 1.0, 0, B).Gains.at("fitness");
	Check(Tired < First * 0.3, "repeating the same activity on one day yields far less");
	const double NextDay = Progression::Train(C, "jump", 1.0, 1, B).Gains.at("fitness");
	Check(NextDay > Tired * 2.0, "fresh day restores gains");
}

TEST(diminishing_returns_and_cap)
{
	Balance B;
	Check(Progression::GainFor(30, 1, 1, 1, 100, B) > Progression::GainFor(80, 1, 1, 1, 100, B), "higher skill gains less");
	Character C = Make(B);
	C.Skill(Skill::Melee) = B.SkillCap - 0.0001;
	for (int Day = 0; Day < 200; ++Day)
	{
		Progression::Train(C, "strike", 5.0, Day, B);
	}
	Check(C.Skill(Skill::Melee) <= B.SkillCap, "never exceeds cap");
}

TEST(levels)
{
	Balance B;
	Character C = Make(B);
	Near(Progression::XpForLevel(1, B), 100.0, "level 1 needs 100");
	Near(Progression::XpForLevel(4, B), 800.0, "level 4 needs round(100 x 4^1.5) = 800");
	Near(Progression::XpForLevel(2, B), 283.0, "level 2 needs 283");
	const double Need = Progression::XpForLevel(1, B);
	Check(Progression::AddXp(C, Need - 1.0, B) == 0, "just short of level 2");
	Check(Progression::AddXp(C, 1.0, B) == 1, "reaches level 2");
	Check(C.Level == 2, "level is 2");
	Check(C.FreePoints == 1, "a level gives one attribute point");
	Check(Progression::SpendPoint(C, Attr::Strength, B), "spend the point");
	Check(C.FreePoints == 0, "point used");
	Check(!Progression::SpendPoint(C, Attr::Strength, B), "no point left");
	C.FreePoints = 1;
	C.Attr(Attr::Agility) = B.AttributeCap;
	Check(!Progression::SpendPoint(C, Attr::Agility, B), "attribute cap of 20");
	Near(C.Xp, 0.0, "xp carried correctly");
	Check(Progression::AddXp(C, 1e12, B) == B.MaxLevel - 2, "stops at max level");
	Check(C.Level == B.MaxLevel, "max level");
}

TEST(aging_is_a_shift_not_a_punishment)
{
	Balance B;
	Character C = Make(B);
	const Attributes Before = C.Attrs;
	Near(Progression::PhysicalFactor(C, B), 1.0, "full body at 18");
	Near(Progression::WisdomBonus(C, B), 0.0, "no wisdom bonus yet");
	Progression::ApplyBirthday(C, 28, B);
	Near(Progression::PhysicalFactor(C, B), 1.0, "still 1.0 at 28");
	Near(Progression::WisdomBonus(C, B), 0.08, "wisdom (28 - 18) x 0.8%");
	Progression::ApplyBirthday(C, 33, B);
	Near(Progression::PhysicalFactor(C, B), 0.95, "-1% a year after 28");
	Progression::ApplyBirthday(C, 70, B);
	Near(Progression::PhysicalFactor(C, B), 0.8, "floor 0.8");
	Near(Progression::WisdomBonus(C, B), 0.15, "wisdom capped at 15%");
	Check(C.Attrs == Before, "aging never changes stored attributes");
	Character Young = Make(B);
	Check(Vitals::MaxStamina(C, B) < Vitals::MaxStamina(Young, B), "age lowers max stamina");
	const double TOld = Progression::Train(C, "strike", 1.0, 0, B).Gains.at("melee");
	const double TYoung = Progression::Train(Young, "strike", 1.0, 0, B).Gains.at("melee");
	Near(TOld, TYoung, "age does not slow melee learning");
	B.Activities["drill"] = {{"tactics", 1.0}};
	const double WOld = Progression::Train(C, "drill", 1.0, 0, B).Gains.at("tactics");
	const double WYoung = Progression::Train(Young, "drill", 1.0, 0, B).Gains.at("tactics");
	Near(WOld, WYoung * 1.15, "wisdom boosts tactics gains");
}

// ---- test_rules.gd ------------------------------------------------------------------------

TEST(name_rules)
{
	Eq(NameRules::Validate("Saif"), "", "latin name");
	Eq(NameRules::Validate("\xD8\xB3\xD9\x8A\xD9\x81 \xD8\xA7\xD9\x84\xD8\xAF\xD9\x8A\xD9\x86"), "", "arabic name with space");
	Eq(NameRules::Validate("  Omar_7  "), "", "trimmed, digits and underscore");
	Eq(NameRules::Validate("Al"), "", "two letters are enough");
	Eq(NameRules::Validate("a"), "create.err_name_short", "too short");
	Eq(NameRules::Validate(std::string(17, 'a')), "create.err_name_long", "too long");
	Eq(NameRules::Validate("Sa  if"), "create.err_name_chars", "double space");
	Eq(NameRules::Validate("<script>"), "create.err_name_chars", "markup");
	Eq(NameRules::Validate("1234"), "create.err_name_chars", "digits only");
	// سـيف: with a tatweel (U+0640).
	Eq(NameRules::Validate("\xD8\xB3\xD9\x80\xD9\x8A\xD9\x81"), "create.err_name_chars", "tatweel not allowed");
	// 16 Arabic letters are 32 bytes: the limit counts letters, not bytes.
	std::string Sixteen;
	for (int I = 0; I < 16; ++I)
	{
		Sixteen += "\xD8\xB3";
	}
	Eq(NameRules::Validate(Sixteen), "", "16 arabic letters fit");
	Eq(NameRules::Validate("\xFF\xFE" "ab"), "create.err_name_chars", "malformed UTF-8 rejected");
}

TEST(attribute_point_buy)
{
	Balance B;
	Attributes A = DefaultAttributes(B);
	Near(AttributeRules::TotalBudget(B), 6 * 5.0 + 6.0, "5 each plus 6 points");
	Eq(AttributeRules::Validate(A, B), "", "default spread valid");
	Check(!AttributeRules::CanAdjust(A, Attr::Strength, 1.0, B), "cannot raise without free points");
	Check(AttributeRules::CanAdjust(A, Attr::Tactical, -1.0, B), "can lower");
	A[static_cast<size_t>(Attr::Tactical)] = 5.0;
	Check(!AttributeRules::CanAdjust(A, Attr::Tactical, -1.0, B), "never below the base of 5");
	Eq(AttributeRules::Validate(A, B), "create.err_points_left", "unspent points");
	A[static_cast<size_t>(Attr::Strength)] = 7.0;
	Eq(AttributeRules::Validate(A, B), "", "rebalanced spread valid");
	A.fill(5.0);
	A[static_cast<size_t>(Attr::Strength)] = 9.0;
	A[static_cast<size_t>(Attr::Agility)] = 7.0;
	Eq(AttributeRules::Validate(A, B), "", "extreme but legal spread");
	Check(!AttributeRules::CanAdjust(A, Attr::Strength, 1.0, B), "max 9 at creation");
	A[static_cast<size_t>(Attr::Strength)] = 10.0;
	A[static_cast<size_t>(Attr::Agility)] = 6.0;
	Eq(AttributeRules::Validate(A, B), "create.err_attributes", "10 at creation rejected");
}

TEST(vitals)
{
	Balance B;
	Character C = Make(B);
	Vitals V;
	V.Reset(C, B);
	const double Full = Vitals::MaxStamina(C, B);
	Near(Full, 70.0 + 6.0 * C.Attr(Attr::Stamina), "max stamina = 70 + 6 x Stamina");
	Near(Vitals::MaxHealth(C, B), 80.0 + 4.0 * C.Attr(Attr::Endurance), "max health = 80 + 4 x Endurance");
	Near(Vitals::CarryCapacity(C, B), 20.0 + 1.5 * C.Attr(Attr::Strength), "carry = 20 + 1.5 x Strength");
	Check(V.Spend(C, B.JumpStaminaCost, B), "can jump");
	Check(C.Fatigue > 0.0, "exertion causes fatigue");
	Check(!V.Spend(C, Full * 2.0, B), "cannot overspend");
	V.Tick(C, 0.5, false, B);
	Near(V.Stamina, Full - B.JumpStaminaCost, "no regen during delay");
	V.Tick(C, B.StaminaRegenDelay + 10.0, false, B);
	Check(V.Stamina > Full - B.JumpStaminaCost, "regenerates after delay");
	C.Fatigue = 100.0;
	Near(Vitals::MaxStamina(C, B), Full * 0.6, "fatigue 100: max stamina -40%");
	Check(Vitals::SpeedFactor(C, B) < 1.0, "fatigue slows movement");
	const double F = C.Fatigue;
	V.Tick(C, 1.0, true, B);
	Near(F - C.Fatigue, B.RestingFatigueRecoveryPerSec, "resting recovers fatigue faster");
}

TEST(carry_load)
{
	Balance B;
	Character C = Make(B);
	Check(!Vitals::IsOverloaded(C, B), "starter kit is light");
	Needs::AddItem(C, "item.canned", 100);
	Check(Vitals::IsOverloaded(C, B), "100 cans is too heavy");
}

// ---- test_needs.gd ------------------------------------------------------------------------

TEST(new_character_supplies)
{
	Balance B;
	Character C = Make(B);
	Near(C.Hunger, 100.0, "starts fed");
	Near(C.Thirst, 100.0, "starts hydrated");
	Near(C.FlaskMl, B.FlaskCapacityMl, "full flask");
	Check(C.Supplies["item.dates"] == 3, "starter dates");
}

TEST(needs_decay_follows_spec_rates)
{
	Balance B;
	Character Day = Make(B);
	Needs::Tick(Day, 2.0, 1.0, 8.0, false, B);
	Near(Day.Hunger, 100.0 - 2.0 * 1.6, "food -1.6 per hour");
	Near(Day.Thirst, 100.0 - 2.0 * 3.2, "water -3.2 per hour");
	Character Hot = Make(B);
	Needs::Tick(Hot, 2.0, 1.0, 13.0, false, B);
	Near(Hot.Thirst, 100.0 - 2.0 * 4.4, "water -4.4 per hour at midday");
	Character Night = Make(B);
	Needs::Tick(Night, 2.0, 1.0, 23.0, false, B);
	Near(Night.Thirst, 100.0 - 2.0 * 2.0, "water -2 per hour at night");
	Check(Needs::IsNight(5.0, B) && !Needs::IsNight(6.0, B) && Needs::IsNight(19.5, B), "night window");
	Character Sprint = Make(B);
	Needs::Tick(Sprint, 2.0, B.SprintNeedsMultiplier, 8.0, false, B);
	Near(Sprint.Hunger, 100.0 - 2.0 * 1.6 * 1.8, "sprinting x1.8");
	Character Asleep = Make(B);
	Needs::Tick(Asleep, 2.0, 1.0, 8.0, true, B);
	Check(Asleep.Hunger > Day.Hunger, "sleeping costs less");
}

TEST(low_and_critical_needs)
{
	Balance B;
	Character C = Make(B);
	const double Full = Vitals::MaxStamina(C, B);
	C.Hunger = 10.0;
	Near(Vitals::MaxStamina(C, B), Full * 0.8, "food below 25: max stamina -20%");
	C.Thirst = 10.0;
	Near(Needs::RegenFactor(C, B), 0.6, "water below 25: regen -40%");
	C.Health = 50.0;
	Needs::TickHealth(C, 1.0, B);
	Near(C.Health, 50.0, "low but not critical: no drain, no healing");
	C.Thirst = 4.0;
	Needs::TickHealth(C, 10.0, B);
	Near(C.Health, 44.0, "critical water drains 0.6/s");
	C.Hunger = 4.0;
	Needs::TickHealth(C, 10.0, B);
	Near(C.Health, 44.0 - 9.5, "water and food together drain 0.95/s");
	C.Health = 2.0;
	Needs::TickHealth(C, 100.0, B);
	Near(C.Health, 1.0, "health floor (no death system yet)");
}

TEST(healing_and_injury)
{
	Balance B;
	Character C = Make(B);
	const double MaxHp = Vitals::MaxHealth(C, B);
	C.Health = MaxHp * 0.5;
	Needs::TickHealth(C, 5.0, B);
	Near(C.Health, MaxHp * 0.5 + 4.0, "fed characters heal 0.8/s");
	C.Health = MaxHp * 0.2;
	Check(Vitals::IsInjured(C, B), "below 30% is injured");
	Character Fine = Make(B);
	Near(Vitals::SpeedFactor(C, B), Vitals::SpeedFactor(Fine, B) * 0.75, "injured: -25% speed");
	Needs::TickHealth(C, 1000.0, B);
	Near(C.Health, Vitals::InjuryThreshold(C, B), "natural healing stops at the injury threshold");
}

TEST(eating_and_raw_food)
{
	Balance B;
	Character C = Make(B);
	C.Hunger = 50.0;
	Check(Needs::Eat(C, "item.dates", B).bOk, "eat dates");
	Near(C.Hunger, 62.0, "dates restore 12");
	Check(C.Supplies["item.dates"] == 2, "one date used");
	Eq(Needs::Eat(C, "item.meat_raw", B).Error, "needs.err_none_left", "cannot eat what you do not have");
	Needs::AddItem(C, "item.meat_raw", 1);
	const double H = C.Health;
	const auto Raw = Needs::Eat(C, "item.meat_raw", B);
	Check(Raw.bOk && Raw.bSick, "raw meat is eaten and flagged");
	Near(C.Fatigue, B.RawFoodFatigue, "raw meat adds fatigue");
	Near(C.Health, H, "raw meat does not cost health");
	Check(C.Supplies.find("item.meat_raw") == C.Supplies.end(), "empty stacks are removed");
	Eq(Needs::Eat(C, "item.water_flask", B).Error, "needs.err_not_food", "non-food rejected");
}

TEST(flask_and_sources)
{
	Balance B;
	Character C = Make(B);
	C.Thirst = 30.0;
	Near(Needs::DrinkFlask(C, B), B.DrinkMl, "one draught");
	Near(C.Thirst, 30.0 + B.DrinkMl * B.WaterPerMl, "thirst restored");
	C.FlaskMl = 100.0;
	Near(Needs::DrinkFlask(C, B), 100.0, "last drops");
	Near(Needs::DrinkFlask(C, B), 0.0, "empty flask");
	Near(Needs::RefillFlask(C, B), B.FlaskCapacityMl, "refill amount");
	Needs::DrinkFromSource(C);
	Near(C.Thirst, 100.0, "drink fully from a well");
}

TEST(sleep)
{
	Balance B;
	Character C = Make(B);
	Check(!Needs::CanSleep(C, 12.0, B), "not at noon when rested");
	Check(Needs::CanSleep(C, 22.0, B), "at night");
	C.Fatigue = 60.0;
	Check(Needs::CanSleep(C, 12.0, B), "when exhausted");
	Near(Needs::HoursUntilWake(22.0, B), 8.0, "22:00 to 06:00");
	Near(Needs::HoursUntilWake(5.5, B), 24.5, "too close to wake time sleeps a full day");
	Needs::Sleep(C, 8.0, B);
	Near(C.Fatigue, 0.0, "fatigue cleared");
	Check(C.Hunger < 100.0 && C.Hunger > 100.0 - 8.0 * B.FoodPerGameHour, "slept at the reduced rate");
}

// ---- test_environment.gd ------------------------------------------------------------------

TEST(wind_is_deterministic_and_bounded)
{
	Balance B;
	Wind A;
	Wind W;
	for (const double T : {0.0, 3.3, 47.0, 600.0})
	{
		A.Time = T;
		W.Time = T;
		const Vec2 Va = A.Vector(B);
		const Vec2 Vb = W.Vector(B);
		Check(Va.X == Vb.X && Va.Y == Vb.Y, "same time gives same wind");
		const double S = A.Speed(B);
		Check(S >= B.WindMinSpeed - 0.001 && S <= B.WindMaxSpeed + 0.001, "speed within 3..17 m/s");
	}
}

TEST(headwind_slows_and_tires)
{
	Balance B;
	const Vec3 North{0, 0, -1};
	const Vec2 Head{0, 10};
	const Vec2 Tail{0, -10};
	Check(Wind::MoveFactor(North, Head, B) < 1.0, "headwind slows");
	Check(Wind::MoveFactor(North, Tail, B) > 1.0, "tailwind helps a little");
	Check(Wind::Effort(North, Head, B) > 1.0, "headwind costs effort");
	Near(Wind::Effort(North, Tail, B), 1.0, "tailwind costs nothing");
	Near(Wind::MoveFactor(North, {10, 0}, B), 1.0, "pure crosswind neither helps nor hinders");
	Near(Wind::MoveFactor(North, {0, 17}, B), 0.68, "full headwind: -32%");
	Near(Wind::MoveFactor(North, {0, -17}, B), 1.06, "full tailwind: +6%");
	Near(Wind::MoveFactor(North, {0, 1000}, B), 0.68, "headwind penalty capped");
	Near(Wind::MoveFactor(North, {0, 3}, B), 1.0, "a 3 m/s breeze does nothing");
	Near(Wind::Effort(North, {0, 17}, B), 1.6, "full headwind effort");
}

TEST(fixed_wind_override)
{
	Balance B;
	Wind W;
	W.SetFixed({3, 4});
	Near(W.Speed(B), 5.0, "fixed speed");
	W.Time = 0.0;
	W.Release();
	const Vec2 A = W.Vector(B);
	const Vec2 Natural = Wind().Vector(B);
	Check(A.X == Natural.X && A.Y == Natural.Y, "release returns to the natural wind");
}

TEST(surfaces)
{
	Balance B;
	const std::map<std::string, std::pair<double, double>> Expected = {
		{"road", {1.0, 1.0}}, {"gravel", {0.95, 1.05}}, {"grass", {0.95, 1.0}},
		{"rock", {0.9, 1.15}}, {"sand", {0.86, 1.25}}, {"water", {0.7, 1.3}},
	};
	for (const auto& [S, V] : Expected)
	{
		Near(Terrain::SpeedFactor(S, 0.0, B), V.first, S + " speed");
		Near(Terrain::Effort(S, 0.0, B), V.second, S + " stamina");
	}
	Near(Terrain::SpeedFactor("lava", 0.0, B), 0.86, "unknown surface falls back to sand");
}

TEST(slopes)
{
	Balance B;
	const double R = 1.0 / std::sqrt(2.0);
	const Vec3 Up{0, R, R};  // ground rising towards -Z
	const Vec3 North{0, 0, -1};
	Near(Terrain::Grade(North, Up), 1.0, "45 degree climb is grade 1");
	Near(Terrain::Grade({0, 0, 1}, Up), -1.0, "descending is negative");
	Near(Terrain::Grade({1, 0, 0}, Up), 0.0, "traversing is flat");
	Check(Terrain::SpeedFactor("road", 0.3, B) < Terrain::SpeedFactor("road", 0.0, B), "uphill slower");
	Check(Terrain::SpeedFactor("road", -0.3, B) > Terrain::SpeedFactor("road", 0.0, B), "downhill a little faster");
	Check(Terrain::Effort("road", 0.3, B) > Terrain::Effort("road", -0.3, B), "climbing costs more than descending");
	Near(Terrain::SpeedFactor("road", 0.2, B), 1.0 - 0.2 * 1.8, "uphill -(grade x 1.8)");
	Near(Terrain::SpeedFactor("road", 50.0, B), 0.35, "uphill penalty capped at 65%");
	Near(Terrain::SpeedFactor("road", -50.0, B), 1.12, "downhill bonus capped at 12%");
}

TEST(strain_builds_fatigue)
{
	Balance B;
	Character C = Make(B);
	Vitals V;
	V.Strain(C, 1.0, 10.0, B);
	Near(C.Fatigue, 0.0, "easy going adds no fatigue");
	V.Strain(C, 1.6, 10.0, B);
	Check(C.Fatigue > 0.0, "hard going adds fatigue");
	Character Tough = Make(B);
	Tough.Attr(Attr::Endurance) = 65.0;
	V.Strain(Tough, 1.6, 10.0, B);
	Check(Tough.Fatigue < C.Fatigue, "endurance reduces strain fatigue");
}

int main()
{
	for (const auto& [Name, Fn] : Tests())
	{
		GTest = Name.c_str();
		Fn();
	}
	std::printf("%zu tests, %d checks, %d failed\n", Tests().size(), GChecks, GFailed);
	return GFailed == 0 ? 0 : 1;
}
