// World of Warriors: the first-person view's presentation (see WowView.h). Standard C++ only.
#include "WowView.h"

#include <algorithm>
#include <cmath>

namespace Wow::View
{

void Kick::Shot(const WeaponData& Data, double Ads, uint64_t Seed)
{
	const double K = Math::Lerp(1.0, Data.RecoilAdsFactor, Math::Clamp(Ads, 0.0, 1.0));
	Math::Random Rng(Seed);
	const double Side = Rng.Range(-1.0, 1.0);
	Vel.X += Data.RecoilUp * K * KickSpeed;
	Vel.Y += Data.RecoilSide * K * KickSpeed * 0.5 * Side;
	Vel.Z += Data.RecoilSide * K * RollSpeed * (Side < 0.0 ? -1.0 : 1.0);
}

void Kick::Step(double Dt)
{
	if (!(Dt > 0.0))
	{
		return;
	}
	// A frame of over a second (a stall) leaves nothing to show.
	if (Dt > 1.0)
	{
		Reset();
		return;
	}
	const double W = Stiffness;
	while (Dt > 0.0)
	{
		const double H = std::min(Dt, MaxStep);
		Dt -= H;
		// Semi-implicit Euler of x'' = -w^2 x - 2 w x' (critical damping: no wobble).
		Vel = Vel + (Pos * (-W * W) - Vel * (2.0 * W)) * H;
		Pos = Pos + Vel * H;
	}
	Pos = {Math::Clamp(Pos.X, -MaxAngle, MaxAngle), Math::Clamp(Pos.Y, -MaxAngle, MaxAngle), Math::Clamp(Pos.Z, -MaxAngle, MaxAngle)};
}

double Fov(double BaseFov, const WeaponData& Data, double Ads)
{
	return BaseFov * Math::Lerp(1.0, Data.AdsFovFactor, Math::Clamp(Ads, 0.0, 1.0));
}

void Hands::Reset()
{
	*this = Hands();
}

HandsOut Hands::Step(const HandsIn& In, const Balance& B)
{
	HandsOut Out;
	if (!(In.Dt > 0.0) || !std::isfinite(In.Dt))
	{
		return Out;
	}
	if (In.Dt > 1.0)
	{
		Reset();
		return Out;
	}
	const auto Finite = [](double V) { return std::isfinite(V) ? V : 0.0; };
	const double Ads = Math::Clamp(Finite(In.Ads), 0.0, 1.0);
	const double Speed = std::max(0.0, Finite(In.Speed));
	const double Dt = In.Dt;

	// The sway: the hands are pushed against the turn (its speed) and spring back.
	const double SwayMax = std::max(0.0, B.ViewSwayMax) * Math::Lerp(1.0, 0.3, Ads);
	const double PerDegSec = std::max(0.0, B.ViewSwayPerDegSec) * Math::Lerp(1.0, 0.3, Ads);
	const Vec3 Target{Math::Clamp(-Finite(In.LookPitch) / Dt * PerDegSec, -SwayMax, SwayMax),
		Math::Clamp(-Finite(In.LookYaw) / Dt * PerDegSec, -SwayMax, SwayMax), 0.0};
	double Left = Dt;
	while (Left > 0.0)
	{
		const double H = std::min(Left, MaxStep);
		Left -= H;
		SwayVel = SwayVel + ((Target - SwayPos) * (Stiffness * Stiffness) - SwayVel * (2.0 * Stiffness)) * H;
		SwayPos = SwayPos + SwayVel * H;
	}
	SwayPos = {Math::Clamp(SwayPos.X, -SwayMax, SwayMax), Math::Clamp(SwayPos.Y, -SwayMax, SwayMax), 0.0};

	// The steps: their pace from the speed and the stride, their size eased (none in the air).
	const double Stride = std::max(0.3, B.ViewStrideM);
	const double Walking = In.bGrounded ? std::min(1.5, Speed / 4.0) : 0.0;
	BobAmount = Math::MoveToward(BobAmount, Walking, 4.0 * Dt);
	if (In.bGrounded)
	{
		StepPhase = std::fmod(StepPhase + Math::Tau * Speed / Stride * Dt, Math::Tau);
	}
	const double Bob = std::max(0.0, B.ViewBobM) * BobAmount * (In.bCrouched ? 0.6 : 1.0) * Math::Lerp(1.0, 0.15, Ads);
	Out.Offset = {Bob * std::sin(StepPhase), -Bob * 0.5 * (1.0 - std::cos(2.0 * StepPhase)), 0.0};

	// The sprint: the weapon down and turned in, eased.
	SprintAmount = Math::MoveToward(SprintAmount, In.bSprinting && Ads < 0.05 ? 1.0 : 0.0, 5.0 * Dt);
	const double Tilt = std::max(0.0, B.ViewSprintTilt) * SprintAmount;

	// The camera's roll: a little with each step and leaning into a sidestep.
	const double StepRoll = std::max(0.0, B.ViewStepRoll) * BobAmount * std::sin(StepPhase) * Math::Lerp(1.0, 0.2, Ads);
	// Into the sidestep: stepping right, the right side down (positive, as LeanRoll).
	const double StrafeTarget = std::max(0.0, B.ViewStrafeRoll) * Math::Clamp(Finite(In.Strafe), -1.0, 1.0) * std::min(1.0, Speed / 4.0)
		* (In.bGrounded ? 1.0 : 0.0);
	RollNow = Math::Lerp(RollNow, StrafeTarget, std::min(1.0, 6.0 * Dt));
	Out.CameraRoll = StepRoll + RollNow;

	// The breath: faster and wider the more winded (stamina spent) and tired (fatigue).
	const double Winded = Math::Clamp(1.0 - Finite(In.StaminaShare), 0.0, 1.0);
	const double Tired = Math::Clamp(Finite(In.Fatigue) / 100.0, 0.0, 1.0);
	const double Need = std::max(Winded, 0.6 * Tired);
	const double Hz = Math::Lerp(std::max(0.05, B.ViewBreathRestHz), std::max(0.05, B.ViewBreathTiredHz), Need);
	BreathPhase = std::fmod(BreathPhase + Math::Tau * Hz * Dt, Math::Tau * 2.0);
	const double Breath = Math::Lerp(std::max(0.0, B.ViewBreathDeg), std::max(0.0, B.ViewBreathTiredDeg), Need);
	// A figure of eight: up and down with each breath, side to side once in two.
	const double BPitch = Breath * std::sin(BreathPhase);
	const double BYaw = Breath * 0.5 * std::sin(0.5 * BreathPhase);
	// Held breath, aimed: steadier for a while, then a gasp, wider, and the key let go before the next.
	const double Most = std::max(0.1, B.ViewBreathHoldSeconds);
	if (BreathLeft < 0.0)
		BreathLeft = Most;
	if (!In.bHoldBreath)
		bLetGo = false;
	const bool bHolding = In.bHoldBreath && Ads > 0.9 && Gasp <= 0.0 && BreathLeft > 0.0 && !bLetGo;
	if (bHolding)
	{
		BreathLeft = std::max(0.0, BreathLeft - Dt);
		if (BreathLeft <= 0.0)
		{
			Gasp = std::max(0.0, B.ViewBreathGaspSeconds);
			bLetGo = true;
		}
	}
	else
		BreathLeft = std::min(Most, BreathLeft + Dt * std::max(0.0, B.ViewBreathRefill));
	Gasp = std::max(0.0, Gasp - Dt);
	const double Want = bHolding ? Math::Clamp(B.ViewBreathHeldShare, 0.0, 1.0) : (Gasp > 0.0 ? std::max(1.0, B.ViewBreathGaspScale) : 1.0);
	BreathSize = Math::MoveToward(BreathSize, Want, 3.0 * Dt);
	Out.BreathState = Gasp > 0.0 ? 2 : (bHolding ? 1 : 0);
	Out.BreathPitch = BPitch * Ads * BreathSize;
	Out.BreathYaw = BYaw * Ads * BreathSize;

	// The hands: the sway, the steps' nod, the hip's breath (aimed, the look carries it), the sprint.
	Out.Angles = {SwayPos.X - Bob * 40.0 * std::sin(2.0 * StepPhase) * 0.25 + BPitch * (1.0 - Ads) * 2.0 - Tilt * 0.4,
		SwayPos.Y + Tilt, -SwayPos.Y * 0.5 + Tilt * 0.3};
	Out.Offset = Out.Offset + Vec3{Tilt * 0.002, -Tilt * 0.003, 0.0};
	return Out;
}

}  // namespace Wow::View

namespace Wow::NightVision
{

bool Owns(const Character& C)
{
	const auto It = C.Supplies.find(Item);
	return It != C.Supplies.end() && It->second > 0;
}

Look For(double Light, const Balance& B)
{
	Look L;
	const double Lit = std::isfinite(Light) ? Math::Clamp(Light, 0.0, 1.0) : 1.0;
	const double Most = std::max(1.0, B.NvgGainMax);
	const double Gain = Math::Clamp(std::max(0.0, B.NvgTargetLight) / std::max(Lit, 1e-3), 1.0, Most);
	L.ExposureStops = std::log2(Gain);
	L.Grain = Most > 1.0 ? Math::Clamp(B.NvgGrainMax, 0.0, 1.0) * std::log(Gain) / std::log(Most) : 0.0;
	const double Above = Math::Clamp(B.NvgWashAbove, 0.0, 0.99);
	L.Wash = Math::Clamp((Lit - Above) / (1.0 - Above), 0.0, 1.0);
	return L;
}

}  // namespace Wow::NightVision
