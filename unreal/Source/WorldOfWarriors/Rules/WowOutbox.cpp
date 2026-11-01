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

bool Outbox::Add(const std::string& Id, const std::string& Body, double Now, const std::string& Route, const std::string& Lane)
{
	if (Id.empty() || Done.count(Id) != 0 || Has(Id))
	{
		return false;
	}
	Queue.push_back({Id, Body, Route, Lane, 0, Now, false});
	return true;
}

bool Outbox::HasLane(const std::string& Lane) const
{
	return std::any_of(Queue.begin(), Queue.end(), [&Lane](const Pending& P) { return P.Lane == Lane; });
}

bool Outbox::HasInLane(const std::string& Lane, const std::string& Prefix) const
{
	return std::any_of(Queue.begin(), Queue.end(),
		[&](const Pending& P) { return P.Lane == Lane && P.Id.compare(0, Prefix.size(), Prefix) == 0; });
}

int Outbox::DropLane(const std::string& Lane, const std::string& Prefix)
{
	const size_t Before = Queue.size();
	Queue.erase(std::remove_if(Queue.begin(), Queue.end(),
					[&](const Pending& P) { return P.Lane == Lane && !P.bInFlight && P.Id.compare(0, Prefix.size(), Prefix) == 0; }),
		Queue.end());
	return static_cast<int>(Before - Queue.size());
}

int Outbox::MoveLanes(const std::string& IdPrefix, const std::string& FromPrefix, const std::string& ToPrefix)
{
	int N = 0;
	for (Pending& P : Queue)
	{
		if (!P.bInFlight && P.Id.compare(0, IdPrefix.size(), IdPrefix) == 0 && P.Lane.compare(0, FromPrefix.size(), FromPrefix) == 0)
		{
			P.Lane = ToPrefix + P.Lane.substr(FromPrefix.size());
			++N;
		}
	}
	return N;
}

std::vector<Pending> Outbox::TakeDead()
{
	std::vector<Pending> Out;
	Out.swap(Dead);
	return Out;
}

std::vector<Pending> Outbox::Due(double Now, size_t Max)
{
	std::vector<Pending> Out;
	// A lane is held by its oldest entry: nothing behind it goes before it has.
	std::set<std::string> Held;
	for (Pending& P : Queue)
	{
		if (Out.size() >= Max)
		{
			break;
		}
		if (!P.Lane.empty())
		{
			if (Held.count(P.Lane) != 0)
			{
				continue;
			}
			Held.insert(P.Lane);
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
	for (auto It = Queue.begin(); It != Queue.end(); ++It)
	{
		Pending& P = *It;
		if (P.Id == Id && P.Attempts >= MaxAttempts)
		{
			// Given up: a person looks at it (the lane goes on without it).
			P.bInFlight = false;
			Dead.push_back(P);
			Remember(Id);
			Queue.erase(It);
			return;
		}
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
		if (!P.Route.empty() || !P.Lane.empty())
		{
			Out += "\t" + Escape(P.Route);
		}
		if (!P.Lane.empty())
		{
			Out += "\t" + Escape(P.Lane);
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
		// id, attempts, body[, route[, lane]] (no field holds a raw tab: they are escaped).
		std::vector<std::string> Fields;
		size_t From = 0;
		for (;;)
		{
			const size_t Tab = Line.find('\t', From);
			Fields.push_back(Line.substr(From, Tab == std::string::npos ? std::string::npos : Tab - From));
			if (Tab == std::string::npos)
			{
				break;
			}
			From = Tab + 1;
		}
		std::string Id;
		std::string Body;
		std::string Route;
		std::string Lane;
		if (Fields.size() < 3 || Fields.size() > 5 || !Unescape(Fields[0], Id) || !Unescape(Fields[2], Body)
			|| (Fields.size() > 3 && !Unescape(Fields[3], Route)) || (Fields.size() > 4 && !Unescape(Fields[4], Lane)))
		{
			bOk = false;
			continue;
		}
		const int Attempts = std::atoi(Fields[1].c_str());
		if (Add(Id, Body, Now, Route, Lane))
		{
			Queue.back().Attempts = std::max(0, Attempts);
		}
	}
	return bOk;
}

} // namespace Wow::Backend
