#include "WowLiving.h"

#include <cmath>

namespace Wow::Living
{

Kind KindOf(const std::string& Key)
{
	if (Key == "delivery")
	{
		return Kind::Delivery;
	}
	if (Key == "escort")
	{
		return Kind::Escort;
	}
	if (Key == "hunt")
	{
		return Kind::Hunt;
	}
	if (Key == "clear")
	{
		return Kind::Clear;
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

bool Valid(const Card& C)
{
	if (!IsMissionId(C.Id) || C.Npc.empty() || C.Money < 0 || !std::isfinite(C.Xp) || C.Xp < 0.0)
	{
		return false;
	}
	switch (C.K)
	{
	case Kind::Delivery:
		return !C.From.empty() && !C.To.empty() && C.From != C.To;
	case Kind::Escort:
		return !C.Escort.empty();
	case Kind::Hunt:
		return !C.Animal.empty() && C.Count >= 1 && C.Count <= 20;
	case Kind::Clear:
		return !C.Place.empty() && C.Count >= 1 && C.Count <= 20;
	default:
		return false;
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

std::string Run::Target() const
{
	switch (Mission.K)
	{
	case Kind::Delivery:
		return bPicked ? Mission.To : Mission.From;
	case Kind::Clear:
		return Mission.Place;
	default:
		return std::string();
	}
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
	bPicked = false;
	Count = 0;
	double Hours = -1.0;
	switch (C.K)
	{
	case Kind::Delivery:
		Hours = B.LivingDeliveryHours;
		break;
	case Kind::Hunt:
		Hours = B.LivingHuntHours;
		break;
	case Kind::Clear:
		Hours = B.LivingClearHours;
		break;
	case Kind::Escort:
		Hours = B.LivingEscortHours;
		break;
	default:
		break;
	}
	Until = Hours > 0.0 ? NowHours + Hours : -1.0;
	Outcome O{Result::Accepted, "living.accepted", C.Id};
	O.Need = C.K == Kind::Hunt || C.K == Kind::Clear ? C.Count : 0;
	return O;
}

Outcome Run::End(Result R, const char* Key)
{
	Outcome O{R, Key, Mission.Id};
	O.Got = Count;
	O.Need = Mission.Count;
	Mission = Card();
	Until = -1.0;
	bPicked = false;
	Count = 0;
	return O;
}

Outcome Run::Arrive(const std::string& Point)
{
	if (!Active() || Mission.K != Kind::Delivery || Point.empty())
	{
		return {};
	}
	if (!bPicked && Point == Mission.From)
	{
		bPicked = true;
		return {Result::Picked, "living.picked", Mission.Id};
	}
	if (bPicked && Point == Mission.To)
	{
		return End(Result::Done, "living.done");
	}
	return {};
}

Outcome Run::Killed(const std::string& Animal)
{
	if (!Active() || Mission.K != Kind::Hunt || Animal != Mission.Animal)
	{
		return {};
	}
	if (++Count >= Mission.Count)
	{
		return End(Result::Done, "living.done");
	}
	Outcome O{Result::Progress, "living.progress", Mission.Id};
	O.Got = Count;
	O.Need = Mission.Count;
	return O;
}

Outcome Run::RaiderDown(double DistanceM, const Balance& B)
{
	if (!Active() || Mission.K != Kind::Clear || !(DistanceM <= B.LivingClearRadius))
	{
		return {};
	}
	if (++Count >= Mission.Count)
	{
		return End(Result::Done, "living.done");
	}
	Outcome O{Result::Progress, "living.progress", Mission.Id};
	O.Got = Count;
	O.Need = Mission.Count;
	return O;
}

Outcome Run::EscortEnded(const std::string& EscortId, bool bArrived)
{
	if (!Active() || Mission.K != Kind::Escort || EscortId != Mission.Escort)
	{
		return {};
	}
	return bArrived ? End(Result::Done, "living.done") : End(Result::Failed, "living.failed");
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
	if (!Active() || Mission.K != Kind::Delivery || !bPicked)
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
	if (!Valid(S.Mission))
	{
		*this = Run();
		return;
	}
	Mission = S.Mission;
	Until = std::isfinite(S.Until) ? S.Until : -1.0;
	bPicked = S.Mission.K == Kind::Delivery && S.bPicked;
	Count = S.Count < 0 ? 0 : (S.Count > S.Mission.Count ? S.Mission.Count : S.Count);
}

} // namespace Wow::Living
