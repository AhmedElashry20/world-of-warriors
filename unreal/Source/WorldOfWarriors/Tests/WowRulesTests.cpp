// The game rules' numbers checked inside Unreal (Session Frontend > Automation, or
//   UnrealEditor-Cmd WorldOfWarriors.uproject -ExecCmds="Automation RunTests WorldOfWarriors.Rules; Quit" -unattended -nullrhi
// ). The full set runs outside Unreal in unreal/RulesTests; these are the headline numbers of
// PROJECT_NOTES.md section 4 and Life mode's jobs, stalls, hunting, escorts, fists and saved state, so a
// mistake in the Unreal build (wrong file, wrong flags) shows here too.
// Not compiled yet: no machine here runs Unreal (see unreal/README.md, "First run").

#include "Misc/AutomationTest.h"
#include "Rules/WowWeather.h"
#include "Rules/WowEscort.h"
#include "Rules/WowHunt.h"
#include "Rules/WowJobs.h"
#include "Rules/WowLifeState.h"
#include "Rules/WowMelee.h"
#include "Rules/WowRules.h"
#include "Rules/WowShop.h"

#if WITH_DEV_AUTOMATION_TESTS

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowRulesCharacterTest, "WorldOfWarriors.Rules.Character",
	EAutomationTestFlags::EditorContext | EAutomationTestFlags::ServerContext | EAutomationTestFlags::EngineFilter)

bool FWowRulesCharacterTest::RunTest(const FString& Parameters)
{
	const Wow::Balance B;
	Wow::Character C = Wow::NewCharacter(Wow::DefaultAttributes(B), B);
	TestEqual(TEXT("creation budget: 5 each plus 6 points"), Wow::AttributeRules::TotalBudget(B), 36.0);
	TestTrue(TEXT("default spread is valid"), Wow::AttributeRules::Validate(C.Attrs, B).empty());
	TestEqual(TEXT("max health = 80 + 4 x Endurance"), Wow::Vitals::MaxHealth(C, B), 80.0 + 4.0 * C.Attr(Wow::Attr::Endurance));
	TestEqual(TEXT("max stamina = 70 + 6 x Stamina"), Wow::Vitals::MaxStamina(C, B), 70.0 + 6.0 * C.Attr(Wow::Attr::Stamina));
	TestEqual(TEXT("carry = 20 + 1.5 x Strength"), Wow::Vitals::CarryCapacity(C, B), 20.0 + 1.5 * C.Attr(Wow::Attr::Strength));
	TestEqual(TEXT("proficiency starts at 50"), C.CombatProficiency(), 50.0, 1e-9);
	TestEqual(TEXT("level 4 needs 800 xp"), Wow::Progression::XpForLevel(4, B), 800.0);
	Wow::Progression::ApplyBirthday(C, 33, B);
	TestEqual(TEXT("-1% a year after 28"), Wow::Progression::PhysicalFactor(C, B), 0.95, 1e-9);
	return true;
}

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowRulesWorldTest, "WorldOfWarriors.Rules.World",
	EAutomationTestFlags::EditorContext | EAutomationTestFlags::ServerContext | EAutomationTestFlags::EngineFilter)

bool FWowRulesWorldTest::RunTest(const FString& Parameters)
{
	const Wow::Balance B;
	const Wow::Vec3 North{0.0, 0.0, -1.0};
	TestEqual(TEXT("full headwind: -32%"), Wow::Wind::MoveFactor(North, {0.0, 17.0}, B), 0.68, 1e-9);
	TestEqual(TEXT("full tailwind: +6%"), Wow::Wind::MoveFactor(North, {0.0, -17.0}, B), 1.06, 1e-9);
	TestEqual(TEXT("sand speed"), Wow::Terrain::SpeedFactor("sand", 0.0, B), 0.86, 1e-9);
	TestEqual(TEXT("sand stamina"), Wow::Terrain::Effort("sand", 0.0, B), 1.25, 1e-9);
	TestEqual(TEXT("uphill penalty capped at 65%"), Wow::Terrain::SpeedFactor("road", 50.0, B), 0.35, 1e-9);
	Wow::Character C = Wow::NewCharacter(Wow::DefaultAttributes(B), B);
	Wow::Needs::Tick(C, 2.0, 1.0, 13.0, false, B);
	TestEqual(TEXT("water -4.4 per hour at midday"), C.Thirst, 100.0 - 8.8, 1e-9);
	return true;
}

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowRulesLifeTest, "WorldOfWarriors.Rules.Life",
	EAutomationTestFlags::EditorContext | EAutomationTestFlags::ServerContext | EAutomationTestFlags::EngineFilter)

