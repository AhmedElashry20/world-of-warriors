// World of Warriors: townspeople (see WowTown.h). Standard C++ only.
#include "WowTown.h"

#include <algorithm>
#include <cmath>

namespace Wow::Town
{
namespace
{
	Vec3 Flat(const Vec3& V)
	{
		return {V.X, 0.0, V.Z};
	}

	Vec3 MoveToward(const Vec3& From, const Vec3& To, double Delta)
	{
		const Vec3 D = To - From;
		const double L = D.Length();
		return L <= Delta || L < 1e-9 ? To : From + D * (Delta / L);
	}

	Vec3 Away(const Vec3& Pos, const Vec3& From)
	{
		const Vec3 D = Flat(Pos - From);
		const double L = D.Length();
		if (L < 0.01 || L > PersonalSpace)
		{
			return {};
		}
		return D * ((PersonalSpace - L) * 1.8 / L);
	}

	// How near to `Of` a way from `From` passes.
	double Passes(const Vec3& From, const std::vector<Vec3>& Way, const Vec3& Of)
	{
		double Closest = Flat(From - Of).Length();
		Vec3 A = From;
		for (const Vec3& B : Way)
		{
			const Vec3 Seg = Flat(B - A);
			const double L2 = Seg.Dot(Seg);
			const double T = L2 > 1e-9 ? Math::Clamp(Flat(Of - A).Dot(Seg) / L2, 0.0, 1.0) : 0.0;
			Closest = std::min(Closest, Flat(A + Seg * T - Of).Length());
			A = B;
		}
		return Closest;
	}

