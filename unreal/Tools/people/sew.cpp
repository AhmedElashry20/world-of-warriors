#include "sew.h"

#include <map>
#include <queue>
#include <unordered_map>

namespace
{
	constexpr int WAYS = 72;
	constexpr double ROW = 0.02;

	struct Hull
	{
		// How far the body reaches, by height and way round, from the middle of its slice there.
		std::vector<std::array<double, WAYS>> r;
		std::vector<V3> middle;
		double at(double y, double angle, V3& c) const
		{
			const double k = clamp(y / ROW, 0, static_cast<double>(r.size()) - 1.001);
			const size_t i = static_cast<size_t>(k);
			const double t = k - static_cast<double>(i);
			c = mix(middle[i], middle[i + 1], t);
			const double a = (angle / (2 * PI) - std::floor(angle / (2 * PI))) * WAYS;
			const size_t j = static_cast<size_t>(a) % WAYS, j1 = (j + 1) % WAYS;
			const double s = a - std::floor(a);
			return mix(mix(r[i][j], r[i][j1], s), mix(r[i + 1][j], r[i + 1][j1], s), t);
		}
	};

	Hull hullOf(const Body& b, const Skeleton& s, bool skirt)
	{
		std::vector<V3> pts;
		const int al = s.find("arm_l"), ar = s.find("arm_r"), hd = s.find("head");
		for (size_t t = 0; t < b.mesh.tri.size(); ++t)
		{
			if (b.mesh.slot[t] == HAIR)
			{
				continue;
			}
			V3 c[3];
			double off = 0;
			for (size_t i = 0; i < 3; ++i)
			{
				const size_t v = static_cast<size_t>(b.mesh.tri[t][i]);
				c[i] = b.mesh.p[v];
				for (size_t k = 0; k < 4; ++k)
				{
					const int bone = b.mesh.hold[v].bone[k];
					off += s.under(bone, "arm_l") || s.under(bone, "arm_r") || bone == hd ? b.mesh.hold[v].share[k] / 3 : 0;
				}
			}
			(void)al;
			(void)ar;
			if (off > 0.35)
			{
				continue;
			}
			// (Its faces filled with points: the avatar's own are too far apart for a slice.)
			const int n = 1 + static_cast<int>(std::max({len(c[1] - c[0]), len(c[2] - c[0]), len(c[2] - c[1])}) / 0.012);
			for (int i = 0; i <= n; ++i)
			{
				for (int j = 0; j <= n - i; ++j)
				{
					pts.push_back(c[0] + (c[1] - c[0]) * (static_cast<double>(i) / n) + (c[2] - c[0]) * (static_cast<double>(j) / n));
				}
			}
		}
		const int rows = static_cast<int>(1.72 / ROW);
		Hull h;
		h.r.resize(static_cast<size_t>(rows));
		h.middle.resize(static_cast<size_t>(rows));
		std::vector<std::vector<std::pair<double, double>>> slice(static_cast<size_t>(rows));
		for (const V3& p : pts)
		{
			const int k = static_cast<int>(std::lround(p.y / ROW));
			for (int i = std::max(0, k - 1); i <= std::min(rows - 1, k + 1); ++i)
			{
				slice[static_cast<size_t>(i)].push_back({p.x, p.z});
			}
		}
		for (int i = 0; i < rows; ++i)
		{
			auto& q = slice[static_cast<size_t>(i)];
			double lo = 1e9, hi = -1e9;
			for (const auto& a : q)
			{
				lo = std::min(lo, a.second);
				hi = std::max(hi, a.second);
			}
			h.middle[static_cast<size_t>(i)] = {0, i * ROW, q.empty() ? 0 : (lo + hi) / 2};
		}
		// (The middle moves gently from slice to slice; over the legs it is the hips'.)
		const size_t hip = static_cast<size_t>(0.92 / ROW);
		for (size_t i = 0; i < hip; ++i)
		{
			h.middle[i].z = h.middle[hip].z;
		}
		for (int pass = 0; pass < 6; ++pass)
		{
			for (size_t i = hip; i + 1 < h.middle.size(); ++i)
			{
				h.middle[i].z = (h.middle[i - 1].z + h.middle[i].z + h.middle[i + 1].z) / 3;
			}
		}
		for (size_t i = 0; i < h.r.size(); ++i)
		{
			// The slice's hull as a string round it: at each way, how far along it the furthest line stands.
			auto& q = slice[i];
			std::sort(q.begin(), q.end());
			std::vector<std::pair<double, double>> ring(q.size() * 2 + 2);
			size_t n = 0;
			const auto side = [](const auto& o, const auto& a, const auto& b) { return (a.first - o.first) * (b.second - o.second) - (a.second - o.second) * (b.first - o.first); };
			for (size_t k = 0; k < q.size(); ++k)
			{
				while (n >= 2 && side(ring[n - 2], ring[n - 1], q[k]) <= 0) --n;
				ring[n++] = q[k];
			}
			for (size_t k = q.size(), low = n + 1; k-- > 1;)
			{
				while (n >= low && side(ring[n - 2], ring[n - 1], q[k - 1]) <= 0) --n;
				ring[n++] = q[k - 1];
			}
			for (size_t w = 0; w < WAYS; ++w)
			{
				const double a = 2 * PI * static_cast<double>(w) / WAYS, dx = std::sin(a), dz = std::cos(a);
				double best = 0.02;
				for (size_t k = 0; k + 1 < n; ++k)
				{
					const double ax = ring[k].first - h.middle[i].x, az = ring[k].second - h.middle[i].z;
					const double bx = ring[k + 1].first - h.middle[i].x, bz = ring[k + 1].second - h.middle[i].z;
					const double ex = bx - ax, ez = bz - az, d = dx * ez - dz * ex;
					if (std::abs(d) < 1e-9)
					{
						continue;
					}
					const double r = (ax * ez - az * ex) / d, t = (ax * dz - az * dx) / d;
					if (r > 0 && t >= -1e-6 && t <= 1 + 1e-6)
					{
						best = std::max(best, r);
					}
				}
				h.r[i][w] = best;
			}
		}
		if (skirt)
		{
			for (size_t i = static_cast<size_t>(0.96 / ROW); i-- > 0;)
			{
				for (size_t w = 0; w < WAYS; ++w)
				{
					h.r[i][w] = std::max(h.r[i][w], h.r[i + 1][w] * 0.998);
				}
			}
		}
		// Softened: cloth does not follow every button.
		for (int pass = 0; pass < 3; ++pass)
		{
			auto old = h.r;
			for (size_t i = 1; i + 1 < h.r.size(); ++i)
			{
				for (size_t w = 0; w < WAYS; ++w)
				{
					h.r[i][w] = (old[i][w] * 2 + old[i - 1][w] + old[i + 1][w] + old[i][(w + 1) % WAYS] + old[i][(w + WAYS - 1) % WAYS]) / 6;
				}
			}
		}
		return h;
	}

