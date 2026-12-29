// World of Warriors: a bot's hands, its cover and its ways (see WowTactics.h). Standard C++ only.
#include "WowTactics.h"
#include "WowCombat.h"

#include <algorithm>
#include <cmath>

namespace Wow::Ai
{
namespace
{
	double Flat(const Vec3& A, const Vec3& B) { return std::hypot(A.X - B.X, A.Z - B.Z); }

	// One draw of the bell curve (Box and Muller).
	double Bell(Math::Random& Rng, double Deviation)
	{
		const double U = std::max(1e-9, Rng.Unit());
		return Deviation * std::sqrt(-2.0 * std::log(U)) * std::cos(Math::Tau * Rng.Unit());
	}
}

double SkillFor(Level L, double Roll)
{
	struct Spec
	{
		double Weak, WeakLow, WeakHigh, GoodLow, GoodHigh;
	};
	static constexpr Spec Specs[3] = {
		{0.8, 0.5, 0.65, 0.7, 0.9},
		{0.7, 0.55, 0.75, 0.8, 0.95},
		{0.6, 0.8, 0.95, 1.0, 1.15},
	};
	const Spec& S = Specs[std::clamp(static_cast<int>(L), 0, 2)];
	const double R = std::isfinite(Roll) ? Math::Clamp(Roll, 0.0, 1.0) : 0.0;
	return R < S.Weak ? S.WeakLow + (S.WeakHigh - S.WeakLow) * R / S.Weak : S.GoodLow + (S.GoodHigh - S.GoodLow) * (R - S.Weak) / (1.0 - S.Weak);
}

// ---- The hands ------------------------------------------------------------------------------

double Hands::SwayFor(double Distance, double TargetSpeed, double OwnSpeed, double Skill)
{
	const double K = std::max(Skill, 0.1);
	return (0.002 + Distance * 0.00008 + TargetSpeed * 0.008 + OwnSpeed * 0.012) / (K * K);
}

void Hands::Meet(double Distance, double Skill, Math::Random& Rng)
{
	const double Spread = (0.08 + Distance * 0.0025) / std::max(Skill, 0.1);
	Error = {Bell(Rng, Spread), Bell(Rng, Spread * 0.6)};
}

void Hands::Burst(double Distance, double Skill, Math::Random& Rng)
{
	const double Wide = (0.003 + Distance * 0.00006) / std::max(Skill * Skill, 0.01);
	Kick = {Bell(Rng, Wide), Bell(Rng, Wide * 0.6)};
}

void Hands::Step(double Dt, double Distance, double TargetSpeed, double OwnSpeed, double Skill, Math::Random& Rng)
{
	const double Close = std::exp(-Dt * std::max(Skill, 0.1));
	Error = {Error.X * Close, Error.Y * Close};
	SwayLeft -= Dt;
	if (SwayLeft <= 0.0)
	{
		SwayLeft = SwayEvery;
		const double Sd = SwayFor(Distance, TargetSpeed, OwnSpeed, Skill);
		SwayGoal = {Bell(Rng, Sd), Bell(Rng, Sd * 0.7)};
	}
	const double K = 1.0 - std::exp(-6.0 * Dt);
	Sway = {Sway.X + (SwayGoal.X - Sway.X) * K, Sway.Y + (SwayGoal.Y - Sway.Y) * K};
	const double Settle = std::exp(-KickSettle * Dt);
	Kick = {Kick.X * Settle, Kick.Y * Settle};
}

// ---- Cover -----------------------------------------------------------------------------------

Cover::Kind Cover::Of(const Vec3& Spot, const Vec3& Enemy, const IAiWorld& World)
{
	const Vec3 Eye = Enemy + Vec3{0.0, 1.5, 0.0};
	const Vec3 Stands = Spot + Vec3{0.0, PeekHeight, 0.0};
	if (World.Clear(Eye, Stands))
	{
		return World.Clear(Eye, Spot + Vec3{0.0, HiddenHeight, 0.0}) ? Kind::None : Kind::Low;
	}
	const double Yaw = std::atan2(-(Enemy.X - Spot.X), -(Enemy.Z - Spot.Z));
	const Vec3 Right = Math::RotateYaw({1.0, 0.0, 0.0}, Yaw) * Movement::LeanOffset;
	if (World.Clear(Eye, Stands + Right))
	{
		return Kind::LeanRight;
	}
	return World.Clear(Eye, Stands - Right) ? Kind::LeanLeft : Kind::None;
}

bool Cover::Find(const Vec3& Me, const Vec3& Enemy, const IAiWorld& World, Vec3& Out, Kind& OutKind)
{
	const double Far = Flat(Me, Enemy);
	for (int Ring = 0; Ring < 4; ++Ring)
	{
		const double R = Rings[Ring];
		for (int K = 0; K < Directions; ++K)
		{
			const double A = (K + 0.5 * (Ring % 2)) / Directions * Math::Tau;
			const Vec3 Spot = Me + Vec3{std::sin(A) * R, 0.0, std::cos(A) * R};
			if (Flat(Spot, Enemy) < Far - R * 0.5 - 1.0 || !World.Clear(Me + Vec3{0.0, 0.5, 0.0}, Spot + Vec3{0.0, 0.5, 0.0}))
			{
				continue;
			}
			const Kind What = Of(Spot, Enemy, World);
			Vec3 Stands;
			if (What != Kind::None && World.Stand(Spot, 0.6, Stands))
			{
				Out = Stands;
				OutKind = What;
				return true;
			}
		}
	}
	return false;
}

// ---- Over the map ----------------------------------------------------------------------------

void Rounds::Begin(const Vec3& InHome, const Vec3& InAway, double InLane)
{
	*this = Rounds();
	Home = InHome;
	Away = InAway;
	Lane = Math::Clamp(InLane, -1.0, 1.0);
	bSet = Flat(Home, Away) > 1.0;
}

void Rounds::Drop()
{
	bGoal = false;
	RumourLeft = 0.0;
	Wait = 0.0;
}

void Rounds::HearFar(const Vec3& From, const Vec3& Me, Math::Random& Rng)
{
	const double D = Flat(From, Me);
	if (!bSet || Deaf > 0.0 || D > FarShot)
	{
		return;
	}
	Deaf = RumourRest;
	// (Two in three go to see; the others keep to their ground.)
	if (Rng.Unit() > 0.67)
	{
		return;
	}
	const double Off = D * RumourError;
	Rumour = From + Vec3{Bell(Rng, Off), 0.0, Bell(Rng, Off)};
	// From a side: round the place by a third or so of a turn, short of it.
	const Vec3 Back = Vec3{Me.X - Rumour.X, 0.0, Me.Z - Rumour.Z}.Normalized();
	const double Turn = Rng.Range(0.7, 1.4) * (Rng.Unit() < 0.5 ? -1.0 : 1.0);
	Flank = Rumour + Math::RotateYaw(Back, Turn) * std::min(24.0, D * 0.4);
	bFlanked = D < 40.0;
	RumourLeft = RumourFor;
	bGoal = false;
	Wait = 0.0;
}

void Rounds::Next(const Vec3& Me, const IAiWorld& World, Math::Random& Rng)
{
	const Vec3 Along = Away - Home;
	const Vec3 Side = Vec3{-Along.Z, 0.0, Along.X}.Normalized();
	for (int Try = 0; Try < 6; ++Try)
	{
		// Forward in its lane to about the middle, where the two sides meet, then on by quarters to the
		// other end; from there anywhere in the band but near its own start.
		double Share = 0.0;
		double Across = Lane;
		if (Leg < 3)
		{
			Share = 0.46 + 0.25 * Leg + Rng.Range(-0.06, 0.06);
			Across += Rng.Range(-0.25, 0.25);
		}
		else
		{
			Share = Rng.Range(0.3, 1.0);
			Across = Rng.Range(-1.0, 1.0);
		}
		const Vec3 Want = Home + Along * Share + Side * (Math::Clamp(Across, -1.0, 1.0) * Width);
		if (World.Stand(Want, 14.0, Goal) && Flat(Goal, Me) > 8.0)
		{
			bGoal = true;
			++Leg;
			return;
		}
		if (Try >= 2)
		{
			++Leg;
		}
	}
}

bool Rounds::Where(const Vec3& Me, double Dt, const IAiWorld& World, Math::Random& Rng, Vec3& Out)
{
	Deaf = std::max(0.0, Deaf - Dt);
	if (RumourLeft > 0.0)
	{
		RumourLeft -= Dt;
		const Vec3 To = bFlanked ? Rumour : Flank;
		if (!bGoal && (!World.Stand(To, 14.0, Goal)))
		{
			Drop();
			return false;
		}
		bGoal = true;
		if (Flat(Me, Goal) > There)
		{
			Out = Goal;
			return true;
		}
		bGoal = false;
		if (bFlanked)
		{
			RumourLeft = 0.0;
			Wait = Rng.Range(1.0, 3.0);
			bWatch = false;
		}
		bFlanked = true;
		return false;
	}
	if (Wait > 0.0)
	{
		Wait -= Dt;
		return false;
	}
	if (bGoal && Flat(Me, Goal) <= There)
	{
		bGoal = false;
		// Most look round and go on; one in four keeps watch there for a while.
		bWatch = Rng.Unit() < 0.25;
		Wait = bWatch ? Rng.Range(5.0, 10.0) : Rng.Range(0.4, 1.6);
		return false;
	}
	if (!bGoal)
	{
		Next(Me, World, Rng);
	}
	Out = Goal;
	return bGoal;
}

} // namespace Wow::Ai
