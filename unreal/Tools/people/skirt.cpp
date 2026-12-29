#include "skirt.h"

namespace
{
	std::vector<std::vector<int>> joined(const Sheet& s)
	{
		std::vector<std::vector<int>> next(s.x.size());
		for (const Sheet::Link& l : s.links)
		{
			if (l.soft <= 0)
			{
				next[static_cast<size_t>(l.a)].push_back(l.b);
				next[static_cast<size_t>(l.b)].push_back(l.a);
			}
		}
		return next;
	}

	// The turn nearest to a 3x3 that sums what went where (its polar part, by going round).
	Q nearest(const V3 (&a)[3], Q q)
	{
		for (int i = 0; i < 40; ++i)
		{
			const V3 r0 = q * V3{1, 0, 0}, r1 = q * V3{0, 1, 0}, r2 = q * V3{0, 0, 1};
			const V3 w = cross(r0, a[0]) + cross(r1, a[1]) + cross(r2, a[2]);
			const double d = std::abs(dot(r0, a[0]) + dot(r1, a[1]) + dot(r2, a[2])) + 1e-9;
			const V3 o = w * (1 / d);
			const double l = len(o);
			if (l < 1e-9)
			{
				break;
			}
			q = unit(turn(o, l) * q);
		}
		return q;
	}
}

std::vector<Hold> holdsWithSkirt(const Sheet& sheet, const std::vector<Hold>& byBody, const Skeleton& s)
{
	const double top = s.bones[static_cast<size_t>(s.skirt)].rest.o.y, end = s.bones.back().rest.o.y;
	const V3 middle = s.at("pelvis");
	std::vector<std::vector<std::pair<int, double>>> w(sheet.shape.size());
	for (size_t i = 0; i < w.size(); ++i)
	{
		const V3& p = sheet.shape[i];
		const double skirt = sheet.part[i] > 0 ? 0 : smooth(top + 0.14, top - 0.02, p.y);
		for (size_t k = 0; k < 4; ++k)
		{
			w[i].push_back({byBody[i].bone[k], byBody[i].share[k] * (1 - skirt)});
		}
		if (skirt > 0)
		{
			double a = std::atan2(p.x - middle.x, p.z - middle.z) / (2 * PI);
			a = (a - std::floor(a)) * ROUND;
			const int a0 = static_cast<int>(a) % ROUND, a1 = (a0 + 1) % ROUND;
			const double fa = a - std::floor(a), sa = fa * fa * (3 - 2 * fa);
			const double d = clamp((top - p.y) / (top - end) * (DOWN - 1), 0, DOWN - 1);
			const int d0 = std::min(static_cast<int>(d), DOWN - 2);
			const double fd = d - d0, sd = fd * fd * (3 - 2 * fd);
			w[i].push_back({s.skirt + d0 * ROUND + a0, skirt * (1 - sa) * (1 - sd)});
			w[i].push_back({s.skirt + d0 * ROUND + a1, skirt * sa * (1 - sd)});
			w[i].push_back({s.skirt + (d0 + 1) * ROUND + a0, skirt * (1 - sa) * sd});
			w[i].push_back({s.skirt + (d0 + 1) * ROUND + a1, skirt * sa * sd});
		}
	}
	// (Evened out over the cloth: no crease where one bone's rule ends.)
	const std::vector<std::vector<int>> next = joined(sheet);
	for (int pass = 0; pass < 6; ++pass)
	{
		std::vector<std::vector<std::pair<int, double>>> soft(w.size());
		for (size_t i = 0; i < w.size(); ++i)
		{
			for (const auto& [b, m] : w[i])
			{
				soft[i].push_back({b, m * 0.5});
			}
			for (const int j : next[i])
			{
				for (const auto& [b, m] : w[static_cast<size_t>(j)])
				{
					soft[i].push_back({b, m * 0.5 / static_cast<double>(next[i].size())});
				}
			}
			const Hold h = held(soft[i]);
			soft[i].clear();
			for (size_t k = 0; k < 4; ++k)
			{
				soft[i].push_back({h.bone[k], h.share[k]});
			}
		}
		w = std::move(soft);
	}
	std::vector<Hold> out;
	for (auto& a : w)
	{
		out.push_back(held(a));
	}
	return out;
}

Mesh meshOf(const Sheet& sheet, const std::vector<Hold>& holds, const Pose& base, double colour)
{
	Mesh m;
	for (size_t i = 0; i < sheet.x.size(); ++i)
	{
		m.add(sheet.x[i], {0, 1, 0}, sheet.u[i], sheet.v[i], holds[i], {colour, 1, 0, 0});
	}
	m.tri = sheet.tri;
	m.slot.assign(m.tri.size(), CLOTH);
	m.normals();
	undo(m, base);
	return m;
}

