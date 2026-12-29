// World of Warriors: how the fallen come back (see WowReturns.h). Standard C++ only.
#include "WowReturns.h"

#include <algorithm>

namespace Wow::Returns
{

bool Fits(const Place& P)
{
	return !P.bSeen && P.Enemy >= Never;
}

double Worth(const Place& P)
{
	return std::min(P.Enemy, Safe) - P.Way * Walk - (P.Enemy < P.Front ? InFront : 0.0) - (P.bCovered ? 0.0 : Bare);
}

void Queue::Fell(int Id, int Side, double Wait)
{
	Forget(Id);
	Down.push_back({Id, Side, Wait});
}

void Queue::Forget(int Id)
{
	Down.erase(std::remove_if(Down.begin(), Down.end(), [Id](const Man& M) { return M.Id == Id; }), Down.end());
}

void Queue::Step(double Dt)
{
	for (Man& M : Down)
	{
		M.Left -= Dt;
	}
}

bool Queue::Has(int Id) const
{
	return std::any_of(Down.begin(), Down.end(), [Id](const Man& M) { return M.Id == Id; });
}

int Queue::Count(int Side) const
{
	return static_cast<int>(std::count_if(Down.begin(), Down.end(), [Side](const Man& M) { return M.Side == Side; }));
}

double Queue::Late(int Side) const
{
	double First = 0.0;
	for (const Man& M : Down)
	{
		First = M.Side == Side ? std::max(First, -M.Left) : First;
	}
	return First;
}

std::vector<int> Queue::Due(int Side) const
{
	std::vector<int> Out;
	const double Waited = Late(Side);
	if (Waited <= 0.0)
	{
		return Out;
	}
	for (const Man& M : Down)
	{
		if (M.Side != Side)
		{
			continue;
		}
		if (M.Left <= 0.0)
		{
			Out.push_back(M.Id);
		}
		// One more on his way: the first waits for him, as long as that is not long.
		else if (M.Left + Waited <= Together)
		{
			return {};
		}
	}
	return Out;
}

} // namespace Wow::Returns
