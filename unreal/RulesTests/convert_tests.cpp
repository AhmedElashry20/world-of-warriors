// The axis conversion of Core/WowConvert.h, checked without Unreal: the same formulas over plain
// structs (Unreal's FVector is X forward, Y right, Z up, centimetres).
#include "../Source/WorldOfWarriors/Rules/WowMath.h"
#include "harness.h"

namespace
{
struct UVec
{
	double X, Y, Z;
};
UVec ToUnreal(const Wow::Vec3& V) { return {-V.Z * 100.0, V.X * 100.0, V.Y * 100.0}; }
Wow::Vec3 ToRules(const UVec& V) { return {V.Y / 100.0, V.Z / 100.0, -V.X / 100.0}; }
double YawToUnreal(double RulesYaw) { return -RulesYaw * 180.0 / Wow::Math::Pi; }
}

TEST(convert_axes)
{
	// Looking along the rules' yaw 0 (-Z) is Unreal's yaw 0 (+X).
	const UVec Ahead = ToUnreal(Wow::Math::Direction(0.0, 0.0));
	Near(Ahead.X, 100.0, "rules ahead is Unreal +X");
	Near(Ahead.Y, 0.0, "no sideways part");
	// The rules' +X (right at yaw 0) is Unreal's +Y (right).
	Near(ToUnreal({1.0, 0.0, 0.0}).Y, 100.0, "right is right");
	Near(ToUnreal({0.0, 1.0, 0.0}).Z, 100.0, "up is up");
	// A yaw turn: the rules' direction at yaw a matches Unreal's forward at -a degrees.
	for (const double A : {0.3, 1.2, -2.0})
	{
		const UVec D = ToUnreal(Wow::Math::Direction(A, 0.0));
		const double U = YawToUnreal(A) * Wow::Math::Pi / 180.0;
		Near(D.X / 100.0, std::cos(U), "forward x at yaw " + std::to_string(A));
		Near(D.Y / 100.0, std::sin(U), "forward y at yaw " + std::to_string(A));
	}
	const Wow::Vec3 P{1.5, -2.0, 7.25};
	const Wow::Vec3 Back = ToRules(ToUnreal(P));
	Check(std::fabs(Back.X - P.X) < 1e-12 && std::fabs(Back.Y - P.Y) < 1e-12 && std::fabs(Back.Z - P.Z) < 1e-12, "a round trip is exact");
}