	// How high the shoulders stand under each point (a slice's hull knows only how wide they are).
	struct Tops
	{
		static constexpr int N = 60;
		static constexpr double G = 0.015;
		std::array<double, static_cast<size_t>(N) * N> y{};
		double at(double x, double z) const
		{
			const double a = clamp(x / G + N / 2, 0, N - 1.001), b = clamp(z / G + N / 2, 0, N - 1.001);
			const size_t i = static_cast<size_t>(a), j = static_cast<size_t>(b);
			const double s = a - static_cast<double>(i), t = b - static_cast<double>(j);
			return mix(mix(y[j * N + i], y[j * N + i + 1], s), mix(y[(j + 1) * N + i], y[(j + 1) * N + i + 1], s), t);
		}
	};

	Tops topsOf(const Body& b, const Skeleton& s)
	{
		Tops t;
		const V3 nape = s.at("neck");
		for (size_t f = 0; f < b.mesh.tri.size(); ++f)
		{
			V3 c[3];
			double neck = 0;
			for (size_t i = 0; i < 3; ++i)
			{
				const size_t v = static_cast<size_t>(b.mesh.tri[f][i]);
				c[i] = b.mesh.p[v];
				for (size_t k = 0; k < 4; ++k)
				{
					neck += s.under(b.mesh.hold[v].bone[k], "head") ? b.mesh.hold[v].share[k] / 3 : 0;
				}
			}
			if (b.mesh.slot[f] == HAIR || neck > 0.2 || c[0].y < 1.1)
			{
				continue;
			}
			for (int i = 0; i <= 6; ++i)
			{
				for (int j = 0; j <= 6 - i; ++j)
				{
					const V3 p = c[0] + (c[1] - c[0]) * (i / 6.0) + (c[2] - c[0]) * (j / 6.0);
					if (std::hypot(p.x - nape.x, p.z - nape.z) < 0.058)
					{
						continue;
					}
					const int x = static_cast<int>(std::lround(p.x / Tops::G)) + Tops::N / 2, z = static_cast<int>(std::lround(p.z / Tops::G)) + Tops::N / 2;
					if (x >= 0 && z >= 0 && x < Tops::N && z < Tops::N)
					{
						double& y = t.y[static_cast<size_t>(z) * Tops::N + static_cast<size_t>(x)];
						y = std::max(y, p.y);
					}
				}
			}
		}
		const auto known = t.y;
		for (int pass = 0; pass < 90; ++pass)
		{
			const auto old = t.y;
			for (int j = 0; j < Tops::N; ++j)
			{
				for (int i = 0; i < Tops::N; ++i)
				{
					const size_t k = static_cast<size_t>(j) * Tops::N + static_cast<size_t>(i);
					double sum = 0, n = 0;
					for (const auto& [di, dj] : {std::pair{1, 0}, {-1, 0}, {0, 1}, {0, -1}})
					{
						const int a = i + di, d = j + dj;
						if (a >= 0 && d >= 0 && a < Tops::N && d < Tops::N && old[static_cast<size_t>(d) * Tops::N + static_cast<size_t>(a)] > 0)
						{
							sum += old[static_cast<size_t>(d) * Tops::N + static_cast<size_t>(a)];
							++n;
						}
					}
					t.y[k] = known[k] > 0 ? (pass > 87 && n > 0 ? mix(old[k], sum / n, 0.5) : known[k]) : n > 0 ? sum / n : 0;
				}
			}
		}
		return t;
	}

	double soften(double a, double b, double k)
	{
		const double h = std::max(k - std::abs(a - b), 0.0) / k;
		return std::min(a, b) - h * h * k * 0.25;
	}

	// An arm or a leg: two straight parts, and how thick it is along them.
	struct Limb
	{
		V3 s, e, w;
		double thick[9];
		double least = -0.4, most = 1.35;
		// How far along (0 shoulder, 1 wrist) and how far from its line.
		double along(const V3& p, double& away) const
		{
			const double a = clamp(dot(p - s, e - s) / dot(e - s, e - s), least, 1), b = clamp(dot(p - e, w - e) / dot(w - e, w - e), 0, most);
			const double da = len(p - mix(s, e, a)), db = len(p - mix(e, w, b));
			const double la = len(e - s), lb = len(w - e);
			away = std::min(da, db);
			return da < db ? a * la / (la + lb) : (la + b * lb) / (la + lb);
		}
		double own(double t) const
		{
			const double f = clamp(t, 0, 1) * 8;
			const size_t i = std::min<size_t>(7, static_cast<size_t>(f));
			return mix(thick[i], thick[i + 1], f - static_cast<double>(i));
		}
	};

