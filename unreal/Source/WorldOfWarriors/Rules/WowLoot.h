// World of Warriors: things on the ground in a combat operation (PUBG's loot), standard C++.
// What a soldier takes, what goes back on the ground (a swapped gun, a worn vest, what does not
// fit), what is picked up just by walking over it, what a fallen soldier leaves, and what the
// houses hold at the start. Ported from the Godot test bed's scenes/range/range.gd. Match loot
// only: lasting things (Life mode) go through the economy ledger (WowEconomy).
#pragma once

#include "WowCombat.h"
#include "WowMath.h"

#include <vector>

namespace Wow::Loot
{

enum class Kind : int { Gun, Ammo, Vest, Helmet, Bandage, Kit, Grenade, Smoke, Flash, Backpack, Syringe, Pills };

constexpr int AmmoMags = 3;       // an ammo box: three magazines of the long gun in the hands
constexpr double Reach = 1.2;     // metres: walking over it
constexpr int LootMax = 400;      // places filled at the start of a round (a district keeps some 1,100)
constexpr int LootWide = 640;     // and on the widest ground: as much again for each part more of it, to this
constexpr int BandageRoll = 3;    // bandages in a found roll
constexpr int PillPack = 2;       // pills in a found bottle
// The share of each level among the vests, helmets and backpacks found: level 1 below the first,
// level 2 below the second, the rest level 3 (the strongest are rare).
constexpr double LevelOdds[2] = {0.55, 0.88};

struct Item
{
	Kind What = Kind::Gun;
	int Index = -1;           // a gun's catalog index
	int Ammo = 0;
	int Reserve = 0;
	double Condition = 100.0; // a vest or helmet
	int Count = 1;            // bandages, kits, grenades, syringes, pills
	int Level = 2;            // a vest, a helmet or a backpack: 1..3 (2: the standard one)
};

struct TakeResult
{
	bool bTaken = false;
	std::vector<Item> Left;   // what goes back on the ground because of it
};

// What taking `I` does (`bUse`: the player pressed USE, which also swaps a gun into a full slot).
TakeResult Take(Loadout& L, Armour& A, const Item& I, bool bUse);
// Whether walking over `I` picks it up (no swap that leaves something behind, nothing useless,
// nothing heavy that would overload the body: `RoomKg` left before the carry capacity; USE still
// takes it).
bool WantsAuto(const Loadout& L, const Armour& A, const Item& I, double RoomKg = 1e9);
// Everything a fallen soldier carried that is worth leaving (guns with rounds, armour, meds, throwables).
std::vector<Item> DeathDrop(const Loadout& L, const Armour& A);
// One place's loot at the start of a round (the test bed's _place_loot): about 10 in 100 a vest,
// 10 a helmet, 6 a backpack (each of a level by LevelOdds), 4 a first-aid kit, 2 a syringe, 4
// pills, 6 bandages, 9 an ammo box, 4 a frag, 3 a smoke, 3 a stun grenade, the rest a long gun
// from `GunChoices` (catalog indices) with a magazine and two spare.
Item Roll(Math::Random& R, const std::vector<int>& GunChoices, const std::vector<WeaponData>& Catalog);

} // namespace Wow::Loot
