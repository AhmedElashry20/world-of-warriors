#include "WowFeel.h"

#include <algorithm>
#include <cmath>

namespace Wow::Feel
{

namespace
{
	struct Beat
	{
		double Ms;
		double Strength;  // 0: a pause
	};
	struct Row
	{
		std::vector<Beat> Beats;
		int Rank;
		double Deep;  // how much of it the heavy motor takes
	};
	constexpr double LightStrength = 0.5, LightLength = 0.8;

	const Row& RowOf(What W)
	{
		static const std::vector<Row> All = {
			{{{7, 0.22}}, 0, 0.0},                              // Tap
			{{{14, 0.42}}, 1, 0.35},                            // ShotPistol
			{{{16, 0.5}}, 1, 0.5},                              // ShotRifle
			{{{32, 0.95}}, 1, 0.9},                             // ShotHeavy
			{{{6, 0.3}}, 1, 0.0},                               // Dry
			{{{9, 0.28}}, 1, 0.0},                              // MagOut
			{{{15, 0.6}}, 1, 0.2},                              // MagIn
			{{{11, 0.45}}, 1, 0.1},                             // Bolt
			{{{24, 0.55}}, 1, 0.9},                             // Land
			{{{11, 0.75}}, 2, 0.0},                             // Hit
			{{{12, 1.0}, {26, 0.0}, {12, 0.8}}, 3, 0.1},        // Head
			{{{22, 1.0}, {48, 0.0}, {42, 0.9}}, 4, 0.5},        // Kill
			{{{46, 0.8}}, 3, 1.0},                              // Hurt
			{{{130, 1.0}}, 5, 1.0},                             // Blast
		};
		const int I = static_cast<int>(W);
		return All[static_cast<std::size_t>(I >= 0 && I < static_cast<int>(What::Count) ? I : 0)];
	}
}

int Rank(What W) { return RowOf(W).Rank; }

std::vector<Pulse> Plan(What W, Level L, double Strength)
{
	std::vector<Pulse> Out;
	if (L == Level::Off)
	{
		return Out;
	}
	const Row& R = RowOf(W);
	const double K = (std::isfinite(Strength) ? std::min(std::max(Strength, 0.0), 1.0) : 1.0) * (L == Level::Light ? LightStrength : 1.0);
	double At = 0.0;
	for (const Beat& B : R.Beats)
	{
		if (B.Strength > 0.0)
		{
			const double S = std::min(std::max(B.Strength * K, 0.05), 1.0);
			Out.push_back({At / 1000.0, std::max(B.Ms * (L == Level::Light ? LightLength : 1.0), 5.0) / 1000.0, S * R.Deep, S});
		}
		At += B.Ms;
	}
	return Out;
}

What ShotOf(const std::string& Hold, double RecoilUp)
{
	if (Hold == "shotgun" || Hold == "marksman" || RecoilUp >= 1.2)
	{
		return What::ShotHeavy;
	}
	return Hold == "pistol" ? What::ShotPistol : What::ShotRifle;
}

double ShotStrength(double RecoilUp, bool bSuppressed)
{
	const double S = std::isfinite(RecoilUp) ? std::min(std::max(0.7 + RecoilUp * 0.15, 0.7), 1.0) : 0.7;
	return S * (bSuppressed ? 0.6 : 1.0);
}

bool Hands::Take(What W, Level L, double Time)
{
	const std::vector<Pulse> P = Plan(W, L);
	if (P.empty() || (Time < Until && Rank(W) < Now))
	{
		return false;
	}
	Now = Rank(W);
	Until = Time + P.back().At + P.back().For;
	return true;
}

Trigger FireTrigger(const std::string& Hold, bool bLoaded)
{
	if (!bLoaded)
	{
		return {};
	}
	if (Hold == "pistol")
	{
		return {3, 3, 5, 5};
	}
	if (Hold == "shotgun")
	{
		return {3, 5, 7, 8};
	}
	return Hold == "marksman" ? Trigger{4, 4, 7, 7} : Trigger{3, 2, 6, 5};
}

Trigger AimTrigger(const std::string& Hold)
{
	return Hold == "marksman" ? Trigger{2, 3, 9, 5} : (Hold == "pistol" ? Trigger{2, 1, 9, 2} : Trigger{2, 2, 9, 3});
}

}  // namespace Wow::Feel
