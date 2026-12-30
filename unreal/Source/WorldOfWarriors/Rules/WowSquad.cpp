// World of Warriors: how a side's bots move and hold ground together (see WowSquad.h). Standard C++ only.
#include "WowSquad.h"

#include "WowAi.h"

#include <algorithm>
#include <cmath>

namespace Wow::Squad
{

namespace
{
	double FlatWay(const Vec3& A, const Vec3& B)
	{
		return std::hypot(A.X - B.X, A.Z - B.Z);
	}

	double LengthOf(const std::vector<Vec3>& Way)
	{
		double L = 0.0;
		for (size_t I = 1; I < Way.size(); ++I)
		{
			L += FlatWay(Way[I - 1], Way[I]);
		}
		return L;
	}

	// How far along `Way` the nearest point to `P` is, how far off it, and to which side (metres, one way
	// positive).
	double Along(const std::vector<Vec3>& Way, const Vec3& P, double& Off, double* Side = nullptr)
	{
		double Best = 0.0;
		double Done = 0.0;
		Off = 1e9;
		for (size_t I = 1; I < Way.size(); ++I)
		{
			const Vec3 A = Way[I - 1];
			const Vec3 D{Way[I].X - A.X, 0.0, Way[I].Z - A.Z};
			const double L = D.Length();
			if (L < 1e-6)
			{
				continue;
			}
			const double T = Math::Clamp(((P.X - A.X) * D.X + (P.Z - A.Z) * D.Z) / L, 0.0, L);
			const double Away = FlatWay(P, A + D * (T / L));
			if (Away < Off)
			{
				Off = Away;
				Best = Done + T;
				if (Side)
				{
					*Side = (D.X * (P.Z - A.Z) - D.Z * (P.X - A.X)) / L;
				}
			}
			Done += L;
		}
		return Best;
	}

	Vec3 PointAt(const std::vector<Vec3>& Way, double Far)
	{
		for (size_t I = 1; I < Way.size(); ++I)
		{
			const double L = FlatWay(Way[I - 1], Way[I]);
			if (Far <= L && L > 1e-6)
			{
				return Way[I - 1].Lerp(Way[I], Far / L);
			}
			Far -= L;
		}
		return Way.empty() ? Vec3{} : Way.back();
	}

