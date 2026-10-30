// World of Warriors: the backend outbox (see WowOutbox.h). Standard C++ only.
#include "WowOutbox.h"

#include <algorithm>
#include <cstdlib>

namespace Wow::Backend
{
namespace
{
	std::string Escape(const std::string& S)
	{
		std::string Out;
		for (const char C : S)
		{
			switch (C)
			{
			case '\\': Out += "\\\\"; break;
			case '\t': Out += "\\t"; break;
			case '\n': Out += "\\n"; break;
			case '\r': Out += "\\r"; break;
			default: Out += C;
			}
		}
		return Out;
	}

	bool Unescape(const std::string& S, std::string& Out)
	{
		Out.clear();
		for (size_t I = 0; I < S.size(); ++I)
		{
			if (S[I] != '\\')
			{
				Out += S[I];
				continue;
			}
			if (++I >= S.size())
			{
				return false;
			}
			switch (S[I])
			{
			case '\\': Out += '\\'; break;
			case 't': Out += '\t'; break;
			case 'n': Out += '\n'; break;
			case 'r': Out += '\r'; break;
			default: return false;
			}
		}
		return true;
	}
}

bool Outbox::Has(const std::string& Id) const
{
	return std::any_of(Queue.begin(), Queue.end(), [&Id](const Pending& P) { return P.Id == Id; });
}

bool Outbox::Add(const std::string& Id, const std::string& Body, double Now, const std::string& Route)
{
	if (Id.empty() || Done.count(Id) != 0 || Has(Id))
	{
		return false;
	}
	Queue.push_back({Id, Body, Route, 0, Now, false});
	return true;
}

std::vector<Pending> Outbox::Due(double Now, size_t Max)
{
	std::vector<Pending> Out;
	if (bInOrder)
	{
		if (!Queue.empty() && Max > 0 && !Queue.front().bInFlight && Queue.front().NextTry <= Now)
		{
			Pending& P = Queue.front();
			P.bInFlight = true;
			++P.Attempts;
			Out.push_back(P);
		}
		return Out;
	}
	for (Pending& P : Queue)
	{
		if (Out.size() >= Max)
		{
			break;
		}
		if (!P.bInFlight && P.NextTry <= Now)
		{
			P.bInFlight = true;
			++P.Attempts;
			Out.push_back(P);
		}
	}
	return Out;
}

void Outbox::Remember(const std::string& Id)
{
	if (Done.insert(Id).second)
	{
		DoneOrder.push_back(Id);
		if (DoneOrder.size() > RememberDone)
		{
			Done.erase(DoneOrder.front());
			DoneOrder.pop_front();
		}
	}
}

void Outbox::Succeeded(const std::string& Id)
{
	Queue.erase(std::remove_if(Queue.begin(), Queue.end(), [&Id](const Pending& P) { return P.Id == Id; }), Queue.end());
	Remember(Id);
}

void Outbox::Refused(const std::string& Id)
{
	Succeeded(Id);
}

void Outbox::Failed(const std::string& Id, double Now)
{
	for (Pending& P : Queue)
	{
		if (P.Id == Id)
		{
			P.bInFlight = false;
			const double Delay = std::min(MaxDelay, FirstDelay * static_cast<double>(1ull << std::min(P.Attempts - 1, 16)));
			P.NextTry = Now + Delay;
			return;
		}
	}
}

std::string Outbox::Save() const
{
	std::string Out;
	for (const Pending& P : Queue)
	{
		Out += Escape(P.Id) + "\t" + std::to_string(P.Attempts) + "\t" + Escape(P.Body);
		if (!P.Route.empty())
		{
			Out += "\t" + Escape(P.Route);
		}
		Out += "\n";
	}
	return Out;
}

bool Outbox::Load(const std::string& Text, double Now)
{
	size_t Start = 0;
	bool bOk = true;
	while (Start < Text.size())
	{
		size_t End = Text.find('\n', Start);
		if (End == std::string::npos)
		{
			End = Text.size();
		}
		const std::string Line = Text.substr(Start, End - Start);
		Start = End + 1;
		if (Line.empty())
		{
			continue;
		}
		const size_t A = Line.find('\t');
		const size_t B = A == std::string::npos ? std::string::npos : Line.find('\t', A + 1);
		const size_t C = B == std::string::npos ? std::string::npos : Line.find('\t', B + 1);
		std::string Id;
		std::string Body;
		std::string Route;
		const std::string BodyText = C == std::string::npos ? Line.substr(B == std::string::npos ? 0 : B + 1) : Line.substr(B + 1, C - B - 1);
		if (B == std::string::npos || !Unescape(Line.substr(0, A), Id) || !Unescape(BodyText, Body)
			|| (C != std::string::npos && (!Unescape(Line.substr(C + 1), Route) || Route.find('\t') != std::string::npos)))
		{
			bOk = false;
			continue;
		}
		const int Attempts = std::atoi(Line.substr(A + 1, B - A - 1).c_str());
		if (Add(Id, Body, Now, Route))
		{
			Queue.back().Attempts = std::max(0, Attempts);
		}
	}
	return bOk;
}

} // namespace Wow::Backend
