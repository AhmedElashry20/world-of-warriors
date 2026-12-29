// World of Warriors: enemy AI rules (see WowAi.h). Standard C++ only.
#include "WowAi.h"
#include "WowCombat.h"

#include <algorithm>
#include <cmath>

namespace Wow::Ai
{
namespace
{
	double Flat(const Vec3& A, const Vec3& B) { return std::hypot(A.X - B.X, A.Z - B.Z); }

	double TacticalFactor(double Tactical)
	{
		return Math::Clamp(1.0 - (Tactical - 5.0) * Senses::TacticalPerPoint, Senses::TacticalFloor, 1.0);
	}
}

const char* StateName(State S)
{
	switch (S)
	{
	case State::Patrol: return "patrol";
	case State::Investigate: return "investigate";
	case State::Combat: return "combat";
	case State::Retreat: return "retreat";
	case State::Search: return "search";
	}
	return "?";
}

double SightRangeFor(const Contact& C, bool bNight, double SightScale)
{
	if (!C.bAlive || C.bSpawnProtected)
	{
		return 0.0;
	}
	double R = Senses::SightRange * (bNight ? Senses::NightSight : 1.0);
	if (C.Stance == 1)
	{
		R *= Senses::CrouchSight;
	}
	else if (C.Stance == 2)
	{
		R *= Senses::ProneSight;
	}
	const double Air = std::isfinite(SightScale) ? Math::Clamp(SightScale, 0.0, 1.0) : 1.0;
	return R * TacticalFactor(C.Tactical) * Air;
}

double StepsHeardWithin(const Contact& C)
{
	if (!C.bAlive || C.Speed < 0.3)
	{
		return 0.0;
	}
	const double R = C.bSprinting ? Senses::StepsSprint : (C.Stance != 0 ? Senses::StepsQuiet : Senses::StepsRun);
	return R * TacticalFactor(C.Tactical);
}

bool CanSee(const Vec3& Eye, double Yaw, const Contact& C, bool bNight, bool bAlreadyFighting, const IAiWorld& World, double SightScale)
{
	const double Range = SightRangeFor(C, bNight, SightScale);
	if (Range <= 0.0)
	{
		return false;
	}
	const Vec3 Chest = C.Position + Vec3{0.0, C.ChestHeight, 0.0};
	const Vec3 To = Chest - Eye;
	const double D = To.Length();
	const bool bNotice = D < Senses::NoticeRange;
	if (D > Range && !bNotice)
	{
		return false;
	}
	const Vec3 Forward = Math::RotateYaw({0.0, 0.0, -1.0}, Yaw);
	const Vec3 FlatTo = Vec3{To.X, 0.0, To.Z}.Normalized();
	const double Angle = std::acos(Math::Clamp(Forward.Dot(FlatTo), -1.0, 1.0));
	const bool bInCone = Angle < Senses::SightCone * (bNight ? Senses::NightCone : 1.0);
	// Someone already being fought stays in view a little longer, out of the cone too.
	if (!(bInCone || bNotice || (bAlreadyFighting && D < Range * 0.5)))
	{
		return false;
	}
	return World.Clear(Eye, Chest);
}

Brain::Brain(uint64_t Seed) : Rng(Math::Mix(Seed)) {}

void Brain::SetState(State S)
{
	Mode = S;
	InState = 0.0;
	Wait = 0.0;
	if (S == State::Investigate || S == State::Search)
	{
		Unseen = 0.0;
	}
}

void Brain::HearShot(const Vec3& From, const Vec3& Me)
{
	if (Mode == State::Combat || Mode == State::Retreat || (From - Me).Length() > Senses::Hearing)
	{
		return;
	}
	LastKnown = From;
	SetState(State::Investigate);
}

bool Brain::HearReport(const Vec3& At, const Vec3& Me)
{
	if (Mode == State::Combat || Mode == State::Retreat || (At - Me).Length() > ReportRange)
	{
		return false;
	}
	LastKnown = At;
	SetState(State::Investigate);
	return true;
}

void Brain::TakeDamage(double Amount, double MaxHealth, const Vec3& From)
{
	Morale = std::max(0.0, Morale - Amount / std::max(MaxHealth, 1.0) * WoundMorale);
	if (Mode != State::Combat && Mode != State::Retreat)
	{
		// Shot at from somewhere unseen: it knows the direction.
		LastKnown = From;
		SetState(State::Investigate);
	}
}

void Brain::FriendDown(const Vec3& Where, const Vec3& Me)
{
	if ((Where - Me).Length() < 30.0)
	{
		Morale = std::max(0.0, Morale - FriendDownMorale);
	}
}

Intent Brain::Think(double Dt, const Vec3& Me, const Vec3& Eye, double Yaw, double HealthShare, bool bNight,
	const std::vector<Contact>& Enemies, const std::vector<Vec3>& Patrol, const IAiWorld& World)
{
	InState += Dt;
	Morale = std::min(1.0, Morale + MoraleRecovery * Dt);
	BlindLeft = std::max(0.0, BlindLeft - Dt);

	// Perception: the nearest enemy in sight; else footsteps close enough to hear.
	const Contact* Best = nullptr;
	double BestD = 1e300;
	const Contact* Heard = nullptr;
	for (const Contact& C : Enemies)
	{
		const double D = (C.Position - Me).Length();
		if (BlindLeft <= 0.0 && D < BestD && CanSee(Eye, Yaw, C, bNight, Mode == State::Combat && C.Id == Target, World, SightScale))
		{
			Best = &C;
			BestD = D;
		}
		if (Heard == nullptr && D < StepsHeardWithin(C) * (std::isfinite(HearScale) ? Math::Clamp(HearScale, 0.0, 1.0) : 1.0))
		{
			Heard = &C;
		}
	}
	const bool bVisible = Best != nullptr;
	if (bVisible)
	{
		if (Best->Id != Target || Mode != State::Combat)
		{
			Seen = 0.0;
		}
		Target = Best->Id;
		LastKnown = Best->Position;
		Unseen = 0.0;
		if (Mode != State::Combat && Mode != State::Retreat)
		{
			SetState(State::Combat);
		}
	}
	else if (Heard != nullptr && (Mode == State::Patrol || Mode == State::Search))
	{
		LastKnown = Heard->Position;
		SetState(State::Investigate);
	}

	// Falling back when the fight goes badly.
	if (Mode == State::Combat && Morale < RetreatBelow && HealthShare < 0.5)
	{
		Vec3 Away{Me.X - LastKnown.X, 0.0, Me.Z - LastKnown.Z};
		if (Away.Length() < 0.01)
		{
			Away = Math::RotateYaw({0.0, 0.0, 1.0}, Yaw);
		}
		RetreatTo = Me + Away.Normalized() * RetreatDistance;
		SetState(State::Retreat);
	}

	Intent Out;
	switch (Mode)
	{
	case State::Patrol:
	{
		if (Patrol.empty())
		{
			break;
		}
		const Vec3 Goal = Patrol[PatrolIndex % Patrol.size()];
		if (Wait > 0.0)
		{
			Wait -= Dt;
			if (Wait <= 0.0)
			{
				++PatrolIndex;
			}
			Out.bLook = true;
			Out.LookAt = Eye + Math::RotateYaw({0.0, 0.0, -1.0}, Yaw + std::sin(InState * 0.8) * 0.9);
		}
		else if (Flat(Me, Goal) < ArriveWithin)
		{
			Wait = Rng.Range(2.0, 5.0);
		}
		else
		{
			Out.bMove = true;
			Out.MoveTo = Goal;
			Out.bSprint = bObjective && Flat(Me, Goal) > HurryBeyond;
		}
		break;
	}
	case State::Investigate:
	{
		Out.bLook = true;
		Out.LookAt = LastKnown + Vec3{0.0, 1.4, 0.0};
		if (Flat(Me, LastKnown) < ArriveWithin || InState > InvestigateFor)
		{
			SetState(State::Search);
			break;
		}
		Out.bMove = true;
		Out.MoveTo = LastKnown;
		Out.bSprint = Flat(Me, LastKnown) > 20.0;
		break;
	}
	case State::Combat:
	{
		if (bVisible)
		{
			Seen += Dt;
		}
		else
		{
			Unseen += Dt;
			if (Unseen > LoseAfter)
			{
				SetState(State::Search);
				break;
			}
		}
		Out.Target = Target;
		Out.bLook = true;
		Out.LookAt = LastKnown + Vec3{0.0, 1.3, 0.0};
		const double Dist = Flat(Me, LastKnown);
		Out.bAim = Dist > 14.0;
		Out.bCrouch = Dist > 20.0;
		// Hold a distance band: close in from far, back off when too close.
		if (Dist > 30.0)
		{
			Out.bMove = true;
			Out.MoveTo = LastKnown;
		}
		else if (Dist < 9.0)
		{
			Out.bMove = true;
			Out.MoveTo = Me + Vec3{Me.X - LastKnown.X, 0.0, Me.Z - LastKnown.Z}.Normalized() * 4.0;
		}
		// Fire in bursts once the reaction time has passed, a pause between for the recoil.
		if (bVisible && BlindLeft <= 0.0 && Seen >= Reaction / std::max(Skill, 0.1))
		{
			if (Pause > 0.0)
			{
				Pause -= Dt;
			}
			else
			{
				if (FireLeft <= 0.0)
				{
					FireLeft = Dist > 25.0 ? Rng.Range(0.18, 0.45) : Rng.Range(0.3, 0.7);
				}
				FireLeft -= Dt;
				Out.bFire = true;
				if (FireLeft <= 0.0)
				{
					Pause = Rng.Range(0.5, 1.1);
				}
			}
		}
		break;
	}
	case State::Retreat:
	{
		Out.Target = Target;
		Out.bLook = true;
		Out.LookAt = LastKnown + Vec3{0.0, 1.3, 0.0};
		if (Morale > RallyAbove || InState > RetreatMax)
		{
			SetState(State::Search);
			break;
		}
		if (Flat(Me, RetreatTo) > ArriveWithin)
		{
			Out.bMove = true;
			Out.MoveTo = RetreatTo;
			Out.bSprint = true;
		}
		else
		{
			Out.bCrouch = true;
		}
		// Only fires back at someone very close.
		Out.bFire = bVisible && Flat(Me, LastKnown) < 9.0;
		break;
	}
	case State::Search:
	{
		if (InState > SearchFor)
		{
			SetState(State::Patrol);
			break;
		}
		Out.bLook = true;
		Out.LookAt = Eye + Math::RotateYaw({0.0, 0.0, -1.0}, Yaw + std::sin(InState * 1.3) * 1.2);
		if (Wait <= 0.0)
		{
			// The next place to check, round where the player was last known to be.
			const double A = Rng.Unit() * Math::Tau;
			const double R = Rng.Range(2.0, 8.0);
			SearchAt = LastKnown + Vec3{std::cos(A) * R, 0.0, std::sin(A) * R};
			Wait = Rng.Range(3.0, 5.0);
		}
		Wait -= Dt;
		Out.bMove = Flat(Me, SearchAt) > ArriveWithin;
		Out.MoveTo = SearchAt;
		break;
	}
	}
	Out.Mode = Mode;
	return Out;
}

Thrower::Thrower(uint64_t Seed) : Rng(Math::Mix(Seed ^ 0x7468726f77ull)) {}

ThrowPlan Thrower::Aim(const Vec3& Hand, const Vec3& At, const IAiWorld& World, double Skill)
{
	const Vec3 Flat{At.X - Hand.X, 0.0, At.Z - Hand.Z};
	const double Yaw = std::atan2(-Flat.X, -Flat.Z);
	for (const bool bHigh : {false, true})
	{
		const Vec3 Solved = GrenadeSim::AimToLand(Hand, At, 9.8, bHigh);
		if (Solved.Z == 0.0)
		{
			continue;
		}
		// The arc must be clear up to its last stretch (the last one falls in behind the cover).
		const std::vector<Vec3> Arc = GrenadeSim::FlightPoints(Hand, Yaw, Solved.X, Solved.Y, 10);
		bool bClear = true;
		for (size_t I = 0; I + 2 < Arc.size() && bClear; ++I)
		{
			bClear = World.Clear(Arc[I], Arc[I + 1]);
		}
		if (!bClear)
		{
			continue;
		}
		ThrowPlan P;
		P.bThrow = true;
		P.Yaw = Yaw;
		P.Pitch = Solved.X;
		P.Flight = Solved.Y;
		P.At = At;
		// Cooked so it goes off soon after landing; a less skilled bot cooks less (more time to run).
		const double Full = Math::Clamp(GrenadeSim::Fuse - Solved.Y - FuseAtLanding, 0.0, MaxCook);
		P.Cook = Full * Math::Clamp(Skill, 0.0, 1.0);
		return P;
	}
	return {};
}

ThrowPlan Thrower::Decide(double Dt, const Brain& B, const Vec3& Hand, int Grenades, const std::vector<Vec3>& Friends,
	const IAiWorld& World)
{
	Wait = std::max(0.0, Wait - Dt);
	if (Grenades <= 0 || Wait > 0.0 || B.Mode != State::Combat || B.Target == 0 || B.IsBlind() || B.UnseenFor() < HiddenFor)
	{
		return {};
	}
	const double D = std::hypot(B.LastKnown.X - Hand.X, B.LastKnown.Z - Hand.Z);
	if (D < MinRange || D > MaxRange)
	{
		return {};
	}
	for (const Vec3& F : Friends)
	{
		if ((F - B.LastKnown).Length() < FriendClear)
		{
			return {};
		}
	}
	const double Roll = Rng.Unit();
	if (Roll >= 1.0 - std::exp(-Rate * Dt))
	{
		return {};
	}
	ThrowPlan P = Aim(Hand, B.LastKnown + Vec3{0.0, 0.1, 0.0}, World, B.Skill);
	// Thrown or not (nothing clear), the bot waits before thinking of it again.
	Wait = P.bThrow ? Cooldown : Cooldown * 0.25;
	return P;
}

namespace
{
	bool OutOfSight(State S, double UnseenFor)
	{
		return S != State::Combat || UnseenFor >= Care::HealHidden;
	}
}

bool Care::WantsHeal(double Health, bool bBleeding, bool bLimbHurt, bool bHasCure, bool bBusy, State S, double UnseenFor)
{
	const bool bWounded = bBleeding || bLimbHurt;
	if ((Health >= HealBelow && !bWounded) || !bHasCure || bBusy)
	{
		return false;
	}
	return OutOfSight(S, UnseenFor);
}

bool Care::WantsPills(int Pills, double Boost, bool bBusy, bool bEnemyInSight, double Health, State S, double UnseenFor)
{
	if (Pills <= 0 || Boost >= PillsBelow || bBusy || bEnemyInSight)
	{
		return false;
	}
	if (Health >= PillsHurt && S != State::Combat && S != State::Search)
	{
		return false;
	}
	return OutOfSight(S, UnseenFor);
}

double SkillFor(Level L, double Roll)
{
	struct Band
	{
		double Ordinary;  // the share of them
		double A, B;      // their skill, from .. to
		double C, D;      // and the good ones'
	};
	static const Band Bands[] = {{0.8, 0.5, 0.65, 0.7, 0.9}, {0.7, 0.55, 0.75, 0.8, 0.95}, {0.6, 0.8, 0.95, 1.0, 1.15}};
	const Band& X = Bands[static_cast<int>(L)];
	const double R = Math::Clamp(Roll, 0.0, 1.0);
	return R < X.Ordinary ? Math::Lerp(X.A, X.B, R / X.Ordinary) : Math::Lerp(X.C, X.D, (R - X.Ordinary) / (1.0 - X.Ordinary));
}

} // namespace Wow::Ai