	Limb limbOf(const Body& b, const Skeleton& s, bool left, bool leg)
	{
		const std::string side = left ? "_l" : "_r";
		const std::string first = leg ? "thigh" : "arm", second = leg ? "calf" : "fore", third = leg ? "foot" : "hand";
		Limb a{s.at(first + side), s.at(second + side), s.at(third + side), {}};
		std::vector<double> far[9];
		for (size_t i = 0; i < b.mesh.p.size(); ++i)
		{
			double mine = 0;
			for (size_t k = 0; k < 4; ++k)
			{
				const int bone = b.mesh.hold[i].bone[k];
				mine += s.under(bone, first + side) && !s.under(bone, third + side) ? b.mesh.hold[i].share[k] : 0;
			}
			if (mine < 0.8)
			{
				continue;
			}
			double away;
			const double t = a.along(b.mesh.p[i], away);
			far[static_cast<size_t>(clamp(t * 8 + 0.5, 0, 8))].push_back(away);
		}
		double last = leg ? 0.08 : 0.05;
		for (size_t i = 0; i < 9; ++i)
		{
			if (!far[i].empty())
			{
				std::sort(far[i].begin(), far[i].end());
				last = far[i][far[i].size() * 6 / 10];
			}
			a.thick[i] = last;
		}
		return a;
	}

	// The skin of a shape given by how far outside it a point is: a corner in each cell the skin passes,
	// joined across every edge it crosses.
	void skinOf(const std::function<double(const V3&)>& shape, double g, std::vector<V3>& x, std::vector<std::array<int, 3>>& tri)
	{
		const int nx = static_cast<int>(1.7 / g), ny = static_cast<int>(1.66 / g), nz = static_cast<int>(1.1 / g);
		const V3 from{-0.85, 0.0, -0.55};
		const auto where = [&](int i, int j, int k) { return from + V3{i * g, j * g, k * g}; };
		const auto id = [&](int i, int j, int k) { return static_cast<size_t>(i) + static_cast<size_t>(nx + 1) * (static_cast<size_t>(j) + static_cast<size_t>(ny + 1) * static_cast<size_t>(k)); };
		std::vector<float> field(static_cast<size_t>(nx + 1) * static_cast<size_t>(ny + 1) * static_cast<size_t>(nz + 1));
		share(nz + 1, [&](int k) {
			for (int j = 0; j <= ny; ++j)
			{
				for (int i = 0; i <= nx; ++i)
				{
					field[id(i, j, k)] = static_cast<float>(shape(where(i, j, k)));
				}
			}
		});
		std::unordered_map<size_t, int> corner;
		const auto cornerOf = [&](int i, int j, int k) {
			const auto [it, fresh] = corner.try_emplace(id(i, j, k), static_cast<int>(x.size()));
			if (fresh)
			{
				V3 sum;
				int n = 0;
				for (int e = 0; e < 12; ++e)
				{
					static const int E[12][6] = {{0, 0, 0, 1, 0, 0}, {0, 1, 0, 1, 1, 0}, {0, 0, 1, 1, 0, 1}, {0, 1, 1, 1, 1, 1}, {0, 0, 0, 0, 1, 0}, {1, 0, 0, 1, 1, 0},
						{0, 0, 1, 0, 1, 1}, {1, 0, 1, 1, 1, 1}, {0, 0, 0, 0, 0, 1}, {1, 0, 0, 1, 0, 1}, {0, 1, 0, 0, 1, 1}, {1, 1, 0, 1, 1, 1}};
					const int* q = E[e];
					const double a = static_cast<double>(field[id(i + q[0], j + q[1], k + q[2])]), d = static_cast<double>(field[id(i + q[3], j + q[4], k + q[5])]);
					if ((a < 0) != (d < 0))
					{
						sum += mix(where(i + q[0], j + q[1], k + q[2]), where(i + q[3], j + q[4], k + q[5]), a / (a - d));
						++n;
					}
				}
				x.push_back(sum * (1.0 / std::max(n, 1)));
			}
			return it->second;
		};
		for (int k = 1; k < nz; ++k)
		{
			for (int j = 1; j < ny; ++j)
			{
				for (int i = 1; i < nx; ++i)
				{
					const bool in = field[id(i, j, k)] < 0;
					for (int axis = 0; axis < 3; ++axis)
					{
						const int ii = i + (axis == 0), jj = j + (axis == 1), kk = k + (axis == 2);
						if ((field[id(ii, jj, kk)] < 0) == in)
						{
							continue;
						}
						int q[4];
						if (axis == 0)
						{
							q[0] = cornerOf(i, j - 1, k - 1); q[1] = cornerOf(i, j, k - 1); q[2] = cornerOf(i, j, k); q[3] = cornerOf(i, j - 1, k);
						}
						else if (axis == 1)
						{
							q[0] = cornerOf(i - 1, j, k - 1); q[1] = cornerOf(i - 1, j, k); q[2] = cornerOf(i, j, k); q[3] = cornerOf(i, j, k - 1);
						}
						else
						{
							q[0] = cornerOf(i - 1, j - 1, k); q[1] = cornerOf(i, j - 1, k); q[2] = cornerOf(i, j, k); q[3] = cornerOf(i - 1, j, k);
						}
						if (!in)
						{
							std::swap(q[1], q[3]);
						}
						if (len(x[static_cast<size_t>(q[0])] - x[static_cast<size_t>(q[2])]) < len(x[static_cast<size_t>(q[1])] - x[static_cast<size_t>(q[3])]))
						{
							tri.push_back({q[0], q[1], q[2]});
							tri.push_back({q[0], q[2], q[3]});
						}
						else
						{
							tri.push_back({q[0], q[1], q[3]});
							tri.push_back({q[1], q[2], q[3]});
						}
					}
				}
			}
		}
	}
}

