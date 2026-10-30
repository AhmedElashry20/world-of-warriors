// World of Warriors: Life mode's hunting (see WowHunt.h). Standard C++ only.
#include "WowHunt.h"

#include "WowMath.h"

#include <cmath>

namespace Wow::Hunt
{

bool Valid(const AnimalDef& D)
{
	auto Pos = [](double V) { return std::isfinite(V) && V > 0.0; };
	return !D.Id.empty() && Pos(D.Health) && Pos(D.WalkSpeed) && Pos(D.RunSpeed) && D.WalkSpeed < D.RunSpeed && Pos(D.SenseRange)
		&& Pos(D.CrouchSense) && Pos(D.ProneSense) && D.ProneSense <= D.CrouchSense && D.CrouchSense <= 1.0 && Pos(D.HearShot) && Pos(D.FleeSeconds) && Pos(D.Roam) && Pos(D.BodyHeight)
		&& Pos(D.BodyLength) && Pos(D.BodyRadius) && Pos(D.HeadHeight) && Pos(D.HeadRadius) && std::isfinite(D.HeadForward)
		&& FindItem(D.MeatItem) != nullptr && D.Meat >= 1 && D.Meat <= 20 && Pos(D.RespawnSeconds);
}

double SenseRange(const AnimalDef& D, int Stance)
{
	if (Stance == Movement::Prone)
	{
		return D.SenseRange * D.ProneSense;
	}
	return D.SenseRange * (Stance == Movement::Crouch ? D.CrouchSense : 1.0);
}

Hit HitAnimal(const Vec3& O, const Vec3& D, const Vec3& Feet, double Yaw, const AnimalDef& Def, double MaxDist)
{
	const double Half = Def.BodyLength * 0.5;
	const Vec3 Back = Feet + Math::RotateYaw({0.0, Def.BodyHeight, Half}, Yaw);
	const Vec3 Front = Feet + Math::RotateYaw({0.0, Def.BodyHeight, -Half}, Yaw);
	const Vec3 HeadC = Feet + Math::RotateYaw({0.0, Def.HeadHeight, -Def.HeadForward}, Yaw);
	const double Th = Hitscan::RaySphere(O, D, HeadC, Def.HeadRadius);
	const double Tb = Hitscan::RayCapsule(O, D, Back, Front, Def.BodyRadius);
	Hit Best;
	if (Th >= 0.0 && Th <= MaxDist)
	{
		Best = {true, Th, true};
	}
	if (Tb >= 0.0 && Tb <= MaxDist && (!Best.bHit || Tb < Best.Dist))
	{
		Best = {true, Tb, false};
	}
	return Best;
}

double YawOf(const Vec3& V)
{
	return V.X == 0.0 && V.Z == 0.0 ? 0.0 : std::atan2(-V.X, -V.Z);
}

Animal::Animal(const AnimalDef& InDef, const Vec3& InHome, uint64_t Seed) : D(InDef), Home(InHome), Rng(Seed), Hp(InDef.Health)
{
	Timer = 1.0 + Next01() * 4.0;
	Heading = Next01() * 2.0 * Math::Pi;
	Yaw = Heading;
}

double Animal::Next01()
{
	return static_cast<double>(Math::Mix(Rng++) >> 11) * (1.0 / 9007199254740992.0);
}

void Animal::Scare(const Vec3& Feet, const Vec3& From)
{
	Vec3 Away{Feet.X - From.X, 0.0, Feet.Z - From.Z};
	if (Away.Length() < 1e-6)
	{
		Away = Math::Direction(Next01() * 2.0 * Math::Pi, 0.0);
	}
	// Away, a little to one side or the other (no two run the same line): the side chosen once per
	// fright, so it runs a steady line while the danger stays.
	if (State != Mood::Flee)
	{
		Side = (Next01() - 0.5) * 0.6;
	}
	Heading = YawOf(Away) + Side;
	FleeFrom = From;
	State = Mood::Flee;
	Timer = D.FleeSeconds;
}

Steer Animal::Step(double Dt, const Vec3& Feet, const std::vector<Threat>& Threats, bool bShotHeard, const Vec3& ShotFrom)
{
	Steer Out;
	Out.Yaw = Yaw;
	if (State == Mood::Dead || !(Dt > 0.0) || !std::isfinite(Dt))
	{
		return Out;
	}
	// The nearest soldier it senses, and a shot it heard: it runs (and keeps running while sensed).
	const Threat* Near = nullptr;
	double NearD = 0.0;
	for (const Threat& T : Threats)
	{
		const double Dist = std::hypot(T.At.X - Feet.X, T.At.Z - Feet.Z);
		if (Dist <= SenseRange(D, T.Stance) && (!Near || Dist < NearD))
		{
			Near = &T;
			NearD = Dist;
		}
	}
	if (Near)
	{
		Scare(Feet, Near->At);
	}
	else if (bShotHeard && std::hypot(ShotFrom.X - Feet.X, ShotFrom.Z - Feet.Z) <= D.HearShot)
	{
		Scare(Feet, ShotFrom);
	}
	Timer -= Dt;
	double Speed = 0.0;
	switch (State)
	{
	case Mood::Flee:
		Speed = D.RunSpeed;
		if (Timer <= 0.0)
		{
			State = Mood::Graze;
			Timer = 3.0 + Next01() * 5.0;
			Speed = 0.0;
		}
		break;
	case Mood::Walk:
		Speed = D.WalkSpeed;
		if (Timer <= 0.0)
		{
			State = Mood::Graze;
			Timer = 3.0 + Next01() * 5.0;
			Speed = 0.0;
		}
		break;
	case Mood::Graze:
		if (Timer <= 0.0)
		{
			State = Mood::Walk;
			Timer = 4.0 + Next01() * 6.0;
			// Too far from home: back toward it; else anywhere.
			const Vec3 ToHome{Home.X - Feet.X, 0.0, Home.Z - Feet.Z};
			Heading = ToHome.Length() > D.Roam ? YawOf(ToHome) + (Next01() - 0.5) * 0.5 : Next01() * 2.0 * Math::Pi;
			Speed = D.WalkSpeed;
		}
		break;
	case Mood::Dead:
		break;
	}
	if (Speed > 0.0)
	{
		Out.Velocity = Math::Direction(Heading, 0.0) * Speed;
		Out.bMoving = true;
		// It turns toward where it goes (quickly when running).
		Yaw = Math::LerpAngle(Yaw, Heading, Math::Clamp(Dt * (State == Mood::Flee ? 8.0 : 3.0), 0.0, 1.0));
	}
	Out.Yaw = Yaw;
	return Out;
}

bool Animal::Hurt(double Damage, const Vec3& Feet, const Vec3& From)
{
	if (State == Mood::Dead || !(Damage > 0.0) || !std::isfinite(Damage))
	{
		return false;
	}
	Hp -= Damage;
	if (Hp <= 0.0)
	{
		Hp = 0.0;
		State = Mood::Dead;
		return true;
	}
	Scare(Feet, From);
	return false;
}

int Carcass::Butcher(Character& C)
{
	if (bDone || !Valid(D))
	{
		return 0;
	}
	bDone = true;
	Needs::AddItem(C, D.MeatItem, D.Meat);
	return D.Meat;
}

} // namespace Wow::Hunt