	constexpr double Eye = 1.55;
	constexpr double ChestHigh = 1.2;
}

int Sector(const Vec3& From, const Vec3& To)
{
	const double A = std::atan2(To.Z - From.Z, To.X - From.X);
	const int K = static_cast<int>(std::lround(A / Math::Tau * Sectors));
	return ((K % Sectors) + Sectors) % Sectors;
}

Vec3 SectorDir(int K)
{
	const double A = Math::Tau * K / Sectors;
	return {std::cos(A), 0.0, std::sin(A)};
}

namespace
{
	bool SectorBit(uint16_t Mask, int K)
	{
		return (Mask >> (((K % Sectors) + Sectors) % Sectors) & 1) != 0;
	}
}

bool Hides(const Spot& S, int Toward)
{
	return SectorBit(S.Low, Toward) && (SectorBit(S.Low, Toward - 1) || SectorBit(S.Low, Toward + 1));
}

bool Shoots(const Spot& S, int Toward)
{
	// Over it, or round a corner two sectors off at most.
	return !SectorBit(S.High, Toward) || !SectorBit(S.High, Toward - 1) || !SectorBit(S.High, Toward + 1) || !SectorBit(S.High, Toward - 2) || !SectorBit(S.High, Toward + 2);
}

int Worth(const Spot& S, int Toward)
{
	if (Hides(S, Toward))
	{
		return Shoots(S, Toward) ? 3 : 2;
	}
	return S.Low != 0 ? 1 : 0;
}

const char* SayKey(Say S)
{
	switch (S)
	{
	case Say::MoveOut:
		return "radio.move_out";
	case Say::Moving:
		return "radio.moving";
	case Say::Covering:
		return "radio.covering";
	case Say::Flanking:
		return "radio.flanking";
	case Say::Smoke:
		return "radio.smoke";
	case Say::InPosition:
		return "radio.in_position";
	case Say::Contact:
		return "radio.contact";
	case Say::ManDown:
		return "radio.man_down";
	case Say::FallBack:
		return "radio.fall_back";
	}
	return "";
}

bool Radio::May(Say S)
{
	const int K = static_cast<int>(S);
	const auto It = Last.find(K);
	// (Somebody seen or fallen is worth breaking in for.)
	const bool bUrgent = S == Say::Contact || S == Say::ManDown;
	if (Now - LastAny < (bUrgent ? Gap * 0.4 : Gap) || (It != Last.end() && Now - It->second < SameGap))
	{
		return false;
	}
	Last[K] = Now;
	LastAny = Now;
	return true;
}

void Leader::Reset()
{
	Men.clear();
	Calls.clear();
	SinceSeen = 1e9;
	SinceSmoke = 1e9;
	SmokeLeft = 0.0;
	Clock = 0.0;
	Air.Reset();
}

void Leader::Seen(const Vec3& At)
{
	EnemyAt = At;
	SinceSeen = 0.0;
}

int Leader::PairOf(int Id, const std::vector<Man>& All)
{
	int Before = 0;
	for (const Man& M : All)
	{
		Before += M.Id < Id ? 1 : 0;
	}
	return Before / 2;
}

const Order& Leader::OrderFor(int Id) const
{
	static const Order None;
	const auto It = Men.find(Id);
	return It == Men.end() ? None : It->second.Does;
}

std::vector<Call> Leader::TakeCalls()
{
	std::vector<Call> Out;
	Out.swap(Calls);
	return Out;
}

void Leader::Tell(Say What, int Who, int Place, const Vec3& At)
{
	if (Air.May(What))
	{
		Calls.push_back({What, Who, Place, At});
	}
}

bool Leader::Taken(const Vec3& At, int By) const
{
	for (const auto& [Id, S] : Men)
	{
		if (Id != By && S.bCover && FlatWay(S.Cover.At, At) < Room)
		{
			return true;
		}
	}
	return false;
}

void Leader::Step(double Dt, const std::vector<Man>& Now, const std::vector<Goal>& Goals, const Vec3& Front, const IGround& Ground)
{
	Air.Step(Dt);
	SinceSeen += Dt;
	SinceSmoke += Dt;
	SmokeLeft = std::max(0.0, SmokeLeft - Dt);
	for (auto& [Id, S] : Men)
	{
		S.Since += Dt;
		S.Going += Dt;
	}
	Clock -= Dt;
	if (Clock > 0.0 || Goals.empty())
	{
		return;
	}
	Clock = Think;
	// Those no longer standing hold nothing.
	for (auto It = Men.begin(); It != Men.end();)
	{
		const int Id = It->first;
		const bool bUp = std::any_of(Now.begin(), Now.end(), [Id](const Man& M) { return M.Id == Id; });
		It = bUp ? std::next(It) : Men.erase(It);
	}
	for (const Man& M : Now)
	{
		Men.try_emplace(M.Id);
	}
	for (const Man& M : Now)
	{
		State& S = Men[M.Id];
		S.Pair = PairOf(M.Id, Now);
		const Goal& G = Goals[std::min(static_cast<size_t>(S.Pair), Goals.size() - 1)];
		const Man* Mate = nullptr;
		for (const Man& O : Now)
		{
			Mate = O.Id != M.Id && PairOf(O.Id, Now) == S.Pair ? &O : Mate;
		}
		const Vec3 Threat = Knows(Fresh * 2.0) ? EnemyAt : Front;
		const bool bCareful = Knows(Fresh) || FlatWay(M.At, G.At) < Careful;
		StepMan(M, S, Mate, Mate ? &Men[Mate->Id] : nullptr, G, Now, Threat, bCareful, Ground);
	}
}

void Leader::StepMan(const Man& M, State& S, const Man* Mate, State* MateS, const Goal& G, const std::vector<Man>& Now, const Vec3& Threat, bool bCareful,
	const IGround& Ground)
{
	// Another place to go to: a new way.
	if (FlatWay(S.Goal, G.At) > 1.0)
	{
		S.Goal = G.At;
		S.bCover = false;
		S.bPost = false;
		S.bVia = false;
		S.WayIn = -1;
		S.Way.clear();
		// The second pair by the way in that is most to the side of the straight one.
		if (S.Pair % 2 == 1 && G.Ways.size() > 1 && FlatWay(M.At, G.At) > 30.0)
		{
			const Vec3 Here = (M.At - G.At).Normalized();
			double Best = 0.35;
			for (const Vec3& W : G.Ways)
			{
				const Vec3 D = (W - G.At).Normalized();
				const double Dot = Here.X * D.X + Here.Z * D.Z;
				// (Off to a side, not past the place and back.)
				const double Side = 1.0 - std::fabs(Dot - 0.1);
				if (Side > Best && FlatWay(M.At, W) > 12.0)
				{
					Best = Side;
					S.Via = W;
					S.bVia = true;
				}
			}
			if (S.bVia)
			{
				Tell(Say::Flanking, M.Id, G.Place, S.Via);
			}
		}
	}
	if (M.bBusy)
	{
		// (Fighting: his cover is his brain's choice; afterwards he looks for the next from where he is.)
		S.bCover = false;
		S.bPost = false;
		S.Way.clear();
		S.Does = Order();
		return;
	}
	if (S.bVia && FlatWay(M.At, S.Via) < 9.0)
	{
		S.bVia = false;
		S.Way.clear();
	}
	const Vec3 To = S.bVia ? S.Via : G.At;
	const bool bAtPlace = !S.bVia && FlatWay(M.At, G.At) < G.Radius + 5.0;

	if (S.bCover && FlatWay(M.At, S.Cover.At) < There)
	{
		S.Going = 0.0;
	}
	else
	{
		S.Since = 0.0;
	}
	const bool bIn = S.bCover && FlatWay(M.At, S.Cover.At) < There;

	// Long enough in one post with nobody seen: another, his mate staying while he goes. (A guard who never
	// stirs is found once and shot from then on.)
	if (S.bPost && bIn && !Knows(6.0) && S.Since > PostKept + PostMore * (std::abs(M.Id) % 4) && (!MateS || !MateS->bPost || MateS->Since > 3.0))
	{
		S.Left = S.Cover.At;
		PickPost(M, S, G, Now, Threat, Ground);
		if (FlatWay(S.Cover.At, S.Left) < There)
		{
			// (Nowhere else to stand: a few steps to one side of it and back.)
			const double A = 2.399963 * std::floor(Clock / 5.0) + M.Id;
			S.Cover = Spot();
			S.Cover.At = G.At + Vec3{std::cos(A), 0.0, std::sin(A)} * (G.Radius * 0.6);
		}
		return;
	}

	// At the place: a post of his own.
	if (S.bPost && FlatWay(S.Cover.At, G.At) < G.Radius + 6.0 && (bIn || S.Going < S.Late))
	{
		const Vec3 Look = S.WayIn >= 0 && static_cast<size_t>(S.WayIn) < G.Ways.size() ? G.Ways[static_cast<size_t>(S.WayIn)] : Threat;
		// (Said once: not again from every post he changes to.)
		if (bIn && S.Does.What != Order::Kind::Hold && S.Left.X > 1e8)
		{
			Tell(Say::InPosition, M.Id, G.Place, M.At);
		}
		S.Does = Order();
		S.Does.What = bIn ? Order::Kind::Hold : Order::Kind::Go;
		S.Does.To = S.Cover.At;
		// (Who has been seen comes before the way he was given.)
		const Vec3 At = Knows(4.0) ? EnemyAt : Look;
		S.Does.bLook = true;
		S.Does.LookAt = At + Vec3{0.0, 1.4, 0.0};
		// Up over his cover to watch for a while, down behind it for a while.
		const bool bLow = Worth(S.Cover, Sector(S.Cover.At, At)) == 3;
		S.Does.bCrouch = bIn && (!bLow || std::fmod(S.Since + M.Id * -1.7, 9.0) < 4.0);
		return;
	}
	if (bAtPlace && PickPost(M, S, G, Now, Threat, Ground))
	{
		S.Does = Order();
		S.Does.What = Order::Kind::Go;
		S.Does.To = S.Cover.At;
		S.Does.bLook = true;
		S.Does.LookAt = Threat + Vec3{0.0, 1.4, 0.0};
		return;
	}

	if (S.Way.size() < 2)
	{
		S.Way = Ground.Way(M.At, To);
		if (S.Way.size() < 2)
		{
			// (No way there: straight at it, the brain finds out what it can do.)
			S.Way = {M.At, To};
		}
	}

	const bool bOverdue = S.bCover && !bIn && S.Going > S.Late;
	if (bOverdue)
	{
		S.bCover = false;
		S.Way.clear();
		S.Way = Ground.Way(M.At, To);
		if (S.Way.size() < 2)
		{
			S.Way = {M.At, To};
		}
	}
	// By bounds: he goes when the other is in cover and looking, and he is the one behind.
	if (bCareful && Mate && MateS && !Mate->bBusy && bIn)
	{
		const bool bMateIn = MateS->bCover && FlatWay(Mate->At, MateS->Cover.At) < There;
		double Off = 0.0;
		const double Mine = LengthOf(S.Way) - Along(S.Way, M.At, Off);
		const double His = FlatWay(Mate->At, To) < FlatWay(M.At, To) ? Mine - 1.0 : Mine + 1.0;
		const bool bMyTurn = bMateIn && MateS->Since > Breath && S.Since > Breath && (Mine > His || (std::fabs(Mine - His) < 0.5 && M.Id < Mate->Id));
		// (Both waiting for ever, one of them held up: he goes on.)
		if (!bMyTurn && S.Since < 9.0 && FlatWay(M.At, Mate->At) < 45.0)
		{
			const Vec3 Ahead = Knows(Fresh) ? EnemyAt : PointAt(S.Way, Along(S.Way, M.At, Off) + 25.0);
			S.Does = Order();
			S.Does.What = Order::Kind::Watch;
			S.Does.To = S.Cover.At;
			S.Does.bLook = true;
			S.Does.LookAt = Ahead + Vec3{0.0, 1.4, 0.0};
			S.Does.bCrouch = Worth(S.Cover, Sector(S.Cover.At, Ahead)) != 3 || S.Since < 1.0;
			return;
		}
	}
	else if (bCareful && bIn && S.Since < Breath * 1.6)
	{
		// Alone: a look from each cover before the next.
		S.Does.What = Order::Kind::Watch;
		S.Does.To = S.Cover.At;
		S.Does.bLook = true;
		S.Does.LookAt = Threat + Vec3{0.0, 1.4, 0.0};
		S.Does.bCrouch = true;
		S.Does.bRun = false;
		return;
	}
	if (!S.bCover || bIn || S.bPost)
	{
		// The next cover.
		const State Before = S;
		if (PickCover(M, S, MateS, G, Now, Threat, bCareful, Ground))
		{
			// An open crossing where somebody was just seen: a smoke first.
			const double Leg = FlatWay(M.At, S.Cover.At);
			const Vec3 Mid = M.At.Lerp(S.Cover.At, 0.5) + Vec3{0.0, ChestHigh, 0.0};
			if (Knows(SmokeFresh) && Leg > Crossing && FlatWay(EnemyAt, Mid) > 14.0 && Ground.Clear(EnemyAt + Vec3{0.0, Eye, 0.0}, Mid))
			{
				if (SinceSmoke > SmokeEvery && M.Smokes > 0)
				{
					const Vec3 D = (EnemyAt - Mid);
					const Vec3 Dir = Vec3{D.X, 0.0, D.Z}.Normalized();
					const Vec3 At = Vec3{Mid.X, M.At.Y, Mid.Z} + Dir * std::min(8.0, FlatWay(EnemyAt, Mid) * 0.35);
					if (FlatWay(M.At, At) < SmokeReach && FlatWay(M.At, At) > 5.0)
					{
						SinceSmoke = 0.0;
						SmokeLeft = SmokeSpread;
						Tell(Say::Smoke, M.Id, G.Place, At);
						S = Before;
						S.Does = Order();
						S.Does.What = Order::Kind::Smoke;
						S.Does.To = M.At;
						S.Does.SmokeAt = At;
						S.Does.Smoke = ++Smokes;
						return;
					}
				}
				else if (SmokeLeft > 0.0)
				{
					// (On its way or spreading: not across yet.)
					S = Before;
					S.Does.What = Order::Kind::Watch;
					S.Does.To = M.At;
					S.Does.bCrouch = true;
					return;
				}
			}
			S.Going = 0.0;
			S.Since = 0.0;
			S.Late = 4.0 + Leg * 0.6;
			if (bCareful && Mate && !Mate->bBusy)
			{
				Tell(Say::Moving, M.Id, G.Place, S.Cover.At);
			}
		}
		else
		{
			// No cover ahead: on along the way, a piece at a time.
			double Off = 0.0;
			const double Far = Along(S.Way, M.At, Off);
			S.Cover = Spot();
			S.Cover.At = PointAt(S.Way, Far + 11.0);
			S.bCover = true;
			S.Going = 0.0;
			S.Since = 0.0;
			S.Late = 11.0;
		}
	}
	S.Does = Order();
	S.Does.What = Order::Kind::Go;
	S.Does.To = S.Cover.At;
	S.Does.bRun = !bCareful || Knows(Fresh);
	// (On his way he looks where he goes; the last steps under a known enemy's eye, at him.)
	if (bCareful && Knows(5.0) && FlatWay(M.At, EnemyAt) < 40.0 && !S.Does.bRun)
	{
		S.Does.bLook = true;
		S.Does.LookAt = EnemyAt + Vec3{0.0, 1.4, 0.0};
	}
}

bool Leader::PickCover(const Man& M, State& S, const State* MateS, const Goal& G, const std::vector<Man>& Now, const Vec3& Threat, bool bPass, const IGround& Ground)
{
	double Off = 0.0;
	double Mine = 0.0;
	const double Here = Along(S.Way, M.At, Off, &Mine);
	const double All = LengthOf(S.Way);
	double Pass = Here;
	if (bPass && MateS && MateS->bCover)
	{
		// Past the one who watches.
		double Away = 0.0;
		const double His = Along(S.Way, MateS->Cover.At, Away);
		Pass = Away < Aside * 1.5 && His > Here && His - Here < BoundMost ? His : Here;
	}
	const double From = std::min(Here + BoundLeast, All);
	const double To = std::min(std::max(Here + BoundMost, Pass + BoundLeast + 4.0), All + 1.0);
	const Vec3 Middle = PointAt(S.Way, (From + To) * 0.5);
	Near.clear();
	Ground.SpotsNear(Middle, (To - From) * 0.5 + Aside, Near);
	const Spot* Best = nullptr;
	double BestScore = -1e9;
	for (const Spot& C : Near)
	{
		double Away = 0.0;
		double Side = 0.0;
		const double At = Along(S.Way, C.At, Away, &Side);
		if (At < From || At > To || Away > Aside || FlatWay(C.At, M.At) > BoundMost * 1.3 || std::fabs(C.At.Y - Middle.Y) > 2.2 || Taken(C.At, M.Id))
		{
			continue;
		}
		const int W = Worth(C, Sector(C.At, Threat));
		if (W == 0)
		{
			continue;
		}
		// Hidden from where he comes from first; then on, near the way, past the other man; the two of a pair
		// on either side of the street.
		double Score = W * 6.0 + (At - Here) * 0.5 - Away * 0.7 + (At > Pass + 1.0 ? 3.0 : 0.0);
		// (Along his own side of it: nobody crosses for nothing.)
		Score -= std::fabs(Side - Mine) * 0.5;
		if (MateS && MateS->bCover)
		{
			const double Between = FlatWay(MateS->Cover.At, C.At);
			Score += Between > 5.0 && Between < 22.0 ? 3.0 : (Between < 4.0 ? -6.0 : 0.0);
		}
		for (const Man& O : Now)
		{
			Score -= O.Id != M.Id && FlatWay(O.At, C.At) < 3.5 ? 5.0 : 0.0;
		}
		if (Score > BestScore)
		{
			BestScore = Score;
			Best = &C;
		}
	}
	(void)G;
	if (!Best)
	{
		return false;
	}
	S.Cover = *Best;
	S.bCover = true;
	S.bPost = false;
	return true;
}

bool Leader::PickPost(const Man& M, State& S, const Goal& G, const std::vector<Man>& Now, const Vec3& Threat, const IGround& Ground)
{
	// The way in fewest of his own watch already; of those the one nearest where the enemy comes from.
	std::vector<int> Watched(std::max<size_t>(G.Ways.size(), 1), 0);
	for (const auto& [Id, O] : Men)
	{
		if (Id != M.Id && O.bPost && O.WayIn >= 0 && static_cast<size_t>(O.WayIn) < Watched.size() && FlatWay(O.Goal, G.At) < 1.0)
		{
			++Watched[static_cast<size_t>(O.WayIn)];
		}
	}
	int WayIn = -1;
	double Least = 1e18;
	for (size_t I = 0; I < G.Ways.size(); ++I)
	{
		const double Cost = Watched[I] * 1000.0 + FlatWay(G.Ways[I], Threat);
		if (Cost < Least)
		{
			Least = Cost;
			WayIn = static_cast<int>(I);
		}
	}
	const Vec3 Face = WayIn >= 0 ? G.Ways[static_cast<size_t>(WayIn)] : Threat;
	Near.clear();
	const double Reach = G.bTake ? G.Radius - 0.8 : G.Radius + 5.0;
	Ground.SpotsNear(G.At, Reach, Near);
	const Spot* Best = nullptr;
	double BestScore = -1e9;
	for (const Spot& C : Near)
	{
		if (FlatWay(C.At, G.At) > Reach || std::fabs(C.At.Y - G.At.Y) > 2.2 || Taken(C.At, M.Id))
		{
			continue;
		}
		double Score = Worth(C, Sector(C.At, Face)) * 8.0 - FlatWay(M.At, C.At) * 0.25;
		Score -= FlatWay(C.At, S.Left) < 3.0 ? 40.0 : 0.0;
		Score += Ground.Clear(C.At + Vec3{0.0, Eye, 0.0}, Face + Vec3{0.0, ChestHigh, 0.0}) ? 5.0 : 0.0;
		for (const Man& O : Now)
		{
			Score -= O.Id != M.Id && FlatWay(O.At, C.At) < 3.0 ? 4.0 : 0.0;
		}
		if (Score > BestScore)
		{
			BestScore = Score;
			Best = &C;
		}
	}
	S.WayIn = WayIn;
	S.bPost = true;
	S.bCover = true;
	S.Going = 0.0;
	S.Since = 0.0;
	if (Best)
	{
		S.Cover = *Best;
	}
	else
	{
		// Nothing to stand behind: his own corner of it.
		const double A = 2.399963 * (std::abs(M.Id) % 16);
		S.Cover = Spot();
		S.Cover.At = G.At + Vec3{std::cos(A), 0.0, std::sin(A)} * (G.Radius * 0.5);
	}
	S.Late = 5.0 + FlatWay(M.At, S.Cover.At) * 0.7;
	return true;
}

void Carry(const Order& O, const Vec3& Me, Ai::Intent& I)
{
	if (O.What == Order::Kind::None || I.Mode != Ai::State::Patrol)
	{
		return;
	}
	const double Off = FlatWay(Me, O.To);
	I.bMove = Off > (O.What == Order::Kind::Go ? 0.5 : 1.0);
	I.MoveTo = O.To;
	I.bSprint = I.bMove && O.bRun && Off > 4.0;
	I.bCrouch = O.bCrouch && !I.bMove;
	if (O.bLook && !I.bSprint)
	{
		I.bLook = true;
		I.LookAt = O.LookAt;
	}
	// (Else he looks where he goes: the brain's own look.)
}

} // namespace Wow::Squad