Sheet cut(const Cut& c, const Body& b, const Skeleton& s)
{
	const Hull hull = hullOf(b, s, true);
	const Tops tops = topsOf(b, s);
	const Limb arms[2] = {limbOf(b, s, true, false), limbOf(b, s, false, false)};
	// The neck comes through a round hole; the sleeves end square to the arm.
	const V3 nape = s.at("neck"), up = unit(s.at("head") - nape);
	const auto body = [&](const V3& p) {
		const double a = std::atan2(p.x, p.z - hull.middle[static_cast<size_t>(clamp(p.y / ROW, 0, static_cast<double>(hull.middle.size()) - 1))].z);
		V3 m;
		const double r = hull.at(p.y, a, m);
		double ease = p.y > 1.30 ? mix(c.chest, 0.004, smooth(1.30, 1.47, p.y)) : p.y > 1.08 ? mix(c.waist, c.chest, smooth(1.08, 1.30, p.y)) : mix(c.hip, c.waist, smooth(0.90, 1.08, p.y));
		ease += c.flare * std::pow(clamp((0.92 - p.y) / 0.82, 0, 1), 1.1);
		const double side = std::hypot(p.x - m.x, p.z - m.z) - r - ease;
		return p.y > 1.30 ? -soften(-side, tops.at(p.x, p.z) + 0.006 - p.y, 0.03) : side;
	};
	const auto arm = [&](const V3& p, int k, double& t) {
		double away;
		t = arms[k].along(p, away);
		const double ease = t < 0.5 ? mix(c.shoulder, c.elbow, clamp(t * 2, 0, 1)) : mix(c.elbow, c.cuff, clamp(t * 2 - 1, 0, 1));
		return away - arms[k].own(t) - ease;
	};
	Sheet out;
	out.off = c.off;
	out.weight = c.weight;
	skinOf([&](const V3& p) {
		double t;
		const double f = c.torso ? body(p) : 1;
		const double all = c.sleeve > 0 ? soften(f, arm(p, p.x > 0 ? 0 : 1, t), 0.05) : f;
		return p.y > 1.30 ? -soften(-all, tops.at(p.x, p.z) + 0.006 + c.shoulder * smooth(0.10, 0.22, std::abs(p.x)) - p.y, 0.02) : all;
	}, c.cell, out.x, out.tri);
	// The openings: how far past its edge each corner is.
	const auto past = [&](const V3& p) {
		double d = c.hem - p.y;
		if (p.y > 1.36)
		{
			// (Round behind and at the sides, lower in front as a throat is.)
			const V3 a = p - nape;
			const double from = len(a - up * dot(a, up));
			d = std::max(d, std::max(0.070 + c.neck - from, std::min(dot(a, up) + 0.004 + std::max(0.0, a.z) * (0.25 + c.deep), 0.100 + c.neck - from)));
			if (c.slit > 0 && p.z > nape.z)
			{
				// Open down the breast, a narrow V.
				d = std::max(d, (0.055 * clamp(1 - (nape.y - 0.03 - p.y) / c.slit, 0, 1) - std::abs(p.x)) * 1.0 - (p.y < nape.y - 0.03 - c.slit ? 1.0 : 0.0));
			}
		}
		if (c.sleeve > 0)
		{
			double t;
			const int k = p.x > 0 ? 0 : 1;
			if (arm(p, k, t) < body(p) + 0.03 || !c.torso)
			{
				const double all = len(arms[k].e - arms[k].s) + len(arms[k].w - arms[k].e);
				d = std::max(d, (t - c.sleeve) * all);
			}
		}
		if (c.open > 0)
		{
			d = std::max(d, p.z > 0 || p.y > 1.3 ? (p.z > hull.middle[50].z ? c.open - std::abs(p.x) : -1.0) : -1.0);
		}
		return d;
	};
	std::vector<double> beyond(out.x.size());
	for (size_t i = 0; i < out.x.size(); ++i)
	{
		beyond[i] = past(out.x[i]);
	}
	std::vector<std::array<int, 3>> keep;
	for (const auto& t : out.tri)
	{
		const int gone = (beyond[static_cast<size_t>(t[0])] > 0) + (beyond[static_cast<size_t>(t[1])] > 0) + (beyond[static_cast<size_t>(t[2])] > 0);
		if (gone < 2)
		{
			keep.push_back(t);
		}
	}
	// (Only the largest piece, its corners numbered again.)
	std::vector<int> root(out.x.size());
	for (size_t i = 0; i < root.size(); ++i)
	{
		root[i] = static_cast<int>(i);
	}
	const std::function<int(int)> top = [&](int i) { while (root[static_cast<size_t>(i)] != i) { i = root[static_cast<size_t>(i)] = root[static_cast<size_t>(root[static_cast<size_t>(i)])]; } return i; };
	for (const auto& t : keep)
	{
		root[static_cast<size_t>(top(t[1]))] = top(t[0]);
		root[static_cast<size_t>(top(t[2]))] = top(t[0]);
	}
	std::map<int, int> size;
	for (const auto& t : keep)
	{
		++size[top(t[0])];
	}
	std::vector<int> again(out.x.size(), -1);
	std::vector<V3> x;
	out.tri.clear();
	int most = 0;
	for (const auto& [r, n] : size)
	{
		most = std::max(most, n);
	}
	for (const auto& t : keep)
	{
		if (size[top(t[0])] < most / 5)
		{
			continue;
		}
		std::array<int, 3> q;
		for (size_t i = 0; i < 3; ++i)
		{
			int& a = again[static_cast<size_t>(t[i])];
			if (a < 0)
			{
				a = static_cast<int>(x.size());
				x.push_back(out.x[static_cast<size_t>(t[i])]);
			}
			q[i] = a;
		}
		out.tri.push_back(q);
	}
	out.x = x;
	// The rims drawn straight onto their lines, and the whole evened out.
	std::map<std::pair<int, int>, std::array<int, 2>> edge;
	for (size_t t = 0; t < out.tri.size(); ++t)
	{
		for (size_t i = 0; i < 3; ++i)
		{
			const int a = out.tri[t][i], d = out.tri[t][(i + 1) % 3];
			const auto [it, fresh] = edge.try_emplace({std::min(a, d), std::max(a, d)}, std::array<int, 2>{out.tri[t][(i + 2) % 3], -1});
			if (!fresh)
			{
				it->second[1] = out.tri[t][(i + 2) % 3];
			}
		}
	}
	out.edge.assign(out.x.size(), 0);
	for (const auto& [e, o] : edge)
	{
		if (o[1] < 0)
		{
			out.edge[static_cast<size_t>(e.first)] = out.edge[static_cast<size_t>(e.second)] = 1;
		}
	}
	for (int pass = 0; pass < 8; ++pass)
	{
		std::vector<V3> sum(out.x.size());
		std::vector<int> n(out.x.size(), 0);
		for (const auto& [e, o] : edge)
		{
			const size_t a = static_cast<size_t>(e.first), d = static_cast<size_t>(e.second);
			if (o[1] >= 0 ? (out.edge[a] < 1 && out.edge[d] < 1) || true : true)
			{
				if (out.edge[a] < 1 || o[1] < 0) { sum[a] += out.x[d]; ++n[a]; }
				if (out.edge[d] < 1 || o[1] < 0) { sum[d] += out.x[a]; ++n[d]; }
			}
		}
		for (size_t i = 0; i < out.x.size(); ++i)
		{
			if (n[i] > 0)
			{
				out.x[i] = mix(out.x[i], sum[i] * (1.0 / n[i]), pass % 2 ? -0.42 : 0.4);
			}
			if (out.edge[i] > 0)
			{
				// Towards its line, the way the line's distance grows.
				for (int k = 0; k < 3; ++k)
				{
					const double h = 0.002, d = past(out.x[i]);
					const V3 grad{(past(out.x[i] + V3{h, 0, 0}) - d) / h, (past(out.x[i] + V3{0, h, 0}) - d) / h, (past(out.x[i] + V3{0, 0, h}) - d) / h};
					const double l = dot(grad, grad);
					if (l > 0.1 && std::abs(d) < 0.04)
					{
						out.x[i] -= grad * (d / l);
					}
				}
			}
		}
	}
	// The neck's rim gathered to a ring at the root of the neck, where a collar sits, and the cloth round
	// it evened out again before it is measured.
	std::vector<uint8_t> ring(out.x.size(), 0);
	if (c.torso)
	{
		for (size_t i = 0; i < out.x.size(); ++i)
		{
			const V3 a = out.x[i] - nape, side = unit(a - up * dot(a, up));
			const double front = std::max(0.0, side.z), h = -0.020 - 0.013 * side.z - front * front * c.deep;
			const bool down = (c.slit > 0 || c.open > 0) && side.z > 0.2 && dot(a, up) < h - 0.030 - c.neck;
			if (out.edge[i] > 0 && out.x[i].y > nape.y - 0.16 - c.neck - c.deep && std::hypot(a.x, a.z) < 0.17 + c.neck && !down)
			{
				ring[i] = 1;
				out.x[i] = nape + side * (0.066 + c.neck) + up * h;
			}
		}
		for (int pass = 0; pass < 60; ++pass)
		{
			std::vector<V3> sum(out.x.size());
			std::vector<int> n(out.x.size(), 0);
			for (const auto& [e, o] : edge)
			{
				const size_t a = static_cast<size_t>(e.first), d = static_cast<size_t>(e.second);
				sum[a] += out.x[d]; ++n[a];
				sum[d] += out.x[a]; ++n[d];
			}
			for (size_t i = 0; i < out.x.size(); ++i)
			{
				const double near = smooth(0.17 + c.neck, 0.09 + c.neck, len(out.x[i] - nape + up * 0.02));
				if (!ring[i] && out.edge[i] < 1 && near > 0)
				{
					out.x[i] = mix(out.x[i], sum[i] * (1.0 / n[i]), 0.5 * near);
				}
			}
		}
	}
	// Where each corner is on the cloth (metres), and which part of the garment it is of.
	for (const V3& p : out.x)
	{
		double t = 0;
		const int k = p.x > 0 ? 0 : 1;
		const bool on = c.sleeve > 0 && (!c.torso || arm(p, k, t) < body(p)) && t > 0.02;
		out.part.push_back(on ? 1 + k : 0);
		if (on)
		{
			const V3 axis = unit(arms[k].w - arms[k].s), o = arms[k].s, side = unit(cross(axis, {0, 0, 1})), front = cross(side, axis);
			out.u.push_back(std::atan2(dot(p - o, side), dot(p - o, front)) * 0.075);
			out.v.push_back(dot(p - o, axis));
		}
		else
		{
			const V3& m = hull.middle[static_cast<size_t>(clamp(p.y / ROW, 0, static_cast<double>(hull.middle.size()) - 1))];
			out.u.push_back(std::atan2(p.x - m.x, p.z - m.z) * 0.2);
			out.v.push_back(1.5 - p.y);
		}
	}
	out.shape = out.x;
	out.was = out.x;
	for (size_t i = 0; i < ring.size(); ++i)
	{
		const V3& p = out.x[i];
		const bool button = c.buttoned && out.edge[i] > 0 && p.z > nape.z && std::abs(p.x) < c.open + 0.03 && p.y > c.hem + 0.06;
		out.free.push_back(ring[i] || button ? 0 : 1);
	}
	// The cloth's own lengths: more of it than the shape has, below the chest and down the sleeves.
	const auto longer = [&](int a, int d) {
		const V3 p = out.x[static_cast<size_t>(a)], q = out.x[static_cast<size_t>(d)], e = q - p, m = (p + q) * 0.5;
		const int part = static_cast<int>(out.part[static_cast<size_t>(a)]);
		if (part > 0)
		{
			const Limb& r = arms[part - 1];
			const V3 axis = unit(r.w - r.s);
			const double l = dot(e, axis), w = len(e - axis * l), t = clamp(dot(m - r.s, axis) / len(r.w - r.s), 0, 1);
			const double more = smooth(0.05, 0.45, t);
			return std::hypot(w * mix(1.0, 1 + (c.full - 1) * 0.6, more), l * mix(1.0, 1.05 + (c.tall - 1), more));
		}
		const double more = smooth(1.42, 1.15, m.y);
		return std::hypot(std::hypot(e.x, e.z) * mix(1.0, c.full, more), e.y * mix(1.0, c.tall, more));
	};
	for (const auto& [e, o] : edge)
	{
		out.links.push_back({e.first, e.second, longer(e.first, e.second), 0});
		if (o[1] >= 0)
		{
			out.links.push_back({o[0], o[1], longer(o[0], o[1]), std::pow(10.0, mix(-5.0, -7.0, c.stiff))});
		}
	}
	// (In no order: solved from the collar down they would pull the hem up last, every time.)
	Dice d(7);
	for (size_t i = out.links.size(); i > 1; --i)
	{
		std::swap(out.links[i - 1], out.links[static_cast<size_t>(d.next() * static_cast<double>(i)) % i]);
	}
	return out;
}

