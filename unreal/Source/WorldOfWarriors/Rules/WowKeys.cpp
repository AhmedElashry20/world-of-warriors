#include "WowKeys.h"

#include "WowCombat.h"

#include <algorithm>

namespace Wow::Keys
{

Bindings::Bindings(std::vector<Slot> InSlots) : All(std::move(InSlots))
{
	Reset();
}

const Slot* Bindings::Find(const std::string& Id) const
{
	for (const Slot& S : All)
	{
		if (S.Id() == Id)
		{
			return &S;
		}
	}
	return nullptr;
}

std::string Bindings::Key(const std::string& Id) const
{
	const auto It = Now.find(Id);
	return It == Now.end() ? std::string() : It->second;
}

bool Bindings::Allowed(const Slot& S, const std::string& Key)
{
	return !Key.empty() && Key != "Escape" && Key != "Gamepad_Special_Right" && IsPad(Key) == IsPad(S.Default);
}

std::vector<std::string> Bindings::Bind(const std::string& Id, const std::string& Key)
{
	std::vector<std::string> Lost;
	const Slot* S = Find(Id);
	if (!S || !Allowed(*S, Key))
	{
		return Lost;
	}
	const std::string Old = this->Key(Id);
	if (Old == Key)
	{
		return Lost;
	}
	for (const Slot& Other : All)
	{
		const std::string OtherId = Other.Id();
		if (OtherId == Id || Other.Place != S->Place || this->Key(OtherId) != Key)
		{
			continue;
		}
		Now[OtherId] = Other.Action == S->Action ? Old : std::string();
		Lost.push_back(OtherId);
	}
	Now[Id] = Key;
	return Lost;
}

void Bindings::Clear(const std::string& Id)
{
	if (Find(Id))
	{
		Now[Id].clear();
	}
}

void Bindings::Reset()
{
	Now.clear();
	for (const Slot& S : All)
	{
		Now[S.Id()] = S.Default;
	}
}

void Bindings::Reset(const std::string& Id)
{
	if (const Slot* S = Find(Id))
	{
		Bind(Id, S->Default);
	}
}

std::map<std::string, std::string> Bindings::Changes() const
{
	std::map<std::string, std::string> Out;
	for (const Slot& S : All)
	{
		const std::string K = Key(S.Id());
		if (K != S.Default)
		{
			Out[S.Id()] = K;
		}
	}
	return Out;
}

void Bindings::Load(const std::map<std::string, std::string>& Saved)
{
	Reset();
	for (const Slot& S : All)
	{
		const auto It = Saved.find(S.Id());
		if (It != Saved.end() && (It->second.empty() || Allowed(S, It->second)))
		{
			Now[S.Id()] = It->second;
		}
	}
	// (Two slots of one place on one key: a file edited by hand, or a default added later that a
	// player's choice already uses. A choice keeps it over a default, then the first slot does.)
	for (size_t I = 0; I < All.size(); ++I)
	{
		for (size_t J = I + 1; J < All.size(); ++J)
		{
			const std::string A = All[I].Id();
			const std::string B = All[J].Id();
			if (Now[A].empty() || Now[A] != Now[B] || All[I].Place != All[J].Place)
			{
				continue;
			}
			const bool bKeepB = Now[A] == All[I].Default && Now[B] != All[J].Default;
			// (The game's own defaults may share a key on purpose: the d-pad's up eats, or moves on the sheet.)
			if (Now[A] == All[I].Default && Now[B] == All[J].Default)
			{
				continue;
			}
			Now[bKeepB ? A : B] = std::string();
		}
	}
}

std::vector<std::string> Bindings::Unbound() const
{
	std::vector<std::string> Out;
	for (const Slot& S : All)
	{
		if (IsPad(S.Default) || !Key(S.Id()).empty())
		{
			continue;
		}
		bool bOther = false;
		for (const Slot& O : All)
		{
			bOther = bOther || (O.Action == S.Action && !IsPad(O.Default) && !Key(O.Id()).empty());
		}
		if (!bOther && std::find(Out.begin(), Out.end(), S.Action) == Out.end())
		{
			Out.push_back(S.Action);
		}
	}
	return Out;
}

uint32_t Toggles::Step(uint32_t Held, uint32_t Mask)
{
	const uint32_t Pressed = Held & ~Was;
	Was = Held;
	On &= Mask;
	On ^= Pressed & Mask;
	// One of a kind at a time: the last pressed stays.
	constexpr uint32_t Leans = Input::LeanLeft | Input::LeanRight;
	constexpr uint32_t Lows = Input::Crouch | Input::Prone;
	for (const uint32_t Pair : {Leans, Lows})
	{
		const uint32_t New = Pressed & Pair & On;
		if (New != 0)
		{
			On &= ~Pair | New;
		}
	}
	// Up and running: a jump or the sprint ends the crouch, the crawl, the lean and the aim (as every
	// shooter with taps does); starting a reload does not.
	if ((Pressed & (Input::Jump | Input::Sprint)) != 0)
	{
		On &= ~(Lows | Leans | Input::Aim);
	}
	return (Held & ~Mask) | On;
}

}  // namespace Wow::Keys
