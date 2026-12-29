#include "mesh.h"

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <unistd.h>
#include <unordered_map>
#include <zlib.h>

Hold held(std::vector<std::pair<int, double>> all)
{
	// (A bone named twice counts once.)
	std::sort(all.begin(), all.end());
	std::vector<std::pair<int, double>> one;
	for (const auto& a : all)
	{
		if (!one.empty() && one.back().first == a.first)
		{
			one.back().second += a.second;
		}
		else
		{
			one.push_back(a);
		}
	}
	std::sort(one.begin(), one.end(), [](const auto& a, const auto& b) { return a.second > b.second; });
	Hold h;
	double sum = 0;
	for (size_t i = 0; i < 4; ++i)
	{
		h.bone[i] = i < one.size() ? one[i].first : 0;
		h.share[i] = i < one.size() ? std::max(one[i].second, 0.0) : 0;
		sum += h.share[i];
	}
	for (double& s : h.share)
	{
		s = sum > 0 ? s / sum : (&s == h.share ? 1 : 0);
	}
	return h;
}

void Mesh::append(const Mesh& o)
{
	const int base = static_cast<int>(p.size());
	p.insert(p.end(), o.p.begin(), o.p.end());
	n.insert(n.end(), o.n.begin(), o.n.end());
	u.insert(u.end(), o.u.begin(), o.u.end());
	v.insert(v.end(), o.v.begin(), o.v.end());
	u1.insert(u1.end(), o.u1.begin(), o.u1.end());
	v1.insert(v1.end(), o.v1.begin(), o.v1.end());
	c.insert(c.end(), o.c.begin(), o.c.end());
	hold.insert(hold.end(), o.hold.begin(), o.hold.end());
	for (const auto& t : o.tri)
	{
		tri.push_back({t[0] + base, t[1] + base, t[2] + base});
	}
	slot.insert(slot.end(), o.slot.begin(), o.slot.end());
}

void Mesh::normals(uint8_t only)
{
	std::unordered_map<uint64_t, int> at;
	std::vector<int> group(p.size());
	std::vector<V3> sum;
	for (size_t i = 0; i < p.size(); ++i)
	{
		const auto cell = [](double d) { return static_cast<uint64_t>(std::llround(d * 20000) + 1000000) & 0x1FFFFF; };
		const uint64_t key = cell(p[i].x) << 42 | cell(p[i].y) << 21 | cell(p[i].z);
		const auto [it, fresh] = at.try_emplace(key, static_cast<int>(sum.size()));
		if (fresh)
		{
			sum.push_back({});
		}
		group[i] = it->second;
	}
	std::vector<bool> mine(p.size(), false);
	for (size_t t = 0; t < tri.size(); ++t)
	{
		if (only != 255 && slot[t] != only)
		{
			continue;
		}
		const auto& f = tri[t];
		const V3 a = p[static_cast<size_t>(f[0])], b = p[static_cast<size_t>(f[1])], d = p[static_cast<size_t>(f[2])];
		const V3 face = cross(b - a, d - a);
		for (const int k : f)
		{
			sum[static_cast<size_t>(group[static_cast<size_t>(k)])] += face;
			mine[static_cast<size_t>(k)] = true;
		}
	}
	for (size_t i = 0; i < p.size(); ++i)
	{
		if (mine[i])
		{
			n[i] = unit(sum[static_cast<size_t>(group[i])]);
		}
	}
}

void pose(const Mesh& m, const Pose& by, std::vector<V3>& p, std::vector<V3>& n)
{
	p.resize(m.p.size());
	n.resize(m.p.size());
	for (size_t i = 0; i < m.p.size(); ++i)
	{
		V3 a, b;
		for (size_t k = 0; k < 4; ++k)
		{
			if (m.hold[i].share[k] > 0)
			{
				const M34& w = by[static_cast<size_t>(m.hold[i].bone[k])];
				a += (w * m.p[i]) * m.hold[i].share[k];
				b += w.way(m.n[i]) * m.hold[i].share[k];
			}
		}
		p[i] = a;
		n[i] = unit(b);
	}
}

std::array<double, 4> Picture::see(double u, double v) const
{
	std::array<double, 4> out{0, 0, 0, 0};
	if (w == 0)
	{
		return {128, 128, 128, 255};
	}
	const double x = (u - std::floor(u)) * w - 0.5, y = (v - std::floor(v)) * h - 0.5;
	const int x0 = static_cast<int>(std::floor(x)), y0 = static_cast<int>(std::floor(y));
	const double fx = x - x0, fy = y - y0;
	for (int k = 0; k < 4; ++k)
	{
		const int xx = ((x0 + (k & 1)) % w + w) % w, yy = ((y0 + (k >> 1)) % h + h) % h;
		const double s = ((k & 1) ? fx : 1 - fx) * ((k >> 1) ? fy : 1 - fy);
		const uint8_t* q = at(xx, yy);
		for (size_t c = 0; c < 4; ++c)
		{
			out[c] += q[c] * s;
		}
	}
	return out;
}

