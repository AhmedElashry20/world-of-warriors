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
	case Kind::Rain:
		return "rain";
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
	const double Rain = Math::Clamp(B.WeatherRainChance, 0.0, 1.0 - Storm - Dusty);
	if (H < Storm)
	{
		return Kind::Storm;
	}
	if (H < Storm + Dusty)
	{
		return Kind::Dusty;
	}
	return H < Storm + Dusty + Rain ? Kind::Rain : Kind::Clear;
}

double StormFront(const Sky& S, const Balance& B)
{
	const double Length = std::max(60.0, B.WeatherPeriod);
	const double Blend = std::min(std::max(1.0, B.WeatherBlend), Length);
	// Over the map's middle when half the change is done.
	const double Arrives = Blend * 0.5;
	if (S.Now == Kind::Storm)
	{
		return S.Was == Kind::Storm ? -1e9 : (Arrives - (Length - S.NextIn)) * FrontSpeed;
	}
	if (S.Next == Kind::Storm && S.NextIn < FrontSeen)
	{
		return (Arrives + S.NextIn) * FrontSpeed;
	}
	return 1e9;
}

double DustHaze(double Dust, const Balance& B)
{
	const double D = Math::Clamp(Dust, 0.0, 1.0);
	// (75 m: the enemy's sight in clear air, Ai::SightRange.)
	const double Sight = 75.0 * SightFactor(1.0, B);
	return 1.9 / std::max(5.0, Sight) * std::pow(D, 2.4);
}

double RainOf(Kind K)
{
	return K == Kind::Rain ? 1.0 : 0.0;
}

