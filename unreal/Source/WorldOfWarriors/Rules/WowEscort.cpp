// World of Warriors: Life mode's caravan escort (see WowEscort.h). Standard C++ only.
#include "WowEscort.h"

#include "WowMath.h"

#include <algorithm>
#include <cmath>
#include <cstdio>

namespace Wow::Escort
{

bool Valid(const Def& D)
{
	auto Pos = [](double V) { return std::isfinite(V) && V > 0.0; };
	return !D.Id.empty() && !D.Route.empty() && D.Pay >= 0 && std::isfinite(D.Xp) && D.Xp >= 0.0 && Pos(D.Speed) && Pos(D.Health)
		&& D.Waves >= 0 && D.Waves <= 5 && D.RaidersPerWave >= 1 && D.RaidersPerWave <= 8 && Pos(D.RaidRange) && Pos(D.RaidDamagePerSec)
		&& Pos(D.Leash) && Pos(D.LeashSeconds);
}

std::string PayId(const std::string& CharacterId, int Day, int Slot)
{
	char Buf[24];
	std::snprintf(Buf, sizeof(Buf), "%016llx",
		static_cast<unsigned long long>(Math::HashString("escort:" + CharacterId + ":" + std::to_string(Day) + ":" + std::to_string(Slot))));
	return std::string("escort:") + Buf;
}

Event Run::Start(const Def& InD, double RouteLength, int Day, const Balance& B)
{
	Event Out;
	if (Active())
	{
		Out.R = Result::Busy;
		Out.Key = "toast.escort_busy";
		return Out;
	}
	if (!Valid(InD) || !std::isfinite(RouteLength) || RouteLength <= 1.0)
	{
		return Out;
	}
	if (DoneOn(Day) >= static_cast<int>(B.EscortsPerDay) || StartedOn(Day) >= static_cast<int>(B.EscortStartsPerDay))
	{
		Out.R = Result::DoneToday;
		Out.Key = "toast.escort_none_today";
		return Out;
	}
	if (StartDay != Day)
	{
		StartDay = Day;
		Starts = 0;
	}
	++Starts;
	D = InD;
	EscortId = D.Id;
	Len = RouteLength;
	Pos = 0.0;
	Hp = D.Health;
	Away = 0.0;
	NextWave = 0;
	bMoving = false;
	Out.R = Result::Started;
	Out.Key = "toast.escort_started";
	return Out;
}

Event Run::End(Result R, const char* Key)
{
	Event Out;
	Out.R = R;
	Out.Key = Key;
	EscortId.clear();
	bMoving = false;
	return Out;
}

std::vector<Event> Run::Step(double Dt, double EscortDistance, int RaidersNear, bool bEscortAlive, int Day)
{
	std::vector<Event> Out;
	if (!Active() || !(Dt > 0.0) || !std::isfinite(Dt))
	{
		return Out;
	}
	if (!bEscortAlive)
	{
		Out.push_back(End(Result::Lost, "toast.escort_lost"));
		return Out;
	}
	// The escort near: it rolls on; behind: it waits, and the escort has so long to catch up.
	const bool bNear = std::isfinite(EscortDistance) && EscortDistance <= D.Leash;
	bMoving = bNear;
	Away = bNear ? 0.0 : Away + Dt;
	if (Away > D.LeashSeconds)
	{
		Out.push_back(End(Result::Lost, "toast.escort_left_behind"));
		return Out;
	}
	if (bMoving)
	{
		Pos = std::min(Len, Pos + D.Speed * Dt);
	}
	// Raiders at it: harm.
	if (RaidersNear > 0)
	{
		Hp -= D.RaidDamagePerSec * static_cast<double>(RaidersNear) * Dt;
		if (Hp <= 0.0)
		{
			Hp = 0.0;
			Out.push_back(End(Result::Lost, "toast.escort_destroyed"));
			return Out;
		}
	}
	// A wave at each (Waves + 1)th of the way.
	while (NextWave < D.Waves && Pos >= Len * static_cast<double>(NextWave + 1) / static_cast<double>(D.Waves + 1))
	{
		Event W;
		W.R = Result::Wave;
		W.Key = "toast.escort_raid";
		W.Raiders = D.RaidersPerWave;
		W.Wave = NextWave;
		Out.push_back(W);
		++NextWave;
	}
	if (Pos >= Len)
	{
		Event A = End(Result::Arrived, "toast.escort_arrived");
		A.Pay = D.Pay;
		A.Xp = D.Xp;
		if (DoneDay != Day)
		{
			DoneDay = Day;
			Done = 0;
		}
		A.Day = Day;
		A.Slot = Done;
		++Done;
		Out.push_back(A);
	}
	return Out;
}

Event Run::Abandon()
{
	if (!Active())
	{
		return {};
	}
	return End(Result::Lost, "toast.escort_lost");
}

} // namespace Wow::Escort
