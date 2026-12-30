#include "paint.h"
#include "locks.h"

#include <cstdio>

namespace
{
	double line(double v) { return std::pow(v / 255.0, 2.2); }
	uint8_t seen(double v) { return static_cast<uint8_t>(std::lround(clamp(std::pow(clamp(v, 0, 1), 1 / 2.2), 0, 1) * 255)); }
	double lum(const V3& c) { return c.x * 0.30 + c.y * 0.59 + c.z * 0.11; }

	double beard(const V3& r)
	{
		// (`r` from the middle between the eyes.)
		const double back = clamp((0.045 - r.z) / 0.09, 0, 1), top = mix(-0.052, -0.012, std::pow(back, 1.6));
		const double lips = clamp(1.6 - std::hypot(r.x / 0.024, (r.y + 0.072) / 0.0085), 0, 1) * (r.z > 0 ? 1 : 0);
		return smooth(top + 0.004, top - 0.010, r.y) * smooth(-0.158, -0.128, r.y) * (1 - lips) * smooth(-0.075, -0.05, r.z);
	}

	double scalp(const V3& r)
	{
		return std::max(smooth(0.042, 0.060, r.y), smooth(-0.050, -0.078, r.z) * smooth(-0.115, -0.085, r.y));
	}

	// A value at each corner of a mesh's faces, spread over the picture they are photographed on.
	std::vector<float> spread(const Mesh& m, const Picture& p, const std::function<bool(size_t)>& which, const std::function<double(size_t)>& value)
	{
		std::vector<float> out(static_cast<size_t>(p.w) * static_cast<size_t>(p.h), -1.0f);
		for (size_t t = 0; t < m.tri.size(); ++t)
		{
			if (!which(t))
			{
				continue;
			}
			double x[3], y[3], v[3];
			for (size_t i = 0; i < 3; ++i)
			{
				const size_t k = static_cast<size_t>(m.tri[t][i]);
				x[i] = m.u[k] * p.w;
				y[i] = m.v[k] * p.h;
				v[i] = value(k);
			}
			const double all = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0]);
			if (std::abs(all) < 1e-9)
			{
				continue;
			}
			const int x0 = static_cast<int>(std::floor(std::min({x[0], x[1], x[2]}))) - 2, x1 = static_cast<int>(std::ceil(std::max({x[0], x[1], x[2]}))) + 2;
			const int y0 = static_cast<int>(std::floor(std::min({y[0], y[1], y[2]}))) - 2, y1 = static_cast<int>(std::ceil(std::max({y[0], y[1], y[2]}))) + 2;
			for (int yy = y0; yy <= y1; ++yy)
			{
				for (int xx = x0; xx <= x1; ++xx)
				{
					const double px = xx + 0.5, py = yy + 0.5;
					const double b = ((px - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (py - y[0])) / all, c = ((x[1] - x[0]) * (py - y[0]) - (px - x[0]) * (y[1] - y[0])) / all, a = 1 - b - c;
					// (A little over the edge too, for the smaller copies of the picture.)
					const double out0 = -2.5 / std::max(1.0, std::sqrt(std::abs(all)));
					if (a < out0 || b < out0 || c < out0)
					{
						continue;
					}
					const int ux = ((xx % p.w) + p.w) % p.w, uy = ((yy % p.h) + p.h) % p.h;
					float& to = out[static_cast<size_t>(uy) * static_cast<size_t>(p.w) + static_cast<size_t>(ux)];
					if (to < 0 || (a >= 0 && b >= 0 && c >= 0))
					{
						to = static_cast<float>(clamp(a * v[0] + b * v[1] + c * v[2], 0, 1));
					}
				}
			}
		}
		return out;
	}

	V3 mean(const Picture& p, const std::vector<float>& much, const std::function<bool(const V3&)>& which = {})
	{
		V3 sum;
		double n = 0;
		for (size_t i = 0; i < much.size(); ++i)
		{
			const V3 c{line(p.px[i * 4]), line(p.px[i * 4 + 1]), line(p.px[i * 4 + 2])};
			if (much[i] > 0.5f && (!which || which(c)))
			{
				sum += c;
				++n;
			}
		}
		return n > 0 ? sum * (1 / n) : V3{0.3, 0.3, 0.3};
	}

	// Everybody's skin to one tone: the game gives each person his own.
	const V3 SKIN{0.46, 0.27, 0.18};
	constexpr double GREY = 0.30;

	struct Island { double high = 0, area = 0; };
	std::vector<double> heights(const Mesh& m)
	{
		// How high, on the whole, the piece of clothing each corner is of hangs.
		std::vector<int> root(m.p.size());
		for (size_t i = 0; i < root.size(); ++i)
		{
			root[i] = static_cast<int>(i);
		}
		const auto top = [&](int i) { while (root[static_cast<size_t>(i)] != i) { i = root[static_cast<size_t>(i)] = root[static_cast<size_t>(root[static_cast<size_t>(i)])]; } return i; };
		std::map<std::array<int64_t, 5>, int> one;
		for (size_t i = 0; i < m.p.size(); ++i)
		{
			const auto [it, fresh] = one.try_emplace({std::llround(m.p[i].x * 1e4), std::llround(m.p[i].y * 1e4), std::llround(m.p[i].z * 1e4), std::llround(m.u[i] * 1e4), std::llround(m.v[i] * 1e4)}, static_cast<int>(i));
			root[static_cast<size_t>(top(static_cast<int>(i)))] = top(it->second);
		}
		for (const auto& t : m.tri)
		{
			root[static_cast<size_t>(top(t[1]))] = top(t[0]);
			root[static_cast<size_t>(top(t[2]))] = top(t[0]);
		}
		std::map<int, Island> all;
		for (const auto& t : m.tri)
		{
			const V3 a = m.p[static_cast<size_t>(t[0])], b = m.p[static_cast<size_t>(t[1])], c = m.p[static_cast<size_t>(t[2])];
			const double area = len(cross(b - a, c - a));
			Island& q = all[top(t[0])];
			q.high += (a.y + b.y + c.y) / 3 * area;
			q.area += area;
		}
		std::vector<double> out;
		for (size_t i = 0; i < m.p.size(); ++i)
		{
			const Island& q = all[top(static_cast<int>(i))];
			out.push_back(q.high / std::max(q.area, 1e-12));
		}
		return out;
	}
}