Sky Held(Kind K, const Balance& B)
{
	Sky S;
	S.Now = S.Was = S.Next = K;
	S.Dust = DustOf(K, B);
	S.Rain = RainOf(K);
	S.Wet = S.Rain;
	S.NextIn = std::max(60.0, B.WeatherPeriod);
	return S;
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
	const double Mix = Smooth(Into / Blend);
	S.Dust = Math::Lerp(DustOf(S.Was, B), DustOf(S.Now, B), Mix);
	S.Rain = Math::Lerp(RainOf(S.Was), RainOf(S.Now), Mix);
	// The ground: soaking while it rains (from as wet as the period before left it), drying after.
	// The drying is held to one period, so only the period before matters.
	const double WetTime = Math::Clamp(B.WeatherWetTime, 1.0, Length);  // soaked within its period
	const double DryTime = Math::Clamp(B.WeatherDryTime, 1.0, std::max(1.0, Length - Blend * 0.5));
	if (S.Now == Kind::Rain)
	{
		const double Carried = S.Was == Kind::Rain ? 1.0 : 0.0;
		S.Wet = std::min(1.0, Carried + Into / WetTime);
	}
	else if (S.Was == Kind::Rain)
	{
		// The rain fades over the blend: the drying starts as it stops.
		S.Wet = std::max(0.0, 1.0 - std::max(0.0, Into - Blend * 0.5) / DryTime);
	}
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

double SightIn(const Sky& S, const Balance& B)
{
	const double R = Math::Clamp(S.Rain, 0.0, 1.0);
	return SightFactor(S.Dust, B) * Math::Lerp(1.0, Math::Clamp(B.WeatherRainSight, 0.0, 1.0), R);
}

double ThirstIn(const Sky& S, const Balance& B)
{
	const double R = Math::Clamp(S.Rain, 0.0, 1.0);
	return ThirstFactor(S.Dust, B) * Math::Lerp(1.0, Math::Clamp(B.WeatherRainThirst, 0.5, 1.0), R);
}

double FogIn(const Sky& S, double ClearDensity, const Balance& B)
{
	const double Dust = FogDensity(S.Dust, ClearDensity, B);
	const double Clear = std::isfinite(ClearDensity) ? std::max(0.0, ClearDensity) : 0.0;
	const double Rain = Math::Lerp(Clear, std::max(Clear, B.WeatherRainFog), Math::Clamp(S.Rain, 0.0, 1.0));
	return std::max(Dust, Rain);
}

double HearingIn(const Sky& S, const Balance& B)
{
	return Math::Lerp(1.0, Math::Clamp(B.WeatherRainHearing, 0.0, 1.0), Math::Clamp(S.Rain, 0.0, 1.0));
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

bool TimeNamed(const std::string& Name, const Balance& B, TimeOfDay& Out)
{
	TimeOfDay T;
	if (Name == "morning")
	{
		T.Hour = B.NightEndHour + 1.6;
	}
	else if (Name == "noon" || Name == "rain")
	{
		T.Hour = (B.NightEndHour + B.NightStartHour) * 0.5;
	}
	else if (Name == "sunset")
	{
		T.Hour = B.NightStartHour - 0.5;
	}
	else if (Name == "night" || Name == "night_rain")
	{
		T.Hour = 22.0;
	}
	else
	{
		return false;
	}
	T.bRain = Name == "rain" || Name == "night_rain";
	Out = T;
	return true;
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

double DropAt(double Distance, double MuzzleSpeed, double ZeroRange, double G)
{
	if (!std::isfinite(Distance) || Distance <= 0.0 || !std::isfinite(MuzzleSpeed) || MuzzleSpeed < 1.0 || !std::isfinite(ZeroRange)
		|| ZeroRange < 0.0 || !std::isfinite(G))
	{
		return 0.0;
	}
	return 0.5 * G / (MuzzleSpeed * MuzzleSpeed) * (Distance * Distance - Distance * ZeroRange);
}

Vec3 Dropped(const Vec3& Dir, double Distance, double MuzzleSpeed, double ZeroRange, double G)
{
	const double Drop = DropAt(Distance, MuzzleSpeed, ZeroRange, G);
	const double Len = Dir.Length();
	if (Drop == 0.0 || !(Len > 0.0))
	{
		return Dir;
	}
	// Turned down (a drop) or up (high before the zero) about the level right: the pitch less the angle.
	const double Angle = Math::Clamp(Drop / Distance, -0.05, 0.05);
	const double Level = std::hypot(Dir.X, Dir.Z);
	const double Pitch = std::atan2(Dir.Y, Level) - Angle;
	if (!(Level > 1e-6))
	{
		return Dir;  // straight up or down: no level to fall from
	}
	const double C = std::cos(Pitch);
	return Vec3{Dir.X / Level * C, std::sin(Pitch), Dir.Z / Level * C} * Len;
}

namespace
{
	// Where the bullet is at `D` metres along the aimed unit line `U` from `Eye`.
	Vec3 BulletAt(const Vec3& Eye, const Vec3& U, Vec2 Wind, double D, double DriftK, double MuzzleSpeed, double ZeroRange)
	{
		Vec3 P = Eye + U * D;
		Vec3 Right;
		if (LevelRight(U, Right))
		{
			P = P + Right * DriftAt(U, Wind, D, DriftK);
			// Down across the line: the world's up less its share along the line, unit.
			const Vec3 Up{0.0, 1.0, 0.0};
			Vec3 Across = Up - U * U.Dot(Up);
			const double Len = Across.Length();
			if (Len > 1e-6)
			{
				Across = Across * (1.0 / Len);
				// Gravity across the line is cos(pitch) of it; the sights' lift (the zero) is not gravity's.
				const double CosPitch = std::hypot(U.X, U.Z);
				const double Lift = DropAt(D, MuzzleSpeed, ZeroRange) - DropAt(D, MuzzleSpeed, 0.0);  // the zero's term, negative
				P = P - Across * (DropAt(D, MuzzleSpeed, 0.0) * CosPitch + Lift);
			}
		}
		return P;
	}
}

std::vector<Vec3> Path(const Vec3& Eye, const Vec3& Dir, Vec2 Wind, double Range, double DriftK, double MuzzleSpeed, double ZeroRange,
	int Segments)
{
	std::vector<Vec3> Out;
	const double Len = Dir.Length();
	if (!(Len > 0.0) || !std::isfinite(Range) || Range <= 0.0)
	{
		Out.push_back(Eye);
		return Out;
	}
	const Vec3 U = Dir * (1.0 / Len);
	const int N = std::max(1, std::min(Segments, 32));
	Out.reserve(static_cast<size_t>(N) + 1);
	Out.push_back(Eye);
	for (int I = 1; I <= N; ++I)
	{
		const double D = Range * static_cast<double>(I) / static_cast<double>(N);
		Out.push_back(Segments <= 0 ? Eye + U * D : BulletAt(Eye, U, Wind, D, DriftK, MuzzleSpeed, ZeroRange));
	}
	return Out;
}

double MostStray(const Vec3& Dir, Vec2 Wind, double Range, double DriftK, double MuzzleSpeed, double ZeroRange)
{
	if (!std::isfinite(Range) || Range <= 0.0)
	{
		return 0.0;
	}
	const double Side = std::fabs(DriftAt(Dir, Wind, Range, DriftK));
	// The drop's largest either way: at the far end, or the rise's top at half the zero.
	const double Fall = std::max(std::fabs(DropAt(Range, MuzzleSpeed, ZeroRange)), std::fabs(DropAt(std::min(Range, ZeroRange * 0.5), MuzzleSpeed, ZeroRange)));
	return Side + Fall;
}

Vec3 AimFor(const Vec3& Eye, const Vec3& Target, Vec2 Wind, double DriftK, double MuzzleSpeed, double ZeroRange)
{
	const Vec3 To = Target - Eye;
	const double D = To.Length();
	if (!(D > 0.0))
	{
		return Target;
	}
	// Where a bullet aimed straight at it would go, and the target moved the other way by as much.
	const Vec3 Lands = BulletAt(Eye, To * (1.0 / D), Wind, D, DriftK, MuzzleSpeed, ZeroRange);
	return Target + (Target - Lands);
}

Hold HoldFor(const Vec3& Dir, Vec2 Wind, double Range, double DriftK, double MuzzleSpeed, double ZeroRange)
{
	Hold H;
	if (!std::isfinite(Range) || Range <= 0.0)
	{
		return H;
	}
	H.Range = Range;
	// Where the bullet is at that range against where the line of sight is (the same way the
	// server's hit test takes it, Path: the slope's cosine on gravity, the zero's lift).
	const double Len = Dir.Length();
	Vec3 Right;
	if (!(Len > 0.0) || !LevelRight(Dir, Right))
	{
		H.DropM = DropAt(Range, MuzzleSpeed, ZeroRange);
		H.ElevationMil = H.DropM / Range * 1000.0;
		return H;  // straight up or down: no level, no drift
	}
	const Vec3 U = Dir * (1.0 / Len);
	const Vec3 Off = BulletAt({}, U, Wind, Range, DriftK, MuzzleSpeed, ZeroRange) - U * Range;
	Vec3 Across = Vec3{0.0, 1.0, 0.0} - U * U.Y;
	const double AcrossLen = Across.Length();
	Across = AcrossLen > 1e-9 ? Across * (1.0 / AcrossLen) : Vec3{0.0, 1.0, 0.0};
	H.DropM = -Off.Dot(Across);
	H.DriftM = Off.Dot(Right);
	H.ElevationMil = H.DropM / Range * 1000.0;
	H.WindMil = -H.DriftM / Range * 1000.0;
	return H;
}

} // namespace Wow::Ballistics
