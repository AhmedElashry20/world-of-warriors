// Loot in a combat operation (the test bed's pickups): taking, what is left behind, walking over
// things, what a fallen soldier leaves, and the start-of-round spread.
#include "../Source/WorldOfWarriors/Rules/WowLoot.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Loot;

namespace
{
std::vector<WeaponData> Catalog()
{
	return {WeaponData::Rifle(), WeaponData::Pistol(), WeaponData::Marksman(), WeaponData::Shotgun()};
}
}

TEST(loot_guns)
{
	Loadout L(Catalog());
	Armour A;
	const Item Shotgun{Kind::Gun, 3, 4, 9, 100.0, 1};
	Check(WantsAuto(L, A, Shotgun), "a free second slot: walking over a shotgun takes it");
	TakeResult R = Take(L, A, Shotgun, false);
	Check(R.bTaken && R.Left.empty() && L.Primary2 == 3, "taken, nothing left behind");
	const Item Dmr{Kind::Gun, 2, 10, 20, 100.0, 1};
	Check(!WantsAuto(L, A, Dmr), "both slots full: not by walking over it");
	Check(!Take(L, A, Dmr, false).bTaken, "so it stays");
	R = Take(L, A, Dmr, true);
	Check(R.bTaken && R.Left.size() == 1 && R.Left[0].Index == 3 && R.Left[0].Ammo == 4, "with USE: swapped, the shotgun left with its shells");
	Check(!WantsAuto(L, A, {Kind::Gun, 1, 15, 60, 100.0, 1}), "a pistol is not a long gun");
	L.Weapons[2].Ammo = 0;
	L.Weapons[2].Reserve = 0;
	R = Take(L, A, {Kind::Gun, 3, 6, 6, 100.0, 1}, true);
	Check(R.bTaken && R.Left.empty(), "an emptied gun swapped out is not left lying about");
}

TEST(loot_ammo)
{
	Loadout L(Catalog());
	Armour A;
	L.Weapons[0].Reserve = 30;
	const Item Box{Kind::Ammo, -1, 0, 0, 100.0, 1};
	Check(WantsAuto(L, A, Box) && Take(L, A, Box, false).bTaken, "an ammo box is picked up by walking over it");
	Check(L.Weapons[0].Reserve == 30 + 3 * 30, "three magazines of the rifle");
	Check(!WantsAuto(L, A, Box), "full: left for someone else");
	L.StripPrimary();
	L.Weapons[0].Reserve = 0;
	Check(!WantsAuto(L, A, Box), "nothing to load it into: left");
}

TEST(loot_armour)
{
	Loadout L(Catalog());
	Armour A;
	A.Vest = 40.0;
	Check(WantsAuto(L, A, {Kind::Vest, -1, 0, 0, 100.0, 1}), "a better vest is put on by walking over it");
	const TakeResult R = Take(L, A, {Kind::Vest, -1, 0, 0, 100.0, 1}, false);
	Check(R.bTaken && A.Vest == 100.0, "on");
	Check(R.Left.size() == 1 && R.Left[0].What == Kind::Vest && R.Left[0].Condition == 40.0, "the worn one left on the ground as it was");
	Check(!WantsAuto(L, A, {Kind::Vest, -1, 0, 0, 60.0, 1}) && !Take(L, A, {Kind::Vest, -1, 0, 0, 60.0, 1}, true).bTaken, "a worse one: not even with USE");
	Check(Take(L, A, {Kind::Helmet, -1, 0, 0, 100.0, 1}, false).bTaken && A.Helmet == 100.0, "a helmet onto a bare head");
}

TEST(loot_meds_and_throwables)
{
	Loadout L(Catalog());
	Armour A;
	L.Bandages = Loadout::MaxBandages - 1;
	TakeResult R = Take(L, A, {Kind::Bandage, -1, 0, 0, 100.0, 3}, false);
	Check(R.bTaken && L.Bandages == Loadout::MaxBandages, "a roll of three into a pack with room for one");
	Check(R.Left.size() == 1 && R.Left[0].Count == 2, "the other two stay on the ground");
	Check(!WantsAuto(L, A, {Kind::Bandage, -1, 0, 0, 100.0, 3}), "full: walking over them does nothing");
	L.GrenadeCount = 0;
	Check(Take(L, A, {Kind::Grenade, -1, 0, 0, 100.0, 1}, false).bTaken && L.GrenadeCount == 1, "a grenade");
	L.FlashCount = Loadout::MaxFlashes;
	Check(!Take(L, A, {Kind::Flash, -1, 0, 0, 100.0, 1}, true).bTaken, "no room for another stun grenade");
}

