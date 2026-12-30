// World of Warriors: running a story mission (see WowStoryDirector.h). Standard C++ only.
#include "WowStoryDirector.h"

#include "WowAi.h"

#include <algorithm>
#include <cmath>

namespace Wow::Story
{
namespace
{
	// The bots' all-round notice (Wow::Ai::Brain::NoticeRange) and a little more: no post within it.
	constexpr double SentryKeep = Wow::Ai::Senses::NoticeRange + 3.0;
	constexpr double Turn = 6.283185307179586;

	double Flat(const Vec3& A, const Vec3& B)
	{
		return std::hypot(A.X - B.X, A.Z - B.Z);
	}

	const Vec3* Find(const std::map<std::string, Vec3>& Places, const std::string& Name)
	{
		const auto It = Places.find(Name);
		if (It != Places.end())
		{
			return &It->second;
		}
		const auto Lm = Places.find("landmark");
		return Lm == Places.end() ? nullptr : &Lm->second;
	}
}

std::string Director::Place() const
{
	const Step* St = M.Current();
	return St ? St->At : std::string("landmark");
}

std::string Director::Checkpoint() const
{
	if (M.StepIndex() == 0 || M.StepIndex() >= M.Steps.size())
	{
		return "start";
	}
	return M.Steps[M.StepIndex() - 1].At;
}

bool Director::IsEnemy(int Id) const
{
	return std::find(Mine.begin(), Mine.end(), Id) != Mine.end();
}

void Director::Down(int Id)
{
	if (IsEnemy(Id))
	{
		Fallen[Id] = BodyTime;
	}
}

int Director::AliveMine(const std::vector<Enemy>& Enemies) const
{
	int N = 0;
	for (const Enemy& E : Enemies)
	{
		N += E.bAlive && IsEnemy(E.Id) ? 1 : 0;
	}
	return N;
}

bool Director::StragglersCome(const std::vector<Enemy>& Enemies) const
{
	const Step* St = M.Current();
	if (!St || M.GetState() != State::Playing)
	{
		return false;
	}
	if (St->K == Kind::Rescue)
	{
		return StepElapsed() > GuardsCome && AliveMine(Enemies) > 0;
	}
	return St->K == Kind::Clear && StepElapsed() > StraggleAfter && AliveMine(Enemies) <= Stragglers;
}

void Director::SetMap(const std::map<std::string, Vec3>& InPlaces, const std::vector<Vec3>& InStreets)
{
	Known = InPlaces;
	Streets = InStreets;
}

const Vec3* Director::PostOf(int Id) const
{
	const auto It = Posts.find(Id);
	return It == Posts.end() ? nullptr : &It->second;
}

double Director::AllyHitShare(int Ally) const
{
	const Step* St = M.Current();
	if (M.GetState() != State::Playing || !St || Ally < 0 || Ally != St->EscortAlly)
	{
		return 1.0;
	}
	// On the run to the car it keeps its head down: a mission is not lost to a bullet its player
	// could do nothing about.
	return St->Chase > 0 ? EscortDown : EscortShare;
}

double Director::Mend(double Dt, double Hp)
{
	WardSafe = Hp >= WardHp ? WardSafe + Dt : 0.0;
	if (WardSafe > EscortBreath && Hp > 0.0)
	{
		Hp += EscortMend * Dt;
	}
	WardHp = Hp;
	return Hp;
}

std::vector<Vec3> Director::SpotsAround(const Vec3& At, double Near, double Far, int N, const Vec3* Avoid, double AvoidR,
	const std::vector<std::pair<Vec3, double>>& Clear) const
{
	std::vector<Vec3> Out;
	if (N <= 0)
	{
		return Out;
	}
	std::vector<Vec3> Pool;
	for (const Vec3& P : Streets)
	{
		const double D = Flat(P, At);
		if (D >= Near && D <= Far)
		{
			Pool.push_back(P);
		}
	}
	if (Avoid && AvoidR > 0.0)
	{
		std::vector<Vec3> Kept;
		std::copy_if(Pool.begin(), Pool.end(), std::back_inserter(Kept), [&](const Vec3& P) { return Flat(P, *Avoid) >= AvoidR; });
		if (!Kept.empty())
		{
			Pool = Kept;
		}
	}
	if (!Clear.empty() && !Pool.empty())
	{
		const auto Room = [&Clear](const Vec3& P) {
			double Least = INFINITY;
			for (const auto& [C, R] : Clear)
			{
				Least = std::min(Least, Flat(P, C) - R);
			}
			return Least;
		};
		std::vector<Vec3> Kept;
		std::copy_if(Pool.begin(), Pool.end(), std::back_inserter(Kept), [&](const Vec3& P) { return Room(P) >= 0.0; });
		if (static_cast<int>(Kept.size()) >= N)
		{
			Pool = Kept;
		}
		else
		{
			// Too few clear of them all: the most clear ones (the best the map gives).
			std::stable_sort(Pool.begin(), Pool.end(), [&](const Vec3& A, const Vec3& B) { return Room(A) > Room(B); });
			Pool.resize(std::min(Pool.size(), static_cast<size_t>(std::max(N, 6))));
		}
	}
	if (Pool.empty())
	{
		for (int I = 0; I < N; ++I)
		{
			const double A = Turn * I / N;
			const double R = (Near + Far) * 0.5;
			Out.push_back({At.X + std::sin(A) * R, At.Y, At.Z - std::cos(A) * R});
		}
		return Out;
	}
	std::stable_sort(Pool.begin(), Pool.end(), [&At](const Vec3& A, const Vec3& B) {
		return std::atan2(A.Z - At.Z, A.X - At.X) < std::atan2(B.Z - At.Z, B.X - At.X);
	});
	for (int I = 0; I < N; ++I)
	{
		Out.push_back(Pool[(static_cast<size_t>(I) * Pool.size()) / static_cast<size_t>(N)]);
	}
	return Out;
}

std::vector<Vec3> Director::PickPoints(const Vec3& At, double Radius, int N) const
{
	std::vector<Vec3> Out;
	const std::vector<Vec3> Spots = SpotsAround(At, Radius * 0.35, Radius, N * 3);
	if (Spots.empty())
	{
		return Out;
	}
	// Round the circle first (the spots are in angle order), then any that fit.
	std::vector<size_t> Order;
	for (int I = 0; I < N; ++I)
	{
		Order.push_back((static_cast<size_t>(I) * Spots.size()) / static_cast<size_t>(N));
	}
	for (size_t K = 0; K < Spots.size(); ++K)
	{
		Order.push_back(K);
	}
	for (const double Gap : {SearchApart, 1.0})
	{
		for (const size_t K : Order)
		{
			if (static_cast<int>(Out.size()) >= N)
			{
				break;
			}
			if (std::all_of(Out.begin(), Out.end(), [&](const Vec3& Q) { return Flat(Q, Spots[K]) >= Gap; }))
			{
				Out.push_back(Spots[K]);
			}
		}
	}
	for (int I = 0; static_cast<int>(Out.size()) < N; ++I)
	{
		const double A = Turn * I / N;
		Out.push_back({At.X + std::sin(A) * Radius * 0.6, At.Y, At.Z - std::cos(A) * Radius * 0.6});
	}
	return Out;
}

// The sentries of a stealth step: posted round its place, clear of where the step is to be done
// (they notice anyone near in any light: it could not be won unseen otherwise) and of where the
// player begins it.
void Director::Post(Orders& Out, const Step& St, const Vec3& At) const
{
	std::vector<std::pair<Vec3, double>> Clear;
	double Near = St.GuardNear;
	double Far = 0.0;
	if (St.K == Kind::Search)
	{
		for (const Vec3& P : Points)
		{
			Clear.push_back({P, SentryKeep + SearchReach});
		}
		Near = Near > 0.0 ? Near : St.Radius * 0.3;
		Far = St.Radius * 1.6;
	}
	else
	{
		Clear.push_back({At, SentryKeep + St.Radius});
		Near = std::max(Near > 0.0 ? Near : 12.0, SentryKeep + St.Radius);
		Far = (St.GuardRadius > 0.0 ? St.GuardRadius : 40.0) * 0.8;
	}
	const auto Begins = Known.find(Checkpoint());
	Out.Spots = SpotsAround(At, Near, Far, St.Guards, Begins == Known.end() ? nullptr : &Begins->second, PostApart, Clear);
	Out.Spawn = static_cast<int>(Out.Spots.size());
	Out.SpawnAt = St.At;
	Out.SpawnNear = Near;
	Out.SpawnFar = Far;
	Out.bSentries = true;
}

Orders Director::Begin()
{
	Orders Out;
	if (M.GetState() != State::Briefing)
	{
		return Out;
	}
	M.Begin();
	Out.FriendsToSpawn = Friends;
	// Those who come along wait where the player meets them; a section that holds, at the place.
	Out.FriendsAt = M.bAlliesFollow ? "landmark_approach" : "landmark";
	const Orders First = Enter(0);
	Out.Spawn = First.Spawn;
	Out.SpawnAt = First.SpawnAt;
	Out.SpawnNear = First.SpawnNear;
	Out.SpawnFar = First.SpawnFar;
	Out.Spots = First.Spots;
	Out.bSentries = First.bSentries;
	return Out;
}

Orders Director::Enter(int AliveNow)
{
	Orders Out;
	Elapsed = 0.0;
	FriendsDown.clear();
	Points.clear();
	ChaseLeft = 0;
	ChaseWait = 0.0;
	bHeroFell = false;
	WardHp = WardSafe = 0.0;
	// A search or a stealth step that ended: the mercenaries that were its own withdraw.
	if (bGuards)
	{
		bGuards = false;
		Out.Remove = Mine;
		Mine.clear();
		Posts.clear();
		Fallen.clear();
		AliveNow = 0;
	}
	const Step* St = M.Current();
	if (!St)
	{
		return Out;
	}
	const Vec3* Found = Find(Known, St->At);
	const Vec3 At = Found ? *Found : Vec3{};
	const auto Send = [&Out, St, &At, this](double Near, double Far, int N) {
		Out.Spawn = N;
		Out.SpawnAt = St->At;
		Out.SpawnNear = Near;
		Out.SpawnFar = Far;
		Out.Spots = SpotsAround(At, Near, Far, N);
	};
	if (St->K == Kind::Clear)
	{
		Send(12.0, std::max(12.0, St->Radius * 0.8), St->Count);
	}
	else if (St->K == Kind::Hold)
	{
		WaveLeft = 3.0;
	}
	else if (St->K == Kind::Rescue)
	{
		Send(12.0, std::max(12.0, St->GuardRadius * 0.8), St->Count);
	}
	else if (St->K == Kind::Extract)
	{
		// (Those left of the step before are part of it.)
		ChaseLeft = St->Chase > 0 ? std::max(St->Chase - AliveNow, 1) : 0;
	}
	if (St->K == Kind::Search)
	{
		Points = PickPoints(At, St->Radius, std::min(St->Count, SearchMax));
		if (St->bUnseen)
		{
			Post(Out, *St, At);
		}
		else
		{
			Send(St->Radius * 0.5, St->Radius, St->Guards);
		}
		bGuards = Out.Spawn > 0;
	}
	else if (St->bUnseen && (St->K == Kind::Goto || St->K == Kind::Plant))
	{
		Post(Out, *St, At);
		bGuards = Out.Spawn > 0;
	}
	return Out;
}

Orders Director::Tick(double Dt, const std::map<std::string, Vec3>& Places, const Vec3& Hero, bool bHeroAlive, bool bUsing,
	const std::vector<Enemy>& Enemies, bool bSpotted)
{
	Orders Out;
	if (M.GetState() != State::Playing || !std::isfinite(Dt) || Dt < 0.0)
	{
		return Out;
	}
	Elapsed += Dt;
	Known = Places;
	const Step* St = M.Current();
	const Vec3* At = St ? Find(Places, St->At) : nullptr;
	if (!St || !At)
	{
		return Out;
	}
	const double Dist = bHeroAlive ? std::hypot(Hero.X - At->X, Hero.Z - At->Z) : INFINITY;
	// The enemies in the step's place; in a square to clear, one far off has fled.
	int Near = 0;
	for (const Enemy& E : Enemies)
	{
		if (!E.bAlive || !IsEnemy(E.Id))
		{
			continue;
		}
		const double D = std::hypot(E.At.X - At->X, E.At.Z - At->Z);
		if (St->K == Kind::Clear && D > St->Radius * FledBeyond)
		{
			Out.Remove.push_back(E.Id);
			continue;
		}
		// (A rescue's guards are counted round the captive, a wider ring than it is reached within.)
		Near += D <= (St->K == Kind::Rescue ? St->GuardRadius : St->Radius) ? 1 : 0;
	}
	// (The fled are no longer the mission's: not counted for the hold's room below.)
	for (const int Id : Out.Remove)
	{
		Mine.erase(std::remove(Mine.begin(), Mine.end(), Id), Mine.end());
	}
	if (St->K == Kind::Hold)
	{
		WaveLeft -= Dt;
		if (WaveLeft <= 0.0)
		{
			WaveLeft = HoldEvery;
			const int Room = HoldMax - AliveMine(Enemies);
			Out.Spawn = std::max(0, std::min(HoldWave, Room));
			Out.SpawnAt = St->At;
			Out.SpawnNear = HoldNear;
			Out.SpawnFar = HoldFar;
			Out.Spots = SpotsAround(*At, HoldNear, HoldFar, Out.Spawn);
		}
	}
	// A rescue's guards, called and still not come: those out of sight have fled (some are shut in
	// by the walls, and the captive would wait for ever).
	if (St->K == Kind::Rescue && Elapsed > GuardsFlee && bHeroAlive)
	{
		for (const Enemy& E : Enemies)
		{
			if (E.bAlive && IsEnemy(E.Id) && !E.bInSight)
			{
				Out.Remove.push_back(E.Id);
				Near -= Flat(E.At, *At) <= St->GuardRadius ? 1 : 0;
			}
		}
	}
	// A search: a point reached is collected.
	if (St->K == Kind::Search && bHeroAlive)
	{
		for (size_t I = 0; I < Points.size(); ++I)
		{
			if (Flat(Hero, Points[I]) <= SearchReach)
			{
				M.MarkFound(static_cast<int>(I));
			}
		}
	}
	// The way out, with some after the player.
	if (St->K == Kind::Extract && St->Chase > 0)
	{
		if (bHeroFell && bHeroAlive)
		{
			// Back on their feet: those standing over them have moved off, and half of the rest
			// have given up, those nearest the car first. A few come again.
			std::vector<const Enemy*> Left;
			for (const Enemy& E : Enemies)
			{
				if (E.bAlive && IsEnemy(E.Id))
				{
					Left.push_back(&E);
				}
			}
			std::stable_sort(Left.begin(), Left.end(), [At](const Enemy* A, const Enemy* B) { return Flat(A->At, *At) < Flat(B->At, *At); });
			for (size_t I = 0; I < Left.size(); ++I)
			{
				if (I < (Left.size() + 1) / 2 || Flat(Left[I]->At, Hero) < ChaseNear)
				{
					Out.Remove.push_back(Left[I]->Id);
				}
			}
			ChaseLeft = Left.size() > 1 ? std::min(ChaseLeft, 1) : 0;
			ChaseWait = ChaseAgain * 0.5;
		}
		bHeroFell = !bHeroAlive;
		if (ChaseLeft > 0 && bHeroAlive && (ChaseWait -= Dt) <= 0.0)
		{
			ChaseWait = ChaseAgain;
			const int N = Elapsed < 1.0 ? (ChaseLeft + 1) / 2 : ChaseLeft;
			ChaseLeft -= N;
			Out.Spawn = N;
			Out.SpawnAt = St->At;
			Out.SpawnNear = ChaseNear;
			Out.SpawnFar = ChaseFar;
			Out.Spots = SpotsAround(Hero, ChaseNear, ChaseFar, N, At, ChaseOffCar);
		}
	}
	// A minute into clearing with the last few still up: they have fled.
	if (St->K == Kind::Clear && Elapsed > StragglersFlee && Near <= Stragglers)
	{
		for (const Enemy& E : Enemies)
		{
			if (E.bAlive && IsEnemy(E.Id) && std::find(Out.Remove.begin(), Out.Remove.end(), E.Id) == Out.Remove.end())
			{
				Out.Remove.push_back(E.Id);
			}
		}
		Near = 0;
	}
	const TickResult R = M.Tick(Dt, Dist, Near, bUsing && bHeroAlive, FriendsDown.count(St->EscortAlly) > 0, bSpotted && bHeroAlive);
	Out.Lines = R.Lines;
	Out.bFailed = M.GetState() == State::Failed;
	if (R.bDone)
	{
		Out.bStepDone = true;
		if (M.GetState() == State::Won)
		{
			Out.bWon = true;
			for (const Step& S : M.Steps)
			{
				if (S.K == Kind::Plant && S.bBlast)
				{
					Out.Blasts.push_back(S.At);
				}
			}
		}
		else
		{
			const Orders Next = Enter(AliveMine(Enemies));
			Out.Remove.insert(Out.Remove.end(), Next.Remove.begin(), Next.Remove.end());
			if (Next.Spawn > 0)
			{
				Out.Spawn = Next.Spawn;
				Out.SpawnAt = Next.SpawnAt;
				Out.SpawnNear = Next.SpawnNear;
				Out.SpawnFar = Next.SpawnFar;
				Out.Spots = Next.Spots;
				Out.bSentries = Next.bSentries;
			}
		}
	}
	// The fallen lie a while, then go.
	for (auto It = Fallen.begin(); It != Fallen.end();)
	{
		It->second -= Dt;
		if (It->second <= 0.0)
		{
			Out.Remove.push_back(It->first);
			It = Fallen.erase(It);
		}
		else
		{
			++It;
		}
	}
	for (const int Id : Out.Remove)
	{
		Mine.erase(std::remove(Mine.begin(), Mine.end(), Id), Mine.end());
		Fallen.erase(Id);
		Posts.erase(Id);
	}
	return Out;
}

} // namespace Wow::Story
