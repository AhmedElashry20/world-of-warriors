// World of Warriors: the war of armies (see WowWar.h). Standard C++ only.
#include "WowWar.h"

#include <algorithm>
#include <cstdlib>
#include <sstream>

namespace Wow::War
{

namespace
{
	std::string Trim(const std::string& S)
	{
		const size_t A = S.find_first_not_of(" \t");
		const size_t B = S.find_last_not_of(" \t");
		return A == std::string::npos ? std::string() : S.substr(A, B - A + 1);
	}
}

int Limit(int Chapter)
{
	return Limits[std::clamp(Chapter, 1, Chapters)];
}

std::array<int, 2> Extra(int Chapter, bool bLate)
{
	switch (Chapter)
	{
	case 1:
		return {bLate ? 1 : 0, 0};
	case 2:
		return {0, RoofMen - 1};
	case 4:
		return {0, 1};
	case 5:
		return {bLate ? 1 : 0, 1};
	default:
		return {0, 0};
	}
}

double ToWave(double Clock)
{
	return Math::Wrap(Clock, 0.0, Wave);
}

double LegionWait(int Chapter, double Clock, int Holder, bool bRoof)
{
	if (bRoof)
	{
		return RoofWait;
	}
	if (Chapter == 3)
	{
		return Holder == Shield ? CutWait : (Holder == Legion ? FedWait : -1.0);
	}
	if (Chapter == 4)
	{
		const double Left = ToWave(Clock);
		return Left >= WaveLeast ? Left : Left + Wave;
	}
	return -1.0;
}

std::map<std::string, int> Parse(const std::string& Progress)
{
	std::map<std::string, int> Out;
	std::stringstream In(Progress);
	std::string Part;
	while (std::getline(In, Part, ','))
	{
		const size_t Colon = Part.find(':');
		if (Colon == std::string::npos || Part.find(':', Colon + 1) != std::string::npos)
		{
			continue;
		}
		const std::string City = Trim(Part.substr(0, Colon));
		const std::string Number = Trim(Part.substr(Colon + 1));
		char* End = nullptr;
		const long Won = std::strtol(Number.c_str(), &End, 10);
		if (City.empty() || Number.empty() || *End != '\0')
		{
			continue;
		}
		Out[City] = static_cast<int>(std::clamp(Won, 0L, static_cast<long>(Chapters)));
	}
	return Out;
}

std::string Dump(const std::map<std::string, int>& Won)
{
	std::string Out;
	for (const auto& [City, N] : Won)
	{
		if (N > 0)
		{
			Out += (Out.empty() ? "" : ",") + City + ":" + std::to_string(N);
		}
	}
	return Out;
}

int WonIn(const std::string& Progress, const std::string& City)
{
	const auto Won = Parse(Progress);
	const auto It = Won.find(City);
	return It == Won.end() ? 0 : It->second;
}

int NextChapter(const std::string& Progress, const std::string& City)
{
	return std::min(WonIn(Progress, City) + 1, Chapters);
}

bool Liberated(const std::string& Progress, const std::string& City)
{
	return WonIn(Progress, City) >= Chapters;
}

std::string AfterWin(const std::string& Progress, const std::string& City, int Chapter)
{
	auto Won = Parse(Progress);
	if (Chapter == WonIn(Progress, City) + 1 && Chapter <= Chapters)
	{
		Won[City] = Chapter;
	}
	return Dump(Won);
}

Front::Front(std::vector<Vec2> InPlaces) : Places(std::move(InPlaces)), At(static_cast<int>(Places.size()) / 2) {}

Vec2 Front::Position() const
{
	return Places.empty() ? Vec2{} : Places[static_cast<size_t>(At)];
}

int Front::OwnerOf(int I) const
{
	return I < At ? Shield : (I > At ? Legion : Nobody);
}

std::array<int, 2> Front::Tick(double Dt, int N0, int N1, int& Moved)
{
	Moved = -1;
	std::array<int, 2> Earned{0, 0};
	if (Winner != Nobody || Places.empty())
	{
		return Earned;
	}
	Holder = N0 > 0 && N1 > 0 ? Contested : (N0 > 0 ? Shield : (N1 > 0 ? Legion : Nobody));
	if (Holder != Shield && Holder != Legion)
	{
		return Earned;
	}
	const size_t H = static_cast<size_t>(Holder);
	Points[H] += PointsPerSecond * Dt;
	Earned[H] = static_cast<int>(Points[H]);
	Points[H] -= Earned[H];
	const double Toward = Holder == Shield ? -1.0 : 1.0;
	Progress = Math::Clamp(Progress + Toward * Dt / TakeTime * std::min(std::max(N0, N1), 2), -1.0, 1.0);
	if (Progress * Toward < 1.0)
	{
		return Earned;
	}
	Moved = Holder;
	Progress = 0.0;
	At += Holder == Shield ? 1 : -1;
	if (At < 0 || At >= static_cast<int>(Places.size()))
	{
		Winner = Holder;
		At = std::clamp(At, 0, static_cast<int>(Places.size()) - 1);
	}
	Holder = Nobody;
	return Earned;
}

} // namespace Wow::War
