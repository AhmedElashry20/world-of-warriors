#include "WowHudMath.h"

#include <algorithm>
#include <cmath>

namespace Wow::Hud
{

double SpreadToScreen(double SpreadDegrees, double HalfWidth, double FovDegrees)
{
	const double Fov = Math::Clamp(FovDegrees, 1.0, 170.0);
	const double Cone = Math::Clamp(SpreadDegrees, 0.0, 45.0);
	return HalfWidth * std::tan(Math::Radians(Cone)) / std::tan(Math::Radians(Fov) * 0.5);
}

double CrosshairSeen(double Ads)
{
	return Math::Clamp(1.0 - Ads / 0.55, 0.0, 1.0);
}

namespace
{
	constexpr double Snap = 0.055;
	constexpr double Bigger = 1.65;

	double HoldFor(Hit Kind)
	{
		switch (Kind)
		{
		case Hit::Kill: return 0.26;
		case Hit::Head: return 0.2;
		default: return 0.15;
		}
	}
}

double HitLife(Hit Kind)
{
	switch (Kind)
	{
	case Hit::Kill: return 0.6;
	case Hit::Head: return 0.38;
	default: return 0.3;
	}
}

double HitSize(Hit Kind, double Age)
{
	if (Age < Snap)
	{
		return Math::Lerp(Bigger, 0.92, std::pow(Math::Clamp(Age / Snap, 0.0, 1.0), 0.6));
	}
	const double Home = Math::Lerp(0.92, 1.0, Math::Clamp((Age - Snap) / 0.05, 0.0, 1.0));
	return Home + (Kind == Hit::Kill ? std::max(Age - HoldFor(Hit::Kill), 0.0) * 1.1 : 0.0);
}

double HitAlpha(Hit Kind, double Age)
{
	const double Hold = HoldFor(Kind);
	return Age < 0.0 ? 0.0 : Math::Clamp(1.0 - (Age - Hold) / (HitLife(Kind) - Hold), 0.0, 1.0);
}

double SideOf(const Vec3& Me, double Yaw, const Vec3& From)
{
	const Vec3 To = From - Me;
	if (std::hypot(To.X, To.Z) < 1e-6)
	{
		return 0.0;
	}
	// Clockwise from north (-Z), as the compass counts; the yaw turns the other way.
	const double Bearing = std::atan2(To.X, -To.Z);
	return Math::Wrap(Bearing + Yaw, -Math::Pi, Math::Pi) * 180.0 / Math::Pi;
}

double HurtAlpha(double Age)
{
	return Age < 0.0 ? 0.0 : Math::Clamp((HurtShown - Age) / (HurtShown * 0.6), 0.0, 1.0);
}

Vec2 OnMap(const Vec2& World, const Vec2& Me, double Heading, double Range, bool bNorth)
{
	const Vec2 D = (World - Me) * (1.0 / std::max(Range, 0.001));
	if (bNorth)
	{
		return D;
	}
	// The heading turned up: what is ahead is drawn above the middle.
	const double A = -Math::Radians(Heading);
	const double C = std::cos(A);
	const double S = std::sin(A);
	return {D.X * C - D.Y * S, D.X * S + D.Y * C};
}

bool HoldAtEdge(Vec2& At, double Inset)
{
	const double Edge = Math::Clamp(1.0 - Inset, 0.0, 1.0);
	const double Far = std::max(std::fabs(At.X), std::fabs(At.Y));
	if (Far <= Edge)
	{
		return false;
	}
	At = At * (Edge / Far);
	return true;
}

Ammo AmmoState(int InMagazine, int Magazine, int Reserve)
{
	if (InMagazine <= 0)
	{
		return Reserve > 0 ? Ammo::Empty : Ammo::None;
	}
	return InMagazine * 4 <= std::max(Magazine, 1) ? Ammo::Low : Ammo::Fine;
}

Level HealthLevel(double Share)
{
	return Share < 0.25 ? Level::Low : (Share < 0.5 ? Level::Half : Level::Good);
}

void Trail::Step(double Now, double Dt)
{
	constexpr double Waits = 0.45;
	constexpr double Runs = 40.0;
	if (Now >= Shown)
	{
		Shown = Now;
		Wait = Waits;
		return;
	}
	Wait -= Dt;
	if (Wait <= 0.0)
	{
		Shown = std::max(Now, Shown - Runs * Dt);
	}
}

bool Above(const Row& A, const Row& B)
{
	if (A.Score != B.Score)
	{
		return A.Score > B.Score;
	}
	if (A.Kills != B.Kills)
	{
		return A.Kills > B.Kills;
	}
	if (A.Deaths != B.Deaths)
	{
		return A.Deaths < B.Deaths;
	}
	return A.Id > B.Id;  // (players' ids are above the bots')
}

double GrenadeDanger(double Distance)
{
	return Math::Clamp(1.0 - Distance / GrenadeNear, 0.0, 1.0);
}

}  // namespace Wow::Hud
