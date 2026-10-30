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