void Sheet::ropes()
{
	std::vector<std::vector<std::pair<int, double>>> next(x.size());
	for (const Link& l : links)
	{
		if (l.soft <= 0)
		{
			next[static_cast<size_t>(l.a)].push_back({l.b, l.rest});
			next[static_cast<size_t>(l.b)].push_back({l.a, l.rest});
		}
	}
	peg.assign(x.size(), -1);
	rope.assign(x.size(), 1e9);
	std::priority_queue<std::pair<double, int>, std::vector<std::pair<double, int>>, std::greater<>> q;
	for (size_t i = 0; i < x.size(); ++i)
	{
		if (free[i] <= 0)
		{
			peg[i] = static_cast<int>(i);
			rope[i] = 0;
			q.push({0, static_cast<int>(i)});
		}
	}
	while (!q.empty())
	{
		const auto [d, i] = q.top();
		q.pop();
		if (d > rope[static_cast<size_t>(i)])
		{
			continue;
		}
		for (const auto& [j, l] : next[static_cast<size_t>(i)])
		{
			if (d + l < rope[static_cast<size_t>(j)] - 1e-12)
			{
				rope[static_cast<size_t>(j)] = d + l;
				peg[static_cast<size_t>(j)] = peg[static_cast<size_t>(i)];
				q.push({d + l, j});
			}
		}
	}
}

