// World of Warriors: loot rules (see WowLoot.h). Standard C++ only.
#include "WowLoot.h"

#include <cmath>

#include <algorithm>

namespace Wow::Loot
{
namespace
{
	// Room for `I` among the throwables and meds, and the count field it fills.
	int* CountFor(Loadout& L, Kind K, int& Max)
	{
		switch (K)
		{
		case Kind::Bandage: Max = Loadout::MaxBandages; return &L.Bandages;
		case Kind::Kit: Max = Loadout::MaxKits; return &L.Kits;
		case Kind::Grenade: Max = Loadout::MaxGrenades; return &L.GrenadeCount;
		case Kind::Smoke: Max = Loadout::MaxSmokes; return &L.SmokeCount;
		case Kind::Flash: Max = Loadout::MaxFlashes; return &L.FlashCount;
		default: Max = 0; return nullptr;
		}
	}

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
		return I.Condition > A.Vest && (A.Vest > 0.0 || Armour::VestKg <= Room);
	case Kind::Helmet:
		return I.Condition > A.Helmet && (A.Helmet > 0.0 || Armour::HelmetKg <= Room);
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
		if (I.Condition <= Worn)
		{
			return Out;
		}
		// The worn one goes on the ground, as it is.
		if (Worn > 0.0)
		{
			Out.Left.push_back({I.What, -1, 0, 0, Worn, 1});
		}
		Worn = std::min(I.Condition, 100.0);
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
		Out.push_back({Kind::Vest, -1, 0, 0, A.Vest, 1});
	}
	if (A.Helmet > 0.0)
	{
		Out.push_back({Kind::Helmet, -1, 0, 0, A.Helmet, 1});
	}
	const std::pair<Kind, int> Counts[] = {{Kind::Bandage, L.Bandages}, {Kind::Kit, L.Kits}, {Kind::Grenade, L.GrenadeCount},
		{Kind::Smoke, L.SmokeCount}, {Kind::Flash, L.FlashCount}};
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
	if (Roll < 0.13)
	{
		return {Kind::Vest, -1, 0, 0, 100.0, 1};
	}
	if (Roll < 0.26)
	{
		return {Kind::Helmet, -1, 0, 0, 100.0, 1};
	}
	if (Roll < 0.33)
	{
		return {Kind::Kit, -1, 0, 0, 100.0, 1};
	}
	if (Roll < 0.42)
	{
		return {Kind::Bandage, -1, 0, 0, 100.0, BandageRoll};
	}
	if (Roll < 0.52 || GunChoices.empty())
	{
		return {Kind::Ammo, -1, 0, 0, 100.0, 1};
	}
	const int Index = GunChoices[static_cast<size_t>(R.Next() % GunChoices.size())];
	const int Mag = Index >= 0 && Index < static_cast<int>(Catalog.size()) ? Catalog[static_cast<size_t>(Index)].Magazine : 0;
	return {Kind::Gun, Index, Mag, Mag * 2, 100.0, 1};
}

} // namespace Wow::Loot
