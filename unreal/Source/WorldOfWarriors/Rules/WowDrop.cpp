// World of Warriors: the combat operation's drop (see WowDrop.h). Standard C++ only.
#include "WowDrop.h"

#include <algorithm>
#include <cmath>

namespace Wow::Drop
{

namespace
{
	double Ease(double A, double B, double X)
	{
		const double T = Math::Clamp((X - A) / (B - A), 0.0, 1.0);
		return T * T * (3.0 - 2.0 * T);
	}

	// A bump with soft shoulders: up over [A, A + Soft], down over [B - Soft, B].
	double Bump(double A, double B, double Soft, double X)
	{
		return Ease(A, A + Soft, X) * (1.0 - Ease(B - Soft, B, X));
	}

	constexpr double BankIn = 0.35;    // about 20 degrees: a circle 290 m round at this speed
	constexpr double BankOff = 0.42;
	constexpr double ClimbOff = 0.11;  // radians up as it goes
	constexpr double PathStep = 0.05;  // seconds: the turns are walked along
	constexpr double OpenBrake = 24.0; // m/s²: the canopy's snatch (30 m/s off in about a second)
	constexpr double OpenDrag = 6.0;   // m/s² across
}

Flight Flight::For(const Rect& Area, double Ground, uint64_t Seed)
{
	Math::Random Rng(Math::Mix(Seed ^ 0x706c616e65ull));
	const double Angle = Rng.Unit() * Math::Tau;
	const double Offset = Rng.Range(-0.15, 0.15);
	const Vec3 Dir{std::cos(Angle), 0.0, std::sin(Angle)};
	const Vec3 Across{-Dir.Z, 0.0, Dir.X};
	const double Diagonal = std::hypot(Area.W, Area.H);
	const Vec3 Mid = Vec3{Area.X + Area.W * 0.5, 0.0, Area.Y + Area.H * 0.5} + Across * (Offset * Diagonal * 0.5);
	const double Half = std::fabs(Dir.X) * Area.W * 0.5 + std::fabs(Dir.Z) * Area.H * 0.5 + PlaneOverrun;
	Flight F;
	F.From = Mid - Dir * Half + Vec3{0.0, Ground + Height, 0.0};
	F.Velocity = Dir * PlaneSpeed;
	F.Duration = Half * 2.0 / PlaneSpeed;
	F.Turn = Rng.Unit() < 0.5 ? -1.0 : 1.0;
	return F;
}

double Flight::BankAt(double S) const
{
	return Turn * (BankIn * Bump(-Approach + 2.0, -7.0, 3.5, S) - BankOff * Bump(Duration + 1.5, Duration + 14.0, 3.0, S));
}

PlanePose Flight::PoseAt(double Seconds) const
{
	const double S = Math::Clamp(Seconds, -Approach, Duration + FlyOff);
	// Straight along its line over the area; the turns before and after walked out from its ends (a
	// coordinated turn: the heading goes round at g tan(bank) / v).
	const double Line = std::atan2(-Velocity.X, -Velocity.Z);
	const double Speed = Velocity.Length();
	PlanePose P;
	P.Yaw = Line;
	const double Edge = Math::Clamp(S, 0.0, Duration);
	P.At = At(Edge);
	double Climb = 0.0;
	const double Way = S - Edge;
	if (Way != 0.0 && Speed > 0.0)
	{
		const int Steps = std::max(1, static_cast<int>(std::ceil(std::fabs(Way) / PathStep)));
		const double Dt = Way / Steps;
		for (int I = 0; I < Steps; ++I)
		{
			const double T = Edge + Dt * (I + 0.5);
			// (The right wing down turns right: the rules' yaw falls.)
			const double Rate = -TurnGravity * std::tan(BankAt(T)) / Speed;
			P.Yaw += Rate * Dt * 0.5;
			Climb = ClimbOff * Ease(Duration + 1.0, Duration + 8.0, T);
			P.At = P.At + Vec3{-std::sin(P.Yaw) * std::cos(Climb), std::sin(Climb), -std::cos(P.Yaw) * std::cos(Climb)} * (Speed * Dt);
			P.Yaw += Rate * Dt * 0.5;
		}
	}
	P.Velocity = Vec3{-std::sin(P.Yaw) * std::cos(Climb), std::sin(Climb), -std::cos(P.Yaw) * std::cos(Climb)} * Speed;
	P.Roll = BankAt(S);
	// A little nose up to hold the height, more in a turn.
	P.Pitch = 0.035 + Climb + 0.10 * std::fabs(P.Roll);
	// The air is never still: slow heaves, a shiver over them, and now and then a rough patch.
	const double Rough = 0.45 + 0.55 * std::pow(0.5 + 0.5 * std::sin(S * 0.31 + Line * 7.0), 3.0);
	P.Roll += Rough * (0.016 * std::sin(S * 0.83 + 1.3) + 0.009 * std::sin(S * 2.17 + Line) + 0.0035 * std::sin(S * 7.3));
	P.Pitch += Rough * (0.008 * std::sin(S * 0.67 + 0.4) + 0.005 * std::sin(S * 1.93 + 2.1) + 0.002 * std::sin(S * 8.9));
	P.Yaw += Rough * 0.006 * std::sin(S * 0.57 + 0.9);
	P.At.Y += Rough * (0.30 * std::sin(S * 0.74) + 0.07 * std::sin(S * 2.9 + 0.7) + 0.012 * std::sin(S * 11.0));
	return P;
}

double RollMetres(double Seconds)
{
	// From rest, 0 to 47 m/s in RollTime (a lightly laden transport on a hard strip, foot down).
	const double T = std::max(0.0, Seconds - 1.2);
	return 0.5 * 6.0 * T * T;
}

double RollClimb(double Seconds)
{
	const double T = std::max(0.0, Seconds - (RollTime - 2.4));
	return 1.5 * T * T;
}

double RollPitch(double Seconds)
{
	return 0.15 * Ease(RollTime - 3.4, RollTime - 1.2, Seconds);
}

double DoorAt(double Seconds, double Duration)
{
	return Ease(-DoorLead, -DoorLead + DoorTime, Seconds) * (1.0 - Ease(Duration + 3.0, Duration + 3.0 + DoorTime, Seconds));
}

double BotJumpShare(uint64_t Seed)
{
	Math::Random Rng(Math::Mix(Seed ^ 0x6a756d70ull));
	return Rng.Range(BotJumpFirst, BotJumpLast);
}

double Steepness(double Pitch)
{
	return Math::Clamp(-Pitch / DivePitch, 0.0, 1.0);
}

double Flare(double Below)
{
	return Math::Clamp(1.0 - Below / FlareHeight, 0.0, 1.0);
}

Vec3 LeaveVelocity(const Vec3& PlaneVelocity)
{
	return Vec3{PlaneVelocity.X, 0.0, PlaneVelocity.Z} * PlaneCarry + Vec3{0.0, ExitLeap, 0.0};
}

bool OpensAgain(bool bJump, double Below, double Up)
{
	return bJump && Up <= -AgainSink && Below >= AgainHeight;
}

StepResult Step(Phase Now, const Vec3& Velocity, const Input& In, double Below, double Gravity, double Dt, const Vec3& PlaneVelocity)
{
	return Step(Now, Velocity, Movement::WishDir(In), In.Pitch, In.Has(Input::Jump), Below, Gravity, Dt, PlaneVelocity, Math::Clamp(-In.Move.Y, -1.0, 1.0));
}

StepResult Step(Phase Now, const Vec3& Velocity, const Vec3& WishIn, double Pitch, bool bJump, double Below, double Gravity,
	double Dt, const Vec3& PlaneVelocity, double Ahead)
{
	StepResult Out{Now, Velocity};
	const double L = std::hypot(WishIn.X, WishIn.Z);
	const Vec3 Wish = L > 1.0 ? Vec3{WishIn.X / L, 0.0, WishIn.Z / L} : Vec3{WishIn.X, 0.0, WishIn.Z};
	switch (Now)
	{
	case Phase::Ground:
		break;
	case Phase::Plane:
		if (bJump)
		{
			Out.Next = Phase::FreeFall;
			Out.Velocity = LeaveVelocity(PlaneVelocity);
		}
		else
		{
			Out.Velocity = PlaneVelocity;
		}
		break;
	case Phase::FreeFall:
	{
		if (Below <= ChuteOpen || (bJump && Below <= ChuteEarliest))
		{
			// (The canopy fills and brakes the fall over the next moments: the Chute's own step.)
			Out.Next = Phase::Chute;
			break;
		}
		const double Steep = std::max(Steepness(Pitch), Math::Clamp(Ahead, 0.0, 1.0));
		const Vec3 Flat{Velocity.X, 0.0, Velocity.Z};
		const Vec3 Across = Flat.MoveToward(Wish * Math::Lerp(GlideLevel, GlideDiving, Steep), 12.0 * Dt);
		const double Down = Math::MoveToward(Velocity.Y, -Math::Lerp(FallSlow, FallFast, Steep), 20.0 * Dt);
		Out.Velocity = {Across.X, Down, Across.Z};
		break;
	}
	case Phase::Chute:
	{
		const double F = Flare(Below);
		const Vec3 Flat{Velocity.X, 0.0, Velocity.Z};
		const Vec3 Across = Flat.MoveToward(Wish * (ChuteSpeed * Math::Lerp(1.0, FlareAcross, F)), Math::Lerp(OpenDrag, 10.0, F) * Dt);
		const double Sink = Ahead >= 0.0 ? Math::Lerp(ChuteFall, ChuteFallFast, std::min(Ahead, 1.0)) : Math::Lerp(ChuteFall, ChuteFallSlow, std::min(-Ahead, 1.0));
		const double Target = Math::Lerp(Sink, FlareSink, F);
		double Down = Velocity.Y;
		if (Down < -Target)
		{
			// Falling faster than it flies: the canopy filling (hard), then its own brakes.
			const double Brake = Down < -(ChuteFallFast + 1.0) ? OpenBrake : Math::Lerp(4.0, FlareBrake, F);
			Down = Math::MoveToward(Down, -Target, Brake * Dt);
		}
		else
		{
			Down = std::max(Down - Gravity * Dt, -Target);
		}
		Out.Velocity = {Across.X, Down, Across.Z};
		break;
	}
	}
	return Out;
}

// ---- Aboard --------------------------------------------------------------------------------

namespace Hold
{

Vec3 Seat(int I)
{
	const double Side = I % 2 == 0 ? -1.0 : 1.0;
	return {Side * SeatX, 0.0, SeatFirst + SeatGap * static_cast<double>(I / 2)};
}

int SeatCount()
{
	return SeatsASide * 2;
}

int SeatNear(const Vec3& At)
{
	if (std::fabs(At.X) < Clear + 0.12)
	{
		return -1;
	}
	const int Row = static_cast<int>(std::lround((At.Z - SeatFirst) / SeatGap));
	if (Row < 0 || Row >= SeatsASide || std::fabs(At.Z - (SeatFirst + SeatGap * Row)) > SeatGap * 0.5)
	{
		return -1;
	}
	return Row * 2 + (At.X > 0.0 ? 1 : 0);
}

Vec3 Queue(int I)
{
	// Four abreast behind the door, the middle ones first, not quite in line.
	constexpr double Abreast[4] = {-0.7, 0.7, -2.1, 2.1};
	const int Row = I / 4;
	return {Abreast[I % 4] + 0.10 * std::sin(I * 2.4), HallFloor - Sill, std::min(HallFront + 2.0 + 1.1 * Row + 0.12 * std::sin(I * 1.7), HallBack - 0.6)};
}

Vec3 Chief()
{
	return {0.0, -Sill, 17.0};
}

Vec3 Muster(int I)
{
	// Rows of six in a shallow bow, so that each sees him; the later ones stand further out, a way between
	// them down the middle, where the view of whoever is in front comes from.
	constexpr double Abreast[2][6] = {{-0.55, 0.55, -1.65, 1.65, -2.75, 2.75}, {-1.45, 1.45, -2.5, 2.5, -3.5, 3.5}};
	const int Row = I / 6;
	const double X = Abreast[Row > 0 ? 1 : 0][I % 6];
	return {X, -Sill, Chief().Z + 3.1 + 1.1 * Row - 0.10 * X * X};
}

double Floor(double X, double Z, const State& S)
{
	if (Z <= Hinge)
	{
		return 0.0;
	}
	// (Its foot reaches the ground a little before the ramp's full length: the lower of slope and ground.)
	const double Along = Z - Hinge;
	const double End = RampLong * std::cos(S.Ramp);
	if (Along <= End && std::fabs(X) <= Half)
	{
		return std::max(std::tan(S.Ramp) * Along, S.bApron ? -Sill : -1e9);
	}
	if (!S.bApron)
	{
		return 0.0;
	}
	// (Up onto the slab before the hall's door in a short slope, not a step.)
	return -Sill + HallFloor * Math::Clamp((Z - (HallFront - 2.2)) / 0.5, 0.0, 1.0);
}

Walked Step(const Vec3& At, const Vec3& Velocity, const Vec3& WishIn, bool bHurry, bool bRun, const State& S, double Dt)
{
	const double L = std::hypot(WishIn.X, WishIn.Z);
	Vec3 Wish = L > 1.0 ? Vec3{WishIn.X / L, 0.0, WishIn.Z / L} : Vec3{WishIn.X, 0.0, WishIn.Z};
	double Speed = bHurry ? HurrySpeed : WalkSpeed;
	const double End = Hinge + RampLong * std::cos(S.Ramp);
	if (bRun)
	{
		// Out from among the seats first, then straight down the middle.
		const double Off = Math::Clamp(-At.X * 1.6, -0.8, 0.8);
		Wish = {Off, 0.0, std::fabs(At.X) > Clear ? 0.35 : 1.0};
		Speed = RunOut;
	}
	const Vec3 Flat{Velocity.X, 0.0, Velocity.Z};
	Walked Out;
	Out.Velocity = Flat.MoveToward(Wish * Speed, (bRun ? 9.0 : 14.0) * Dt);
	Vec3 To = At + Out.Velocity * Dt;
	const bool bOutside = S.bApron && To.Z > End;
	if (S.bOut && To.Z > End)
	{
		Out.At = {To.X, At.Y, To.Z};
		Out.bOut = true;
		return Out;
	}
	if (bOutside)
	{
		// The ground behind and the hall beyond it: free to walk, not under the tail's sides, nor away
		// over the desert; through the hall's front only by its door.
		constexpr double Out_ = HallFront - 0.3, In_ = HallFront + 0.35, Gate = DoorHalf - 0.3;
		if (At.Z > Out_ && At.Z < In_)
		{
			To.X = Math::Clamp(To.X, -Gate, Gate);
		}
		else if (std::fabs(To.X) > Gate)
		{
			To.Z = At.Z >= In_ ? std::max(To.Z, In_) : std::min(To.Z, Out_);
		}
		const double Wide = To.Z >= In_ ? HallHalf - BenchDeep : ApronHalf;
		To.X = Math::Clamp(To.X, -Wide, Wide);
		To.Z = std::min(To.Z, HallBack - 0.4);
		const Vec3 Him = Chief();
		const double Dx = To.X - Him.X, Dz = To.Z - Him.Z, Off = std::hypot(Dx, Dz);
		if (Off < ChiefRound)
		{
			To.X = Off > 1e-6 ? Him.X + Dx / Off * ChiefRound : Him.X + ChiefRound;
			To.Z = Off > 1e-6 ? Him.Z + Dz / Off * ChiefRound : Him.Z;
		}
		// (Onto the ramp only between its sides.)
		if (At.Z <= End && std::fabs(To.X) > Half - 0.25)
		{
			To.X = Math::Clamp(To.X, -(Half - 0.25), Half - 0.25);
		}
	}
	else
	{
		if (S.bApron && At.Z > End && std::fabs(To.X) > Half - 0.2)
		{
			To.Z = End + 0.001;
			To.X = Math::Clamp(To.X, -ApronHalf, ApronHalf);
		}
		else
		{
			// Between the seats' fronts; by a seat one may step back into it, and there sits.
			const double Side = To.Z <= SeatFirst + SeatGap * (SeatsASide - 0.5) && To.Z >= SeatFirst - 0.4 ? SeatX : Half - 0.35;
			To.X = Math::Clamp(To.X, -Side, Side);
			const double Back = S.bOut || S.bApron ? 1e9 : (std::fabs(S.Ramp) < 0.1 ? End - 0.5 : Hinge - 0.3);
			// (The ramp coming up lifts whoever stands on it back into the hold.)
			if (To.Z > Back)
			{
				To.Z = std::max(Back, At.Z - 3.0 * Dt);
			}
			To.Z = std::max(To.Z, Front + 0.35);
		}
	}
	To.Y = Floor(To.X, To.Z, S);
	Out.Velocity = Dt > 0.0 ? Vec3{(To.X - At.X) / Dt, 0.0, (To.Z - At.Z) / Dt} : Vec3{};
	Out.At = To;
	return Out;
}

}  // namespace Hold

namespace Talk
{

double Takes(Line Of)
{
	// (As long as each takes to read, and to say.)
	constexpr double Long[] = {2.6, 3.6, 5.4, 6.0, 5.8, 2.6};
	return Of < Gather || Of > Go ? 0.0 : Long[Of];
}

double GoAfter()
{
	double T = Start;
	for (int I = Gather; I < Go; ++I)
	{
		T += Takes(static_cast<Line>(I));
	}
	return T;
}

Line LineAt(double T, double GoAt, double& Into)
{
	Into = 0.0;
	if (T >= GoAt)
	{
		Into = T - GoAt;
		return Into < Takes(Go) ? Go : Nothing;
	}
	double From = Start;
	for (int I = Gather; I < Go; ++I)
	{
		const double Long = Takes(static_cast<Line>(I));
		if (T >= From && T < From + Long)
		{
			Into = T - From;
			return static_cast<Line>(I);
		}
		From += Long;
	}
	return Nothing;
}

}  // namespace Talk

}  // namespace Wow::Drop
