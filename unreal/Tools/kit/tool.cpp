// The kit's own small renderer, so that a piece is seen seconds after it is written (Unreal takes minutes),
// and the light each corner of it sees (ambient occlusion), which the shader turns into dust and soot.
// Built and run by Tools/kit/see.py and Tools/kit/build.py.
//   tool bake <pieces.bin> <pieces.txt>                       writes every corner's openness into its colour
//   tool draw <pieces.bin> <pieces.txt> <scene.bin> <out.bmp> <w> <h> <eye x y z> <to x y z> <fov> <sun x y z>
// scene.bin: int count, then for each instance: int piece, float[12] place (three columns, origin), float[3] wall,
// float[3] paint, float[3] trim.
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <functional>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

struct V3 { float x, y, z; };
static V3 operator+(V3 a, V3 b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
static V3 operator-(V3 a, V3 b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
static V3 operator*(V3 a, float k) { return {a.x * k, a.y * k, a.z * k}; }
static V3 operator*(V3 a, V3 b) { return {a.x * b.x, a.y * b.y, a.z * b.z}; }
static float dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static V3 cross(V3 a, V3 b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static V3 unit(V3 a) { float l = std::sqrt(dot(a, a)); return l > 0 ? a * (1 / l) : a; }
static float sat(float x) { return std::min(1.f, std::max(0.f, x)); }
static float mix(float a, float b, float t) { return a + (b - a) * t; }
static V3 mix(V3 a, V3 b, float t) { return a + (b - a) * t; }

struct Section { int slot = 0; long at = 0; int nv = 0, ni = 0; const V3* v; const V3* n; const float* uv; const float* uv2; uint8_t* c; const int* i; };
struct Piece { std::string name; std::vector<Section> s; };

static std::vector<char> bytes;
static std::vector<Piece> pieces;

static void parallel(int n, const std::function<void(int)>& f)
{
	std::atomic<int> next{0};
	std::vector<std::thread> t;
	for (unsigned k = 0; k < std::max(1u, std::thread::hardware_concurrency()); ++k)
		t.emplace_back([&] { for (int i; (i = next++) < n;) f(i); });
	for (auto& x : t) x.join();
}

static bool load(const char* bin, const char* txt)
{
	std::ifstream b(bin, std::ios::binary);
	bytes.assign(std::istreambuf_iterator<char>(b), {});
	std::ifstream t(txt);
	std::string line;
	while (std::getline(t, line))
	{
		std::istringstream in(line);
		std::string what;
		in >> what;
		if (what == "piece") { Piece p; in >> p.name; pieces.push_back(p); }
		else if (what == "section")
		{
			Section s;
			in >> s.slot >> s.at >> s.nv >> s.ni;
			char* o = bytes.data() + s.at;
			s.v = reinterpret_cast<V3*>(o); o += 12L * s.nv;
			s.n = reinterpret_cast<V3*>(o); o += 12L * s.nv;
			s.uv = reinterpret_cast<float*>(o); o += 8L * s.nv;
			s.uv2 = reinterpret_cast<float*>(o); o += 8L * s.nv;
			s.c = reinterpret_cast<uint8_t*>(o); o += 4L * s.nv;
			s.i = reinterpret_cast<int*>(o);
			pieces.back().s.push_back(s);
		}
	}
	return !pieces.empty();
}

// ---- rays, for the openness

struct Tree
{
	struct Node { V3 lo, hi; int left, first, count; };
	struct Tri { V3 a, e1, e2; };
	std::vector<Node> nodes;
	std::vector<Tri> tris;
	void build(std::vector<Tri> t)
	{
		tris = std::move(t);
		nodes.clear();
		nodes.reserve(tris.size() * 2);
		nodes.push_back({});
		split(0, 0, static_cast<int>(tris.size()));
	}
	void split(int at, int first, int count)
	{
		V3 lo{1e9f, 1e9f, 1e9f}, hi{-1e9f, -1e9f, -1e9f};
		for (int i = first; i < first + count; ++i)
			for (V3 p : {tris[i].a, tris[i].a + tris[i].e1, tris[i].a + tris[i].e2})
			{
				lo = {std::min(lo.x, p.x), std::min(lo.y, p.y), std::min(lo.z, p.z)};
				hi = {std::max(hi.x, p.x), std::max(hi.y, p.y), std::max(hi.z, p.z)};
			}
		nodes[at] = {lo, hi, -1, first, count};
		if (count <= 6) return;
		V3 d = hi - lo;
		int axis = d.x > d.y ? (d.x > d.z ? 0 : 2) : (d.y > d.z ? 1 : 2);
		auto key = [axis](const Tri& t) { V3 c = t.a * 3.f + t.e1 + t.e2; return axis == 0 ? c.x : axis == 1 ? c.y : c.z; };
		int half = count / 2;
		std::nth_element(tris.begin() + first, tris.begin() + first + half, tris.begin() + first + count, [&](const Tri& a, const Tri& b) { return key(a) < key(b); });
		int left = static_cast<int>(nodes.size());
		nodes.push_back({});
		nodes.push_back({});
		nodes[at].left = left;
		split(left, first, half);
		split(left + 1, first + half, count - half);
	}
	bool hit(V3 o, V3 d, float far) const
	{
		V3 inv{1 / (std::fabs(d.x) > 1e-9f ? d.x : 1e-9f), 1 / (std::fabs(d.y) > 1e-9f ? d.y : 1e-9f), 1 / (std::fabs(d.z) > 1e-9f ? d.z : 1e-9f)};
		int stack[64], top = 0;
		stack[top++] = 0;
		while (top)
		{
			const Node& n = nodes[stack[--top]];
			float a = (n.lo.x - o.x) * inv.x, b = (n.hi.x - o.x) * inv.x, t0 = std::min(a, b), t1 = std::max(a, b);
			a = (n.lo.y - o.y) * inv.y; b = (n.hi.y - o.y) * inv.y; t0 = std::max(t0, std::min(a, b)); t1 = std::min(t1, std::max(a, b));
			a = (n.lo.z - o.z) * inv.z; b = (n.hi.z - o.z) * inv.z; t0 = std::max(t0, std::min(a, b)); t1 = std::min(t1, std::max(a, b));
			if (t1 < std::max(t0, 0.f) || t0 > far) continue;
			if (n.left >= 0) { stack[top++] = n.left; stack[top++] = n.left + 1; continue; }
			for (int i = n.first; i < n.first + n.count; ++i)
			{
				const Tri& t = tris[i];
				V3 p = cross(d, t.e2);
				float det = dot(t.e1, p);
				if (std::fabs(det) < 1e-12f) continue;
				float k = 1 / det;
				V3 s = o - t.a;
				float u = dot(s, p) * k;
				if (u < 0 || u > 1) continue;
				V3 q = cross(s, t.e1);
				float v = dot(d, q) * k;
				if (v < 0 || u + v > 1) continue;
				float w = dot(t.e2, q) * k;
				if (w > 0.0005f && w < far) return true;
			}
		}
		return false;
	}
};

static int bake(const char* bin)
{
	const float Far = 0.7f;
	const int Rays = 40;
	std::vector<V3> way;
	for (int k = 0; k < Rays; ++k)
	{
		float r = std::sqrt((k + 0.5f) / Rays), a = 2.39996f * k;
		way.push_back({r * std::cos(a), r * std::sin(a), std::sqrt(1 - r * r)});
	}
	for (Piece& p : pieces)
	{
		std::vector<Tree::Tri> t;
		V3 lo{1e9f, 1e9f, 0}, hi{-1e9f, -1e9f, 0};
		for (Section& s : p.s)
			for (int i = 0; i + 2 < s.ni; i += 3)
			{
				V3 a = s.v[s.i[i]], b = s.v[s.i[i + 1]], c = s.v[s.i[i + 2]];
				t.push_back({a, b - a, c - a});
				lo.x = std::min(lo.x, a.x); lo.y = std::min(lo.y, a.y); hi.x = std::max(hi.x, a.x); hi.y = std::max(hi.y, a.y);
			}
		Tree tree;
		tree.build(t);
		// (What the piece is set in: the wall round it, taken as shutting off everything behind its face
		// but where the piece itself is.)
		for (Section& s : p.s)
			parallel((s.nv + 1023) / 1024, [&](int block)
			{
				for (int k = block * 1024; k < std::min(s.nv, (block + 1) * 1024); ++k)
				{
					V3 n = unit(s.n[k]), u = unit(std::fabs(n.y) < 0.9f ? cross({0, 1, 0}, n) : V3{1, 0, 0}), w = cross(n, u);
					float turn = std::fmod(std::sin(k * 12.9898f) * 43758.5453f, 1.f) * 6.2831853f, c0 = std::cos(turn), s0 = std::sin(turn);
					V3 o = s.v[k] + n * 0.0012f;
					int seen = 0;
					for (V3 r : way)
					{
						V3 d = u * (r.x * c0 - r.y * s0) + w * (r.x * s0 + r.y * c0) + n * r.z;
						// (Into the wall's face from in front of it.)
						if (d.z < 0 && o.z > 0.001f && o.z / -d.z < Far) continue;
						seen += !tree.hit(o, d, Far);
					}
					float open = static_cast<float>(seen) / Rays;
					s.c[4 * k + 1] = static_cast<uint8_t>(255 * sat(open * (s.c[4 * k + 1] / 255.f)));
				}
			});
	}
	std::ofstream f(bin, std::ios::binary);
	f.write(bytes.data(), static_cast<std::streamsize>(bytes.size()));
	return f.good() ? 0 : 1;
}

// ---- drawing

struct Instance { int piece; float m[12]; float wall[3], paint[3], trim[3]; };
struct Look { V3 colour; float rough; };

static float noise(V3 p)
{
	auto h = [](int x, int y, int z) { uint32_t k = static_cast<uint32_t>(x) * 73856093u ^ static_cast<uint32_t>(y) * 19349663u ^ static_cast<uint32_t>(z) * 83492791u; k = (k ^ (k >> 13)) * 1274126177u; return static_cast<float>((k ^ (k >> 16)) & 0xffff) / 65535.f; };
	int x = static_cast<int>(std::floor(p.x)), y = static_cast<int>(std::floor(p.y)), z = static_cast<int>(std::floor(p.z));
	float u = p.x - x, v = p.y - y, w = p.z - z;
	u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); w = w * w * (3 - 2 * w);
	return mix(mix(mix(h(x, y, z), h(x + 1, y, z), u), mix(h(x, y + 1, z), h(x + 1, y + 1, z), u), v),
		mix(mix(h(x, y, z + 1), h(x + 1, y, z + 1), u), mix(h(x, y + 1, z + 1), h(x + 1, y + 1, z + 1), u), v), w);
}

static Look look(const Instance& it, int slot, const uint8_t* c, float u, float v, float su, float sv, V3 at, float edge, float ao)
{
	V3 wall{it.wall[0], it.wall[1], it.wall[2]}, paint{it.paint[0], it.paint[1], it.paint[2]}, trim{it.trim[0], it.trim[1], it.trim[2]};
	float tone = c[2] / 255.f, grain = noise({at.x * 60, at.y * 60, at.z * 60}), broad = noise(at * 3.f);
	if (slot == 0) return {wall * (0.85f + 0.15f * grain + 0.1f * broad) * mix(0.6f, 1.f, ao), 0.9f};
	if (slot == 2) return {V3{0.03f, 0.04f, 0.05f} * (c[3] / 16 == 1 ? 3.f : 1.f), 0.05f};
	if (su > 0) edge = std::max(edge, 1 - sat(std::min({u, su - u, v, sv - v}) / 0.008f));
	V3 k;
	float along = noise({u * 90, v * 4, tone * 50});
	switch (c[3] / 16)
	{
	case 0: k = V3{0.20f, 0.13f, 0.075f} * (0.6f + 0.5f * tone + 0.4f * along); k = mix(k, {0.34f, 0.27f, 0.2f}, edge * 0.5f); break;
	case 1: k = paint * (0.8f + 0.2f * along + 0.15f * tone); k = mix(k, {0.3f, 0.24f, 0.17f}, edge * 0.5f * grain + (broad > 0.66f && grain > 0.5f ? 0.6f : 0.f)); break;
	case 2: k = mix({0.045f, 0.045f, 0.05f}, {0.22f, 0.10f, 0.05f}, sat(broad * 1.6f - 0.7f)); break;
	case 3: k = trim * (0.75f + 0.3f * tone + 0.15f * grain); k = mix(k, k * 1.2f, edge * 0.5f); break;
	case 4: k = mix(trim, wall, 0.5f) * (0.85f + 0.2f * grain); break;
	case 5: k = V3{0.36f, 0.34f, 0.31f} * (0.8f + 0.3f * grain); break;
	case 6: k = V3{0.36f, 0.16f, 0.10f} * (0.7f + 0.5f * tone + 0.2f * grain); break;
	case 7: k = paint * (0.8f + 0.2f * grain); break;
	case 8: k = V3{0.62f, 0.62f, 0.58f} * (0.85f + 0.2f * grain); break;
	case 9: k = {0.55f, 0.38f, 0.14f}; break;
	case 10: k = {0.02f, 0.02f, 0.022f}; break;
	case 11: k = V3{0.40f, 0.17f, 0.11f} * (0.8f + 0.3f * tone + 0.15f * grain); break;
	case 12: k = {0.1f, 0.3f, 0.38f}; break;
	case 13: k = {0.3f, 0.31f, 0.32f}; break;
	case 14: k = V3{0.33f, 0.25f, 0.17f} * (0.7f + 0.4f * tone + 0.3f * along); break;
	default: k = {0.08f, 0.16f, 0.05f};
	}
	k = mix(k * V3{0.55f, 0.48f, 0.40f}, k, sat(ao * 1.25f));
	return {k, 0.7f};
}

struct Raster
{
	int w, h;
	std::vector<std::atomic<uint64_t>> id;      // depth (32 bits) and the triangle
	Raster(int w_, int h_) : w(w_), h(h_), id(static_cast<size_t>(w_) * h_) { for (auto& x : id) x.store(~0ull); }
	void tri(const V3* p, uint32_t n)
	{
		float x0 = std::min({p[0].x, p[1].x, p[2].x}), x1 = std::max({p[0].x, p[1].x, p[2].x}), y0 = std::min({p[0].y, p[1].y, p[2].y}), y1 = std::max({p[0].y, p[1].y, p[2].y});
		int ix0 = std::max(0, static_cast<int>(std::ceil(x0 - 0.5f))), ix1 = std::min(w - 1, static_cast<int>(std::floor(x1 - 0.5f)));
		int iy0 = std::max(0, static_cast<int>(std::ceil(y0 - 0.5f))), iy1 = std::min(h - 1, static_cast<int>(std::floor(y1 - 0.5f)));
		if (ix0 > ix1 || iy0 > iy1) return;
		float ar = (p[1].x - p[0].x) * (p[2].y - p[0].y) - (p[1].y - p[0].y) * (p[2].x - p[0].x);
		if (std::fabs(ar) < 1e-12f) return;
		for (int y = iy0; y <= iy1; ++y)
			for (int x = ix0; x <= ix1; ++x)
			{
				float px = x + 0.5f, py = y + 0.5f;
				float a = ((p[1].x - px) * (p[2].y - py) - (p[1].y - py) * (p[2].x - px)) / ar, b = ((p[2].x - px) * (p[0].y - py) - (p[2].y - py) * (p[0].x - px)) / ar, c = 1 - a - b;
				if (a < -1e-5f || b < -1e-5f || c < -1e-5f) continue;
				float z = a * p[0].z + b * p[1].z + c * p[2].z;
				if (z < 0 || z > 1) continue;
				uint64_t v = (static_cast<uint64_t>(static_cast<uint32_t>(z * 4294967040.0)) << 32) | n;
				auto& q = id[static_cast<size_t>(y) * w + x];
				uint64_t old = q.load(std::memory_order_relaxed);
				while (v < old && !q.compare_exchange_weak(old, v, std::memory_order_relaxed)) {}
			}
	}
};

int main(int argc, char** argv)
{
	if (argc < 4 || !load(argv[2], argv[3])) { std::fprintf(stderr, "no pieces\n"); return 1; }
	if (!std::strcmp(argv[1], "bake")) return bake(argv[2]);
	std::ifstream f(argv[4], std::ios::binary);
	int count = 0;
	f.read(reinterpret_cast<char*>(&count), 4);
	std::vector<Instance> in(static_cast<size_t>(count));
	f.read(reinterpret_cast<char*>(in.data()), static_cast<std::streamsize>(count * sizeof(Instance)));
	const int SS = 2, W = std::atoi(argv[6]) * SS, H = std::atoi(argv[7]) * SS;
	auto num = [&](int k) { return static_cast<float>(std::atof(argv[k])); };
	V3 eye{num(8), num(9), num(10)}, to{num(11), num(12), num(13)}, sun = unit(V3{num(15), num(16), num(17)});
	float fov = num(14);
	V3 fwd = unit(to - eye), right = unit(cross(fwd, {0, 1, 0})), up = cross(right, fwd);
	float k = 0.5f * W / std::tan(fov * 0.5f * 0.0174533f);
	struct Ref { int inst; const Section* s; int first; };
	std::vector<Ref> refs;
	std::vector<uint32_t> base;
	uint32_t total = 0;
	V3 lo{1e9f, 1e9f, 1e9f}, hi{-1e9f, -1e9f, -1e9f};
	auto place = [&](const Instance& it, V3 p) { const float* m = it.m; return V3{m[0] * p.x + m[3] * p.y + m[6] * p.z + m[9], m[1] * p.x + m[4] * p.y + m[7] * p.z + m[10], m[2] * p.x + m[5] * p.y + m[8] * p.z + m[11]}; };
	auto turn = [&](const Instance& it, V3 p) { const float* m = it.m; V3 a{m[0], m[1], m[2]}, b{m[3], m[4], m[5]}, c{m[6], m[7], m[8]}; return unit(a * (p.x / dot(a, a)) + b * (p.y / dot(b, b)) + c * (p.z / dot(c, c))); };
	for (int i = 0; i < count; ++i)
		for (const Section& s : pieces[static_cast<size_t>(in[static_cast<size_t>(i)].piece)].s)
		{
			refs.push_back({i, &s, 0});
			base.push_back(total);
			total += static_cast<uint32_t>(s.ni / 3);
		}
	for (const Instance& it : in)
		for (const Section& s : pieces[static_cast<size_t>(it.piece)].s)
			for (int j = 0; j < s.nv; j += 7)
			{
				V3 p = place(it, s.v[j]);
				lo = {std::min(lo.x, p.x), std::min(lo.y, p.y), std::min(lo.z, p.z)};
				hi = {std::max(hi.x, p.x), std::max(hi.y, p.y), std::max(hi.z, p.z)};
			}
	// The sun's view: a square round everything.
	V3 mid = (lo + hi) * 0.5f, sr = unit(cross({0, 1, 0}, sun)), su = cross(sun, sr);
	float reach = std::sqrt(dot(hi - lo, hi - lo)) * 0.5f + 0.5f;
	const int SM = 8192;
	Raster shadow(SM, SM), view(W, H);
	auto toSun = [&](V3 p) { V3 d = p - mid; return V3{(dot(d, sr) / reach * 0.5f + 0.5f) * SM, (dot(d, su) / reach * 0.5f + 0.5f) * SM, 0.5f - dot(d, sun) / reach * 0.5f}; };
	const float Near = 0.05f;
	std::vector<std::vector<V3>> spots(refs.size());
	parallel(static_cast<int>(refs.size()), [&](int r)
	{
		const Section& s = *refs[static_cast<size_t>(r)].s;
		const Instance& it = in[static_cast<size_t>(refs[static_cast<size_t>(r)].inst)];
		std::vector<V3> p(static_cast<size_t>(s.nv));
		for (int j = 0; j < s.nv; ++j) p[static_cast<size_t>(j)] = place(it, s.v[j]);
		for (int j = 0; j + 2 < s.ni; j += 3)
		{
			uint32_t n = base[static_cast<size_t>(r)] + static_cast<uint32_t>(j / 3);
			V3 q[3] = {p[static_cast<size_t>(s.i[j])], p[static_cast<size_t>(s.i[j + 1])], p[static_cast<size_t>(s.i[j + 2])]}, a[3], b[3];
			for (int c = 0; c < 3; ++c) a[c] = toSun(q[c]);
			shadow.tri(a, n);
			if (dot(cross(q[1] - q[0], q[2] - q[0]), q[0] - eye) >= 0) continue;    // (its back)
			// (Cut at the near plane.)
			V3 e[4]; int m = 0;
			V3 c3[3];
			for (int c = 0; c < 3; ++c) { V3 d = q[c] - eye; c3[c] = {dot(d, right), dot(d, up), dot(d, fwd)}; }
			for (int c = 0; c < 3; ++c)
			{
				V3 x = c3[c], y = c3[(c + 1) % 3];
				if (x.z > Near) e[m++] = x;
				if ((x.z > Near) != (y.z > Near)) e[m++] = mix(x, y, (Near - x.z) / (y.z - x.z));
			}
			for (int c = 1; c + 1 < m; ++c)
			{
				V3 g[3] = {e[0], e[c], e[c + 1]};
				for (int h = 0; h < 3; ++h) b[h] = {W * 0.5f + g[h].x / g[h].z * k, H * 0.5f - g[h].y / g[h].z * k, 1 - Near / g[h].z};
				view.tri(b, n);
			}
		}
	});
	std::vector<V3> out(static_cast<size_t>(W) * H);
	parallel(H, [&](int y)
	{
		for (int x = 0; x < W; ++x)
		{
			V3 d = unit(fwd + right * ((x + 0.5f - W * 0.5f) / k) - up * ((y + 0.5f - H * 0.5f) / k));
			uint64_t v = view.id[static_cast<size_t>(y) * W + x].load();
			V3 sky = mix(V3{0.62f, 0.72f, 0.86f}, V3{0.24f, 0.42f, 0.75f}, sat(d.y * 2));
			if (v == ~0ull) { out[static_cast<size_t>(y) * W + x] = sky; continue; }
			uint32_t n = static_cast<uint32_t>(v & 0xffffffffu);
			size_t r = static_cast<size_t>(std::upper_bound(base.begin(), base.end(), n) - base.begin()) - 1;
			const Section& s = *refs[r].s;
			const Instance& it = in[static_cast<size_t>(refs[r].inst)];
			const int* t = s.i + 3 * (n - base[r]);
			V3 a = place(it, s.v[t[0]]), b = place(it, s.v[t[1]]), c = place(it, s.v[t[2]]), g = cross(b - a, c - a);
			float far = dot(a - eye, g) / dot(d, g);
			V3 p = eye + d * far;
			float ar = dot(g, g), w1 = dot(cross(p - a, c - a), g) / ar, w2 = dot(cross(b - a, p - a), g) / ar, w0 = 1 - w1 - w2;
			auto at = [&](const float* q, int m, int o) { return w0 * q[t[0] * m + o] + w1 * q[t[1] * m + o] + w2 * q[t[2] * m + o]; };
			V3 nn = unit(turn(it, s.n[t[0]]) * w0 + turn(it, s.n[t[1]]) * w1 + turn(it, s.n[t[2]]) * w2);
			float ao = (w0 * s.c[4 * t[0] + 1] + w1 * s.c[4 * t[1] + 1] + w2 * s.c[4 * t[2] + 1]) / 255.f, edge = (w0 * s.c[4 * t[0]] + w1 * s.c[4 * t[1]] + w2 * s.c[4 * t[2]]) / 255.f;
			Look l = look(it, s.slot, s.c + 4 * t[0], at(s.uv, 2, 0), at(s.uv, 2, 1), s.uv2[2 * t[0]], s.uv2[2 * t[0] + 1], p, edge, ao);
			V3 q = toSun(p + nn * 0.006f + sun * 0.004f);
			float lit = 0;
			for (int j = 0; j < 9; ++j)
			{
				int sx = static_cast<int>(q.x + (j % 3 - 1) * 0.9f), sy = static_cast<int>(q.y + (j / 3 - 1) * 0.9f);
				if (sx < 0 || sy < 0 || sx >= SM || sy >= SM) { lit += 1; continue; }
				lit += static_cast<float>(shadow.id[static_cast<size_t>(sy) * SM + sx].load() >> 32) / 4294967040.f > q.z - 0.00012f;
			}
			float sunlight = std::max(0.f, dot(nn, sun)) * lit / 9 * 3.0f;
			V3 amb = mix(V3{0.36f, 0.30f, 0.24f}, V3{0.50f, 0.62f, 0.82f}, nn.y * 0.5f + 0.5f) * (0.75f * ao);
			V3 col = l.colour * (V3{1.0f, 0.88f, 0.70f} * sunlight + amb);
			if (l.rough < 0.1f) { V3 rr = d - nn * (2 * dot(d, nn)); col = col + mix(V3{0.3f, 0.27f, 0.22f}, V3{0.5f, 0.6f, 0.75f}, sat(rr.y * 3 + 0.4f)) * (0.12f + 0.6f * std::pow(1 - std::fabs(dot(d, nn)), 4.f)); }
			out[static_cast<size_t>(y) * W + x] = col;
		}
	});
	const int OW = W / SS, OH = H / SS, row = (OW * 3 + 3) / 4 * 4;
	std::vector<uint8_t> px(static_cast<size_t>(row) * OH);
	auto tone = [](float x) { x *= 1.5f; x = x * (2.51f * x + 0.03f) / (x * (2.43f * x + 0.59f) + 0.14f); return static_cast<uint8_t>(255 * std::pow(sat(x), 1 / 2.2f)); };
	for (int y = 0; y < OH; ++y)
		for (int x = 0; x < OW; ++x)
		{
			V3 c{0, 0, 0};
			for (int j = 0; j < SS * SS; ++j) { V3 q = out[static_cast<size_t>(y * SS + j / SS) * W + x * SS + j % SS]; c = c + V3{std::min(q.x, 4.f), std::min(q.y, 4.f), std::min(q.z, 4.f)} * (1.f / (SS * SS)); }
			uint8_t* o = &px[static_cast<size_t>(OH - 1 - y) * row + 3 * x];
			o[0] = tone(c.z); o[1] = tone(c.y); o[2] = tone(c.x);
		}
	uint8_t head[54] = {'B', 'M'};
	auto put = [&](int at, uint32_t v) { std::memcpy(head + at, &v, 4); };
	put(2, 54 + static_cast<uint32_t>(px.size())); put(10, 54); put(14, 40); put(18, static_cast<uint32_t>(OW)); put(22, static_cast<uint32_t>(OH)); head[26] = 1; head[28] = 24; put(34, static_cast<uint32_t>(px.size()));
	std::ofstream o(argv[5], std::ios::binary);
	o.write(reinterpret_cast<char*>(head), 54);
	o.write(reinterpret_cast<char*>(px.data()), static_cast<std::streamsize>(px.size()));
	std::printf("%d instances, %u triangles\n", count, total);
	return 0;
}
