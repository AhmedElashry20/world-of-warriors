// Vectors, turns and frames for the tailor (Tools/people). Metres, y up, a person faces +z.
#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <vector>

constexpr double PI = 3.14159265358979323846;

struct V3
{
	double x = 0, y = 0, z = 0;
	V3 operator+(const V3& b) const { return {x + b.x, y + b.y, z + b.z}; }
	V3 operator-(const V3& b) const { return {x - b.x, y - b.y, z - b.z}; }
	V3 operator*(double k) const { return {x * k, y * k, z * k}; }
	V3 operator-() const { return {-x, -y, -z}; }
	V3& operator+=(const V3& b) { x += b.x; y += b.y; z += b.z; return *this; }
	V3& operator-=(const V3& b) { x -= b.x; y -= b.y; z -= b.z; return *this; }
};
inline double dot(const V3& a, const V3& b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline V3 cross(const V3& a, const V3& b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
inline double len(const V3& a) { return std::sqrt(dot(a, a)); }
inline V3 unit(const V3& a) { const double l = len(a); return l > 1e-12 ? a * (1 / l) : V3{0, 1, 0}; }
inline V3 mix(const V3& a, const V3& b, double t) { return a + (b - a) * t; }
inline double mix(double a, double b, double t) { return a + (b - a) * t; }
inline double clamp(double v, double lo, double hi) { return v < lo ? lo : v > hi ? hi : v; }
inline double smooth(double a, double b, double v)
{
	const double t = clamp((v - a) / (b - a), 0, 1);
	return t * t * (3 - 2 * t);
}

struct Q
{
	double x = 0, y = 0, z = 0, w = 1;
	Q operator*(const Q& b) const
	{
		return {w * b.x + x * b.w + y * b.z - z * b.y, w * b.y - x * b.z + y * b.w + z * b.x, w * b.z + x * b.y - y * b.x + z * b.w, w * b.w - x * b.x - y * b.y - z * b.z};
	}
	V3 operator*(const V3& v) const
	{
		const V3 q{x, y, z};
		const V3 t = cross(q, v) * 2;
		return v + t * w + cross(q, t);
	}
};
inline Q inv(const Q& q) { return {-q.x, -q.y, -q.z, q.w}; }
inline double dot(const Q& a, const Q& b) { return a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w; }
inline Q unit(const Q& q)
{
	const double l = std::sqrt(dot(q, q));
	return l > 1e-12 ? Q{q.x / l, q.y / l, q.z / l, q.w / l} : Q{};
}
inline Q turn(const V3& axis, double angle)
{
	const V3 a = unit(axis) * std::sin(angle / 2);
	return {a.x, a.y, a.z, std::cos(angle / 2)};
}
inline Q slerp(Q a, Q b, double t)
{
	double d = dot(a, b);
	if (d < 0)
	{
		b = {-b.x, -b.y, -b.z, -b.w};
		d = -d;
	}
	if (d > 0.9995)
	{
		return unit(Q{mix(a.x, b.x, t), mix(a.y, b.y, t), mix(a.z, b.z, t), mix(a.w, b.w, t)});
	}
	const double th = std::acos(clamp(d, -1, 1));
	const double p = std::sin((1 - t) * th) / std::sin(th), r = std::sin(t * th) / std::sin(th);
	return {a.x * p + b.x * r, a.y * p + b.y * r, a.z * p + b.z * r, a.w * p + b.w * r};
}
// The shortest turn from one direction to another.
inline Q between(const V3& a, const V3& b)
{
	const V3 u = unit(a), v = unit(b);
	const double d = dot(u, v);
	if (d < -0.99999)
	{
		return turn(std::abs(u.x) < 0.9 ? cross(u, {1, 0, 0}) : cross(u, {0, 1, 0}), PI);
	}
	const V3 c = cross(u, v);
	return unit(Q{c.x, c.y, c.z, 1 + d});
}

// Three axes and a place: a bone's frame, or how it moves what hangs on it.
struct M34
{
	V3 x{1, 0, 0}, y{0, 1, 0}, z{0, 0, 1}, o{};
	V3 operator*(const V3& v) const { return x * v.x + y * v.y + z * v.z + o; }
	V3 way(const V3& v) const { return x * v.x + y * v.y + z * v.z; }
	M34 operator*(const M34& b) const { return {way(b.x), way(b.y), way(b.z), *this * b.o}; }
};
inline M34 frame(const Q& q, const V3& o) { return {q * V3{1, 0, 0}, q * V3{0, 1, 0}, q * V3{0, 0, 1}, o}; }
inline M34 inv(const M34& m)
{
	const V3 a = cross(m.y, m.z), b = cross(m.z, m.x), c = cross(m.x, m.y);
	const double d = 1 / dot(m.x, a);
	M34 r;
	r.x = {a.x * d, b.x * d, c.x * d};
	r.y = {a.y * d, b.y * d, c.y * d};
	r.z = {a.z * d, b.z * d, c.z * d};
	r.o = -(r.way(m.o));
	return r;
}
inline Q turnOf(const M34& m)
{
	const V3 x = unit(m.x), z = unit(cross(x, m.y)), y = cross(z, x);
	const double t = x.x + y.y + z.z;
	Q q;
	if (t > 0)
	{
		const double s = std::sqrt(t + 1) * 2;
		q = {(y.z - z.y) / s, (z.x - x.z) / s, (x.y - y.x) / s, s / 4};
	}
	else if (x.x > y.y && x.x > z.z)
	{
		const double s = std::sqrt(1 + x.x - y.y - z.z) * 2;
		q = {s / 4, (y.x + x.y) / s, (z.x + x.z) / s, (y.z - z.y) / s};
	}
	else if (y.y > z.z)
	{
		const double s = std::sqrt(1 + y.y - x.x - z.z) * 2;
		q = {(y.x + x.y) / s, s / 4, (z.y + y.z) / s, (z.x - x.z) / s};
	}
	else
	{
		const double s = std::sqrt(1 + z.z - x.x - y.y) * 2;
		q = {(z.x + x.z) / s, (z.y + y.z) / s, s / 4, (x.y - y.x) / s};
	}
	return unit(q);
}

// The same numbers every time.
struct Dice
{
	uint64_t s;
	explicit Dice(uint64_t seed) : s(seed * 0x9E3779B97F4A7C15ull + 0x632BE59BD9B4E019ull) {}
	double next()
	{
		s += 0x9E3779B97F4A7C15ull;
		uint64_t z = s;
		z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ull;
		z = (z ^ (z >> 27)) * 0x94D049BB133111EBull;
		return static_cast<double>((z ^ (z >> 31)) >> 11) / 9007199254740992.0;
	}
	double in(double a, double b) { return a + (b - a) * next(); }
};
