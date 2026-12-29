#include "WowWounds.h"

#include <algorithm>
#include <cmath>

namespace Wow::Wounds
{

const char* ZoneName(Zone Z)
{
	switch (Z)
	{
	case Zone::Head:
		return "head";
	case Zone::Arm:
		return "arm";
	case Zone::Leg:
		return "leg";
	case Zone::Torso:
	default:
		return "torso";
	}
}

Zone ZoneOf(const Vec3& At, const Vec3& Feet, int Stance, double Yaw, double Lean, bool bHead)
{
	if (bHead)
	{
		return Zone::Head;
	}
	if (!std::isfinite(At.X) || !std::isfinite(At.Y) || !std::isfinite(At.Z))
	{
		return Zone::Torso;
	}
	const Vec3 Forward = Math::RotateYaw({0.0, 0.0, -1.0}, Yaw);
	if (Stance == Movement::Prone)
	{
		// Lying: the head ahead, the legs behind the hips.
		return (At - Feet).Dot(Forward) < -0.3 ? Zone::Leg : Zone::Torso;
	}
	if (Stance == Movement::Slide)
	{
		// Sliding: feet first.
		return (At - Feet).Dot(Forward) > 0.2 ? Zone::Leg : Zone::Torso;
	}
	const double Hips = Stance == Movement::Crouch ? 0.5 : 0.9;
	if (At.Y - Feet.Y < Hips)
	{
		return Zone::Leg;
	}
	// The arms hang at the sides: round the body's axis (which leans with the body, as the hit
	// test's capsule: none at the hips, 0.7 of the lean at the shoulders) within ArmAngle of the
	// side. Seen from the front that is the outer edges; from the side most of what shows (the arm
	// covers the flank), as on a real body.
	constexpr double ArmAngle = 35.0;
	const Vec3 Right = Math::RotateYaw({1.0, 0.0, 0.0}, Yaw);
	const double Top = Stance == Movement::Crouch ? Hitscan::BodyTopCrouch : Hitscan::BodyTopStand;
	const double Up = Math::Clamp((At.Y - Feet.Y - Hitscan::BodyBottom) / std::max(0.1, Top - Hitscan::BodyBottom), 0.0, 1.0);
	const Vec3 Axis = Feet + Movement::LeanOffsetFor(Yaw, Lean) * (0.7 * Up);
	const Vec3 Off = At - Axis;
	const double Side = std::fabs(Off.Dot(Right));
	const double Front = std::fabs(Off.Dot(Forward));
	return Side > 0.05 && std::atan2(Front, Side) < Math::Radians(ArmAngle) ? Zone::Arm : Zone::Torso;
}

double DamageFactor(Zone Z, const Balance& B)
{
	switch (Z)
	{
	case Zone::Arm:
		return Math::Clamp(B.WoundArmDamage, 0.1, 2.0);
	case Zone::Leg:
		return Math::Clamp(B.WoundLegDamage, 0.1, 2.0);
	case Zone::Head:
	case Zone::Torso:
	default:
		return 1.0;
	}
}

void OnHit(Character& C, Zone Z, double Damage, const Balance& B)
{
	if (!std::isfinite(Damage) || Damage < B.BleedFrom || Z == Zone::Head)
	{
		return;
	}
	const double Opens = Z == Zone::Torso ? B.BleedTorso : B.BleedLimb;
	C.BleedRate = std::min(std::max(0.0, B.BleedMax), std::max(0.0, C.BleedRate) + Opens);
	if (Damage >= B.LimbFrom)
	{
		C.bLegWound = C.bLegWound || Z == Zone::Leg;
		C.bArmWound = C.bArmWound || Z == Zone::Arm;
	}
}

double Bleed(Character& C, double Dt, const Balance& B)
{
	if (!std::isfinite(C.BleedRate) || C.BleedRate <= 0.0 || !std::isfinite(Dt) || Dt <= 0.0)
	{
		C.BleedRate = std::isfinite(C.BleedRate) ? std::max(0.0, C.BleedRate) : 0.0;
		return 0.0;
	}
	const double Lost = C.BleedRate * Dt;
	// A small wound closes by itself in time; a bad one bleeds on until it is bound.
	if (C.BleedRate <= B.BleedClotsBelow)
	{
		C.BleedRate = std::max(0.0, C.BleedRate - B.BleedClotPerSec * Dt);
	}
	return Lost;
}

void Bandage(Character& C)
{
	C.BleedRate = 0.0;
}

void Mend(Character& C)
{
	C.BleedRate = 0.0;
	C.bLegWound = false;
	C.bArmWound = false;
}

double Fall(Character& C, double ImpactSpeed, const Balance& B)
{
	if (!std::isfinite(ImpactSpeed) || ImpactSpeed <= B.FallSafeSpeed)
	{
		return 0.0;
	}
	if (ImpactSpeed > B.FallFractureSpeed)
	{
		C.bLegWound = true;
	}
	return (ImpactSpeed - B.FallSafeSpeed) * std::max(0.0, B.FallDamagePerMps);
}

double SpeedFactor(const Character& C, const Balance& B)
{
	return C.bLegWound ? Math::Clamp(B.WoundLegSpeed, 0.3, 1.0) : 1.0;
}

double AimFactor(const Character& C, const Balance& B)
{
	return C.bArmWound ? Math::Clamp(B.WoundArmAim, 1.0, 2.0) : 1.0;
}

double KickFactor(const Character& C, const Balance& B)
{
	return C.bArmWound ? Math::Clamp(B.WoundArmKick, 1.0, 3.0) : 1.0;
}

} // namespace Wow::Wounds
