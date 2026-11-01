// World of Warriors: how shots, impacts, dust and blasts look (see WowFx.h). Standard C++ only.
#include "WowFx.h"

#include <algorithm>
#include <cmath>

namespace Wow::Fx
{

bool Tracer::Start(const Vec3& InFrom, const Vec3& To)
{
	const Vec3 D = To - InFrom;
	Total = D.Length();
	bActive = Total >= 1.0;
	if (bActive)
	{
		From = InFrom;
		Dir = D * (1.0 / Total);
		Travelled = TracerStart;
	}
	return bActive;
}

bool Tracer::Step(double Dt, Vec3& Head, Vec3& Tail)
{
	if (!bActive)
	{
		return false;
	}
	Travelled += TracerSpeed * std::max(Dt, 0.0);
	if (Travelled - TracerLength > Total)
	{
		bActive = false;
		return false;
	}
	Head = From + Dir * std::min(Travelled, Total);
	Tail = From + Dir * std::max(Travelled - TracerLength, 0.0);
	return true;
}

Surface SurfaceFor(const std::string& Name)
{
	if (Name == "flesh" || Name == "body")
	{
		return Surface::Flesh;
	}
	if (Name == "metal")
	{
		return Surface::Metal;
	}
	if (Name == "road" || Name == "rock" || Name == "gravel" || Name == "concrete")
	{
		return Surface::Concrete;
	}
	if (Name == "sand" || Name == "grass" || Name == "water")
	{
		return Surface::Sand;
	}
	return Surface::None;
}

namespace
{
	Puff Burst(int Count, double Life, Colour C, double VMin, double VMax, double Size)
	{
		Puff P;
		P.Count = Count;
		P.Life = Life;
		P.From = C;
		P.To = {C.R, C.G, C.B, 0.0};
		P.SpeedMin = VMin;
		P.SpeedMax = VMax;
		P.Size = Size;
		return P;
	}
}

Impact ImpactFor(Surface S)
{
	Impact I;
	switch (S)
	{
	case Surface::Sand:
		I.Look = Burst(14, 0.7, {0.62, 0.5, 0.36, 0.85}, 1.5, 3.5, 1.6);
		I.SoundStem = "impact_sand";
		I.SoundTakes = 2;
		I.VolumeDb = -6.0;
		I.bHole = true;
		break;
	case Surface::Concrete:
		I.Look = Burst(12, 0.5, {0.7, 0.68, 0.64, 0.8}, 2.0, 5.0, 1.2);
		I.SoundStem = "impact_concrete";
		I.SoundTakes = 2;
		I.VolumeDb = -4.0;
		I.bHole = true;
		break;
	case Surface::Flesh:
		I.Look = Burst(10, 0.35, {0.45, 0.04, 0.03, 0.9}, 0.8, 2.2, 1.0);
		I.SoundStem = "impact_flesh";
		I.SoundTakes = 2;
		I.VolumeDb = -2.0;
		I.bHole = false;
		break;
	case Surface::Metal:
		// Sparks: few, small, bright, quick, falling.
		I.Look = Burst(8, 0.12, {1.0, 0.82, 0.45, 1.0}, 3.0, 7.0, 0.35);
		I.Look.bAdditive = true;
		I.SoundStem = "impact_metal";
		I.SoundTakes = 5;
		I.VolumeDb = -4.0;
		I.bHole = true;
		break;
	case Surface::None:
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

Puff Dust(double Strength, const Vec3& Carried, const Vec3& Wind)
{
	Puff P;
	// range_fx.gd's dust: 18 cards, 1.5 s, 0.4 m (scaled 0.5..1.1 by the strength), kept low.
	P.Count = 18;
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

std::array<BlastLayer, 4> BlastLayers(const Vec3& Wind)
{
	// [height, count, life, from, to, vmin, vmax, size, gravity, additive, flat] as range_fx.gd's
	// BLAST_LAYERS: a fireball; smoke and dust rising and thinning; dust rolling out along the
	// ground; grit thrown up and falling back.
	struct Row
	{
		double H;
		int Count;
		double Life;
		Colour From, To;
		double VMin, VMax, Size, Rise;
		bool bAdditive;
		double Flat;
	};
	const Row Rows[4] = {
		{0.5, 22, 0.4, {2.0, 1.1, 0.45, 0.95}, {0.6, 0.25, 0.05, 0.0}, 1.5, 5.0, 2.6, 0.0, true, 0.0},
		{0.6, 36, 4.0, {0.42, 0.38, 0.32, 0.5}, {0.55, 0.51, 0.45, 0.0}, 2.0, 6.0, 4.0, 0.5, false, 0.0},
		{0.2, 24, 2.4, {0.62, 0.52, 0.38, 0.55}, {0.66, 0.58, 0.46, 0.0}, 6.0, 10.0, 2.6, 0.0, false, 0.92},
		{0.1, 40, 1.1, {0.18, 0.15, 0.11, 1.0}, {0.18, 0.15, 0.11, 0.0}, 6.0, 14.0, 0.12, -9.8, false, 0.0},
	};
	std::array<BlastLayer, 4> Out;
	for (size_t I = 0; I < 4; ++I)
	{
		const Row& R = Rows[I];
		BlastLayer& L = Out[I];
		L.Height = R.H;
		L.Look.Count = R.Count;
		L.Look.Life = R.Life;
		L.Look.From = R.From;
		L.Look.To = R.To;
		L.Look.SpeedMin = R.VMin;
		L.Look.SpeedMax = R.VMax;
		L.Look.Size = R.Size;
		L.Look.Spread = 180.0;
		L.Look.bAdditive = R.bAdditive;
		L.Look.Flat = R.Flat;
		// Smoke and dust (not the fireball or the falling grit) drift with the wind.
		L.bWindCarried = !R.bAdditive && R.Rise >= 0.0;
		L.Look.Gravity = L.bWindCarried ? Vec3{Wind.X * WindPush, R.Rise, Wind.Z * WindPush} : Vec3{0.0, R.Rise, 0.0};
	}
	return Out;
}

double ScorchAlpha(double Age)
{
	if (Age <= ScorchTime * 0.5)
	{
		return 1.0;
	}
	return Math::Clamp(1.0 - (Age - ScorchTime * 0.5) / (ScorchTime * 0.5), 0.0, 1.0);
}

}  // namespace Wow::Fx
