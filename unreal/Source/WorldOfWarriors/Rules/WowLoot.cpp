// World of Warriors: loot rules (see WowLoot.h). Standard C++ only.
#include "WowLoot.h"

#include <cmath>

#include <algorithm>

namespace Wow::Loot
{
namespace
{
	// Room for `I` among the throwables and meds (with the backpack worn), and the count field it
	// fills.
	int* CountFor(Loadout& L, Kind K, int& Max)
	{
		switch (K)
		{
		case Kind::Bandage: Max = L.MaxOf("bandages"); return &L.Bandages;
		case Kind::Kit: Max = L.MaxOf("kits"); return &L.Kits;
		case Kind::Grenade: Max = L.MaxOf("grenades"); return &L.GrenadeCount;
		case Kind::Smoke: Max = L.MaxOf("smokes"); return &L.SmokeCount;
		case Kind::Flash: Max = L.MaxOf("flashes"); return &L.FlashCount;
		case Kind::Syringe: Max = L.MaxOf("syringes"); return &L.Syringes;
		case Kind::Pills: Max = L.MaxOf("pills"); return &L.Pills;
		default: Max = 0; return nullptr;
		}
	}

	// (A level out of 1..3 is read as the standard one, 2, as Armour::LevelOf.)
	int LevelOf(const Item& I) { return Armour::LevelOf(I.Level); }

	int CountOf(const Loadout& L, Kind K, int& Max)
	{
		const int* Field = CountFor(const_cast<Loadout&>(L), K, Max);
		return Field ? *Field : -1;
	}

	// The long gun ammo goes into: the one in the hands (the second if it is that), else the first.
	int AmmoTarget(const Loadout& L)
	{
		return L.Slot == 2 && L.Primary2 >= 0 ? L.Primary2 : L.Primary;
	}

	bool AmmoFits(const Loadout& L)
	{
		const int Into = AmmoTarget(L);
		if (Into < 0)
		{
			return false;
		}
		const WeaponSim& G = L.Weapons[static_cast<size_t>(Into)];
		return (G.Ammo > 0 || G.Reserve > 0) && G.Reserve < G.Data.Reserve;
	}

