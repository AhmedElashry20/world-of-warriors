// World of Warriors: story missions (see WowStory.h). Standard C++ only.
#include "WowStory.h"

#include <algorithm>
#include <cmath>
#include <cstdlib>

namespace Wow::Story
{
namespace
{
	bool KindOf(const std::string& Name, Kind& Out)
	{
		static const std::pair<const char*, Kind> Names[] = {
			{"goto", Kind::Goto}, {"clear", Kind::Clear}, {"hold", Kind::Hold}, {"plant", Kind::Plant}, {"extract", Kind::Extract}};
		for (const auto& [N, K] : Names)
		{
			if (Name == N)
			{
				Out = K;
				return true;
			}
		}
		return false;
	}

	bool Number(const std::string& S, double& Out)
	{
		char* End = nullptr;
		const double V = std::strtod(S.c_str(), &End);
		if (S.empty() || End != S.c_str() + S.size() || !std::isfinite(V))
		{
			return false;
		}
		Out = V;
		return true;
	}

	bool Contains(const std::vector<std::string>& V, const std::string& X)
	{
		return std::find(V.begin(), V.end(), X) != V.end();
	}
}

std::vector<std::string> Mission::Problems() const
{
	std::vector<std::string> Out;
	if (Id.empty() || TitleKey.empty() || Map.empty())
	{
		Out.push_back("id, title and map are needed");
	}
	if (Steps.empty())
	{
		Out.push_back("no steps");
	}
	else if (Steps.back().K != Kind::Extract)
	{
		Out.push_back("the last step must be an extract");
	}
	for (size_t I = 0; I < Steps.size(); ++I)
	{
		const Step& St = Steps[I];
		if (St.At.empty() || St.Objective.empty())
		{
			Out.push_back("step " + std::to_string(I) + ": needs at and objective");
		}
		if ((St.K == Kind::Hold || St.K == Kind::Plant) && !(St.Seconds > 0.0))
		{
			Out.push_back("step " + std::to_string(I) + ": needs seconds");
		}
		if (St.K == Kind::Clear && St.Count <= 0)
		{
			Out.push_back("step " + std::to_string(I) + ": clear needs a count");
		}
	}
	return Out;
}

void Mission::Begin()
{
	if (S == State::Briefing)
	{
		S = State::Playing;
		Enter(0);
	}
}

void Mission::Fail()
{
	if (S == State::Playing)
	{
		S = State::Failed;
	}
}

void Mission::Enter(size_t I)
{
	Index = I;
	HeldFor = 0.0;
	Over = 0.0;
	StepTime = 0.0;
	Said = 0;
}

TickResult Mission::Tick(double Dt, double Dist, int EnemiesNear, bool bUsing)
{
	TickResult Out;
	const Step* St = Current();
	if (S != State::Playing || !St || !std::isfinite(Dt) || Dt < 0.0)
	{
		return Out;
	}
	StepTime += Dt;
	while (Said < St->Lines.size() && StepTime >= St->Lines[Said].After)
	{
		Out.Lines.push_back(St->Lines[Said]);
		++Said;
	}
	const bool bInside = std::isfinite(Dist) && Dist <= St->Radius;
	bool bFinished = false;
	switch (St->K)
	{
	case Kind::Goto:
	case Kind::Extract:
		bFinished = bInside;
		break;
	case Kind::Clear:
		bFinished = EnemiesNear == 0 && StepTime > 0.5;
		break;
	case Kind::Hold:
		if (bInside)
		{
			HeldFor += Dt;
		}
		bFinished = HeldFor >= St->Seconds;
		if (!bInside && EnemiesNear >= OverrunEnemies)
		{
			Over += Dt;
		}
		else
		{
			Over = std::max(Over - Dt, 0.0);
		}
		if (Over >= OverrunTime && !bFinished)
		{
			S = State::Failed;
			return Out;
		}
		break;
	case Kind::Plant:
		if (bInside && bUsing)
		{
			HeldFor += Dt;
		}
		bFinished = HeldFor >= St->Seconds;
		break;
	}
	if (bFinished)
	{
		Out.bDone = true;
		if (Index + 1 >= Steps.size())
		{
			S = State::Won;
		}
		else
		{
			Enter(Index + 1);
		}
	}
	return Out;
}

double Mission::HoldLeft() const
{
	const Step* St = Current();
	return St && (St->K == Kind::Hold || St->K == Kind::Plant) ? std::max(St->Seconds - HeldFor, 0.0) : 0.0;
}

void Mission::SetFromServer(State InState, size_t InIndex, double InHeld, double InOverrun)
{
	S = InState;
	if (InIndex != Index)
	{
		Enter(std::min(InIndex, Steps.empty() ? size_t(0) : Steps.size() - 1));
	}
	HeldFor = std::isfinite(InHeld) ? InHeld : 0.0;
	Over = std::isfinite(InOverrun) ? InOverrun : 0.0;
}

bool Parse(const std::string& Text, Mission& Out, std::string& Error)
{
	Mission M;
	Step* Cur = nullptr;
	size_t LineNo = 0;
	size_t From = 0;
	while (From <= Text.size())
	{
		size_t To = Text.find('\n', From);
		if (To == std::string::npos)
		{
			To = Text.size();
		}
		std::string L = Text.substr(From, To - From);
		From = To + 1;
		++LineNo;
		if (!L.empty() && L.back() == '\r')
		{
			L.pop_back();
		}
		if (L.empty() || L[0] == '#')
		{
			continue;
		}
		const size_t Eq = L.find('=');
		if (Eq == std::string::npos)
		{
			Error = "line " + std::to_string(LineNo) + ": no '='";
			return false;
		}
		const std::string Key = L.substr(0, Eq);
		const std::string Val = L.substr(Eq + 1);
		double N = 0.0;
		auto Bad = [&Error, LineNo](const std::string& Why) {
			Error = "line " + std::to_string(LineNo) + ": " + Why;
			return false;
		};
		if (Key == "step")
		{
			Step St;
			if (!KindOf(Val, St.K))
			{
				return Bad("unknown step kind '" + Val + "'");
			}
			M.Steps.push_back(St);
			Cur = &M.Steps.back();
		}
		else if (Cur && (Key == "at" || Key == "objective" || Key == "radius" || Key == "seconds" || Key == "count" || Key == "line"))
		{
			if (Key == "at")
			{
				Cur->At = Val;
			}
			else if (Key == "objective")
			{
				Cur->Objective = Val;
			}
			else if (Key == "line")
			{
				const size_t A = Val.find('|');
				const size_t B = A == std::string::npos ? A : Val.find('|', A + 1);
				Line Ln;
				if (B == std::string::npos || !Number(Val.substr(B + 1), Ln.After) || Ln.After < 0.0)
				{
					return Bad("a line is who|say|after");
				}
				Ln.Who = Val.substr(0, A);
				Ln.Say = Val.substr(A + 1, B - A - 1);
				Cur->Lines.push_back(Ln);
			}
			else if (!Number(Val, N) || N < 0.0)
			{
				return Bad("'" + Key + "' needs a number >= 0");
			}
			else if (Key == "radius")
			{
				Cur->Radius = N;
			}
			else if (Key == "seconds")
			{
				Cur->Seconds = N;
			}
			else
			{
				Cur->Count = static_cast<int>(N);
			}
		}
		else if (Key == "id")
		{
			M.Id = Val;
		}
		else if (Key == "title")
		{
			M.TitleKey = Val;
		}
		else if (Key == "map")
		{
			M.Map = Val;
		}
		else if (Key == "time")
		{
			M.Time = Val;
		}
		else if (Key == "briefing")
		{
			M.Briefing.push_back(Val);
		}
		else if (Key == "ally")
		{
			M.Allies.push_back(Val);
		}
		else if (Key == "follow")
		{
			M.bAlliesFollow = Val == "1";
		}
		else if (Key == "xp")
		{
			if (!Number(Val, N) || N < 0.0 || N > 100000.0)
			{
				return Bad("'xp' needs a number 0..100000");
			}
			M.Xp = N;
		}
		else
		{
			return Bad("unknown key '" + Key + "'");
		}
	}
	Out = M;
	return true;
}

std::string NextId(const std::vector<std::string>& Order, const std::vector<std::string>& Done)
{
	for (const std::string& Id : Order)
	{
		if (!Contains(Done, Id))
		{
			return Id;
		}
	}
	return Order.empty() ? std::string() : Order.back();
}

std::vector<std::string> OpenIds(const std::vector<std::string>& Order, const std::vector<std::string>& Done)
{
	std::vector<std::string> Out;
	for (const std::string& Id : Order)
	{
		Out.push_back(Id);
		if (!Contains(Done, Id))
		{
			break;
		}
	}
	return Out;
}

} // namespace Wow::Story
