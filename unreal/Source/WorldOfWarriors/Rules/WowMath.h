// World of Warriors: the small vector maths the rules need (standard C++ only).
// Axes as the Godot test bed: Y up, -Z is "ahead" at yaw 0; yaw turns about +Y. The Unreal
// adapter converts (Unreal: Z up, X ahead, centimetres) at the boundary, nowhere else.
#pragma once

#include <cmath>
#include <cstdint>
#include <string>

namespace Wow
{

struct Vec2
{
	double X = 0.0;
	double Y = 0.0;

	Vec2 operator+(const Vec2& O) const { return {X + O.X, Y + O.Y}; }
	Vec2 operator-(const Vec2& O) const { return {X - O.X, Y - O.Y}; }
	Vec2 operator*(double S) const { return {X * S, Y * S}; }
	double Length() const { return std::hypot(X, Y); }
};

struct Vec3
{
	double X = 0.0;
	double Y = 0.0;
	double Z = 0.0;

	Vec3 operator+(const Vec3& O) const { return {X + O.X, Y + O.Y, Z + O.Z}; }
	Vec3 operator-(const Vec3& O) const { return {X - O.X, Y - O.Y, Z - O.Z}; }
	Vec3 operator-() const { return {-X, -Y, -Z}; }
	Vec3 operator*(double S) const { return {X * S, Y * S, Z * S}; }
	Vec3& operator+=(const Vec3& O)
	{
		X += O.X;
		Y += O.Y;
		Z += O.Z;
		return *this;
	}
	double Dot(const Vec3& O) const { return X * O.X + Y * O.Y + Z * O.Z; }
	double Length() const { return std::sqrt(Dot(*this)); }
	Vec3 Normalized() const
	{
		const double L = Length();
		return L > 0.0 ? *this * (1.0 / L) : Vec3{};
	}
	Vec3 Lerp(const Vec3& To, double T) const { return *this + (To - *this) * T; }
	// Moves towards `To` by at most `Delta`.
	Vec3 MoveToward(const Vec3& To, double Delta) const
	{
		const Vec3 D = To - *this;
		const double L = D.Length();
		return L <= Delta || L < 1e-12 ? To : *this + D * (Delta / L);
	}
};

namespace Math
{
	constexpr double Pi = 3.14159265358979323846;
	constexpr double Tau = 2.0 * Pi;

	inline double Clamp(double V, double Lo, double Hi) { return V < Lo ? Lo : (V > Hi ? Hi : V); }
	inline double Lerp(double A, double B, double T) { return A + (B - A) * T; }
	inline double MoveToward(double From, double To, double Delta)
	{
		return std::fabs(To - From) <= Delta ? To : From + (To > From ? Delta : -Delta);
	}
	inline double Radians(double Degrees) { return Degrees * Pi / 180.0; }
	inline double Wrap(double V, double Lo, double Hi)
	{
		const double R = Hi - Lo;
		double W = std::fmod(V - Lo, R);
		if (W < 0.0)
		{
			W += R;
		}
		return Lo + W;
	}
	inline double LerpAngle(double From, double To, double T)
	{
		const double D = std::fmod(To - From, Tau);
		const double Short = std::fmod(2.0 * D, Tau) - D;
		return From + Short * T;
	}
	// `V` turned by `Yaw` about +Y (Godot's Basis(Vector3.UP, yaw) * v).
	inline Vec3 RotateYaw(const Vec3& V, double Yaw)
	{
		const double C = std::cos(Yaw);
		const double S = std::sin(Yaw);
		return {C * V.X + S * V.Z, V.Y, -S * V.X + C * V.Z};
	}
	// The unit look direction for yaw / pitch (radians): yaw 0, pitch 0 looks along -Z.
	inline Vec3 Direction(double Yaw, double Pitch)
	{
		return {-std::sin(Yaw) * std::cos(Pitch), std::sin(Pitch), -std::cos(Yaw) * std::cos(Pitch)};
	}

	// A fixed hash and random stream (SplitMix64): the same numbers on every machine and compiler,
	// so the server and the shooter's client agree on every bullet without sending them.
	inline uint64_t Mix(uint64_t X)
	{
		X += 0x9E3779B97F4A7C15ull;
		X = (X ^ (X >> 30)) * 0xBF58476D1CE4E5B9ull;
		X = (X ^ (X >> 27)) * 0x94D049BB133111EBull;
		return X ^ (X >> 31);
	}
	inline uint64_t HashString(const std::string& S)
	{
		uint64_t H = 1469598103934665603ull;  // FNV-1a
		for (const char C : S)
		{
			H = (H ^ static_cast<unsigned char>(C)) * 1099511628211ull;
		}
		return H;
	}

	struct Random
	{
		uint64_t State = 0;

		explicit Random(uint64_t Seed) : State(Seed) {}
		uint64_t Next()
		{
			State += 0x9E3779B97F4A7C15ull;
			uint64_t Z = State;
			Z = (Z ^ (Z >> 30)) * 0xBF58476D1CE4E5B9ull;
			Z = (Z ^ (Z >> 27)) * 0x94D049BB133111EBull;
			return Z ^ (Z >> 31);
		}
		// [0, 1)
		double Unit() { return static_cast<double>(Next() >> 11) * (1.0 / 9007199254740992.0); }
		double Range(double Lo, double Hi) { return Lo + (Hi - Lo) * Unit(); }
	};
}

} // namespace Wow
