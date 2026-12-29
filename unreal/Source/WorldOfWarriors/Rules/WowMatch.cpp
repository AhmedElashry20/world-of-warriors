// World of Warriors: match rules (see WowMatch.h). Standard C++ only.
#include "WowMatch.h"

#include <algorithm>
#include <cmath>

namespace Wow
{

// ---- Team match --------------------------------------------------------------------------

TeamMatch::TeamMatch(const MatchRules& R) : Rules(R), Clock(R.Warmup) {}

int TeamMatch::Count(int Team, bool bHumansOnly) const
{
	int N = 0;
	for (const auto& [Id, T] : TeamOf)
	{
		if (T == Team && (!bHumansOnly || Id > 0))
		{
			++N;
		}
	}
	return N;
}

int TeamMatch::Join(int Id)
{
	const auto It = TeamOf.find(Id);
	if (It != TeamOf.end())
	{
		return It->second;
	}
	const int H0 = Count(0, true);
	const int H1 = Count(1, true);
	const int Team = H0 < H1 || (H0 == H1 && Count(0) <= Count(1)) ? 0 : 1;
	TeamOf[Id] = Team;
	PlayerStats[Id] = {};
	return Team;
}

void TeamMatch::Leave(int Id)
{
	TeamOf.erase(Id);
	PlayerStats.erase(Id);
}

int TeamMatch::ABot(int Team, const std::vector<int>& Skip) const
{
	for (const auto& [Id, T] : TeamOf)
	{
		if (Id < 0 && T == Team && std::find(Skip.begin(), Skip.end(), Id) == Skip.end())
		{
			return Id;
		}
	}
	return 0;
}

TeamMatch::BotChange TeamMatch::BalanceBots(int NextBotId)
{
	BotChange Change;
	std::vector<int> AddTeams;
	for (int Team = 0; Team < Teams; ++Team)
	{
		int Have = Count(Team);
		while (Have > Rules.TeamSize)
		{
			const int Bot = ABot(Team, Change.Removed);
			if (Bot == 0)
			{
				break;
			}
			Change.Removed.push_back(Bot);
			--Have;
		}
		while (Have < Rules.TeamSize)
		{
			AddTeams.push_back(Team);
			++Have;
		}
	}
	int Id = NextBotId;
	for (const int Team : AddTeams)
	{
		while (TeamOf.count(Id) != 0)
		{
			--Id;
		}
		TeamOf[Id] = Team;
		PlayerStats[Id] = {};
		Change.Added.push_back(Id);
		--Id;
	}
	for (const int Bot : Change.Removed)
	{
		Leave(Bot);
	}
	return Change;
}

int TeamMatch::TeamFor(int Id) const
{
	const auto It = TeamOf.find(Id);
	return It == TeamOf.end() ? -1 : It->second;
}

bool TeamMatch::Enemies(int A, int B) const
{
	return TeamFor(A) != TeamFor(B) && TeamFor(A) >= 0 && TeamFor(B) >= 0;
}

bool TeamMatch::CanDamage(int Shooter, int Victim) const
{
	return CurrentPhase == Phase::Playing && (Rules.bFriendlyFire || Enemies(Shooter, Victim) || Shooter == Victim);
}

int TeamMatch::MatchXp(int Score, int WinnerTeam, int Team)
{
	const int Bonus = WinnerTeam == Draw ? DrawXp : (WinnerTeam == Team ? WinXp : LossXp);
	return std::max(Score, 0) / 10 + Bonus;
}

void TeamMatch::AddScore(int Id, int Points)
{
	const auto It = PlayerStats.find(Id);
	if (CurrentPhase == Phase::Playing && It != PlayerStats.end())
	{
		It->second.Score += Points;
	}
}

bool TeamMatch::OnKill(int Killer, int Victim, bool bHead)
{
	if (CurrentPhase != Phase::Playing)
	{
		return false;
	}
	const auto V = PlayerStats.find(Victim);
	if (V != PlayerStats.end())
	{
		++V->second.Deaths;
	}
	if (Enemies(Killer, Victim))
	{
		++PlayerStats[Killer].Kills;
		AddScore(Killer, KillPoints + (bHead ? HeadBonus : 0));
		if (!bKillsScore)
		{
			return false;
		}
		int& S = Scores[static_cast<size_t>(TeamFor(Killer))];
		++S;
		if (S >= Limit())
		{
			Finish();
			return true;
		}
	}
	return false;
}

int TeamMatch::Tick(double Dt)
{
	Clock -= Dt;
	if (Clock > 0.0)
	{
		return -1;
	}
	switch (CurrentPhase)
	{
	case Phase::Warmup:
		CurrentPhase = Phase::Playing;
		Clock = Rules.TimeLimit;
		break;
	case Phase::Playing:
		Finish();
		break;
	case Phase::Results:
		Restart();
		break;
	}
	return static_cast<int>(CurrentPhase);
}

void TeamMatch::EndRound(int Team)
{
	if (CurrentPhase != Phase::Playing)
	{
		return;
	}
	CurrentPhase = Phase::Results;
	Clock = Rules.Results;
	Winner = Team;
}

bool TeamMatch::AddPoints(const std::array<int, 2>& Earned)
{
	if (CurrentPhase != Phase::Playing)
	{
		return false;
	}
	Scores[0] += Earned[0];
	Scores[1] += Earned[1];
	if (Scores[0] >= Limit() || Scores[1] >= Limit())
	{
		Finish();
		return true;
	}
	return false;
}

void TeamMatch::Finish()
{
	CurrentPhase = Phase::Results;
	Clock = Rules.Results;
	Winner = Scores[0] == Scores[1] ? Draw : (Scores[0] > Scores[1] ? 0 : 1);
}

void TeamMatch::Restart()
{
	CurrentPhase = Phase::Warmup;
	Clock = Rules.Warmup;
	Scores = {0, 0};
	Winner = Draw;
	++Round;
	for (auto& [Id, S] : PlayerStats)
	{
		S = {};
	}
}

// ---- Shrinking zone ----------------------------------------------------------------------

ShrinkingZone::ShrinkingZone(const Rect& InArea, uint64_t Seed) : Area(InArea), Rng(Math::Mix(Seed))
{
	Centre = Area.Center();
	Radius = std::hypot(Area.W, Area.H) * 0.5;
	FromCentre = Centre;
	FromRadius = Radius;
	Clock = Phases[0].Wait;
	PickNext();
}

void ShrinkingZone::Tick(double Dt)
{
	if (CurrentState == State::Done)
	{
		return;
	}
	Clock -= Dt;
	const PhaseSpec& P = Phases[static_cast<size_t>(PhaseIndex)];
	if (CurrentState == State::Shrinking)
	{
		const double T = Math::Clamp(1.0 - Clock / P.Close, 0.0, 1.0);
		Centre = FromCentre + (NextCentre - FromCentre) * T;
		Radius = Math::Lerp(FromRadius, NextRadius, T);
	}
	if (Clock > 0.0)
	{
		return;
	}
	if (CurrentState == State::Waiting)
	{
		CurrentState = State::Shrinking;
		Clock = P.Close;
		FromCentre = Centre;
		FromRadius = Radius;
		return;
	}
	// Closed: the next phase waits, or it is over.
	Centre = NextCentre;
	Radius = NextRadius;
	++PhaseIndex;
	if (PhaseIndex >= static_cast<int>(Phases.size()))
	{
		CurrentState = State::Done;
		Clock = 0.0;
		return;
	}
	CurrentState = State::Waiting;
	Clock = Phases[static_cast<size_t>(PhaseIndex)].Wait;
	PickNext();
}

double ShrinkingZone::DamagePerSecond() const
{
	return Phases[static_cast<size_t>(std::min(PhaseIndex, static_cast<int>(Phases.size()) - 1))].DamagePerSecond;
}

void ShrinkingZone::PickNext()
{
	NextRadius = Radius * Phases[static_cast<size_t>(PhaseIndex)].Share;
	const double Room = std::max(Radius - NextRadius, 0.0);
	const double A = Rng.Unit() * Math::Tau;
	const double R = Room * std::sqrt(Rng.Unit());
	Vec2 C = Centre + Vec2{std::cos(A), std::sin(A)} * R;
	const double Inset = std::min(NextRadius, Area.W * 0.5);
	C.X = Math::Clamp(C.X, Area.X + Inset, Area.X + Area.W - Inset);
	C.Y = Math::Clamp(C.Y, Area.Y + Inset, Area.Y + Area.H - Inset);
	// Clamping into the area must not push it out of the current circle.
	const Vec2 D = C - Centre;
	const double L = D.Length();
	if (L > Room && L > 0.0)
	{
		C = Centre + D * (Room / L);
	}
	NextCentre = C;
}

// ---- Domination --------------------------------------------------------------------------

Domination::Domination(const Rect& Area)
{
	const bool bLongX = Area.W >= Area.H;
	const Vec2 C = Area.Center();
	for (const double F : {0.2, 0.5, 0.8})
	{
		const Vec2 P = bLongX ? Vec2{Area.X + Area.W * F, C.Y} : Vec2{C.X, Area.Y + Area.H * F};
		Flags.push_back({P, -1, 0.0});
	}
}

std::array<Vec2, 3> Domination::Line(const Vec2& At, const Vec2& Side0, const Vec2& Side1, double Apart)
{
	const Vec2 D = Side1 - Side0;
	const double L = D.Length();
	const Vec2 Dir = L > 1.0 ? D * (1.0 / L) : Vec2{1.0, 0.0};
	return {At - Dir * Apart, At, At + Dir * Apart};
}

std::array<int, 2> Domination::Tick(double Dt, const std::vector<std::array<int, 2>>& AtFlags)
{
	for (size_t I = 0; I < Flags.size() && I < AtFlags.size(); ++I)
	{
		const int N0 = AtFlags[I][0];
		const int N1 = AtFlags[I][1];
		Flag& F = Flags[I];
		if ((N0 > 0) != (N1 > 0))
		{
			const double Dir = N0 > 0 ? -1.0 : 1.0;
			const double Rate = Dt / CaptureTime * std::min(static_cast<double>(std::max(N0, N1)), 2.0);
			F.Progress = Math::Clamp(F.Progress + Dir * Rate, -1.0, 1.0);
			if (F.Progress <= -1.0)
			{
				F.Owner = 0;
			}
			else if (F.Progress >= 1.0)
			{
				F.Owner = 1;
			}
			else if ((F.Owner == 0 && F.Progress > 0.0) || (F.Owner == 1 && F.Progress < 0.0))
			{
				// Pulled past the middle: no longer anyone's.
				F.Owner = -1;
			}
		}
	}
	std::array<int, 2> Earned{0, 0};
	for (int T = 0; T < 2; ++T)
	{
		for (const Flag& F : Flags)
		{
			if (F.Owner == T)
			{
				Points[static_cast<size_t>(T)] += PointsPerSecond * Dt;
			}
		}
		Earned[static_cast<size_t>(T)] = static_cast<int>(std::floor(Points[static_cast<size_t>(T)]));
		Points[static_cast<size_t>(T)] -= Earned[static_cast<size_t>(T)];
	}
	return Earned;
}

// ---- Hardpoint ---------------------------------------------------------------------------

Hardpoint::Hardpoint(const Rect& Area)
{
	const bool bLongX = Area.W >= Area.H;
	for (const Vec2 F : {Vec2{0.5, 0.5}, Vec2{0.25, 0.35}, Vec2{0.75, 0.65}, Vec2{0.45, 0.72}})
	{
		const double Along = bLongX ? F.X : F.Y;
		const double Across = bLongX ? F.Y : F.X;
		const Vec2 K = bLongX ? Vec2{Along, Across} : Vec2{Across, Along};
		Places.push_back({Area.X + Area.W * K.X, Area.Y + Area.H * K.Y});
	}
}

Vec2 Hardpoint::Position() const
{
	return Places.empty() ? Vec2{} : Places[static_cast<size_t>(Index)];
}

Vec2 Hardpoint::NextPosition() const
{
	return Places.empty() ? Vec2{} : Places[static_cast<size_t>(Index + 1) % Places.size()];
}

std::array<int, 2> Hardpoint::Tick(double Dt, int N0, int N1)
{
	Clock -= Dt;
	if (Clock <= 0.0)
	{
		Index = (Index + 1) % std::max(static_cast<int>(Places.size()), 1);
		Clock += RotateTime;
		Points = {0.0, 0.0};
	}
	Holder = N0 > 0 && N1 > 0 ? Contested : (N0 > 0 ? 0 : (N1 > 0 ? 1 : Nobody));
	std::array<int, 2> Earned{0, 0};
	if (Holder == 0 || Holder == 1)
	{
		const size_t H = static_cast<size_t>(Holder);
		Points[H] += PointsPerSecond * Dt;
		Earned[H] = static_cast<int>(std::floor(Points[H]));
		Points[H] -= Earned[H];
	}
	return Earned;
}

Vec2 Objective::ForDomination(const Domination& D, int Team, const Vec2& Me, int Id)
{
	const auto Held = [Team](const Domination::Flag& F) { return F.Owner == Team; };
	const auto Lost = [Team](const Domination::Flag& F) { return F.Owner == Team && F.Progress * (Team == 0 ? -1.0 : 1.0) < 1.0 - 1e-9; };
	const size_t K = static_cast<size_t>(std::abs(Id));
	const size_t Mine = static_cast<size_t>(std::count_if(D.Flags.begin(), D.Flags.end(), Held));
	// (One being taken back is everybody's business.)
	if (Mine > 0 && std::none_of(D.Flags.begin(), D.Flags.end(), Lost))
	{
		if (Mine == D.Flags.size() && Mine > 1)
		{
			return D.Flags[K % Mine].Position;
		}
		if (K % 5 == 0)
		{
			const Domination::Flag* Front = nullptr;
			double Nearest = 1e300;
			for (const Domination::Flag& F : D.Flags)
			{
				for (const Domination::Flag& Other : D.Flags)
				{
					const double Off = (F.Position - Other.Position).Length();
					if (Held(F) && !Held(Other) && Off < Nearest)
					{
						Nearest = Off;
						Front = &F;
					}
				}
			}
			if (Front)
			{
				return Front->Position;
			}
		}
	}
	const Domination::Flag* Best = nullptr;
	int BestRank = 3;
	double BestD = 1e300;
	// Against `Team`: progress towards the other side (-1 is team 0's, +1 team 1's).
	const double Toward = Team == 0 ? -1.0 : 1.0;
	for (const Domination::Flag& F : D.Flags)
	{
		const int Rank = F.Owner != Team ? 0 : (F.Progress * Toward < 1.0 - 1e-9 ? 1 : 2);
		const double Dist = (F.Position - Me).Length();
		if (Rank < BestRank || (Rank == BestRank && Dist < BestD))
		{
			Best = &F;
			BestRank = Rank;
			BestD = Dist;
		}
	}
	return Best ? Best->Position : Me;
}

Vec2 Objective::ForHardpoint(const Hardpoint& H)
{
	return H.Clock <= HardpointSoon ? H.NextPosition() : H.Position();
}

Vec2 Objective::SpotIn(const Vec2& Centre, double Radius, int Id)
{
	// The golden angle and a square-root radius: evenly spread, the same spot for the same id.
	const unsigned K = static_cast<unsigned>(Id) % 16u;
	const double Angle = static_cast<double>(K) * 2.399963229728653;
	const double R = Radius * 0.6 * std::sqrt((static_cast<double>(K) + 0.5) / 16.0);
	return {Centre.X + std::cos(Angle) * R, Centre.Y + std::sin(Angle) * R};
}

} // namespace Wow
