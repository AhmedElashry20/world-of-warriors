// Melee: the prototype's fist damage formula, the nearest target in reach and ahead, one strike per
// press and per cooldown.
#include "../Source/WorldOfWarriors/Rules/WowMelee.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Melee;

TEST(melee_damage_formula)
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	const double Str = C.Attr(Attr::Strength);
	Near(Damage(C, B), 14.0 * (1.0 + (Str - 5.0) * 0.05) * (0.8 + 50.0 / 250.0), "at 18, skill 50");
	C.Skl[static_cast<size_t>(Skill::Melee)] = 100.0;
	Check(Damage(C, B) > 14.0 * (1.0 + (Str - 5.0) * 0.05), "trained hands hit harder");
	Progression::ApplyBirthday(C, 38, B);
	Check(Damage(C, B) < 14.0 * (1.0 + (Str - 5.0) * 0.05) * 1.2, "and age takes a little back");
}

TEST(melee_pick_and_strikes)
{
	const Balance B;
	const Vec3 Me{0.0, 0.0, 0.0};
	// Facing yaw 0: -Z is ahead.
	const std::vector<Vec3> T = {{0.0, 0.0, -2.0}, {0.0, 0.0, -1.0}, {0.0, 0.0, 1.0}, {0.0, 0.0, -4.0}, {0.0, 3.0, -1.0}};
	Check(Pick(Me, 0.0, T, B) == 1, "the nearest ahead (not the one behind, not the one up a wall)");
	Check(Pick(Me, Math::Pi, T, B) == 2, "turned round: the one behind");
	Check(Pick(Me, 0.0, {{0.0, 0.0, -4.0}}, B) == -1, "out of reach");
	Check(Pick(Me, 0.0, {{1.5, 0.0, -0.5}}, B) == -1, "too far to the side");
	Check(Pick(Me, 0.0, {}, B) == -1, "nobody");
	Striker S;
	Check(S.Step(true, 0.016, B), "a press strikes");
	Check(!S.Step(true, 0.016, B), "held: not again");
	Check(!S.Step(false, 0.016, B) && !S.Step(true, 0.016, B), "pressed again within the cooldown: no");
	Check(!S.Step(false, B.FistCooldown, B) && S.Step(true, 0.016, B), "after it: yes");
}