void marked(Mesh& m, const Skeleton& s, bool head, bool female)
{
	const V3 e = s.at("eye_l");
	const std::vector<double> high = head ? std::vector<double>{} : heights(m);
	std::vector<uint8_t> lock(m.p.size(), 0);
	for (size_t t = 0; t < m.tri.size(); ++t)
	{
		for (const int i : m.tri[t])
		{
			lock[static_cast<size_t>(i)] = m.slot[t] == STRAND;
		}
	}
	for (size_t i = 0; i < m.p.size(); ++i)
	{
		const V3 r{m.p[i].x, m.p[i].y - e.y, m.p[i].z - e.z};
		if (lock[i])
		{
			continue;
		}
		m.c[i] = head ? std::array<double, 4>{female ? 0 : beard(r), m.c[i][1], 0, 0} : std::array<double, 4>{0, 0, high[i] < 0.13 ? 1.0 : 0.0, 0};
	}
}

void paint(Model& men, Model& women, const std::string& folder)
{
	const std::pair<const char*, bool> avatars[] = {{"male_adult_01", false}, {"male_adult_02", false}, {"male_adult_03", false}, {"male_adult_04", false}, {"male_adult_05", false}, {"male_adult_08", false},
		{"female_adult_01", true}, {"female_adult_02", true}, {"female_adult_04", true}};
	share(9, [&](int k) {
		const auto [name, female] = avatars[k];
		Model& m = female ? women : men;
		const Skeleton& s = m.bones;
		const Body& b = *m.bodies.at(name);
		const std::string tag = std::string(name).substr(std::string(name).size() - 2) + (female ? "f" : "m");
		const V3 e = s.at("eye_l");
		const auto from = [&](size_t i) { return V3{b.mesh.p[i].x, b.mesh.p[i].y - e.y, b.mesh.p[i].z - e.z}; };
		{
			Picture p = b.head;
			const auto headed = [&](size_t t) { return b.mesh.slot[t] == HEAD; };
			// (The tone is told by the cheeks and the forehead.)
			const std::vector<float> cheek = spread(b.mesh, p, headed, [&](size_t i) {
				const V3 r = from(i);
				return r.z > 0 && ((r.y > -0.055 && r.y < -0.02 && std::abs(r.x) > 0.025 && std::abs(r.x) < 0.055) || (r.y > 0.028 && r.y < 0.045 && std::abs(r.x) < 0.04)) ? 1.0 : 0.0;
			});
			const std::vector<float> hair = spread(b.mesh, p, headed, [&](size_t i) { return scalp(from(i)); });
			// (All of the scalp that any of his three ways of wearing it covers: the material takes each its own.)
			const std::vector<float> line_ = spread(b.mesh, p, headed, [&](size_t i) {
				double most = 0;
				for (int face = 0; face < 3; ++face)
				{
					most = std::max(most, grows(from(i), female, styleOf(name, face)));
				}
				return most;
			});
			const V3 skin = mean(p, cheek);
			const double sat = (skin.x - skin.z) / skin.x;
			const auto isHair = [&](const V3& c) {
				return std::max(smooth(0.60, 0.34, lum(c) / lum(skin)), smooth(0.62, 0.40, (c.x - c.z) / std::max(c.x, 1e-4) / sat));
			};
			const double own = std::max(0.01, lum(mean(p, hair, [&](const V3& c) { return isHair(c) > 0.7; })));
			// Hair of the photograph's own below that line (a fringe, a lock by the ear) becomes skin again.
			const std::vector<float> brow = spread(b.mesh, p, headed, [&](size_t i) {
				const V3 r = from(i);
				const double round = std::atan2(std::abs(r.x), r.z + 0.074) * 180 / PI;
				return std::max(smooth(0.030, 0.038, r.y), smooth(46, 54, round) * smooth(-0.02, 0.0, r.y) * smooth(-0.045, -0.035, r.z));
			});
			std::vector<float> stray(hair.size(), 0);
			for (size_t i = 0; i < hair.size(); ++i)
			{
				const V3 c{line(p.px[i * 4]), line(p.px[i * 4 + 1]), line(p.px[i * 4 + 2])};
				stray[i] = brow[i] > 0 ? brow[i] * static_cast<float>(smooth(0.05, 0.45, isHair(c))) * (1 - std::max(0.0f, line_[i])) : 0.0f;
			}
			for (int pass = 0; pass < 2; ++pass)
			{
				// (Spread a little: a lock's edge is half skin.)
				constexpr int R = 5;
				std::vector<float> wide(stray.size(), 0);
				for (int y = 0; y < p.h; ++y)
				{
					for (int x = 0; x < p.w; ++x)
					{
						float sum = 0;
						for (int q = -R; q <= R; ++q)
						{
							const int xx = pass ? x : std::clamp(x + q, 0, p.w - 1), yy = pass ? std::clamp(y + q, 0, p.h - 1) : y;
							sum += stray[static_cast<size_t>(yy) * static_cast<size_t>(p.w) + static_cast<size_t>(xx)];
						}
						wide[static_cast<size_t>(y) * static_cast<size_t>(p.w) + static_cast<size_t>(x)] = sum / (2 * R + 1);
					}
				}
				stray = wide;
			}
			// (Of the tone of the skin round about it: the forehead is not the cheeks' colour.)
			std::vector<float> near[4];
			for (auto& c : near)
			{
				c.assign(hair.size(), 0);
			}
			for (size_t i = 0; i < hair.size(); ++i)
			{
				if (hair[i] >= 0)
				{
					const V3 c{line(p.px[i * 4]), line(p.px[i * 4 + 1]), line(p.px[i * 4 + 2])};
					const float w = static_cast<float>(std::pow(std::max(0.0, 1 - isHair(c)) * std::max(0.0, 1 - 4.0 * static_cast<double>(stray[i])), 2)) * (lum(c) > 0.35 * lum(skin) ? 1.0f : 0.0f);
					near[0][i] = static_cast<float>(c.x) * w;
					near[1][i] = static_cast<float>(c.y) * w;
					near[2][i] = static_cast<float>(c.z) * w;
					near[3][i] = w;
				}
			}
			for (auto& c : near)
			{
				for (int pass = 0; pass < 6; ++pass)
				{
					const int R = 22, across = pass % 2 ? p.h : p.w, lines = pass % 2 ? p.w : p.h;
					std::vector<float> soft(c.size());
					for (int l = 0; l < lines; ++l)
					{
						const auto at = [&](int x) { x = std::clamp(x, 0, across - 1); return pass % 2 ? static_cast<size_t>(x) * static_cast<size_t>(p.w) + static_cast<size_t>(l) : static_cast<size_t>(l) * static_cast<size_t>(p.w) + static_cast<size_t>(x); };
						double sum = 0;
						for (int x = -R; x <= R; ++x)
						{
							sum += static_cast<double>(c[at(x)]);
						}
						for (int x = 0; x < across; ++x)
						{
							soft[at(x)] = static_cast<float>(sum / (2 * R + 1));
							sum += static_cast<double>(c[at(x + R + 1)]) - static_cast<double>(c[at(x - R)]);
						}
					}
					c = soft;
				}
			}
			Dice pores(17);
			for (size_t i = 0; i < hair.size(); ++i)
			{
				V3 c{line(p.px[i * 4]), line(p.px[i * 4 + 1]), line(p.px[i * 4 + 2])};
				const double fresh = smooth(0.03, 0.22, static_cast<double>(stray[i])) * std::max(0.0, static_cast<double>(brow[i])) * (1 - std::max(0.0, static_cast<double>(line_[i])));
				const double w = static_cast<double>(near[3][i]);
				const V3 about = w > 1e-3 ? V3{static_cast<double>(near[0][i]) / w, static_cast<double>(near[1][i]) / w, static_cast<double>(near[2][i]) / w} : skin;
				c = mix(c, about * (0.96 + 0.07 * pores.next()), fresh);
				const double h = std::max({0.0, static_cast<double>(hair[i]) * isHair(c), static_cast<double>(line_[i]) * 0.94});
				const V3 flesh{c.x * SKIN.x / skin.x, c.y * SKIN.y / skin.y, c.z * SKIN.z / skin.z};
				// (Half skin and half hair at the photograph's own line is no white hair.)
				const V3 grey = V3{1, 1, 1} * clamp(lum(c) / own * GREY, 0.10, mix(0.42, 0.26, std::max(0.0, static_cast<double>(line_[i]))));
				const V3 o = mix(flesh, grey, h);
				p.px[i * 4] = seen(o.x);
				p.px[i * 4 + 1] = seen(o.y);
				p.px[i * 4 + 2] = seen(o.z);
				p.px[i * 4 + 3] = static_cast<uint8_t>(std::lround(h * 255));
			}
			writePng(folder + "/head_" + tag + ".png", p);
		}
		{
			Picture p = b.skin;
			const auto bodied = [&](size_t t) { return b.mesh.slot[t] == BODY; };
			const std::string who = name;
			const bool bareArms = who == "male_adult_01" || who == "male_adult_08" || who == "female_adult_01", bareLegs = who == "male_adult_01" || who == "female_adult_02";
			const auto part = [&](size_t i, const char* bone) {
				double sum = 0;
				for (size_t q = 0; q < 4; ++q)
				{
					sum += s.under(b.mesh.hold[i].bone[q], std::string(bone) + "_l") || s.under(b.mesh.hold[i].bone[q], std::string(bone) + "_r") ? b.mesh.hold[i].share[q] : 0;
				}
				return sum;
			};
			const std::vector<float> hands = spread(b.mesh, p, bodied, [&](size_t i) { return part(i, "hand"); });
			const std::vector<float> bare = spread(b.mesh, p, bodied, [&](size_t i) {
				return std::max({part(i, "hand"), bareArms ? part(i, "arm") : 0.0, bareLegs ? part(i, "thigh") : 0.0, smooth(1.44, 1.48, b.mesh.p[i].y) * (std::abs(b.mesh.p[i].x) < 0.07 ? 1 : 0)});
			});
			const std::vector<double> high = heights(b.mesh);
			const std::vector<float> level = spread(b.mesh, p, bodied, [&](size_t i) { return clamp(high[i] / 2, 0, 1); });
			const V3 skin = mean(p, hands);
			std::vector<float> flesh(bare.size());
			for (size_t i = 0; i < bare.size(); ++i)
			{
				const V3 c{line(p.px[i * 4]), line(p.px[i * 4 + 1]), line(p.px[i * 4 + 2])};
				const double off = std::abs(std::log((c.x + 0.002) / (c.y + 0.002)) - std::log(skin.x / skin.y)) + std::abs(std::log((c.y + 0.002) / (c.z + 0.002)) - std::log(skin.y / skin.z));
				const double bright = lum(c) / lum(skin);
				flesh[i] = static_cast<float>(std::max(0.0f, bare[i]) * smooth(0.75, 0.45, off) * smooth(0.10, 0.25, bright));
			}
			// What is worn above, below and on the feet: each to its own mean, so that any colour can be given it.
			V3 tone[3];
			for (int q = 0; q < 3; ++q)
			{
				std::vector<float> mine(level.size(), 0);
				for (size_t i = 0; i < level.size(); ++i)
				{
					const double h = static_cast<double>(level[i]) * 2;
					mine[i] = level[i] >= 0 && flesh[i] < 0.2f && (q == 0 ? h > 0.90 : q == 1 ? h <= 0.90 && h > 0.13 : h <= 0.13) ? 1.0f : 0.0f;
				}
				tone[q] = mean(p, mine);
			}
			for (size_t i = 0; i < bare.size(); ++i)
			{
				const V3 c{line(p.px[i * 4]), line(p.px[i * 4 + 1]), line(p.px[i * 4 + 2])};
				const double h = static_cast<double>(level[i]) * 2;
				const V3 t = tone[h > 0.90 ? 0 : h > 0.13 ? 1 : 2] + V3{0.004, 0.004, 0.004};
				const V3 f{c.x * SKIN.x / skin.x, c.y * SKIN.y / skin.y, c.z * SKIN.z / skin.z}, w{c.x / t.x * GREY, c.y / t.y * GREY, c.z / t.z * GREY};
				const V3 o = level[i] < 0 ? V3{GREY, GREY, GREY} : mix(w, f, static_cast<double>(flesh[i]));
				p.px[i * 4] = seen(o.x);
				p.px[i * 4 + 1] = seen(o.y);
				p.px[i * 4 + 2] = seen(o.z);
				p.px[i * 4 + 3] = static_cast<uint8_t>(std::lround(clamp(static_cast<double>(flesh[i]), 0, 1) * 255));
			}
			writePng(folder + "/body_" + tag + ".png", p);
			std::printf("%s skin %.2f %.2f %.2f above %.3f %.3f %.3f below %.3f %.3f %.3f shoes %.3f %.3f %.3f\n", name, skin.x, skin.y, skin.z, tone[0].x, tone[0].y, tone[0].z, tone[1].x, tone[1].y, tone[1].z, tone[2].x, tone[2].y, tone[2].z);
		}
		{
			// Hair, lashes: its light alone, and its holes.
			Picture p = b.hair;
			double sum = 0, n = 0;
			for (size_t i = 0; i < p.px.size(); i += 4)
			{
				if (p.px[i + 3] > 128)
				{
					sum += lum({line(p.px[i]), line(p.px[i + 1]), line(p.px[i + 2])});
					++n;
				}
			}
			const double own = std::max(0.01, sum / std::max(n, 1.0));
			for (size_t i = 0; i < p.px.size(); i += 4)
			{
				const uint8_t g = seen(lum({line(p.px[i]), line(p.px[i + 1]), line(p.px[i + 2])}) / own * GREY);
				p.px[i] = p.px[i + 1] = p.px[i + 2] = g;
			}
			writePng(folder + "/hair_" + tag + ".png", p);
		}
		for (const char* side : {"head", "body"})
		{
			Picture p;
			readPicture(m.folder + "/" + name + "/" + side + "_normal.png", p);
			writePng(folder + "/" + side + "_" + tag + "_normal.png", p);
		}
	});

	// The weaves and the creases, and the hairs of a beard.
	const auto noise = [](int n, uint64_t seed) {
		// (Going round at `n` both ways.)
		auto grid = std::make_shared<std::vector<double>>();
		Dice d(seed);
		for (int i = 0; i < n * n; ++i)
		{
			grid->push_back(d.next());
		}
		return [grid, n](double x, double y) {
			const double fx = std::floor(x), fy = std::floor(y);
			const auto at = [&](double a, double b) { const int i = ((static_cast<int>(a) % n) + n) % n, j = ((static_cast<int>(b) % n) + n) % n; return (*grid)[static_cast<size_t>(j * n + i)]; };
			const double s = smooth(0, 1, x - fx), t = smooth(0, 1, y - fy);
			return mix(mix(at(fx, fy), at(fx + 1, fy), s), mix(at(fx, fy + 1), at(fx + 1, fy + 1), s), t);
		};
	};
	const auto relief = [&](const std::string& name, int n, double deep, const std::function<double(double, double)>& high) {
		Picture p(n, n);
		for (int y = 0; y < n; ++y)
		{
			for (int x = 0; x < n; ++x)
			{
				const double u = static_cast<double>(x) / n, v = static_cast<double>(y) / n, h = 1.0 / n;
				const V3 q = unit(V3{(high(u - h, v) - high(u + h, v)) * deep, (high(u, v + h) - high(u, v - h)) * deep, 1});
				uint8_t* o = p.at(x, y);
				o[0] = static_cast<uint8_t>(std::lround((q.x * 0.5 + 0.5) * 255));
				o[1] = static_cast<uint8_t>(std::lround((q.y * 0.5 + 0.5) * 255));
				o[2] = static_cast<uint8_t>(std::lround((q.z * 0.5 + 0.5) * 255));
			}
		}
		writePng(folder + "/" + name + ".png", p);
	};
	{
		const auto a = noise(6, 1), b = noise(13, 2), c = noise(27, 3), w = noise(5, 4);
		// Creases: ridges where a slow noise turns over, softer and finer ones among them.
		relief("creases", 512, 9.0, [=](double u, double v) {
			const double wx = u + 0.05 * w(u * 5, v * 5), wy = v + 0.05 * w(v * 5 + 2.5, u * 5);
			const double r1 = 1 - std::abs(2 * a(wx * 6, wy * 6) - 1), r2 = 1 - std::abs(2 * b(wx * 13, wy * 13) - 1), r3 = c(wx * 27, wy * 27);
			return r1 * r1 * 0.9 + r2 * r2 * 0.30 + r3 * 0.05;
		});
	}
	{
		const auto slub = noise(64, 5);
		relief("weave", 256, 3.0, [=](double u, double v) {
			// Thirty-two threads each way, over and under.
			const double x = u * 32, y = v * 32;
			const int i = static_cast<int>(std::floor(x)), j = static_cast<int>(std::floor(y));
			const double fx = x - i, fy = y - j, over = (i + j) % 2 ? 1 : 0;
			const double warp = std::sin(fx * PI) * (0.6 + 0.4 * over), weft = std::sin(fy * PI) * (0.6 + 0.4 * (1 - over));
			return std::max(warp, weft) * 0.5 + 0.25 * slub(u * 64, v * 8);
		});
	}
	{
		// The red (or black) of a shemagh: rows of hooked squares, woven.
		Picture p(256, 256);
		const auto thread = noise(64, 6);
		for (int y = 0; y < 256; ++y)
		{
			for (int x = 0; x < 256; ++x)
			{
				const double u = x / 64.0, v = y / 64.0;
				const double fx = u - std::floor(u), fy = v - std::floor(v);
				const int i = static_cast<int>(u), j = static_cast<int>(v);
				double ink = std::abs(fx - 0.5) < 0.30 && std::abs(fy - 0.5) < 0.30 ? 1 : 0;
				// (The hooks that tie each square to the next, and the light in its middle.)
				ink = std::max(ink, std::abs(fx - fy) < 0.13 && (i + j) % 2 == 0 ? 1.0 : 0.0);
				ink = std::max(ink, std::abs(fx + fy - 1) < 0.13 && (i + j) % 2 == 1 ? 1.0 : 0.0);
				ink = std::abs(fx - 0.5) < 0.09 && std::abs(fy - 0.5) < 0.09 ? 0 : ink;
				const uint8_t g = static_cast<uint8_t>(clamp(ink * (0.80 + 0.35 * thread(x / 4.0, y / 4.0)), 0, 1) * 255);
				uint8_t* o = p.at(x, y);
				o[0] = o[1] = o[2] = g;
			}
		}
		writePng(folder + "/check.png", p);
	}
	writePng(folder + "/strands.png", tufts());
	{
		// Hairs, short and lying down.
		Picture p(256, 256);
		std::vector<double> sum(256 * 256, 0);
		Dice d(9);
		for (int k = 0; k < 5200; ++k)
		{
			double x = d.in(0, 256), y = d.in(0, 256);
			const double lean = d.in(-0.35, 0.35), bright = d.in(0.4, 1), l = d.in(10, 26);
			for (double t = 0; t < l; t += 0.5)
			{
				const int i = ((static_cast<int>(x + lean * t) % 256) + 256) % 256, j = static_cast<int>(y + t) % 256;
				double& o = sum[static_cast<size_t>(j) * 256 + static_cast<size_t>(i)];
				o = std::max(o, bright * std::sin(PI * t / l));
			}
		}
		for (size_t i = 0; i < sum.size(); ++i)
		{
			p.px[i * 4] = p.px[i * 4 + 1] = p.px[i * 4 + 2] = static_cast<uint8_t>(clamp(sum[i], 0, 1) * 255);
		}
		writePng(folder + "/hairs.png", p);
	}
}
