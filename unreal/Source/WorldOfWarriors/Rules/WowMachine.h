// World of Warriors: which kind of machine the game runs on and what is asked of it (standard C++):
// the quality levels, the frames a second to hold, how far the picture's own size may shrink to hold
// them, the city's plain copy or the full one, and how much memory a map may take. Chosen once at the
// first start, from what the machine says of itself and a short test of its GPU; the player's own
// choice in the settings always stands.
#pragma once

#include <string>

namespace Wow::Machine
{

enum class Family : int { Phone, Tablet, Desktop, Mac, Handheld, Ps5, SeriesS, SeriesX };
enum class Tier : int { PhoneLow, PhoneHigh, Tablet, Deck, PcLow, PcMiddle, PcHigh, PcEpic, Mac, Ps5, SeriesS, SeriesX, Count };

struct Facts
{
	Family Is = Family::Desktop;
	double MemoryGb = 16.0;   // what the system says it has (a "4 GB" phone says about 3.6)
	double GpuIndex = 100.0;  // the engine's short test: 100 is a good card of 2016 at 1080p; 0: not measured
	double CpuIndex = 100.0;
	double VideoGb = 0.0;     // the GPU's own memory; 0: shared, or not said
	double Inches = 0.0;      // the screen's diagonal, where it is known
};

struct Plan
{
	const char* Profile;   // the device profile (Config/DefaultDeviceProfiles.ini)
	int Quality;           // 0 low .. 3 ultra: the scalability levels the settings page shows
	int Fps;               // held
	double Smallest;       // the picture's own size, percent of the screen's a side, at the least
	double Largest;
	bool bPlainCity;       // the city's phone copy (Tools/make_phone_city.py)
	int MapMb;             // all of the game's memory with a map open
};

Tier Choose(const Facts& F);
const Plan& PlanOf(Tier T);
const char* NameOf(Tier T);
// By a profile's name (-DeviceProfile=, or the engine's own phone profiles); Count: none of ours.
Tier ByProfile(const std::string& Profile);

// The frames to hold now: the machine's own, or 30 when it is hot or saving its battery. `Heat`: 0
// cool, 1 warm, 2 hot, 3 about to slow itself down.
int FpsNow(const Plan& P, int Asked, int Heat, bool bSaving);

}  // namespace Wow::Machine
