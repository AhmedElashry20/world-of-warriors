// The things that lie about to be taken and what a soldier dresses his wounds with, made here out of
// formulas (forge.h): nobody's models, no maker's marks. sh Tools/make_kit.sh builds and runs it:
//   kit <out folder> [only the things whose names begin so]
// Each piece of a thing is <out>/<thing>.<piece>.kit (Tools/import_kit.py brings them in). A thing
// lies as it lies on the ground, +Y up; what is held in a hand lies along +Y.
#include "forge.h"

#include <cstring>

using namespace forge;

namespace
{

using Parts = std::vector<Part>;
using Coat = std::function<Paint(const V&, const V&)>;

// One stuff all over, a little lighter and darker from place to place as anything used is.
Coat of(const char* html, double rough, double metal, double weave, double spread = 0.10, double lump = 40.0)
{
	const V c = hue(html);
	return [=](const V& p, const V&)
	{
		const double k = 1.0 + spread * forge::rough(p * lump, 3);
		return Paint{c * k, clamp(rough + 0.08 * noise(p * lump * 1.7), 0.03, 1.0), metal, weave};
	};
}
const V Everywhere{1, 1, 1};

Part part(const char* name, const V& lo, const V& hi, double cell, int most, Coat paint, Field f)
{
	return {name, std::move(f), lo, hi, cell, most, std::move(paint)};
}
// A box of space about a middle.
Part about(const char* name, const V& mid, const V& half, double cell, int most, Coat paint, Field f)
{
	return part(name, mid - half, mid + half, cell, most, std::move(paint), std::move(f));
}
// The same thing, moved and turned.
Parts moved(const Parts& in, const V& to, const Turn& t, const char* rename = nullptr)
{
	Parts out;
	for (const Part& s : in)
	{
		Part m = s;
		m.name = rename ? rename : s.name;
		m.shape = at(to, t, s.shape);
		const Coat paint = s.paint;
		m.paint = [paint, to, t](const V& p, const V& n) { return paint(t.in(p - to), t.in(n)); };
		V lo{1e9, 1e9, 1e9}, hi{-1e9, -1e9, -1e9};
		for (int k = 0; k < 8; ++k)
		{
			const V c = to + t.out({k & 1 ? s.lo.x : s.hi.x, k & 2 ? s.lo.y : s.hi.y, k & 4 ? s.lo.z : s.hi.z});
			lo = {std::min(lo.x, c.x), std::min(lo.y, c.y), std::min(lo.z, c.z)};
			hi = {std::max(hi.x, c.x), std::max(hi.y, c.y), std::max(hi.z, c.z)};
		}
		m.lo = lo;
		m.hi = hi;
		out.push_back(m);
	}
	return out;
}
void put(Parts& to, const Parts& more) { to.insert(to.end(), more.begin(), more.end()); }

// A band following a line: `up` its face at each point, half as wide and thick as `wide` and `thick`.
Field band(std::vector<V> line, std::vector<V> up, double wide, double thick)
{
	struct Bit { V a, along, face, side; double half; };
	std::vector<Bit> bits;
	for (size_t i = 0; i + 1 < line.size(); ++i)
	{
		const V d = line[i + 1] - line[i], along = d.unit();
		const V face0 = (up[std::min(i, up.size() - 1)] + up[std::min(i + 1, up.size() - 1)]).unit();
		const V side = along.cross(face0).unit();
		bits.push_back({(line[i] + line[i + 1]) * 0.5, along, side.cross(along), side, d.len() * 0.5});
	}
	return [bits, wide, thick](const V& p)
	{
		double best = 1e9;
		for (const Bit& b : bits)
		{
			const V q = p - b.a;
			const double d = box({q.dot(b.side), q.dot(b.face), q.dot(b.along)}, {wide, thick, b.half + thick * 0.6}, thick * 0.8);
			best = best > 1e8 ? d : join(best, d, thick * 0.6);
		}
		return best;
	};
}
std::vector<V> curve(const std::vector<V>& knots, int each_)
{
	// (Through every knot: Catmull and Rom's.)
	std::vector<V> out;
	const int n = static_cast<int>(knots.size());
	const auto k = [&](int i) { return knots[static_cast<size_t>(std::max(0, std::min(n - 1, i)))]; };
	for (int i = 0; i + 1 < n; ++i)
	{
		for (int j = 0; j < each_; ++j)
		{
			const double t = static_cast<double>(j) / each_, t2 = t * t, t3 = t2 * t;
			out.push_back((k(i) * 2.0 + (k(i + 1) - k(i - 1)) * t + (k(i - 1) * 2.0 - k(i) * 5.0 + k(i + 1) * 4.0 - k(i + 2)) * t2 + (k(i) * 3.0 - k(i - 1) - k(i + 1) * 3.0 + k(i + 2)) * t3) * 0.5);
		}
	}
	out.push_back(knots.back());
	return out;
}
Field wire(std::vector<V> line, double r)
{
	return [line, r](const V& p)
	{
		double d = 1e9;
		for (size_t i = 0; i + 1 < line.size(); ++i)
		{
			d = std::min(d, capsule(p, line[i], line[i + 1], r));
		}
		return d;
	};
}

// Webbing sewn on `base` in rows across (at each z of `rows`), tacked down every 38 mm: what pouches
// are hung on. Only where `|x|` is within `half`.
Field webbing(Field base, std::vector<double> rows, double half, double wide = 0.0125)
{
	return [=](const V& p)
	{
		double near = 1e9;
		for (double z : rows)
		{
			near = std::min(near, std::fabs(p.z - z) - wide);
		}
		if (near > 0.004)
		{
			return near;
		}
		const double lift = 0.0016 + 0.0016 * std::pow(std::fabs(std::sin(p.x / 0.038 * Pi)), 0.6);
		return both(both(base(p) - lift, near, 0.0008), std::fabs(p.x) - half, 0.001);
	};
}

// A cloth bag: a box with soft corners, swollen in the middle, its cloth in folds.
Field bag(const V& half, double round, double swell, double fold, double seed, double lump = 14.0)
{
	return [=](const V& p)
	{
		const double u = clamp(1.0 - (p.x * p.x) / (half.x * half.x), 0.0, 1.0), w = clamp(1.0 - (p.z * p.z) / (half.z * half.z), 0.0, 1.0);
		const double v = clamp(1.0 - (p.y * p.y) / (half.y * half.y), 0.0, 1.0);
		const double base = box(p, half, round);
		if (base > swell + fold + 0.01)
		{
			return base - swell - fold;
		}
		const double out = swell * std::max(std::sqrt(u * w), std::max(std::sqrt(u * v), std::sqrt(v * w)));
		const V q = p * lump + V{seed, seed * 1.7, seed * 0.3};
		return base - out - fold * (0.65 * folds(q) + 0.35 * forge::rough(q * 2.3, 2));
	};
}

// Thread along a line on a surface: short stitches laid on it, found by looking down from `from`.
void sew(Mesh& to, const Field& on, const std::vector<V>& path, const V& down, const V& colour, double step = 0.0048, double r = 0.00045)
{
	double carry = 0.0;
	for (size_t i = 0; i + 1 < path.size(); ++i)
	{
		const V d = path[i + 1] - path[i];
		const double l = d.len();
		double s = carry;
		for (; s < l; s += step)
		{
			V a = path[i] + d.unit() * s, b = a + d.unit() * (step * 0.68);
			bool bOn = true;
			for (V* q : {&a, &b})
			{
				for (int k = 0; k < 60; ++k)
				{
					const double e = on(*q);
					*q = *q + down * (e * 0.8);
					if (std::fabs(e) < 0.00005)
					{
						break;
					}
				}
				bOn = bOn && std::fabs(on(*q)) < 0.0004;
			}
			if (!bOn || (b - a).len() > step * 1.6)
			{
				continue;
			}
			const V n = slope(on, (a + b) * 0.5, 0.0006), along = (b - a).unit(), side = along.cross(n).unit();
			a = a + n * (r * 0.35);
			b = b + n * (r * 0.35);
			const int from = static_cast<int>(to.p.size());
			for (int e = 0; e < 4; ++e)
			{
				const double t = e / 3.0, w = e == 0 || e == 3 ? 0.35 : 1.0;
				for (int k = 0; k < 5; ++k)
				{
					const double f = Pi * k / 4.0;
					const V o = side * std::cos(f) + n * std::sin(f);
					to.p.push_back(mix(a, b, t) + o * (r * w) - n * (e == 0 || e == 3 ? r : 0.0));
					to.n.push_back(o);
					to.c.push_back({colour, 0.75, 0.0, 0.0});
					to.uv.push_back({0.0, 0.0});
					to.shade.push_back(0.9);
					to.edge.push_back(0.0);
				}
			}
			for (int e = 0; e < 3; ++e)
			{
				for (int k = 0; k < 4; ++k)
				{
					const int q = from + e * 5 + k;
					to.t.push_back({q, q + 1, q + 5});
					to.t.push_back({q + 1, q + 6, q + 5});
				}
			}
		}
		carry = s - l;
	}
}

// ---- What wounds are dressed with -------------------------------------------------------------

const char* const Gauze = "d8d0bd";

// A roll of gauze along Y, its cloth wound round and round, its last turn's end lying on it.
Parts roll(const char* piece = "body", double r = 0.0208, double half = 0.0355, const char* colour = Gauze)
{
	const auto shape = [r, half](const V& p)
	{
		const double a = std::atan2(p.z, p.x) / (2.0 * Pi) + 0.5, d = std::hypot(p.x, p.z);
		const double turn = (d - a * 0.0011) / 0.0013;
		const double ridge = std::fabs(turn - std::floor(turn) - 0.5) * 2.0;
		const double loose = 0.0006 * noise({p.x * 90.0, p.y * 60.0, p.z * 90.0});
		const double side = d - r - a * 0.0011 - loose - 0.0004 * std::cos(p.y / half * 7.0 + a * 9.0);
		const double end = std::fabs(p.y + 0.0011 * noise({a * 7.0, std::floor(turn) * 0.7, 3.0})) - half + 0.00065 * (1.0 - ridge) + 0.0016 * smooth(r - 0.006, r + 0.001, d);
		const double core = 0.0035 - d;
		return both(both(side, end, 0.0012), core, 0.0008);
	};
	return {about(piece, {0, 0, 0}, {r + 0.003, half + 0.002, r + 0.003}, 0.00055, 5200, of(colour, 0.95, 0.0, 2.0, 0.06, 60.0), shape)};
}

// A medic's injector along Y, its needle down. Its window shows what is left in it: the medicine is a
// piece of its own, drawn in as it empties.
Parts injector()
{
	const Coat olive = of("4f5638", 0.5, 0.0, 4.0), dark = of("202124", 0.55, 0.0, 4.0);
	Parts out;
	const Field body = lathe({{0.0118, 0.006}, {0.0142, 0.0085}, {0.0142, 0.0660}, {0.0132, 0.0675}, {0.0132, 0.0700}, {0.0139, 0.0710}, {0.0139, 0.0815}, {0.0118, 0.0860}});
	out.push_back(about("body", {0, 0.046, 0}, {0.018, 0.042, 0.018}, 0.0005, 5000, olive, [body](const V& p)
	{
		// (Flutes for the fingers up its sides.)
		const double a = std::atan2(p.z, p.x);
		const double flute = 0.0007 * smooth(0.55, 0.95, std::cos(a * 12.0)) * smooth(0.012, 0.016, p.y) * smooth(0.063, 0.058, p.y);
		return body(p) + flute;
	}));
	// The flange the fingers bear on.
	out.push_back(about("body", {0, 0.0085, 0}, {0.024, 0.004, 0.024}, 0.0005, 1400, dark, [](const V& p) { return both(cyl(p - V{0, 0.0085, 0}, 0.0205, 0.0016, 0.0009), std::fabs(p.x) - 0.0165, 0.002); }));
	// The end the thumb pushes, a ring of dark rubber.
	out.push_back(about("body", {0, 0.0835, 0}, {0.012, 0.007, 0.012}, 0.0005, 900, dark, lathe({{0.0085, 0.0800}, {0.0085, 0.0875}, {0.0065, 0.0890}})));
	// The glass, empty: pale and clear; its four ribs.
	out.push_back(about("body", {0, -0.018, 0}, {0.016, 0.028, 0.016}, 0.0005, 1600, of("9fb0b4", 0.07, 0.0, 0.0, 0.02), [](const V& p) { return cyl(p - V{0, -0.0175, 0}, 0.0101, 0.0245, 0.0006); }));
	out.push_back(about("body", {0, -0.018, 0}, {0.016, 0.029, 0.016}, 0.0005, 2600, olive, [](const V& p)
	{
		const V q{std::fabs(p.x), p.y, std::fabs(p.z)};
		const V d{(q.x + q.z) * 0.70710678, p.y, (q.z - q.x) * 0.70710678};
		const double rib = both(box(d - V{0.0117, -0.018, 0.0}, {0.0016, 0.0255, 0.0022}, 0.0007), std::hypot(p.x, p.z) - 0.0131, 0.0005);
		return std::min(rib, both(std::fabs(p.y + 0.0175) - 0.0010, std::fabs(std::hypot(p.x, p.z) - 0.0117) - 0.0012, 0.0004));
	}));
	out.push_back(about("body", {0, -0.05, 0}, {0.016, 0.014, 0.016}, 0.0005, 1800, olive, lathe({{0.0044, -0.0585}, {0.0062, -0.0545}, {0.0124, -0.0452}, {0.0130, -0.0440}, {0.0130, -0.0400}, {0.0112, -0.0392}})));
	out.push_back(about("needle", {0, -0.071, 0}, {0.0022, 0.0155, 0.0022}, 0.00025, 260, of("c9ccd0", 0.18, 1.0, 0.0, 0.0), [](const V& p) { return cut(cyl(p - V{0, -0.071, 0}, 0.0009, 0.0135, 0.0001), (V{0.0, -0.084, 0.0} - p).dot(V{0.94, 0.34, 0.0}), 0.0001); }));
	out.push_back(about("fluid", {0, -0.0175, 0}, {0.0125, 0.026, 0.0125}, 0.0005, 900, of("8a0d10", 0.06, 0.0, 0.0, 0.0), [](const V& p) { return cyl(p - V{0, -0.0175, 0}, 0.01055, 0.0235, 0.0006); }));
	out.push_back(about("stopper", {0, 0.0055, 0}, {0.0125, 0.005, 0.0125}, 0.0004, 500, dark, [](const V& p) { return cyl(p - V{0, 0.0055, 0}, 0.0108, 0.0028, 0.0006); }));
	// The safety cap.
	const Field cap = lathe({{0.0078, -0.0905}, {0.0100, -0.0885}, {0.0138, -0.0475}, {0.0138, -0.0440}, {0.0120, -0.0428}});
	out.push_back(about("cap", {0, -0.067, 0}, {0.017, 0.026, 0.017}, 0.0005, 2200, of("d4571a", 0.42, 0.0, 4.0, 0.05), [cap](const V& p)
	{
		const double a = std::atan2(p.z, p.x);
		return cap(p) - 0.0006 * smooth(0.2, 0.9, std::cos(a * 14.0)) * smooth(-0.087, -0.082, p.y) * smooth(-0.050, -0.055, p.y);
	}));
	return out;
}

Parts bottle()
{
	Parts out;
	const Coat white = of("e6e5dd", 0.32, 0.0, 0.0, 0.03);
	out.push_back(about("body", {0, 0, 0}, {0.027, 0.044, 0.027}, 0.0006, 4200, white, lathe({{0.0195, -0.0402}, {0.0215, -0.0395}, {0.0232, -0.0372}, {0.0232, 0.0235}, {0.0224, 0.0262}, {0.0186, 0.0315}, {0.0176, 0.0330}, {0.0176, 0.0375}}, 0.0003)));
	for (const auto& [y, h] : {std::array<double, 2>{0.0055, 0.0072}, std::array<double, 2>{-0.0150, 0.0072}})
	{
		out.push_back(about("body", {0, y, 0}, {0.026, h + 0.002, 0.026}, 0.0006, 1200, of("1f8a55", 0.55, 0.0, 0.0, 0.04), [y = y, h = h](const V& p) { return both(std::fabs(std::hypot(p.x, p.z) - 0.0230) - 0.0008, std::fabs(p.y - y) - h, 0.0003); }));
	}
	const Field lid = lathe({{0.0224, 0.0330}, {0.0232, 0.0338}, {0.0232, 0.0500}, {0.0216, 0.0522}});
	out.push_back(about("cap", {0, 0.043, 0}, {0.026, 0.011, 0.026}, 0.00055, 4200, of("e0801a", 0.4, 0.0, 0.0, 0.04), [lid](const V& p)
	{
		const double a = std::atan2(p.z, p.x);
		return lid(p) + 0.0007 * smooth(-0.1, 0.5, std::cos(a * 36.0)) * smooth(0.0345, 0.0360, p.y) * smooth(0.0500, 0.0485, p.y);
	}));
	return out;
}

// A capsule of powder, half and half.
Parts pill()
{
	const Field f = [](const V& p) { return std::min(capsule(p, {-0.0045, 0, 0}, {0.0010, 0, 0}, 0.0033), capsule(p, {0.0, 0, 0}, {0.0045, 0, 0}, 0.0031)); };
	return {about("body", {0, 0, 0}, {0.009, 0.004, 0.004}, 0.0004, 500, [](const V& p, const V&) { return Paint{p.x < 0.0008 ? hue("e0801a") : hue("eeece4"), 0.22, 0.0, 0.0}; }, f)};
}

double heart(double x, double y, double s)   // (its middle, half its width `s`)
{
	x = std::fabs(x) / s;
	y = y / s + 0.95;
	double d;
	if (y + x > 1.4142)
	{
		d = std::hypot(x - 0.5, y - 1.2) - 0.52;
	}
	else
	{
		const double m = 0.5 * std::max(x + y, 0.0);
		d = std::min(std::hypot(x, y - 1.25), std::hypot(x - m, y - m)) * (x > y ? 1.0 : -1.0);
	}
	return d * s;
}

// The first-aid pouch, standing on Y, its flap toward +Z: open at the top, rolls and packets in it.
// The flap is a piece of its own, hung at (0, 0.094, -0.026).
Parts pouch(Mesh* thread)
{
	const char* Olive = "5d5b3c";
	const Coat cloth = of(Olive, 0.88, 0.0, 1.0, 0.14, 30.0);
	Parts out;
	const Field full = bag({0.066, 0.094, 0.029}, 0.014, 0.005, 0.0016, 3.0, 22.0);
	const Field body = [full](const V& p)
	{
		const double hollow = box(p - V{0, 0.03, 0}, {0.0600, 0.115, 0.0245}, 0.010);
		const double top = p.y - 0.088 + 0.004 * noise({p.x * 30.0, 1.0, p.z * 30.0});
		return both(cut(full(p), hollow, 0.002), top, 0.002);
	};
	out.push_back(about("body", {0, 0, 0}, {0.076, 0.100, 0.039}, 0.0011, 7000, cloth, body));
	// Its binding: along the mouth and down both sides.
	out.push_back(about("body", {0, 0.088, 0}, {0.074, 0.006, 0.037}, 0.0008, 2400, of("3f3f2b", 0.85, 0.0, 3.0), [full](const V& p) { return both(std::fabs(full(p) + 0.0015) - 0.0028, std::fabs(p.y - 0.086) - 0.0045, 0.0015); }));
	// Belt loops behind.
	for (double x : {-0.032, 0.032})
	{
		out.push_back(about("body", {x, 0.0, -0.036}, {0.016, 0.075, 0.008}, 0.0009, 900, of("3f3f2b", 0.85, 0.0, 3.0), [x](const V& p)
		{
			const double bow = 0.004 * std::fabs(std::sin((p.y + 0.06) / 0.04 * Pi));
			return box(p - V{x, 0.0, -0.0345 - bow}, {0.0125, 0.066, 0.0014}, 0.001);
		}));
	}
	// What is in it.
	for (const Part& s : moved(roll("body", 0.0185, 0.034), {-0.034, 0.066, 0.001}, Turn::about({0, 0, 1}, 4.0)))
	{
		out.push_back(s);
	}
	for (const Part& s : moved(roll("body", 0.0165, 0.034, "b99a72"), {0.004, 0.061, 0.002}, Turn::about({1, 0, 0}, 6.0)))
	{
		out.push_back(s);
	}
	for (int k = 0; k < 3; ++k)
	{
		const double x = 0.031 + 0.0105 * k;
		out.push_back(about("body", {x, 0.062, 0}, {0.008, 0.036, 0.024}, 0.0009, 700, of(k == 1 ? "c8c4b6" : "7c8a6c", 0.35, 0.0, 0.0, 0.06), [x, k](const V& p)
		{
			const V q = Turn::about({0, 0, 1}, 3.0 * (k - 1)).in(p - V{x, 0.060 + 0.003 * k, 0.0});
			return box(q, {0.0036, 0.031, 0.0205}, 0.003) - 0.0010 * folds(q * 60.0 + Everywhere * k);
		}));
	}
	// The flap, shut: over the top and down the front, narrowing to its end.
	const Field flap = [full](const V& p)
	{
		const double over = std::fabs(full(p) - 0.0024) - 0.0016;
		const double end = 0.004 + std::max(0.0, std::fabs(p.x) - 0.030) * 0.9;
		const double front = p.z > 0.0 ? end - p.y : (p.z > -0.0275 ? 0.078 - p.y : 0.080 - p.y);
		return both(over, front, 0.002);
	};
	out.push_back(about("flap", {0, 0.048, 0.004}, {0.078, 0.056, 0.042}, 0.0010, 5200, cloth, flap));
	out.push_back(about("flap", {0, 0.048, 0.004}, {0.079, 0.058, 0.044}, 0.0009, 3400, of("3f3f2b", 0.85, 0.0, 3.0), [full](const V& p)
	{
		const double over = std::fabs(full(p) - 0.0026) - 0.0026;
		const double end = 0.004 + std::max(0.0, std::fabs(p.x) - 0.030) * 0.9;
		const double rim = p.z > 0.0 ? std::fabs(p.y - end - 0.0035) - 0.0045 : 1.0;
		return both(over, rim, 0.0015);
	}));
	// The mark: a red patch, a plain white heart sewn on it.
	const auto face = [full](double x, double y)
	{
		V p{x, y, 0.05};
		for (int k = 0; k < 40; ++k)
		{
			p.z -= (full(p) - 0.0040) * 0.9;
		}
		return p.z;
	};
	const double zc = face(0.0, 0.050);
	out.push_back(about("flap", {0, 0.050, zc}, {0.026, 0.026, 0.008}, 0.00055, 2200, of("a3161a", 0.75, 0.0, 3.0, 0.05), [full](const V& p) { return p.z < 0.0 ? 1.0 : both(std::fabs(full(p) - 0.0044) - 0.0010, rect(p.x, p.y - 0.050, 0.0225, 0.0225, 0.005), 0.0006); }));
	out.push_back(about("flap", {0, 0.050, zc}, {0.020, 0.020, 0.008}, 0.00045, 1800, of("ece8de", 0.8, 0.0, 3.0, 0.03), [full](const V& p) { return p.z < 0.0 ? 1.0 : both(std::fabs(full(p) - 0.0056) - 0.0008, heart(p.x, p.y - 0.0515, 0.0135), 0.0004); }));
	// The snap that shuts it.
	const double zs = face(0.0, 0.0145);
	out.push_back(about("flap", {0, 0.0145, zs}, {0.008, 0.008, 0.005}, 0.0004, 700, of("26261f", 0.32, 0.9, 5.0), [zs](const V& p)
	{
		const V q{p.x, p.z - zs - 0.0006, p.y - 0.0145};
		return join(cyl(q, 0.0062, 0.0011, 0.0008), ellipsoid(q - V{0, 0.0008, 0}, {0.0036, 0.0018, 0.0036}), 0.001);
	}));
	if (thread)
	{
		const V light = hue("8d8a66");
		sew(*thread, body, {{-0.056, 0.074, 0.06}, {-0.056, -0.080, 0.06}, {0.056, -0.080, 0.06}, {0.056, 0.074, 0.06}}, {0, 0, -1}, light);
	}
	return out;
}
void pouchFlapThread(Mesh& to)
{
	const Parts all = pouch(nullptr);
	for (const Part& s : all)
	{
		if (s.name == "flap")
		{
			sew(to, s.shape, {{-0.060, 0.080, 0.07}, {-0.060, 0.043, 0.07}, {-0.029, 0.0155, 0.07}, {0.029, 0.0155, 0.07}, {0.060, 0.043, 0.07}, {0.060, 0.080, 0.07}}, {0, 0, -1}, hue("8d8a66"));
			sew(to, s.shape, {{-0.057, 0.080, 0.07}, {-0.057, 0.0445, 0.07}, {-0.028, 0.0185, 0.07}, {0.028, 0.0185, 0.07}, {0.057, 0.0445, 0.07}, {0.057, 0.080, 0.07}}, {0, 0, -1}, hue("8d8a66"));
			return;
		}
	}
}

// ---- Grenades ---------------------------------------------------------------------------------

// The striker's head they share, its foot at height `y`; the lever down the side to `reach` below it,
// `out` from the middle; the pin and its ring.
Parts fuze(double y, double reach, double out)
{
	Parts p;
	const Coat zinc = of("8b8a82", 0.4, 0.9, 5.0), dark = of("33352c", 0.5, 0.6, 5.0), olive = of("474c33", 0.5, 0.35, 5.0);
	p.push_back(about("body", {0, y + 0.010, 0}, {0.015, 0.0125, 0.015}, 0.0005, 2400, zinc, lathe({{0.0115, y}, {0.0125, y + 0.0010}, {0.0125, y + 0.0060}, {0.0114, y + 0.0070}, {0.0092, y + 0.0072}, {0.0088, y + 0.0190}, {0.0076, y + 0.0210}})));
	p.push_back(about("body", {0, y + 0.0155, 0.002}, {0.010, 0.0095, 0.010}, 0.0005, 1400, dark, [y](const V& q)
	{
		return cut(box(q - V{0, y + 0.0155, 0.002}, {0.0069, 0.0066, 0.0062}, 0.0008), box(q - V{0, y + 0.0215, 0.004}, {0.0045, 0.004, 0.010}, 0.0004), 0.0004);
	}));
	p.push_back(about("body", {0, y + 0.019, 0.0055}, {0.011, 0.003, 0.003}, 0.0004, 400, zinc, [y](const V& q) { return capsule(q, {-0.0082, y + 0.0185, 0.0055}, {0.0082, y + 0.0185, 0.0055}, 0.0019); }));
	std::vector<V> line;
	for (const auto& k : curve({{0, y + 0.0195, 0.0090}, {0, y + 0.0238, 0.0030}, {0, y + 0.0242, -0.0050}, {0, y + 0.0215, -0.0140}, {0, y + 0.0120, -out * 0.82}, {0, y - 0.0040, -out}, {0, y - reach * 0.55, -out - 0.0004}, {0, y - reach, -out + 0.0010}}, 5))
	{
		line.push_back(k);
	}
	std::vector<V> up;
	for (size_t i = 0; i < line.size(); ++i)
	{
		const V along = (line[std::min(i + 1, line.size() - 1)] - line[i ? i - 1 : 0]).unit();
		up.push_back(V{1, 0, 0}.cross(along).unit());
	}
	const Field strip = band(line, up, 0.0060, 0.0009);
	p.push_back(part("lever", {-0.009, y - reach - 0.003, -out - 0.004}, {0.009, y + 0.027, 0.013}, 0.00055, 2200, olive, [strip](const V& q)
	{
		// (A rib pressed up its middle.)
		return strip(q) - 0.0006 * smooth(0.0022, 0.0010, std::fabs(q.x));
	}));
	p.push_back(about("pin", {0, y + 0.0135, 0.0045}, {0.014, 0.003, 0.003}, 0.0003, 260, zinc, [y](const V& q) { return capsule(q, {-0.0115, y + 0.0135, 0.0045}, {0.0115, y + 0.0135, 0.0045}, 0.0011); }));
	const Turn hang = Turn::about({0, 0, 1}, 70.0) * Turn::about({1, 0, 0}, 14.0);
	p.push_back(about("pin", {0.0160, y + 0.0030, 0.0045}, {0.0135, 0.0140, 0.0135}, 0.0004, 1100, zinc, at({0.0160, y + 0.0030, 0.0045}, hang, [](const V& q) { return torus(q, 0.0118, 0.00095); })));
	return p;
}

Parts frag()
{
	Parts out = fuze(0.0285, 0.052, 0.0335);
	const Coat olive = of("4b5133", 0.55, 0.25, 5.0, 0.12);
	out.push_back(about("body", {0, 0, 0}, {0.036, 0.034, 0.036}, 0.0006, 5200, olive, [](const V& p)
	{
		const double a = std::atan2(p.z, p.x);
		const double ball = ellipsoid(p, {0.0318, 0.0305, 0.0318});
		// Cast in lozenges, a seam round the middle.
		const double rows = std::fabs(std::fmod(p.y + 0.2 + 0.00475, 0.0095) - 0.00475), cols = std::fabs(std::sin(a * 6.0)) * std::hypot(p.x, p.z) / 6.0;
		const double groove = 0.0011 * std::max(smooth(0.0016, 0.0004, rows), smooth(0.0016, 0.0004, cols)) * smooth(0.0255, 0.0215, std::fabs(p.y));
		return join(ball + groove, both(std::fabs(p.y) - 0.0012, std::hypot(p.x, p.z) - 0.0326, 0.0006), 0.001);
	}));
	out.push_back(about("body", {0, 0.0242, 0}, {0.024, 0.0035, 0.024}, 0.0005, 900, of("b9962a", 0.55, 0.1, 0.0), [](const V& p) { return both(std::fabs(ellipsoid(p, {0.0320, 0.0307, 0.0320})) - 0.0006, std::fabs(p.y - 0.0242) - 0.0016, 0.0003); }));
	out.push_back(about("body", {0, 0.028, 0}, {0.015, 0.004, 0.015}, 0.0005, 700, olive, [](const V& p) { return cyl(p - V{0, 0.028, 0}, 0.0132, 0.0028, 0.0006); }));
	return out;
}
Parts smoke()
{
	Parts out = fuze(0.054, 0.082, 0.0325);
	out.push_back(about("body", {0, 0, 0}, {0.032, 0.061, 0.032}, 0.0007, 4600, of("5b6349", 0.5, 0.35, 5.0, 0.12), lathe({{0.0240, -0.0550}, {0.0262, -0.0585}, {0.0285, -0.0585}, {0.0297, -0.0565}, {0.0297, -0.0540}, {0.0287, -0.0525}, {0.0287, 0.0525}, {0.0297, 0.0540}, {0.0297, 0.0565}, {0.0285, 0.0585}, {0.0262, 0.0585}, {0.0240, 0.0550}}, 0.0002)));
	for (const auto& [y, h] : {std::array<double, 2>{0.028, 0.0062}, std::array<double, 2>{0.0385, 0.0018}})
	{
		out.push_back(about("body", {0, y, 0}, {0.031, h + 0.002, 0.031}, 0.0006, 1200, of("cfd1c8", 0.55, 0.0, 0.0), [y = y, h = h](const V& p) { return both(std::fabs(std::hypot(p.x, p.z) - 0.0285) - 0.0006, std::fabs(p.y - y) - h, 0.0003); }));
	}
	// The holes the smoke comes out of, taped over.
	for (int k = 0; k < 4; ++k)
	{
		const double a = k * Pi * 0.5 + 0.4;
		const V c{std::cos(a) * 0.0165, 0.0553, std::sin(a) * 0.0165};
		out.push_back(about("body", c, {0.0045, 0.002, 0.0045}, 0.0004, 260, of("a8a48c", 0.6, 0.0, 0.0), [c](const V& p) { return cyl(p - c, 0.0036, 0.0007, 0.0003); }));
	}
	return out;
}
Parts flash()
{
	Parts out = fuze(0.0595, 0.09, 0.0285);
	const Coat steel = of("2c2e30", 0.42, 0.8, 5.0, 0.10);
	out.push_back(about("body", {0, 0, 0}, {0.024, 0.053, 0.024}, 0.00055, 9000, steel, [](const V& p)
	{
		double d = std::fabs(std::hypot(p.x, p.z) - 0.0188) - 0.0019;
		d = both(d, std::fabs(p.y) - 0.051, 0.0004);
		for (int row = 0; row < 4; ++row)
		{
			const double y = -0.0335 + row * 0.0223;
			const double a = std::atan2(p.z, p.x) - (row % 2 ? Pi / 6.0 : 0.0);
			const double s = (a - std::round(a / (Pi / 3.0)) * (Pi / 3.0)) * 0.0205;
			d = cut(d, std::hypot(s, p.y - y) - 0.0058, 0.0008);
		}
		return d;
	}));
	out.push_back(about("body", {0, 0, 0}, {0.018, 0.052, 0.018}, 0.0010, 700, of("0c0c0d", 0.9, 0.0, 0.0), [](const V& p) { return cyl(p, 0.0155, 0.050); }));
	for (double y : {-0.0535, 0.0535})
	{
		out.push_back(about("body", {0, y, 0}, {0.028, 0.0095, 0.028}, 0.0005, 1500, steel, [y](const V& p)
		{
			const double a = std::atan2(p.z, p.x), s = a - std::round(a / (Pi / 3.0)) * (Pi / 3.0);
			const double six = std::hypot(p.x, p.z) * std::cos(s) - 0.0222;
			return both(both(six, std::fabs(p.y - y) - 0.0075, 0.0008), std::hypot(p.x, p.z) - 0.0247 + 0.6 * std::max(0.0, std::fabs(p.y - y) - 0.0055), 0.0008);
		}));
	}
	return out;
}

// ---- Ammunition -------------------------------------------------------------------------------

struct Round { double r, neck, shoulder, body, bullet, rim; };   // metres: radii and heights along it
const Round Short{0.0050, 0.0046, 0.0191, 0.0191, 0.0297, 0.0050};
const Round Middle{0.0048, 0.0031, 0.0362, 0.0440, 0.0574, 0.0048};
const Round Long{0.0059, 0.0043, 0.0395, 0.0510, 0.0700, 0.0060};

// A cartridge standing on its head.
Parts cartridge(const Round& c, double cell = 0.0005, int most = 700)
{
	Parts out;
	const Coat brass = of("b98a3c", 0.26, 1.0, 5.0, 0.08, 90.0), copper = of("a8623c", 0.3, 1.0, 5.0, 0.08, 90.0);
	const Field shell = lathe({{0.0021, 0.0}, {0.0021, 0.0004}, {0.0024, 0.0}, {c.rim - 0.0003, 0.0}, {c.rim, 0.0004}, {c.rim, 0.0012}, {c.rim - 0.0009, 0.0016}, {c.rim - 0.0009, 0.0026}, {c.r, 0.0033}, {c.r, c.shoulder - 0.0002}, {c.neck, std::min(c.shoulder + 0.003, c.body)}, {c.neck, c.body}});
	out.push_back(about("body", {0, c.body * 0.5, 0}, {c.r + 0.001, c.body * 0.5 + 0.001, c.r + 0.001}, cell, most, brass, shell));
	std::vector<std::array<double, 2>> nose;
	for (int k = 0; k <= 8; ++k)
	{
		const double t = k / 8.0;
		nose.push_back({(c.neck - 0.0003) * std::pow(1.0 - t, 0.55) + 0.0004 * t, c.body - 0.001 + (c.bullet - c.body + 0.001) * t});
	}
	nose.insert(nose.begin(), {c.neck - 0.0003, c.body - 0.003});
	out.push_back(about("body", {0, (c.body + c.bullet) * 0.5, 0}, {c.neck + 0.001, (c.bullet - c.body) * 0.5 + 0.004, c.neck + 0.001}, cell, most / 2, copper, lathe(nose)));
	return out;
}
Parts shell()
{
	Parts out;
	out.push_back(about("body", {0, 0.006, 0}, {0.0125, 0.008, 0.0125}, 0.0005, 700, of("b98a3c", 0.28, 1.0, 5.0), lathe({{0.0030, 0.0}, {0.0030, 0.0004}, {0.0034, 0.0}, {0.0110, 0.0}, {0.0113, 0.0005}, {0.0113, 0.0014}, {0.0104, 0.0018}, {0.0104, 0.0118}, {0.0098, 0.0124}})));
	const Field tube = lathe({{0.0101, 0.0118}, {0.0101, 0.0555}, {0.0090, 0.0582}, {0.0060, 0.0580}, {0.0035, 0.0560}});
	out.push_back(about("body", {0, 0.035, 0}, {0.0115, 0.025, 0.0115}, 0.0006, 900, of("a81616", 0.38, 0.0, 0.0, 0.06), [tube](const V& p)
	{
		const double a = std::atan2(p.z, p.x);
		return tube(p) + 0.0007 * smooth(0.6, 1.0, std::cos(a * 6.0)) * smooth(0.0545, 0.0575, p.y) + 0.00012 * std::cos(a * 40.0);
	}));
	return out;
}
const Turn Lies = Turn::about({0, 0, 1}, 90.0);

// A card box standing open, `half` inside, its lid thrown back; `flaps` at the sides.
Parts carton(const V& half, const char* colour, double open, bool bFlaps)
{
	Parts out;
	const Coat card = of(colour, 0.92, 0.0, 6.0, 0.10, 25.0);
	const double t = 0.0009;
	const V o{half.x + t, half.y + t, half.z + t};
	out.push_back(about("body", {0, half.y, 0}, o + Everywhere * 0.003, 0.0008, 2600, card, [half, o](const V& p)
	{
		const V q = p - V{0, half.y, 0};
		const double worn = 0.0006 * noise(p * 60.0);
		return cut(box(q, o, 0.0008) + worn, box(q - V{0, 0.02, 0}, half + V{0, 0.02, 0}, 0.0004), 0.0003);
	}));
	const Turn back = Turn::about({1, 0, 0}, -open);
	const V hinge{0, half.y * 2.0, -half.z};
	out.push_back(about("body", hinge, {o.x + 0.005, half.z * 2.4, half.z * 2.4}, 0.0010, 1100, card, at(hinge, back, [half](const V& p)
	{
		const double bend = 0.0025 * std::sin(clamp(p.z / (half.z * 2.0), 0.0, 1.0) * Pi);
		const double lid = box(p - V{0, 0.0 + bend, half.z}, {half.x, 0.0007, half.z}, 0.0006);
		const double tuck = box(p - V{0, -0.006, half.z * 2.0}, {half.x - 0.003, 0.006, 0.0007}, 0.0005);
		return std::min(lid, tuck);
	})));
	if (bFlaps)
	{
		for (double s : {-1.0, 1.0})
		{
			const Turn out_ = Turn::about({0, 0, 1}, -s * 38.0);
			const V h{s * half.x, half.y * 2.0, 0};
			out.push_back(about("body", h, {0.032, 0.032, half.z + 0.004}, 0.0010, 700, card, at(h, out_, [half, s](const V& p) { return box(p - V{s * 0.014, 0.0, 0}, {0.014, 0.0006, half.z - 0.002}, 0.0005); })));
		}
	}
	return out;
}

// By the round each kind of weapon takes: a metal box for the rifles' and machine guns', card boxes for the rest.
Parts ammo(const std::string& kind)
{
	Parts out;
	const auto spill = [&out](const Parts& one, std::initializer_list<std::array<double, 4>> places)
	{
		for (const auto& p : places)
		{
			put(out, moved(one, {p[0], p[1], p[2]}, Turn::about({0, 1, 0}, p[3]) * Lies));
		}
	};
	if (kind == "rifle")
	{
		// The green box with a handle on its lid.
		const Coat green = of("454c30", 0.5, 0.3, 5.0, 0.12, 18.0), worn = of("3a4029", 0.5, 0.35, 5.0, 0.10, 18.0);
		const V half{0.139, 0.080, 0.074};
		out.push_back(about("body", {0, 0.080, 0}, half + Everywhere * 0.006, 0.0016, 5200, green, [half](const V& p)
		{
			const V q = p - V{0, half.y, 0};
			double d = box(q, half, 0.007);
			// Panels pressed in its sides, a rib across.
			d += 0.0022 * smooth(0.0, 0.004, -rect(q.x, q.y + 0.004, 0.118, 0.056, 0.012)) * (std::fabs(q.z) > half.z - 0.004 ? 1.0 : 0.0) * smooth(0.0018, 0.0042, std::fabs(q.y + 0.004));
			return d;
		}));
		out.push_back(about("body", {0, 0.164, 0}, {0.150, 0.016, 0.086}, 0.0014, 4200, worn, [half](const V& p)
		{
			const V q = p - V{0, 0.1665, 0};
			const double lid = box(q, {half.x + 0.0045, 0.0095, half.z + 0.0045}, 0.005);
			return cut(lid, box(q + V{0, 0.008, 0}, {half.x + 0.0022, 0.009, half.z + 0.0022}, 0.003), 0.001) + 0.0012 * smooth(0.0, 0.004, -rect(q.x, q.z, 0.112, 0.050, 0.010)) * (q.y > 0.0 ? 1.0 : 0.0);
		}));
		out.push_back(about("body", {0, 0.185, 0}, {0.060, 0.016, 0.012}, 0.0009, 1500, of("2c3022", 0.45, 0.6, 5.0), wire(curve({{-0.050, 0.1775, 0}, {-0.047, 0.187, 0}, {-0.036, 0.193, 0}, {0.0, 0.1945, 0}, {0.036, 0.193, 0}, {0.047, 0.187, 0}, {0.050, 0.1775, 0}}, 4), 0.0030)));
		for (double x : {-0.050, 0.050})
		{
			out.push_back(about("body", {x, 0.177, 0}, {0.012, 0.006, 0.014}, 0.0009, 500, worn, [x](const V& p) { return box(p - V{x, 0.1775, 0}, {0.008, 0.0022, 0.010}, 0.0015); }));
		}
		// The latch on its end, the hinge on the other.
		out.push_back(about("body", {0.145, 0.135, 0}, {0.012, 0.046, 0.034}, 0.0009, 2200, of("2c3022", 0.45, 0.6, 5.0), [](const V& p)
		{
			const double plate = box(p - V{0.1425, 0.128, 0}, {0.0016, 0.036, 0.024}, 0.0012);
			const double loop = std::min(capsule(V{p.x, p.y, std::fabs(p.z)}, {0.1465, 0.112, 0.0265}, {0.1470, 0.170, 0.0265}, 0.0019), capsule(p, {0.1470, 0.170, -0.0265}, {0.1470, 0.170, 0.0265}, 0.0019));
			const double tongue = box(p - V{0.1475, 0.108, 0}, {0.0022, 0.014, 0.015}, 0.0014);
			return join(std::min(plate, loop), tongue, 0.0015);
		}));
		// Yellow bars painted on its front: no words, no maker.
		for (int k = 0; k < 3; ++k)
		{
			const double y = 0.098 - 0.017 * k, w = k == 1 ? 0.030 : 0.044;
			out.push_back(about("body", {-0.050, y, 0.0722}, {w + 0.002, 0.006, 0.003}, 0.0008, 200, of("c2a02e", 0.6, 0.0, 0.0), [y, w](const V& p) { return box(p - V{-0.050, y, 0.0719}, {w, 0.0036, 0.0005}, 0.0002); }));
		}
		const Parts one = cartridge(Middle);
		spill(one, {{0.190, 0.0048, 0.060, 20.0}, {0.176, 0.0048, 0.084, 74.0}, {0.150, 0.0048, 0.103, -30.0}, {0.186, 0.0048, 0.104, 130.0}});
	}
	else if (kind == "marksman")
	{
		const V half{0.041, 0.036, 0.036};
		put(out, moved(carton(half, "a98c69", 128.0, false), {0, 0, 0}, Turn{}));
		const Parts one = cartridge(Long, 0.0006, 420);
		for (int i = 0; i < 5; ++i)
		{
			for (int k = 0; k < 4; ++k)
			{
				put(out, moved(one, {-0.0315 + i * 0.0158, 0.0725 - 0.0012 * hash(i, k, 2), -0.0265 + k * 0.0177}, Turn::about({1, 0, 0}, 180.0)));
			}
		}
		spill(one, {{0.075, 0.0060, 0.052, 25.0}, {0.052, 0.0060, 0.070, -8.0}, {0.006, 0.0060, 0.066, 60.0}});
	}
	else if (kind == "shotgun")
	{
		const V half{0.056, 0.032, 0.045};
		put(out, moved(carton(half, "a18a66", 112.0, true), {0, 0, 0}, Turn{}));
		const Parts one = shell();
		for (int i = 0; i < 5; ++i)
		{
			for (int k = 0; k < 4; ++k)
			{
				if (i != 4 || k != 3)
				{
					put(out, moved(one, {-0.0445 + i * 0.02225, 0.0625 - 0.0015 * hash(i, k, 5), -0.0335 + k * 0.02235}, Turn::about({1, 0, 0}, 180.0)));
				}
			}
		}
		spill(one, {{0.104, 0.0113, 0.052, 35.0}, {0.078, 0.0113, 0.079, -14.0}, {0.024, 0.0113, 0.074, 78.0}});
	}
	else
	{
		const V half{0.035, 0.0155, 0.029};
		put(out, moved(carton(half, "b7a282", 120.0, false), {0, 0, 0}, Turn{}));
		const Parts one = cartridge(Short, 0.0005, 320);
		for (int i = 0; i < 6; ++i)
		{
			for (int k = 0; k < 5; ++k)
			{
				put(out, moved(one, {-0.0285 + i * 0.0114, 0.0302 - 0.0008 * hash(i, k, 9), -0.0228 + k * 0.0114}, Turn::about({1, 0, 0}, 180.0)));
			}
		}
		spill(one, {{0.058, 0.0050, 0.030, 15.0}, {0.047, 0.0050, 0.046, 96.0}, {0.020, 0.0050, 0.047, -24.0}, {0.068, 0.0050, 0.048, 150.0}});
	}
	return out;
}

// ---- Armour -----------------------------------------------------------------------------------

// A side-release buckle, flat, its band along Z.
Parts buckle(const V& at_, const Turn& t, double wide = 0.0135)
{
	const Coat black = of("1b1c1d", 0.42, 0.0, 4.0);
	const Field f = [wide](const V& p)
	{
		const double male = both(box(p - V{0, 0, -0.011}, {wide, 0.0036, 0.009}, 0.002), 0.004 - std::fabs(std::fabs(p.x) - wide * 0.55) - 0.001, 0.001);
		const double female = box(p - V{0, 0, 0.009}, {wide + 0.001, 0.0042, 0.012}, 0.0025);
		const double slots = box({std::fabs(p.x) - wide - 0.001, p.y, p.z - 0.004}, {0.0022, 0.01, 0.005}, 0.001);
		const double bar = box(p - V{0, 0, 0.0185}, {wide - 0.003, 0.01, 0.0022}, 0.001);
		return cut(cut(std::min(male, female), slots, 0.0008), bar, 0.0008);
	};
	return moved({about("body", {0, 0, 0}, {wide + 0.004, 0.007, 0.026}, 0.0008, 900, black, f)}, at_, t);
}

// A vest of level 1 to 3, lying on its back, its front up, the shoulders toward -Z.
Parts vest(int level, Mesh* thread)
{
	Parts out;
	const bool bCamo = level == 2;
	const char* main_ = level == 1 ? "65643f" : level == 2 ? "8d8159" : "1d1e20";
	const char* trim = level == 1 ? "4b4a30" : level == 2 ? "6a6142" : "121314";
	const Coat cloth = of(main_, 0.88, 0.0, bCamo ? 7.0 : 1.0, 0.12, 22.0), web = of(trim, 0.82, 0.0, 3.0, 0.10, 30.0);
	const double hx = level == 3 ? 0.158 : level == 2 ? 0.146 : 0.138, hz = level == 3 ? 0.205 : 0.190;
	const double thick = level == 3 ? 0.024 : level == 2 ? 0.019 : 0.013;
	// The outline of a panel, front or back.
	const auto outline = [hx, hz](double x, double z)
	{
		const double body = rect(x, z, hx, hz, 0.028);
		const double shoulders = std::fabs(x) * 0.952 - z * 0.306 - (0.952 * hx + 0.306 * 0.062);
		const double neck = std::hypot(x, z + hz + 0.032) - 0.074;
		return cut(both(body, shoulders, 0.022), neck, 0.016);
	};
	const auto panel = [outline](double y0, double half, double swell, double seed)
	{
		return Field([=](const V& p)
		{
			const double e = outline(p.x, p.z);
			const double fat = half * (0.55 + 0.45 * smooth(0.0, 0.034, -e)) + swell * smooth(0.0, 0.10, -e);
			const V q{p.x * 13.0 + seed, p.y * 9.0, p.z * 13.0 + seed};
			const double f = 0.0016 * folds(q) * smooth(0.10, 0.01, -e) + 0.0009 * noise(q * 2.7);
			return both(e, std::fabs(p.y - y0) - fat - f, half * 0.9);
		});
	};
	const double yb = thick * 0.95, yf = yb + thick * 1.75 + (level == 3 ? 0.022 : 0.016);
	const Field back = panel(yb, thick * 0.95, 0.002, 4.0), front = panel(yf, thick, level == 1 ? 0.003 : 0.006, 11.0);
	const V lo{-hx - 0.012, -0.008, -hz - 0.012}, hi{hx + 0.012, yf + thick + 0.02, hz + 0.012};
	out.push_back(part("body", lo, {hi.x, yb + thick + 0.01, hi.z}, 0.0026, 3600, cloth, back));
	out.push_back(part("body", {lo.x, yf - thick - 0.012, lo.z}, hi, 0.0022, 9000, cloth, front));
	// Bound edges.
	const auto rim = [outline](double y0, double half) { return Field([=](const V& p) { return box({outline(p.x, p.z) + 0.001, p.y - y0, 0.0}, {0.0045, half, 1.0}, 0.0035); }); };
	out.push_back(part("body", {lo.x, yf - thick, lo.z}, {hi.x, yf + thick * 0.8, hi.z}, 0.0016, 5200, web, rim(yf, thick * 0.50)));
	out.push_back(part("body", {lo.x, 0.0, lo.z}, {hi.x, yb + thick, hi.z}, 0.0018, 3000, web, rim(yb, thick * 0.45)));
	// Over the shoulders: padded, from the front panel round to the back one.
	const double sx = level == 3 ? 0.094 : 0.088, half = level == 3 ? 0.032 : level == 2 ? 0.027 : 0.022;
	for (double s : {-1.0, 1.0})
	{
		std::vector<V> line = curve({{s * sx, yf + 0.004, -hz + 0.045}, {s * (sx + 0.001), yf + 0.012, -hz - 0.012}, {s * (sx + 0.004), yf + 0.006, -hz - 0.066}, {s * (sx + 0.005), (yf + yb) * 0.5 + 0.004, -hz - 0.094}, {s * (sx + 0.004), yb - 0.002, -hz - 0.070}, {s * (sx + 0.001), yb, -hz - 0.012}, {s * sx, yb, -hz + 0.035}}, 6), up;
		for (size_t i = 0; i < line.size(); ++i)
		{
			const V along = (line[std::min(i + 1, line.size() - 1)] - line[i ? i - 1 : 0]).unit();
			up.push_back(along.cross({1, 0, 0}).unit());
		}
		const Field strap = band(line, up, half, level == 1 ? 0.0045 : 0.0075);
		const double x0 = std::min(s * sx - half, s * sx + half) - 0.014;
		out.push_back(part("body", {x0, -0.010, -hz - 0.112}, {x0 + half * 2.0 + 0.036, yf + 0.030, -hz + 0.055}, 0.0020, 3400, cloth, [strap](const V& p) { return strap(p) - 0.0010 * folds(p * 13.0) - 0.0006 * noise(p * 40.0); }));
		if (level >= 2)
		{
			put(out, buckle({s * sx, yf + thick + (level == 3 ? 0.006 : 0.004), -hz + 0.040}, Turn::about({1, 0, 0}, -4.0), 0.0135));
		}
		// Round the ribs: a wide band from the back to the front, folded where it turns.
		const double zc = 0.055, zh = level == 1 ? 0.045 : 0.068;
		const Field side = [=](const V& p)
		{
			const double ax = s * p.x - hx + 0.006;
			const double ring = std::fabs(rect(ax - 0.0, p.y - (yb + yf) * 0.5, 0.026, (yf - yb) * 0.5 + 0.003, 0.018)) - 0.0042;
			const double gap = level == 1 ? 1.0 : std::fabs(std::fmod(p.z - zc + 1.0 + 0.0, 0.034) - 0.017) - 0.0025;
			(void)gap;
			return both(both(ring - 0.0010 * folds(p * 24.0), -ax - 0.012, 0.003), std::fabs(p.z - zc) - zh, 0.006);
		};
		const double x1 = s > 0.0 ? hx - 0.02 : -hx - 0.034;
		out.push_back(part("body", {x1, -0.006, zc - zh - 0.008}, {x1 + 0.054, yf + 0.020, zc + zh + 0.008}, 0.0020, 2600, cloth, side));
		std::vector<double> rows = level == 1 ? std::vector<double>{zc} : std::vector<double>{zc - 0.045, zc - 0.007, zc + 0.031};
		out.push_back(part("body", {x1, -0.006, zc - zh - 0.008}, {x1 + 0.058, yf + 0.024, zc + zh + 0.008}, 0.0014, 3000, web, [=](const V& p)
		{
			double near = 1e9;
			for (double z : rows)
			{
				near = std::min(near, std::fabs(p.z - z) - 0.0125);
			}
			return near > 0.004 ? near : both(both(std::fabs(side(p) - 0.0012) - 0.0010, near, 0.0008), hx - 0.004 - s * p.x, 0.001);
		}));
		if (level == 3)
		{
			// The plates in the sides, and the armour of the upper arms, folded in.
			out.push_back(about("body", {s * (hx + 0.028), 0.030, 0.060}, {0.040, 0.034, 0.095}, 0.0024, 2600, cloth, at({s * (hx + 0.028), 0.030, 0.060}, Turn::about({0, 0, 1}, -s * 8.0), bag({0.024, 0.018, 0.078}, 0.012, 0.004, 0.0016, 7.0))));
			const V sh{s * (sx + 0.062), yf - 0.002, -hz - 0.012};
			const Turn lie = Turn::about({0, 0, 1}, -s * 20.0) * Turn::about({0, 1, 0}, s * 14.0);
			const Field cap = [](const V& p)
			{
				const double bow = 0.55 * p.x * p.x / 0.05;
				return both(rect(p.x, p.z, 0.050, 0.070, 0.030), std::fabs(p.y + bow) - 0.0085 - 0.0012 * folds(p * 22.0), 0.010);
			};
			out.push_back(about("body", sh, {0.075, 0.045, 0.090}, 0.0024, 3000, cloth, at(sh, lie, cap)));
			out.push_back(about("body", sh, {0.076, 0.047, 0.092}, 0.0016, 2200, web, at(sh, lie, webbing(cap, {-0.030, 0.006, 0.042}, 0.040))));
		}
	}
	// Rows of webbing across the chest.
	if (level != 1)
	{
		out.push_back(part("body", {-hx, yf, -hz}, {hx, yf + thick + 0.018, hz}, 0.0013, 8000, web, webbing(front, level == 3 ? std::vector<double>{-0.108, -0.070, -0.032} : std::vector<double>{-0.098, -0.060, -0.022}, 0.098)));
	}
	else
	{
		out.push_back(part("body", {-hx, yf, -hz}, {hx, yf + thick + 0.018, hz}, 0.0013, 5200, web, webbing(front, {-0.030, 0.090}, 0.112)));
	}
	// A patch of loop for a badge.
	{
		const double z = level == 1 ? -0.085 : -0.140;
		out.push_back(part("body", {-0.062, yf, z - 0.024}, {0.062, yf + thick + 0.014, z + 0.024}, 0.0012, 1300, of(level == 3 ? "2a2c2e" : trim, 0.96, 0.0, 1.0, 0.16, 120.0), [front, z](const V& p) { return both(std::fabs(front(p) - 0.0016) - 0.0014, rect(p.x, p.z - z, 0.052, 0.0165, 0.003), 0.001); }));
	}
	// Pouches for magazines along the foot of the front, their mouths strapped.
	const int n = level == 3 ? 4 : level == 2 ? 3 : 0;
	for (int k = 0; k < n; ++k)
	{
		const double w = level == 3 ? 0.0335 : 0.0385, x = (k - (n - 1) * 0.5) * (w * 2.0 + 0.007);
		const V c{x, yf + thick + 0.021, 0.092 + 0.002 * hash(k, 1, level)};
		const Turn lie = Turn::about({0, 1, 0}, 1.6 * hash(k, 3, level));
		const Field sack = bag({w, 0.019, 0.068}, 0.008, 0.003, 0.0016, 20.0 + k * 3.0, 20.0);
		out.push_back(about("body", c, {w + 0.010, 0.032, 0.082}, 0.0017, 3400, cloth, at(c, lie, sack)));
		// The magazine's end standing out of it.
		out.push_back(about("body", c + V{0, 0.0, -0.070}, {w, 0.020, 0.028}, 0.0013, 700, of("1a1b1c", 0.5, 0.2, 4.0), at(c + V{0, -0.001, -0.070}, lie, [](const V& p) { return box(p, {0.0265, 0.0105, 0.022}, 0.003) + 0.0007 * smooth(0.3, 0.9, std::sin(p.x * 900.0)); })));
		out.push_back(about("body", c + V{0, 0.004, -0.045}, {w + 0.012, 0.036, 0.020}, 0.0013, 1700, web, at(c, lie, [sack](const V& p) { return both(std::fabs(sack(p) - 0.0014) - 0.0012, rect(p.z + 0.047, 0.0, 0.0125, 1.0), 0.001); })));
		out.push_back(about("body", c + V{0, 0.023, 0.030}, {0.016, 0.014, 0.054}, 0.0013, 1000, web, at(c, lie, [sack](const V& p) { return both(std::fabs(sack(p) - 0.0032) - 0.0014, rect(p.x, p.z - 0.010, 0.0105, 0.062, 0.004), 0.001); })));
	}
	if (level == 3)
	{
		// A collar for the neck, a flap below, a radio with its aerial, a pouch at each hip.
		std::vector<V> line, up;
		for (int k = 0; k <= 16; ++k)
		{
			const double a = Pi * (0.08 + 0.84 * k / 16.0);
			line.push_back({-0.088 * std::cos(a), yf + 0.014 + 0.010 * std::sin(a), -hz - 0.026 + 0.070 * std::sin(a)});
			up.push_back(V{-std::cos(a) * 0.5, 0.35, std::sin(a) * 0.5}.unit());
		}
		const Field collar = band(line, up, 0.021, 0.0072);
		out.push_back(part("body", {-0.125, yf - 0.016, -hz - 0.055}, {0.125, yf + 0.056, -hz + 0.070}, 0.0021, 3600, cloth, [collar](const V& p) { return collar(p) - 0.0014 * folds(p * 20.0); }));
		const V c{0.0, yf - 0.012, hz + 0.046};
		out.push_back(about("body", c, {0.095, 0.026, 0.066}, 0.0024, 2200, cloth, at(c, Turn::about({1, 0, 0}, 9.0), [](const V& p) { return both(both(rect(p.x, p.z, 0.080, 0.056, 0.020), std::fabs(p.x) + p.z * 0.55 - 0.090, 0.010), std::fabs(p.y) - 0.0095 - 0.0014 * folds(p * 19.0), 0.010); })));
		const V r{0.104, yf + thick + 0.018, -0.070};
		out.push_back(about("body", r, {0.030, 0.026, 0.058}, 0.0016, 2200, cloth, at(r, bag({0.0235, 0.0165, 0.046}, 0.008, 0.002, 0.0014, 31.0, 24.0))));
		out.push_back(about("body", r + V{0, 0, -0.056}, {0.024, 0.018, 0.018}, 0.0012, 900, of("17181a", 0.45, 0.0, 4.0), at(r + V{0, -0.001, -0.054}, [](const V& p) { return join(box(p, {0.0195, 0.0125, 0.011}, 0.003), cyl({p.x - 0.009, p.z + 0.012, p.y}, 0.0042, 0.006, 0.001), 0.001); })));
		out.push_back(part("body", {r.x - 0.018, r.y - 0.012, r.z - 0.225}, {r.x + 0.012, r.y + 0.028, r.z - 0.060}, 0.0010, 700, of("17181a", 0.5, 0.0, 4.0), wire(curve({{r.x - 0.009, r.y - 0.001, r.z - 0.064}, {r.x - 0.010, r.y + 0.004, r.z - 0.120}, {r.x - 0.004, r.y + 0.012, r.z - 0.170}, {r.x + 0.002, r.y + 0.016, r.z - 0.215}}, 4), 0.0026)));
		for (double s : {-1.0, 1.0})
		{
			const V q{s * (hx + 0.012), yf + thick + 0.012, 0.108};
			out.push_back(about("body", q, {0.040, 0.032, 0.052}, 0.0020, 2400, cloth, at(q, Turn::about({0, 0, 1}, -s * 16.0), bag({0.028, 0.021, 0.038}, 0.011, 0.004, 0.0018, 40.0 + s, 22.0))));
		}
	}
	else if (level == 2)
	{
		const V q{-0.092, yf + thick + 0.011, -0.055};
		out.push_back(about("body", q, {0.038, 0.022, 0.044}, 0.0018, 2200, cloth, at(q, bag({0.028, 0.0125, 0.034}, 0.007, 0.003, 0.0014, 51.0, 24.0))));
		out.push_back(about("body", q, {0.040, 0.024, 0.044}, 0.0012, 900, web, at(q, [](const V& p) { return both(std::fabs(bag({0.028, 0.0125, 0.034}, 0.007, 0.003, 0.0014, 51.0, 24.0)(p) - 0.0014) - 0.0012, std::fabs(p.z + 0.016) - 0.0075, 0.001); })));
	}
	if (thread)
	{
		const V light = hue(level == 3 ? "3a3b3d" : level == 2 ? "a89a6c" : "8b8a62");
		std::vector<V> path;
		for (int k = 0; k <= 160; ++k)
		{
			// Round the edge, a centimetre in.
			const double a = 2.0 * Pi * k / 160.0;
			V d{std::cos(a), 0, std::sin(a)};
			double r = 0.0;
			for (double s = 0.03; s < 0.3; s += 0.001)
			{
				r = outline(d.x * s, d.z * s) < -0.0105 ? s : r;
			}
			path.push_back({d.x * r, yf + thick + 0.03, d.z * r});
		}
		sew(*thread, front, path, {0, -1, 0}, light, 0.0056, 0.0006);
	}
	return out;
}

// The helmets, standing on the ground, the brow toward -Z.
Parts helmet(int level)
{
	Parts out;
	const char* main_ = level == 1 ? "4d5238" : level == 2 ? "8f8064" : "1c1d1f";
	const Coat hull = of(main_, level == 3 ? 0.5 : 0.62, level == 1 ? 0.15 : 0.0, 4.0, 0.10, 16.0);
	const Coat black = of("1a1b1c", 0.5, 0.0, 4.0), strap = of(level == 1 ? "57583c" : level == 2 ? "6b5b3e" : "161718", 0.85, 0.0, 3.0), pad = of("151617", 0.95, 0.0, 1.0, 0.2, 80.0);
	const V r = level == 1 ? V{0.128, 0.150, 0.146} : V{0.124, 0.148, 0.142};
	const double low = 0.045;   // (the shell's middle over the ground)
	// How low the edge comes, by the way it faces: the brow, over the ears, the nape.
	const auto edge = [level](const V& p)
	{
		const double a = std::atan2(p.z, std::fabs(p.x));       // -pi/2 the brow, 0 the ear, pi/2 the nape
		const double brow = smooth(-0.35, -1.0, a), nape = smooth(0.20, 0.95, a);
		if (level == 1)
		{
			return mix(mix(0.010, 0.048, brow), 0.008, nape);
		}
		return mix(mix(0.072, 0.052, brow), 0.012, nape);        // (cut high over the ears)
	};
	const Field outer = [r, low, level](const V& p)
	{
		const V q = p - V{0, low, 0};
		double d = ellipsoid(q, r);
		if (level == 1)
		{
			// The rim turns out all round.
			d -= 0.013 * smooth(0.050, -0.030, q.y) * (0.75 + 0.5 * smooth(0.02, 0.12, std::fabs(q.z)));
		}
		return d;
	};
	const Field shellf = [outer, edge](const V& p) { return both(std::fabs(outer(p) + 0.0042) - 0.0042, edge(p) - p.y, 0.0035); };
	const V lo{-0.165, 0.0, -0.180}, hi{0.165, 0.205, 0.180};
	out.push_back(part("body", lo, hi, 0.0020, 9000, hull, shellf));
	// The rubber on its edge.
	out.push_back(part("body", lo, {hi.x, 0.10, hi.z}, 0.0013, 4600, black, [outer, edge](const V& p) { return box({outer(p) + 0.0042, p.y - edge(p) + 0.0005, 0.0}, {0.0056, 0.0036, 1.0}, 0.0028); }));
	// Pads inside, and the band the head sits in.
	out.push_back(part("body", {-0.12, 0.02, -0.14}, {0.12, 0.17, 0.14}, 0.0030, 3200, pad, [outer, edge](const V& p)
	{
		const double a = std::atan2(p.z, p.x);
		const double split = std::fabs(std::sin(a * 3.0 + 0.5)) * 0.10 - 0.012;
		return both(both(std::fabs(outer(p) + 0.018) - 0.0095, edge(p) + 0.010 - p.y, 0.006), -split, 0.006);
	}));
	// The chin strap: four bands to a cup, lying slack on the ground.
	for (double s : {-1.0, 1.0})
	{
		const auto strapTo = [&](std::vector<V> knots)
		{
			std::vector<V> line = curve(knots, 5), up;
			for (size_t i = 0; i < line.size(); ++i)
			{
				up.push_back(V{s, 0.12, 0}.unit());
			}
			V a{1e9, 1e9, 1e9}, b{-1e9, -1e9, -1e9};
			for (const V& q : line)
			{
				a = {std::min(a.x, q.x), std::min(a.y, q.y), std::min(a.z, q.z)};
				b = {std::max(b.x, q.x), std::max(b.y, q.y), std::max(b.z, q.z)};
			}
			out.push_back(part("body", a - Everywhere * 0.016, b + Everywhere * 0.016, 0.0012, 1100, strap, band(line, up, 0.0085, 0.0012)));
		};
		strapTo({{s * 0.104, 0.075, -0.052}, {s * 0.103, 0.045, -0.044}, {s * 0.095, 0.016, -0.036}, {s * 0.080, 0.0095, -0.034}});
		strapTo({{s * 0.106, 0.070, 0.066}, {s * 0.104, 0.042, 0.030}, {s * 0.096, 0.016, -0.012}, {s * 0.080, 0.0095, -0.030}});
		strapTo({{s * 0.084, 0.0100, -0.032}, {s * 0.060, 0.0098, -0.044}, {s * 0.030, 0.0098, -0.060}, {0.0, 0.0098, -0.066}});
		put(out, buckle({s * 0.082, 0.0125, -0.033}, Turn::about({0, 1, 0}, s * 62.0) * Turn::about({0, 0, 1}, 84.0), 0.0095));
		// The bolts it hangs from.
		for (double z : {-0.052, 0.066})
		{
			const V c{s * 0.118, 0.084, z};
			const V n = slope(outer, c, 0.001);
			const V on = c - n * outer(c);
			const Turn face = Turn::about(V{0, 1, 0}.cross(n), std::acos(clamp(n.y, -1.0, 1.0)) * 180.0 / Pi);
			if (level != 1 && z > 0.0)
			{
				continue;
			}
			out.push_back(about("body", on, Everywhere * 0.008, 0.0006, 420, black, at(on, face, [](const V& p) { return cut(ellipsoid(p, {0.0058, 0.0026, 0.0058}), box(p - V{0, 0.0026, 0}, {0.0040, 0.0009, 0.0007}), 0.0003); })));
		}
	}
	if (level >= 2)
	{
		// Rails along both sides, vents over them, what night glasses hang from at the brow.
		for (double s : {-1.0, 1.0})
		{
			const Field rail = [outer, s](const V& p)
			{
				const double y = p.y - 0.094 - 0.10 * (p.z + 0.01) * (p.z > 0.0 ? 0.8 : 0.15);
				double d = both(both(outer(p) - 0.0085, -0.002 - outer(p), 0.002), rect(p.z - 0.012, y, 0.068, 0.0135, 0.006), 0.002);
				d = cut(d, both(std::fabs(y) - 0.0040, 0.0045 - outer(p), 0.001), 0.001);
				d = cut(d, both(std::fabs(std::fmod(p.z + 1.0, 0.021) - 0.0105) - 0.0032, both(std::fabs(y) - 0.0090, 0.0060 - outer(p), 0.001), 0.001), 0.001);
				return both(d, 0.05 - s * p.x, 0.001);
			};
			out.push_back(part("body", {s > 0 ? 0.09 : -0.145, 0.070, -0.075}, {s > 0 ? 0.145 : -0.09, 0.125, 0.098}, 0.0012, 4200, black, rail));
			for (int k = 0; k < 2; ++k)
			{
				const V c{s * 0.075, 0.160 + 0.006 * k, -0.022 + 0.052 * k};
				const V n = slope(outer, c, 0.001), on = c - n * outer(c);
				const Turn face = Turn::about(V{0, 1, 0}.cross(n), std::acos(clamp(n.y, -1.0, 1.0)) * 180.0 / Pi);
				out.push_back(about("body", on, Everywhere * 0.013, 0.0008, 500, of("0b0b0c", 0.9, 0.0, 0.0), at(on, face, [](const V& p) { return box(p, {0.0038, 0.0009, 0.0095}, 0.0006); })));
			}
		}
		const V c{0.0, 0.118, -0.128};
		const Turn lean = Turn::about({1, 0, 0}, 62.0);
		out.push_back(about("body", c, {0.036, 0.036, 0.030}, 0.0011, 3600, black, at(c, lean, [](const V& p)
		{
			double d = box(p, {0.0225, 0.0050, 0.0270}, 0.004);
			d = join(d, box(p - V{0, -0.0070, -0.002}, {0.0125, 0.0050, 0.0150}, 0.002), 0.002);
			d = cut(d, box(p - V{0, -0.0105, 0.0}, {0.0060, 0.0050, 0.0105}, 0.001), 0.001);
			d = cut(d, box({std::fabs(p.x) - 0.0175, p.y + 0.004, std::fabs(p.z) - 0.018}, {0.0022, 0.004, 0.0022}, 0.0008), 0.0006);
			return d;
		})));
		// Loop patches for a badge, and the band of a lamp behind.
		out.push_back(part("body", {-0.05, 0.150, -0.09}, {0.05, 0.202, 0.075}, 0.0014, 1800, of(level == 2 ? "6e5d40" : "26282a", 0.97, 0.0, 1.0, 0.18, 120.0), [outer](const V& p) { return both(std::fabs(outer(p) - 0.0006) - 0.0012, std::min(rect(p.x, p.z + 0.030, 0.034, 0.016, 0.004), rect(p.x, p.z - 0.040, 0.030, 0.020, 0.004)), 0.0008); }));
	}
	if (level == 3)
	{
		// Goggles pushed down over the brow: the frame, the glass, the band round the helmet.
		const auto front = [outer](const V& p, double y0, double hw, double hh) { return Field([=](const V& q) { return rect(std::atan2(q.x, -q.z) * 0.142, q.y - y0, hw, hh, 0.014); })(p) + 0.0 * outer(p); };
		out.push_back(part("body", {-0.115, 0.020, -0.190}, {0.115, 0.105, -0.070}, 0.0013, 5200, black, [outer, front](const V& p)
		{
			const double ring = cut(front(p, 0.060, 0.088, 0.034), front(p, 0.061, 0.080, 0.026), 0.003);
			return p.z > -0.02 ? 1.0 : both(both(outer(p) - 0.030, 0.002 - outer(p), 0.004), ring, 0.003);
		}));
		out.push_back(part("body", {-0.115, 0.020, -0.190}, {0.115, 0.105, -0.070}, 0.0018, 1500, of("3b3f42", 0.05, 0.25, 0.0, 0.0), [outer, front](const V& p) { return p.z > -0.02 ? 1.0 : both(std::fabs(outer(p) - 0.024) - 0.0011, front(p, 0.061, 0.082, 0.028), 0.001); }));
		out.push_back(part("body", {-0.150, 0.045, -0.12}, {0.150, 0.110, 0.170}, 0.0014, 3200, strap, [outer](const V& p)
		{
			const double y = p.y - 0.062 - 0.10 * (p.z + 0.09);
			return p.z < -0.085 ? 0.01 : both(std::fabs(outer(p) - 0.0105) - 0.0011, std::fabs(y) - 0.0125, 0.0008);
		}));
	}
	return out;
}

// The backpacks, lying on their backs, their fronts up, the top toward -Z.
Parts pack(int level, Mesh* thread)
{
	Parts out;
	const char* main_ = level == 1 ? "8c7a5c" : level == 2 ? "7f7a56" : "4f5640";
	const char* trim = level == 1 ? "675843" : level == 2 ? "57553a" : "2f3326";
	const double weave = level == 1 ? 1.0 : level == 2 ? 7.0 : 8.0;
	const Coat cloth = of(main_, 0.88, 0.0, weave, 0.12, 16.0), web = of(trim, 0.82, 0.0, 3.0, 0.10, 30.0), zip = of("141414", 0.5, 0.1, 4.0);
	const V h = level == 1 ? V{0.140, 0.075, 0.205} : level == 2 ? V{0.160, 0.095, 0.250} : V{0.185, 0.115, 0.330};
	const double lift = 0.026;
	const V mid{0, h.y + lift, 0};
	const Field main_bag = bag(h, 0.050, 0.016, 0.0050, 2.0 * level, 9.0);
	out.push_back(about("body", mid, h + V{0.034, 0.034, 0.034}, 0.0032, 7500, cloth, at(mid, main_bag)));
	// The harness under it: two padded straps bowed out, a padded back, a belt on the big one.
	out.push_back(about("body", {0, lift * 0.6, 0}, {h.x, 0.024, h.z}, 0.0040, 1500, web, [h, lift](const V& p) { return box(p - V{0, lift * 0.75, 0}, {h.x * 0.78, 0.013, h.z * 0.86}, 0.011) - 0.0015 * folds(p * 14.0); }));
	for (double s : {-1.0, 1.0})
	{
		std::vector<V> line = curve({{s * h.x * 0.42, 0.030, -h.z * 0.86}, {s * h.x * 0.66, 0.020, -h.z * 0.62}, {s * (h.x + 0.030), 0.012, -h.z * 0.20}, {s * (h.x + 0.036), 0.012, h.z * 0.22}, {s * (h.x + 0.004), 0.013, h.z * 0.60}, {s * h.x * 0.72, 0.018, h.z * 0.86}}, 6);
		std::vector<V> up(line.size(), V{0, 1, 0});
		const Field b = band(line, up, level == 3 ? 0.034 : 0.028, 0.0085);
		out.push_back(part("body", {s > 0 ? 0.03 : -h.x - 0.085, -0.004, -h.z - 0.01}, {s > 0 ? h.x + 0.085 : -0.03, 0.050, h.z + 0.02}, 0.0030, 2600, cloth, [b](const V& p) { return b(p) - 0.0016 * folds(p * 9.0) - 0.0008 * noise(p * 30.0); }));
		// Straps that draw its sides in, each with a buckle.
		for (double z : level == 1 ? std::vector<double>{0.015} : std::vector<double>{-h.z * 0.34, h.z * 0.36})
		{
			out.push_back(part("body", {s > 0 ? 0.0 : -h.x - 0.04, 0.02, z - 0.016}, {s > 0 ? h.x + 0.04 : 0.0, h.y * 2.0 + lift + 0.04, z + 0.016}, 0.0017, 1900, web, [=](const V& p) { return both(both(std::fabs(main_bag(p - mid) - 0.0012) - 0.0013, std::fabs(p.z - z) - 0.0100, 0.001), h.x * 0.60 - s * p.x, 0.001); }));
			V c{s * h.x * 0.80, h.y * 2.0 + lift + 0.04, z};
			for (int k = 0; k < 40; ++k)
			{
				c.y -= main_bag(c - mid) * 0.8;
			}
			const V n = slope(main_bag, c - mid, 0.004);
			put(out, buckle(c + n * 0.004, Turn::about(V{0, 1, 0}.cross(n), std::acos(clamp(n.y, -1.0, 1.0)) * 180.0 / Pi) * Turn::about({0, 1, 0}, 90.0), 0.0105));
		}
	}
	// The pockets on its front: one, two, three and a lid.
	struct Pocket { V c, h; double seed; };
	std::vector<Pocket> pockets;
	const double top = h.y * 2.0 + lift;
	if (level == 1)
	{
		pockets = {{{0, top + 0.012, 0.075}, {0.106, 0.030, 0.092}, 61}, {{0, top + 0.006, -0.110}, {0.094, 0.022, 0.056}, 63}};
	}
	else if (level == 2)
	{
		pockets = {{{0, top + 0.018, 0.112}, {0.118, 0.038, 0.100}, 65}, {{0, top + 0.010, -0.080}, {0.108, 0.030, 0.070}, 67}};
	}
	else
	{
		pockets = {{{-0.076, top + 0.022, 0.150}, {0.062, 0.044, 0.105}, 69}, {{0.076, top + 0.022, 0.150}, {0.062, 0.044, 0.105}, 71}, {{0, top + 0.016, -0.060}, {0.128, 0.036, 0.082}, 73}};
	}
	const double tilt = level == 3 ? 0.0 : 0.0;
	(void)tilt;
	for (const Pocket& k : pockets)
	{
		const Field sack = bag(k.h, 0.022, 0.010, 0.0036, k.seed, 13.0);
		out.push_back(about("body", k.c, k.h + Everywhere * 0.020, 0.0026, 4200, cloth, at(k.c, sack)));
		// Its zip round three sides, with a tape and a pull.
		out.push_back(about("body", k.c, k.h + Everywhere * 0.022, 0.0015, 3400, zip, at(k.c, [sack, k](const V& p)
		{
			const double y = std::fabs(p.y - k.h.y * 0.34) - 0.0048;
			return both(both(std::fabs(sack(p) - 0.0006) - 0.0011, y, 0.0008), p.z - k.h.z * 0.62, 0.002);
		})));
		const V pull{k.c.x + k.h.x * 0.55, k.c.y + k.h.y * 0.34, k.c.z - k.h.z - 0.010};
		out.push_back(about("body", pull, {0.012, 0.012, 0.026}, 0.0010, 420, web, wire({pull + V{0, 0.002, 0.006}, pull + V{0.002, -0.004, -0.010}, pull + V{0.006, -0.010, -0.020}}, 0.0022)));
		if (level >= 2 || k.seed == 61)
		{
			std::vector<double> rows;
			for (double z = -k.h.z * 0.55; z < k.h.z * 0.75; z += 0.038)
			{
				rows.push_back(z);
			}
			out.push_back(about("body", k.c + V{0, k.h.y * 0.5, 0}, V{k.h.x, k.h.y * 0.5 + 0.022, k.h.z}, 0.0015, 5200, web, at(k.c, [w = webbing(sack, rows, k.h.x * 0.74), k](const V& p) { return p.y < k.h.y * 0.4 ? 0.01 : w(p); })));
		}
	}
	if (level >= 2)
	{
		// Pockets down its sides.
		for (double s : {-1.0, 1.0})
		{
			const V c{s * (h.x + 0.026), h.y * 0.95 + lift, level == 2 ? 0.100 : 0.140};
			const V sh = level == 2 ? V{0.034, 0.060, 0.095} : V{0.044, 0.074, 0.125};
			out.push_back(about("body", c, sh + Everywhere * 0.018, 0.0030, 3000, cloth, at(c, bag(sh, 0.026, 0.008, 0.0036, 80.0 + s, 13.0))));
			out.push_back(about("body", c, sh + Everywhere * 0.018, 0.0017, 1500, web, at(c, [sh, s](const V& p) { return both(std::fabs(bag(sh, 0.026, 0.008, 0.0036, 80.0 + s, 13.0)(p) - 0.0012) - 0.0012, std::fabs(p.z + sh.z * 0.45) - 0.0100, 0.001); })));
		}
	}
	if (level == 3)
	{
		// The lid over its top, drawn down by two straps, and a rolled mat under its foot.
		const V c{0, h.y + lift + 0.030, -h.z * 0.93};
		const Field lid = bag({h.x * 0.98, h.y * 0.92, 0.074}, 0.040, 0.012, 0.0050, 90.0, 10.0);
		out.push_back(about("body", c, {h.x + 0.022, h.y + 0.022, 0.100}, 0.0032, 4600, cloth, at(c, lid)));
		for (double x : {-0.095, 0.095})
		{
			out.push_back(part("body", {x - 0.014, h.y + lift, -h.z - 0.09}, {x + 0.014, top + 0.075, -0.150}, 0.0016, 1500, web, [=](const V& p) { return both(both(std::fabs(join(lid(p - c), main_bag(p - mid), 0.03) - 0.0014) - 0.0013, std::fabs(p.x - x) - 0.0105, 0.001), h.y + lift + 0.02 - p.y, 0.001); }));
			put(out, buckle({x, top + 0.040, -h.z * 0.93 + 0.088}, Turn::about({1, 0, 0}, 42.0), 0.0125));
		}
		const V m{0, 0.078, h.z + 0.066};
		out.push_back(about("body", m, {h.x * 1.08, 0.076, 0.076}, 0.0026, 5200, of("39493a", 0.95, 0.0, 4.0, 0.10, 14.0), at(m, Turn::about({0, 0, 1}, 90.0), [h](const V& p)
		{
			const double a = std::atan2(p.z, p.x) / (2.0 * Pi) + 0.5, d = std::hypot(p.x, p.z);
			const double turn = (d - a * 0.0095) / 0.0095, ridge = std::fabs(turn - std::floor(turn) - 0.5) * 2.0;
			return both(d - 0.0600 - a * 0.0095 - 0.0012 * noise(p * 26.0), std::fabs(p.y) - h.x * 1.02 + 0.0045 * (1.0 - smooth(0.0, 0.35, ridge)), 0.004);
		})));
		for (double x : {-0.110, 0.110})
		{
			out.push_back(about("body", {x, 0.078, h.z + 0.066}, {0.014, 0.080, 0.080}, 0.0016, 1400, web, [x, m](const V& p) { return both(std::fabs(std::hypot(p.y - m.y, p.z - m.z) - 0.0712) - 0.0014, std::fabs(p.x - x) - 0.0110, 0.001); }));
		}
	}
	// The handle at its top.
	{
		const double z = level == 3 ? -h.z - 0.066 : -h.z - 0.010, y = h.y * (level == 3 ? 0.9 : 0.8) + lift;
		std::vector<V> line = curve({{-0.042, y, z + 0.008}, {-0.034, y + 0.004, z - 0.020}, {0.0, y + 0.006, z - 0.030}, {0.034, y + 0.004, z - 0.020}, {0.042, y, z + 0.008}}, 5);
		out.push_back(part("body", {-0.060, y - 0.018, z - 0.046}, {0.060, y + 0.024, z + 0.022}, 0.0016, 1400, web, band(line, std::vector<V>(line.size(), V{0, 1, 0}), 0.0110, 0.0028)));
	}
	if (thread)
	{
		const V light = hue(level == 1 ? "b89a6c" : level == 2 ? "9a9670" : "6c7356");
		for (const Pocket& k : pockets)
		{
			std::vector<V> path;
			const double x = k.h.x * 0.86, z = k.h.z * 0.86, y = k.c.y + k.h.y + 0.05;
			for (const auto& q : {std::array<double, 2>{-x, z}, std::array<double, 2>{-x, -z}, std::array<double, 2>{x, -z}, std::array<double, 2>{x, z}, std::array<double, 2>{-x, z}})
			{
				path.push_back({k.c.x + q[0], y, k.c.z + q[1]});
			}
			sew(*thread, at(k.c, bag(k.h, 0.022, 0.010, 0.0036, k.seed, 13.0)), path, {0, -1, 0}, light, 0.0060, 0.0007);
		}
	}
	return out;
}

// ---- Attachments (each along Z, its front toward -Z) ------------------------------------------

Parts attachment(const std::string& kind)
{
	Parts out;
	const Coat black = of("1c1d1f", 0.45, 0.55, 5.0), rubber = of("1b1c1d", 0.62, 0.0, 4.0);
	const Turn along = Turn::about({1, 0, 0}, 90.0);
	if (kind == "suppressor")
	{
		const Field tube = lathe({{0.0045, -0.0900}, {0.0180, -0.0900}, {0.0195, -0.0885}, {0.0195, 0.0640}, {0.0180, 0.0660}, {0.0165, 0.0670}, {0.0165, 0.0880}, {0.0155, 0.0890}, {0.0075, 0.0890}});
		out.push_back(about("body", {0, 0.0195, 0}, {0.022, 0.022, 0.093}, 0.0008, 7000, black, at({0, 0.0195, 0}, along, [tube](const V& p)
		{
			const double a = std::atan2(p.z, p.x);
			const double flat = 0.0012 * smooth(0.5, 0.95, std::cos(a * 8.0)) * smooth(-0.070, -0.060, p.y) * smooth(0.050, 0.040, p.y);
			const double grip = p.y > 0.069 && p.y < 0.086 ? 0.0006 * smooth(-0.2, 0.4, std::cos(a * 30.0)) : 0.0;
			const double bore = std::hypot(p.x, p.z) - 0.0043;
			return cut(tube(p) + flat + grip, bore, 0.0006);
		})));
	}
	else if (kind == "compensator")
	{
		out.push_back(about("body", {0, 0.0125, 0}, {0.016, 0.016, 0.036}, 0.0006, 5000, black, at({0, 0.0125, 0}, [](const V& p)
		{
			const V q{p.x, p.z, p.y};
			double d = cyl(q, 0.0125, 0.032, 0.001);
			d = cut(d, std::hypot(p.x, p.y) - 0.0043, 0.0005);
			for (double z : {-0.020, -0.008, 0.004})
			{
				d = cut(d, box({p.x, p.y - 0.012, p.z - z}, {0.020, 0.0095, 0.0032}, 0.001), 0.0006);
			}
			return d;
		})));
	}
	else if (kind == "extended_mag")
	{
		out.push_back(about("body", {0, 0.0135, 0}, {0.045, 0.018, 0.125}, 0.0010, 6000, of("23221f", 0.55, 0.0, 4.0), [](const V& p)
		{
			// (Bent as the long ones are.)
			const double bend = 1.7 * (p.z + 0.02) * (p.z + 0.02), x = p.x - bend + 0.006;
			double d = box({x, p.y - 0.0135, p.z}, {0.0285, 0.0128, 0.112}, 0.003);
			d -= 0.0012 * smooth(0.0, 0.5, std::sin(p.z * 260.0)) * smooth(-0.075, -0.065, p.z) * smooth(0.022, 0.018, std::fabs(x));
			return join(d, box({x, p.y - 0.0135, p.z - 0.111}, {0.0315, 0.0150, 0.0050}, 0.003), 0.002);
		}));
		out.push_back(about("body", {0.008, 0.0135, -0.115}, {0.024, 0.008, 0.012}, 0.0007, 700, of("b98a3c", 0.28, 1.0, 5.0), [](const V& p) { return capsule(p, {-0.012, 0.0135, -0.1135}, {0.022, 0.0135, -0.1135}, 0.0047); }));
	}
	else if (kind == "vertical_grip")
	{
		out.push_back(about("body", {0, 0.017, 0}, {0.022, 0.020, 0.062}, 0.0008, 6500, rubber, [](const V& p)
		{
			const V q{p.x, p.y - 0.017, p.z};
			double d = std::hypot(q.x * 0.86, q.y) - 0.0145 - 0.0014 * std::sin(q.z * 95.0 + 1.2);
			d = both(d, std::fabs(q.z - 0.006) - 0.048, 0.004) + 0.0005 * smooth(0.0, 0.6, std::sin(q.z * 700.0));
			d = join(d, box(q - V{0, 0, -0.049}, {0.0185, 0.0155, 0.0085}, 0.002), 0.004);
			return cut(d, box(q - V{0, 0, -0.057}, {0.0105, 0.020, 0.0045}, 0.001), 0.001);
		}));
		out.push_back(about("body", {0, 0.017, -0.049}, {0.026, 0.006, 0.006}, 0.0006, 500, of("3a3b3d", 0.35, 0.9, 5.0), [](const V& p) { return capsule(p, {-0.021, 0.017, -0.049}, {0.021, 0.017, -0.049}, 0.0032); }));
	}
	else
	{
		out.push_back(about("body", {0, 0.0165, 0}, {0.024, 0.021, 0.036}, 0.0007, 5200, black, [](const V& p)
		{
			const V q = p - V{0, 0.0165, 0};
			double d = box(q, {0.0165, 0.0125, 0.0290}, 0.003);
			d = join(d, box(q - V{0, -0.0125, 0}, {0.0120, 0.0040, 0.0200}, 0.001), 0.001);
			d = cut(d, cyl({q.x + 0.006, q.z + 0.030, q.y - 0.002}, 0.0052, 0.004, 0.0004), 0.0006);
			return join(d, cyl({q.x - 0.002, q.y - 0.0132, q.z - 0.012}, 0.0060, 0.0016, 0.0006), 0.001);
		}));
		out.push_back(about("body", {-0.006, 0.0185, -0.0268}, {0.006, 0.006, 0.003}, 0.0005, 300, of("8a0d10", 0.05, 0.0, 0.0, 0.0), [](const V& p) { return cyl({p.x + 0.006, p.z + 0.0268, p.y - 0.0185}, 0.0048, 0.0008, 0.0004); }));
	}
	return out;
}

// What the roll of bandages lying about is: one roll its end run out, two still in their paper.
Parts bandages()
{
	Parts out = moved(roll(), {-0.020, 0.0215, 0.012}, Turn::about({0, 1, 0}, 12.0) * Turn::about({0, 0, 1}, 90.0) * Turn::about({0, 1, 0}, 96.0));
	const Coat gauze = of(Gauze, 0.95, 0.0, 2.0, 0.06, 60.0), paper = of("a98f68", 0.8, 0.0, 6.0, 0.12, 40.0);
	const Turn t = Turn::about({0, 1, 0}, 12.0);
	const V from{-0.020, 0.0, 0.012};
	out.push_back(about("body", {-0.005, 0.010, 0.075}, {0.055, 0.016, 0.075}, 0.0009, 2200, gauze, at(from, t, [](const V& p)
	{
		const double y = 0.0009 + 0.0026 * std::pow(std::fabs(std::sin(p.z * 46.0)), 1.6) + 0.0008 * noise({p.x * 60.0, 0.0, p.z * 40.0});
		return both(std::fabs(p.y - y) - 0.0006, rect(p.x + 0.004 * std::sin(p.z * 30.0), p.z - 0.056, 0.0345, 0.056, 0.002), 0.0004);
	})));
	for (int k = 0; k < 2; ++k)
	{
		const V c{0.052 + 0.012 * k, 0.0195, -0.034 + 0.056 * k};
		out.push_back(about("body", c, {0.048, 0.026, 0.048}, 0.0010, 2600, paper, at(c, Turn::about({0, 1, 0}, 24.0 - 70.0 * k) * Turn::about({0, 0, 1}, 90.0), [k](const V& p)
		{
			// (Paper drawn tight round it, gathered at the ends.)
			const double e = std::fabs(p.y) - 0.030, r = 0.0192 - 0.012 * smooth(0.0, 0.010, e);
			const double a = std::atan2(p.z, p.x);
			return both(std::hypot(p.x, p.z) - r - 0.0011 * folds(p * 70.0 + Everywhere * k) - 0.0012 * smooth(0.0, 0.006, e) * std::sin(a * 11.0), std::fabs(p.y) - 0.041, 0.001);
		})));
	}
	return out;
}
Parts bottleLying()
{
	Parts out = moved(bottle(), {0.0, 0.0236, 0.0}, Turn::about({0, 1, 0}, 25.0) * Turn::about({0, 0, 1}, 90.0), "body");
	put(out, moved(pill(), {0.045, 0.0033, 0.040}, Turn::about({0, 1, 0}, 40.0)));
	put(out, moved(pill(), {0.058, 0.0033, 0.020}, Turn::about({0, 1, 0}, -30.0)));
	return out;
}

// ---- What goes round a forearm ----------------------------------------------------------------

// A forearm as forearms.py measured it: elbow at nothing, wrist along +Y, the back of the hand +X.
struct Forearm
{
	std::string name;
	double length = 0.3;
	V o, x, y, z;      // the bone that what is put on it hangs from
	std::array<std::array<double, 24>, 17> r{};

