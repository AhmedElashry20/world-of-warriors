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
	int Counts[9] = {};
	const int N = 10000;
	for (int I = 0; I < N; ++I)
	{
		const Item It = Roll(R, {0, 2, 3}, Catalog());
		++Counts[static_cast<int>(It.What)];
		if (It.What == Kind::Gun)
		{
			Check(It.Index != 1 && It.Ammo == Catalog()[static_cast<size_t>(It.Index)].Magazine && It.Reserve == It.Ammo * 2, "a long gun with a magazine and two spare");
		}
	}
	auto Share = [&](Kind K) { return Counts[static_cast<int>(K)] / static_cast<double>(N); };
	Near(Share(Kind::Vest), 0.13, "13% vests", 0.02);
	Near(Share(Kind::Helmet), 0.13, "13% helmets", 0.02);
	Near(Share(Kind::Kit), 0.07, "7% kits", 0.02);
	Near(Share(Kind::Bandage), 0.09, "9% bandages", 0.02);
	Near(Share(Kind::Ammo), 0.10, "10% ammo", 0.02);
	Near(Share(Kind::Gun), 0.48, "the rest guns", 0.02);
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
