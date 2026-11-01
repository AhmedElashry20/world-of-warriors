// World of Warriors: Life mode's jobs (see WowJobs.h). Standard C++ only.
#include "WowJobs.h"

#include <algorithm>
#include <cmath>
#include <cstdio>

namespace Wow::Jobs
{

std::string PayId(const std::string& CharacterId, int Day, int Slot)
{
	char Buf[24];
	std::snprintf(Buf, sizeof(Buf), "%016llx",
		static_cast<unsigned long long>(Math::HashString(CharacterId + ":" + std::to_string(Day) + ":" + std::to_string(Slot))));
	return std::string("job:") + Buf;
}

bool Valid(const Def& D)
{
	return !D.Id.empty() && !D.From.empty() && !D.To.empty() && D.From != D.To && D.Pay >= 0 && std::isfinite(D.Xp) && D.Xp >= 0.0
		&& std::isfinite(D.Hours) && D.Hours > 0.0 && std::isfinite(D.WeightKg) && D.WeightKg >= 0.0;
}

const Def* Offer(const std::vector<Def>& All, const std::string& Point, int Day, int DoneToday)
{
	std::vector<const Def*> Here;
	for (const Def& D : All)
	{
		if (D.From == Point && Valid(D))
		{
			Here.push_back(&D);
		}
	}
	if (Here.empty())
	{
		return nullptr;
	}
	const long long N = static_cast<long long>(Here.size());
	long long I = (static_cast<long long>(Day) + static_cast<long long>(DoneToday)) % N;
	if (I < 0)
	{
		I += N;
	}
	return Here[static_cast<size_t>(I)];
}

Outcome Run::Take(Character& C, const Def& D, double Now, int Day, const std::string& Instance, const Balance& B)
{
	Outcome Out;
	if (Active())
	{
		Out.R = Result::Busy;
		Out.Key = "toast.job_busy";
		return Out;
	}
	if (!Valid(D) || Instance.empty() || !std::isfinite(Now))
	{
		return Out;
	}
	if (DoneOn(Day) >= static_cast<int>(B.JobsPerDay))
	{
		Out.R = Result::DoneToday;
		Out.Key = "toast.job_none_today";
		return Out;
	}
	JobId = D.Id;
	Dest = D.To;
	Inst = Instance;
	Until = Now + D.Hours;
	Pay = D.Pay;
	Xp = D.Xp;
	Kg = D.WeightKg;
	C.JobKg += Kg;
	Out.R = Result::Taken;
	Out.Key = "toast.job_taken";
	Out.Instance = Inst;
	Out.Place = Dest;
	Out.Pay = Pay;
	Out.Xp = Xp;
	Out.Hours = D.Hours;
	return Out;
}

Outcome Run::Deliver(Character& C, const std::string& Point, double Now, int Day)
{
	Outcome Out = Check(C, Now);
	if (Out.R != Result::None || !Active() || Point != Dest)
	{
		return Out;
	}
	Out.R = Result::Delivered;
	Out.Key = "toast.job_paid";
	Out.Instance = Inst;
	Out.Place = Dest;
	Out.Pay = Pay;
	Out.Xp = Xp;
	if (DoneDay != Day)
	{
		DoneDay = Day;
		Done = 0;
	}
	Out.Day = Day;
	Out.Slot = Done;
	++Done;
	Clear(C);
	return Out;
}

Outcome Run::Check(Character& C, double Now)
{
	Outcome Out;
	if (Active() && !(Now <= Until))
	{
		Out.R = Result::Expired;
		Out.Key = "toast.job_expired";
		Out.Instance = Inst;
		Out.Place = Dest;
		Clear(C);
	}
	return Out;
}

Outcome Run::Lose(Character& C)
{
	Outcome Out;
	if (Active())
	{
		Out.R = Result::Lost;
		Out.Key = "toast.job_lost";
		Out.Instance = Inst;
		Out.Place = Dest;
		Clear(C);
	}
	return Out;
}

Run::Saved Run::Save() const
{
	return Saved{JobId, Dest, Inst, Until, Pay, Xp, Kg, DoneDay, Done};
}

void Run::Restore(const Saved& S)
{
	JobId = S.JobId;
	Dest = S.Dest;
	Inst = S.Inst;
	Until = S.Until;
	Pay = S.Pay;
	Xp = S.Xp;
	Kg = S.Kg;
	DoneDay = S.DoneDay;
	Done = S.Done;
}

void Run::Clear(Character& C)
{
	C.JobKg = std::max(0.0, C.JobKg - Kg);
	JobId.clear();
	Dest.clear();
	Inst.clear();
	Until = 0.0;
	Pay = 0;
	Xp = 0.0;
	Kg = 0.0;
}

} // namespace Wow::Jobs