std::vector<Hold> holdsBy(const std::vector<V3>& at, const std::vector<double>& part, const Body& b, const Skeleton& s)
{
	std::vector<double> isArm[2];
	for (int k = 0; k < 2; ++k)
	{
		for (const Hold& h : b.mesh.hold)
		{
			double mine = 0;
			for (size_t i = 0; i < 4; ++i)
			{
				mine += s.under(h.bone[i], k ? "arm_r" : "arm_l") ? h.share[i] : 0;
			}
			isArm[k].push_back(mine);
		}
	}
	std::vector<bool> face(b.mesh.p.size(), false);
	for (size_t t = 0; t < b.mesh.tri.size(); ++t)
	{
		for (const int k : b.mesh.tri[t])
		{
			face[static_cast<size_t>(k)] = b.mesh.slot[t] == HAIR;
		}
	}
	std::vector<Hold> out(at.size());
	const int blocks = 32;
	share(blocks, [&](int block) {
		for (size_t i = at.size() * static_cast<size_t>(block) / blocks; i < at.size() * static_cast<size_t>(block + 1) / blocks; ++i)
		{
			const int p = static_cast<int>(part[i]);
			// The few nearest of the body's corners that belong to the same part of him.
			std::vector<std::pair<double, size_t>> near;
			for (size_t j = 0; j < b.mesh.p.size(); ++j)
			{
				if (face[j] || (p == 0 ? isArm[0][j] + isArm[1][j] > 0.6 : isArm[p - 1][j] < 0.15))
				{
					continue;
				}
				near.push_back({len(b.mesh.p[j] - at[i]), j});
			}
			std::partial_sort(near.begin(), near.begin() + 12, near.end());
			std::vector<std::pair<int, double>> w;
			for (size_t k = 0; k < 12; ++k)
			{
				const double much = 1 / std::pow(near[k].first + 0.012, 3);
				for (size_t q = 0; q < 4; ++q)
				{
					w.push_back({b.mesh.hold[near[k].second].bone[q], b.mesh.hold[near[k].second].share[q] * much});
				}
			}
			out[i] = held(w);
		}
	});
	return out;
}

Mesh mannequin(const Body& b, const Skeleton& s)
{
	const Hull hull = hullOf(b, s, false);
	const Tops tops = topsOf(b, s);
	const V3 nape = s.at("neck");
	const Limb arm[2] = {limbOf(b, s, true, false), limbOf(b, s, false, false)};
	Limb leg[2] = {limbOf(b, s, true, true), limbOf(b, s, false, true)};
	const V3 toe[2] = {s.at("toe_l"), s.at("toe_r")};
	for (Limb& l : leg)
	{
		l.least = 0;
		l.most = 1.05;
	}
	std::vector<V3> x;
	Mesh m;
	skinOf([&](const V3& p) {
		V3 c;
		const V3& mid = hull.middle[static_cast<size_t>(clamp(p.y / ROW, 0, static_cast<double>(hull.middle.size()) - 1))];
		const double r = hull.at(p.y, std::atan2(p.x, p.z - mid.z), c);
		double f = std::max(std::hypot(p.x - c.x, p.z - c.z) - r, 0.84 - p.y);
		const int k = p.x > 0 ? 0 : 1;
		double away;
		double t = arm[k].along(p, away);
		f = soften(f, away - arm[k].own(t), 0.03);
		if (p.y > 1.30)
		{
			// (No higher than his shoulders are, but for the neck itself.)
			f = -soften(-f, tops.at(p.x, p.z) - p.y, 0.02);
			f = std::min(f, std::max(std::hypot(p.x - nape.x, p.z - nape.z - (p.y - nape.y) * 0.3) - 0.056, 1.40 - p.y));
		}
		t = leg[k].along(p, away);
		f = soften(f, away - leg[k].own(t), 0.03);
		const V3 heel = leg[k].w + V3{0, -0.05, -0.03}, ball = toe[k] + V3{0, 0.035, 0.05};
		const double q = clamp(dot(p - heel, ball - heel) / dot(ball - heel, ball - heel), 0, 1);
		return soften(f, len(p - mix(heel, ball, q)) - 0.045, 0.02);
	}, 0.02, x, m.tri);
	std::vector<double> part;
	for (const V3& p : x)
	{
		double away;
		const int k = p.x > 0 ? 0 : 1;
		const double t = arm[k].along(p, away);
		part.push_back(away < arm[k].own(t) + 0.02 && t > 0.05 ? 1 + k : 0);
	}
	const std::vector<Hold> h = holdsBy(x, part, b, s);
	for (size_t i = 0; i < x.size(); ++i)
	{
		m.add(x[i], {0, 1, 0}, 0, 0, h[i]);
	}
	m.slot.assign(m.tri.size(), CLOTH);
	m.normals();
	return m;
}

