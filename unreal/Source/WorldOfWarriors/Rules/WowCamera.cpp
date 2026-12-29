// World of Warriors: the camera's life (see WowCamera.h). Standard C++ only.
#include "WowCamera.h"

#include <algorithm>
#include <cmath>

namespace Wow::View
{

namespace
{
constexpr double SpringStep = 1.0 / 240.0;

double Ease(double A, double B, double X)
{
	const double T = Math::Clamp((X - A) / (B - A), 0.0, 1.0);
	return T * T * (3.0 - 2.0 * T);
}

// A smooth wander between -1 and 1 (no jumps from frame to frame, whatever the frame's length).
double Wander(double T, double Seed)
{
	return 0.5 * std::sin(T * 1.0 + Seed) + 0.3 * std::sin(T * 2.3 + Seed * 1.7) + 0.2 * std::sin(T * 4.1 + Seed * 2.9);
}
}  // namespace

double StrideOf(double Speed)
{
	// Walking 1.6 m/s two steps are about 1.45 m; running 3.8, 2.6 m; sprinting 5.6, 3.5 m.
	return Math::Clamp(0.65 + 0.51 * std::max(0.0, Speed), 0.8, 3.8);
}

double BobOf(double Speed, double RunSpeed)
{
	const double Walk = Math::Clamp(Speed / 1.4, 0.0, 1.0);
	const double Run = Math::Clamp((Speed - 1.8) / std::max(0.1, RunSpeed - 1.8), 0.0, 1.0);
	const double Fast = Math::Clamp((Speed - RunSpeed) / 1.5, 0.0, 1.0);
	return Walk * Math::Lerp(Math::Lerp(0.022, 0.012, Run), 0.008, Fast);
}

void Head::Hurt(double Damage, double Right, double Back)
{
	const double Hard = Math::Clamp(Damage / 25.0, 0.4, 1.6);
	// From the front (going back) the head is thrown up, from behind down; from a side it turns
	// and tips away with the blow.
	PunchVel = PunchVel + Vec3{(0.35 + 0.65 * Back) * 190.0 * Hard, -Right * 150.0 * Hard, Right * 170.0 * Hard};
}

void Head::Shake(double Amount)
{
	if (std::isfinite(Amount) && Amount > 0.0)
	{
		Shock = std::min(1.0, Shock + Amount);
	}
}

double Head::BlastShake(double Distance)
{
	// Felt to about 40 m; full within five.
	return 0.95 * (1.0 - Ease(5.0, 40.0, Distance));
}

double Head::PassShake(double Distance)
{
	return 0.16 * (1.0 - Ease(0.3, 2.2, Distance));
}

HeadOut Head::Step(const HeadIn& In)
{
	HeadOut Out;
	if (!(In.Dt > 0.0) || !std::isfinite(In.Dt))
	{
		return Out;
	}
	if (In.Dt > 1.0)
	{
		Reset();
		return Out;
	}
	const double Dt = In.Dt;
	const double Ads = Math::Clamp(In.Ads, 0.0, 1.0);
	const double Steady = 1.0 - 0.85 * Ads;
	const bool bUp = In.Over == Movement::Traverse::None && In.bGrounded && !In.bSliding;

	// The steps: down once a foot, aside once a pair, the pace from the stride.
	if (bUp)
	{
		Phase = std::fmod(Phase + Math::Tau * std::max(0.0, In.Speed) / StrideOf(In.Speed) * Dt, Math::Tau);
	}
	// Lying, it drags itself: the head swings from elbow to elbow more than it goes down.
	const double Crawl = Math::Clamp(In.Body.Lying, 0.0, 1.0);
	const double Low = Math::Clamp(In.Body.Low, 0.0, 1.0);
	const double WantBob = bUp ? BobOf(In.Speed, In.RunSpeed) * Math::Lerp(1.0, 0.8, Low) : 0.0;
	Bob = Math::Lerp(Bob, WantBob, 1.0 - std::exp(-9.0 * Dt));
	const double Shown = Math::Clamp(In.Shake, 0.0, 1.0);
	const double Amp = Bob * Steady * Math::Lerp(0.3, 1.0, Shown);
	Out.Offset.X = std::cos(Phase) * Amp * Math::Lerp(0.5, 1.6, Crawl);
	Out.Offset.Y = std::sin(2.0 * Phase) * Amp * Math::Lerp(1.0, 0.5, Crawl);
	Out.Pitch += std::sin(2.0 * Phase) * Amp * 11.0;
	Out.Roll += std::cos(Phase) * Amp * Math::Lerp(9.0, 40.0, Crawl);

	// A hurt leg: the head drops on that side's step.
	if (In.bLimping && bUp && In.Speed > 0.3 && Crawl < 0.5)
	{
		const double On = std::max(0.0, std::cos(Phase)) * Math::Clamp(In.Speed / std::max(0.1, In.RunSpeed), 0.0, 1.2) * Math::Lerp(1.0, 0.4, Ads);
		Out.Offset.Y -= 0.05 * On;
		Out.Roll += 2.0 * On;
	}

	// A landing: the knees give, the harder the deeper, and it springs back.
	if (!In.bGrounded && In.Over == Movement::Traverse::None)
	{
		Fell = std::max(0.0, In.Down);
	}
	else if (!bWasGrounded && Fell > 1.6)
	{
		LandVel -= std::min(2.6, Fell * 0.26);
	}
	if (In.bGrounded)
	{
		Fell = 0.0;
	}
	bWasGrounded = In.bGrounded;
	double Left = std::min(Dt, 0.25);
	while (Left > 0.0)
	{
		const double H = std::min(Left, SpringStep);
		Left -= H;
		LandVel += (-Land * 150.0 - LandVel * 19.0) * H;
		Land += LandVel * H;
		PunchVel = PunchVel + (Punch * -230.0 - PunchVel * 22.0) * H;
		Punch = Punch + PunchVel * H;
	}
	Land = Math::Clamp(Land, -0.35, 0.08);
	Out.Offset.Y += Land;
	Out.Pitch += Land * 22.0;
	Punch = {Math::Clamp(Punch.X, -9.0, 9.0), Math::Clamp(Punch.Y, -9.0, 9.0), Math::Clamp(Punch.Z, -9.0, 9.0)};
	Out.Pitch += Punch.X;
	Out.Yaw += Punch.Y;
	Out.Roll += Punch.Z;

	// The shocks: a quick trembling that dies away (its size by the square: small ones stay small).
	if (Shock > 0.0)
	{
		ShockTime += Dt * 24.0;
		const double Size = Shock * Shock * Math::Lerp(1.0, 0.45, Ads) * Shown;
		Out.Pitch += 2.6 * Size * Wander(ShockTime, 0.4);
		Out.Yaw += 2.0 * Size * Wander(ShockTime, 2.1);
		Out.Roll += 3.4 * Size * Wander(ShockTime * 0.8, 4.2);
		Out.Offset.X += 0.02 * Size * Wander(ShockTime, 5.5);
		Out.Offset.Y += 0.03 * Size * Wander(ShockTime, 7.3);
		Shock = std::max(0.0, Shock - Dt * (0.7 + 0.9 * Shock));
	}

	// Into a turn, a little (a moving body leans into it; standing it only turns its head).
	const double Going = Math::Clamp(In.Speed / std::max(0.1, In.RunSpeed), 0.0, 1.0);
	TurnRoll = Math::Lerp(TurnRoll, Math::Clamp(-In.TurnRate * 0.35, -1.0, 1.0) * Steady * Going, 1.0 - std::exp(-6.0 * Dt));
	Out.Roll += TurnRoll;

	// Onto the ground and up from it.
	Out.Pitch += Movement::PronePitch(In.Body.Lying, In.Body.bDown);
	Out.Roll += Movement::ProneRoll(In.Body.Lying);

	// The slide: tipped a little back to the side the leg is under.
	Slide = Math::Lerp(Slide, In.bSliding ? 1.0 : 0.0, 1.0 - std::exp(-11.0 * Dt));
	Out.Roll -= 3.5 * Slide;

	// Over a wall or up onto it: down to the hands on the edge, then up and over, rolling to the
	// side the legs swing to. Through a window: level with the body.
	if (In.Over == Movement::Traverse::Window)
	{
		const double Mid = std::sin(Math::Pi * In.OverShare);
		Out.Pitch -= 7.0 * Mid;
		Out.Roll += 3.0 * Mid;
	}
	else if (In.Over != Movement::Traverse::None)
	{
		const double Mid = std::sin(Math::Pi * In.OverShare);
		Out.Pitch -= 8.0 * Mid;
		Out.Roll += 4.0 * Mid * (In.Over == Movement::Traverse::Climb ? 0.4 : 1.0);
		Out.Offset.Y -= 0.1 * Mid;
	}

	Sprint = Math::MoveToward(Sprint, (In.bSprinting || In.bSliding) && Ads < 0.05 ? 1.0 : 0.0, 3.5 * Dt);
	Out.Fov = 1.0 + 0.045 * Ease(0.0, 1.0, Sprint);
	return Out;
}

Boom ShoulderBoom(double Ads, double Low, double Lying)
{
	const double A = Ease(0.0, 1.0, Ads);
	const double L = Math::Clamp(Low, 0.0, 1.0);
	const double P = Math::Clamp(Lying, 0.0, 1.0);
	Boom B;
	B.Side = {Math::Lerp(0.55, 0.5, A), Math::Lerp(Math::Lerp(0.12, 0.05, A) + 0.1 * L * (1.0 - P), 0.42, P), 0.0};
	B.Back = {0.0, 0.0, Math::Lerp(Math::Lerp(2.7, 1.35, A), Math::Lerp(3.0, 1.9, A), P)};
	return B;
}

bool BoomTooClose(double Out, double Aside, bool bWas)
{
	const double More = bWas ? 1.15 : 1.0;
	return Out < 0.6 * More || (Out < 1.2 * More && Aside < 0.3 * More);
}

}  // namespace Wow::View