	double at(double h, double turn) const
	{
		const double i = clamp(h / length, 0.0, 1.0) * 16.0;
		double k = turn / (2.0 * Pi) * 24.0;
		k -= std::floor(k / 24.0) * 24.0;
		const int i0 = std::min(15, static_cast<int>(i)), k0 = static_cast<int>(k) % 24, k1 = (k0 + 1) % 24;
		const double fi = i - i0, fk = k - std::floor(k);
		const auto row = [&](int q) { return mix(r[static_cast<size_t>(q)][static_cast<size_t>(k0)], r[static_cast<size_t>(q)][static_cast<size_t>(k1)], fk); };
		return mix(row(i0), row(i0 + 1), fi);
	}
	// As a cloth drawn tight lies on it: over the hollows, not down in them.
	double tight(double h, double turn) const
	{
		double sum = 0.0, most = 0.0;
		for (int a = -3; a <= 3; ++a)
		{
			for (int b = -1; b <= 1; ++b)
			{
				const double q = at(h + b * 0.012, turn + a * 0.16) * (a == 0 ? 1.0 : 0.995);
				sum += q;
				most = std::max(most, q);
			}
		}
		return mix(sum / 21.0, most, 0.6);
	}
	V place(double h, double turn, double over) const
	{
		const double q = tight(h, turn) + over;
		return {q * std::cos(turn), h, q * std::sin(turn)};
	}
	V bone(const V& p) const { const V d = p - o; return {d.dot(x), d.dot(y), d.dot(z)}; }
	V way(const V& d) const { return {d.dot(x), d.dot(y), d.dot(z)}; }
};
std::vector<Forearm> forearms(const std::string& path)
{
	std::vector<Forearm> out;
	std::FILE* f = std::fopen(path.c_str(), "r");
	char name[64];
	Forearm a;
	double b[12];
	while (f && std::fscanf(f, "%63s %lf", name, &a.length) == 2)
	{
		a.name = name;
		bool bAll = true;
		for (double& v : b)
		{
			bAll = std::fscanf(f, "%lf", &v) == 1 && bAll;
		}
		for (auto& row : a.r)
		{
			for (double& v : row)
			{
				bAll = std::fscanf(f, "%lf", &v) == 1 && bAll;
			}
		}
		a.o = {b[0], b[1], b[2]};
		a.x = {b[3], b[4], b[5]};
		a.y = {b[6], b[7], b[8]};
		a.z = {b[9], b[10], b[11]};
		if (bAll)
		{
			out.push_back(a);
		}
	}
	if (f)
	{
		std::fclose(f);
	}
	return out;
}

// A sheet of `nu` by `nv` points, two-sided by the material: point(u, v) in the arm's frame.
template <typename F>
void sheet(Mesh& to, const Forearm& arm, int nu, int nv, const Paint& paint, const F& point)
{
	const int from = static_cast<int>(to.p.size());
	for (int i = 0; i <= nu; ++i)
	{
		for (int k = 0; k <= nv; ++k)
		{
			const double u = static_cast<double>(i) / nu, v = static_cast<double>(k) / nv, e = 0.002;
			const V p = point(u, v), du = point(u + e / 4.0, v) - point(u - e / 4.0, v), dv = point(u, v + e * 5.0) - point(u, v - e * 5.0);
			V n = du.cross(dv).unit();
			if (n.dot(V{p.x, 0.0, p.z}) < 0.0)
			{
				n = n * -1.0;
			}
			to.p.push_back(arm.bone(p));
			to.n.push_back(arm.way(n));
			to.c.push_back(paint);
			to.uv.push_back({u, v});
			const double rim = std::min(v, 1.0 - v);
			to.shade.push_back(mix(0.72, 1.0, smooth(0.0, 0.12, rim)));
			to.edge.push_back(rim < 0.03 ? 0.6 : 0.0);
		}
	}
	const V mid = to.p[static_cast<size_t>(from)];
	(void)mid;
	for (int i = 0; i < nu; ++i)
	{
		for (int k = 0; k < nv; ++k)
		{
			const int a = from + i * (nv + 1) + k, b = a + 1, c = a + nv + 1, d = c + 1;
			const V face = (to.p[static_cast<size_t>(b)] - to.p[static_cast<size_t>(a)]).cross(to.p[static_cast<size_t>(c)] - to.p[static_cast<size_t>(a)]);
			if (face.dot(to.n[static_cast<size_t>(a)]) > 0.0)
			{
				to.t.push_back({a, b, c});
				to.t.push_back({b, d, c});
			}
			else
			{
				to.t.push_back({a, c, b});
				to.t.push_back({b, c, d});
			}
		}
	}
}

// How the bandage goes round: from the wrist's side of the wound to the elbow's, each turn half over
// the last. WowMedic knows the same line (Rules/WowMedic.cpp: Wrap), for the hand that leads the roll.
constexpr double WrapTurns = 4.0, WrapFrom = 0.80, WrapTo = 0.50, WrapHalf = 0.032, WrapStart = -0.6;

void wrapOf(const Forearm& arm, std::map<std::string, Mesh>& out)
{
	const double size = arm.length / 0.295;
	const Paint gauze{hue(Gauze), 0.95, 0.0, 2.0};
	const double half = WrapHalf * (size < 0.9 ? 0.85 : 1.0);
	sheet(out["body"], arm, 400, 10, gauze, [&](double u, double v)
	{
		const double turn = 2.0 * Pi * (WrapTurns * u + WrapStart), h = arm.length * mix(WrapFrom, WrapTo, smooth(0.10, 0.95, u) * 0.5 + u * 0.5);
		const double side = (v - 0.5) * 2.0;
		// (Slanting as it climbs, slack in small folds, its edges drawn in.)
		const double fold = 0.0007 * folds({turn * 1.1, side * 1.6 + u * 9.0, 2.0}) + 0.0005 * std::sin(side * 5.0 + turn * 2.0) * std::sin(turn * 3.0 + 1.0);
		const double lift = 0.0014 + 0.0011 * WrapTurns * u - 0.0006 * std::pow(std::fabs(side), 6.0);
		return arm.place(h + side * half + 0.0018 * std::sin(turn * 1.7), turn, lift + fold);
	});
	// The pad under it, over the wound.
	sheet(out["pad"], arm, 40, 28, {hue("e4dfd2"), 0.97, 0.0, 2.0}, [&](double u, double v)
	{
		const double a = (u - 0.5) * 1.5, w = (v - 0.5) * 2.0, e = std::max(std::fabs(u - 0.5) * 2.0, std::fabs(w));
		return arm.place(arm.length * 0.65 + w * 0.036 * size, a - 0.20, 0.0004 + 0.0034 * smooth(1.0, 0.85, e) + 0.0004 * noise({a * 9.0, w * 6.0, 1.0}));
	});
	// Blood on the sleeve round the wound: only a place for the material to draw it.
	sheet(out["stain"], arm, 48, 40, {hue("5a0a0c"), 0.35, 0.0, 0.0}, [&](double u, double v) { return arm.place(arm.length * mix(0.42, 0.90, v), (u - 0.5) * 3.6 - 0.20, 0.0010); });
}

// A tourniquet on the arm above the wound: the strap, its plate, and the rod that is turned.
constexpr double StrapAt = 0.30, StrapFace = -0.35;
Parts strapOf(const Forearm& arm, V& pivot)
{
	Parts out;
	const double h0 = arm.length * StrapAt, half = 0.0185;
	const Coat black = of("202225", 0.85, 0.0, 3.0), plastic = of("191a1c", 0.45, 0.0, 4.0);
	const auto turned = [](const V& p) { return std::atan2(p.z, p.x); };
	const double top = arm.tight(h0, StrapFace);
	const V c{top * std::cos(StrapFace), h0, top * std::sin(StrapFace)};
	pivot = c + V{std::cos(StrapFace), 0.0, std::sin(StrapFace)} * 0.0125;
	out.push_back(part("body", {-0.095, h0 - 0.03, -0.095}, {0.095, h0 + 0.03, 0.095}, 0.0013, 3600, black, [=](const V& p)
	{
		const double r = std::hypot(p.x, p.z), t = turned(p);
		const double base = arm.tight(h0 + (p.y - h0) * 0.5, t) + 0.0030 + 0.0010 * std::sin(t * 9.0 + p.y * 60.0);
		return both(std::fabs(r - base) - 0.0014, std::fabs(p.y - h0) - half, 0.001);
	}));
	// Its loose end, folded back along itself.
	out.push_back(part("body", {-0.095, h0 - 0.03, -0.095}, {0.095, h0 + 0.03, 0.095}, 0.0013, 1500, black, [=](const V& p)
	{
		const double r = std::hypot(p.x, p.z), t = turned(p);
		const double base = arm.tight(h0, t) + 0.0066 + 0.0020 * smooth(1.6, 2.2, t);
		return both(both(std::fabs(r - base) - 0.0013, std::fabs(p.y - h0 + 0.001) - half + 0.001, 0.001), std::fabs(t - 1.2) - 1.0, 0.02);
	}));
	const Turn face = Turn::about({0, 1, 0}, -StrapFace * 180.0 / Pi);     // +X out of the arm here
	out.push_back(about("body", c, Everywhere * 0.05, 0.0010, 2600, plastic, at(c, face, [=](const V& p)
	{
		// (A curved plate, the horns that hold the rod when it is turned.)
		const double bow = 6.0 * p.z * p.z;
		double d = box({p.x - 0.0055 + bow, p.y, p.z}, {0.0022, half + 0.002, 0.036}, 0.002);
		const double clip = both(std::fabs(rect(p.x - 0.0125 + bow, p.y, 0.0085, 0.0105, 0.006)) - 0.0017, std::fabs(p.z - 0.027) - 0.0075, 0.001);
		return join(d, cut(clip, 0.0195 - p.x - bow, 0.001), 0.002);
	})));
	for (const Part& s : moved({about("rod", {0, 0, 0}, {0.008, 0.008, 0.056}, 0.0008, 1500, plastic, [](const V& p)
	{
		const double r = std::hypot(p.x, p.y);
		return both(r - 0.0046 + 0.0006 * smooth(0.2, 0.8, std::cos(std::atan2(p.y, p.x) * 6.0)) - 0.0012 * smooth(0.046, 0.051, std::fabs(p.z)), std::fabs(p.z) - 0.0525, 0.002);
	})}, {0, 0, 0}, face))
	{
		out.push_back(s);
	}
	return out;
}
void toBone(Mesh& m, const Forearm& arm, const V& from)
{
	for (size_t i = 0; i < m.p.size(); ++i)
	{
		m.p[i] = from.len() > 0.0 ? arm.way(m.p[i]) : arm.bone(m.p[i]);
		m.n[i] = arm.way(m.n[i]);
	}
}
// The piece of bandage between the roll and the arm: a metre along +Y, drawn out as it is needed.
Mesh strip()
{
	Mesh out;
	Forearm flat;
	flat.o = {};
	flat.x = {1, 0, 0};
	flat.y = {0, 1, 0};
	flat.z = {0, 0, 1};
	sheet(out, flat, 40, 10, {hue(Gauze), 0.95, 0.0, 2.0}, [](double u, double v)
	{
		const double w = (v - 0.5) * 2.0;
		return V{0.0010 * std::sin(w * 7.0 + u * 5.0) + 0.0012 * std::cos(w * 3.0) * std::sin(u * Pi), u, w * WrapHalf * (1.0 - 0.10 * std::sin(u * Pi))};
	});
	return out;
}

struct Thing
{
	std::string name;
	std::function<Parts(std::map<std::string, Mesh>&)> make;
	double reach;      // how far off what stands near darkens it
	double sink;       // the ground it lies on (0: none)
	double keep = 1.0; // the share of its triangles it can do with: what is big is seen from further off
};

} // namespace

