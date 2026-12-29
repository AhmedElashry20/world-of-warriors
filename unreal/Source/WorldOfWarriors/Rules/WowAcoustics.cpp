#include "WowAcoustics.h"

#include <algorithm>
#include <cmath>

namespace Wow::Acoustics
{

namespace
{

const char* const Names[PlaceKinds] = {"open", "square", "street", "lane", "covered", "room"};

double Clamp01(double V)
{
	return std::isfinite(V) ? std::min(std::max(V, 0.0), 1.0) : 0.0;
}

} // namespace

const char* PlaceName(Place P)
{
	const int I = static_cast<int>(P);
	return Names[I >= 0 && I < PlaceKinds ? I : 0];
}

Place PlaceOf(const Look& L)
{
	int Near = 0, Seen = 0;
	for (const double D : L.Side)
	{
		Near += D >= 0.0 && D <= RoomWall ? 1 : 0;
		Seen += D >= 0.0 ? 1 : 0;
	}
	if (L.Up >= 0.0)
	{
		// (A room: a wall all round but for a door; a roofed lane is open at both its ends.)
		return Near >= Rays - 1 ? Place::Room : Place::Covered;
	}
	// The narrowest way across: two opposite rays that both meet a wall.
	double Wide = 1e9;
	for (int I = 0; I < Rays / 2; ++I)
	{
		const double A = L.Side[I], B = L.Side[I + Rays / 2];
		if (A >= 0.0 && B >= 0.0)
		{
			Wide = std::min(Wide, A + B);
		}
	}
	if (Wide < LaneWide)
	{
		return Place::Lane;
	}
	if (Wide < StreetWide)
	{
		return Place::Street;
	}
	return Seen >= SquareWalls ? Place::Square : Place::Open;
}

double EnclosureOf(Place P)
{
	switch (P)
	{
	case Place::Street:
		return 0.08;
	case Place::Lane:
		return 0.2;
	case Place::Covered:
		return 0.35;
	case Place::Room:
		return 1.0;
	default:
		return 0.0;
	}
}

Weight WeightOf(const std::string& SoundKind)
{
	for (const char* Light : {"pistol", "smg", "mp", "revolver"})
	{
		if (SoundKind.compare(0, std::string(Light).size(), Light) == 0)
		{
			return Weight::Light;
		}
	}
	return SoundKind.compare(0, 9, "explosion") == 0 ? Weight::Boom : Weight::Heavy;
}

std::string TailKey(Place P, Weight W, int Take)
{
	const std::string Key = std::string("tail_") + PlaceName(P);
	switch (W)
	{
	case Weight::Boom:
		return Key + "_boom";
	case Weight::Light:
		return Key + "_light_" + std::to_string((Take & 1) + 1);
	default:
		return Key + "_heavy_" + std::to_string((Take & 1) + 1);
	}
}

double TailDb(Place P, Weight W, double Distance, bool bOwn, bool bSuppressed)
{
	// Beside one's own ear the shot is far louder than what comes back, but in a room it all comes back.
	static const double Own[PlaceKinds] = {-13.0, -9.0, -8.0, -7.0, -5.0, -3.0};
	double Db = Own[static_cast<int>(P)] + (W == Weight::Light ? -3.0 : (W == Weight::Boom ? 5.0 : 0.0));
	if (!bOwn)
	{
		const double D = std::max(std::isfinite(Distance) ? Distance : 0.0, 1.0);
		// (The shot falls 6 dB with each doubling; the place, lit by it from all sides, some 4.)
		Db += -3.0 - 13.5 * std::log10(std::max(D / 12.0, 1.0));
	}
	return Db + (bSuppressed ? -17.0 : 0.0);
}

std::vector<Echo> Echoes(const Vec3& Ear, const Vec3& Source, const Look& L, int Most)
{
	std::vector<Echo> Out;
	const double Straight = (Source - Ear).Length();
	for (int I = 0; I < Rays; ++I)
	{
		const double D = L.Side[I];
		if (D < 6.0)
		{
			continue;  // (nothing there, or so near that its answer is one with the shot)
		}
		const double Turn = 6.28318530717958648 * I / Rays;
		const Vec3 Wall = Ear + Vec3{std::cos(Turn), 0.0, std::sin(Turn)} * D;
		const double Way = D + (Source - Wall).Length();
		Echo E;
		E.At = Wall;
		E.Delay = (Way - Straight) / 343.0;
		// (Beside the ear a shot is as one a few metres off.)
		E.Db = -20.0 * std::log10(Way / std::max(Straight, 5.0)) - EchoWall;
		if (E.Delay >= EchoAfter && E.Db > -32.0)
		{
			Out.push_back(E);
		}
	}
	std::sort(Out.begin(), Out.end(), [](const Echo& A, const Echo& B) { return A.Db > B.Db; });
	std::vector<Echo> Kept;
	for (const Echo& E : Out)
	{
		const bool bOwnMoment = std::none_of(Kept.begin(), Kept.end(), [&E](const Echo& K) { return std::fabs(K.Delay - E.Delay) < 0.06; });
		if (bOwnMoment && static_cast<int>(Kept.size()) < Most)
		{
			Kept.push_back(E);
		}
	}
	return Kept;
}

Ring RingOf(Place P)
{
	switch (P)
	{
	case Place::Square:
		return {1.3, 0.05, 0.6};
	case Place::Street:
		return {0.95, 0.11, 0.65};
	case Place::Lane:
		return {0.6, 0.20, 0.8};
	case Place::Covered:
		return {1.1, 0.28, 0.7};
	case Place::Room:
		return {0.45, 0.30, 0.6};
	default:
		return {0.4, 0.0, 0.5};
	}
}

double ShotReach(const std::string& SoundKind)
{
	static const struct { const char* Kind; double Reach; } Each[] = {{"sniper", 1150.0}, {"battle", 1000.0}, {"lmg", 1000.0},
		{"dmr", 1000.0}, {"shotgun", 650.0}, {"smg", 600.0}, {"mp", 600.0}, {"pistol", 550.0}, {"pistol45", 550.0}, {"revolver", 650.0}};
	for (const auto& E : Each)
	{
		if (SoundKind == E.Kind)
		{
			return E.Reach;
		}
	}
	return 850.0;
}

double ShotDb(const std::string& SoundKind, double Distance, bool bSuppressed)
{
	const double D = std::isfinite(Distance) ? std::max(Distance, 0.0) : 1e9;
	const double Fall = -20.0 * std::log10(std::max(D, ShotUnit) / ShotUnit);
	if (bSuppressed)
	{
		return D > SuppressedReach ? -80.0 : Math::Lerp(-6.0, -14.0, D / SuppressedReach) + Fall;
	}
	return D > ShotReach(SoundKind) ? -80.0 : (D > 45.0 ? 4.0 : 2.0) + Fall;
}

double BlastDb(double Distance)
{
	const double D = std::isfinite(Distance) ? std::max(Distance, 0.0) : 1e9;
	return D > 1200.0 ? -80.0 : 6.0 - 20.0 * std::log10(std::max(D, ShotUnit) / ShotUnit);
}

double AirTop(double Distance)
{
	const double D = std::isfinite(Distance) ? std::max(Distance, 0.0) : 1e9;
	return std::max(20000.0 * std::exp(-std::max(D - 40.0, 0.0) / 190.0), 1300.0);
}

std::string BodyKey(const std::string& SoundKind)
{
	if (SoundKind == "pistol" || SoundKind == "smg" || SoundKind == "revolver")
	{
		return "shot_body_light";
	}
	return SoundKind == "shotgun" || SoundKind == "sniper" || SoundKind == "battle" ? "shot_body_heavy" : "shot_body";
}

std::string SuppressedKey(const std::string& SoundKind)
{
	return SoundKind + "_sup";
}

bool Passing(const Vec3& From, const Vec3& To, const Vec3& Ear, double Within, Vec3& Where)
{
	const Vec3 Way = To - From;
	const double T = Math::Clamp((Ear - From).Dot(Way) / std::max(Way.Dot(Way), 0.001), 0.0, 1.0);
	Where = From + Way * T;
	return T > 0.05 && T < 0.999 && (Where - Ear).Length() < Within;
}

std::string WhizzKey(int Take)
{
	return "whizz_" + std::to_string((Take % WhizzTakes + WhizzTakes) % WhizzTakes + 1);
}

double Frightens(bool bSuppressed)
{
	return bSuppressed ? 25.0 : 160.0;
}

void Duck::Push(double Db, double Hold, double Back)
{
	if (!(Db < 0.0))
	{
		return;
	}
	// The deeper of the two; the same again holds it on.
	if (Db <= Now + 0.01 || Age > Held + Over)
	{
		Deep = Db;
		Held = std::max(Hold, 0.0);
		Over = std::max(Back, 0.01);
		Age = 0.0;
	}
}

double Duck::Step(double Dt)
{
	Age += std::max(Dt, 0.0);
	const double Want = Age <= Held ? Deep : Deep * (1.0 - Clamp01((Age - Held) / Over));
	// Down in some thirty milliseconds (not a step), back as it is told.
	Now = Want < Now ? std::max(Want, Now - 400.0 * std::max(Dt, 0.0)) : Want;
	return Now;
}

double DuckOfShot(double Distance, bool bOwn, bool bSuppressed)
{
	const double Own = bSuppressed ? -3.0 : -9.0;
	if (bOwn)
	{
		return Own;
	}
	const double D = std::isfinite(Distance) ? std::max(Distance, 0.0) : 1e9;
	return Own * 0.8 * Clamp01(1.0 - (D - 10.0) / 110.0);
}

double RingAfterBlast(double Distance)
{
	return Distance < BlastRing && Distance >= 0.0 ? Math::Lerp(-1.0, -20.0, Distance / BlastRing) : -80.0;
}

double RingAfterFlash(double Distance)
{
	return Distance < BlastRing && Distance >= 0.0 ? Math::Lerp(-2.0, -14.0, Distance / BlastRing) : -80.0;
}

} // namespace Wow::Acoustics
