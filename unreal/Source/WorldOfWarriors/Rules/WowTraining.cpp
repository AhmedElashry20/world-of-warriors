#include "WowTraining.h"

#include <algorithm>
#include <cmath>

namespace Wow::Training
{

std::vector<std::string> Meters::Step(double Metres, bool bSprinting, double Effort, const Balance& B)
{
	std::vector<std::string> Due;
	if (!std::isfinite(Metres) || Metres <= 0.0 || !std::isfinite(Effort))
	{
		return Due;
	}
	// A step longer than any stride in a tick (a respawn, a correction) counts as one stride.
	const double M = std::min(Metres, 2.0);
	const double E = std::max(1.0, Effort);
	if (bSprinting)
	{
		Sprint += M * E;
		const double Unit = std::max(1.0, B.SprintTrainingMeters);
		while (Sprint >= Unit && Due.size() < 4)
		{
			Sprint -= Unit;
			Due.emplace_back("sprint");
		}
		Sprint = std::min(Sprint, Unit);
	}
	else if (E > MarchFrom)
	{
		March += M * (E - 1.0) * 4.0;
		const double Unit = std::max(1.0, B.MarchTrainingUnits);
		while (March >= Unit && Due.size() < 4)
		{
			March -= Unit;
			Due.emplace_back("march");
		}
		March = std::min(March, Unit);
	}
	return Due;
}

std::vector<Batch> Pending::Add(const std::string& Activity, double Intensity, int Day, const Progression::TrainResult& R)
{
	std::vector<Batch> Due;
	if (!(Intensity > 0.0) || !std::isfinite(Intensity) || R.Gains.empty())
	{
		return Due;
	}
	auto It = std::find_if(Batches.begin(), Batches.end(), [&Activity](const Batch& B) { return B.Activity == Activity; });
	if (It != Batches.end())
	{
		bool bFull = It->Day != Day || It->Intensity + Intensity > MaxIntensity;
		for (const auto& [Key, Gain] : R.Gains)
		{
			const auto Held = It->Gains.find(Key);
			bFull = bFull || (Held != It->Gains.end() ? Held->second : 0.0) + Gain > MaxGain;
		}
		if (bFull)
		{
			Due.push_back(*It);
			Batches.erase(It);
			It = Batches.end();
		}
	}
	if (It == Batches.end())
	{
		Batch Fresh;
		Fresh.Activity = Activity;
		Fresh.Day = Day;
		Batches.push_back(Fresh);
		It = Batches.end() - 1;
	}
	It->Intensity += Intensity;
	It->Xp += std::isfinite(R.Xp) ? std::max(0.0, R.Xp) : 0.0;
	for (const auto& [Key, Gain] : R.Gains)
	{
		It->Gains[Key] += std::isfinite(Gain) ? std::max(0.0, Gain) : 0.0;
	}
	return Due;
}

std::vector<Batch> Pending::TakeAll()
{
	std::vector<Batch> All;
	All.swap(Batches);
	return All;
}

void Merge(Character& Into, const Character& Trained, const Balance& B)
{
	for (size_t I = 0; I < Into.Skl.size(); ++I)
	{
		if (std::isfinite(Trained.Skl[I]) && !(Into.Skl[I] >= Trained.Skl[I]))
		{
			Into.Skl[I] = Trained.Skl[I];
		}
	}
	// Further on: its level and experience, and a point for each level the older copy lacks.
	if (std::isfinite(Trained.Xp) && (Trained.Level > Into.Level || (Trained.Level == Into.Level && Trained.Xp > Into.Xp)))
	{
		const int Levels = std::max(0, Trained.Level - Into.Level);
		Into.FreePoints = std::min(B.MaxFreePoints, Into.FreePoints + Levels * B.AttributePointsPerLevel);
		Into.Level = Trained.Level;
		Into.Xp = Trained.Xp;
	}
	for (const auto& [Activity, P] : Trained.Practices)
	{
		Character::Practice& Mine = Into.Practices[Activity];
		if (P.Day > Mine.Day || (P.Day == Mine.Day && P.Amount > Mine.Amount))
		{
			Mine = P;
		}
	}
}

} // namespace Wow::Training
