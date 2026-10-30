// Which sound plays when: steps each stride by speed, the right recording for the ground, our own
// steps quieter, a landing thump, close and far shots, a crack only for a bullet passing the ear.
#include "../Source/WorldOfWarriors/Rules/WowSound.h"
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "harness.h"

#include <cmath>

using namespace Wow;
using namespace Wow::Sound;

namespace
{
// Steps heard walking 30 m at `Speed` m/s, updated at 60 Hz.
int StepsOver30m(double Speed, int Stance = 0, bool bSprint = false)
{
	Strider S;
	int Steps = 0;
	Vec3 P{};
	const Vec3 V{0.0, 0.0, -Speed};
	for (double Walked = 0.0; Walked <= 30.0; Walked += Speed / 60.0)
	{
		Steps += S.Update(P, V, true, true, Stance, bSprint, Ground::Hard, false).bStep ? 1 : 0;
		P = P + V * (1.0 / 60.0);
	}
	return Steps;
}
}

TEST(sound_steps_by_stride)
{
	// 0.7 m + 0.08 m per m/s: a walk at 1.5 m/s is a step each 0.82 m, a sprint at 6.5 m/s each 1.22 m.
	Near(StrideLength(1.5), 0.82, "walking stride", 1e-12);
	Near(StrideLength(6.5), 1.22, "sprinting stride", 1e-12);
	const int Walk = StepsOver30m(1.5);
	const int Sprint = StepsOver30m(6.5, 0, true);
	Check(Walk >= 35 && Walk <= 37, "30 m walked: about 36 steps");
	Check(Sprint >= 23 && Sprint <= 25, "30 m sprinted: about 24 (longer strides)");
	Strider S;
	S.Update({}, {}, true, true, 0, false, Ground::Hard, false);
	Check(!S.Update({5.0, 0.0, 0.0}, {}, true, true, 0, false, Ground::Hard, false).bStep, "a teleport is no step");
	Strider Dead;
	Dead.Update({}, {}, true, false, 0, false, Ground::Hard, false);
	Check(!Dead.Update({0.9, 0.0, 0.0}, {1.0, 0.0, 0.0}, true, false, 0, false, Ground::Hard, false).bStep, "the dead make no steps");
}

TEST(sound_step_loudness_and_ground)
{
	Near(StepVolumeDb(0, true, false), 2.0, "sprinting: loud", 1e-12);
	Near(StepVolumeDb(0, false, false), -3.0, "running", 1e-12);
	Near(StepVolumeDb(1, false, false), -8.0, "crouched", 1e-12);
	Near(StepVolumeDb(2, false, false), -14.0, "prone", 1e-12);
	Near(StepVolumeDb(0, false, true), -21.0, "our own: well under the others'", 1e-12);
	Check(GroundFor("road", false) == Ground::Hard && GroundFor("rock", false) == Ground::Hard && GroundFor("gravel", false) == Ground::Hard,
		"boots on hard ground");
	Check(GroundFor("sand", false) == Ground::Soft && GroundFor("grass", false) == Ground::Soft, "a crunch on sand and grass");
	Check(GroundFor("sand", true) == Ground::Indoor, "tile indoors");
	Eq(StepKey(Ground::Hard, 3), "footstep_boots_003", "boots take 3");
	Eq(StepKey(Ground::Soft, 12), "footstep_gravel_002", "gravel takes wrap (ten of them)");
	Eq(StepKey(Ground::Indoor, -1), "footstep_tile_008", "any take");
}

