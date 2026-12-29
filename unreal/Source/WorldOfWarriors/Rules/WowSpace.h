// World of Warriors: turns and places in space (standard C++ only), for what is drawn: the player's
// arms and the weapon in them (WowArms), the bodies' bones (WowPose) and the tool that closes the
// fingers on the weapon (Tools/grips).
// Axes as WowMath.h: X right, Y up, -Z ahead, metres.
#pragma once

#include "WowMath.h"

namespace Wow
{

inline Vec3 Cross(const Vec3& A, const Vec3& B)
{
	return {A.Y * B.Z - A.Z * B.Y, A.Z * B.X - A.X * B.Z, A.X * B.Y - A.Y * B.X};
}

// A turn (a unit quaternion).
struct Quat
{
	double X = 0.0;
	double Y = 0.0;
	double Z = 0.0;
	double W = 1.0;

	static Quat About(const Vec3& Axis, double Radians)
	{
		const Vec3 A = Axis.Normalized();
		const double S = std::sin(Radians * 0.5);
		return {A.X * S, A.Y * S, A.Z * S, std::cos(Radians * 0.5)};
	}
	// Pitch about X, yaw about Y, roll about Z, applied in the order roll, pitch, yaw (Godot's
	// Basis.from_euler: the numbers of the Godot view model are read as they are).
	static Quat Euler(const Vec3& R)
	{
		return About({0.0, 1.0, 0.0}, R.Y) * About({1.0, 0.0, 0.0}, R.X) * About({0.0, 0.0, 1.0}, R.Z);
	}
	// The turn whose axes are X, Y and Z (each of unit length, square to one another).
	static Quat Axes(const Vec3& AX, const Vec3& AY, const Vec3& AZ)
	{
		const double T = AX.X + AY.Y + AZ.Z;
		Quat Q;
		if (T > 0.0)
		{
			const double S = std::sqrt(T + 1.0) * 2.0;
			Q = {(AY.Z - AZ.Y) / S, (AZ.X - AX.Z) / S, (AX.Y - AY.X) / S, 0.25 * S};
		}
		else if (AX.X > AY.Y && AX.X > AZ.Z)
		{
			const double S = std::sqrt(1.0 + AX.X - AY.Y - AZ.Z) * 2.0;
			Q = {0.25 * S, (AY.X + AX.Y) / S, (AZ.X + AX.Z) / S, (AY.Z - AZ.Y) / S};
		}
		else if (AY.Y > AZ.Z)
		{
			const double S = std::sqrt(1.0 + AY.Y - AX.X - AZ.Z) * 2.0;
			Q = {(AY.X + AX.Y) / S, 0.25 * S, (AZ.Y + AY.Z) / S, (AZ.X - AX.Z) / S};
		}
		else
		{
			const double S = std::sqrt(1.0 + AZ.Z - AX.X - AY.Y) * 2.0;
			Q = {(AZ.X + AX.Z) / S, (AZ.Y + AY.Z) / S, 0.25 * S, (AX.Y - AY.X) / S};
		}
		return Q.Unit();
	}
	// Y along `Along`, X as near `Toward` as it can be.
	static Quat Facing(const Vec3& Along, const Vec3& Toward)
	{
		const Vec3 Y = Along.Normalized();
		const Vec3 X = (Toward - Y * Toward.Dot(Y)).Normalized();
		return Axes(X, Y, Cross(X, Y));
	}
	// The shortest turn from one direction to another.
	static Quat Between(const Vec3& From, const Vec3& To)
	{
		const Vec3 A = From.Normalized();
		const Vec3 B = To.Normalized();
		const double D = A.Dot(B);
		if (D < -0.999999)
		{
			const Vec3 Side = std::fabs(A.X) < 0.9 ? Cross(A, {1.0, 0.0, 0.0}) : Cross(A, {0.0, 1.0, 0.0});
			return About(Side, Math::Pi);
		}
		const Vec3 C = Cross(A, B);
		return Quat{C.X, C.Y, C.Z, 1.0 + D}.Unit();
	}

