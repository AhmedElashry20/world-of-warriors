#include "WowWeather.h"

#include <algorithm>
#include <cmath>

namespace Wow::Weather
{

namespace
{
	// splitmix64: the same bits on every machine.
	double WeatherHash01(uint32_t Seed, int64_t Period)
	{
		uint64_t Z = (static_cast<uint64_t>(Seed) << 32) ^ static_cast<uint64_t>(Period) ^ 0x9E3779B97F4A7C15ull;
		Z = (Z ^ (Z >> 30)) * 0xBF58476D1CE4E5B9ull;
		Z = (Z ^ (Z >> 27)) * 0x94D049BB133111EBull;
		Z ^= Z >> 31;
		return static_cast<double>(Z >> 11) / 9007199254740992.0;  // [0, 1)
	}

	double Smooth(double T)
	{
		const double C = Math::Clamp(T, 0.0, 1.0);
		return C * C * (3.0 - 2.0 * C);
	}
}

const char* KindName(Kind K)
{
	switch (K)
	{
	case Kind::Dusty:
		return "dusty";
	case Kind::Storm:
		return "storm";
	case Kind::Clear:
	default:
		return "clear";
	}
}

Kind KindOf(uint32_t Seed, int64_t Period, const Balance& B)
{
	if (Seed == 0)
	{
		return Kind::Clear;
	}
	const double H = WeatherHash01(Seed, Period);
	const double Storm = Math::Clamp(B.WeatherStormChance, 0.0, 1.0);
	const double Dusty = Math::Clamp(B.WeatherDustyChance, 0.0, 1.0 - Storm);
	if (H < Storm)
	{
		return Kind::Storm;
	}
	return H < Storm + Dusty ? Kind::Dusty : Kind::Clear;
}

double DustOf(Kind K, const Balance& B)
{
	switch (K)
	{
	case Kind::Storm:
		return 1.0;
	case Kind::Dusty:
		return Math::Clamp(B.WeatherDustyDust, 0.0, 1.0);
	case Kind::Clear:
	default:
		return 0.0;
	}
}

Sky At(double Seconds, uint32_t Seed, const Balance& B)
{
	Sky S;
	const double Length = std::max(60.0, B.WeatherPeriod);
	if (!std::isfinite(Seconds))
	{
		Seconds = 0.0;
	}
	const double P = std::floor(Seconds / Length);
	// Far beyond any calendar: held to the clear sky rather than overflowing the period's number.
	if (std::fabs(P) > 1e15)
	{
		S.NextIn = Length;
		return S;
	}
	const int64_t Period = static_cast<int64_t>(P);
	const double Into = Seconds - P * Length;
	S.Now = KindOf(Seed, Period, B);
	S.Was = KindOf(Seed, Period - 1, B);
	S.Next = KindOf(Seed, Period + 1, B);
	S.NextIn = Length - Into;
	const double Blend = std::min(std::max(1.0, B.WeatherBlend), Length);
	S.Dust = Math::Lerp(DustOf(S.Was, B), DustOf(S.Now, B), Smooth(Into / Blend));
	return S;
}

double SightFactor(double Dust, const Balance& B)
{
	const double D = Math::Clamp(Dust, 0.0, 1.0);
	return 1.0 - D * (1.0 - Math::Clamp(B.WeatherStormSight, 0.0, 1.0));
}

Vec2 WindIn(Vec2 Base, double Dust, const Balance& B)
{
	const double Floor = Math::Clamp(Dust, 0.0, 1.0) * std::max(0.0, B.WeatherStormWind);
	const double Speed = Base.Length();
	if (Speed >= Floor || Speed < 1e-6)
	{
		return Base;
	}
	return Base * (Floor / Speed);
}

double ThirstFactor(double Dust, const Balance& B)
{
	return 1.0 + Math::Clamp(Dust, 0.0, 1.0) * (std::max(1.0, B.WeatherStormThirst) - 1.0);
}

double FogDensity(double Dust, double ClearDensity, const Balance& B)
{
	const double Clear = std::isfinite(ClearDensity) ? std::max(0.0, ClearDensity) : 0.0;
	return Math::Lerp(Clear, std::max(Clear, B.WeatherStormFog), Math::Clamp(Dust, 0.0, 1.0));
}

SunAt Sun(double Hour, double Dust, const Balance& B)
{
	SunAt S;
	const double H = std::isfinite(Hour) ? std::fmod(std::fmod(Hour, 24.0) + 24.0, 24.0) : 12.0;
	const double Rise = Math::Clamp(B.NightEndHour, 0.0, 23.0);
	const double Set = Math::Clamp(B.NightStartHour, Rise + 1.0, 24.0);
	const double Day = Set - Rise;
	double SunAzimuth = 0.0;
	if (H >= Rise && H <= Set)
	{
		const double F = (H - Rise) / Day;
		S.SunElevation = B.SunHighest * std::sin(Math::Pi * F);
		SunAzimuth = (F - 0.5) * 180.0;
	}
	else
	{
		const double F = (H > Set ? H - Set : H + 24.0 - Set) / (24.0 - Day);
		S.SunElevation = -B.SunLowest * std::sin(Math::Pi * F);
		SunAzimuth = 90.0 + F * 180.0;  // round under the world, east again by morning
	}
	const double Air = 1.0 - 0.5 * Math::Clamp(Dust, 0.0, 1.0);
	if (S.SunElevation >= -6.0)
	{
		S.Elevation = S.SunElevation;
		S.Azimuth = SunAzimuth;
		S.Light = Math::Clamp(S.SunElevation / std::max(0.1, B.SunFullAbove), 0.0, 1.0) * Air;
	}
	else
	{
		S.bMoon = true;
		S.Elevation = Math::Clamp(B.SunMoonHeight, 5.0, 90.0);
		S.Azimuth = SunAzimuth - 180.0;
		S.Light = Math::Clamp(B.SunNightLight, 0.0, 1.0) * Math::Clamp((-6.0 - S.SunElevation) / 6.0, 0.0, 1.0) * Air;
	}
	// Never straight up (a light pointing straight down has no bearing to compare).
	S.Elevation = std::min(S.Elevation, 89.0);
	while (S.Azimuth > 180.0)
	{
		S.Azimuth -= 360.0;
	}
	while (S.Azimuth <= -180.0)
	{
		S.Azimuth += 360.0;
	}
	return S;
}

} // namespace Wow::Weather