	bool IsLongGun(const Loadout& L, int Index)
	{
		return Index >= 0 && Index < static_cast<int>(L.Weapons.size()) && Index != 1;
	}
}

bool WantsAuto(const Loadout& L, const Armour& A, const Item& I, double RoomKg)
{
	const double Room = std::isfinite(RoomKg) ? RoomKg : 0.0;
	switch (I.What)
	{
	case Kind::Ammo:
		return AmmoFits(L);
	case Kind::Vest:
		return Armour::Better(LevelOf(I), I.Condition, A.VestLevel, A.Vest) && (A.Vest > 0.0 || Armour::VestKg <= Room);
	case Kind::Helmet:
		return Armour::Better(LevelOf(I), I.Condition, A.HelmetLevel, A.Helmet) && (A.Helmet > 0.0 || Armour::HelmetKg <= Room);
	case Kind::Backpack:
		// A bigger one only (it weighs little more than the one worn).
		return LevelOf(I) > L.Backpack
			&& Loadout::BackpackKg[static_cast<size_t>(LevelOf(I) - 1)] - (L.Backpack > 0 ? Loadout::BackpackKg[static_cast<size_t>(L.Backpack - 1)] : 0.0) <= Room;
	case Kind::Gun:
	{
		// Only into a free slot (the first has nothing to fire, or there is no second), and not the
		// same gun as one carried: with both full, a swap needs USE. Not one that would overload.
		if (!IsLongGun(L, I.Index) || I.Index == L.Primary || I.Index == L.Primary2 || !(L.PrimaryEmpty() || L.Primary2 < 0))
		{
			return false;
		}
		const WeaponData& D = L.Weapons[static_cast<size_t>(I.Index)].Data;
		return D.WeightKg + D.RoundKg * static_cast<double>(std::max(0, I.Ammo) + std::max(0, I.Reserve)) <= Room;
	}
	default:
	{
		int Max = 0;
		const int Have = CountOf(L, I.What, Max);
		return Have >= 0 && Have < Max;
	}
	}
}

TakeResult Take(Loadout& L, Armour& A, const Item& I, bool bUse)
{
	TakeResult Out;
	if (!bUse && !WantsAuto(L, A, I))
	{
		return Out;
	}
	switch (I.What)
	{
	case Kind::Gun:
	{
		if (!IsLongGun(L, I.Index))
		{
			return Out;
		}
		const Dropped D = L.Take(I.Index, I.Ammo, I.Reserve);
		Out.bTaken = true;
		// An empty gun is not left lying about.
		if (D.Index >= 0 && D.Ammo + D.Reserve > 0)
		{
			Out.Left.push_back({Kind::Gun, D.Index, D.Ammo, D.Reserve, 100.0, 1});
		}
		return Out;
	}
	case Kind::Ammo:
	{
		if (!AmmoFits(L))
		{
			return Out;
		}
		WeaponSim& G = L.Weapons[static_cast<size_t>(AmmoTarget(L))];
		G.Reserve = std::min(G.Reserve + G.Data.Magazine * AmmoMags, G.Data.Reserve);
		Out.bTaken = true;
		return Out;
	}
	case Kind::Vest:
	case Kind::Helmet:
	{
		double& Worn = I.What == Kind::Vest ? A.Vest : A.Helmet;
		int& WornLevel = I.What == Kind::Vest ? A.VestLevel : A.HelmetLevel;
		if (!Armour::Better(LevelOf(I), I.Condition, WornLevel, Worn))
		{
			return Out;
		}
		// The worn one goes on the ground, as it is.
		if (Worn > 0.0)
		{
			Out.Left.push_back({I.What, -1, 0, 0, Worn, 1, Armour::LevelOf(WornLevel)});
		}
		Worn = std::min(I.Condition, 100.0);
		WornLevel = LevelOf(I);
		Out.bTaken = true;
		return Out;
	}
	case Kind::Backpack:
	{
		if (LevelOf(I) <= L.Backpack)
		{
			return Out;
		}
		// The one worn is left (what it held stays with the player: the new one holds more).
		if (L.Backpack > 0)
		{
			Out.Left.push_back({Kind::Backpack, -1, 0, 0, 100.0, 1, L.Backpack});
		}
		L.Backpack = LevelOf(I);
		Out.bTaken = true;
		return Out;
	}
	default:
	{
		int Max = 0;
		int* Have = CountFor(L, I.What, Max);
		if (!Have || *Have >= Max || I.Count <= 0)
		{
			return Out;
		}
		const int Fits = std::min(I.Count, Max - *Have);
		*Have += Fits;
		if (Fits < I.Count)
		{
			Item Rest = I;
			Rest.Count = I.Count - Fits;
			Out.Left.push_back(Rest);
		}
		Out.bTaken = true;
		return Out;
	}
	}
}

std::vector<Item> DeathDrop(const Loadout& L, const Armour& A)
{
	std::vector<Item> Out;
	const int Pistol = L.Weapons.size() > 1 ? 1 : -1;
	for (const int Index : {L.Primary, L.Primary2 != L.Primary ? L.Primary2 : -1, Pistol != L.Primary ? Pistol : -1})
	{
		if (Index < 0)
		{
			continue;
		}
		const WeaponSim& G = L.Weapons[static_cast<size_t>(Index)];
		if (G.Ammo + G.Reserve > 0)
		{
			Out.push_back({Kind::Gun, Index, G.Ammo, G.Reserve, 100.0, 1});
		}
	}
	if (A.Vest > 0.0)
	{
		Out.push_back({Kind::Vest, -1, 0, 0, A.Vest, 1, Armour::LevelOf(A.VestLevel)});
	}
	if (A.Helmet > 0.0)
	{
		Out.push_back({Kind::Helmet, -1, 0, 0, A.Helmet, 1, Armour::LevelOf(A.HelmetLevel)});
	}
	if (L.Backpack > 0)
	{
		Out.push_back({Kind::Backpack, -1, 0, 0, 100.0, 1, L.Backpack});
	}
	const std::pair<Kind, int> Counts[] = {{Kind::Bandage, L.Bandages}, {Kind::Kit, L.Kits}, {Kind::Grenade, L.GrenadeCount},
		{Kind::Smoke, L.SmokeCount}, {Kind::Flash, L.FlashCount}, {Kind::Syringe, L.Syringes}, {Kind::Pills, L.Pills}};
	for (const auto& [K, N] : Counts)
	{
		if (N > 0)
		{
			Out.push_back({K, -1, 0, 0, 100.0, N});
		}
	}
	return Out;
}

Item Roll(Math::Random& R, const std::vector<int>& GunChoices, const std::vector<WeaponData>& Catalog)
{
	const double Roll = R.Unit();
	struct Share
	{
		double Below;
		Kind What;
		int Count;
	};
	static constexpr Share Shares[] = {
		{0.10, Kind::Vest, 1}, {0.20, Kind::Helmet, 1}, {0.26, Kind::Backpack, 1}, {0.30, Kind::Kit, 1}, {0.32, Kind::Syringe, 1},
		{0.36, Kind::Pills, PillPack}, {0.42, Kind::Bandage, BandageRoll}, {0.51, Kind::Ammo, 1}, {0.55, Kind::Grenade, 1},
		{0.58, Kind::Smoke, 1}, {0.61, Kind::Flash, 1},
	};
	for (const Share& S : Shares)
	{
		if (Roll < S.Below)
		{
			Item Out{S.What, -1, 0, 0, 100.0, S.Count, 1};
			if (S.What == Kind::Vest || S.What == Kind::Helmet || S.What == Kind::Backpack)
			{
				const double L = R.Unit();
				Out.Level = L < LevelOdds[0] ? 1 : (L < LevelOdds[1] ? 2 : 3);
			}
			return Out;
		}
	}
	if (GunChoices.empty())
	{
		return {Kind::Ammo, -1, 0, 0, 100.0, 1};
	}
	const int Index = GunChoices[static_cast<size_t>(R.Next() % GunChoices.size())];
	const int Mag = Index >= 0 && Index < static_cast<int>(Catalog.size()) ? Catalog[static_cast<size_t>(Index)].Magazine : 0;
	return {Kind::Gun, Index, Mag, Mag * 2, 100.0, 1};
}

} // namespace Wow::Loot