	Quat Unit() const
	{
		const double L = std::sqrt(X * X + Y * Y + Z * Z + W * W);
		return L > 0.0 ? Quat{X / L, Y / L, Z / L, W / L} : Quat{};
	}
	Quat Back() const { return {-X, -Y, -Z, W}; }
	Quat operator*(const Quat& O) const
	{
		return {W * O.X + X * O.W + Y * O.Z - Z * O.Y, W * O.Y - X * O.Z + Y * O.W + Z * O.X,
			W * O.Z + X * O.Y - Y * O.X + Z * O.W, W * O.W - X * O.X - Y * O.Y - Z * O.Z};
	}
	Vec3 operator*(const Vec3& V) const
	{
		const Vec3 U{X, Y, Z};
		const Vec3 T = Cross(U, V) * 2.0;
		return V + T * W + Cross(U, T);
	}
	Quat Slerp(const Quat& To, double T) const
	{
		double D = X * To.X + Y * To.Y + Z * To.Z + W * To.W;
		const double Sign = D < 0.0 ? -1.0 : 1.0;
		D *= Sign;
		double A = 1.0 - T;
		double B = T;
		if (D < 0.9995)
		{
			const double Th = std::acos(D);
			A = std::sin((1.0 - T) * Th) / std::sin(Th);
			B = std::sin(T * Th) / std::sin(Th);
		}
		B *= Sign;
		return Quat{X * A + To.X * B, Y * A + To.Y * B, Z * A + To.Z * B, W * A + To.W * B}.Unit();
	}
	// Only `T` of this turn.
	Quat Part(double T) const { return Quat{}.Slerp(*this, T); }

	// The same by the names the body's bones use (WowPose.h).
	Quat Inverse() const { return Back(); }
	Quat Normalized() const { return Unit(); }
	Vec3 Turn(const Vec3& V) const { return *this * V; }
	Quat Toward(const Quat& To, double T) const { return Slerp(To, T); }
	static Vec3 Cross(const Vec3& A, const Vec3& B) { return Wow::Cross(A, B); }
	static Quat Of(const Vec3& AX, const Vec3& AY, const Vec3& AZ) { return Axes(AX, AY, AZ); }
	// Looks along `Ahead` (its own -Z), its top toward `Up`.
	static Quat Look(const Vec3& Ahead, const Vec3& Up)
	{
		const Vec3 AZ = -Ahead.Normalized();
		const Vec3 AX = Wow::Cross(Up, AZ).Normalized();
		return Axes(AX, Wow::Cross(AZ, AX), AZ);
	}
	// Yaw about +Y (left positive), then pitch up, then roll (the right side down positive), radians.
	static Quat Turned(double Yaw, double Pitch, double Roll = 0.0)
	{
		return About({0.0, 1.0, 0.0}, Yaw) * About({1.0, 0.0, 0.0}, Pitch) * About({0.0, 0.0, 1.0}, -Roll);
	}
	// The part of the turn that is about `Axis` (radians, -Pi .. Pi).
	double TwistAbout(const Vec3& Axis) const
	{
		const double D = X * Axis.X + Y * Axis.Y + Z * Axis.Z;
		double A = 2.0 * std::atan2(D, W);
		A = Math::Wrap(A, -Math::Pi, Math::Pi);
		return A;
	}
};

// A place: a turn and where it is.
struct Xf
{
	Quat R;
	Vec3 P;

	Vec3 operator*(const Vec3& V) const { return R * V + P; }
	Xf operator*(const Xf& O) const { return {(R * O.R).Unit(), R * O.P + P}; }
	Xf Back() const
	{
		const Quat I = R.Back();
		return {I, I * -P};
	}
	Xf Lerp(const Xf& To, double T) const { return {R.Slerp(To.R, T), P.Lerp(To.P, T)}; }
};

} // namespace Wow
