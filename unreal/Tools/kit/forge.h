// Makes solid things out of formulas: a part is a distance to its surface (negative inside), and this
// lays a mesh on that surface, thins it to as few triangles as keep its shape, and works out where
// its creases are dark and its edges worn. Used by Tools/kit/kit.cpp (what lies about to be taken,
// what a soldier dresses his wounds with). Metres; things stand on +Y.
#pragma once

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <map>
#include <queue>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

namespace forge
{

constexpr double Pi = 3.14159265358979323846;

struct V
{
	double x = 0.0, y = 0.0, z = 0.0;
	V operator+(const V& o) const { return {x + o.x, y + o.y, z + o.z}; }
	V operator-(const V& o) const { return {x - o.x, y - o.y, z - o.z}; }
	V operator*(double s) const { return {x * s, y * s, z * s}; }
	V operator*(const V& o) const { return {x * o.x, y * o.y, z * o.z}; }
	V operator-() const { return {-x, -y, -z}; }
	double dot(const V& o) const { return x * o.x + y * o.y + z * o.z; }
	V cross(const V& o) const { return {y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x}; }
	double len() const { return std::sqrt(dot(*this)); }
	V unit() const { const double l = len(); return l > 1e-12 ? *this * (1.0 / l) : V{0.0, 1.0, 0.0}; }
};

inline double clamp(double v, double a, double b) { return v < a ? a : v > b ? b : v; }
inline double mix(double a, double b, double t) { return a + (b - a) * t; }
inline V mix(const V& a, const V& b, double t) { return a + (b - a) * t; }
inline double smooth(double a, double b, double v) { const double t = clamp((v - a) / (b - a), 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }

using Field = std::function<double(const V&)>;

// ---- Turns ----
struct Turn
{
	V x{1, 0, 0}, y{0, 1, 0}, z{0, 0, 1};   // where the thing's own axes point
	static Turn about(const V& axis, double degrees)
	{
		const double a = degrees * Pi / 180.0, c = std::cos(a), s = std::sin(a);
		const V k = axis.unit();
		const auto r = [&](const V& v) { return v * c + k.cross(v) * s + k * (k.dot(v) * (1.0 - c)); };
		return {r({1, 0, 0}), r({0, 1, 0}), r({0, 0, 1})};
	}
	V out(const V& v) const { return x * v.x + y * v.y + z * v.z; }
	V in(const V& v) const { return {x.dot(v), y.dot(v), z.dot(v)}; }
	Turn operator*(const Turn& o) const { return {out(o.x), out(o.y), out(o.z)}; }
};
inline Field at(const V& p, Field f) { return [p, f](const V& q) { return f(q - p); }; }
inline Field at(const V& p, const Turn& t, Field f) { return [p, t, f](const V& q) { return f(t.in(q - p)); }; }

// ---- Shapes ----
inline double box(const V& p, const V& half, double round = 0.0)
{
	const V q{std::fabs(p.x) - half.x + round, std::fabs(p.y) - half.y + round, std::fabs(p.z) - half.z + round};
	const V o{std::max(q.x, 0.0), std::max(q.y, 0.0), std::max(q.z, 0.0)};
	return o.len() + std::min(std::max(q.x, std::max(q.y, q.z)), 0.0) - round;
}
inline double rect(double x, double y, double hx, double hy, double round = 0.0)
{
	const double qx = std::fabs(x) - hx + round, qy = std::fabs(y) - hy + round;
	return std::hypot(std::max(qx, 0.0), std::max(qy, 0.0)) + std::min(std::max(qx, qy), 0.0) - round;
}
// Standing on Y, `h` half its height.
inline double cyl(const V& p, double r, double h, double round = 0.0)
{
	const double dx = std::hypot(p.x, p.z) - r + round, dy = std::fabs(p.y) - h + round;
	return std::min(std::max(dx, dy), 0.0) + std::hypot(std::max(dx, 0.0), std::max(dy, 0.0)) - round;
}
inline double capsule(const V& p, const V& a, const V& b, double r)
{
	const V pa = p - a, ba = b - a;
	const double h = clamp(pa.dot(ba) / std::max(ba.dot(ba), 1e-12), 0.0, 1.0);
	return (pa - ba * h).len() - r;
}
inline double ellipsoid(const V& p, const V& r)
{
	const V a{p.x / r.x, p.y / r.y, p.z / r.z}, b{p.x / (r.x * r.x), p.y / (r.y * r.y), p.z / (r.z * r.z)};
	const double k0 = a.len(), k1 = b.len();
	return k1 < 1e-9 ? -std::min(r.x, std::min(r.y, r.z)) : k0 * (k0 - 1.0) / k1;
}
inline double torus(const V& p, double R, double r) { return std::hypot(std::hypot(p.x, p.z) - R, p.y) - r; }
// Turned on Y from its outline: points (radius, height), closed on the axis; `round` softens it.
inline Field lathe(std::vector<std::array<double, 2>> line, double round = 0.0)
{
	line.insert(line.begin(), {0.0, line.front()[1]});
	line.push_back({0.0, line.back()[1]});
	return [line, round](const V& p)
	{
		const double r = std::hypot(p.x, p.z), y = p.y;
		double d = 1e18, s = 1.0;
		const size_t n = line.size();
		for (size_t i = 0, j = n - 1; i < n; j = i++)
		{
			const double ex = line[j][0] - line[i][0], ey = line[j][1] - line[i][1];
			const double wx = r - line[i][0], wy = y - line[i][1];
			const double t = clamp((wx * ex + wy * ey) / std::max(ex * ex + ey * ey, 1e-18), 0.0, 1.0);
			// (The closing line up the axis is no surface.)
			if (!(line[i][0] < 1e-9 && line[j][0] < 1e-9))
			{
				d = std::min(d, std::hypot(wx - ex * t, wy - ey * t));
			}
			const bool a = y >= line[i][1], b = y < line[j][1], c = ex * wy > ey * wx;
			if ((a && b && c) || (!a && !b && !c))
			{
				s = -s;
			}
		}
		return s * d - round;
	};
}
inline double join(double a, double b, double k)
{
	const double h = std::max(k - std::fabs(a - b), 0.0) / k;
	return std::min(a, b) - h * h * k * 0.25;
}
inline double cut(double a, double b, double k)   // a without b, the edge eased
{
	const double h = std::max(k - std::fabs(-b - a), 0.0) / k;
	return std::max(a, -b) + h * h * k * 0.25;
}
inline double both(double a, double b, double k)
{
	const double h = std::max(k - std::fabs(a - b), 0.0) / k;
	return std::max(a, b) + h * h * k * 0.25;
}

// ---- Roughness of the hand and of cloth ----
inline double hash(int x, int y, int z)
{
	uint32_t h = static_cast<uint32_t>(x) * 374761393u + static_cast<uint32_t>(y) * 668265263u + static_cast<uint32_t>(z) * 2147483647u;
	h = (h ^ (h >> 13)) * 1274126177u;
	h ^= h >> 16;
	h = h * 2654435761u;
	h ^= h >> 15;
	return static_cast<double>(h & 0xffffffu) / 8388607.5 - 1.0;
}
inline double noise(const V& p)   // about -1 .. 1, lumps one apart
{
	const double fx = std::floor(p.x), fy = std::floor(p.y), fz = std::floor(p.z);
	const int ix = static_cast<int>(fx), iy = static_cast<int>(fy), iz = static_cast<int>(fz);
	const auto e = [](double t) { return t * t * t * (t * (t * 6.0 - 15.0) + 10.0); };
	const double u = e(p.x - fx), v = e(p.y - fy), w = e(p.z - fz);
	const auto h = [&](int a, int b, int c) { return hash(ix + a, iy + b, iz + c); };
	return mix(mix(mix(h(0, 0, 0), h(1, 0, 0), u), mix(h(0, 1, 0), h(1, 1, 0), u), v),
		mix(mix(h(0, 0, 1), h(1, 0, 1), u), mix(h(0, 1, 1), h(1, 1, 1), u), v), w);
}
inline double rough(const V& p, int octaves)
{
	double a = 0.0, k = 0.5, f = 1.0;
	for (int i = 0; i < octaves; ++i, k *= 0.5, f *= 2.03)
	{
		a += k * noise(p * f + V{i * 17.3, i * 5.1, i * 9.7});
	}
	return a;
}
// Folds: ridges with soft tops and sharp valleys, wandering.
inline double folds(const V& p)
{
	const double n = noise(p + V{noise(p * 0.7) * 0.8, 0.0, noise(p * 0.7 + V{9, 2, 4}) * 0.8});
	return 1.0 - std::fabs(n) * 2.0;
}

// ---- What it is made of ----
// Weave: 0 smooth, 1 nylon cloth, 2 gauze, 3 webbing, 4 grained plastic or rubber, 5 bare metal, 6 card.
struct Paint
{
	V colour{0.5, 0.5, 0.5};      // linear light
	double rough = 0.8;
	double metal = 0.0;
	double weave = 0.0;
};
inline V hue(const char* html)
{
	unsigned int c = 0;
	std::sscanf(html, "%x", &c);
	const auto lin = [](unsigned int b) { const double s = b / 255.0; return s <= 0.04045 ? s / 12.92 : std::pow((s + 0.055) / 1.055, 2.4); };
	return {lin((c >> 16) & 255u), lin((c >> 8) & 255u), lin(c & 255u)};
}

struct Part
{
	std::string name;             // the piece of the thing it belongs to: each piece is its own mesh
	Field shape;
	V lo, hi;
	double cell = 0.001;
	int most = 4000;              // triangles
	std::function<Paint(const V&, const V&)> paint;
};

struct Mesh
{
	std::vector<V> p, n;
	std::vector<Paint> c;
	std::vector<std::array<double, 2>> uv;   // (what the material needs along a thing: a bandage's length)
	std::vector<double> shade, edge;
	std::vector<std::array<int, 3>> t;
	void add(const Mesh& m)
	{
		const int from = static_cast<int>(p.size());
		p.insert(p.end(), m.p.begin(), m.p.end());
		n.insert(n.end(), m.n.begin(), m.n.end());
		c.insert(c.end(), m.c.begin(), m.c.end());
		uv.insert(uv.end(), m.uv.begin(), m.uv.end());
		shade.insert(shade.end(), m.shade.begin(), m.shade.end());
		edge.insert(edge.end(), m.edge.begin(), m.edge.end());
		for (const auto& k : m.t)
		{
			t.push_back({k[0] + from, k[1] + from, k[2] + from});
		}
	}
};

template <typename F>
void each(int count, const F& f)
{
	std::atomic<int> next{0};
	std::vector<std::thread> pool;
	const unsigned int hands = std::max(2u, std::thread::hardware_concurrency() - 4u);
	for (unsigned int i = 0; i < hands; ++i)
	{
		pool.emplace_back([&]
		{
			for (int k = next++; k < count; k = next++)
			{
				f(k);
			}
		});
	}
	for (std::thread& t : pool)
	{
		t.join();
	}
}

inline V slope(const Field& f, const V& p, double e)
{
	// (Four corners of a box: fewer askings than two for each axis.)
	const V a{1, -1, -1}, b{-1, -1, 1}, c{-1, 1, -1}, d{1, 1, 1};
	return (a * f(p + a * e) + b * f(p + b * e) + c * f(p + c * e) + d * f(p + d * e)).unit();
}

// The surface as a net of small faces, its corners drawn to where the planes about them meet (so an
// edge stays an edge).
inline void net(const Part& part, std::vector<V>& verts, std::vector<std::array<int, 3>>& tris)
{
	const double s = part.cell;
	const V lo = part.lo - V{s * 2, s * 2, s * 2};
	const int nx = static_cast<int>((part.hi.x - lo.x) / s) + 4, ny = static_cast<int>((part.hi.y - lo.y) / s) + 4, nz = static_cast<int>((part.hi.z - lo.z) / s) + 4;
	const auto id = [&](int x, int y, int z) { return (static_cast<size_t>(z) * static_cast<size_t>(ny) + static_cast<size_t>(y)) * static_cast<size_t>(nx) + static_cast<size_t>(x); };
	const auto pos = [&](int x, int y, int z) { return lo + V{x * s, y * s, z * s}; };
	std::vector<float> d(static_cast<size_t>(nx) * static_cast<size_t>(ny) * static_cast<size_t>(nz), 1.f);
	constexpr int B = 6;
	const int bz = (nz + B - 1) / B;
	each(bz, [&](int kb)
	{
		for (int yb = 0; yb < ny; yb += B)
		{
			for (int xb = 0; xb < nx; xb += B)
			{
				const int zb = kb * B;
				const double c = part.shape(pos(xb, yb, zb) + V{1, 1, 1} * (s * (B - 1) * 0.5));
				const bool bFar = std::fabs(c) > s * B * 1.6;
				for (int z = zb; z < std::min(zb + B, nz); ++z)
				{
					for (int y = yb; y < std::min(yb + B, ny); ++y)
					{
						for (int x = xb; x < std::min(xb + B, nx); ++x)
						{
							d[id(x, y, z)] = static_cast<float>(bFar ? c : part.shape(pos(x, y, z)));
						}
					}
				}
			}
		}
	});
	std::vector<int> own(d.size(), -1);
	std::vector<std::array<int, 3>> cells;
	for (int z = 0; z + 1 < nz; ++z)
	{
		for (int y = 0; y + 1 < ny; ++y)
		{
			for (int x = 0; x + 1 < nx; ++x)
			{
				int in = 0;
				for (int k = 0; k < 8; ++k)
				{
					in += d[id(x + (k & 1), y + ((k >> 1) & 1), z + (k >> 2))] < 0.f ? 1 : 0;
				}
				if (in > 0 && in < 8)
				{
					own[id(x, y, z)] = static_cast<int>(cells.size());
					cells.push_back({x, y, z});
				}
			}
		}
	}
	verts.resize(cells.size());
	each(static_cast<int>(cells.size() / 512 + 1), [&](int chunk)
	{
		for (size_t i = static_cast<size_t>(chunk) * 512; i < std::min(cells.size(), static_cast<size_t>(chunk + 1) * 512); ++i)
		{
			const auto [x, y, z] = cells[i];
			std::vector<std::pair<V, V>> hits;
			V sum;
			for (int a = 0; a < 3; ++a)
			{
				for (int k = 0; k < 4; ++k)
				{
					int c0[3] = {x, y, z};
					c0[(a + 1) % 3] += k & 1;
					c0[(a + 2) % 3] += k >> 1;
					int c1[3] = {c0[0], c0[1], c0[2]};
					++c1[a];
					const double d0 = d[id(c0[0], c0[1], c0[2])], d1 = d[id(c1[0], c1[1], c1[2])];
					if ((d0 < 0.0) == (d1 < 0.0))
					{
						continue;
					}
					V p0 = pos(c0[0], c0[1], c0[2]), p1 = pos(c1[0], c1[1], c1[2]);
					double e0 = d0, e1 = d1;
					V m = mix(p0, p1, e0 / (e0 - e1));
					for (int r = 0; r < 3; ++r)
					{
						const double em = part.shape(m);
						if ((em < 0.0) == (e0 < 0.0))
						{
							p0 = m;
							e0 = em;
						}
						else
						{
							p1 = m;
							e1 = em;
						}
						m = std::fabs(e0 - e1) > 1e-15 ? mix(p0, p1, clamp(e0 / (e0 - e1), 0.02, 0.98)) : m;
					}
					hits.push_back({m, slope(part.shape, m, s * 0.15)});
					sum = sum + m;
				}
			}
			V p = hits.empty() ? pos(x, y, z) : sum * (1.0 / static_cast<double>(hits.size()));
			const V mid = p;
			for (int r = 0; r < 14 && !hits.empty(); ++r)
			{
				V go;
				for (const auto& [q, n] : hits)
				{
					go = go - n * n.dot(p - q);
				}
				p = p + go * (1.0 / static_cast<double>(hits.size())) * 1.4;
			}
			const V off = p - mid;
			verts[i] = off.len() > s ? mid + off * (s / off.len()) : p;
		}
	});
	const auto quad = [&](int a, int b, int c, int e, bool flip)
	{
		if (a < 0 || b < 0 || c < 0 || e < 0)
		{
			return;
		}
		const size_t A = static_cast<size_t>(a), B_ = static_cast<size_t>(b), C = static_cast<size_t>(c), E = static_cast<size_t>(e);
		const bool bShort = (verts[A] - verts[C]).len() <= (verts[B_] - verts[E]).len();
		const std::array<int, 3> t0 = bShort ? std::array<int, 3>{a, b, c} : std::array<int, 3>{a, b, e};
		const std::array<int, 3> t1 = bShort ? std::array<int, 3>{a, c, e} : std::array<int, 3>{b, c, e};
		for (const auto& t : {t0, t1})
		{
			tris.push_back(flip ? std::array<int, 3>{t[0], t[2], t[1]} : t);
		}
	};
	for (int z = 1; z + 1 < nz; ++z)
	{
		for (int y = 1; y + 1 < ny; ++y)
		{
			for (int x = 1; x + 1 < nx; ++x)
			{
				const bool in = d[id(x, y, z)] < 0.f;
				if (in != (d[id(x + 1, y, z)] < 0.f))
				{
					quad(own[id(x, y - 1, z - 1)], own[id(x, y, z - 1)], own[id(x, y, z)], own[id(x, y - 1, z)], !in);
				}
				if (in != (d[id(x, y + 1, z)] < 0.f))
				{
					quad(own[id(x - 1, y, z - 1)], own[id(x - 1, y, z)], own[id(x, y, z)], own[id(x, y, z - 1)], !in);
				}
				if (in != (d[id(x, y, z + 1)] < 0.f))
				{
					quad(own[id(x - 1, y - 1, z)], own[id(x, y - 1, z)], own[id(x, y, z)], own[id(x - 1, y, z)], !in);
				}
			}
		}
	}
}

// Fewer triangles: the edge whose going changes the shape least goes first (Garland and Heckbert).
inline void thin(std::vector<V>& v, std::vector<std::array<int, 3>>& t, int most)
{
	struct Q
	{
		double a[10] = {};
		void plane(const V& n, double d, double w)
		{
			const double q[10] = {n.x * n.x, n.x * n.y, n.x * n.z, n.x * d, n.y * n.y, n.y * n.z, n.y * d, n.z * n.z, n.z * d, d * d};
			for (int i = 0; i < 10; ++i)
			{
				a[i] += q[i] * w;
			}
		}
		void operator+=(const Q& o)
		{
			for (int i = 0; i < 10; ++i)
			{
				a[i] += o.a[i];
			}
		}
		double at(const V& p) const
		{
			return a[0] * p.x * p.x + 2 * a[1] * p.x * p.y + 2 * a[2] * p.x * p.z + 2 * a[3] * p.x + a[4] * p.y * p.y + 2 * a[5] * p.y * p.z + 2 * a[6] * p.y + a[7] * p.z * p.z + 2 * a[8] * p.z + a[9];
		}
	};
	const size_t nv = v.size();
	std::vector<Q> q(nv);
	std::vector<std::vector<int>> of(nv);
	std::vector<char> gone(t.size(), 0), dead(nv, 0);
	std::vector<int> stamp(nv, 0);
	for (size_t i = 0; i < t.size(); ++i)
	{
		const auto& k = t[i];
		const V n = (v[static_cast<size_t>(k[1])] - v[static_cast<size_t>(k[0])]).cross(v[static_cast<size_t>(k[2])] - v[static_cast<size_t>(k[0])]);
		const double area = n.len();
		const V u = n.unit();
		for (int c : k)
		{
			q[static_cast<size_t>(c)].plane(u, -u.dot(v[static_cast<size_t>(k[0])]), area);
			of[static_cast<size_t>(c)].push_back(static_cast<int>(i));
		}
	}
	struct E
	{
		double cost;
		int a, b, sa, sb;
		V p;
		bool operator<(const E& o) const { return cost > o.cost; }
	};
	std::priority_queue<E> heap;
	const auto offer = [&](int a, int b)
	{
		Q s = q[static_cast<size_t>(a)];
		s += q[static_cast<size_t>(b)];
		const V A = v[static_cast<size_t>(a)], B = v[static_cast<size_t>(b)], M = (A + B) * 0.5;
		V best = M;
		double cost = s.at(M);
		for (const V& p : {A, B})
		{
			if (const double c = s.at(p); c < cost)
			{
				cost = c;
				best = p;
			}
		}
		const double* m = s.a;
		const double c00 = m[4] * m[7] - m[5] * m[5], c01 = m[2] * m[5] - m[1] * m[7], c02 = m[1] * m[5] - m[2] * m[4];
		const double det = m[0] * c00 + m[1] * c01 + m[2] * c02;
		if (std::fabs(det) > 1e-14 * std::pow(std::fabs(m[0]) + std::fabs(m[4]) + std::fabs(m[7]), 3.0))
		{
			const double c11 = m[0] * m[7] - m[2] * m[2], c12 = m[1] * m[2] - m[0] * m[5], c22 = m[0] * m[4] - m[1] * m[1];
			const V p{-(c00 * m[3] + c01 * m[6] + c02 * m[8]) / det, -(c01 * m[3] + c11 * m[6] + c12 * m[8]) / det, -(c02 * m[3] + c12 * m[6] + c22 * m[8]) / det};
			if ((p - M).len() < (A - B).len() * 1.5)
			{
				if (const double c = s.at(p); c < cost)
				{
					cost = c;
					best = p;
				}
			}
		}
		// (A little for its length: flat ground keeps well-shaped triangles.)
		heap.push({cost + 1e-13 * (A - B).dot(A - B), a, b, stamp[static_cast<size_t>(a)], stamp[static_cast<size_t>(b)], best});
	};
	for (const auto& k : t)
	{
		for (int i = 0; i < 3; ++i)
		{
			if (k[static_cast<size_t>(i)] < k[static_cast<size_t>((i + 1) % 3)])
			{
				offer(k[static_cast<size_t>(i)], k[static_cast<size_t>((i + 1) % 3)]);
			}
		}
	}
	int left = static_cast<int>(t.size());
	while (left > most && !heap.empty())
	{
		const E e = heap.top();
		heap.pop();
		const size_t a = static_cast<size_t>(e.a), b = static_cast<size_t>(e.b);
		if (dead[a] || dead[b] || stamp[a] != e.sa || stamp[b] != e.sb)
		{
			continue;
		}
		// No face may turn over, nor two sheets be sewn together.
		bool bFine = true;
		std::vector<int> ring[2];
		for (int w = 0; w < 2 && bFine; ++w)
		{
			const int me = w ? e.b : e.a, other = w ? e.a : e.b;
			for (int i : of[static_cast<size_t>(me)])
			{
				if (gone[static_cast<size_t>(i)])
				{
					continue;
				}
				const auto& k = t[static_cast<size_t>(i)];
				bool bShared = false;
				for (int c : k)
				{
					bShared = bShared || c == other;
					if (c != me && c != other)
					{
						ring[w].push_back(c);
					}
				}
				if (bShared)
				{
					continue;
				}
				V o[3], n[3];
				for (size_t c = 0; c < 3; ++c)
				{
					o[c] = v[static_cast<size_t>(k[c])];
					n[c] = k[c] == me ? e.p : o[c];
				}
				const V no = (o[1] - o[0]).cross(o[2] - o[0]), nn = (n[1] - n[0]).cross(n[2] - n[0]);
				if (nn.len() < 1e-14 || no.unit().dot(nn.unit()) < 0.3)
				{
					bFine = false;
					break;
				}
			}
			std::sort(ring[w].begin(), ring[w].end());
			ring[w].erase(std::unique(ring[w].begin(), ring[w].end()), ring[w].end());
		}
		if (bFine)
		{
			std::vector<int> shared;
			std::set_intersection(ring[0].begin(), ring[0].end(), ring[1].begin(), ring[1].end(), std::back_inserter(shared));
			bFine = shared.size() <= 2;
		}
		if (!bFine)
		{
			continue;
		}
		v[a] = e.p;
		q[a] += q[b];
		dead[b] = 1;
		++stamp[a];
		for (int i : of[b])
		{
			if (gone[static_cast<size_t>(i)])
			{
				continue;
			}
			auto& k = t[static_cast<size_t>(i)];
			bool bShared = false;
			for (int& c : k)
			{
				bShared = bShared || c == e.a;
			}
			if (bShared)
			{
				gone[static_cast<size_t>(i)] = 1;
				--left;
				continue;
			}
			for (int& c : k)
			{
				c = c == e.b ? e.a : c;
			}
			of[a].push_back(i);
		}
		of[a].erase(std::remove_if(of[a].begin(), of[a].end(), [&](int i) { return gone[static_cast<size_t>(i)] != 0; }), of[a].end());
		std::vector<int> near;
		for (int i : of[a])
		{
			for (int c : t[static_cast<size_t>(i)])
			{
				if (c != e.a)
				{
					near.push_back(c);
				}
			}
		}
		std::sort(near.begin(), near.end());
		near.erase(std::unique(near.begin(), near.end()), near.end());
		for (int c : near)
		{
			offer(e.a, c);
		}
	}
	std::vector<int> now(nv, -1);
	std::vector<V> kept;
	std::vector<std::array<int, 3>> out;
	for (size_t i = 0; i < t.size(); ++i)
	{
		if (gone[i])
		{
			continue;
		}
		std::array<int, 3> k = t[i];
		for (int& c : k)
		{
			int& w = now[static_cast<size_t>(c)];
			if (w < 0)
			{
				w = static_cast<int>(kept.size());
				kept.push_back(v[static_cast<size_t>(c)]);
			}
			c = w;
		}
		out.push_back(k);
	}
	v.swap(kept);
	t.swap(out);
}

// How dark each point is for what stands round it, and how much of an edge it is (-1 a crease .. 1).
inline void shade(Mesh& m, const Field& whole, double reach)
{
	m.shade.assign(m.p.size(), 1.0);
	m.edge.assign(m.p.size(), 0.0);
	each(static_cast<int>(m.p.size() / 256 + 1), [&](int chunk)
	{
		for (size_t i = static_cast<size_t>(chunk) * 256; i < std::min(m.p.size(), static_cast<size_t>(chunk + 1) * 256); ++i)
		{
			const V n = m.n[i], a = (std::fabs(n.x) < 0.8 ? V{1, 0, 0} : V{0, 0, 1}).cross(n).unit(), b = n.cross(a);
			constexpr int Ways = 28;
			double dark = 0.0;
			for (int k = 0; k < Ways; ++k)
			{
				const double u = (k + 0.5) / Ways, f = k * 2.399963;
				const double r = std::sqrt(u), h = std::sqrt(1.0 - u);
				const V way = (a * (r * std::cos(f)) + b * (r * std::sin(f)) + n * h).unit();
				double go = reach * 0.02;
				while (go < reach)
				{
					const double d = whole(m.p[i] + n * (reach * 0.006) + way * go);
					if (d < reach * 0.002)
					{
						dark += 1.0 - go / reach;
						break;
					}
					go += std::max(d, reach * 0.01);
				}
			}
			m.shade[i] = clamp(1.0 - dark / Ways * 1.05, 0.0, 1.0);
			const double h = reach * 0.05;
			double e = 0.0;
			for (const V& w : {a, a * -1.0, b, b * -1.0})
			{
				e += whole(m.p[i] + w * h);
			}
			m.edge[i] = clamp(e / (4.0 * h) * 3.0, -1.0, 1.0);
		}
	});
}

// Every part of a thing, by the piece it belongs to.
inline std::map<std::string, Mesh> forge(const std::vector<Part>& parts, double reach, double sink = 0.0)
{
	std::map<std::string, Mesh> out;
	const Field whole = [&parts, sink](const V& p)
	{
		double d = sink != 0.0 ? p.y - sink : 1e9;   // (the ground it lies on)
		for (const Part& s : parts)
		{
			const V o{std::max(std::max(s.lo.x - p.x, p.x - s.hi.x), 0.0), std::max(std::max(s.lo.y - p.y, p.y - s.hi.y), 0.0), std::max(std::max(s.lo.z - p.z, p.z - s.hi.z), 0.0)};
			const double far = o.len();
			d = std::min(d, far > 0.02 ? far : s.shape(p));
		}
		return d;
	};
	for (const Part& s : parts)
	{
		Mesh m;
		net(s, m.p, m.t);
		const size_t was = m.t.size();
		thin(m.p, m.t, s.most);
		m.n.resize(m.p.size());
		m.c.resize(m.p.size());
		m.uv.assign(m.p.size(), {0.0, 0.0});
		for (size_t i = 0; i < m.p.size(); ++i)
		{
			m.n[i] = slope(s.shape, m.p[i], s.cell * 0.6);
			m.c[i] = s.paint(m.p[i], m.n[i]);
		}
		shade(m, whole, reach);
		std::printf("    %-10s %7zu -> %6zu triangles\n", s.name.c_str(), was, m.t.size());
		out[s.name].add(m);
	}
	return out;
}

// <file>: "WKIT", how many corners and triangles, then for each corner place, normal (float32 x3 each),
// colour and shade (float32 x4), its uv, rough and metal, weave and edge (float32 x2 each); the triangles (int32 x3).
inline void write(const Mesh& m, const std::string& path)
{
	std::FILE* f = std::fopen(path.c_str(), "wb");
	if (!f)
	{
		std::printf("cannot write %s\n", path.c_str());
		std::exit(1);
	}
	const int32_t head[3] = {0x54494B57, static_cast<int32_t>(m.p.size()), static_cast<int32_t>(m.t.size())};
	std::fwrite(head, 4, 3, f);
	for (size_t i = 0; i < m.p.size(); ++i)
	{
		const float v[16] = {static_cast<float>(m.p[i].x), static_cast<float>(m.p[i].y), static_cast<float>(m.p[i].z),
			static_cast<float>(m.n[i].x), static_cast<float>(m.n[i].y), static_cast<float>(m.n[i].z),
			static_cast<float>(m.c[i].colour.x), static_cast<float>(m.c[i].colour.y), static_cast<float>(m.c[i].colour.z), static_cast<float>(m.shade[i]),
			static_cast<float>(m.uv[i][0]), static_cast<float>(m.uv[i][1]), static_cast<float>(m.c[i].rough), static_cast<float>(m.c[i].metal),
			static_cast<float>(m.c[i].weave), static_cast<float>(m.edge[i])};
		std::fwrite(v, 4, 16, f);
	}
	for (const auto& t : m.t)
	{
		const int32_t k[3] = {t[0], t[1], t[2]};
		std::fwrite(k, 4, 3, f);
	}
	std::fclose(f);
}

} // namespace forge
