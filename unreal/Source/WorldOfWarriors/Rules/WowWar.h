// World of Warriors: the war of armies, standard C++. An invented mercenary army, the Grey Legion, has
// taken a city; the player's side, the Shield Force, takes it back district by district, in five
// chapters. What sets a chapter apart is the test bed's (core/match/war_rules.gd, war_campaign.gd):
// 1 a shorter fight with help near the end; 2 the Legion's marksmen on the roofs; 3 its fallen come back
// slowly while we hold the place, fast while it does; 4 more of the Legion, coming in waves; 5 the
// longest. New here: the place fought over is not one spot. The ground between the two sides is a line
// of places, and the one that is held long enough falls: the front moves on to the next.
#pragma once

#include "WowMath.h"

#include <array>
#include <map>
#include <string>
#include <vector>

namespace Wow::War
{

constexpr int Shield = 0;
constexpr int Legion = 1;
constexpr int Chapters = 5;
constexpr int Limits[Chapters + 1] = {0, 100, 150, 150, 150, 200};
constexpr int RoofMen = 2;
constexpr double RoofWait = 14.0;
constexpr double CutWait = 9.0;
constexpr double FedWait = 2.0;
constexpr double Wave = 18.0;
constexpr double WaveLeast = 4.0;

int Limit(int Chapter);
// Bots on top of each side's own; `bLate`: in the last stretch.
std::array<int, 2> Extra(int Chapter, bool bLate);
// Seconds to the next wave, by the match's clock (past its end too).
double ToWave(double Clock);
// Seconds one of the Legion waits who falls now; under 0: as in any match. `Holder`: who holds the place
// (Front::Holder); `bRoof`: one of the roofs' marksmen.
double LegionWait(int Chapter, double Clock, int Holder, bool bRoof = false);

// The chapters won in each city, kept as "city:won,city:won".
std::map<std::string, int> Parse(const std::string& Progress);
std::string Dump(const std::map<std::string, int>& Won);
int WonIn(const std::string& Progress, const std::string& City);
int NextChapter(const std::string& Progress, const std::string& City);
bool Liberated(const std::string& Progress, const std::string& City);
// Only the next chapter in line moves it on.
std::string AfterWin(const std::string& Progress, const std::string& City, int Chapter);

// The front: places in a row from the Shield Force's end (0) to the Legion's. All before the one fought
// over are the first side's, all after it the other's.
class Front
{
public:
	static constexpr double Radius = 8.0;
	// Seconds one man alone needs to take the place; two or more take half.
	static constexpr double TakeTime = 40.0;
	static constexpr double PointsPerSecond = 1.0;
	static constexpr int Nobody = -1;
	static constexpr int Contested = 2;

	std::vector<Vec2> Places;
	int At = 0;
	double Progress = 0.0;  // -1 the Shield Force's .. +1 the Legion's
	int Holder = Nobody;
	int Winner = Nobody;    // took the other's last place

	explicit Front(std::vector<Vec2> InPlaces = {});
	Vec2 Position() const;
	// Whose place `I` is: 0, 1, or -1 for the one fought over.
	int OwnerOf(int I) const;
	// Whole points earned this tick. `Moved`: -1 the front did not move, else the side that took the place.
	std::array<int, 2> Tick(double Dt, int N0, int N1, int& Moved);

private:
	std::array<double, 2> Points{0.0, 0.0};
};

} // namespace Wow::War