bool readPicture(const std::string& path, Picture& out)
{
	// (By way of a bitmap: one format to read here, whatever it is on the disk.)
	const std::string temp = "/tmp/wow_tailor_" + std::to_string(getpid()) + ".bmp";
	const std::string cmd = "sips -s format bmp \"" + path + "\" --out \"" + temp + "\" >/dev/null 2>&1";
	if (std::system(cmd.c_str()) != 0)
	{
		std::fprintf(stderr, "picture: cannot read %s\n", path.c_str());
		return false;
	}
	FILE* f = std::fopen(temp.c_str(), "rb");
	if (!f)
	{
		return false;
	}
	std::vector<uint8_t> b;
	uint8_t part[65536];
	for (size_t n; (n = std::fread(part, 1, sizeof(part), f)) > 0;)
	{
		b.insert(b.end(), part, part + n);
	}
	std::fclose(f);
	std::remove(temp.c_str());
	const auto r32 = [&](size_t at) { int32_t v; std::memcpy(&v, &b[at], 4); return v; };
	const size_t off = static_cast<size_t>(r32(10));
	const int w = r32(18), hh = r32(22), h = std::abs(hh);
	uint16_t bits;
	std::memcpy(&bits, &b[28], 2);
	const size_t c = bits / 8, row = (static_cast<size_t>(w) * c + 3) / 4 * 4;
	out = Picture(w, h);
	for (int y = 0; y < h; ++y)
	{
		const uint8_t* s = &b[off + row * static_cast<size_t>(hh > 0 ? h - 1 - y : y)];
		for (int x = 0; x < w; ++x)
		{
			uint8_t* d = out.at(x, y);
			const uint8_t* q = s + static_cast<size_t>(x) * c;
			d[0] = q[c == 1 ? 0 : 2];
			d[1] = q[c == 1 ? 0 : 1];
			d[2] = q[0];
			d[3] = c == 4 ? q[3] : 255;
		}
	}
	return true;
}

bool writePng(const std::string& path, const Picture& p)
{
	FILE* f = std::fopen(path.c_str(), "wb");
	if (!f)
	{
		return false;
	}
	const auto be = [](std::vector<uint8_t>& v, uint32_t n) {
		for (int s = 24; s >= 0; s -= 8)
		{
			v.push_back(static_cast<uint8_t>(n >> s));
		}
	};
	const auto chunk = [&](const char* name, const std::vector<uint8_t>& data) {
		std::vector<uint8_t> o;
		be(o, static_cast<uint32_t>(data.size()));
		o.insert(o.end(), name, name + 4);
		o.insert(o.end(), data.begin(), data.end());
		be(o, static_cast<uint32_t>(crc32(0, &o[4], static_cast<uInt>(o.size() - 4))));
		std::fwrite(o.data(), 1, o.size(), f);
	};
	const uint8_t sign[8] = {0x89, 'P', 'N', 'G', 13, 10, 26, 10};
	std::fwrite(sign, 1, 8, f);
	std::vector<uint8_t> head;
	be(head, static_cast<uint32_t>(p.w));
	be(head, static_cast<uint32_t>(p.h));
	head.insert(head.end(), {8, 6, 0, 0, 0});
	chunk("IHDR", head);
	const size_t row = static_cast<size_t>(p.w) * 4;
	std::vector<uint8_t> raw;
	raw.reserve((row + 1) * static_cast<size_t>(p.h));
	for (int y = 0; y < p.h; ++y)
	{
		raw.push_back(y > 0 ? 2 : 0);
		for (size_t i = 0; i < row; ++i)
		{
			const uint8_t now = p.px[static_cast<size_t>(y) * row + i];
			raw.push_back(y > 0 ? static_cast<uint8_t>(now - p.px[static_cast<size_t>(y - 1) * row + i]) : now);
		}
	}
	uLongf size = compressBound(raw.size());
	std::vector<uint8_t> z(size);
	compress2(z.data(), &size, raw.data(), raw.size(), 6);
	z.resize(size);
	chunk("IDAT", z);
	chunk("IEND", {});
	std::fclose(f);
	return true;
}

void share(int count, const std::function<void(int)>& work)
{
	// (Not every core: others build and play on this machine too.)
	const int n = std::min(count, std::max(2, static_cast<int>(std::thread::hardware_concurrency()) * 2 / 3));
	std::atomic<int> next{0};
	std::vector<std::thread> t;
	for (int i = 0; i < n; ++i)
	{
		t.emplace_back([&] {
			for (int k; (k = next++) < count;)
			{
				work(k);
			}
		});
	}
	for (std::thread& x : t)
	{
		x.join();
	}
}
