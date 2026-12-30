#include "locks.h"

namespace
{
	double beardAt(const V3& r)
	{
		const double back = clamp((0.045 - r.z) / 0.09, 0, 1), top = mix(-0.052, -0.012, std::pow(back, 1.6));
		const double lips = clamp(1.6 - std::hypot(r.x / 0.024, (r.y + 0.072) / 0.0085), 0, 1) * (r.z > 0 ? 1 : 0);
		return smooth(top + 0.002, top - 0.008, r.y) * smooth(-0.142, -0.122, r.y) * (1 - lips) * smooth(-0.060, -0.045, r.z);
	}

	// A value that wanders with the place, for lines nobody drew with a ruler.
	double wander(const V3& r, double size)
	{
		const double x = r.x / size, y = r.y / size, z = r.z / size;
		return (std::sin(x * 2.1 + 1.3 * std::sin(y * 1.7 + z)) + std::sin(y * 2.7 + 1.1 * std::sin(z * 1.9 + x * 0.7)) + std::sin(z * 2.3 + 1.7 * std::sin(x * 1.3))) / 3;
	}

	struct Card
	{
		V3 root, normal, way;
		double length, wide, lift, tint, shown, rank;
		int parts;
		bool falls = false;      // (its end hangs, clear of the head)
	};

	void lay(Mesh& m, const Card& c, const Skull& k, const Hold& h, const std::function<V3(const V3&, const V3&)>& flow, double keep, Dice& d)
	{
		const int tuft = static_cast<int>(d.next() * 4) % 4;
		const bool turned = d.next() < 0.5;
		V3 p = c.root, n = c.normal, way = c.way;
		const double step = c.length / c.parts, crook = d.in(-0.25, 0.25);
		int last[2] = {-1, -1};
		for (int i = 0; i <= c.parts; ++i)
		{
			const double t = static_cast<double>(i) / c.parts;
			const V3 across = unit(cross(n, way));
			const double wide = c.wide * (t < 0.01 ? 0.8 : 1.0);
			// (Rolled a little about its own length, so that no two lie in one plane.)
			const V3 a = unit(across + n * crook) * (wide / 2);
			int now[2];
			for (int e = 0; e < 2; ++e)
			{
				const double u = (tuft + (turned ? 1 - e : e)) / 4.0;
				now[e] = m.add(p + a * (e ? 1.0 : -1.0), way, u, t, h, {c.shown, c.tint, t, c.rank}, c.falls ? t : 0.12 * t, 0);
			}
			if (i > 0)
			{
				m.face(last[0], last[1], now[1], STRAND);
				m.face(last[0], now[1], now[0], STRAND);
			}
			last[0] = now[0];
			last[1] = now[1];
			if (i == c.parts)
			{
				break;
			}
			const V3 o = unit(p - k.middle);
			V3 f = flow(p, o);
			const double up = c.lift * (1 - t) * (1 - t);
			way = unit(f * std::cos(up) + o * std::sin(up));
			p += way * step;
			if (!c.falls || p.y > k.middle.y - 0.045)
			{
				const double out = k.outside(p), least = keep * (0.5 + 0.5 * t);
				if (out < least)
				{
					p = k.pushed(p, least);
				}
			}
			n = unit(p - k.middle);
			n = unit(n - way * dot(n, way));
		}
	}
}