namespace Wow
{

Going GoingFor(const std::string& Surface, double Grade, const Vec3& MoveDir, Vec2 W, const Balance& B)
{
	Going G;
	if (std::hypot(MoveDir.X, MoveDir.Z) < 0.05)
	{
		return G;
	}
	G.Speed = Terrain::SpeedFactor(Surface, Grade, B) * Wind::MoveFactor(MoveDir, W, B);
	G.Effort = Terrain::Effort(Surface, Grade, B) * Wind::Effort(MoveDir, W, B);
	return G;
}

} // namespace Wow

namespace Wow::Ballistics
{

namespace
{
	// The level right of a way (rules axes: yaw 0 looks along -Z, +X is right), unit; none for straight up.
	bool LevelRight(const Vec3& Dir, Vec3& Out)
	{
		const double Len = std::hypot(Dir.X, Dir.Z);
		if (!(Len > 1e-6))
		{
			return false;
		}
		Out = {-Dir.Z / Len, 0.0, Dir.X / Len};
		return true;
	}
}

double DriftAt(const Vec3& Dir, Vec2 Wind, double Distance, double DriftK)
{
	Vec3 Right;
	if (!std::isfinite(Distance) || Distance <= 0.0 || !std::isfinite(DriftK) || DriftK <= 0.0 || !LevelRight(Dir, Right)
		|| !std::isfinite(Wind.X) || !std::isfinite(Wind.Y))
	{
		return 0.0;
	}
	const double Cross = Wind.X * Right.X + Wind.Y * Right.Z;
	return Cross * DriftK * Distance * Distance;
}

Vec3 Drifted(const Vec3& Dir, Vec2 Wind, double Distance, double DriftK)
{
	Vec3 Right;
	const double Side = DriftAt(Dir, Wind, Distance, DriftK);
	if (Side == 0.0 || !LevelRight(Dir, Right))
	{
		return Dir;
	}
	const double Angle = Math::Clamp(Side / Distance, -0.05, 0.05);
	const Vec3 Turned = Dir + Right * (Angle * Dir.Length());
	const double Len = Turned.Length();
	return Len > 0.0 ? Turned * (Dir.Length() / Len) : Dir;
}

} // namespace Wow::Ballistics
