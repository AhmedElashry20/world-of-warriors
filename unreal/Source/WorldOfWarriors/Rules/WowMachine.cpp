#include "WowMachine.h"

#include <algorithm>
#include <cmath>

namespace Wow::Machine
{

namespace
{
	struct Row
	{
		const char* Name;
		Plan P;
	};
	const Row Rows[] = {
		{"phone_low", {"Phone_Low", 0, 30, 55.0, 80.0, true, 1300}},
		{"phone_high", {"Phone_High", 1, 60, 60.0, 100.0, true, 1600}},
		{"tablet", {"Tablet", 1, 60, 60.0, 100.0, true, 1900}},
		{"deck", {"Deck", 1, 30, 55.0, 85.0, false, 6000}},
		{"pc_low", {"Pc_Low", 0, 60, 50.0, 80.0, false, 5000}},
		{"pc_middle", {"Pc_Middle", 1, 60, 55.0, 100.0, false, 7000}},
		{"pc_high", {"Pc_High", 2, 60, 60.0, 100.0, false, 9000}},
		{"pc_epic", {"Pc_Epic", 3, 60, 66.0, 100.0, false, 12000}},
		{"mac", {"Mac_Game", 2, 60, 55.0, 100.0, false, 9000}},
		{"ps5", {"PS5_Game", 2, 60, 55.0, 100.0, false, 11000}},
		{"series_s", {"XSS_Game", 1, 60, 50.0, 85.0, false, 7000}},
		{"series_x", {"XSX_Game", 2, 60, 55.0, 100.0, false, 11000}},
	};
	static_assert(sizeof(Rows) / sizeof(Rows[0]) == static_cast<std::size_t>(Tier::Count), "a plan for each kind of machine");

	double Known(double V) { return std::isfinite(V) && V > 0.0 ? V : 0.0; }
}

Tier Choose(const Facts& F)
{
	const double Memory = Known(F.MemoryGb), Gpu = Known(F.GpuIndex), Cpu = Known(F.CpuIndex), Video = Known(F.VideoGb);
	switch (F.Is)
	{
	case Family::Ps5: return Tier::Ps5;
	case Family::SeriesS: return Tier::SeriesS;
	case Family::SeriesX: return Tier::SeriesX;
	case Family::Handheld: return Tier::Deck;
	case Family::Tablet:
	case Family::Phone:
	{
		// A phone sold as 6 GB says about 5.5. (Not measured: judged by its memory alone.)
		const bool bWeak = Memory < 5.2 || (Gpu > 0.0 && Gpu < 22.0);
		if (F.Is == Family::Tablet || F.Inches >= 7.4)
		{
			return bWeak ? Tier::PhoneLow : Tier::Tablet;
		}
		return bWeak ? Tier::PhoneLow : Tier::PhoneHigh;
	}
	case Family::Mac:
		// (Apple's own chips from the M1 on; an older Mac is a small PC.)
		return Gpu > 0.0 && Gpu < 35.0 ? Tier::PcLow : (Memory < 12.0 ? Tier::PcMiddle : Tier::Mac);
	default: break;
	}
	// The slower of the two leads; too little memory holds back the fastest card.
	const double Least = Gpu <= 0.0 ? 60.0 : (Cpu > 0.0 ? std::min(Gpu, Cpu * 1.4) : Gpu);
	int Level = Least < 45.0 ? 0 : (Least < 95.0 ? 1 : (Least < 190.0 ? 2 : 3));
	if (Memory > 0.0 && Memory < 14.0)
	{
		Level = std::min(Level, Memory < 7.0 ? 0 : 1);
	}
	if (Video > 0.0 && Video < 7.5)
	{
		Level = std::min(Level, Video < 3.5 ? 0 : (Video < 5.5 ? 1 : 2));
	}
	return static_cast<Tier>(static_cast<int>(Tier::PcLow) + Level);
}

const Plan& PlanOf(Tier T)
{
	const int I = static_cast<int>(T);
	return Rows[I >= 0 && I < static_cast<int>(Tier::Count) ? I : static_cast<int>(Tier::PcMiddle)].P;
}

const char* NameOf(Tier T)
{
	const int I = static_cast<int>(T);
	return I >= 0 && I < static_cast<int>(Tier::Count) ? Rows[I].Name : "";
}

Tier ByProfile(const std::string& Profile)
{
	for (int I = 0; I < static_cast<int>(Tier::Count); ++I)
	{
		if (Profile == Rows[I].P.Profile)
		{
			return static_cast<Tier>(I);
		}
	}
	// (What the engine's own lists of phones come down to.)
	const auto Ends = [&Profile](const std::string& With) { return Profile.size() >= With.size() && Profile.compare(Profile.size() - With.size(), With.size(), With) == 0; };
	if (Profile.rfind("Android", 0) == 0 || Profile.rfind("IOS", 0) == 0)
	{
		return Ends("_Low") ? Tier::PhoneLow : Tier::PhoneHigh;
	}
	return Tier::Count;
}

int FpsNow(const Plan& P, int Asked, int Heat, bool bSaving)
{
	const int Fps = Asked > 0 ? Asked : P.Fps;
	return Heat >= 2 || bSaving ? std::min(Fps, 30) : Fps;
}

double CostOf(int Level)
{
	// Streets of Riyadh and Cairo at 1920x1080 on an M3 Max: some 105, 78, 52, 35 and 18 frames a second.
	static const double Cost[Levels] = {0.5, 0.75, 1.0, 1.5, 3.0};
	return Cost[std::clamp(Level, 0, Levels - 1)];
}

int MostFor(const Facts& F)
{
	const double Memory = Known(F.MemoryGb), Video = Known(F.VideoGb);
	int Most = 3;
	if (Memory > 0.0 && Memory < 14.0)
	{
		Most = Memory < 7.0 ? 0 : (Memory < 11.0 ? 1 : 2);
	}
	if (Video > 0.0 && Video < 7.5)
	{
		Most = std::min(Most, Video < 3.5 ? 0 : (Video < 5.5 ? 1 : 2));
	}
	return Most;
}

Fitted Fit(double Ms, double Pixels, double OutPixels, double Fps, int Most)
{
	if (!(Known(Ms) > 0.0) || !(Known(Pixels) > 0.0) || !(Known(OutPixels) > 0.0))
	{
		return {std::min(1, std::max(Most, 0)), 80.0};
	}
	// Part of a frame is the same at any size (shadows, the light's own scene, the meshes).
	constexpr double Fixed = 0.4;
	const double Budget = 1000.0 / std::clamp(Known(Fps) > 0.0 ? Fps : 60.0, 24.0, 240.0) * 0.94;
	// A finer screen hides a smaller picture better.
	const double Least = OutPixels > 6.0e6 ? 50.0 : (OutPixels > 3.0e6 ? 58.0 : 67.0);
	const auto ShareAt = [&](int Level) {
		const double Room = (Budget / (Ms * CostOf(Level)) - Fixed) / (1.0 - Fixed);
		return Room > 0.0 ? std::sqrt(Room * Pixels / OutPixels) * 100.0 : 0.0;
	};
	for (int Level = std::clamp(Most, 0, Levels - 2); Level > 0; --Level)
	{
		const double Share = ShareAt(Level);
		if (Share >= Least)
		{
			return {Level, std::min(100.0, std::floor(Share / 5.0) * 5.0)};
		}
	}
	return {0, std::clamp(std::floor(ShareAt(0) / 5.0) * 5.0, 50.0, 100.0)};
}

}  // namespace Wow::Machine