Style styleOf(const std::string& avatar, int face)
{
	Style s;
	if (avatar.rfind("female", 0) == 0)
	{
		s.way = face == 0 ? Style::TAIL : face == 1 ? Style::BUN : Style::BOB;
		s.top = s.side = 0.15;
		s.lift = 0.05;
		s.cards = face == 2 ? 1000 : 700;
		s.wide = face == 2 ? 0.013 : 0.012;
		return s;
	}
	const std::string who = avatar.substr(avatar.size() - 2);
	if (who == "03" || who == "05")
	{
		// The old: gone back at the temples, gone from the crown, or combed back thin.
		s.back = face == 1 ? 0.02 : 0.014;
		s.top = face == 2 ? 0.042 : 0.018;
		s.side = 0.012;
		s.bald = face == 1 ? 1 : 0;
		s.way = face == 2 ? Style::SWEPT : Style::CROWN;
		s.lift = face == 2 ? 0.25 : 0.45;
		s.cards = face == 1 ? 760 : 1200;
		return s;
	}
	if (who == "04")
	{
		s.way = face == 2 ? Style::CROWN : Style::CURLS;
		s.top = face == 1 ? 0.024 : 0.015;
		s.side = face == 1 ? 0.013 : 0.008;
		s.lift = 0.95;
		s.cards = 1500;
		s.wide = 0.0075;
		return s;
	}
	// The young: cropped; parted at the side; brushed up and back.
	const int turn = (face + (who == "02" ? 1 : who == "08" ? 2 : 0)) % 3;
	s.way = turn == 0 ? Style::CROWN : turn == 1 ? Style::PART : Style::SWEPT;
	s.top = turn == 0 ? 0.021 : turn == 1 ? 0.046 : 0.040;
	s.side = turn == 0 ? 0.008 : 0.011;
	s.lift = turn == 0 ? 0.60 : turn == 1 ? 0.38 : 0.62;
	s.cards = turn == 0 ? 1450 : 1250;
	return s;
}

double grows(const V3& r, bool female, const Style& s)
{
	// The line it grows down to, by how far round from the brow: over the forehead, back at the temple, down before
	// the ear, over it, and behind it to the nape.
	const double z = r.z + 0.074, round = std::atan2(std::abs(r.x), z) * 180 / PI;
	static const double man[][2] = {{0, 0.066}, {18, 0.067}, {32, 0.066}, {44, 0.048}, {54, 0.024}, {62, 0.000}, {70, -0.022}, {77, -0.022}, {81, 0.020}, {104, 0.026}, {114, 0.006}, {122, -0.036}, {140, -0.070}, {180, -0.078}};
	static const double woman[][2] = {{0, 0.064}, {18, 0.063}, {32, 0.056}, {46, 0.040}, {58, 0.024}, {68, 0.016}, {77, 0.016}, {82, 0.022}, {104, 0.026}, {114, 0.006}, {124, -0.040}, {140, -0.066}, {180, -0.074}};
	const auto& line = female ? woman : man;
	double low = line[13][1];
	for (int i = 0; i + 1 < (female ? 13 : 14); ++i)
	{
		if (round >= line[i][0] && round <= line[i + 1][0])
		{
			low = mix(line[i][1], line[i + 1][1], (round - line[i][0]) / (line[i + 1][0] - line[i][0]));
			break;
		}
		low = line[i + 1][1];
	}
	low += s.back * (smooth(75, 45, round) + 0.9 * smooth(50, 38, round) * smooth(15, 32, round));
	low += 0.0025 * wander(r, 0.006) + 0.002 * wander(r, 0.017);
	double much = smooth(low - 0.002, low + 0.007, r.y);
	if (s.bald > 0)
	{
		much *= 1 - s.bald * smooth(0.052, 0.074, r.y + 0.004 * wander(r, 0.012) - 0.012 * smooth(110, 150, round));
	}
	return much;
}

