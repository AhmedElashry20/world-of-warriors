// World of Warriors: training as a round with an end (see WowDrill.h). Standard C++ only.
#include "WowDrill.h"

#include <algorithm>

namespace Wow
{

const std::vector<int>& Drill::Waves() const
{
	static const std::vector<int> Full{1, 2, 3, 4};
	static const std::vector<int> Short{1, 2};
	return bFirst ? Short : Full;
}

void Drill::TargetDown()
{
	if (CurrentPhase == Phase::Free)
	{
		CurrentPhase = Phase::Steel;
		Left = bFirst ? FirstSteelFor : SteelFor;
		Wave = 0;
		Lives = StartLives;
		Points = 0;
		Steel = 0;
		Soldiers = 0;
		bRecord = false;
		bWon = false;
		Since = 1e9;
	}
	if (CurrentPhase != Phase::Steel)
	{
		return;
	}
	++Steel;
	Points += Target + (Since <= Chain ? ChainMore : 0);
	Since = 0.0;
}

void Drill::SoldierDown(bool bHead)
{
	if (CurrentPhase == Phase::Wave || CurrentPhase == Phase::Breath)
	{
		++Soldiers;
		Points += Soldier + (bHead ? HeadMore : 0);
	}
}

void Drill::PlayerDown()
{
	if (CurrentPhase == Phase::Free || CurrentPhase == Phase::Done)
	{
		return;
	}
	if (--Lives <= 0)
	{
		End(false);
	}
}

int Drill::Tick(double Dt, int Standing)
{
	Since += Dt;
	if (CurrentPhase == Phase::Free)
	{
		return 0;
	}
	Left -= Dt;
	const int Last = static_cast<int>(Waves().size());
	switch (CurrentPhase)
	{
	case Phase::Steel:
		if (Left <= 0.0)
		{
			CurrentPhase = Phase::Breath;
			Left = BreathFor;
		}
		break;
	case Phase::Breath:
		if (Left <= 0.0)
		{
			++Wave;
			CurrentPhase = Phase::Wave;
			Left = WaveLimit;
			return Waves()[static_cast<size_t>(Wave - 1)];
		}
		break;
	case Phase::Wave:
		if (Standing == 0)
		{
			Points += Cleared;
			if (Wave == Last)
			{
				Points += LifeLeft * (Lives - 1);
				End(true);
			}
			else
			{
				CurrentPhase = Phase::Breath;
				Left = BreathFor;
			}
		}
		else if (Left <= 0.0 && Wave < Last)
		{
			++Wave;
			Left = WaveLimit;
			return Waves()[static_cast<size_t>(Wave - 1)];
		}
		break;
	case Phase::Done:
		if (Left <= 0.0)
		{
			Again();
		}
		break;
	case Phase::Free:
		break;
	}
	return 0;
}

void Drill::Again()
{
	CurrentPhase = Phase::Free;
	bFirst = false;
}

void Drill::End(bool bClean)
{
	bWon = bClean;
	bRecord = Points > Best;
	Best = std::max(Best, Points);
	CurrentPhase = Phase::Done;
	Left = DoneFor;
}

int Drill::Stars() const
{
	if (bWon)
	{
		return 3;
	}
	return Wave == static_cast<int>(Waves().size()) ? 2 : (Wave > 1 ? 1 : 0);
}

} // namespace Wow