bool FWowRulesLifeTest::RunTest(const FString& Parameters)
{
	const Wow::Balance B;
	Wow::Character C = Wow::NewCharacter(Wow::DefaultAttributes(B), B);
	C.Supplies.clear();
	// A delivery: taken, handed over once, paid under an id the same on every server.
	Wow::Jobs::Run Job;
	const Wow::Jobs::Def Parcel{"camp_to_village", "camp", "village", 120, 60.0, 3.0, 8.0};
	TestTrue(TEXT("a parcel taken"), Job.Take(C, Parcel, 10.0, 0, "job:x", B).R == Wow::Jobs::Result::Taken);
	TestTrue(TEXT("handed over in time"), Job.Deliver(C, "village", 12.0, 0).R == Wow::Jobs::Result::Delivered);
	TestTrue(TEXT("never twice"), Job.Deliver(C, "village", 12.5, 0).R == Wow::Jobs::Result::None);
	// (The value the rules outside Unreal give: the same hash on every compiler.)
	TestEqual(TEXT("the pay id is the same everywhere"), FString(UTF8_TO_TCHAR(Wow::Jobs::PayId("c", 1, 0).c_str())), FString(TEXT("job:cdd4cb01fc597ddf")));
	// A stall: bread handed over; a sale takes the goods off.
	Wow::Shop::Offer Bread{"camp_bread", "camp", "item.bread", 2, 15};
	Wow::Shop::Hand(C, Bread);
	TestEqual(TEXT("bought: two breads"), C.Supplies["item.bread"], 2);
	Wow::Shop::Offer Buys{"camp_buys_bread", "camp", "item.bread", 2, 10, true};
	TestTrue(TEXT("sold: off the body"), Wow::Shop::TakeForSale(C, Buys) && C.Supplies.count("item.bread") == 0);
	// Hunting: a gazelle runs from a standing soldier at 30 m, not from a crouching one.
	Wow::Hunt::AnimalDef Gazelle;
	Gazelle.Id = "gazelle";
	Wow::Hunt::Animal A(Gazelle, {0.0, 0.0, 0.0}, 1);
	A.Step(0.1, {0.0, 0.0, 0.0}, {{{30.0, 0.0, 0.0}, Wow::Movement::Crouch}}, false, {});
	TestTrue(TEXT("a crouching hunter unseen at 30 m"), A.GetMood() != Wow::Hunt::Mood::Flee);
	A.Step(0.1, {0.0, 0.0, 0.0}, {{{30.0, 0.0, 0.0}, Wow::Movement::Stand}}, false, {});
	TestTrue(TEXT("a standing one: it runs"), A.GetMood() == Wow::Hunt::Mood::Flee);
	// An escort waits for its escort.
	Wow::Escort::Run E;
	Wow::Escort::Def Caravan;
	Caravan.Id = "camp_to_oasis";
	Caravan.Route = "camp_oasis";
	E.Start(Caravan, 300.0, 0, B);
	E.Step(1.0, 80.0, 0, true, 0);
	TestEqual(TEXT("the escort behind: the caravan waits"), E.Along(), 0.0);
	// The state between servers reads back.
	Wow::LifeSave::State S;
	S.Health = 70.0;
	S.Daily = {{"palm_1", 3}};
	Wow::LifeSave::State Back;
	TestTrue(TEXT("life state round trip"), Wow::LifeSave::Read(Wow::LifeSave::Write(S), Back) && Back.Health == 70.0 && Back.Daily.size() == 1);
	// Fists: the prototype's formula at 18 with skill 50.
	const double Str = C.Attr(Wow::Attr::Strength);
	TestEqual(TEXT("fist damage"), Wow::Melee::Damage(C, B), 14.0 * (1.0 + (Str - 5.0) * 0.05) * (0.8 + 50.0 / 250.0), 1e-9);
	// The aim: a master marksman's cone is three quarters of the weapon's.
	TestEqual(TEXT("aim factor at Marksmanship 100"), Wow::Vitals::AimFactor(100.0, 5.0, 0.0, B), 0.75, 1e-9);
	// The sun at midday, the moon's light at midnight (from above).
	const Wow::Weather::SunAt Noon = Wow::Weather::Sun((B.NightEndHour + B.NightStartHour) * 0.5, 0.0, B);
	const Wow::Weather::SunAt Night = Wow::Weather::Sun(0.25, 0.0, B);
	TestTrue(TEXT("the sun high at midday, the moon above at midnight"), Noon.Elevation > 60.0 && Night.bMoon && Night.Elevation > 0.0);
	// Aging by the world calendar: a year in WorldDaysPerYear days.
	Wow::Character Old = C;
	Old.StartDay = 1000;
	TestEqual(TEXT("a year on"), Wow::Progression::AgeOnDay(Old, 1000 + B.WorldDaysPerYear, B), B.StartAge + 1);
	// The ground and the wind: sand into a full gale.
	const Wow::Going G = Wow::GoingFor("sand", 0.0, {0.0, 0.0, -1.0}, {0.0, B.WindMaxSpeed}, B);
	TestEqual(TEXT("sand into a gale"), G.Speed, 0.86 * (1.0 - B.WindHeadwindMaxPenalty), 1e-9);
	return true;
}

#endif