Under underOf(const Mesh& m, const std::function<bool(int)>& keep)
{
	Under u;
	for (size_t t = 0; t < m.tri.size(); ++t)
	{
		if (keep(static_cast<int>(t)))
		{
			u.tri.push_back(m.tri[t]);
		}
	}
	return u;
}

void movedTo(Under& u, const Mesh& m, const Pose& p, const std::vector<int>&)
{
	std::vector<V3> at, n;
	pose(m, p, at, n);
	u.now = u.next.empty() ? at : u.next;
	u.next = std::move(at);
	u.n = std::move(n);
	u.gap.resize(u.next.size(), 0);
}

namespace
{
	V3 nearestOn(const V3& p, const V3& a, const V3& b, const V3& c, double& s, double& t)
	{
		const V3 ab = b - a, ac = c - a, ap = p - a;
		const double d1 = dot(ab, ap), d2 = dot(ac, ap);
		if (d1 <= 0 && d2 <= 0) { s = t = 0; return a; }
		const V3 bp = p - b;
		const double d3 = dot(ab, bp), d4 = dot(ac, bp);
		if (d3 >= 0 && d4 <= d3) { s = 1; t = 0; return b; }
		const double vc = d1 * d4 - d3 * d2;
		if (vc <= 0 && d1 >= 0 && d3 <= 0) { s = d1 / (d1 - d3); t = 0; return a + ab * s; }
		const V3 cp = p - c;
		const double d5 = dot(ab, cp), d6 = dot(ac, cp);
		if (d6 >= 0 && d5 <= d6) { s = 0; t = 1; return c; }
		const double vb = d5 * d2 - d1 * d6;
		if (vb <= 0 && d2 >= 0 && d6 <= 0) { t = d2 / (d2 - d6); s = 0; return a + ac * t; }
		const double va = d3 * d6 - d5 * d4;
		if (va <= 0 && d4 - d3 >= 0 && d5 - d6 >= 0) { t = (d4 - d3) / ((d4 - d3) + (d5 - d6)); s = 1 - t; return b + (c - b) * t; }
		const double k = 1 / (va + vb + vc);
		s = vb * k;
		t = vc * k;
		return a + ab * s + ac * t;
	}
}

