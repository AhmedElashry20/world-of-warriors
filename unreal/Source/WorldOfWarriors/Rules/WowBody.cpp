// What the body does from moment to moment: which clips, how far into them, the stances between,
// and the feet (WowBody.h). WowBodyPose.cpp sets the bones by it.
#include "WowBody.h"

#include "WowBodySums.h"
#include "WowCombat.h"
#include "WowDoor.h"

#include <algorithm>

namespace Wow::Body
{

using namespace Sums;

namespace
{
	// Led toward `To` by the same share each moment, whatever the frame rate.
	double Ease(double From, double To, double Dt, double Rate) { return To + (From - To) * std::exp(-Rate * Dt); }
	Vec3 Ease(const Vec3& From, const Vec3& To, double Dt, double Rate) { return To + (From - To) * std::exp(-Rate * Dt); }
	double Near(double A) { return Math::Wrap(A, -Pi, Pi); }
	const char* const Ways[8] = {"f", "fl", "l", "bl", "b", "br", "r", "fr"};
}

void Spring::Step(double To, double Dt, double Rate, double Damp)
{
	// In short steps: a long frame must not throw it.
	for (double Left = std::min(Dt, 0.1); Left > 1e-6; Left -= 0.008)
	{
		const double H = std::min(Left, 0.008);
		Speed += ((To - At) * Rate * Rate - Speed * 2.0 * Damp * Rate) * H;
		At += Speed * H;
	}
}

void Spring3::Step(const Vec3& To, double Dt, double Rate, double Damp)
{
	for (double Left = std::min(Dt, 0.1); Left > 1e-6; Left -= 0.008)
	{
		const double H = std::min(Left, 0.008);
		Speed += ((To - At) * (Rate * Rate) - Speed * (2.0 * Damp * Rate)) * H;
		At += Speed * H;
	}
}

Shape Shape::Toward(const Shape& To, double T) const
{
	if (T <= 0.0)
	{
		return *this;
	}
	Shape Out;
	Out.Hip = Hip.Toward(To.Hip, T);
	Out.Chest = Chest.Toward(To.Chest, T);
	for (int S = 0; S < 2; ++S)
	{
		Out.Foot[S] = Foot[S].Toward(To.Foot[S], T);
		Out.Knee[S] = Knee[S].Lerp(To.Knee[S], T);
		Out.Toe[S] = Toe[S].Toward(To.Toe[S], T);
	}
	return Out;
}

void Mover::Hit(const Blow& B)
{
	// The blow turns the back about the hips and the head about the neck: the arm of the push over
	// each, across the push. A hit in the legs mostly drops and shoves the hips.
	const Vec3 Push = B.Push.Normalized();
	const double High = Math::Clamp((B.At.Y - 0.9) / 0.6, 0.0, 1.0);
	const Vec3 Bend = Quat::Cross({0.0, 1.0, 0.0}, Push);
	const Vec3 Round{0.0, (B.At.Z * Push.X - B.At.X * Push.Z) * 5.0, 0.0};
	Jolt.Speed += (Bend * (0.6 + 1.6 * High) + Round) * (4.2 * B.Hard);
	JoltHead.Speed += (Bend * (B.At.Y > 1.45 ? 6.5 : 2.0) + Round * 0.6) * (2.4 * B.Hard);
	Shove.Speed += Vec3{Push.X * 1.2, -2.7 * (1.0 - 0.75 * High), Push.Z * 1.2} * B.Hard;
}

void Mover::Step(const Order& In, double Dt, const IClips& Clips)
{
	const Order Was = Now;
	Now = In;
	if (!In.Key.empty() && In.Kind != Hold::Bare)
	{
		// (Its own model's way of being held, which is not always its kind's.)
		Now.Kind = GunOf(In.Kind, In.Key).Kind;
	}
	Dt_ = Dt;
	if (Clock <= 0.0)
	{
		// No two men breathe or step together.
		Clock = Math::Wrap(In.Feet.X * 7.31 + In.Feet.Z * 3.77 + In.Yaw, 0.0, 40.0);
		Strides = Math::Wrap(Clock * 1.7, 0.0, 12.0);
	}
	Clock += Dt;
	if (In.bGone)
	{
		bFirst = true;
	}
	const auto To = [this, Dt](double& V, double Want, double Rate) { V = bFirst ? Want : Ease(V, Want, Dt, Rate); };
	const auto Walk = [this, Dt](double& V, double Want, double Rate) { V = bFirst ? Want : Math::MoveToward(V, Want, Rate * Dt); };

	const Vec3 Body = Math::RotateYaw({In.Velocity.X, 0.0, In.Velocity.Z}, -In.Yaw);
	const Vec3 Before = Going;
	Going = bFirst ? Body : Ease(Going, Body, Dt, 14.0);
	if (Dt > 1e-5)
	{
		const Vec3 A = (Going - Before) * (1.0 / Dt);
		Pull = bFirst ? Vec3{} : Ease(Pull, A * std::min(1.0, 9.0 / std::max(A.Length(), 9.0)), Dt, 9.0);
	}
	const double Speed = Going.Length();
	Walk(Moving, Math::Clamp((Speed - 0.1) / 0.5, 0.0, 1.0), 6.0);

	const bool bLying = In.Stance == Movement::Prone;
	Walk(Low, In.Stance == Movement::Crouch || bLying ? 1.0 : 0.0, bLying || Flat > 0.1 ? 2.4 : 3.2);
	// Down in a second, up in a little more.
	Walk(Flat, bLying ? 1.0 : 0.0, bLying ? 1.15 : 1.0);
	if (In.Low >= 0.0 && In.Lying >= 0.0)
	{
		Low = In.Low;
		Flat = In.Lying;
	}
	Walk(Hurts, In.bHurt ? 1.0 : 0.0, 1.5);
	Walk(Bends, In.bBends ? 1.0 : 0.0, 1.8);
	Walk(Sliding, In.Stance == Movement::Slide ? 1.0 : 0.0, 6.0);
	if (In.Over > 0)
	{
		OverKind = In.Over;
		OverAt = In.OverShare;
	}
	Walk(OverNow, In.Over > 0 ? 1.0 : 0.0, 8.0);
	Walk(Swims, In.bSwims ? 1.0 : 0.0, 2.5);
	Stroke = Math::Wrap(Stroke + Dt * Math::Lerp(0.55, 0.85, Moving), 0.0, 64.0);
	if (!In.bGrounded)
	{
		FallSpeed = std::min(FallSpeed, In.Velocity.Y);
	}
	else if (!Was.bGrounded && !bFirst)
	{
		// The knees take the landing: the harder, the deeper and the longer.
		Landing = Math::Clamp(-FallSpeed / 7.0, 0.25, 1.0);
		FallSpeed = 0.0;
	}
	Walk(Air, In.bGrounded ? 0.0 : 1.0, In.bGrounded ? 7.0 : 5.0);
	Walk(Landing, 0.0, 2.2);

	// The weapon: up for a fight, across the body at a run, to the eye when aimed, at ease else.
	const bool bRunning = Speed > 2.6 && In.bGrounded;
	const bool bWants = In.bThreat || In.Ads > 0.05;
	const bool bPort = (In.bSprinting && Speed > 3.0) || (!bWants && bRunning);
	Walk(Port, bPort && In.Ads < 0.05 && In.Reload < 0.0 ? 1.0 : 0.0, 4.0);
	Walk(Up, bWants ? 1.0 : 0.0, bWants ? 4.5 : 1.3);
	To(Aimed, In.Ads, 30.0);
	Walk(Loads, In.Reload >= 0.0 ? 1.0 : 0.0, 6.0);
	LoadAt = In.Reload >= 0.0 ? In.Reload : LoadAt;
	To(PitchNow, bLying ? Math::Clamp(In.Pitch, -0.35, 0.5) : In.Pitch, 20.0);
	To(LeanNow, In.Lean, 14.0);

	// What the hands do besides.
	if (bFirst)
	{
		SeenShots = In.Shots;
		SeenThrows = In.Throws;
		SeenStrikes = In.Strikes;
		SeenPushes = In.Pushes;
	}
	Walk(Cocked, In.Does == 1 ? 1.0 : 0.0, 4.5);
	Walk(Treats, In.Does == 2 ? 1.0 : 0.0, 3.0);
	ThrowFor = In.Throws != SeenThrows ? 0.0 : ThrowFor < 0.0 || ThrowFor > ThrowTime ? -1.0 : ThrowFor + Dt;
	if (In.Strikes != SeenStrikes)
	{
		StrikeFor = 0.0;
		// (Fist after fist; with a weapon in them, the right one.)
		StrikeSide = (In.bHandsFree || In.Kind == Hold::Bare) && StrikeSide == R ? L : R;
	}
	else
	{
		StrikeFor = StrikeFor < 0.0 || StrikeFor > StrikeTime ? -1.0 : StrikeFor + Dt;
	}
	PushFor = In.Pushes != SeenPushes ? 0.0 : PushFor < 0.0 || PushFor > Door::PushTime ? -1.0 : PushFor + Dt;
	SeenThrows = In.Throws;
	SeenStrikes = In.Strikes;
	SeenPushes = In.Pushes;

	// A shot's kick, a hit's jolt.
	const uint32_t New = std::min<uint32_t>(In.Shots - SeenShots, 3);
	SeenShots = In.Shots;
	const double Heavy = Now.Kind == Hold::Shotgun ? 2.0 : Now.Kind == Hold::Marksman ? 1.6 : Now.Kind == Hold::Pistol ? 1.0 : 0.8;
	Kick.Speed += 26.0 * Heavy * static_cast<double>(New);
	Kick.Step(0.0, Dt, 24.0, 0.75);
	Jolt.Step({}, Dt, 9.0, 0.6);
	JoltHead.Step({}, Dt, 13.0, 0.55);
	Shove.Step({}, Dt, 8.0, 0.7);

	for (int S = 0; S < 2; ++S)
	{
		const double Rate = In.bGrounded ? 14.0 : 6.0;
		To(Drop[S], In.bGrounded ? Math::Clamp(In.Floor[S], -0.4, 0.4) : 0.0, Rate);
		FloorNow[S] = bFirst ? In.FloorUp[S] : Ease(FloorNow[S], In.bGrounded ? In.FloorUp[S] : Vec3{0.0, 1.0, 0.0}, Dt, Rate).Normalized();
	}
	To(HipDrop, Math::Clamp(std::min(Drop[L], Drop[R]), -0.4, 0.2), 11.0);
	Gait(Dt, Clips);
	if (bPosed)
	{
		Plant(Dt);
	}
	bFirst = false;
}

void Mover::Gait(double Dt, const IClips& Clips)
{
	const bool bBare = Now.bHandsFree || Now.Kind == Hold::Bare;
	const std::string Kind = bBare ? "bare" : Now.Kind == Hold::Pistol ? "pistol" : "rifle";
	std::vector<Played> Want;
	ClipFacts F;
	const auto Add = [&Want](const std::string& Name, double Weight)
	{
		if (Weight > 0.0)
		{
			for (Played& P : Want)
			{
				if (P.Name == Name)
				{
					P.Weight += Weight;
					return;
				}
			}
			Want.push_back({Name, 0.0, Weight});
		}
	};
	const double Speed = Going.Length();
	double Long = 2.0, Pace = 2.9;
	if (Air > 0.0)
	{
		const double Rising = Smooth(Now.Velocity.Y / 2.5);
		Add("jump", Air * Rising);
		Add("fall", Air * (1.0 - Rising));
	}
	const double Legs = 1.0 - Air;
	// The clips with a weapon go in a half crouch, which is a fighter's step; at ease and at a run he
	// goes upright on the clips of empty hands (the arms are set to the weapon all the same).
	const double Tall = bBare ? 0.0 : (1.0 - std::max(Low, Flat)) * std::max(Port, Math::Lerp(1.0, Math::Lerp(0.7, 0.35, Aimed), Smooth(Up)));
	const std::string Kinds[2] = {Kind, "bare"};
	const double Of[2] = {1.0 - Tall, Tall};
	const double Rests = bBare ? 0.0 : 0.65 * (1.0 - Smooth(Up)) * (1.0 - std::max(Low, Flat));
	Add(Kinds[0] + "_idle", Legs * (1.0 - Moving) * (1.0 - Rests));
	Add(Kinds[1] + "_idle", Legs * (1.0 - Moving) * Rests);
	if (Moving > 0.0)
	{
		// The way he goes, between the two nearest of eight; how fast, between the walk and the jog.
		const double Eighth = Math::Wrap(std::atan2(-Going.X, -Going.Z) / (Pi / 4.0), 0.0, 8.0);
		const int A = static_cast<int>(Eighth) % 8, B = (A + 1) % 8;
		const double T = Eighth - std::floor(Eighth);
		double Share[2] = {1.0 - T, T};
		double WalkPace = 0.0, JogPace = 0.0, WalkLong = 0.0, JogLong = 0.0;
		const int At[2] = {A, B};
		for (int K = 0; K < 4; ++K)
		{
			const double Part = Share[K % 2] * Of[K / 2];
			if (Clips.Find(Kinds[K / 2] + "_walk_" + Ways[At[K % 2]], F))
			{
				WalkPace += Part * F.Pace;
				WalkLong += Part * F.Pace * F.Seconds / F.Cycles;
			}
			if (Clips.Find(Kinds[K / 2] + "_jog_" + Ways[At[K % 2]], F))
			{
				JogPace += Part * F.Pace;
				JogLong += Part * F.Pace * F.Seconds / F.Cycles;
			}
		}
		WalkPace = std::max(WalkPace, 0.5);
		JogPace = std::max(JogPace, WalkPace + 0.1);
		const double J = std::max(Low, Flat) > 0.5 ? 0.0 : Math::Clamp((Speed - WalkPace) / (JogPace - WalkPace), 0.0, 1.0);
		for (int K = 0; K < 4; ++K)
		{
			const double Part = Legs * Moving * Share[K % 2] * Of[K / 2];
			Add(Kinds[K / 2] + "_walk_" + Ways[At[K % 2]], Part * (1.0 - J));
			Add(Kinds[K / 2] + "_jog_" + Ways[At[K % 2]], Part * J);
		}
		Long = std::max(0.5, Math::Lerp(WalkLong, JogLong, J));
		Pace = Math::Lerp(WalkPace, JogPace, J);
	}
	// Slower than the clip: shorter steps, and fewer of them.
	const double Slow = Math::Clamp(Speed / Pace, 0.0, 1.0);
	const double Size = Math::Lerp(Math::Clamp(std::pow(Slow, 0.55), 0.35, 1.0), 0.72, Low * (1.0 - Flat));
	StrideSize = bFirst ? Size : Ease(StrideSize, Size, Dt, 8.0);
	const double Gone = Flat > 0.5 ? Speed / 0.80 : Speed / (Long * StrideSize);
	Strides = Math::Wrap(Strides + std::min(Gone * Dt, 0.25), 0.0, 12.0);

	// Each clip's part led to what is wanted, so that no change is a jump.
	for (Played& P : Mix)
	{
		double To = 0.0;
		for (const Played& W : Want)
		{
			To = W.Name == P.Name ? W.Weight : To;
		}
		P.Weight = bFirst ? To : Ease(P.Weight, To, Dt, 11.0);
	}
	for (const Played& W : Want)
	{
		if (std::none_of(Mix.begin(), Mix.end(), [&W](const Played& P) { return P.Name == W.Name; }) && Clips.Find(W.Name, F))
		{
			Mix.push_back({W.Name, 0.0, Mix.empty() || bFirst ? W.Weight : W.Weight * (1.0 - std::exp(-11.0 * Dt))});
		}
	}
	Mix.erase(std::remove_if(Mix.begin(), Mix.end(), [&](const Played& P) { return P.Weight < 0.004 || !Clips.Find(P.Name, F); }), Mix.end());
	double Sum = 0.0;
	for (Played& P : Mix)
	{
		Sum += P.Weight;
	}
	for (Played& P : Mix)
	{
		P.Weight /= Sum;
		Clips.Find(P.Name, F);
		if (P.Name == "jump")
		{
			P.Time = F.Seconds * 0.7;
		}
		else if (F.Pace > 0.0 && P.Name != "fall")
		{
			P.Time = Math::Wrap(Strides + F.At, 0.0, F.Cycles) / F.Cycles * F.Seconds;
		}
		else
		{
			P.Time = Math::Wrap(Clock, 0.0, std::max(F.Seconds, 0.01));
		}
	}
}

void Mover::Plant(double Dt)
{
	const auto World = [this](const Vec3& V) { return Now.Feet + Math::RotateYaw(V, Now.Yaw); };
	const bool bStands = Now.bGrounded && Flat < 0.3 && Sliding < 0.1 && OverNow < 0.1 && Swims < 0.1 && Moving < 0.75;
	if (!bStands)
	{
		Held = Math::MoveToward(Held, 0.0, 8.0 * Dt);
		Still = 0.0;
		return;
	}
	if (Held <= 0.0 || bFirst)
	{
		// Come to a stand: the feet are where the last stride left them, one maybe still in the air.
		for (int S = 0; S < 2; ++S)
		{
			Stands[S] = Planted();
			Stands[S].At = bFirst ? World(Ideal[S]) : Been[S];
			Stands[S].Yaw = bFirst ? Now.Yaw + IdealYaw[S] : BeenYaw[S];
		}
		Still = 1.0;
	}
	Held = bFirst ? 1.0 : Math::MoveToward(Held, 1.0, 14.0 * Dt);
	Still += Dt;
	double Off[2] = {0.0, 0.0};
	for (int S = 0; S < 2; ++S)
	{
		Planted& P = Stands[S];
		const Vec3 Want = World(Ideal[S]);
		const double WantYaw = Now.Yaw + IdealYaw[S];
		if (P.Stepping >= 0.0)
		{
			P.Stepping += Dt;
			const double T = Smooth(P.Stepping / P.For);
			P.At = P.From.Lerp(Want, T);
			P.Yaw = P.FromYaw + Near(WantYaw - P.FromYaw) * T;
			if (P.Stepping >= P.For)
			{
				P.Stepping = -1.0;
				Still = 0.0;
			}
		}
		const Vec3 D = Want - P.At;
		Off[S] = std::hypot(D.X, D.Z) / 0.13 + std::fabs(Near(WantYaw - P.Yaw)) / 0.6;
	}
	if (Stands[L].Stepping < 0.0 && Stands[R].Stepping < 0.0)
	{
		// The foot that is farther off goes first; left alone he puts small faults right too.
		const int S = Off[L] >= Off[R] ? L : R;
		if (Off[S] > 1.0 || (Still > 0.35 && Off[S] > 0.4))
		{
			Stands[S].From = Stands[S].At;
			Stands[S].FromYaw = Stands[S].Yaw;
			Stands[S].Stepping = 0.0;
			Stands[S].For = Math::Clamp(0.34 - 0.05 * Off[S], 0.17, 0.32);
		}
	}
}

} // namespace Wow::Body
