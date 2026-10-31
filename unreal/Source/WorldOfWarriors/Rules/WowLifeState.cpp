// World of Warriors: a Life character's state between servers (see WowLifeState.h).
#include "WowLifeState.h"

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <sstream>

namespace Wow::LifeSave
{
namespace
{
	constexpr int Version = 1;

	std::string Num(double V)
	{
		if (!std::isfinite(V) || V < 0.0)
		{
			V = 0.0;  // (what Read takes: never NaN, never below zero)
		}
		char Buf[40];
		std::snprintf(Buf, sizeof(Buf), "%.17g", V);
		return Buf;
	}

	bool ToDouble(const std::string& S, double Lo, double Hi, double& Out)
	{
		if (S.empty() || S.size() > 32)
		{
			return false;
		}
		char* End = nullptr;
		const double V = std::strtod(S.c_str(), &End);
		if (End != S.c_str() + S.size() || !std::isfinite(V) || V < Lo || V > Hi)
		{
			return false;
		}
		Out = V;
		return true;
	}

	bool ToInt(const std::string& S, long long Lo, long long Hi, long long& Out)
	{
		if (S.empty() || S.size() > 20)
		{
			return false;
		}
		char* End = nullptr;
		const long long V = std::strtoll(S.c_str(), &End, 10);
		if (End != S.c_str() + S.size() || V < Lo || V > Hi)
		{
			return false;
		}
		Out = V;
		return true;
	}

	bool ToInt(const std::string& S, int Lo, int Hi, int& Out)
	{
		long long V = 0;
		if (!ToInt(S, static_cast<long long>(Lo), static_cast<long long>(Hi), V))
		{
			return false;
		}
		Out = static_cast<int>(V);
		return true;
	}

	std::vector<std::string> Split(const std::string& S, char By)
	{
		std::vector<std::string> Out;
		if (S.empty())
		{
			return Out;
		}
		std::string Cur;
		for (const char C : S)
		{
			if (C == By)
			{
				Out.push_back(Cur);
				Cur.clear();
			}
			else
			{
				Cur += C;
			}
		}
		Out.push_back(Cur);
		return Out;
	}

	// "id/ammo/reserve" (id empty: no gun; an id that is not plain is written as none).
	std::string GunText(const Loadout::Kit::Gun& G)
	{
		if (G.Id.empty() || !PlainId(G.Id))
		{
			return "/0/0";
		}
		auto Clamp = [](int V, int Hi) { return V < 0 ? 0 : (V > Hi ? Hi : V); };
		return G.Id + "/" + std::to_string(Clamp(G.Ammo, 1000)) + "/" + std::to_string(Clamp(G.Reserve, 10000));
	}