void locks(Mesh& m, const Skeleton& s, const Style& how, bool beard, uint64_t seed)
{
	const Skull k = skullOf(s);
	const V3 e = s.at("eye_l"), eyes{0, e.y, e.z};
	const bool female = s.female;
	Hold h;
	h.bone[0] = s.find("head");
	Dice d(seed);
	// The scalp's and the jaw's faces by their size: a root falls on each as often as it is wide.
	struct Patch { std::array<int, 3> t; double upTo; };
	std::vector<Patch> scalp, jaw;
	double all[2] = {0, 0};
	const Mesh base = m;
	for (size_t t = 0; t < base.tri.size(); ++t)
	{
		if (base.slot[t] != HEAD)
		{
			continue;
		}
		const auto& q = base.tri[t];
		const V3 a = base.p[static_cast<size_t>(q[0])], b = base.p[static_cast<size_t>(q[1])], c = base.p[static_cast<size_t>(q[2])], r = (a + b + c) * (1.0 / 3) - eyes;
		const double size = len(cross(b - a, c - a));
		// (Nor on what the mouth and the eyes have within.)
		if (dot((base.n[static_cast<size_t>(q[0])] + base.n[static_cast<size_t>(q[1])] + base.n[static_cast<size_t>(q[2])]), a - k.middle) < 0 || k.outside(a) < -0.045)
		{
			continue;
		}
		if (r.y > -0.10 && (r.z < 0.03 || r.y > 0.03))
		{
			scalp.push_back({q, all[0] += size});
		}
		if (beard && r.y < 0.0 && r.y > -0.16)
		{
			jaw.push_back({q, all[1] += size});
		}
	}
	const auto pick = [&](const std::vector<Patch>& of, double sum, V3& at, V3& n) {
		const double w = d.next() * sum;
		const auto it = std::lower_bound(of.begin(), of.end(), w, [](const Patch& p, double v) { return p.upTo < v; });
		const auto& q = (it == of.end() ? of.back() : *it).t;
		double a = d.next(), b = d.next();
		if (a + b > 1)
		{
			a = 1 - a;
			b = 1 - b;
		}
		const size_t i = static_cast<size_t>(q[0]), j = static_cast<size_t>(q[1]), l = static_cast<size_t>(q[2]);
		at = base.p[i] * (1 - a - b) + base.p[j] * a + base.p[l] * b;
		n = unit(base.n[i] * (1 - a - b) + base.n[j] * a + base.n[l] * b);
	};
	// Where it is gathered behind, the crown it grows round, the parting.
	const V3 knot = k.on(V3{0, how.way == Style::BUN ? -0.30 : 0.10, -1}, 0.004), whorl = k.on(V3{0.12, 0.80, -0.62}, 0);
	const auto combed = [&](const V3& p, const V3& o) {
		const V3 r = p - eyes;
		V3 f;
		const double high = smooth(0.045, 0.085, r.y);
		switch (how.way)
		{
		case Style::TAIL:
		case Style::BUN:
			f = knot - p;
			break;
		case Style::BOB:
			// From the parting down over the ears and to the neck.
			f = V3{(p.x + 0.018 > 0 ? 1.0 : -1.0) * high * 1.6, -1, -0.45 * high - 0.12 - 0.9 * smooth(-0.03, 0.03, r.z)};
			break;
		case Style::PART:
			f = mix(V3{p.x * 2, -1, -0.25}, V3{0.95, -0.1, 0.35 - 6 * std::max(0.0, -r.z - 0.03)}, high * smooth(-0.13, -0.08, r.z));
			break;
		case Style::SWEPT:
			f = mix(V3{0, -0.75, -0.65}, V3{0.12, 0.2, -1}, high);
			break;
		default:
			f = p - whorl;
			f.y -= 0.02 + 0.03 * (1 - high);
		}
		f = f - o * dot(f, o);
		return unit(f);
	};
	const int want = how.cards;
	for (int made = 0, tries = 0; made < want && tries < want * 40; ++tries)
	{
		V3 at, n;
		pick(scalp, all[0], at, n);
		const V3 r = at - eyes;
		const double much = grows(r, female, how);
		// (Not on the ears.)
		if (d.next() > much || k.outside(at) > 0.007)
		{
			continue;
		}
		const V3 o = unit(at - k.middle);
		Card c;
		c.root = at - o * 0.0010;
		c.normal = o;
		V3 f = combed(at, o);
		const bool curls = how.way == Style::CURLS, tied = how.way == Style::TAIL || how.way == Style::BUN;
		const double stray = curls ? PI : tied ? 0.05 : how.way == Style::BOB ? 0.10 : 0.30;
		f = turn(o, d.in(-stray, stray)) * f;
		c.lift = how.lift * d.in(0.7, 1.25) * (tied || how.way == Style::BOB ? 1 : mix(0.55, 1.0, smooth(0.01, 0.07, r.y)));
		const double high = smooth(0.028, 0.075, r.y - 0.3 * std::max(0.0, -r.z - 0.10));
		c.length = mix(how.side, how.top, high) * d.in(0.75, 1.15) * mix(0.6, 1, much);
		c.parts = c.length > 0.03 ? 3 : 2;
		c.wide = how.wide * d.in(0.8, 1.2);
		if (tied)
		{
			c.length = std::min(len(knot - at) * 1.12, 0.17);
			c.parts = c.length > 0.08 ? 5 : 3;
		}
		else if (how.way == Style::BOB)
		{
			c.length = std::max(0.05, r.y + 0.105 + d.in(-0.012, 0.012)) * mix(1.0, 1.18, smooth(0.05, 0.10, r.y));
			c.parts = 6;
			c.falls = true;
		}
		c.way = unit(f * std::cos(c.lift) + o * std::sin(c.lift));
		c.tint = clamp(0.5 + 0.18 * wander(r, 0.013) + d.in(-0.22, 0.22), 0, 1);
		c.shown = 0;
		c.rank = d.next();
		lay(m, c, k, h, [&](const V3& p, const V3& q) {
			V3 g = combed(p, q);
			if (curls)
			{
				g = turn(q, 3.0 * wander(p - eyes, 0.004)) * g;
			}
			if (c.falls && p.y < k.middle.y)
			{
				g = unit(V3{-5.5 * p.x * smooth(0.055, 0.085, std::abs(p.x)), -1, p.z > k.middle.z ? -0.22 : 0.10});
			}
			return g;
		}, tied ? 0.0035 + 0.003 * c.rank : how.way == Style::BOB ? 0.006 + 0.006 * c.rank : 0.0025 + 0.004 * c.rank, d);
		++made;
	}
	if (how.way == Style::TAIL)
	{
		const V3 out = unit(knot - k.middle);
		for (int i = 0; i < 90; ++i)
		{
			Card c;
			const double a = d.in(0, 2 * PI), wide = std::sqrt(d.next());
			const V3 x{1, 0, 0}, y = cross(out, x);
			c.root = knot + (x * std::cos(a) + y * std::sin(a)) * (0.013 * wide) + out * 0.004;
			c.normal = unit(x * std::cos(a) + y * std::sin(a));
			c.length = d.in(0.13, 0.20);
			c.wide = 0.016;
			c.parts = 6;
			c.tint = d.in(0.3, 0.7);
			c.shown = 0;
			c.rank = d.next();
			// (Out from the band, and down with its own weight.)
			V3 p = c.root, way = unit(out + c.normal * 0.35 * wide);
			const int tuft = static_cast<int>(d.next() * 4) % 4;
			int last[2] = {-1, -1};
			for (int j = 0; j <= c.parts; ++j)
			{
				const double t = static_cast<double>(j) / c.parts;
				const V3 side = unit(cross(way, c.normal)) * (c.wide * (0.6 + 0.4 * std::sin(PI * std::min(1.0, t + 0.2))) / 2);
				const int now[2] = {m.add(p - side, way, tuft / 4.0, t, h, {0, c.tint, t, c.rank}, t, 0), m.add(p + side, way, (tuft + 1) / 4.0, t, h, {0, c.tint, t, c.rank}, t, 0)};
				if (j > 0)
				{
					m.face(last[0], last[1], now[1], STRAND);
					m.face(last[0], now[1], now[0], STRAND);
				}
				last[0] = now[0];
				last[1] = now[1];
				p += way * (c.length / c.parts);
				way = unit(way + V3{0, -0.95, 0.10} * (0.55 + 0.4 * t) - c.normal * 0.10);
			}
		}
	}
	if (how.way == Style::BUN)
	{
		const V3 middle = knot + unit(knot - k.middle) * 0.016, axis = unit(knot - k.middle);
		const double big = 0.031;
		for (int i = 0; i < 150; ++i)
		{
			Card c;
			const V3 o = unit(V3{d.in(-1, 1), d.in(-1, 1), d.in(-1, 1)});
			V3 p = middle + o * big, way = unit(turn(o, d.in(-0.35, 0.35)) * unit(cross(axis, o)));
			c.tint = d.in(0.3, 0.7);
			c.rank = d.next();
			const int tuft = static_cast<int>(d.next() * 4) % 4;
			int last[2] = {-1, -1};
			for (int j = 0; j <= 4; ++j)
			{
				const double t = j / 4.0;
				const V3 n = unit(p - middle), side = unit(cross(n, way)) * 0.007;
				const int now[2] = {m.add(p - side, way, tuft / 4.0, t * 0.8, h, {0, c.tint, t, c.rank}, 0, 0), m.add(p + side, way, (tuft + 1) / 4.0, t * 0.8, h, {0, c.tint, t, c.rank}, 0, 0)};
				if (j > 0)
				{
					m.face(last[0], last[1], now[1], STRAND);
					m.face(last[0], now[1], now[0], STRAND);
				}
				last[0] = now[0];
				last[1] = now[1];
				p = middle + unit(p + way * 0.013 - middle) * (big + 0.003 * c.rank);
				way = unit(way - unit(p - middle) * dot(way, unit(p - middle)));
			}
		}
	}
	if (beard && !jaw.empty())
	{
		for (int made = 0, tries = 0; made < 620 && tries < 40000; ++tries)
		{
			V3 at, n;
			pick(jaw, all[1], at, n);
			const V3 r = at - eyes;
			const double much = beardAt(r);
			if (d.next() > much)
			{
				continue;
			}
			// Down and a little forward; from the lip outward; under the chin forward.
			const bool lip = r.y > -0.068 && r.z > 0.0 && std::abs(r.x) < 0.035;
			V3 f = lip ? V3{r.x * 40, -0.8, 0.1} : V3{r.x * 3, -1, r.y < -0.115 ? 0.9 : 0.25};
			f = turn(n, d.in(-0.35, 0.35)) * unit(f - n * dot(f, n));
			Card c;
			c.root = at - n * 0.0008;
			c.normal = n;
			c.lift = d.in(0.35, 0.7);
			c.length = (lip ? 0.0075 : mix(0.0075, 0.014, smooth(-0.06, -0.115, r.y))) * d.in(0.75, 1.2);
			c.wide = 0.0065;
			c.tint = clamp(0.5 + d.in(-0.3, 0.3), 0, 1);
			c.shown = mix(0.56, 0.95, d.next()) * mix(1.15, 0.95, much);
			c.rank = d.next();
			const int tuft = static_cast<int>(d.next() * 4) % 4;
			V3 p = c.root;
			int last[2] = {-1, -1};
			for (int j = 0; j <= 2; ++j)
			{
				const double t = j / 2.0, up = c.lift * (1 - 0.6 * t);
				const V3 way = unit(f * std::cos(up) + n * std::sin(up)), side = unit(cross(n, way)) * (c.wide / 2);
				const int now[2] = {m.add(p - side, way, tuft / 4.0, t, h, {c.shown, c.tint, t, c.rank}, 0, 0), m.add(p + side, way, (tuft + 1) / 4.0, t, h, {c.shown, c.tint, t, c.rank}, 0, 0)};
				if (j > 0)
				{
					m.face(last[0], last[1], now[1], STRAND);
					m.face(last[0], now[1], now[0], STRAND);
				}
				last[0] = now[0];
				last[1] = now[1];
				p += way * (c.length / 2);
			}
			++made;
		}
	}
}