void Sheet::fall(double dt, int parts, const std::vector<Under*>& on, const V3& wind)
{
	constexpr double CELL = 0.06;
	constexpr double REACH = 0.05;
	const size_t n = x.size();
	// What each corner may meet in this step: the faces about it.
	std::vector<std::vector<std::pair<int, int>>> near(n);
	for (size_t o = 0; o < on.size(); ++o)
	{
		const Under& u = *on[o];
		std::unordered_map<int64_t, std::vector<int>> grid;
		const auto cell = [&](double d) { return static_cast<int64_t>(std::floor(d / CELL)) + 4096; };
		const auto key = [&](int64_t a, int64_t b, int64_t c) { return a << 28 | b << 14 | c; };
		for (size_t t = 0; t < u.tri.size(); ++t)
		{
			V3 lo{1e9, 1e9, 1e9}, hi{-1e9, -1e9, -1e9};
			for (const int k : u.tri[t])
			{
				for (const V3& p : {u.now[static_cast<size_t>(k)], u.next[static_cast<size_t>(k)]})
				{
					lo = {std::min(lo.x, p.x), std::min(lo.y, p.y), std::min(lo.z, p.z)};
					hi = {std::max(hi.x, p.x), std::max(hi.y, p.y), std::max(hi.z, p.z)};
				}
			}
			for (int64_t a = cell(lo.x - REACH); a <= cell(hi.x + REACH); ++a)
			{
				for (int64_t b = cell(lo.y - REACH); b <= cell(hi.y + REACH); ++b)
				{
					for (int64_t c = cell(lo.z - REACH); c <= cell(hi.z + REACH); ++c)
					{
						grid[key(a, b, c)].push_back(static_cast<int>(t));
					}
				}
			}
		}
		for (size_t i = 0; i < n; ++i)
		{
			const auto it = grid.find(key(cell(x[i].x), cell(x[i].y), cell(x[i].z)));
			if (it == grid.end() || free[i] <= 0)
			{
				continue;
			}
			// (The nearest dozen by their middles are enough.)
			std::vector<std::pair<double, int>> by;
			for (const int t : it->second)
			{
				const auto& f = u.tri[static_cast<size_t>(t)];
				const V3 m = (u.now[static_cast<size_t>(f[0])] + u.now[static_cast<size_t>(f[1])] + u.now[static_cast<size_t>(f[2])]) * (1.0 / 3);
				by.push_back({len(m - x[i]), t});
			}
			const size_t few = std::min<size_t>(12, by.size());
			std::partial_sort(by.begin(), by.begin() + static_cast<long>(few), by.end());
			for (size_t k = 0; k < few; ++k)
			{
				near[i].push_back({static_cast<int>(o), by[k].second});
			}
		}
	}
	const double h = dt / parts;
	std::vector<V3> before(n);
	for (int step = 0; step < parts; ++step)
	{
		const double a = static_cast<double>(step) / parts, b = static_cast<double>(step + 1) / parts;
		before = x;
		for (size_t i = 0; i < n; ++i)
		{
			if (free[i] <= 0)
			{
				continue;
			}
			V3 v = (x[i] - was[i]) * (1 / h);
			v = v * (1 - 1.2 * h) + (V3{0, -9.8, 0} + (wind - v) * (0.9 / weight)) * h;
			const double fast = len(v);
			v = fast > 6 ? v * (6 / fast) : v;
			x[i] += v * h;
		}
		// Its own lengths. (Coming and going: no side pulls first every time.)
		const size_t m = links.size();
		constexpr int TIMES = 3;
		for (int time = 0; time < TIMES; ++time)
		{
			for (size_t j = 0; j < m; ++j)
			{
				const Link& l = links[(step + time) & 1 ? m - 1 - j : j];
				V3& p = x[static_cast<size_t>(l.a)];
				V3& q = x[static_cast<size_t>(l.b)];
				const double wa = free[static_cast<size_t>(l.a)], wb = free[static_cast<size_t>(l.b)];
				const V3 d = q - p;
				const double now = len(d);
				if (now < 1e-9 || wa + wb <= 0)
				{
					continue;
				}
				// (Cloth pushed together gives way sooner than cloth pulled.)
				const double soft = l.soft > 0 ? l.soft : now < l.rest ? 1e-6 : 0;
				const double k = (now - l.rest) / now / (wa + wb + soft / (h * h));
				p += d * (k * wa);
				q -= d * (k * wb);
			}
			// Nor further from where it is held than there is cloth between.
			for (size_t i = 0; i < rope.size(); ++i)
			{
				if (peg[i] >= 0 && free[i] > 0)
				{
					const V3 d = x[i] - x[static_cast<size_t>(peg[i])];
					const double l = len(d);
					if (l > rope[i] * 1.01)
					{
						x[i] -= d * (0.8 * (l - rope[i] * 1.01) / l);
					}
				}
			}
		}
		for (size_t i = 0; i < n; ++i)
		{
			for (const auto& [o, t] : near[i])
			{
				const Under& u = *on[static_cast<size_t>(o)];
				const auto& f = u.tri[static_cast<size_t>(t)];
				const size_t f0 = static_cast<size_t>(f[0]), f1 = static_cast<size_t>(f[1]), f2 = static_cast<size_t>(f[2]);
				double s, w;
				const V3 q = nearestOn(x[i], mix(u.now[f0], u.next[f0], b), mix(u.now[f1], u.next[f1], b), mix(u.now[f2], u.next[f2], b), s, w);
				const V3 d = x[i] - q;
				const double away = len(d);
				if (away > REACH)
				{
					continue;
				}
				const V3 face = unit(u.n[f0] * (1 - s - w) + u.n[f1] * s + u.n[f2] * w);
				const double side = dot(d, face);
				const double gap = off + u.gap[f0] * (1 - s - w) + u.gap[f1] * s + u.gap[f2] * w;
				if (side >= gap || (side < 0 && away > 0.035))
				{
					continue;
				}
				x[i] += face * (gap - side);
				// It drags along what it lies on.
				const V3 then = mix(u.now[f0], u.next[f0], a) * (1 - s - w) + mix(u.now[f1], u.next[f1], a) * s + mix(u.now[f2], u.next[f2], a) * w;
				V3 slip = (x[i] - before[i]) - (q - then);
				slip -= face * dot(slip, face);
				const double much = len(slip), hold = 0.5 * (gap - side) + 2e-5;
				x[i] -= slip * (much <= hold ? 1.0 : hold / much);
			}
		}
		was = before;
	}
}

Pose between(const Skeleton& s, const Pose& a, const Pose& b, double t)
{
	Pose out(a.size());
	std::vector<M34> w(a.size());
	for (size_t i = 0; i < a.size(); ++i)
	{
		const int parent = s.bones[i].parent;
		const M34 ma = a[i] * s.bones[i].rest, mb = b[i] * s.bones[i].rest;
		M34 la = ma, lb = mb;
		if (parent >= 0)
		{
			const size_t k = static_cast<size_t>(parent);
			la = inv(a[k] * s.bones[k].rest) * ma;
			lb = inv(b[k] * s.bones[k].rest) * mb;
		}
		const M34 l = frame(slerp(turnOf(la), turnOf(lb), t), mix(la.o, lb.o, t));
		w[i] = parent >= 0 ? w[static_cast<size_t>(parent)] * l : l;
		out[i] = w[i] * s.back[i];
	}
	return out;
}

Fall::Fall(const Skeleton& skeleton, const Mesh& man, Sheet& cloth, const std::vector<Hold>& byBody)
	: s(skeleton), body(man), sheet(cloth), holds(byBody), now(skeleton.bones.size())
{
	under = underOf(body, [](int) { return true; });
	movedTo(under, body, now, {});
	sheet.ropes();
}

void Fall::to(const Pose& p, int parts)
{
	movedTo(under, body, p, {});
	std::vector<Under*> on{&under};
	for (Under& u : more)
	{
		on.push_back(&u);
	}
	for (size_t i = 0; i < sheet.x.size(); ++i)
	{
		if (sheet.free[i] <= 0)
		{
			V3 at;
			for (size_t k = 0; k < 4; ++k)
			{
				at += (p[static_cast<size_t>(holds[i].bone[k])] * sheet.shape[i]) * holds[i].share[k];
			}
			sheet.x[i] = sheet.was[i] = at;
		}
	}
	sheet.fall(1 / 30.0, parts, on, wind);
	now = p;
}

void Fall::glide(const Pose& p, int frames, int still, int parts)
{
	const Pose from = now;
	for (int i = 1; i <= frames; ++i)
	{
		to(between(s, from, p, smooth(0, 1, static_cast<double>(i) / frames)), parts);
	}
	for (int i = 0; i < still; ++i)
	{
		to(p, parts);
	}
}