	bool ReadGun(const std::string& S, Loadout::Kit::Gun& G)
	{
		const std::vector<std::string> P = Split(S, '/');
		return P.size() == 3 && (P[0].empty() || PlainId(P[0])) && ToInt(P[1], 0, 1000, G.Ammo) && ToInt(P[2], 0, 10000, G.Reserve)
			&& ((G.Id = P[0]), true);
	}
}

bool PlainId(const std::string& Id)
{
	if (Id.empty() || Id.size() > 64)
	{
		return false;
	}
	for (const char C : Id)
	{
		const bool bOk = (C >= 'a' && C <= 'z') || (C >= 'A' && C <= 'Z') || (C >= '0' && C <= '9') || C == '.' || C == '_' || C == '-' || C == ':';
		if (!bOk)
		{
			return false;
		}
	}
	return true;
}

std::string Write(const State& S)
{
	std::ostringstream O;
	O << "v=" << Version << "\n";
	O << "health=" << Num(S.Health) << "\nfatigue=" << Num(S.Fatigue) << "\nhunger=" << Num(S.Hunger) << "\nthirst=" << Num(S.Thirst)
	  << "\nflask=" << Num(S.FlaskMl) << "\nvest=" << Num(S.Vest) << "\nhelmet=" << Num(S.Helmet) << "\n";
	O << "bleed=" << Num(S.BleedRate) << "\nleg=" << (S.bLegWound ? 1 : 0) << "\narm=" << (S.bArmWound ? 1 : 0) << "\n";
	if (S.bKit)
	{
		const Loadout::Kit& K = S.Kit;
		auto C = [](int V, int Hi) { return V < 0 ? 0 : (V > Hi ? Hi : V); };
		O << "kit=" << GunText(K.Primary) << "," << GunText(K.Pistol) << "," << GunText(K.Primary2) << "," << C(K.Slot, 3) << "," << C(K.Grenades, 20)
		  << "," << C(K.Smokes, 20) << "," << C(K.Flashes, 20) << "," << C(K.Bandages, 50) << "," << C(K.Kits, 50) << "\n";
	}
	O << "daily=";
	bool bFirst = true;
	for (const auto& [Source, Day] : S.Daily)
	{
		if (PlainId(Source))
		{
			O << (bFirst ? "" : ",") << Source << "@" << Day;
			bFirst = false;
		}
	}
	O << "\ntaken_day=" << S.TakenDay << "\ntaken=";
	bFirst = true;
	for (const std::string& T : S.TakenToday)
	{
		if (PlainId(T))
		{
			O << (bFirst ? "" : ",") << T;
			bFirst = false;
		}
	}
	// A job whose ids are not plain is left out whole (it would not read back).
	const Jobs::Run::Saved Empty;
	const bool bJob = !S.Job.JobId.empty() && PlainId(S.Job.JobId) && PlainId(S.Job.Dest) && (S.Job.Inst.empty() || PlainId(S.Job.Inst));
	Jobs::Run::Saved J = bJob ? S.Job : Empty;
	J.DoneDay = S.Job.DoneDay;
	J.Done = S.Job.Done < 0 ? 0 : (S.Job.Done > 1000 ? 1000 : S.Job.Done);
	O << "\njob=" << J.JobId << "," << J.Dest << "," << J.Inst << "," << Num(J.Until) << "," << J.Pay << "," << Num(J.Xp) << "," << Num(J.Kg)
	  << "," << J.DoneDay << "," << J.Done << "\n";
	const Escort::Run::Counts& E = S.Escorts;
	O << "escorts=" << E.DoneDay << "," << E.Done << "," << E.StartDay << "," << E.Starts << "\n";
	// A Living World mission, whole or not at all (ids plain, the card one the game can play):
	// "living" its id, person, money, xp, deadline, step, parcel, count; "living_steps" the steps,
	// ';' between them, '|' between a step's fields (kind, from, to, escort, animal, place, person, count).
	const Living::Card& L = S.Living.Mission;
	bool bPlain = S.bLiving && Living::Valid(L) && PlainId(L.Id) && PlainId(L.Npc);
	std::ostringstream Steps;
	for (size_t I = 0; bPlain && I < L.Steps.size(); ++I)
	{
		const Living::Step& T = L.Steps[I];
		for (const std::string* F : {&T.From, &T.To, &T.Escort, &T.Animal, &T.Place, &T.Npc})
		{
			bPlain = bPlain && (F->empty() || PlainId(*F));
		}
		Steps << (I ? ";" : "") << Living::KindKey(T.K) << "|" << T.From << "|" << T.To << "|" << T.Escort << "|" << T.Animal << "|" << T.Place
			  << "|" << T.Npc << "|" << T.Count;
	}
	if (bPlain)
	{
		O << "living=" << L.Id << "," << L.Npc << "," << L.Money << "," << Num(L.Xp) << "," << Num(S.Living.Until) << "," << S.Living.Index << ","
		  << (S.Living.bPicked ? 1 : 0) << "," << S.Living.Count << "\n";
		O << "living_steps=" << Steps.str() << "\n";
	}
	return O.str();
}

bool Read(const std::string& Text, State& Out)
{
	if (Text.size() > 16384)
	{
		return false;
	}
	std::map<std::string, std::string> Lines;
	for (const std::string& L : Split(Text, '\n'))
	{
		if (L.empty())
		{
			continue;
		}
		const size_t Eq = L.find('=');
		if (Eq == std::string::npos || Lines.count(L.substr(0, Eq)) != 0)
		{
			return false;
		}
		Lines[L.substr(0, Eq)] = L.substr(Eq + 1);
	}
	auto Get = [&Lines](const char* Key, std::string& V) {
		const auto It = Lines.find(Key);
		if (It == Lines.end())
		{
			return false;
		}
		V = It->second;
		return true;
	};
	std::string V;
	int Ver = 0;
	if (!Get("v", V) || !ToInt(V, 1, 1000, Ver) || Ver != Version)
	{
		return false;
	}
	State S;
	const std::pair<const char*, double*> Nums[] = {{"health", &S.Health}, {"fatigue", &S.Fatigue}, {"hunger", &S.Hunger}, {"thirst", &S.Thirst},
		{"flask", &S.FlaskMl}, {"vest", &S.Vest}, {"helmet", &S.Helmet}};
	for (const auto& [Key, To] : Nums)
	{
		if (!Get(Key, V) || !ToDouble(V, 0.0, 100000.0, *To))
		{
			return false;
		}
	}
	// Wounds: optional (an older text has none); present, they must read.
	if (Get("bleed", V) && !ToDouble(V, 0.0, 100.0, S.BleedRate))
	{
		return false;
	}
	int Flag = 0;
	if (Get("leg", V))
	{
		if (!ToInt(V, 0, 1, Flag))
		{
			return false;
		}
		S.bLegWound = Flag == 1;
	}
	if (Get("arm", V))
	{
		if (!ToInt(V, 0, 1, Flag))
		{
			return false;
		}
		S.bArmWound = Flag == 1;
	}
	if (Get("kit", V))
	{
		const std::vector<std::string> P = Split(V, ',');
		Loadout::Kit& K = S.Kit;
		if (P.size() != 9 || !ReadGun(P[0], K.Primary) || !ReadGun(P[1], K.Pistol) || !ReadGun(P[2], K.Primary2) || !ToInt(P[3], 0, 3, K.Slot)
			|| !ToInt(P[4], 0, 20, K.Grenades) || !ToInt(P[5], 0, 20, K.Smokes) || !ToInt(P[6], 0, 20, K.Flashes) || !ToInt(P[7], 0, 50, K.Bandages)
			|| !ToInt(P[8], 0, 50, K.Kits))
		{
			return false;
		}
		S.bKit = true;
	}
	if (!Get("daily", V))
	{
		return false;
	}
	for (const std::string& D : Split(V, ','))
	{
		const size_t At = D.rfind('@');
		int Day = 0;
		if (At == std::string::npos || !PlainId(D.substr(0, At)) || !ToInt(D.substr(At + 1), -1000000, 1000000, Day))
		{
			return false;
		}
		S.Daily[D.substr(0, At)] = Day;
	}
	if (!Get("taken_day", V) || !ToInt(V, -1, 1000000, S.TakenDay) || !Get("taken", V))
	{
		return false;
	}
	for (const std::string& T : Split(V, ','))
	{
		if (!PlainId(T))
		{
			return false;
		}
		S.TakenToday.push_back(T);
	}
	if (!Get("job", V))
	{
		return false;
	}
	{
		const std::vector<std::string> P = Split(V, ',');
		Jobs::Run::Saved& J = S.Job;
		long long Pay = 0;
		if (P.size() != 9 || (!P[0].empty() && !PlainId(P[0])) || (!P[1].empty() && !PlainId(P[1])) || (!P[2].empty() && !PlainId(P[2]))
			|| !ToDouble(P[3], -1e9, 1e9, J.Until) || !ToInt(P[4], 0LL, 1000000000LL, Pay) || !ToDouble(P[5], 0.0, 100000.0, J.Xp)
			|| !ToDouble(P[6], 0.0, 1000.0, J.Kg) || !ToInt(P[7], -1, 1000000, J.DoneDay) || !ToInt(P[8], 0, 1000, J.Done))
		{
			return false;
		}
		J.JobId = P[0];
		J.Dest = P[1];
		J.Inst = P[2];
		J.Pay = Pay;
		// A job is whole or none: an id without a place (or the other way) is damage.
		if (J.JobId.empty() != J.Dest.empty())
		{
			return false;
		}
	}
	if (!Get("escorts", V))
	{
		return false;
	}
	{
		const std::vector<std::string> P = Split(V, ',');
		Escort::Run::Counts& E = S.Escorts;
		if (P.size() != 4 || !ToInt(P[0], -1, 1000000, E.DoneDay) || !ToInt(P[1], 0, 1000, E.Done) || !ToInt(P[2], -1, 1000000, E.StartDay)
			|| !ToInt(P[3], 0, 1000, E.Starts))
		{
			return false;
		}
	}
	// A Living World mission: optional; present, it must read whole and be playable.
	if (Get("living", V))
	{
		const std::vector<std::string> P = Split(V, ',');
		Living::Card& L = S.Living.Mission;
		long long Money = 0;
		int Picked = 0;
		std::string Steps;
		if (P.size() != 8 || !PlainId(P[0]) || !PlainId(P[1]) || !ToInt(P[2], 0LL, 1000000LL, Money) || !ToDouble(P[3], 0.0, 100000.0, L.Xp)
			|| !ToDouble(P[4], -1e9, 1e9, S.Living.Until) || !ToInt(P[5], 0, static_cast<int>(Living::MaxSteps) - 1, S.Living.Index)
			|| !ToInt(P[6], 0, 1, Picked) || !ToInt(P[7], 0, 20, S.Living.Count) || !Get("living_steps", Steps))
		{
			return false;
		}
		L.Id = P[0];
		L.Npc = P[1];
		L.Money = Money;
		S.Living.bPicked = Picked == 1;
		for (const std::string& One : Split(Steps, ';'))
		{
			const std::vector<std::string> F = Split(One, '|');
			if (F.size() != 8)
			{
				return false;
			}
			for (size_t I = 1; I < 7; ++I)
			{
				if (!F[I].empty() && !PlainId(F[I]))
				{
					return false;
				}
			}
			Living::Step T;
			T.K = Living::KindOf(F[0]);
			T.From = F[1];
			T.To = F[2];
			T.Escort = F[3];
			T.Animal = F[4];
			T.Place = F[5];
			T.Npc = F[6];
			if (!ToInt(F[7], 0, 20, T.Count))
			{
				return false;
			}
			L.Steps.push_back(T);
		}
		if (!Living::Valid(L) || S.Living.Index >= static_cast<int>(L.Steps.size()))
		{
			return false;
		}
		S.bLiving = true;
	}
	Out = S;
	return true;
}

} // namespace Wow::LifeSave
