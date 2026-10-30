// The game rules' numbers checked inside Unreal (Session Frontend > Automation, or
//   UnrealEditor-Cmd WorldOfWarriors.uproject -ExecCmds="Automation RunTests WorldOfWarriors.Rules; Quit" -unattended -nullrhi
// ). The full set runs outside Unreal in unreal/RulesTests; these are the headline numbers of
// CLAUDE.md section 4, so a mistake in the Unreal build (wrong file, wrong flags) shows here too.
// Not compiled yet: no machine here runs Unreal (docs/UNREAL_SETUP.md).

#include "Misc/AutomationTest.h"
#include "Rules/WowRules.h"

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

#endif