TEST(loot_death_drop)
{
	Loadout L(Catalog());
	Armour A;
	A.Vest = 52.0;
	L.Take(3, 2, 10);
	L.Kits = 1;
	const std::vector<Item> Drop = DeathDrop(L, A);
	int Guns = 0;
	bool bVest = false;
	bool bKit = false;
	for (const Item& I : Drop)
	{
		Guns += I.What == Kind::Gun ? 1 : 0;
		bVest = bVest || (I.What == Kind::Vest && I.Condition == 52.0);
		bKit = bKit || (I.What == Kind::Kit && I.Count == 1);
	}
	Check(Guns == 3, "the rifle, the shotgun and the pistol, with their rounds");
	Check(bVest && bKit, "the worn vest and the kit");
	Loadout Empty(Catalog());
	Empty.StripPrimary();
	Empty.Weapons[1].Ammo = 0;
	Empty.Weapons[1].Reserve = 0;
	Empty.GrenadeCount = 0;
	Empty.SmokeCount = 0;
	Empty.FlashCount = 0;
	Check(DeathDrop(Empty, Armour()).empty(), "nothing worth leaving: nothing left");
}

TEST(loot_roll_spread)
{
	Math::Random R(104729);
	int Counts[12] = {};
	int Levels[4] = {};
	const int N = 20000;
	for (int I = 0; I < N; ++I)
	{
		const Item It = Roll(R, {0, 2, 3}, Catalog());
		++Counts[static_cast<int>(It.What)];
		if (It.What == Kind::Gun)
		{
			Check(It.Index != 1 && It.Ammo == Catalog()[static_cast<size_t>(It.Index)].Magazine && It.Reserve == It.Ammo * 2, "a long gun with a magazine and two spare");
		}
		if (It.What == Kind::Vest || It.What == Kind::Helmet || It.What == Kind::Backpack)
		{
			Check(It.Level >= 1 && It.Level <= 3, "a level 1..3");
			++Levels[It.Level];
		}
	}
	auto Share = [&](Kind K) { return Counts[static_cast<int>(K)] / static_cast<double>(N); };
	Near(Share(Kind::Vest), 0.10, "10% vests", 0.015);
	Near(Share(Kind::Helmet), 0.10, "10% helmets", 0.015);
	Near(Share(Kind::Backpack), 0.06, "6% backpacks", 0.015);
	Near(Share(Kind::Kit), 0.04, "4% kits", 0.015);
	Near(Share(Kind::Syringe), 0.02, "2% syringes", 0.01);
	Near(Share(Kind::Pills), 0.04, "4% pills", 0.015);
	Near(Share(Kind::Bandage), 0.06, "6% bandages", 0.015);
	Near(Share(Kind::Ammo), 0.09, "9% ammo", 0.015);
	Near(Share(Kind::Grenade) + Share(Kind::Smoke) + Share(Kind::Flash), 0.10, "10% grenades of the three kinds", 0.015);
	Near(Share(Kind::Gun), 0.39, "the rest guns", 0.02);
	const double Leveled = Levels[1] + Levels[2] + Levels[3];
	Near(Levels[1] / Leveled, 0.55, "55% of the gear level 1", 0.03);
	Near(Levels[3] / Leveled, 0.12, "12% level 3 (rare)", 0.03);
}