Mesh onlyOf(const Mesh& m, bool strands)
{
	Mesh out;
	std::vector<int> mine(m.p.size(), -1);
	std::vector<uint8_t> has(m.p.size(), 0);
	for (size_t t = 0; t < m.tri.size(); ++t)
	{
		if ((m.slot[t] == STRAND) == strands)
		{
			for (const int i : m.tri[t])
			{
				has[static_cast<size_t>(i)] = 1;
			}
		}
	}
	// (In the order they were: a card's corners go two by two.)
	for (size_t i = 0; i < m.p.size(); ++i)
	{
		if (has[i])
		{
			mine[i] = out.add(m.p[i], m.n[i], m.u[i], m.v[i], m.hold[i], m.c[i], m.u1[i], m.v1[i]);
		}
	}
	for (size_t t = 0; t < m.tri.size(); ++t)
	{
		if ((m.slot[t] == STRAND) == strands)
		{
			out.face(mine[static_cast<size_t>(m.tri[t][0])], mine[static_cast<size_t>(m.tri[t][1])], mine[static_cast<size_t>(m.tri[t][2])], m.slot[t]);
		}
	}
	return out;
}

Mesh fewerLocks(const Mesh& m, double part)
{
	Mesh all = m, out;
	const double wider = std::min(3.0, 1 / std::sqrt(part));
	for (size_t i = 0; i + 1 < all.p.size(); i += 2)
	{
		const V3 mid = (all.p[i] + all.p[i + 1]) * 0.5;
		all.p[i] = mid + (all.p[i] - mid) * wider;
		all.p[i + 1] = mid + (all.p[i + 1] - mid) * wider;
	}
	std::vector<int> mine(all.p.size(), -1);
	for (size_t t = 0; t < all.tri.size(); ++t)
	{
		const auto& q = all.tri[t];
		if (all.c[static_cast<size_t>(q[0])][3] > part)
		{
			continue;
		}
		int k[3];
		for (size_t i = 0; i < 3; ++i)
		{
			const size_t v = static_cast<size_t>(q[i]);
			if (mine[v] < 0)
			{
				mine[v] = out.add(all.p[v], all.n[v], all.u[v], all.v[v], all.hold[v], all.c[v], all.u1[v], 0);
			}
			k[i] = mine[v];
		}
		out.face(k[0], k[1], k[2], STRAND);
	}
	return out;
}

