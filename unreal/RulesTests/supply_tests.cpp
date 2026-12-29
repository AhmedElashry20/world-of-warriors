// The supply drop (Rules/WowSupply.h).
#include "../Source/WorldOfWarriors/Rules/WowSupply.h"
#include "harness.h"

using namespace Wow;

TEST(supply_comes_down_on_its_mark)
{
	const Vec3 Mark{12.0, 1.0, -40.0};
	const Vec2 Wind{4.0, -2.0};
	const Vec3 Landed = Supply::At(Mark, Wind, 0.0);
	Check((Landed - Mark).Length() < 1e-9, "on the ground at its place");
	const Vec3 Let = Supply::At(Mark, Wind, Supply::Down());
	Check(std::abs(Let.Y - Mark.Y - Supply::High) < 1e-6, "from its height");
	Check(Let.X < Mark.X && Let.Z > Mark.Z, "let go upwind of it");
	Check(Supply::Down() > 25.0 && Supply::Down() < 60.0, "long enough to be seen and gone for");
}

TEST(supply_at_the_first_closing_and_the_third)
{
	Supply::Calls C;
	int Came = 0;
	std::vector<int> At;
	for (int Closing = 0; Closing < 5; ++Closing)
	{
		Check(!C.Due(false), "never while the circle waits");
		for (int Tick = 0; Tick < 20; ++Tick)
		{
			if (C.Due(true))
			{
				++Came;
				At.push_back(Closing);
			}
		}
	}
	Check(Came == 2 && At[0] == 0 && At[1] == 2, "twice a round");
}

TEST(supply_smoke_stands_and_goes)
{
	Check(Supply::Smoke(0.0) == 0.0 && Supply::Smoke(Supply::SmokeGrows) == 1.0, "grows");
	Check(Supply::Smoke(60.0) == 1.0, "stands");
	Check(Supply::Smoke(Supply::SmokeFor + Supply::SmokeFades) == 0.0, "goes");
}

TEST(supply_holds_the_best_there_is)
{
	std::vector<WeaponData> Catalog(5);
	const char* Kinds[5] = {"pistol", "assault_rifle", "sniper", "lmg", "sniper"};
	const double Range[5] = {60.0, 300.0, 800.0, 500.0, 700.0};
	for (size_t I = 0; I < 5; ++I)
	{
		Catalog[I].Category = Kinds[I];
		Catalog[I].MaxRange = Range[I];
	}
	for (uint64_t Seed = 1; Seed < 40; ++Seed)
	{
		Math::Random R(Seed);
		const std::vector<Loot::Item> In = Supply::Contents(R, {1, 2, 3, 4}, Catalog);
		std::vector<std::string> Guns;
		bool bVest = false;
		for (const Loot::Item& I : In)
		{
			if (I.What == Loot::Kind::Gun)
			{
				Guns.push_back(Catalog[static_cast<size_t>(I.Index)].Category);
				Check(I.Ammo == Catalog[static_cast<size_t>(I.Index)].Magazine, "loaded, no more than its magazine");
			}
			bVest = bVest || (I.What == Loot::Kind::Vest && I.Level == 3);
		}
		Check(Guns.size() == 2 && Guns[0] != Guns[1], "two long guns, no two of a kind");
		Check(bVest, "the best vest");
	}
	Math::Random R(3);
	Check(Supply::Contents(R, {}, Catalog).size() == 6, "without guns the rest is there");
}
