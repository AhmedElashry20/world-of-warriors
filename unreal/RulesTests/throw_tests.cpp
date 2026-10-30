// Bots and grenades: a fighting bot throws at where its target hid, only in range, never onto its
// own team, not again for a while, along an arc that is clear, and the throw lands where it meant.
#include "../Source/WorldOfWarriors/Rules/WowAi.h"
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "harness.h"

#include <cmath>

using namespace Wow;
using namespace Wow::Ai;

namespace
{
struct OpenSky : IAiWorld
{
	bool Clear(const Vec3&, const Vec3&) const override { return true; }
};
// A wall 3 m tall across the way at Z = -5 (between the bot at 0 and targets beyond -5).
struct LowWall : IAiWorld
{
	bool Clear(const Vec3& A, const Vec3& B) const override
	{
		if ((A.Z + 5.0) * (B.Z + 5.0) > 0.0)
		{
			return true;
		}
		const double T = (A.Z + 5.0) / (A.Z - B.Z);
		return A.Y + (B.Y - A.Y) * T > 3.0;
	}
};
struct Roof : IAiWorld
{
	bool Clear(const Vec3& A, const Vec3& B) const override { return A.Y < 3.0 && B.Y < 3.0; }
};

// A brain in combat that last saw its target `Dist` m ahead (along -Z) and lost it `Hidden` s ago.
Brain Fighting(double Dist, double Hidden)
{
	Brain B(5);
	const OpenSky Sky;
	Contact C;
	C.Id = 4;
	C.Position = {0.0, 0.0, -Dist};
	B.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {C}, {}, Sky);
	const std::vector<Contact> None;
	for (double T = 0.0; T < Hidden; T += 0.1)
	{
		B.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, None, {}, Sky);
	}
	return B;
}

// Seconds of trying until it throws (or -1 within a minute).
double TimeToThrow(Thrower& T, const Brain& B, int Grenades, const std::vector<Vec3>& Friends, const IAiWorld& W, ThrowPlan* Out = nullptr)
{
	for (int I = 0; I < 600; ++I)
	{
		const ThrowPlan P = T.Decide(0.1, B, {0.0, 1.45, 0.0}, Grenades, Friends, W);
		if (P.bThrow)
		{
			if (Out)
			{
				*Out = P;
			}
			return I * 0.1;
		}
	}
	return -1.0;
}
}

TEST(bot_throw_when_target_hides)
{
	const OpenSky Sky;
	const Brain B = Fighting(15.0, 2.0);
	Check(B.Mode == State::Combat && B.UnseenFor() >= Thrower::HiddenFor, "the brain is still fighting a hidden target");
	Thrower T(1);
	ThrowPlan P;
	const double When = TimeToThrow(T, B, 2, {}, Sky, &P);
	Check(When >= 0.0 && When < 30.0, "it throws within a reasonable time");
	Near(P.At.Z, -15.0, "at the last known place", 1e-9);
	Check(std::fabs(P.Yaw) < 1e-9, "facing it (straight ahead)");
	// Thrown along that aim, the grenade lands there (flat ground, no wind).
	const std::vector<Vec3> Arc = GrenadeSim::FlightPoints({0.0, 1.45, 0.0}, P.Yaw, P.Pitch, P.Flight, 20);
	Near(Arc.back().Z, -15.0, "the arc ends on the target", 0.05);
	Near(Arc.back().Y, 0.1, "at its height", 0.05);
	Check(P.Cook > 0.0 && P.Cook <= Thrower::MaxCook, "cooked a little");
	Check(P.Cook + P.Flight <= GrenadeSim::Fuse - Thrower::FuseAtLanding + 1e-9, "never so long it bursts in the air");
	Check(T.Decide(0.1, B, {0.0, 1.45, 0.0}, 2, {}, Sky).bThrow == false && TimeToThrow(T, B, 2, {}, Sky) > Thrower::Cooldown - 1.0,
		"then not again before the cooldown");
}

TEST(bot_throw_holds_back)
{
	const OpenSky Sky;
	Thrower A(3);
	Check(TimeToThrow(A, Fighting(15.0, 2.0), 0, {}, Sky) < 0.0, "no grenades: no throw");
	Thrower Bt(3);
	Check(TimeToThrow(Bt, Fighting(5.0, 2.0), 2, {}, Sky) < 0.0, "too close: it would be in the blast");
	Thrower C(3);
	Check(TimeToThrow(C, Fighting(40.0, 2.0), 2, {}, Sky) < 0.0, "too far");
	Thrower D(3);
	Check(TimeToThrow(D, Fighting(15.0, 2.0), 2, {{1.0, 0.0, -14.0}}, Sky) < 0.0, "a teammate is near the spot: no throw");
	Thrower E(3);
	Check(TimeToThrow(E, Fighting(15.0, 2.0), 2, {{0.0, 0.0, -2.0}}, Sky) >= 0.0, "a teammate beside the thrower is fine");
	// In sight: it shoots instead.
	Brain Seeing(5);
	Contact Cn;
	Cn.Id = 4;
	Cn.Position = {0.0, 0.0, -15.0};
	for (int I = 0; I < 30; ++I)
	{
		Seeing.Think(0.1, {}, {0.0, 1.6, 0.0}, 0.0, 1.0, false, {Cn}, {}, Sky);
	}
	Thrower F(3);
	Check(TimeToThrow(F, Seeing, 2, {}, Sky) < 0.0, "a target in sight is shot, not grenaded");
	Brain Blind = Fighting(15.0, 2.0);
	Blind.Blind(100.0);
	Thrower G(3);
	Check(TimeToThrow(G, Blind, 2, {}, Sky) < 0.0, "a stunned bot throws nothing");
}

TEST(bot_throw_arc_over_cover)
{
	const LowWall Wall;
	const ThrowPlan Low = Thrower::Aim({0.0, 1.45, 0.0}, {0.0, 0.1, -12.0}, OpenSky(), 1.0);
	const ThrowPlan Over = Thrower::Aim({0.0, 1.45, 0.0}, {0.0, 0.1, -12.0}, Wall, 1.0);
	Check(Low.bThrow && Over.bThrow, "both find a throw");
	Check(Over.Pitch > Low.Pitch + 0.3, "a wall in the way: the high lob");
	Check(Over.Flight > Low.Flight, "which flies longer");
	Check(Over.Cook < Low.Cook, "so it is cooked less");
	const ThrowPlan Inside = Thrower::Aim({0.0, 1.45, 0.0}, {0.0, 0.1, -20.0}, Roof(), 1.0);
	Check(Inside.bThrow, "under a 3 m roof the low arc still fits at 20 m");
	const ThrowPlan Boxed = Thrower::Aim({0.0, 1.45, 0.0}, {0.0, 0.1, -12.0}, Roof(), 1.0);
	Check(Boxed.bThrow && Boxed.Pitch < 0.5, "and the lob is never chosen into the roof");
	const ThrowPlan Easy = Thrower::Aim({0.0, 1.45, 0.0}, {0.0, 0.1, -12.0}, OpenSky(), 0.4);
	Near(Easy.Cook, Low.Cook * 0.4, "an easier bot cooks less", 1e-9);
	Check(!Thrower::Aim({0.0, 1.45, 0.0}, {0.0, 0.1, -60.0}, OpenSky(), 1.0).bThrow, "out of reach: none");
}