Picture tufts()
{
	constexpr int W = 512, H = 512, COLUMN = W / 4;
	std::vector<double> much(static_cast<size_t>(W * H), 0), light(much.size(), 0.5);
	Dice d(77);
	for (int c = 0; c < 4; ++c)
	{
		const int hairs = c == 3 ? 26 : 38 + 4 * c;
		for (int i = 0; i < hairs; ++i)
		{
			const double root = COLUMN * d.in(0.06, 0.94), lean = d.in(-0.10, 0.10) * COLUMN, curl = d.in(0.01, 0.045) * COLUMN, turns = d.in(0.6, 2.2), at = d.in(0, 6.28);
			const double end = d.in(0.55, 1.0), thick = d.in(0.9, 1.7), bright = d.in(0.25, 1.0);
			for (int y = 0; y < static_cast<int>(H * end); ++y)
			{
				const double t = static_cast<double>(y) / H, own = t / end;
				// (Drawn together towards the tip, as a lock is.)
				double x = mix(root, COLUMN * 0.5 + (root - COLUMN * 0.5) * 0.45, own * own) + lean * t + curl * std::sin(at + turns * 6.28 * t);
				x = clamp(x, 2, COLUMN - 3);
				const double half = thick * (1 - 0.75 * own * own);
				for (int xx = static_cast<int>(x - half - 1); xx <= static_cast<int>(x + half + 1); ++xx)
				{
					if (xx < 0 || xx >= COLUMN)
					{
						continue;
					}
					const double cover = clamp(half + 0.5 - std::abs(xx + 0.5 - x), 0, 1);
					const size_t o = static_cast<size_t>(y) * W + static_cast<size_t>(c * COLUMN + xx);
					if (cover > much[o] * 0.8)
					{
						light[o] = mix(light[o], bright * (0.8 + 0.2 * (1 - std::abs(xx + 0.5 - x) / (half + 0.5))), cover);
					}
					much[o] = std::max(much[o], cover);
				}
			}
		}
	}
	Picture p(W, H);
	for (size_t i = 0; i < much.size(); ++i)
	{
		p.px[i * 4] = p.px[i * 4 + 1] = p.px[i * 4 + 2] = static_cast<uint8_t>(clamp(light[i], 0, 1) * 255);
		p.px[i * 4 + 3] = static_cast<uint8_t>(clamp(much[i], 0, 1) * 255);
	}
	return p;
}
