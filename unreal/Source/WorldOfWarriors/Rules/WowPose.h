// World of Warriors: turns and places of a body's bones (standard C++ only). The same axes as the
// rules' other maths (WowMath.h: metres, Y up, -Z ahead); a bone's place is where it is in its
// parent, or in the body when the comment says so.
#pragma once

#include "WowMath.h"

#include <cmath>

namespace Wow
{

// A turn. A * B turns by B first, then by A.
struct Quat
{
	double X = 0.0;
	double Y = 0.0;
	double Z = 0.0;
	double W = 1.0;

	Quat operator*(const Quat& O) const
	{
		return {W * O.X + X * O.W + Y * O.Z - Z * O.Y,
			W * O.Y - X * O.Z + Y * O.W + Z * O.X,
			W * O.Z + X * O.Y - Y * O.X + Z * O.W,
			W * O.W - X * O.X - Y * O.Y - Z * O.Z};
	}
	Quat Inverse() const { return {-X, -Y, -Z, W}; }
	double Dot(const Quat& O) const { return X * O.X + Y * O.Y + Z * O.Z + W * O.W; }
	Quat Normalized() const
	{
		const double L = std::sqrt(Dot(*this));
		return L > 1e-12 ? Quat{X / L, Y / L, Z / L, W / L} : Quat{};
	}
	Vec3 Turn(const Vec3& V) const
	{
		const Vec3 Q{X, Y, Z};
		const Vec3 T = Cross(Q, V) * 2.0;
		return V + T * W + Cross(Q, T);
	}
	// Part of the way from this to `To`, the short way round.
	Quat Toward(const Quat& To, double T) const
	{
		double C = Dot(To);
		const double S = C < 0.0 ? -1.0 : 1.0;
		C *= S;
		double A = 1.0 - T, B = T;
		if (C < 0.9995)
		{
			const double Angle = std::acos(C), Sin = std::sin(Angle);
			A = std::sin((1.0 - T) * Angle) / Sin;
			B = std::sin(T * Angle) / Sin;
		}
		B *= S;
		return Quat{A * X + B * To.X, A * Y + B * To.Y, A * Z + B * To.Z, A * W + B * To.W}.Normalized();
	}
	// This turn, only `T` of it.
	Quat Part(double T) const { return Quat{}.Toward(*this, T); }

	static Vec3 Cross(const Vec3& A, const Vec3& B) { return {A.Y * B.Z - A.Z * B.Y, A.Z * B.X - A.X * B.Z, A.X * B.Y - A.Y * B.X}; }
	// By `Angle` about a unit axis.
	static Quat About(const Vec3& Axis, double Angle)
	{
		const double S = std::sin(Angle * 0.5);
		return {Axis.X * S, Axis.Y * S, Axis.Z * S, std::cos(Angle * 0.5)};
	}
	// The least turn that takes one direction to another.
	static Quat Between(const Vec3& From, const Vec3& To)
	{
		const Vec3 A = From.Normalized(), B = To.Normalized();
		const double C = A.Dot(B);
		if (C < -0.99999)
		{
			const Vec3 Side = std::fabs(A.X) < 0.9 ? Cross(A, {1.0, 0.0, 0.0}) : Cross(A, {0.0, 1.0, 0.0});
			return About(Side.Normalized(), Math::Pi);
		}
		const Vec3 V = Cross(A, B);
		return Quat{V.X, V.Y, V.Z, 1.0 + C}.Normalized();
	}
	// The turn whose own X, Y and Z axes are these (unit, square to each other, right-handed).
	static Quat Of(const Vec3& Ax, const Vec3& Ay, const Vec3& Az)
	{
		const double T = Ax.X + Ay.Y + Az.Z;
		Quat Q;
		if (T > 0.0)
		{
			const double S = std::sqrt(T + 1.0) * 2.0;
			Q = {(Ay.Z - Az.Y) / S, (Az.X - Ax.Z) / S, (Ax.Y - Ay.X) / S, S * 0.25};
		}
		else if (Ax.X > Ay.Y && Ax.X > Az.Z)
		{
			const double S = std::sqrt(1.0 + Ax.X - Ay.Y - Az.Z) * 2.0;
			Q = {S * 0.25, (Ay.X + Ax.Y) / S, (Az.X + Ax.Z) / S, (Ay.Z - Az.Y) / S};
		}
		else if (Ay.Y > Az.Z)
		{
			const double S = std::sqrt(1.0 + Ay.Y - Ax.X - Az.Z) * 2.0;
			Q = {(Ay.X + Ax.Y) / S, S * 0.25, (Az.Y + Ay.Z) / S, (Az.X - Ax.Z) / S};
		}
		else
		{
			const double S = std::sqrt(1.0 + Az.Z - Ax.X - Ay.Y) * 2.0;
			Q = {(Az.X + Ax.Z) / S, (Az.Y + Ay.Z) / S, S * 0.25, (Ax.Y - Ay.X) / S};
		}
		return Q.Normalized();
	}
	// Looks along `Ahead` (its own -Z), its top toward `Up`.
	static Quat Look(const Vec3& Ahead, const Vec3& Up)
	{
		const Vec3 Az = -Ahead.Normalized();
		const Vec3 Ax = Cross(Up, Az).Normalized();
		return Of(Ax, Cross(Az, Ax), Az);
	}
	// Yaw about +Y (left positive), then pitch up, then roll (the right side down positive), radians.
	static Quat Turned(double Yaw, double Pitch, double Roll = 0.0)
	{
		return About({0.0, 1.0, 0.0}, Yaw) * About({1.0, 0.0, 0.0}, Pitch) * About({0.0, 0.0, 1.0}, -Roll);
	}
	// How far this turns about `Axis` (unit), radians, -pi..pi: the twist in it.
	double TwistAbout(const Vec3& Axis) const
	{
		const double P = X * Axis.X + Y * Axis.Y + Z * Axis.Z;
		double A = 2.0 * std::atan2(P, W);
		if (A > Math::Pi)
		{
			A -= Math::Tau;
		}
		else if (A < -Math::Pi)
		{
			A += Math::Tau;
		}
		return A;
	}
};

// Where something is and how it is turned. A * B is B's place, given in A, seen from outside A.
struct Place
{
	Quat Q;
	Vec3 P;

	Place operator*(const Place& O) const { return {Q * O.Q, P + Q.Turn(O.P)}; }
	Vec3 At(const Vec3& V) const { return P + Q.Turn(V); }
	Place Inverse() const
	{
		const Quat I = Q.Inverse();
		return {I, -I.Turn(P)};
	}
	Place Toward(const Place& To, double T) const { return {Q.Toward(To.Q, T), P.Lerp(To.P, T)}; }
};

} // namespace Wow
