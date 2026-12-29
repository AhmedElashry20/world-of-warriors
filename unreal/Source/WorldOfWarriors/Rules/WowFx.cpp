// World of Warriors: how shots, impacts, blood, dust and blasts look (see WowFx.h). Standard C++ only.
#include "WowFx.h"

#include <algorithm>
#include <cmath>

namespace Wow::Fx
{

namespace
{
	double Fade(double From, double To, double PerSec, double Dt)
	{
		return From + (To - From) * (1.0 - std::exp(-PerSec * Dt));
	}

	// splitmix64: the same bits on every machine.
	double Hash01(uint64_t A, uint64_t B)
	{
		uint64_t Z = (A << 32) ^ B ^ 0x9E3779B97F4A7C15ull;
		Z = (Z ^ (Z >> 30)) * 0xBF58476D1CE4E5B9ull;
		Z = (Z ^ (Z >> 27)) * 0x94D049BB133111EBull;
		Z ^= Z >> 31;
		return static_cast<double>(Z >> 11) / 9007199254740992.0;
	}
}

bool IsTracerRound(int N)
{
	return N >= 1 && (N - 1) % TracerEvery == 0;
}

bool Tracer::Start(const Vec3& InFrom, const Vec3& To, double InSpeed, double InLength)
{
	const Vec3 D = To - InFrom;
	Total = D.Length();
	bActive = Total >= 1.0;
	if (bActive)
	{
		From = InFrom;
		Dir = D * (1.0 / Total);
		Speed = std::max(1.0, InSpeed);
		Length = std::max(0.05, InLength);
		Travelled = std::min(TracerStart, Total * 0.5);
	}
	return bActive;
}

bool Tracer::Step(double Dt, Vec3& Head, Vec3& Tail)
{
	if (!bActive)
	{
		return false;
	}
	Travelled += Speed * std::max(Dt, 0.0);
	if (Travelled - Length > Total)
	{
		bActive = false;
		return false;
	}
	Head = From + Dir * std::min(Travelled, Total);
	Tail = From + Dir * std::max(Travelled - Length, 0.0);
	return true;
}

Surface SurfaceFor(const std::string& Name)
{
	struct Named
	{
		const char* Name;
		Surface What;
	};
	static const Named Names[] = {
		{"flesh", Surface::Flesh}, {"body", Surface::Flesh}, {"metal", Surface::Metal}, {"road", Surface::Asphalt},
		{"asphalt", Surface::Asphalt}, {"rock", Surface::Concrete}, {"gravel", Surface::Concrete}, {"concrete", Surface::Concrete},
		{"sand", Surface::Sand}, {"grass", Surface::Sand}, {"water", Surface::Water}, {"plaster", Surface::Plaster},
		{"limestone", Surface::Limestone}, {"mud", Surface::Mud}, {"wood", Surface::Wood}, {"glass", Surface::Glass},
		{"cloth", Surface::Cloth}, {"tile", Surface::Tile},
	};
	for (const Named& N : Names)
	{
		if (Name == N.Name)
		{
			return N.What;
		}
	}
	return Surface::None;
}

Impact ImpactFor(Surface S)
{
	Impact I;
	const auto Sounds = [&I](const char* Stem, int Takes, double Db) {
		I.SoundStem = Stem;
		I.SoundTakes = Takes;
		I.VolumeDb = Db;
	};
	const auto Dust = [&I](Colour C, double Amount, double Size, double Life) {
		I.Dust = C;
		I.DustAmount = Amount;
		I.DustSize = Size;
		I.DustLife = Life;
	};
	const auto Chips = [&I](Chip Kind, int Count, double Size, Colour C) {
		I.ChipKind = Kind;
		I.Chips = Count;
		I.ChipSize = Size;
		I.ChipTint = C;
	};
	const auto Hole = [&I](int First, int Count, double Size, Colour C) {
		I.HoleFirst = First;
		I.HoleCount = Count;
		I.HoleSize = Size;
		I.HoleTint = C;
	};
	switch (S)
	{
	case Surface::Sand:
		// Loose sand: a high soft fountain, and it closes over.
		Dust({0.66, 0.52, 0.36}, 0.9, 1.15, 1.5);
		Chips(Chip::Stone, 9, 0.012, {0.56, 0.43, 0.29});
		Hole(5, 1, 0.16, {0.95, 0.86, 0.74});
		Sounds("impact_sand", 2, -6.0);
		break;
	case Surface::Concrete:
		Dust({0.58, 0.55, 0.5}, 0.8, 0.8, 1.2);
		Chips(Chip::Stone, 8, 0.02, {0.5, 0.48, 0.44});
		Hole(3, 1, 0.14, {1.0, 0.98, 0.94});
		Sounds("impact_concrete", 2, -4.0);
		I.Sparks = 2;
		I.GrazeOdds = 0.45;
		I.SquareOdds = 0.04;
		break;
	case Surface::Asphalt:
		Dust({0.4, 0.37, 0.33}, 0.65, 0.65, 1.0);
		Chips(Chip::Stone, 9, 0.014, {0.12, 0.115, 0.11});
		Hole(3, 1, 0.11, {0.36, 0.35, 0.34});
		Sounds("impact_concrete", 2, -5.0);
		I.Sparks = 3;
		I.GrazeOdds = 0.45;
		I.SquareOdds = 0.04;
		break;
	case Surface::Plaster:
		// Soft render over block: a big pale cloud and flakes.
		Dust({0.78, 0.72, 0.63}, 1.0, 1.0, 1.7);
		Chips(Chip::Stone, 9, 0.024, {0.72, 0.66, 0.57});
		Hole(0, 2, 0.17, {1.0, 0.95, 0.87});
		Sounds("impact_concrete", 2, -5.0);
		I.GrazeOdds = 0.2;
		I.SquareOdds = 0.01;
		break;
	case Surface::Limestone:
		Dust({0.72, 0.6, 0.44}, 0.9, 0.85, 1.4);
		Chips(Chip::Stone, 9, 0.022, {0.62, 0.5, 0.35});
		Hole(2, 1, 0.13, {1.0, 0.86, 0.66});
		Sounds("impact_concrete", 2, -4.0);
		I.Sparks = 1;
		I.GrazeOdds = 0.45;
		I.SquareOdds = 0.04;
		break;
	case Surface::Mud:
		// Mud brick swallows it: brown dust, clods, straw.
		Dust({0.6, 0.45, 0.31}, 1.0, 1.05, 1.9);
		Chips(Chip::Stone, 11, 0.026, {0.46, 0.33, 0.22});
		Hole(4, 1, 0.17, {1.0, 0.86, 0.7});
		Sounds("impact_sand", 2, -4.0);
		break;
	case Surface::Tile:
		Dust({0.62, 0.55, 0.47}, 0.75, 0.7, 1.1);
		Chips(Chip::Stone, 9, 0.018, {0.5, 0.42, 0.34});
		Hole(12, 1, 0.15, {0.95, 0.86, 0.76});
		Sounds("impact_concrete", 2, -4.0);
		I.Sparks = 1;
		I.GrazeOdds = 0.45;
		I.SquareOdds = 0.04;
		break;
	case Surface::Metal:
		Dust({0.42, 0.42, 0.43}, 0.25, 0.35, 0.6);
		I.Sparks = 13;
		Hole(6, 2, 0.055, {1.0, 1.0, 1.0});
		Sounds("impact_metal", 5, -4.0);
		I.GrazeOdds = 0.7;
		I.SquareOdds = 0.12;
		break;
	case Surface::Wood:
		Dust({0.52, 0.38, 0.24}, 0.55, 0.6, 1.0);
		Chips(Chip::Splinter, 9, 0.04, {0.58, 0.4, 0.22});
		Hole(8, 2, 0.085, {1.0, 0.86, 0.68});
		Sounds("impact_wood", 3, -4.0);
		break;
	case Surface::Glass:
		Dust({0.75, 0.8, 0.82}, 0.3, 0.45, 0.6);
		Chips(Chip::Shard, 14, 0.014, {0.72, 0.8, 0.82});
		Hole(10, 2, 0.2, {1.0, 1.0, 1.0});
		Sounds("impact_metal", 5, -8.0);
		break;
	case Surface::Water:
		// A spout, and drops falling back.
		Dust({0.7, 0.74, 0.78}, 0.6, 0.8, 0.6);
		Chips(Chip::Drop, 16, 0.016, {0.5, 0.55, 0.6});
		Sounds("impact_water", 3, -4.0);
		I.GrazeOdds = 0.45;
		break;
	case Surface::Cloth:
		Dust({0.62, 0.56, 0.48}, 0.4, 0.45, 0.9);
		Chips(Chip::Splinter, 3, 0.012, {0.6, 0.54, 0.45});
		Hole(13, 1, 0.045, {1.0, 1.0, 1.0});
		Sounds("impact_sand", 2, -10.0);
		break;
	case Surface::Flesh:
		Sounds("impact_flesh", 2, -2.0);
		break;
	case Surface::None:
	case Surface::Count:
		break;
	}
	return I;
}

std::string ImpactSoundKey(const Impact& I, int Take)
{
	if (I.SoundTakes <= 0)
	{
		return std::string();
	}
	const int M = ((Take % I.SoundTakes) + I.SoundTakes) % I.SoundTakes;
	return I.SoundStem + "_" + std::to_string(M + 1);
}

double RicochetOdds(Surface S, const Vec3& Dir, const Vec3& Normal)
{
	const double L = Dir.Length();
	if (L < 1e-6)
	{
		return 0.0;
	}
	const Impact I = ImpactFor(S);
	return std::fabs(Dir.Dot(Normal) / L) < RicochetGraze ? I.GrazeOdds : I.SquareOdds;
}

Vec3 RicochetDir(const Vec3& Dir, const Vec3& Normal, const Vec3& Wobble)
{
	const double L = Dir.Length();
	if (L < 1e-6)
	{
		return Normal;
	}
	const Vec3 D = Dir * (1.0 / L);
	const double Into = D.Dot(Normal);
	// It leaves flatter than it came: the wall took some of it.
	Vec3 Out = D - Normal * (Into * 1.6) + Wobble;
	const double Away = Out.Dot(Normal);
	if (Away < 0.05)
	{
		Out = Out + Normal * (0.05 - Away);
	}
	const double M = Out.Length();
	return M < 1e-6 ? Normal : Out * (1.0 / M);
}

Wound WoundFor(double Amount, bool bKilled)
{
	Wound W;
	const double A = Math::Clamp(std::isfinite(Amount) ? Amount : 0.0, 0.0, 100.0) / 100.0;
	W.Drops = 5 + static_cast<int>(std::lround(12.0 * A)) + (bKilled ? 3 : 0);
	W.BackDrops = 2 + static_cast<int>(std::lround(3.0 * A));
	W.Mist = 0.24 + 0.3 * A;
	W.MistLife = 0.3 + 0.3 * A;
	W.Speed = 2.6 + 2.6 * A;
	W.Spatter = A < 0.12 && !bKilled ? 0.0 : 0.34 + 0.5 * A;
	return W;
}

double PoolShare(double Age)
{
	// Out fast at first, then ever slower; there is only so much.
	const double T = Math::Clamp(Age / PoolTime, 0.0, 1.0);
	return 1.0 - std::pow(1.0 - T, 2.4);
}

double Dryness(double Age)
{
	const double T = Math::Clamp((Age - 12.0) / (DryTime - 12.0), 0.0, 1.0);
	return T * T * (3.0 - 2.0 * T);
}

double DripEvery(double HealthShare, double Speed)
{
	if (HealthShare <= 0.0 || HealthShare > 0.6)
	{
		return 0.0;
	}
	const double Worse = 1.0 - HealthShare / 0.6;
	const double Still = Math::Lerp(2.6, 0.9, Worse);
	return Still / (1.0 + 0.35 * std::max(0.0, Speed));
}

Puff Dust(double Strength, const Vec3& Carried, const Vec3& Wind)
{
	Puff P;
	// range_fx.gd's dust: 1.5 s, 0.4 m (scaled 0.5..1.1 by the strength), kept low. (Fewer cards than
	// its 18: each of these is a billow, not a dot.)
	P.Count = 5;
	P.Life = 1.5;
	P.Flat = 0.7;
	P.From = {0.9, 0.82, 0.68, 0.42};
	P.To = {0.9, 0.82, 0.68, 0.0};
	const double S = std::max(Strength, 0.0);
	P.SpeedMin = 0.3 * S;
	P.SpeedMax = 1.0 * S;
	P.Size = 0.4 * 1.1 * S;
	const double Flat = std::hypot(Carried.X, Carried.Z);
	P.Spread = Flat > 1.0 ? 70.0 : 90.0;
	P.Gravity = {Wind.X * WindPush, 0.1, Wind.Z * WindPush};
	return P;
}

Muzzle MuzzleFor(const std::string& Hold, bool bSuppressed)
{
	Muzzle M;
	if (Hold == "pistol")
	{
		M = {0.24, 0.26, 0.55, 0.45, 0.05, 2, 2.6, 0.0};
	}
	else if (Hold == "shotgun")
	{
		M = {0.5, 0.75, 1.0, 1.1, 0.2, 3, 1.9, 0.28};
	}
	else if (Hold == "marksman")
	{
		M = {0.42, 0.55, 0.95, 0.9, 0.16, 1, 3.4, 0.0};
	}
	else if (Hold == "none" || Hold.empty())
	{
		return M;
	}
	else
	{
		M = {0.34, 0.42, 0.8, 0.6, 0.085, 1, 3.6, 0.0};
	}
	if (bSuppressed)
	{
		// The can holds the flame: a spark at most, more smoke, slow out of it.
		M.Flash *= 0.22;
		M.Side = 0.0;
		M.Light *= 0.05;
		M.Gas *= 0.8;
		M.Heat *= 1.5;
	}
	return M;
}

double ScorchAlpha(double Age)
{
	if (Age <= ScorchTime * 0.5)
	{
		return 1.0;
	}
	return Math::Clamp(1.0 - (Age - ScorchTime * 0.5) / (ScorchTime * 0.5), 0.0, 1.0);
}

double BlastShake(double Distance)
{
	const double D = std::max(0.0, Distance);
	return D > 60.0 ? 0.0 : std::pow(1.0 - D / 60.0, 2.2);
}

void Hurt::Struck(double Amount, double Right, double Ahead)
{
	const double A = Math::Clamp(std::isfinite(Amount) ? Amount : 0.0, 0.0, 100.0) / 100.0;
	const double Much = Math::Clamp(0.4 + 1.1 * A, 0.0, 1.0);
	const double L = std::hypot(Right, Ahead);
	if (L < 1e-6)
	{
		Bottom = std::max(Bottom, Much * 0.7);
		Left = std::max(Left, Much * 0.4);
		RightSide = std::max(RightSide, Much * 0.4);
	}
	else
	{
		const double R = Right / L, F = Ahead / L;
		Left = std::max(Left, Much * std::max(0.0, -R));
		RightSide = std::max(RightSide, Much * std::max(0.0, R));
		// From before him it is seen above, from behind him below.
		Top = std::max(Top, Much * 0.8 * std::max(0.0, F));
		Bottom = std::max(Bottom, Much * std::max(0.0, -F));
	}
	Shock = std::min(1.0, std::max(Shock, 0.35 + 0.9 * A));
}

void Hurt::Step(double Dt, double Health, bool bDead)
{
	Dt = Math::Clamp(Dt, 0.0, 0.25);
	const double H = Math::Clamp(Health, 0.0, 1.0);
	bBeat = false;
	const double Fall = std::exp(-Dt / 1.9);
	Left *= Fall;
	RightSide *= Fall;
	Top *= Fall;
	Bottom *= Fall;
	Shock *= std::exp(-Dt / 0.32);
	const double Low = H < HurtLow && !bDead ? 1.0 - H / HurtLow : 0.0;
	double GreyTo = Math::Clamp(0.55 * Shock + 0.55 * Low, 0.0, 0.85);
	double BlurTo = Math::Clamp(0.9 * Shock, 0.0, 1.0);
	double DarkTo = 0.0;
	if (bDead)
	{
		// He sees it go: grey first, then dark, never quite black (who killed him is shown over it).
		DeadFor += Dt;
		GreyTo = 1.0;
		BlurTo = 0.75;
		DarkTo = Math::Clamp((DeadFor - 0.5) / 2.2, 0.0, 1.0) * 0.72;
		Bottom = std::max(Bottom, 0.65 * std::min(1.0, DeadFor * 2.0));
	}
	else if (DeadFor > 0.0)
	{
		Clear();  // up again: a clear eye
		return;
	}
	Grey = Fade(Grey, GreyTo, GreyTo > Grey ? (bDead ? 1.6 : 14.0) : 1.4, Dt);
	Blur = Fade(Blur, BlurTo, BlurTo > Blur ? 18.0 : 5.0, Dt);
	Dark = Fade(Dark, DarkTo, 6.0, Dt);
	if (Low > 0.0)
	{
		// 95 to 135 beats a minute, two strokes to a beat.
		const double Rate = Math::Lerp(95.0, 135.0, Low) / 60.0;
		const double Was = Clock;
		Clock += Dt * Rate;
		bBeat = std::floor(Clock) > std::floor(Was);
		const double P = Clock - std::floor(Clock);
		const double One = std::exp(-P * 9.0), Two = P > 0.28 ? 0.6 * std::exp(-(P - 0.28) * 9.0) : 0.0;
		Beat = Math::Clamp((One + Two) * (0.35 + 0.5 * Low), 0.0, 1.0);
	}
	else
	{
		Beat = Fade(Beat, 0.0, 5.0, Dt);
		Clock = 0.98;
	}
}

bool Hurt::Any() const
{
	return Left + RightSide + Top + Bottom + Blur + Grey + Beat + Dark > 0.012;
}

Bolt BoltAt(double Seconds, uint32_t Seed)
{
	Bolt B;
	if (!std::isfinite(Seconds) || std::fabs(Seconds) > 1e12)
	{
		return B;
	}
	const double P = std::floor(Seconds / BoltEvery);
	const uint64_t K = static_cast<uint64_t>(static_cast<int64_t>(P)) * 4u;
	B.At = (P + 0.85 * Hash01(Seed, K)) * BoltEvery;
	B.Bearing = 6.283185307179586 * Hash01(Seed, K + 1);
	const double D = Hash01(Seed, K + 2);
	B.Distance = 500.0 + 4500.0 * D * D;
	B.Seed = static_cast<uint32_t>(Hash01(Seed, K + 3) * 4294967295.0);
	return B;
}

double BoltLight(double Age, uint32_t Seed)
{
	if (Age < 0.0 || Age > 1.2)
	{
		return 0.0;
	}
	double Sum = 0.0;
	double At = 0.0;
	const int Strokes = 3 + static_cast<int>(Seed % 2u);
	for (int I = 0; I < Strokes; ++I)
	{
		if (Age >= At)
		{
			Sum += (I == 0 ? 1.0 : 0.75 - 0.12 * I) * std::exp(-(Age - At) / 0.045);
		}
		At += 0.055 + 0.09 * Hash01(Seed, static_cast<uint64_t>(I) + 11u);
	}
	return std::min(1.0, Sum);
}

}  // namespace Wow::Fx
