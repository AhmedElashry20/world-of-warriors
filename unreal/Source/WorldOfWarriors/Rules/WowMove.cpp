// World of Warriors: the body's way of moving (see WowMove.h). Standard C++ only.
#include "WowMove.h"

#include <algorithm>
#include <cmath>

namespace Wow::Movement
{

namespace
{
double SmoothStep(double A, double B, double X)
{
	const double T = Math::Clamp((X - A) / (B - A), 0.0, 1.0);
	return T * T * (3.0 - 2.0 * T);
}

// A rise and fall over the part of the way from A to B.
double Bump(double P, double A, double B)
{
	return std::sin(Math::Pi * Math::Clamp((P - A) / (B - A), 0.0, 1.0));
}
}  // namespace

// ---- Weight ---------------------------------------------------------------------------------

Vec3 GroundVelocity(const Vec3& Vel, const Vec3& Wish, double MaxSpeed, double RunSpeed, double Dt, bool bProne)
{
	if (!(Dt > 0.0))
	{
		return Vel;
	}
	const Vec3 V{Vel.X, 0.0, Vel.Z};
	const double Speed = V.Length();
	const double Push = std::min(1.0, std::hypot(Wish.X, Wish.Z));
	if (Push < 0.01)
	{
		// Let go: it runs out over a step or two.
		const double Slower = std::max(0.0, Speed - (StopDecel + StopDrag * Speed) * Dt);
		return Speed > 1e-6 ? Vec3{V.X * Slower / Speed, Vel.Y, V.Z * Slower / Speed} : Vec3{0.0, Vel.Y, 0.0};
	}
	const Vec3 Target = Vec3{Wish.X, 0.0, Wish.Z} * MaxSpeed;
	const double Gather = bProne ? ProneAccel : (Speed < RunSpeed ? StartAccel : SprintAccel);
	const Vec3 Change = Target - V;
	if (Speed < 0.05)
	{
		const Vec3 Out = V.MoveToward(Target, Gather * Dt);
		return {Out.X, Vel.Y, Out.Z};
	}
	// Along the way it goes: gathering is slow, holding back is the feet's grip; across it, the grip.
	const Vec3 Way = V * (1.0 / Speed);
	const double Fast = Math::Clamp((Speed - RunSpeed) / 1.5, 0.0, 1.0);
	const double Grip = Math::Lerp(TurnGrip, SprintGrip, Fast);
	const double Along = Change.Dot(Way);
	const Vec3 Across = Change - Way * Along;
	const double DAlong = Along > 0.0 ? std::min(Along, Gather * Dt) : std::max(Along, -Grip * Dt);
	const double AcrossLen = Across.Length();
	const Vec3 DAcross = AcrossLen > 1e-9 ? Across * (std::min(AcrossLen, Grip * Dt) / AcrossLen) : Vec3{};
	const Vec3 Out = V + Way * DAlong + DAcross;
	return {Out.X, Vel.Y, Out.Z};
}

double LandKeep(double Down)
{
	return 1.0 - 0.65 * SmoothStep(3.4, 9.0, Down);
}

// ---- Going down and getting up ----------------------------------------------------------------

void Posture::Step(bool bCrouch, bool bProne, bool bSlide, double Dt)
{
	if (!(Dt > 0.0))
	{
		return;
	}
	bDown = bProne;
	Lying = Math::MoveToward(Lying, bProne ? 1.0 : 0.0, Dt / (bProne ? DownTime : UpTime));
	if (bProne)
	{
		// (From standing or from a crouch alike: it goes to the ground from where it was.)
		Low = Lying >= 1.0 ? 0.0 : Low;
		return;
	}
	const bool bLow = bCrouch || bSlide;
	Low = Math::MoveToward(Low, bLow ? 1.0 : 0.0, Dt / (bSlide ? SlideDownTime : (bLow ? CrouchTime : RiseTime)));
}

int Posture::Stance(bool bSlide) const
{
	if (Lying > KneesAt + 0.1)
	{
		return Prone;
	}
	if (bSlide)
	{
		return Slide;
	}
	return Low > 0.5 || Lying > KneesAt * 0.5 ? Crouch : Stand;
}

double Posture::Eye(bool bSlide) const
{
	const double Up = Math::Lerp(EyeStand, bSlide ? EyeSlide : EyeCrouch, SmoothStep(0.0, 1.0, Low));
	return Math::Lerp(Up, EyeProne, ProneHeight(Lying));
}

double Posture::Ahead() const
{
	return ProneEyeAhead * SmoothStep(KneesAt - 0.05, 1.0, Lying);
}

double ProneHeight(double P)
{
	return DownKnees * SmoothStep(0.0, KneesAt, P) + (1.0 - DownKnees) * SmoothStep(KneesAt, 1.0, P);
}

double PronePitch(double P, bool bGoingDown)
{
	return bGoingDown ? -11.5 * Bump(P, KneesAt - 0.05, 1.0) : 4.6 * Bump(P, 0.3, 0.95);
}

double ProneRoll(double P)
{
	return 2.9 * Bump(P, 0.0, 1.0);
}

double ProneAway(double P)
{
	return 0.8 * Bump(P, 0.0, 1.0);
}

// ---- The slide ----------------------------------------------------------------------------------

bool SlideStarts(double Speed, bool bGrounded, const Balance& B)
{
	return bGrounded && Speed > B.RunSpeed * 1.05;
}

Vec3 SlideStep(const Vec3& Vel, const Vec3& FloorNormal, double Gravity, double Dt)
{
	const Vec3 V = SlideVelocity(Vel, true, Dt, Gravity);
	// Downhill the slope pulls it on (the share of gravity along the ground, seen from above).
	const double Pull = FloorNormal.Y > 0.1 && FloorNormal.Y < 0.9998 ? Gravity * FloorNormal.Y : 0.0;
	return {V.X + FloorNormal.X * Pull * Dt, V.Y, V.Z + FloorNormal.Z * Pull * Dt};
}

// ---- Over, onto and through ----------------------------------------------------------------------

Vec3 TraversePath::At(double T) const
{
	T = Math::Clamp(T, 0.0, 1.0);
	const double Arc = std::sin(T * Math::Pi) * Peak;
	if (Kind == Traverse::Window)
	{
		// Straight through, arched over the sill.
		const double K = SmoothStep(0.0, 1.0, T);
		return {Math::Lerp(From.X, To.X, K), Math::Lerp(From.Y, To.Y, T) + Arc, Math::Lerp(From.Z, To.Z, K)};
	}
	if (Kind == Traverse::Over)
	{
		// Up to its top, across, and down behind it.
		const double On = SmoothStep(0.1, 0.95, T);
		const double High = From.Y + Peak;
		const double Y = Math::Lerp(Math::Lerp(From.Y, High, SmoothStep(0.0, 0.42, T)), To.Y, SmoothStep(0.6, 1.0, T));
		return {Math::Lerp(From.X, To.X, On), Y, Math::Lerp(From.Z, To.Z, On)};
	}
	// Up first, then over: a high ledge is pulled up along with the arms, nearly all of the time it
	// takes, and only then stepped onto; a low one is sprung onto.
	const bool bHigh = Kind == Traverse::Climb;
	const double Up = SmoothStep(0.0, bHigh ? 0.82 : 0.72, T);
	const double On = SmoothStep(bHigh ? 0.45 : 0.15, 1.0, T);
	return {Math::Lerp(From.X, To.X, On), Math::Lerp(From.Y, To.Y, Up) + Arc, Math::Lerp(From.Z, To.Z, On)};
}

EyeOver OverEye(Traverse Kind, double Share)
{
	EyeOver E;
	const double T = Math::Clamp(Share, 0.0, 1.0);
	const double Mid = std::sin(T * Math::Pi);
	switch (Kind)
	{
	case Traverse::Window:
	{
		// Level, head first, well under the lintel by the time it is there; drawn up again to land.
		const double In = SmoothStep(0.0, 0.25, T) * (1.0 - SmoothStep(0.62, 1.0, T));
		E.Down = (EyeStand - 0.5) * In;
		E.Ahead = 0.55 * In;
		break;
	}
	case Traverse::Climb:
		E.Down = 0.5 * Mid;
		E.Ahead = 0.2 * Mid;
		break;
	case Traverse::Vault:
	case Traverse::Over:
		E.Down = 0.32 * Mid;
		E.Ahead = 0.2 * Mid;
		break;
	default:
		break;
	}
	return E;
}

namespace
{
// Right through an opening: a wall at the knees, nothing at the chest, a sill between the two heights
// with room over it, and ground beyond to land on.
bool FindWindow(const ISolid& World, const Vec3& Feet, const Vec3& Ahead, TraversePath& Out)
{
	const Vec3 Up{0.0, 1.0, 0.0};
	const Vec3 Knee = Feet + Up * 0.6;
	Vec3 Wall;
	if (!World.Ray(Knee, Knee + Ahead * VaultReach, Wall))
	{
		return false;
	}
	const double Near = (Wall - Knee).Length();
	const Vec3 Chest = Feet + Up * 1.6;
	Vec3 Hit;
	if (World.Ray(Chest, Chest + Ahead * (Near + 1.4), Hit))
	{
		return false;
	}
	const Vec3 Probe = Wall + Ahead * 0.1;
	Vec3 Sill;
	if (!World.Ray({Probe.X, Feet.Y + 1.6, Probe.Z}, {Probe.X, Feet.Y + 0.3, Probe.Z}, Sill))
	{
		return false;
	}
	const double SillUp = Sill.Y - Feet.Y;
	if (SillUp < WindowSillMin || SillUp > WindowSillMax)
	{
		return false;
	}
	Vec3 Lintel;
	const bool bLintel = World.Ray(Sill + Up * 0.05, Sill + Up * 2.0, Lintel);
	if (!bLintel || Lintel.Y - Sill.Y < WindowRoom)
	{
		// (No lintel at all: a wall's top, which is vaulted or gone over, not dived through.)
		return false;
	}
	// The wall's far face: back at it from beyond.
	const Vec3 Beyond = Knee + Ahead * (Near + 1.5);
	Vec3 Back;
	const double Thick = World.Ray(Beyond, Knee + Ahead * Near, Back) ? 1.5 - (Beyond - Back).Length() : 0.5;
	// Wide enough for the shoulders (rays either side, through the opening's middle height).
	const Vec3 Side{-Ahead.Z, 0.0, Ahead.X};
	const Vec3 Middle = Vec3{Feet.X, Sill.Y + std::min(0.45, (Lintel.Y - Sill.Y) * 0.5), Feet.Z};
	for (const double S : {-0.24, 0.24})
	{
		const Vec3 A = Middle + Side * S;
		if (World.Ray(A, A + Ahead * (Near + Thick + 0.4), Hit))
		{
			return false;
		}
	}
	const Vec3 Land = Feet + Ahead * (Near + Thick + std::max(Near, 0.5));
	Vec3 Ground;
	if (!World.Ray(Land + Up * 1.5, Land - Up * 2.0, Ground) || std::fabs(Ground.Y - Feet.Y) > 1.0 || !World.Room(Ground, BodyHeight))
	{
		return false;
	}
	Out.Kind = Traverse::Window;
	Out.From = Feet;
	Out.To = Ground + Up * 0.02;
	Out.Total = WindowTime;
	Out.Left = WindowTime;
	Out.Peak = Sill.Y + 0.25 - (Feet.Y + Out.To.Y) * 0.5;
	return true;
}

// Over a thin wall with a drop, or the same ground, behind it.
bool FindOver(const ISolid& World, const Vec3& Feet, const Vec3& Ahead, const Vec3& Face, TraversePath& Out)
{
	const Vec3 Up{0.0, 1.0, 0.0};
	double Top = -1.0;
	Vec3 Hit;
	for (double Y = VaultMin; Y <= VaultMax + 0.05; Y += 0.1)
	{
		const Vec3 A = Feet + Up * Y;
		if (!World.Ray(A, A + Ahead * VaultReach, Hit))
		{
			Top = Y;
			break;
		}
	}
	if (Top < 0.0)
	{
		return false;
	}
	// Open over its top for a body bent double, shoulders and all (a slot in a wall is not a way).
	const Vec3 Crest = Vec3{Face.X, Feet.Y + Top + 0.1, Face.Z} + Ahead * 0.05;
	const Vec3 Side{-Ahead.Z, 0.0, Ahead.X};
	for (const double S : {-0.26, 0.26})
	{
		const Vec3 A = Vec3{Feet.X, Feet.Y + Top + 0.3, Feet.Z} + Side * S;
		if (World.Ray(A, A + Ahead * VaultReach, Hit))
		{
			return false;
		}
	}
	if (World.Ray(Crest, Crest + Up * 1.1, Hit))
	{
		return false;
	}
	// Where it ends: back at it from beyond, at the height it was met.
	const Vec3 Beyond = Vec3{Face.X, Feet.Y + VaultMin, Face.Z} + Ahead * OverThickest;
	Vec3 Back;
	const double Thick = World.Ray(Beyond, Beyond - Ahead * OverThickest, Back) ? OverThickest - (Beyond - Back).Length() : 0.1;
	const Vec3 Over = Vec3{Face.X, Feet.Y + Top + 0.1, Face.Z} + Ahead * (Thick + OverBeyond);
	if (World.Ray(Feet + Up * (Top + 0.1), Over, Hit))
	{
		return false;
	}
	// Down behind it to the ground, or, with a drop there, as far as it can let itself down.
	Vec3 Ground;
	const double Low = Feet.Y + Top - OverDown;
	const bool bGround = World.Ray(Over, {Over.X, Low - 0.02, Over.Z}, Ground);
	const Vec3 Land{Over.X, bGround ? Ground.Y + 0.02 : Low, Over.Z};
	if (!World.Room(Land, BodyHeight))
	{
		return false;
	}
	Out.Kind = Traverse::Over;
	Out.From = Feet;
	Out.To = Land;
	Out.Total = OverTime;
	Out.Left = OverTime;
	// (The legs are drawn up over it: the way the feet would hang is lower than its top.)
	Out.Peak = Top - LegsDrawn;
	return true;
}
}  // namespace

bool FindTraverse(const ISolid& World, const Vec3& Feet, double Yaw, TraversePath& Out)
{
	const Vec3 Up{0.0, 1.0, 0.0};
	const Vec3 Ahead = Math::Direction(Yaw, 0.0);
	const Vec3 Knee = Feet + Up * (VaultMin - 0.05);
	Vec3 Face;
	if (!World.Ray(Knee, Knee + Ahead * VaultReach, Face))
	{
		return FindWindow(World, Feet, Ahead, Out);
	}
	const Vec3 Probe = Face + Ahead * 0.35;
	Vec3 Top;
	Vec3 Hit;
	const bool bTop = World.Ray({Probe.X, Feet.Y + ClimbMax + 0.3, Probe.Z}, {Probe.X, Feet.Y + 0.1, Probe.Z}, Top);
	if (!bTop || Top.Y - Feet.Y < VaultMin)
	{
		return FindWindow(World, Feet, Ahead, Out) || FindOver(World, Feet, Ahead, Face, Out);
	}
	const double Height = Top.Y - Feet.Y;
	const int Which = ObstacleMove(Height);
	// Somewhere to stand on it, and a clear way over the edge at that height.
	if (Which == 0 || !World.Room(Top + Up * 0.02, BodyHeight) || World.Ray(Feet + Up * (Height + 0.3), {Top.X, Top.Y + 0.3, Top.Z}, Hit))
	{
		return FindWindow(World, Feet, Ahead, Out);
	}
	Out.Kind = Which == 1 ? Traverse::Vault : Traverse::Climb;
	Out.From = Feet;
	Out.To = Top + Up * 0.02;
	Out.Total = Which == 1 ? VaultTime : ClimbTime;
	Out.Left = Out.Total;
	Out.Peak = 0.04;
	return true;
}

// ---- The breath of a fight ------------------------------------------------------------------------

void FightBreath::Reset(const Balance& B)
{
	Stamina = B.FightStamina;
	Wait = 0.0;
	bWinded = false;
}

void FightBreath::Step(bool bSprinting, double Effort, bool bBoosted, double Dt, const Balance& B)
{
	if (!(Dt > 0.0))
	{
		return;
	}
	if (bSprinting)
	{
		Stamina = std::max(0.0, Stamina - B.FightSprintPerSec * std::max(1.0, Effort) * Dt);
		Wait = B.FightRegenDelay;
		bWinded = bWinded || Stamina <= 0.0;
	}
	else
	{
		Wait = std::max(0.0, Wait - Dt);
		if (Wait <= 0.0)
		{
			Stamina = std::min(B.FightStamina, Stamina + B.FightRegenPerSec * (bBoosted ? 1.5 : 1.0) * Dt);
		}
	}
	if (bWinded && Stamina >= B.FightStaminaBack)
	{
		bWinded = false;
	}
}

bool FightBreath::Jump(const Balance& B)
{
	if (Stamina < B.FightJumpCost)
	{
		return false;
	}
	Stamina -= B.FightJumpCost;
	Wait = B.FightRegenDelay;
	return true;
}

double FightBreath::AimFactor(const Balance& B) const
{
	return Stamina < B.FightStaminaShaky ? std::max(1.0, B.FightStaminaAim) : 1.0;
}

}  // namespace Wow::Movement

namespace Wow::Downed
{

void State::Knock()
{
	bDown = true;
	bUsed = true;
	Hp = BleedHp;
	Revive = 0.0;
}

int State::Step(bool bHelped, double Dt)
{
	if (!bDown || !(Dt > 0.0))
	{
		return 0;
	}
	// The bleeding waits while someone works on it; let go of, the work is lost twice as fast.
	if (bHelped)
	{
		Revive += Dt;
		if (Revive >= ReviveTime)
		{
			bDown = false;
			Revive = 0.0;
			return 1;
		}
		return 0;
	}
	Revive = std::max(0.0, Revive - 2.0 * Dt);
	Hp -= BleedRate * Dt;
	return Hp <= 0.0 ? -1 : 0;
}

bool State::Hurt(double Damage)
{
	Hp -= std::max(0.0, Damage);
	return Hp > 0.0;
}

}  // namespace Wow::Downed
