#include "things.h"

namespace
{
	using Colour = std::array<double, 4>;      // red, green, blue (as seen), roughness

	struct Maker
	{
		Mesh m;
		Hold hold;

		// A round thing turned on an axis: its outline (radius, height along the axis) from one end to the other.
		void turnedOn(const V3& foot, const V3& axis, const std::vector<std::pair<double, double>>& line, const Colour& c, int n = 14, double flat = 1)
		{
			const V3 up = unit(axis), side = unit(std::abs(up.y) < 0.9 ? cross(up, {0, 1, 0}) : cross(up, {0, 0, 1})), other = cross(up, side);
			std::vector<std::vector<int>> at;
			for (const auto& [r, h] : line)
			{
				std::vector<int> row;
				for (int i = 0; i <= n; ++i)
				{
					const double a = 2 * PI * i / n;
					const V3 way = side * std::cos(a) + other * (std::sin(a) * flat);
					row.push_back(m.add(foot + up * h + way * r, way, a * r, h, hold, c));
				}
				at.push_back(row);
			}
			for (size_t j = 0; j + 1 < at.size(); ++j)
			{
				for (size_t i = 0; i < static_cast<size_t>(n); ++i)
				{
					m.face(at[j][i], at[j + 1][i + 1], at[j + 1][i], THING);
					m.face(at[j][i], at[j][i + 1], at[j + 1][i + 1], THING);
				}
			}
		}

		void box(const V3& middle, const V3& x, const V3& y, const V3& z, const Colour& c)
		{
			const V3 axes[3] = {x, y, z};
			for (int k = 0; k < 3; ++k)
			{
				for (const double sign : {-1.0, 1.0})
				{
					const V3 n = axes[k] * sign, a = axes[(k + 1) % 3], b = axes[(k + 2) % 3] * sign;
					const int i0 = m.add(middle + n - a - b, unit(n), 0, 0, hold, c), i1 = m.add(middle + n + a - b, unit(n), 1, 0, hold, c);
					const int i2 = m.add(middle + n + a + b, unit(n), 1, 1, hold, c), i3 = m.add(middle + n - a + b, unit(n), 0, 1, hold, c);
					m.face(i0, i1, i2, THING);
					m.face(i0, i2, i3, THING);
				}
			}
		}
	};
}

