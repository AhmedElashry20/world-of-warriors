// World of Warriors: which sound plays when (see WowSound.h). Standard C++ only.
#include "WowSound.h"

#include <algorithm>
#include <cmath>
#include <cstdio>

namespace Wow::Sound
{
namespace
{
	int Wrapped(int Take, int Count)
	{
		const int M = Take % Count;
		return M < 0 ? M + Count : M;
	}

	std::string Numbered(const char* Stem, int Take, int Count)
	{
		char Buf[48];
		std::snprintf(Buf, sizeof(Buf), "%s_%03d", Stem, Wrapped(Take, Count));
		return Buf;
	}
}

Ground GroundFor(const std::string& Surface, bool bIndoor)
{
	if (bIndoor)
	{
		return Ground::Indoor;
	}
	return Surface == "road" || Surface == "rock" || Surface == "gravel" || Surface == "metal" || Surface == "concrete" ? Ground::Hard
																														: Ground::Soft;
}

double StrideLength(double Speed)
{
	return 0.7 + 0.08 * std::max(Speed, 0.0);
}

double StepVolumeDb(int Stance, bool bSprinting, bool bOwn)
{
	const double Db = Stance == 2 ? -14.0 : (Stance == 1 ? -8.0 : (bSprinting ? 2.0 : -3.0));
	return bOwn ? Db - 18.0 : Db;
}

Step Strider::Update(const Vec3& Feet, const Vec3& Velocity, bool bGrounded, bool bAlive, int Stance, bool bSprinting, Ground Under,
	bool bOwn)
{
	Step Out;
	if (!bStarted)
	{
		bStarted = true;
		Last = Feet;
		return Out;
	}
	const double Moved = std::hypot(Feet.X - Last.X, Feet.Z - Last.Z);
	Last = Feet;
	if (bAlive && !bGrounded)
	{
		Fall = std::max(Fall, -Velocity.Y);
		return Out;
	}
	// Back on the ground after a jump, a drop or a dive: a thump (and a cloud in the sand).
	if (bAlive && Fall > LandingFall && Moved <= TeleportStep)
	{
		Out.bStep = true;
		Out.bLanding = true;
		Out.VolumeDb = bOwn ? -6.0 : 0.0;
		Out.Dust = Under == Ground::Soft ? Math::Clamp(Fall / 6.0, 0.8, 1.6) : 0.0;
		Fall = 0.0;
		Walked = 0.0;
		return Out;
	}
	Fall = 0.0;
	if (!bAlive || Moved > TeleportStep)
	{
		return Out;
	}
	Walked += Moved;
	const double Speed = std::hypot(Velocity.X, Velocity.Z);
	const double Stride = StrideLength(Speed);
	if (Walked < Stride)
	{
		return Out;
	}
	Walked -= Stride;
	Out.bStep = true;
	Out.VolumeDb = StepVolumeDb(Stance, bSprinting, bOwn);
	if (Under == Ground::Soft && Speed > RunDustSpeed && Stance == 0)
	{
		Out.Dust = bSprinting ? 0.75 : 0.5;
	}
	return Out;
}

std::string StepKey(Ground Under, int Take)
{
	switch (Under)
	{
	case Ground::Indoor: return Numbered("footstep_tile", Take, TileTakes);
	case Ground::Hard: return Numbered("footstep_boots", Take, BootTakes);
	case Ground::Soft: break;
	}
	return Numbered("footstep_gravel", Take, GravelTakes);
}

std::string GunshotKey(const std::string& Kind, double Distance, bool bOwn)
{
	return Kind + (!bOwn && Distance > FarShot ? "_far" : "_close");
}

std::string CrackKey(int Take)
{
	return "crack_" + std::to_string(Wrapped(Take, CrackTakes) + 1);
}

std::vector<Cue> Handling(const LoadoutStepResult& Step, const WeaponSim& Held)
{
	std::vector<Cue> Out;
	if (Step.bReloadStarted)
	{
		const double Total = Held.ReloadLeft;
		// (At the moments the hands do it: Wow::Arms::Motion::Reload.)
		const bool bEmpty = Held.Ammo == 0;
		if (!Held.Data.bReloadPerRound)
		{
			Out.push_back({"mag_out", Total * (bEmpty ? 0.14 : 0.20), -4.0});
			Out.push_back({"mag_in", Total * (bEmpty ? 0.57 : 0.72), -3.0});
			if (bEmpty)
			{
				Out.push_back({"bolt", Total * 0.80, -3.0});
			}
		}
	}
	if (Step.bDry)
	{
		Out.push_back({"dry_fire", 0.0, -6.0});
	}
	if (Step.bSwitched)
	{
		Out.push_back({"weapon_draw", 0.0, -8.0});
	}
	if (Step.bPin)
	{
		Out.push_back({"pin_pull", 0.0, -6.0});
	}
	if (Step.bRoundIn)
	{
		Out.push_back({"shell_in", 0.0, -6.0});
	}
	if (Held.Data.bReloadPerRound)
	{
		for (int I = 0; I < Step.Fired; ++I)
		{
			Out.push_back({"pump", 0.28, -5.0});
		}
	}
	return Out;
}

Cue HitCue(bool bHead, bool bKilled)
{
	if (bKilled)
	{
		return {"kill", 0.0, -3.0};
	}
	return {bHead ? "hit_head" : "hit_body", 0.0, -6.0};
}

bool NearMiss(const Vec3& From, const Vec3& To, const Vec3& Ear, Vec3& Where)
{
	const Vec3 Seg = To - From;
	const double L2 = Seg.Dot(Seg);
	const double T = Math::Clamp((Ear - From).Dot(Seg) / std::max(L2, 0.001), 0.0, 1.0);
	Where = From + Seg * T;
	return T > 0.05 && T < 0.999 && (Where - Ear).Length() < CrackWithin;
}

double EnclosureOf(bool bRoof, int WallsHit)
{
	if (!bRoof)
	{
		return 0.0;
	}
	return WallsHit >= WallsRound ? 1.0 : 0.35;
}

double WindDb(double Enclosure, double Strength, double Dust)
{
	const double E = std::isfinite(Enclosure) ? std::min(std::max(Enclosure, 0.0), 1.0) : 0.0;
	const double S = std::isfinite(Strength) ? std::min(std::max(Strength, 0.0), 1.0) : 0.0;
	const double D = std::isfinite(Dust) ? std::min(std::max(Dust, 0.0), 1.0) : 0.0;
	return (-8.0 + (-20.0 + 8.0) * E) + (-6.0 + 8.0 * S) + 4.0 * D;
}

bool Muffled(double HitToSource, double HitY, double EarY, double AtY)
{
	if (HitToSource > GroundMargin)
	{
		return true;
	}
	return EarY < AtY - 0.5 && HitY <= AtY + 0.05;
}

}  // namespace Wow::Sound
