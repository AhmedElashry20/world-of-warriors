// The one place Unreal's units and axes meet the rules' (WowMath.h).
//   Rules: metres; Y up; yaw 0 looks along -Z, +X is to the right; yaw turns about +Y.
//   Unreal: centimetres; Z up; yaw 0 looks along +X, +Y is to the right; yaw in degrees.
// So rules (x, y, z) m = Unreal (-z, x, y) * 100 cm, and Unreal yaw = -rules yaw.
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowMath.h"

namespace WowConvert
{
	inline FVector ToUnreal(const Wow::Vec3& V)
	{
		return FVector(-V.Z, V.X, V.Y) * 100.0;
	}

	inline Wow::Vec3 ToRules(const FVector& V)
	{
		return {V.Y / 100.0, V.Z / 100.0, -V.X / 100.0};
	}

	// A direction (no scaling).
	inline FVector DirToUnreal(const Wow::Vec3& V)
	{
		return FVector(-V.Z, V.X, V.Y);
	}

	inline Wow::Vec3 DirToRules(const FVector& V)
	{
		return {V.Y, V.Z, -V.X};
	}

	inline double YawToRules(double UnrealYawDegrees)
	{
		return Wow::Math::Wrap(-FMath::DegreesToRadians(UnrealYawDegrees), -Wow::Math::Pi, Wow::Math::Pi);
	}

	inline double YawToUnreal(double RulesYaw)
	{
		return -FMath::RadiansToDegrees(RulesYaw);
	}

	inline double PitchToRules(double UnrealPitchDegrees)
	{
		return FMath::DegreesToRadians(FRotator::NormalizeAxis(UnrealPitchDegrees));
	}

	inline double PitchToUnreal(double RulesPitch)
	{
		return FMath::RadiansToDegrees(RulesPitch);
	}

	// The rules' ground plane (x, z) as a Vec2 {x, z}: from and to Unreal (at height Z cm).
	inline Wow::Vec2 GroundToRules(const FVector& V)
	{
		return {V.Y / 100.0, -V.X / 100.0};
	}

	inline FVector GroundToUnreal(const Wow::Vec2& P, double Z = 0.0)
	{
		return FVector(-P.Y * 100.0, P.X * 100.0, Z);
	}

	// An area of the ground (Unreal X/Y, cm) as the rules' rectangle (x, z, metres).
	template <typename RectType>
	inline RectType AreaToRules(const FBox2D& Box)
	{
		return RectType{Box.Min.Y / 100.0, -Box.Max.X / 100.0, (Box.Max.Y - Box.Min.Y) / 100.0, (Box.Max.X - Box.Min.X) / 100.0};
	}
}