void undo(Mesh& m, const Pose& base)
{
	for (size_t i = 0; i < m.p.size(); ++i)
	{
		M34 w{{0, 0, 0}, {0, 0, 0}, {0, 0, 0}, {0, 0, 0}};
		for (size_t k = 0; k < 4; ++k)
		{
			const M34& b = base[static_cast<size_t>(m.hold[i].bone[k])];
			w.x += b.x * m.hold[i].share[k];
			w.y += b.y * m.hold[i].share[k];
			w.z += b.z * m.hold[i].share[k];
			w.o += b.o * m.hold[i].share[k];
		}
		const M34 r = inv(w);
		m.p[i] = r * m.p[i];
		m.n[i] = unit(r.way(m.n[i]));
	}
}

void skirtFrom(const Skeleton& s, const std::vector<Hold>& holds, const std::vector<V3>& lay, const Pose& base, const std::vector<V3>& now, Pose& p)
{
	const size_t n = s.bones.size() - static_cast<size_t>(s.skirt);
	std::vector<double> sum(n, 0);
	std::vector<V3> a(n), b(n);
	std::vector<std::array<V3, 3>> went(n);
	const auto each = [&](const std::function<void(size_t, size_t, double)>& f) {
		for (size_t i = 0; i < holds.size(); ++i)
		{
			for (size_t k = 0; k < 4; ++k)
			{
				if (holds[i].bone[k] >= s.skirt && holds[i].share[k] > 0)
				{
					f(i, static_cast<size_t>(holds[i].bone[k] - s.skirt), holds[i].share[k]);
				}
			}
		}
	};
	each([&](size_t i, size_t k, double w) {
		sum[k] += w;
		a[k] += lay[i] * w;
		b[k] += now[i] * w;
	});
	for (size_t k = 0; k < n; ++k)
	{
		a[k] = a[k] * (1 / std::max(sum[k], 1e-9));
		b[k] = b[k] * (1 / std::max(sum[k], 1e-9));
	}
	each([&](size_t i, size_t k, double w) {
		const V3 from = lay[i] - a[k], to = (now[i] - b[k]) * w;
		went[k][0] += to * from.x;
		went[k][1] += to * from.y;
		went[k][2] += to * from.z;
	});
	for (size_t k = 0; k < n; ++k)
	{
		const size_t bone = static_cast<size_t>(s.skirt) + k;
		if (sum[k] < 1)
		{
			p[bone] = p[static_cast<size_t>(s.bones[bone].parent)];
			continue;
		}
		// (A patch of cloth is flat: across it the turn is told by its own plane, which the sum has not.)
		const V3 e[3] = {went[k][0], went[k][1], went[k][2]};
		const Q hip = turnOf(p[static_cast<size_t>(s.find("pelvis"))]) * inv(turnOf(base[static_cast<size_t>(s.find("pelvis"))]));
		const Q q = nearest(e, hip);
		const M34 move = frame(q, b[k] - q * a[k]);
		p[bone] = move * base[bone];
	}
}

void swing(Clip& clip, const Skeleton& s, const Mesh& man, Sheet sheet, const std::vector<Hold>& byBody, const std::vector<Hold>& holds, const std::vector<V3>& lay, const Pose& base,
	const std::function<void(Fall&, int)>& also)
{
	Fall fall(s, man, sheet, byBody);
	fall.glide(base, 24, 6);
	const int n = static_cast<int>(clip.frames.size());
	const int lead = clip.loop ? std::min(30, n - 1) : 0;
	if (clip.pace > 0)
	{
		fall.wind = {0, 0, -clip.pace};
	}
	const auto step = [&](int i) {
		if (also)
		{
			also(fall, i);
		}
		fall.to(clip.frames[static_cast<size_t>(i)]);
	};
	// (Up to the clip's end first: a loop begins as it ends, and the cloth with it.)
	fall.glide(clip.frames[static_cast<size_t>(clip.loop ? n - 1 - lead : 0)], 20, clip.loop ? 0 : 20);
	std::vector<Pose> before;
	if (clip.loop && n < 90)
	{
		for (int k = 0; k < 2; ++k)
		{
			for (int i = 0; i + 1 < n; ++i)
			{
				step(i);
			}
		}
	}
	for (int i = n - 1 - lead; clip.loop && i < n; ++i)
	{
		step(i);
		Pose p = clip.frames[static_cast<size_t>(i)];
		skirtFrom(s, holds, lay, base, sheet.x, p);
		before.push_back(p);
	}
	for (int i = 0; i < n; ++i)
	{
		if (i > 0 || !clip.loop)
		{
			step(i);
		}
		Pose& p = clip.frames[static_cast<size_t>(i)];
		skirtFrom(s, holds, lay, base, sheet.x, p);
		const int k = i - (n - 1 - lead);
		if (clip.loop && k >= 0)
		{
			const double t = smooth(0, 1, static_cast<double>(k) / lead);
			for (size_t b = static_cast<size_t>(s.skirt); b < p.size(); ++b)
			{
				const M34& q = before[static_cast<size_t>(k)][b];
				const M34 r = s.bones[b].rest, x = p[b] * r, y = q * r;
				p[b] = frame(slerp(turnOf(x), turnOf(y), t), mix(x.o, y.o, t)) * s.back[b];
			}
		}
	}
}