// The owner (Nov 1): vests, helmets and backpacks in three levels, from the weakest to the
// strongest (the test bed's NetPlayer.VEST_SHARES, Loadout.PACK_EXTRA).
TEST(loot_gear_levels)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol(), WeaponData::Marksman()});
	Armour A;
	Item V1;
	V1.What = Kind::Vest;
	V1.Level = 1;
	Check(Take(L, A, V1, false).bTaken && A.VestLevel == 1 && A.Vest == 100.0, "a level-1 vest put on");
	Near(A.Absorb(20.0, false, true), 15.0, "level 1: 25% off a body hit");
	Near(A.Vest, 85.0, "worn by 15");
	Item V3 = V1;
	V3.Level = 3;
	V3.Condition = 40.0;
	const TakeResult Up = Take(L, A, V3, false);
	Check(Up.bTaken && A.VestLevel == 3 && A.Vest == 40.0, "a level-3 one, however worn, is taken over a level 1");
	Check(Up.Left.size() == 1 && Up.Left[0].Level == 1 && Up.Left[0].Condition == 85.0, "the level 1 is left, as worn as it was");
	Check(!Take(L, A, V1, false).bTaken && !WantsAuto(L, A, V1), "a level 1 is not taken over a level 3");
	Near(A.Absorb(20.0, false, true), 10.0, "level 3: 50% off");
	Item V3New = V3;
	V3New.Condition = 100.0;
	Check(WantsAuto(L, A, V3New), "the same level in better condition: taken");
	A.Vest = 5.0;
	A.Absorb(20.0, false, true);
	Check(A.Vest == 0.0 && A.VestLevel == 0, "worn out: gone");
	Item H3;
	H3.What = Kind::Helmet;
	H3.Level = 3;
	Take(L, A, H3, false);
	Near(A.Absorb(20.0, true, true), 11.0, "a level-3 helmet: 45% off a headshot");
	Near(A.Helmet, 82.0, "worn by 18");
	// Before the levels (a Life-mode kit): read as level 2, PROJECT_NOTES.md's 35%.
	Armour Old;
	Old.Vest = 100.0;
	Near(Old.Absorb(20.0, false, true), 13.0, "no level: the standard vest");
	// Backpacks.
	const int Bare = L.MaxOf("bandages");
	Item P2;
	P2.What = Kind::Backpack;
	P2.Level = 2;
	Check(Take(L, A, P2, false).bTaken && L.Backpack == 2 && L.MaxOf("bandages") > Bare, "a level-2 backpack carries more");
	Item P1 = P2;
	P1.Level = 1;
	Check(!WantsAuto(L, A, P1) && !Take(L, A, P1, true).bTaken, "a smaller one is not taken");
	Item P3 = P2;
	P3.Level = 3;
	const TakeResult Big = Take(L, A, P3, true);
	Check(Big.bTaken && L.Backpack == 3 && Big.Left.size() == 1 && Big.Left[0].What == Kind::Backpack && Big.Left[0].Level == 2, "a bigger one: the old one left");
	L.Bandages = 0;
	Item Rolls;
	Rolls.What = Kind::Bandage;
	Rolls.Count = 50;
	const TakeResult Many = Take(L, A, Rolls, true);
	Check(L.Bandages == Loadout::MaxBandages + 15 && Many.Left.size() == 1 && Many.Left[0].Count == 50 - L.Bandages, "a large backpack: 15 more bandages, the rest left");
	L.Syringes = 1;
	L.Pills = 3;
	const std::vector<Item> Fallen = DeathDrop(L, A);
	int Found = 0;
	for (const Item& I : Fallen)
	{
		Found += (I.What == Kind::Backpack && I.Level == 3) + (I.What == Kind::Helmet && I.Level == 3) + (I.What == Kind::Syringe && I.Count == 1)
			+ (I.What == Kind::Pills && I.Count == 3);
	}
	Check(Found == 4, "a fallen soldier leaves the backpack and helmet with their levels, the syringe and the pills");
}

TEST(loot_auto_pickup_keeps_the_load)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol(), WeaponData::Marksman()});
	Armour A;
	Loot::Item Gun;
	Gun.What = Loot::Kind::Gun;
	Gun.Index = 2;
	Gun.Ammo = 10;
	Gun.Reserve = 30;
	Check(Loot::WantsAuto(L, A, Gun), "room enough: walked over, taken");
	Check(!Loot::WantsAuto(L, A, Gun, 4.0), "it would overload: left (USE still takes it)");
	Check(Loot::WantsAuto(L, A, Gun, 4.6 + 0.025 * 40 + 0.01), "just fits");
	Loot::Item Vest;
	Vest.What = Loot::Kind::Vest;
	Vest.Condition = 80.0;
	Check(!Loot::WantsAuto(L, A, Vest, 2.0) && Loot::WantsAuto(L, A, Vest, 7.0), "a first vest only with room for it");
	A.Vest = 20.0;
	Check(Loot::WantsAuto(L, A, Vest, 0.0), "a better one for the one worn: no heavier");
	Check(!Loot::WantsAuto(L, A, Gun, std::nan("")), "no number: nothing heavy");
}
