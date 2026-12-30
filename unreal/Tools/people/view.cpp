#include "view.h"

namespace
{
	struct Tri
	{
		V3 p[3], n[3];
		double u[3], v[3];
		std::array<double, 4> c[3];
		int slot;
		const Shown* of;
	};
}

Picture look(const std::vector<Shown>& all, const V3& eye, const V3& to, double fov, int W, int H)
{
	const int S = 2, w = W * S, h = H * S;
	const V3 f = unit(to - eye), r = unit(cross(f, {0, 1, 0})), up = cross(r, f);
	const double k = h / 2.0 / std::tan(fov * PI / 360);
	const V3 sun = unit(V3{0.55, 0.75, 0.6});
	std::vector<Tri> tris;
	for (const Shown& s : all)
	{
		const Q q = turn({0, 1, 0}, s.yaw);
		for (size_t t = 0; t < s.mesh->tri.size(); ++t)
		{
			Tri o;
			o.slot = s.mesh->slot[t];
			o.of = &s;
			for (size_t i = 0; i < 3; ++i)
			{
				const size_t j = static_cast<size_t>(s.mesh->tri[t][i]);
				o.p[i] = q * s.p[j] + s.at;
				o.n[i] = q * s.n[j];
				o.u[i] = s.mesh->u[j];
				o.v[i] = s.mesh->v[j];
				o.c[i] = s.mesh->c[j];
			}
			tris.push_back(o);
		}
	}
	// What the sun sees: 4 mm a cell, over everyone.
	const V3 sr = unit(cross(sun, {0, 1, 0})), su = cross(sr, sun);
	double lo[2] = {1e9, 1e9}, hi[2] = {-1e9, -1e9};
	for (const Tri& t : tris)
	{
		for (const V3& p : t.p)
		{
			lo[0] = std::min(lo[0], dot(p, sr)); hi[0] = std::max(hi[0], dot(p, sr));
			lo[1] = std::min(lo[1], dot(p, su)); hi[1] = std::max(hi[1], dot(p, su));
		}
	}
	const double cell = std::max(0.004, std::max(hi[0] - lo[0], hi[1] - lo[1]) / 3000);
	const int sw = static_cast<int>((hi[0] - lo[0]) / cell) + 3, sh = static_cast<int>((hi[1] - lo[1]) / cell) + 3;
	std::vector<float> lit(static_cast<size_t>(sw) * static_cast<size_t>(sh), -1e9f);
	const auto raster = [](const double (&x)[3], const double (&y)[3], int ww, int hh, const std::function<void(int, int, double, double, double)>& dotAt) {
		const double area = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0]);
		if (std::abs(area) < 1e-12)
		{
			return;
		}
		const int x0 = std::max(0, static_cast<int>(std::floor(std::min({x[0], x[1], x[2]})))), x1 = std::min(ww - 1, static_cast<int>(std::ceil(std::max({x[0], x[1], x[2]}))));
		const int y0 = std::max(0, static_cast<int>(std::floor(std::min({y[0], y[1], y[2]})))), y1 = std::min(hh - 1, static_cast<int>(std::ceil(std::max({y[0], y[1], y[2]}))));
		for (int yy = y0; yy <= y1; ++yy)
		{
			for (int xx = x0; xx <= x1; ++xx)
			{
				const double px = xx + 0.5, py = yy + 0.5;
				const double b = ((px - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (py - y[0])) / area;
				const double c = ((x[1] - x[0]) * (py - y[0]) - (px - x[0]) * (y[1] - y[0])) / area;
				const double a = 1 - b - c;
				if (a >= -1e-6 && b >= -1e-6 && c >= -1e-6)
				{
					dotAt(xx, yy, a, b, c);
				}
			}
		}
	};
	for (const Tri& t : tris)
	{
		double x[3], y[3], d[3];
		for (size_t i = 0; i < 3; ++i)
		{
			x[i] = (dot(t.p[i], sr) - lo[0]) / cell + 1;
			y[i] = (dot(t.p[i], su) - lo[1]) / cell + 1;
			d[i] = dot(t.p[i], sun);
		}
		raster(x, y, sw, sh, [&](int xx, int yy, double a, double b, double c) {
			float& z = lit[static_cast<size_t>(yy) * static_cast<size_t>(sw) + static_cast<size_t>(xx)];
			z = std::max(z, static_cast<float>(a * d[0] + b * d[1] + c * d[2]));
		});
	}
	const auto light = [&](const V3& p) {
		const double x = (dot(p, sr) - lo[0]) / cell + 1, y = (dot(p, su) - lo[1]) / cell + 1, d = dot(p, sun);
		double got = 0;
		for (int i = -1; i <= 1; ++i)
		{
			for (int j = -1; j <= 1; ++j)
			{
				const int xx = static_cast<int>(x) + i * 2, yy = static_cast<int>(y) + j * 2;
				got += xx < 0 || yy < 0 || xx >= sw || yy >= sh || d > static_cast<double>(lit[static_cast<size_t>(yy) * static_cast<size_t>(sw) + static_cast<size_t>(xx)]) - 0.012 ? 1.0 / 9 : 0;
			}
		}
		return got;
	};
	std::vector<double> depth(static_cast<size_t>(w) * static_cast<size_t>(h), 1e9);
	std::vector<V3> colour(depth.size());
	for (int y = 0; y < h; ++y)
	{
		for (int x = 0; x < w; ++x)
		{
			const V3 d = f + r * ((x + 0.5 - w / 2.0) / k) - up * ((y + 0.5 - h / 2.0) / k);
			V3 c = mix(V3{0.62, 0.66, 0.70}, V3{0.36, 0.48, 0.64}, clamp(d.y * 3, 0, 1));
			if (d.y < -1e-3)
			{
				const V3 g = eye + d * (-eye.y / d.y);
				c = mix(V3{0.40, 0.36, 0.30}, c, clamp(-eye.y / d.y / 60, 0, 1)) * (0.45 + 0.55 * light(g + V3{0, 0.002, 0}));
				depth[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)] = -eye.y / d.y;
			}
			colour[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)] = c;
		}
	}
	const int bands = 24;
	share(bands, [&](int band) {
		const int top = h * band / bands, end = h * (band + 1) / bands;
		for (const Tri& t : tris)
		{
			double x[3], y[3], z[3];
			bool behind = false;
			for (size_t i = 0; i < 3; ++i)
			{
				const V3 d = t.p[i] - eye;
				z[i] = dot(d, f);
				behind = behind || z[i] < 0.02;
				x[i] = w / 2.0 + dot(d, r) / z[i] * k;
				y[i] = h / 2.0 - dot(d, up) / z[i] * k;
			}
			if (behind || std::max({y[0], y[1], y[2]}) < top || std::min({y[0], y[1], y[2]}) > end)
			{
				continue;
			}
			raster(x, y, w, h, [&](int xx, int yy, double a, double b, double c) {
				if (yy < top || yy >= end)
				{
					return;
				}
				const double q = 1 / (a / z[0] + b / z[1] + c / z[2]);
				const size_t at = static_cast<size_t>(yy) * static_cast<size_t>(w) + static_cast<size_t>(xx);
				if (q >= depth[at])
				{
					return;
				}
				a *= q / z[0];
				b *= q / z[1];
				c *= q / z[2];
				const double uu = a * t.u[0] + b * t.u[1] + c * t.u[2], vv = a * t.v[0] + b * t.v[1] + c * t.v[2];
				V3 base{0.7, 0.7, 0.7};
				const Picture* pic = t.slot == HEAD ? t.of->head : t.slot == BODY ? t.of->body : t.slot == HAIR ? t.of->hair : nullptr;
				if (pic)
				{
					const auto s = pic->see(uu, vv);
					if (t.slot == HAIR && s[3] < 110)
					{
						return;
					}
					base = {std::pow(s[0] / 255, 2.2), std::pow(s[1] / 255, 2.2), std::pow(s[2] / 255, 2.2)};
					if (t.slot == HEAD)
					{
						const double g = a * t.c[0][1] + b * t.c[1][1] + c * t.c[2][1], much = s[3] / 255, r = a * t.c[0][0] + b * t.c[1][0] + c * t.c[2][0];
						const V3 flesh = mix(base, V3{0.46, 0.27, 0.18}, much);
						base = mix(flesh, t.of->hairs * (base.y / 0.30), much * g);
						base = mix(base, t.of->hairs, 0.7 * smooth(0.1, 0.6, r * t.of->beard));
					}
					else if (t.slot == HAIR)
					{
						base = {t.of->hairs.x * base.x / 0.3, t.of->hairs.y * base.y / 0.3, t.of->hairs.z * base.z / 0.3};
					}
				}
				else if (t.slot == STRAND && t.of->tufts)
				{
					const auto s = t.of->tufts->see(uu, std::min(vv, 0.998));
					if (s[3] < 90 || t.c[0][0] > t.of->beard)
					{
						return;
					}
					const V3 way = unit(t.n[0] * a + t.n[1] * b + t.n[2] * c), at3 = t.p[0] * a + t.p[1] * b + t.p[2] * c, half = unit(sun + unit(eye - at3));
					const double sheen = std::pow(std::sqrt(std::max(0.0, 1 - dot(way, half) * dot(way, half))), 60), lie = std::sqrt(std::max(0.0, 1 - dot(way, sun) * dot(way, sun)));
					const double tint = 0.55 + 0.9 * (0.5 * s[0] / 255 + 0.5 * t.c[0][1]), root = 0.70 + 0.30 * (a * t.c[0][2] + b * t.c[1][2] + c * t.c[2][2]);
					const double in = light(at3 + unit(at3 - V3{at3.x * 0.3, at3.y - 0.05, at3.z * 0.3}) * 0.01);
					depth[at] = q;
					const V3 e3 = V3{0.30, 0.34, 0.42} + V3{1.55, 1.42, 1.22} * (0.75 * lie * in);
					const V3 h3 = t.of->hairs * (tint * root);
					colour[at] = V3{h3.x * e3.x, h3.y * e3.y, h3.z * e3.z} + V3{1, 0.92, 0.8} * (0.05 * sheen * in * root);
					return;
				}
				else if (t.slot == CLOTH)
				{
					const double which = a * t.c[0][0] + b * t.c[1][0] + c * t.c[2][0];
					base = t.of->colours[static_cast<size_t>(clamp(which * 4, 0, 3))] * (a * t.c[0][1] + b * t.c[1][1] + c * t.c[2][1]);
				}
				depth[at] = q;
				V3 n = unit(t.n[0] * a + t.n[1] * b + t.n[2] * c);
				const V3 p = t.p[0] * a + t.p[1] * b + t.p[2] * c;
				if (dot(n, p - eye) > 0.0)
				{
					n = -n;
				}
				const double s = std::max(0.0, dot(n, sun)) * light(p + n * 0.006);
				const V3 sky = mix(V3{0.20, 0.17, 0.14}, V3{0.34, 0.40, 0.50}, n.y * 0.5 + 0.5);
				const V3 e = sky + V3{1.55, 1.42, 1.22} * s;
				colour[at] = {base.x * e.x, base.y * e.y, base.z * e.z};
			});
		}
	});
	Picture out(W, H);
	for (int y = 0; y < H; ++y)
	{
		for (int x = 0; x < W; ++x)
		{
			V3 c;
			for (int i = 0; i < S * S; ++i)
			{
				c += colour[static_cast<size_t>(y * S + i / S) * static_cast<size_t>(w) + static_cast<size_t>(x * S + i % S)] * (1.0 / (S * S));
			}
			uint8_t* d = out.at(x, y);
			const auto tone = [](double q) { q = q * 0.9; return static_cast<uint8_t>(clamp(std::pow(q * (1 + q / 4) / (1 + q), 1 / 2.2) * 255, 0, 255)); };
			d[0] = tone(c.x);
			d[1] = tone(c.y);
			d[2] = tone(c.z);
		}
	}
	return out;
}
