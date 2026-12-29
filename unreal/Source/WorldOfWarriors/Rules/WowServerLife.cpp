#include "WowServerLife.h"

#include <algorithm>
#include <cmath>

namespace Wow::Servers
{

void TickMeter::Add(double Ms)
{
	if (!(Ms >= 0.0))
	{
		return;  // (a clock set back, or not a number)
	}
	const double Cell = std::min(std::floor(Ms / Step), static_cast<double>(Cells - 1));
	++Held[static_cast<std::size_t>(Cell)];
	++Total;
	Sum += Ms;
	Most = std::max(Most, Ms);
}

double TickMeter::Under(double Share) const
{
	if (Total == 0)
	{
		return 0.0;
	}
	const double Want = std::clamp(Share, 0.0, 1.0) * Total;
	int Seen = 0;
	for (std::size_t I = 0; I < Cells; ++I)
	{
		Seen += Held[I];
		if (Held[I] > 0 && Seen >= Want)
		{
			// (Never more than the longest there was.)
			return std::min(Most, static_cast<double>(I + 1) * Step);
		}
	}
	return Most;
}

int TickMeter::Over(double Ms) const
{
	int N = 0;
	for (std::size_t I = 0; I < Cells; ++I)
	{
		N += static_cast<double>(I) * Step >= Ms ? Held[I] : 0;
	}
	return N;
}

Stand ServerLife::Tick(double Dt, int Players, bool bDrain, bool bMatchEnded)
{
	if (Is == Stand::End)
	{
		return Is;
	}
	bHadPlayers = bHadPlayers || Players > 0;
	Empty = Players > 0 ? 0.0 : Empty + Dt;
	if (!bDrain)
	{
		Is = Stand::Open;
		Drained = 0.0;
		if (bOneMatch && Empty >= (bHadPlayers ? Rules.EmptyWait : Rules.FirstWait))
		{
			Is = Stand::End;
		}
		return Is;
	}
	Is = Stand::Draining;
	Drained += Dt;
	if (Players == 0 || bMatchEnded || Drained >= Rules.DrainMost)
	{
		Is = Stand::End;
	}
	return Is;
}

} // namespace Wow::Servers