TEST(sound_landing_and_dust)
{
	Strider S;
	S.Update({0.0, 3.0, 0.0}, {}, false, true, 0, false, Ground::Soft, false);
	S.Update({0.0, 1.0, 0.0}, {0.0, -7.0, 0.0}, false, true, 0, false, Ground::Soft, false);
	const Step L = S.Update({0.0, 0.0, 0.0}, {}, true, true, 0, false, Ground::Soft, false);
	Check(L.bStep && L.bLanding, "a fall of 7 m/s lands with a thump");
	Near(L.Dust, 7.0 / 6.0, "and a cloud in the sand", 1e-12);
	Strider Small;
	Small.Update({}, {}, false, true, 0, false, Ground::Hard, false);
	Small.Update({}, {0.0, -2.0, 0.0}, false, true, 0, false, Ground::Hard, false);
	Check(!Small.Update({}, {}, true, true, 0, false, Ground::Hard, false).bLanding, "a little hop does not");
	// Running in sand kicks dust; on the road it does not.
	auto DustAt = [](Ground G, bool bSprint) {
		Strider R;
		double D = 0.0;
		Vec3 P{};
		for (int I = 0; I < 120; ++I)
		{
			D = std::max(D, R.Update(P, {6.0, 0.0, 0.0}, true, true, 0, bSprint, G, false).Dust);
			P.X += 0.1;
		}
		return D;
	};
	Near(DustAt(Ground::Soft, true), 0.75, "sprinting in sand", 1e-12);
	Near(DustAt(Ground::Soft, false), 0.5, "running in sand", 1e-12);
	Check(DustAt(Ground::Hard, true) == 0.0, "none on the road");
}

TEST(sound_shots_and_cracks)
{
	Eq(GunshotKey("rifle", 10.0, false), "rifle_close", "near: close");
	Eq(GunshotKey("rifle", 60.0, false), "rifle_far", "beyond 45 m: far");
	Eq(GunshotKey("sniper", 300.0, true), "sniper_close", "our own: always close");
	Eq(GunshotKey(WeaponData::Rifle().SoundKind(), 1.0, false), "rifle_close", "a weapon without a sound uses its id");
	Near(Delay(343.0), 1.0, "343 m: heard a second later", 1e-12);
	Check(Delay(0.0) == 0.0 && Delay(-3.0) == 0.0, "none at the ear");
	Vec3 W;
	Check(NearMiss({0.0, 1.6, 0.0}, {0.0, 1.6, -100.0}, {1.0, 1.6, -40.0}, W) && std::fabs(W.Z + 40.0) < 1e-9, "a bullet 1 m away cracks where it passed");
	Check(!NearMiss({0.0, 1.6, 0.0}, {0.0, 1.6, -100.0}, {4.0, 1.6, -40.0}, W), "4 m away: no crack");
	Check(!NearMiss({0.0, 1.6, 0.0}, {0.0, 1.6, -100.0}, {0.0, 1.6, 0.5}, W), "not the shooter's own ear");
	Check(!NearMiss({0.0, 1.6, 0.0}, {0.0, 1.6, -40.0}, {0.0, 1.6, -40.0}, W), "not one that ends at the ear (a hit)");
	Eq(CrackKey(0), "crack_1", "cracks 1-3");
	Eq(CrackKey(5), "crack_3", "wrapped");
}

TEST(sound_wind_and_the_place)
{
	Near(EnclosureOf(false, 8), 0.0, "no roof: open, whatever the walls");
	Near(EnclosureOf(true, 3), 0.35, "a roof and open sides: covered");
	Near(EnclosureOf(true, WallsRound), 1.0, "a roof and walls round: inside");
	Near(WindDb(0.0, 0.75, 0.0), -8.0, "the open in a fair wind: the test bed's -8 dB");
	Check(WindDb(1.0, 0.75, 0.0) < WindDb(0.35, 0.75, 0.0) && WindDb(0.35, 0.75, 0.0) < WindDb(0.0, 0.75, 0.0), "walls muffle it");
	Check(WindDb(0.0, 0.0, 0.0) < WindDb(0.0, 1.0, 0.0), "a gale is louder than a calm");
	Near(WindDb(0.0, 1.0, 1.0) - WindDb(0.0, 1.0, 0.0), 4.0, "a sandstorm louder still");
	Check(std::isfinite(WindDb(std::nan(""), std::nan(""), std::nan(""))), "no numbers: a number");
}
