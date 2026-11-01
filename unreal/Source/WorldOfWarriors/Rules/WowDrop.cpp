// World of Warriors: the combat operation's drop (see WowDrop.h). Standard C++ only.
#include "WowDrop.h"

#include <algorithm>
#include <cmath>

namespace Wow::Drop
{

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
	return F;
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

Vec3 LeaveVelocity(const Vec3& PlaneVelocity)
{
	return Vec3{PlaneVelocity.X, 0.0, PlaneVelocity.Z} * PlaneCarry;
}

StepResult Step(Phase Now, const Vec3& Velocity, const Input& In, double Below, double Gravity, double Dt, const Vec3& PlaneVelocity)
{
	return Step(Now, Velocity, Movement::WishDir(In), In.Pitch, In.Has(Input::Jump), Below, Gravity, Dt, PlaneVelocity);
}

StepResult Step(Phase Now, const Vec3& Velocity, const Vec3& WishIn, double Pitch, bool bJump, double Below, double Gravity,
	double Dt, const Vec3& PlaneVelocity)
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
			Out.Next = Phase::Chute;
			// The canopy brakes the fall at once (to the parachute's speed, falling no faster).
			Out.Velocity = {Velocity.X, std::max(Velocity.Y, -ChuteFall), Velocity.Z};
			break;
		}
		const double Steep = Steepness(Pitch);
		const Vec3 Flat{Velocity.X, 0.0, Velocity.Z};
		const Vec3 Across = Flat.MoveToward(Wish * Math::Lerp(GlideLevel, GlideDiving, Steep), 12.0 * Dt);
		const double Down = Math::MoveToward(Velocity.Y, -Math::Lerp(FallSlow, FallFast, Steep), 20.0 * Dt);
		Out.Velocity = {Across.X, Down, Across.Z};
		break;
	}
	case Phase::Chute:
	{
		const Vec3 Flat{Velocity.X, 0.0, Velocity.Z};
		const Vec3 Across = Flat.MoveToward(Wish * ChuteSpeed, 6.0 * Dt);
		Out.Velocity = {Across.X, std::max(Velocity.Y - Gravity * Dt, -ChuteFall), Across.Z};
		break;
	}
	}
	return Out;
}

}  // namespace Wow::Drop