	double YawOf(const Vec3& V)
	{
		return std::atan2(-V.X, -V.Z);
	}
}

Townsfolk::Townsfolk(std::vector<Vec3> InStreets, std::vector<Spot> InStalls, std::vector<Spot> InBenches, int Count, uint64_t Seed)
	: Streets(std::move(InStreets)), Stalls(std::move(InStalls)), Benches(std::move(InBenches)), Rng(Seed)
{
	if (Streets.empty())
	{
		return;
	}
	for (int I = 0; I < Count; ++I)
	{
		Person P;
		P.Pos = Streets[Pick(Streets.size())];
		P.Yaw = Next01() * 2.0 * Math::Pi;
		P.Pace = Between(1.0, 1.4);
		Folk.push_back(P);
	}
}

void Townsfolk::SetPosts(std::vector<Post> P)
{
	Posts = std::move(P);
	for (size_t I = 0; I < Folk.size(); ++I)
	{
		Person& Q = Folk[I];
		Q.Own = I < Posts.size() ? static_cast<int>(I) : -1;
		if (Q.Own >= 0)
		{
			const Post& O = Posts[I];
			Q.Pos = O.S.At;
			Q.Yaw = Q.Face = O.S.Face;
			Q.G = {true, O.Kind, O.S.At, O.S.Face, 0.0, -1};
			Q.Now = O.Kind;
			Q.Route.clear();
		}
	}
}

double Townsfolk::Next01()
{
	return static_cast<double>(Math::Mix(Rng++) >> 11) * (1.0 / 9007199254740992.0);
}

std::vector<Vec3> Townsfolk::Way(const Vec3& From, const Vec3& To) const
{
	if (Route)
	{
		std::vector<Vec3> W = Route(From, To);
		if (!W.empty())
		{
			return W;
		}
	}
	return {To};
}

void Townsfolk::SetShelters(std::vector<Spot> S)
{
	Shelters = std::move(S);
	Houses.clear();
	for (size_t K = 0; K < Shelters.size(); ++K)
	{
		const auto Same = std::find_if(Houses.begin(), Houses.end(), [&](const std::vector<size_t>& H)
		{
			const Vec3 Off = Shelters[H.front()].At - Shelters[K].At;
			return Flat(Off).Length() < RoomSize && std::fabs(Off.Y) < 1.5;
		});
		if (Same != Houses.end())
		{
			Same->push_back(K);
		}
		else
		{
			Houses.push_back({K});
		}
	}
}

void Townsfolk::Tick(double Dt, const std::vector<Vec3>& Others)
{
	if (!std::isfinite(Dt) || Dt <= 0.0)
	{
		return;
	}
	int Turned = 0;
	for (size_t I = 0; I < Folk.size(); ++I)
	{
		Person& P = Folk[I];
		if (P.bScared && Turned < FleePerTick)
		{
			P.bScared = false;
			++Turned;
			Flee(I);
		}
		P.Fear = std::max(P.Fear - Dt, 0.0);
		if (P.Now == Doing::Walk)
		{
			Walk(I, Dt, Others);
		}
		else
		{
			Activity(I, Dt);
		}
	}
}

void Townsfolk::Walk(size_t I, double Dt, const std::vector<Vec3>& Others)
{
	Person& P = Folk[I];
	Vec3 Desired;
	if (P.Route.empty())
	{
		Arrive(I);
	}
	else
	{
		const Vec3 Target = P.Route.front();
		const Vec3 To = Flat(Target - P.Pos);
		const double Dist = To.Length();
		const bool bLast = P.Route.size() == 1;
		// Each corner cut a little before the turn (none by a doorway: there are walls to it); eased in to the final spot.
		if ((!bLast && Dist < (P.bIndoors ? std::max(0.3, P.Vel.Length() * Dt * 1.2) : 1.6)) || (bLast && Dist < (P.Shelter >= 0 ? 0.25 : 0.12)))
		{
			P.Route.erase(P.Route.begin());
		}
		// The height follows the way (its points are on the ground: the walk itself is flat).
		if (Dist > 1e-6)
		{
			P.Pos.Y += (Target.Y - P.Pos.Y) * std::min(1.0, P.Vel.Length() * Dt / Dist);
		}
		double Speed = P.Fear > 0.0 || P.Shelter >= 0 ? FleeSpeed + (P.Pace - 1.2) : P.Pace;
		if (bLast)
		{
			Speed *= Math::Clamp(Dist / 1.4, P.Shelter < 0 ? 0.12 : 0.3, 1.0);
		}
		if (Dist > 0.001)
		{
			Desired = To * (Speed / Dist);
		}
	}
	Desired = Desired + Separation(I, Others);
	P.Vel = MoveToward(P.Vel, Desired, Accel * Dt);
	P.Pos = P.Pos + P.Vel * Dt;
	if (P.Vel.Length() > 0.15)
	{
		P.Yaw = Math::LerpAngle(P.Yaw, YawOf(P.Vel), 1.0 - std::exp(-Turn * Dt));
	}
}

Vec3 Townsfolk::Separation(size_t I, const std::vector<Vec3>& Others) const
{
	Vec3 Push;
	// (Those who run in at one door go in together, and who is in a house is in nobody's way.)
	const Person& P = Folk[I];
	for (size_t J = 0; J < Folk.size(); ++J)
	{
		const Person& Q = Folk[J];
		if (J != I && Q.Now != Doing::Inside && !(P.Shelter >= 0 && P.Shelter == Q.Shelter))
		{
			Push = Push + Away(Folk[I].Pos, Folk[J].Pos);
		}
	}
	for (const Vec3& O : Others)
	{
		Push = Push + Away(Folk[I].Pos, O) * 1.5;
	}
	return Push;
}

void Townsfolk::Arrive(size_t I)
{
	Person& P = Folk[I];
	if (!P.G.bSet)
	{
		Choose(I);
		return;
	}
	if (P.Shelter >= 0)
	{
		// In at the door: gone from the street till it has been quiet, his face to the way he came.
		P.Now = Doing::Inside;
		P.Face = P.Vel.Length() > 0.05 ? YawOf(-P.Vel) : P.Yaw;
		P.Vel = {};
		P.Timer = P.G.Time;
		return;
	}
	P.bIndoors = false;
	P.Now = P.G.Kind;
	P.Timer = P.G.Time;
	P.Face = P.G.Face;
	if (P.G.Kind == Doing::Talk && P.G.Partner >= 0 && static_cast<size_t>(P.G.Partner) < Folk.size())
	{
		Person& Other = Folk[static_cast<size_t>(P.G.Partner)];
		Other.Face = YawOf(Flat(P.Pos - Other.Pos));
		Other.Timer = P.G.Time;
		Other.Swap = 0.0;
		P.Swap = 0.0;
		P.bTalking = true;
		Other.bTalking = false;
	}
}

void Townsfolk::Activity(size_t I, double Dt)
{
	Person& P = Folk[I];
	if (P.Now == Doing::Inside)
	{
		P.Timer -= Dt;
		P.Yaw = Math::LerpAngle(P.Yaw, P.Face, 1.0 - std::exp(-Turn * Dt));
		if (P.Timer <= 0.0 && P.Fear <= 0.0)
		{
			// Out again, the way he went in.
			P.Shelter = -1;
			P.bIndoors = true;
			Finish(I);
		}
		return;
	}
	if (P.Own >= 0 && P.Now == Posts[static_cast<size_t>(P.Own)].Kind)
	{
		// At his own place all day.
		P.Vel = {};
		P.Pos = P.Pos.Lerp(P.G.At, 1.0 - std::exp(-4.0 * Dt));
		P.Yaw = Math::LerpAngle(P.Yaw, P.Face, 1.0 - std::exp(-3.0 * Dt));
		return;
	}
	P.Vel = MoveToward(P.Vel, {}, Accel * 2.0 * Dt);
	P.Pos = P.Pos + P.Vel * Dt;
	P.Yaw = Math::LerpAngle(P.Yaw, P.Face, 1.0 - std::exp(-3.0 * Dt));
	if ((P.Now == Doing::Talk || P.Now == Doing::Listen) && P.Partner >= 0 && static_cast<size_t>(P.Partner) < Folk.size())
	{
		// Partners take turns: one talks, the other listens, swapping every few seconds.
		Person& Other = Folk[static_cast<size_t>(P.Partner)];
		P.Swap -= Dt;
		if (P.Swap <= 0.0 && P.bTalking)
		{
			P.Swap = Between(2.5, 5.0);
			Other.Swap = P.Swap;
			P.bTalking = false;
			Other.bTalking = true;
		}
		P.Now = P.bTalking ? Doing::Talk : Doing::Listen;
	}
	P.Timer -= Dt;
	if (P.Timer <= 0.0)
	{
		Finish(I);
	}
}

void Townsfolk::Finish(size_t I)
{
	Person& P = Folk[I];
	if (P.Partner >= 0 && static_cast<size_t>(P.Partner) < Folk.size())
	{
		Person& Other = Folk[static_cast<size_t>(P.Partner)];
		Other.Partner = -1;
		Other.Now = Doing::Walk;
		Other.G = Goal{};
		Other.Route.clear();
	}
	P.Partner = -1;
	P.Now = Doing::Walk;
	P.G = Goal{};
	P.Route.clear();
}

bool Townsfolk::Taken(const Vec3& At) const
{
	for (const Person& P : Folk)
	{
		if (P.G.bSet && Flat(P.G.At - At).Length() < 0.5)
		{
			return true;
		}
	}
	return false;
}

void Townsfolk::Choose(size_t I)
{
	Person& P = Folk[I];
	if (P.Own >= 0)
	{
		// (Back to his place after a fright.)
		const Post& O = Posts[static_cast<size_t>(P.Own)];
		P.G = {true, O.Kind, O.S.At, O.S.Face, 0.0, -1};
		P.Route = Way(P.Pos, O.S.At);
		return;
	}
	const double R = Next01();
	Goal G;
	if (R < 0.3 && !Stalls.empty())
	{
		const Spot& S = Stalls[Pick(Stalls.size())];
		if (!Taken(S.At))
		{
			G = {true, Doing::Shop, S.At, S.Face, Between(6.0, 14.0), -1};
		}
	}
	else if (R < 0.45 && !Benches.empty())
	{
		const Spot& B = Benches[Pick(Benches.size())];
		if (!Taken(B.At))
		{
			G = {true, Doing::Sit, B.At, B.Face, Between(15.0, 35.0), -1};
		}
	}
	else if (R < 0.65)
	{
		// The nearest free person within reach, standing or walking: a walker stops and waits.
		int Best = -1;
		double BestD = TalkReach;
		for (size_t K = 0; K < Folk.size(); ++K)
		{
			const Person& Q = Folk[K];
			const bool bFree = Q.Partner < 0 && Q.Own < 0 && Q.Shelter < 0 && !Q.bScared && (Q.Now == Doing::Walk || Q.Now == Doing::Look || Q.Now == Doing::Wait || Q.Now == Doing::Idle);
			const double D = Flat(Q.Pos - P.Pos).Length();
			if (K != I && bFree && Q.Fear <= 0.0 && D < BestD)
			{
				BestD = D;
				Best = static_cast<int>(K);
			}
		}
		if (Best >= 0)
		{
			Person& Other = Folk[static_cast<size_t>(Best)];
			Other.Route.clear();
			Other.G = Goal{};
			Other.bTalking = false;
			Other.Swap = 0.0;
			// Stand 1.3 m in front of them; they turn to face us on arrival.
			const Vec3 Ahead = Math::Direction(Other.Yaw, 0.0);
			G = {true, Doing::Talk, Other.Pos + Ahead * 1.3, YawOf(Ahead * -1.0), Between(12.0, 25.0), Best};
			P.Partner = Best;
			Other.Partner = static_cast<int>(I);
			Other.Now = Doing::Listen;
			Other.Timer = 60.0;
		}
	}
	if (!G.bSet)
	{
		static const Doing Kinds[] = {Doing::Look, Doing::Wait, Doing::Idle};
		G = {true, Kinds[Pick(3)], Streets[Pick(Streets.size())], Next01() * 2.0 * Math::Pi, Between(3.0, 10.0), -1};
	}
	P.G = G;
	P.Route = Way(P.Pos, G.At);
	if (Route && G.Partner < 0 && P.Route.size() == 1 && Flat(G.At - P.Pos).Length() > NoWayApart && Route(P.Pos, G.At).empty())
	{
		// (No way there: a look round where he is, not a walk through the walls.)
		P.G = {true, Doing::Look, P.Pos, P.Yaw, Between(2.0, 4.0), -1};
		P.Route = {P.Pos};
	}
}

void Townsfolk::HearShot(const Vec3& From)
{
	for (Person& P : Folk)
	{
		if (Flat(P.Pos - From).Length() > FearRange)
		{
			continue;
		}
		const bool bRunning = P.Fear > 0.0 || P.Shelter >= 0;
		P.Fear = Between(12.0, 20.0);
		if (P.Now == Doing::Inside)
		{
			P.Timer = std::max(P.Timer, P.Fear + Between(6.0, 12.0));
		}
		else if (!bRunning)
		{
			P.bScared = true;
			P.Shot = From;
		}
	}
}

// Into the open house that is quickest to get into without going towards the shot; false: there is none.
bool Townsfolk::TakeShelter(size_t I)
{
	Person& P = Folk[I];
	const double Here = Flat(P.Pos - P.Shot).Length();
	std::vector<std::pair<double, size_t>> Near;
	std::vector<int> Taken(Shelters.size(), 0);
	for (const Person& Q : Folk)
	{
		if (Q.Shelter >= 0)
		{
			++Taken[static_cast<size_t>(Q.Shelter)];
		}
	}
	for (const std::vector<size_t>& H : Houses)
	{
		const double D = Flat(Shelters[H.front()].At - P.Pos).Length();
		if (D >= ShelterReach)
		{
			continue;
		}
		// (The place in it that has the fewest.)
		int In = 0;
		size_t Free = H.front();
		for (const size_t K : H)
		{
			In += Taken[K];
			Free = Taken[K] < Taken[Free] ? K : Free;
		}
		if (In < ShelterPeople)
		{
			Near.push_back({D, Free});
		}
	}
	std::sort(Near.begin(), Near.end());
	if (Near.size() > ShelterTried)
	{
		Near.resize(ShelterTried);
	}
	double BestScore = -1e18;
	int Best = -1;
	std::vector<Vec3> BestWay;
	for (const auto& [D, K] : Near)
	{
		// (The best a way could score is its straight line's: no need to ask for one that cannot win.)
		if (-D <= BestScore)
		{
			continue;
		}
		const std::vector<Vec3> W = Route ? Route(P.Pos, Shelters[K].At) : std::vector<Vec3>{Shelters[K].At};
		if (W.empty())
		{
			continue;
		}
		double Length = 0.0;
		Vec3 Before = P.Pos;
		for (const Vec3& Q : W)
		{
			Length += Flat(Q - Before).Length();
			Before = Q;
		}
		// Every metre nearer the shot the way comes counts as five more to run.
		const double Score = -Length - 5.0 * (Here - Passes(P.Pos, W, P.Shot));
		if (Length <= ShelterWay && Score > BestScore)
		{
			Best = static_cast<int>(K);
			BestWay = W;
			BestScore = Score;
		}
	}
	if (Best < 0)
	{
		return false;
	}
	P.Shelter = Best;
	const Spot& S = Shelters[static_cast<size_t>(Best)];
	P.G = {true, Doing::Inside, S.At, S.Face, P.Fear + Between(6.0, 12.0), -1};
	P.Route = BestWay;
	P.bIndoors = true;
	return true;
}

void Townsfolk::Flee(size_t I)
{
	Person& P = Folk[I];
	const Vec3 From = P.Shot;
	Finish(I);
	if (TakeShelter(I))
	{
		return;
	}
	// Far from the shot, by a way that never leads back past it (the closest it comes counts).
	const double Here = Flat(P.Pos - From).Length();
	Vec3 Best = P.Pos;
	std::vector<Vec3> BestWay = {P.Pos};
	double BestScore = -1e18;
	// (The ways of the best few by a first guess only: a way is a navigation query. The guess:
	// far from the shot, and a straight line there that does not pass near it.)
	auto Guess = [&](const Vec3& S) {
		const Vec3 Seg = Flat(S - P.Pos);
		const double L2 = Seg.Dot(Seg);
		const double T = L2 > 1e-9 ? Math::Clamp(Flat(From - P.Pos).Dot(Seg) / L2, 0.0, 1.0) : 0.0;
		const double Pass = Flat(P.Pos + Seg * T - From).Length();
		return Flat(S - From).Length() + 4.0 * (std::min(Pass, Here) - Here);
	};
	std::vector<Vec3> Far = Streets;
	std::sort(Far.begin(), Far.end(), [&Guess](const Vec3& A, const Vec3& B) { return Guess(A) > Guess(B); });
	if (Far.size() > FleeTried)
	{
		Far.resize(FleeTried);
	}
	for (const Vec3& S : Far)
	{
		// A spot the navigation cannot reach is no way out (not a straight run through a wall).
		const std::vector<Vec3> W = Route ? Route(P.Pos, S) : std::vector<Vec3>{S};
		if (W.empty())
		{
			continue;
		}
		const double Score = Flat(S - From).Length() + 4.0 * (Passes(P.Pos, W, From) - Here) + Next01() * 3.0;
		if (Score > BestScore)
		{
			Best = S;
			BestWay = W;
			BestScore = Score;
		}
	}
	const Vec3 AwayFrom = Flat(Best - From);
	P.G = {true, Doing::Look, Best, YawOf(AwayFrom), P.Fear, -1};
	P.Route = BestWay;
}

} // namespace Wow::Town
