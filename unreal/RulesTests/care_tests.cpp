// Bots looking after themselves, being out of breath, and steps through a floor: the test bed's
// tests/run_bot_tests.gd (bleeding, pills), tests/unit/test_rules.gd (out of breath) and
// tests/run_city_tests.gd (steps upstairs), same numbers.
#include "../Source/WorldOfWarriors/Rules/WowAi.h"
#include "../Source/WorldOfWarriors/Rules/WowSound.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Ai;

TEST(care_healing_and_wounds)
{
	Check(Care::WantsHeal(40.0, false, false, true, false, State::Patrol, 0.0), "hurt, out of sight, with a bandage: heals");
	Check(!Care::WantsHeal(70.0, false, false, true, false, State::Patrol, 0.0), "not below 60 health: no healing");
	Check(Care::WantsHeal(70.0, true, false, true, false, State::Patrol, 0.0), "bleeding at 70 health: binds it anyway");
	Check(Care::WantsHeal(95.0, false, true, true, false, State::Search, 0.0), "a hurt limb at 95 health: mends it");
	Check(!Care::WantsHeal(40.0, true, true, false, false, State::Patrol, 0.0), "nothing to heal with: nothing");
	Check(!Care::WantsHeal(40.0, false, false, true, true, State::Patrol, 0.0), "hands busy: not now");
	Check(!Care::WantsHeal(40.0, true, false, true, false, State::Combat, 1.0), "in a fight, the enemy just seen: fights on");
	Check(Care::WantsHeal(40.0, true, false, true, false, State::Combat, Care::HealHidden), "the enemy unseen for 3 s: heals");
}

TEST(care_pills)
{
	Check(Care::WantsPills(2, 0.0, false, false, 70.0, State::Patrol, 0.0), "hurt (70), pills, no energy: takes them");
	Check(!Care::WantsPills(2, 40.0, false, false, 70.0, State::Patrol, 0.0), "the energy up (40): no second");
	Check(!Care::WantsPills(0, 0.0, false, false, 70.0, State::Patrol, 0.0), "no pills: none");
	Check(!Care::WantsPills(2, 0.0, false, false, 95.0, State::Patrol, 0.0), "fit and on patrol: keeps them");
	Check(Care::WantsPills(2, 0.0, false, false, 95.0, State::Search, 0.0), "fit but searching: takes them for the fight");
	Check(!Care::WantsPills(2, 0.0, false, true, 70.0, State::Patrol, 0.0), "an enemy in sight: not now");
	Check(!Care::WantsPills(2, 0.0, true, false, 70.0, State::Patrol, 0.0), "hands busy: not now");
}

TEST(out_of_breath)
{
	Check(!Vitals::WindedAfter(false, 0.5), "rested: breathing easy");
	Check(Vitals::WindedAfter(false, 0.15), "under 20%: out of breath");
	Check(Vitals::WindedAfter(true, 0.3), "and still at 30%, catching the breath");
	Check(!Vitals::WindedAfter(true, 0.5), "back over 45%: breathing easy");
	Check(!Vitals::WindedAfter(false, 0.3), "at 30% without having run out: fine");
}

TEST(steps_through_a_floor)
{
	// A step on the upper floor (3.4 m up; its sound 0.4 m over it): the floor face stops the ray
	// 0.4 m short of the sound.
	Check(Sound::Muffled(0.4, 3.4, 1.6, 3.4), "from the room below: muffled through the floor");
	Check(!Sound::Muffled(0.4, 3.4, 5.0, 3.4), "from beside it on the same floor: the ground it stands on");
	Check(Sound::Muffled(4.0, 2.0, 1.6, 0.0), "a wall between: muffled");
	Check(!Sound::Muffled(0.3, 0.0, 1.6, 0.0), "the ground under a step in the open: plain");
}
