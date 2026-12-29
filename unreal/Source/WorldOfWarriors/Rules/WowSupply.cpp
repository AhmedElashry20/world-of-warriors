#include "WowSupply.h"

#include <algorithm>

namespace Wow::Supply
{

Vec3 At(const Vec3& Ground, const Vec2& Wind, double Left)
{
	const double T = std::max(0.0, Left);
	return {Ground.X - Wind.X * Drift * T, Ground.Y + Fall * T, Ground.Z - Wind.Y * Drift * T};
}

double Smoke(double Since)
{
	if (Since <= 0.0 || Since >= SmokeFor + SmokeFades)
	{
		return 0.0;
	}
	return Since < SmokeGrows ? Since / SmokeGrows : std::min(1.0, (SmokeFor + SmokeFades - Since) / SmokeFades);
}

bool Calls::Due(bool bCloses)
{
	const bool bBegins = bCloses && !bWas;
	bWas = bCloses;
	if (!bBegins)
	{
		return false;
	}
	++Closings;
	return Closings == 1 || Closings == 3;
}

std::vector<Loot::Item> Contents(Math::Random& R, const std::vector<int>& GunChoices, const std::vector<WeaponData>& Catalog)
{
	std::vector<Loot::Item> Out;
	std::vector<int> Best;
	for (const int G : GunChoices)
	{
		if (G >= 0 && G < static_cast<int>(Catalog.size()))
		{
			Best.push_back(G);
		}
	}
	// A hit's harm times how far it carries: the marksman's rifles and the machine guns come first.
	const auto Worth = [&](int G) {
		const WeaponData& W = Catalog[static_cast<size_t>(G)];
		return W.Damage * static_cast<double>(W.Pellets) * W.MaxRange * (W.Category == "shotgun" ? 0.3 : 1.0);
	};
	std::stable_sort(Best.begin(), Best.end(), [&](int A, int B) { return Worth(A) > Worth(B); });
	std::vector<std::string> Had;
	for (size_t From = 0; From < Best.size() && Out.size() < 2; ++From)
	{
		// (One of the three best left, so that not every crate is the same.)
		const size_t Pick = std::min(Best.size() - 1, From + static_cast<size_t>(R.Next() % 3));
		std::swap(Best[From], Best[Pick]);
		const WeaponData& W = Catalog[static_cast<size_t>(Best[From])];
		if (std::find(Had.begin(), Had.end(), W.Category) != Had.end())
		{
			continue;
		}
		Had.push_back(W.Category);
		Out.push_back({Loot::Kind::Gun, Best[From], W.Magazine, W.Magazine * 3, 100.0, 1, 2});
	}
	Out.push_back({Loot::Kind::Vest, -1, 0, 0, 100.0, 1, 3});
	Out.push_back({Loot::Kind::Helmet, -1, 0, 0, 100.0, 1, 3});
	Out.push_back({Loot::Kind::Kit, -1, 0, 0, 100.0, 1, 2});
	Out.push_back({Loot::Kind::Syringe, -1, 0, 0, 100.0, 1, 2});
	Out.push_back({Loot::Kind::Smoke, -1, 0, 0, 100.0, 1, 2});
	Out.push_back({Loot::Kind::Ammo, -1, 0, 0, 100.0, 1, 2});
	return Out;
}

} // namespace Wow::Supply
