#include "WowLiving.h"

#include <cmath>

namespace Wow::Living
{

Kind KindOf(const std::string& Key)
{
	static const struct
	{
		const char* Name;
		Kind K;
	} Names[] = {{"delivery", Kind::Delivery}, {"escort", Kind::Escort}, {"hunt", Kind::Hunt}, {"clear", Kind::Clear}, {"goto", Kind::Goto},
		{"talk", Kind::Talk}};
	for (const auto& N : Names)
	{
		if (Key == N.Name)
		{
			return N.K;
		}
	}
	return Kind::None;
}

const char* KindKey(Kind K)
{
	switch (K)
	{
	case Kind::Delivery:
		return "delivery";
	case Kind::Escort:
		return "escort";
	case Kind::Hunt:
		return "hunt";
	case Kind::Clear:
		return "clear";
	case Kind::Goto:
		return "goto";
	case Kind::Talk:
		return "talk";
	default:
		return "";
	}
}

namespace
{
// "living:" and a UUID's 36 characters (hex digits and dashes), as the backend makes them.
bool IsMissionId(const std::string& Id)
{
	static const std::string Prefix = "living:";
	if (Id.size() != Prefix.size() + 36 || Id.compare(0, Prefix.size(), Prefix) != 0)
	{
		return false;
	}
	for (size_t I = Prefix.size(); I < Id.size(); ++I)
	{
		const char Ch = Id[I];
		if (!((Ch >= '0' && Ch <= '9') || (Ch >= 'a' && Ch <= 'f') || Ch == '-'))
		{
			return false;
		}
	}
	return true;
}
} // namespace

bool Valid(const Step& S)
{
	switch (S.K)
	{
	case Kind::Delivery:
		return !S.From.empty() && !S.To.empty() && S.From != S.To;
	case Kind::Escort:
		return !S.Escort.empty();
	case Kind::Hunt:
		return !S.Animal.empty() && S.Count >= 1 && S.Count <= 20;
	case Kind::Clear:
		return !S.Place.empty() && S.Count >= 1 && S.Count <= 20;
	case Kind::Goto:
		return !S.Place.empty();
	case Kind::Talk:
		return !S.Npc.empty();
	default:
		return false;
	}
}

bool Valid(const Card& C)
{
	if (!IsMissionId(C.Id) || C.Npc.empty() || C.Money < 0 || !std::isfinite(C.Xp) || C.Xp < 0.0 || C.Steps.empty()
		|| C.Steps.size() > MaxSteps)
	{
		return false;
	}
	int Escorts = 0;
	for (const Step& S : C.Steps)
	{
		if (!Valid(S))
		{
			return false;
		}
		Escorts += S.K == Kind::Escort ? 1 : 0;
	}
	return Escorts <= 1;
}

double HoursFor(Kind K, const Balance& B)
{
	switch (K)
	{
	case Kind::Delivery:
		return B.LivingDeliveryHours;
	case Kind::Hunt:
		return B.LivingHuntHours;
	case Kind::Clear:
		return B.LivingClearHours;
	case Kind::Escort:
		return B.LivingEscortHours;
	case Kind::Goto:
	case Kind::Talk:
		return B.LivingStepHours;
	default:
		return 0.0;
	}
}

const char* CanTalk(double DistanceM, double SinceCombatS, double SinceLastLineS, const Balance& B)
{
	if (!(DistanceM <= B.LivingTalkRange))
	{
		return "living.err_far";
	}
	if (!(SinceCombatS >= B.LivingCalmSeconds))
	{
		return "living.err_fighting";
	}
	if (!(SinceLastLineS >= B.LivingTalkCooldown))
	{
		return "living.err_wait";
	}
	return nullptr;
}

std::string ClampLine(const std::string& Utf8, int MaxChars)
{
	std::string Out;
	int Chars = 0;
	bool bSpace = false;
	size_t I = 0;
	while (I < Utf8.size() && Chars < MaxChars)
	{
		const unsigned char Lead = static_cast<unsigned char>(Utf8[I]);
		size_t Len = 0;
		if (Lead < 0x80)
		{
			Len = 1;
		}
		else if ((Lead & 0xE0) == 0xC0 && Lead >= 0xC2)
		{
			Len = 2;
		}
		else if ((Lead & 0xF0) == 0xE0)
		{
			Len = 3;
		}
		else if ((Lead & 0xF8) == 0xF0 && Lead <= 0xF4)
		{
			Len = 4;
		}
		bool bGood = Len > 0 && I + Len <= Utf8.size();
		for (size_t K = 1; bGood && K < Len; ++K)
		{
			bGood = (static_cast<unsigned char>(Utf8[I + K]) & 0xC0) == 0x80;
		}
		if (!bGood)
		{
			++I;  // a malformed byte: dropped
			continue;
		}
		// The code point, to drop the control and direction-override characters.
		std::uint32_t Cp = Len == 1 ? Lead : (Len == 2 ? (Lead & 0x1Fu) : (Len == 3 ? (Lead & 0x0Fu) : (Lead & 0x07u)));
		for (size_t K = 1; K < Len; ++K)
		{
			Cp = (Cp << 6) | (static_cast<unsigned char>(Utf8[I + K]) & 0x3Fu);
		}
		const bool bWhite = Cp == ' ' || Cp == '\t' || Cp == '\n' || Cp == '\r';
		const bool bControl = (Cp < 0x20 && !bWhite) || Cp == 0x7F || (Cp >= 0x200B && Cp <= 0x200F) || (Cp >= 0x202A && Cp <= 0x202E)
			|| (Cp >= 0x2066 && Cp <= 0x2069);
		if (bControl)
		{
			I += Len;
			continue;
		}
		if (bWhite)
		{
			bSpace = !Out.empty();
			I += Len;
			continue;
		}
		if (bSpace)
		{
			if (Chars + 1 >= MaxChars)
			{
				break;
			}
			Out.push_back(' ');
			++Chars;
			bSpace = false;
		}
		Out.append(Utf8, I, Len);
		++Chars;
		I += Len;
	}
	return Out;
}

const Step& Run::Now() const
{
	static const Step None;
	return Active() && Index >= 0 && Index < static_cast<int>(Mission.Steps.size()) ? Mission.Steps[static_cast<size_t>(Index)] : None;
}

std::string Run::Target() const
{
	const Step& S = Now();
	switch (S.K)
	{
	case Kind::Delivery:
		return bPicked ? S.To : S.From;
	case Kind::Clear:
	case Kind::Goto:
		return S.Place;
	case Kind::Escort:
		return S.Escort;
	case Kind::Talk:
		return S.Npc;
	default:
		return std::string();
	}
}

Outcome Run::Here(Result R, const char* Key) const
{
	Outcome O{R, Key, Mission.Id};
	O.Got = Count;
	O.Need = Now().K == Kind::Delivery ? 1 : Now().Count;
	O.Step = Index;
	O.Steps = static_cast<int>(Mission.Steps.size());
	return O;
}

Outcome Run::Accept(const Card& C, double NowHours, const Balance& B)
{
	if (Active())
	{
		return {Result::Busy, "living.busy", Mission.Id};
	}
	if (!Valid(C) || !std::isfinite(NowHours))
	{
		return {Result::Invalid, "living.npc_confused", C.Id};
	}
	Mission = C;
	Index = 0;
	bPicked = false;
	Count = 0;
	double Hours = 0.0;
	for (const Step& S : C.Steps)
	{
		Hours += HoursFor(S.K, B);
	}
	Until = Hours > 0.0 ? NowHours + Hours : -1.0;
	return Here(Result::Accepted, "living.accepted");
}

Outcome Run::Advance()
{
	if (Index + 1 >= static_cast<int>(Mission.Steps.size()))
	{
		return End(Result::Done, "living.done");
	}
	++Index;
	bPicked = false;
	Count = 0;
	return Here(Result::StepDone, "living.step");
}

Outcome Run::End(Result R, const char* Key)
{
	Outcome O = Here(R, Key);
	Mission = Card();
	Until = -1.0;
	Index = 0;
	bPicked = false;
	Count = 0;
	return O;
}

Outcome Run::Arrive(const std::string& Point)
{
	const Step& S = Now();
	if (!Active() || Point.empty())
	{
		return {};
	}
	if (S.K == Kind::Goto && Point == S.Place)
	{
		return Advance();
	}
	if (S.K != Kind::Delivery)
	{
		return {};
	}
	if (!bPicked && Point == S.From)
	{
		bPicked = true;
		return Here(Result::Picked, "living.picked");
	}
	if (bPicked && Point == S.To)
	{
		return Advance();
	}
	return {};
}

Outcome Run::Talked(const std::string& Npc)
{
	if (!Active() || Now().K != Kind::Talk || Npc.empty() || Npc != Now().Npc)
	{
		return {};
	}
	return Advance();
}

Outcome Run::Killed(const std::string& Animal)
{
	if (!Active() || Now().K != Kind::Hunt || Animal != Now().Animal)
	{
		return {};
	}
	if (++Count >= Now().Count)
	{
		return Advance();
	}
	return Here(Result::Progress, "living.progress");
}

Outcome Run::RaiderDown(double DistanceM, const Balance& B)
{
	if (!Active() || Now().K != Kind::Clear || !(DistanceM <= B.LivingClearRadius))
	{
		return {};
	}
	if (++Count >= Now().Count)
	{
		return Advance();
	}
	return Here(Result::Progress, "living.progress");
}

Outcome Run::EscortEnded(const std::string& EscortId, bool bArrived)
{
	if (!Active() || Now().K != Kind::Escort || EscortId != Now().Escort)
	{
		return {};
	}
	return bArrived ? Advance() : End(Result::Failed, "living.failed");
}

Outcome Run::Check(double NowHours)
{
	if (!Active() || Until < 0.0 || !(NowHours > Until))
	{
		return {};
	}
	return End(Result::Failed, "living.late");
}

Outcome Run::Lose()
{
	if (!Active() || Now().K != Kind::Delivery || !bPicked)
	{
		return {};
	}
	return End(Result::Failed, "living.lost");
}

Outcome Run::Abandon()
{
	if (!Active())
	{
		return {};
	}
	return End(Result::Failed, "living.abandoned");
}

void Run::Restore(const Saved& S)
{
	if (!Valid(S.Mission) || S.Index < 0 || S.Index >= static_cast<int>(S.Mission.Steps.size()))
	{
		*this = Run();
		return;
	}
	Mission = S.Mission;
	Index = S.Index;
	Until = std::isfinite(S.Until) ? S.Until : -1.0;
	const Step& Cur = Mission.Steps[static_cast<size_t>(Index)];
	bPicked = Cur.K == Kind::Delivery && S.bPicked;
	Count = S.Count < 0 ? 0 : (S.Count > Cur.Count ? Cur.Count : S.Count);
}

} // namespace Wow::Living
