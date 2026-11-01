// World of Warriors: running a story mission (see WowStoryDirector.h). Standard C++ only.
#include "WowStoryDirector.h"

#include <algorithm>
#include <cmath>

namespace Wow::Story
{
namespace
{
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
	return St && St->K == Kind::Clear && M.GetState() == State::Playing && StepElapsed() > StraggleAfter && AliveMine(Enemies) <= Stragglers;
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
	Orders First = Enter();
	Out.Spawn = First.Spawn;
	Out.SpawnAt = First.SpawnAt;
	Out.SpawnNear = First.SpawnNear;
	Out.SpawnFar = First.SpawnFar;
	return Out;
}

Orders Director::Enter()
{
	Orders Out;
	Elapsed = 0.0;
	const Step* St = M.Current();
	if (!St)
	{
		return Out;
	}
	if (St->K == Kind::Clear)
	{
		Out.Spawn = St->Count;
		Out.SpawnAt = St->At;
		Out.SpawnNear = 12.0;
		Out.SpawnFar = std::max(12.0, St->Radius * 0.8);
	}
	else if (St->K == Kind::Hold)
	{
		WaveLeft = 3.0;
	}
	return Out;
}

Orders Director::Tick(double Dt, const std::map<std::string, Vec3>& Places, const Vec3& Hero, bool bHeroAlive, bool bUsing,
	const std::vector<Enemy>& Enemies)
{
	Orders Out;
	if (M.GetState() != State::Playing || !std::isfinite(Dt) || Dt < 0.0)
	{
		return Out;
	}
	Elapsed += Dt;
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
		Near += D <= St->Radius ? 1 : 0;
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
	const TickResult R = M.Tick(Dt, Dist, Near, bUsing && bHeroAlive);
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
				if (S.K == Kind::Plant)
				{
					Out.Blasts.push_back(S.At);
				}
			}
		}
		else
		{
			const Orders Next = Enter();
			if (Out.Spawn == 0)
			{
				Out.Spawn = Next.Spawn;
				Out.SpawnAt = Next.SpawnAt;
				Out.SpawnNear = Next.SpawnNear;
				Out.SpawnFar = Next.SpawnFar;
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
	}
	return Out;
}

} // namespace Wow::Story
