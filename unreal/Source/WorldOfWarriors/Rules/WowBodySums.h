// The small sums the body's files share (WowBody.cpp, WowBodyRig.cpp, WowBodyPose.cpp).
#pragma once

#include "WowPose.h"

#include <cstddef>

namespace Wow::Body::Sums
{

constexpr double Pi = Math::Pi;
// How long a throw is, and a blow, to where the hand is back, seconds.
constexpr double ThrowTime = 0.80, StrikeTime = 0.45;
constexpr double Deg = Pi / 180.0;
inline const Vec3 Top{0.0, 1.0, 0.0};
inline const Vec3 Ahead{0.0, 0.0, -1.0};
inline const Vec3 ToRight{1.0, 0.0, 0.0};

inline size_t I(int Index) { return static_cast<size_t>(Index); }
inline double Smooth(double T)
{
	const double C = Math::Clamp(T, 0.0, 1.0);
	return C * C * (3.0 - 2.0 * C);
}
// `V` with none of it along `N` (unit), made unit; `Else` when nothing is left.
inline Vec3 Square(const Vec3& V, const Vec3& N, const Vec3& Else)
{
	const Vec3 D = V - N * V.Dot(N);
	return D.Length() > 1e-4 ? D.Normalized() : (Else - N * Else.Dot(N)).Normalized();
}
// The turn that takes one pair of directions to another (each pair unit and square to itself).
inline Quat Match(const Vec3& A, const Vec3& B, const Vec3& ToA, const Vec3& ToB)
{
	return Quat::Of(ToA, ToB, Quat::Cross(ToA, ToB)) * Quat::Of(A, B, Quat::Cross(A, B)).Inverse();
}
// A turn given as its axis times its angle.
inline Quat Vector(const Vec3& V)
{
	const double A = V.Length();
	return A > 1e-6 ? Quat::About(V * (1.0 / A), Math::Clamp(A, 0.0, 0.9)) : Quat{};
}
inline Quat Yawed(double A) { return Quat::About(Top, A); }
inline Quat Pitched(double A) { return Quat::About(ToRight, A); }
// The right side down.
inline Quat Rolled(double A) { return Quat::About({0.0, 0.0, 1.0}, -A); }

} // namespace Wow::Body::Sums