std::vector<Carried> things(const Skeleton& s, const std::vector<Clip>& acts)
{
	std::vector<Carried> all;
	const auto poseOf = [&](const std::string& act, double at) -> const Pose& {
		for (const Clip& c : acts)
		{
			if (c.name == act)
			{
				return c.frames[static_cast<size_t>(at * static_cast<double>(c.frames.size() - 1))];
			}
		}
		std::abort();
	};
	const auto joint = [&](const Pose& p, const std::string& bone) {
		const size_t b = static_cast<size_t>(s.find(bone));
		return p[b] * s.bones[b].rest.o;
	};
	const auto by = [&](const std::string& bone) {
		Hold h;
		h.bone[0] = s.find(bone);
		return h;
	};
	const auto done = [&](Maker& k, const std::string& name, const std::string& act, const Pose& p, bool smoothed) {
		if (smoothed)
		{
			k.m.normals();
		}
		undo(k.m, p);
		all.push_back({name, act, k.m});
	};
	{
		// A shopping bag, full, its handles gathered in the fist.
		const Pose& p = poseOf("walk_bag", 0.3);
		Maker k;
		k.hold = by("hand_r");
		const V3 grip = joint(p, "middle_1_r") + V3{0, -0.022, 0};
		const Colour paper = {0.80, 0.82, 0.84, 0.55};
		std::vector<std::vector<int>> at;
		Dice d(5);
		for (int j = 0; j <= 10; ++j)
		{
			std::vector<int> row;
			const double t = j / 10.0, y = -0.05 - t * 0.33;
			for (int i = 0; i <= 18; ++i)
			{
				const double a = 2 * PI * i / 18, r = mix(0.03, 1, smooth(0, 0.45, t)) * mix(1, 0.86, smooth(0.8, 1, t));
				const double crease = 1 + 0.07 * std::sin(a * 5 + j * 1.3) + 0.05 * std::sin(a * 3 - j * 0.8);
				const double x = std::pow(std::abs(std::sin(a)), 0.7) * (std::sin(a) < 0 ? -1 : 1) * 0.075 * r * crease, z = std::pow(std::abs(std::cos(a)), 0.7) * (std::cos(a) < 0 ? -1 : 1) * 0.135 * r * crease;
				row.push_back(k.m.add(grip + V3{x, y + (j == 10 ? 0.012 * std::sin(a * 2) : 0), z}, {0, 0, 1}, a, t, k.hold, paper));
			}
			at.push_back(row);
		}
		const int foot = k.m.add(grip + V3{0, -0.385, 0}, {0, -1, 0}, 0, 0, k.hold, paper);
		for (size_t i = 0; i + 1 < at[0].size(); ++i)
		{
			for (size_t j = 0; j + 1 < at.size(); ++j)
			{
				k.m.face(at[j][i], at[j + 1][i], at[j + 1][i + 1], THING);
				k.m.face(at[j][i], at[j + 1][i + 1], at[j][i + 1], THING);
			}
			k.m.face(at[10][i], foot, at[10][i + 1], THING);
		}
		for (const double z : {-0.03, 0.03})
		{
			k.box(grip + V3{0, -0.03, z * 0.5}, {0.004, 0, 0}, {0, 0.035, 0}, {0, 0, 0.008}, paper);
		}
		done(k, "bag", "walk_bag", p, true);
	}
	if (s.female)
	{
		return all;
	}
	{
		// The baker's boy's tray: a lattice of palm slats and the flat loaves on it.
		const Pose& p = poseOf("walk_tray", 0.25);
		Maker k;
		k.hold = by("head");
		const V3 crown = joint(p, "head") + V3{0, 0.245, 0.0};
		const Colour wood = {0.52, 0.38, 0.22, 0.8};
		for (int i = -5; i <= 5; ++i)
		{
			k.box(crown + V3{i * 0.058, 0.012, 0}, {0.017, 0, 0}, {0, 0.005, 0}, {0, 0, 0.52}, wood);
		}
		for (const double z : {-0.5, -0.17, 0.17, 0.5})
		{
			k.box(crown + V3{0, 0.0, z}, {0.32, 0, 0}, {0, 0.007, 0}, {0, 0, 0.018}, wood);
		}
		for (const double x : {-0.315, 0.315})
		{
			k.box(crown + V3{x, 0.03, 0}, {0.008, 0, 0}, {0, 0.022, 0}, {0, 0, 0.52}, wood);
		}
		Dice d(11);
		for (int layer = 0; layer < 3; ++layer)
		{
			for (int i = 0; i < 3; ++i)
			{
				for (int j = 0; j < 6; ++j)
				{
					if (layer == 2 && d.next() < 0.45)
					{
						continue;
					}
					const double r = d.in(0.078, 0.090), shade = d.in(0.85, 1.08);
					const V3 at = crown + V3{(i - 1) * 0.185 + d.in(-0.02, 0.02) + layer * 0.02, 0.018 + layer * 0.030, (j - 2.5) * 0.165 + d.in(-0.02, 0.02)};
					k.turnedOn(at, {d.in(-0.12, 0.12), 1, d.in(-0.12, 0.12)}, {{0.001, 0}, {r * 0.85, 0.0}, {r, 0.010}, {r * 0.8, 0.024}, {r * 0.35, 0.031}, {0.001, 0.032}},
						{0.78 * shade, 0.58 * shade, 0.34 * shade, 0.9}, 11);
				}
			}
		}
		done(k, "bread", "walk_tray", p, false);
	}
	{
		// A steel tray with glasses of tea.
		const Pose& p = poseOf("walk_tea", 0.25);
		Maker k;
		k.hold = by("hand_r");
		const V3 palm = joint(p, "middle_1_r") + V3{0.0, 0.028, 0.01};
		k.turnedOn(palm, {0, 1, 0}, {{0.001, 0}, {0.150, 0}, {0.165, 0.016}, {0.168, 0.016}, {0.152, -0.003}, {0.001, -0.003}}, {0.72, 0.73, 0.74, 0.28}, 26);
		for (int i = 0; i < 5; ++i)
		{
			const double a = i * 2 * PI / 5;
			const V3 at = palm + V3{std::sin(a) * 0.092, 0.002, std::cos(a) * 0.092};
			k.turnedOn(at, {0, 1, 0}, {{0.001, 0}, {0.022, 0}, {0.020, 0.030}, {0.026, 0.060}}, {0.42, 0.13, 0.03, 0.12}, 10);
			k.turnedOn(at, {0, 1, 0}, {{0.026, 0.060}, {0.028, 0.082}, {0.027, 0.082}, {0.025, 0.060}, {0.001, 0.060}}, {0.62, 0.42, 0.30, 0.10}, 10);
		}
		done(k, "tea", "walk_tea", p, false);
	}
	{
		// One glass, in the hand of a man sitting.
		const Pose& p = poseOf("sit_tea", 0.02);
		Maker k;
		k.hold = by("hand_r");
		const V3 a = joint(p, "index_2_r"), b = joint(p, "thumb_3_r");
		const V3 at = mix(a, b, 0.5) + V3{0, -0.035, 0};
		k.turnedOn(at, {0, 1, 0}, {{0.001, 0}, {0.024, 0}, {0.021, 0.035}, {0.027, 0.066}}, {0.42, 0.13, 0.03, 0.12}, 12);
		k.turnedOn(at, {0, 1, 0}, {{0.027, 0.066}, {0.029, 0.090}, {0.028, 0.090}, {0.026, 0.066}, {0.001, 0.066}}, {0.62, 0.42, 0.30, 0.10}, 12);
		done(k, "glass", "sit_tea", p, false);
	}
	{
		// A broom of palm fibre on a stick, from the upper hand through the lower to the ground.
		const Pose& p = poseOf("sweep", 0.0);
		Maker k;
		k.hold = by("hand_r");
		const V3 up = mix(joint(p, "middle_1_l"), joint(p, "hand_l"), 0.2), low = mix(joint(p, "middle_1_r"), joint(p, "hand_r"), 0.2);
		const V3 down = unit(low - up);
		const double all0 = (up.y - 0.02) / -down.y;
		k.turnedOn(up - down * 0.12, down, {{0.001, 0}, {0.013, 0}, {0.013, all0 - 0.12}}, {0.55, 0.40, 0.24, 0.7}, 8);
		k.turnedOn(up + down * (all0 - 0.30), down, {{0.020, 0}, {0.050, 0.05}, {0.095, 0.24}, {0.115, 0.31}, {0.02, 0.30}}, {0.62, 0.50, 0.26, 0.95}, 12, 0.35);
		done(k, "broom", "sweep", p, false);
	}
	return all;
}