int main(int argc, char** argv)
{
	if (argc < 2)
	{
		std::printf("kit <out folder> [names]\n");
		return 1;
	}
	const std::vector<Forearm> arms = forearms(std::string(KIT_HOME) + "/forearms.txt");
	std::string places;
	std::vector<Thing> things = {
		{"roll", [](auto&) { return roll(); }, 0.02, 0.0},
		{"dressing", [](auto&) { return roll("body", 0.0215, 0.040, "b99a72"); }, 0.02, 0.0},
		{"injector", [](auto&) { return injector(); }, 0.02, 0.0},
		{"bottle", [](auto&) { return bottle(); }, 0.02, 0.0},
		{"pill", [](auto&) { return pill(); }, 0.004, 0.0},
		{"pouch", [](auto& thread) { Parts p = pouch(&thread["body"]); pouchFlapThread(thread["flap"]); return p; }, 0.05, 0.0},
		{"loot_bandage", [](auto&) { return bandages(); }, 0.04, 1e-6},
		{"loot_kit", [](auto& thread)
			{
				const Turn lie = Turn::about({0, 1, 0}, 8.0) * Turn::about({1, 0, 0}, -90.0);
				Mesh sewn;
				Parts p = moved(pouch(&sewn), {0, 0.0385, 0}, lie, "body");
				pouchFlapThread(sewn);
				for (size_t i = 0; i < sewn.p.size(); ++i)
				{
					sewn.p[i] = V{0, 0.0385, 0} + lie.out(sewn.p[i]);
					sewn.n[i] = lie.out(sewn.n[i]);
				}
				thread["body"].add(sewn);
				return p;
			}, 0.05, 1e-6},
		{"loot_syringe", [](auto&) { return moved(injector(), {0, 0.0152, 0}, Turn::about({0, 1, 0}, 20.0) * Turn::about({0, 0, 1}, 90.0), "body"); }, 0.03, 1e-6},
		{"loot_pills", [](auto&) { return bottleLying(); }, 0.03, 1e-6},
		{"loot_grenade", [](auto&) { return moved(frag(), {0, 0.0335, 0}, Turn::about({0, 1, 0}, 30.0) * Turn::about({0, 0, 1}, 74.0), "body"); }, 0.03, 1e-6},
		{"loot_smoke", [](auto&) { return moved(smoke(), {0, 0.0298, 0}, Turn::about({0, 1, 0}, 14.0) * Turn::about({0, 0, 1}, 90.0) * Turn::about({0, 1, 0}, 70.0), "body"); }, 0.03, 1e-6},
		{"loot_flash", [](auto&) { return moved(flash(), {0, 0.0223, 0}, Turn::about({0, 1, 0}, -18.0) * Turn::about({0, 0, 1}, 90.0) * Turn::about({0, 1, 0}, 90.0), "body"); }, 0.03, 1e-6},
	};
	for (const char* k : {"rifle", "marksman", "shotgun", "pistol"})
	{
		things.push_back({std::string("loot_ammo_") + k, [k](auto&) { return ammo(k); }, std::strcmp(k, "rifle") == 0 ? 0.10 : 0.04, 1e-6, 0.7});
	}
	for (int level = 1; level <= 3; ++level)
	{
		const std::string n = std::to_string(level);
		things.push_back({"loot_vest_" + n, [level](auto& thread) { return vest(level, &thread["body"]); }, 0.07, 1e-6, 0.55});
		things.push_back({"loot_helmet_" + n, [level](auto&) { return helmet(level); }, 0.08, 1e-6, 0.7});
		things.push_back({"loot_backpack_" + n, [level](auto& thread) { return pack(level, &thread["body"]); }, 0.10, 1e-6, 0.55});
	}
	for (const char* k : {"suppressor", "compensator", "extended_mag", "vertical_grip", "laser"})
	{
		things.push_back({std::string("loot_") + k, [k](auto&) { return attachment(k); }, 0.03, 1e-6});
	}
	for (const Thing& t : things)
	{
		bool bWanted = argc == 2;
		for (int k = 2; k < argc; ++k)
		{
			bWanted = bWanted || t.name.rfind(argv[k], 0) == 0;
		}
		if (!bWanted)
		{
			continue;
		}
		std::printf("%s\n", t.name.c_str());
		std::map<std::string, Mesh> thread;
		Parts parts = t.make(thread);
		for (Part& p : parts)
		{
			p.most = static_cast<int>(p.most * t.keep);
		}
		std::map<std::string, Mesh> made = forge::forge(parts, t.reach, t.sink);
		for (auto& [piece, m] : thread)
		{
			made[piece].add(m);
		}
		for (const auto& [piece, m] : made)
		{
			write(m, std::string(argv[1]) + "/" + t.name + "." + piece + ".kit");
			std::printf("  %s.%s: %zu triangles\n", t.name.c_str(), piece.c_str(), m.t.size());
		}
		std::fflush(stdout);
	}
	if (argc == 2 || std::strncmp(argv[2], "arm", 3) == 0)
	{
		// What goes on a forearm is made on the arm it is for, in the space of the bone it hangs from.
		for (const Forearm& arm : arms)
		{
			std::map<std::string, Mesh> made, strap;
			wrapOf(arm, made);
			V pivot;
			strap = forge::forge(strapOf(arm, pivot), 0.02, 0.0);
			toBone(strap["body"], arm, {});
			toBone(strap["rod"], arm, pivot);
			for (const auto& [piece, m] : made)
			{
				write(m, std::string(argv[1]) + "/wrap_" + arm.name + "." + piece + ".kit");
			}
			for (const auto& [piece, m] : strap)
			{
				write(m, std::string(argv[1]) + "/strap_" + arm.name + "." + piece + ".kit");
			}
			const V p = arm.bone(pivot), a = arm.way({std::cos(StrapFace), 0.0, std::sin(StrapFace)});
			char line[256];
			std::snprintf(line, sizeof line, "strap_%s pivot %.6f %.6f %.6f %.6f %.6f %.6f\n", arm.name.c_str(), p.x, p.y, p.z, a.x, a.y, a.z);
			places += line;
		}
		write(strip(), std::string(argv[1]) + "/strip.body.kit");
		if (std::FILE* f = std::fopen((std::string(argv[1]) + "/places.txt").c_str(), "w"))
		{
			std::fputs(places.c_str(), f);
			std::fclose(f);
		}
	}
	return 0;
}
