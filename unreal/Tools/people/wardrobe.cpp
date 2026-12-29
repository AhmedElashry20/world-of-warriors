#include "wardrobe.h"
#include "heads.h"

#include <map>
#include <queue>

Model::Model(const std::string& avatars, bool isFemale) : female(isFemale), folder(avatars)
{
	const std::string name = female ? "female_adult_02" : "male_adult_08";
	Figure f;
	readFigure(folder + "/" + name + "/" + name + ".fbx", f);
	bones = skeletonOf(f, female);
	rest.resize(bones.bones.size());
	Clip idle;
	clipOf(folder + "/animations/" + (female ? "f" : "m") + "_idle_neutral_01.fbx", bones, idle);
	stand = idle.frames[0];
	skirtByLegs(bones, stand);
}

const Body& Model::body(const std::string& name)
{
	std::unique_ptr<Body>& b = bodies[name];
	if (!b)
	{
		b = std::make_unique<Body>(bodyOf(folder, name, bones, female));
	}
	return *b;
}

const Mesh& Model::man(const std::string& name)
{
	std::unique_ptr<Mesh>& m = men[name];
	if (!m)
	{
		m = std::make_unique<Mesh>(mannequin(body(name), bones));
	}
	return *m;
}

Robe drape(Model& m, const std::string& on, const Cut& c, const std::vector<const Mesh*>& over, int still)
{
	Robe r;
	const Body& body = m.body(on);
	r.raw = cut(c, body, m.bones);
	r.byBody = holdsBy(r.raw.shape, r.raw.part, body, m.bones);
	r.holds = holdsWithSkirt(r.raw, r.byBody, m.bones);
	r.sheet = r.raw;
	Fall f(m.bones, m.man(on), r.sheet, r.byBody);
	for (const Mesh* o : over)
	{
		f.more.push_back(underOf(*o, [](int) { return true; }));
	}
	// (What lies beneath moves with him.)
	const Pose from = f.now;
	for (int i = 1; i <= 30 + still; ++i)
	{
		const Pose p = i <= 30 ? between(m.bones, from, m.stand, smooth(0, 1, i / 30.0)) : m.stand;
		for (size_t k = 0; k < over.size(); ++k)
		{
			movedTo(f.more[k], *over[k], p, {});
		}
		f.to(p);
	}
	r.mesh = meshOf(r.sheet, r.holds, m.stand, c.colour);
	return r;
}

Mesh collar(const Robe& r, const Model& m, double tall, double thick, double gap, double colour)
{
	// The rim's corners in their order round the neck.
	const V3 nape = m.bones.at("neck"), up = unit(m.bones.at("head") - nape);
	std::vector<std::pair<double, size_t>> rim;
	for (size_t i = 0; i < r.raw.shape.size(); ++i)
	{
		if (r.raw.free[i] <= 0)
		{
			const V3 a = r.raw.shape[i] - nape;
			rim.push_back({std::atan2(a.x, a.z), i});
		}
	}
	std::sort(rim.begin(), rim.end());
	Mesh out;
	const int n = 48;
	std::vector<std::array<int, 6>> ring;
	for (int k = 0; k <= n; ++k)
	{
		// (From the gap's one side round behind to the other.)
		const double a = -PI + gap + (2 * PI - 2 * gap) * k / n + PI;
		const double want = a > PI ? a - 2 * PI : a;
		V3 p;
		std::vector<std::pair<int, double>> w;
		double sum = 0;
		for (const auto& [b, i] : rim)
		{
			const double d = std::remainder(b - want, 2 * PI), s = std::exp(-d * d / 0.012);
			p += r.raw.shape[i] * s;
			sum += s;
			for (size_t q = 0; q < 4; ++q)
			{
				w.push_back({r.byBody[i].bone[q], r.byBody[i].share[q] * s});
			}
		}
		p = p * (1 / sum);
		const Hold h = held(w);
		const V3 off = p - nape, side = unit(off - up * dot(off, up));
		const double end = std::min(1.0, std::min(k, n - k) / 2.0 + 0.6);
		const V3 foot = p - up * 0.004, top = p + up * (tall * end) - side * (tall * 0.12);
		std::array<int, 6> q;
		const V3 at[6] = {foot + side * thick, top + side * thick * 0.8, top + up * 0.0015, top - side * thick * 0.4, foot - side * thick * 0.4, foot};
		for (size_t c = 0; c < 6; ++c)
		{
			q[c] = out.add(at[c], side, k * 0.01, static_cast<double>(c) * 0.01, h, {colour, 1, 0, 0});
		}
		ring.push_back(q);
	}
	for (size_t k = 0; k + 1 < ring.size(); ++k)
	{
		for (size_t c = 0; c < 4; ++c)
		{
			out.face(ring[k][c], ring[k + 1][c], ring[k + 1][c + 1], CLOTH);
			out.face(ring[k][c], ring[k + 1][c + 1], ring[k][c + 1], CLOTH);
		}
	}
	out.normals();
	return out;
}

void rims(const Robe& r, const Cut& c, Mesh& m)
{
	const Sheet& s = r.raw;
	std::vector<std::vector<std::pair<int, double>>> next(s.shape.size());
	for (const Sheet::Link& l : s.links)
	{
		if (l.soft <= 0)
		{
			next[static_cast<size_t>(l.a)].push_back({l.b, l.rest});
			next[static_cast<size_t>(l.b)].push_back({l.a, l.rest});
		}
	}
	std::vector<double> far(s.shape.size(), 0.3);
	std::priority_queue<std::pair<double, int>> todo;
	for (size_t i = 0; i < far.size(); ++i)
	{
		if (s.edge[i] > 0 && s.shape[i].y > c.hem + 0.03)
		{
			far[i] = 0;
			todo.push({0, static_cast<int>(i)});
		}
	}
	while (!todo.empty())
	{
		const auto [d, i] = todo.top();
		todo.pop();
		for (const auto& [j, l] : next[static_cast<size_t>(i)])
		{
			if (far[static_cast<size_t>(j)] > -d + l)
			{
				far[static_cast<size_t>(j)] = -d + l;
				todo.push({d - l, j});
			}
		}
	}
	for (size_t i = 0; i < s.shape.size(); ++i)
	{
		m.u1[i] = far[i];
		m.v1[i] = s.part[i] > 0 || s.shape[i].z < 0 ? 1 : s.shape[i].x;
	}
}

namespace
{
	// Fallen in the folds, less light: from how far each corner lies under its neighbours' level.
	void shaded(Mesh& m)
	{
		std::vector<V3> sum(m.p.size());
		std::vector<double> n(m.p.size(), 0), dark(m.p.size(), 0);
		for (int pass = 0; pass < 6; ++pass)
		{
			std::vector<V3> at = pass == 0 ? m.p : sum;
			std::fill(sum.begin(), sum.end(), V3{});
			std::fill(n.begin(), n.end(), 0);
			for (const auto& t : m.tri)
			{
				for (size_t i = 0; i < 3; ++i)
				{
					const size_t a = static_cast<size_t>(t[i]), b = static_cast<size_t>(t[(i + 1) % 3]);
					sum[a] += at[b];
					sum[b] += at[a];
					++n[a];
					++n[b];
				}
			}
			for (size_t i = 0; i < sum.size(); ++i)
			{
				sum[i] = n[i] > 0 ? sum[i] * (1 / n[i]) : at[i];
			}
		}
		for (size_t i = 0; i < m.p.size(); ++i)
		{
			const double in = dot(sum[i] - m.p[i], m.n[i]);
			m.c[i][1] *= clamp(1 - in * 34, 0.42, 1.0);
		}
	}

	Mesh finished(const Robe& r, const Cut& c, double weave)
	{
		Mesh x = r.mesh;
		rims(r, c, x);
		for (auto& q : x.c)
		{
			q[2] = weave;
		}
		shaded(x);
		return x;
	}

	Cut thobe()
	{
		Cut t;
		t.shoulder = 0.014; t.elbow = 0.02; t.cuff = 0.012; t.chest = 0.022; t.flare = 0.05; t.cell = 0.016; t.full = 1.10;
		return t;
	}

	Cut galabiya()
	{
		Cut t;
		t.neck = 0.012; t.slit = 0.17; t.full = 1.2; t.flare = 0.13; t.chest = 0.05; t.waist = 0.07; t.hip = 0.08;
		t.shoulder = 0.03; t.elbow = 0.055; t.cuff = 0.075; t.sleeve = 0.97; t.stiff = 0.45;
		return t;
	}

	Cut abaya()
	{
		Cut t;
		t.neck = 0.004; t.full = 1.18; t.flare = 0.12; t.chest = 0.035; t.waist = 0.07; t.hip = 0.06;
		t.shoulder = 0.022; t.elbow = 0.045; t.cuff = 0.055; t.sleeve = 1.0; t.stiff = 0.15; t.hem = 0.05;
		return t;
	}

	// (Weaves, as the material knows them.)
	constexpr double WOOL = 0.25, CHECK = 0.5, CREPE = 0.75;

	// A tassel hanging from the collar, the Emirati way.
	Mesh tassel(Model& m)
	{
		const V3 nape = m.bones.at("neck");
		Mesh out;
		const int sp = m.bones.find("spine_3");
		for (int k = 0; k < 7; ++k)
		{
			const double a = k * 0.9;
			std::vector<int> row;
			for (int j = 0; j <= 5; ++j)
			{
				const V3 at{0.012 + std::sin(a) * 0.0035, nape.y - 0.068 - j * 0.032, nape.z + 0.098 + j * 0.0045 + std::cos(a) * 0.0035};
				for (int side = 0; side < 2; ++side)
				{
					Hold h;
					h.bone[0] = sp;
					row.push_back(out.add(at + V3{side * 0.004 - 0.002, 0, 0}, {0, 0, 1}, side * 0.004, j * 0.03, h, {0, 0.95, 0, 0}));
				}
			}
			for (size_t j = 0; j + 3 < row.size(); j += 2)
			{
				out.face(row[j], row[j + 2], row[j + 3], CLOTH);
				out.face(row[j], row[j + 3], row[j + 1], CLOTH);
				out.face(row[j], row[j + 3], row[j + 2], CLOTH);
				out.face(row[j], row[j + 1], row[j + 3], CLOTH);
			}
		}
		return out;
	}
}

Robe plain(Model& m, double cell)
{
	Cut c = m.female ? abaya() : thobe();
	c.cell = cell;
	return drape(m, m.female ? "female_adult_02" : "male_adult_08", c, {}, 20);
}

std::vector<Piece> wardrobe()
{
	const std::string man = "male_adult_08", woman = "female_adult_02";
	std::vector<Piece> all;
	const auto cloth = [&](const std::string& name, bool female, const std::function<Mesh(Model&)>& f) { all.push_back({name, female, "", f}); };

	// The robes. (Main colour: the cloth's; second: its trim's.)
	cloth("thobe", false, [=](Model& m) {
		const Cut c = thobe();
		const Robe r = drape(m, man, c);
		Mesh x = finished(r, c, 0);
		x.append(collar(r, m, 0.030, 0.003, 0.05, 0));
		return x;
	});
	cloth("kandura", false, [=](Model& m) {
		Cut c = thobe();
		c.full = 1.14; c.chest = 0.028; c.waist = 0.055; c.elbow = 0.032; c.cuff = 0.03; c.flare = 0.065; c.neck = 0.004;
		const Robe r = drape(m, man, c);
		Mesh x = finished(r, c, 0);
		x.append(collar(r, m, 0.008, 0.0025, 0.0, 0));
		x.append(tassel(m));
		return x;
	});
	cloth("galabiya", false, [=](Model& m) {
		const Cut c = galabiya();
		return finished(drape(m, man, c), c, 0);
	});
	cloth("jalabiya", false, [=](Model& m) {
		Cut c = galabiya();
		c.full = 1.28; c.flare = 0.17; c.elbow = 0.075; c.cuff = 0.10; c.slit = 0.12; c.sleeve = 0.92; c.hem = 0.14; c.stiff = 0.6;
		return finished(drape(m, man, c), c, 0);
	});
	// What goes over them.
	cloth("bisht", false, [=](Model& m) {
		const Cut t = thobe();
		const Robe r = drape(m, man, t);
		Cut b;
		b.open = 0.05; b.neck = 0.03; b.chest = 0.05; b.waist = 0.07; b.hip = 0.08; b.flare = 0.12; b.shoulder = 0.04; b.elbow = 0.06; b.cuff = 0.07;
		b.sleeve = 0.95; b.full = 1.12; b.hem = 0.14; b.off = 0.006; b.stiff = 0.3;
		Mesh x = finished(drape(m, man, b, {&r.mesh}), b, CREPE);
		for (auto& q : x.c)
		{
			q[3] = 1;            // (gold along its edges)
		}
		return x;
	});
	cloth("waistcoat", false, [=](Model& m) {
		const Cut t = thobe();
		const Robe r = drape(m, man, t);
		Cut b;
		b.open = 0.035; b.neck = 0.022; b.chest = 0.036; b.waist = 0.058; b.hip = 0.06; b.flare = 0; b.shoulder = 0.035; b.sleeve = 0.06;
		b.full = 1.02; b.hem = 0.90; b.off = 0.006; b.stiff = 0.9; b.buttoned = true;
		return finished(drape(m, man, b, {&r.mesh}, 30), b, WOOL);
	});
	cloth("jacket", false, [=](Model& m) {
		const Cut t = thobe();
		const Robe r = drape(m, man, t);
		Cut b;
		b.open = 0.045; b.neck = 0.018; b.chest = 0.040; b.waist = 0.060; b.hip = 0.066; b.flare = 0.01; b.shoulder = 0.036; b.elbow = 0.042; b.cuff = 0.032; b.sleeve = 0.95;
		b.full = 1.02; b.hem = 0.80; b.off = 0.006; b.stiff = 1.0; b.buttoned = true;
		const Robe j = drape(m, man, b, {&r.mesh}, 30);
		Mesh x = finished(j, b, WOOL);
		x.append(collar(j, m, 0.030, 0.006, 0.42, 0));
		return x;
	});
	cloth("barnous", false, [=](Model& m) {
		const Cut t = thobe();
		const Robe r = drape(m, man, t);
		Cut b;
		b.open = 0.055; b.neck = 0.028; b.chest = 0.07; b.waist = 0.11; b.hip = 0.13; b.flare = 0.16; b.shoulder = 0.06; b.elbow = 0.09; b.cuff = 0.13;
		b.sleeve = 0.86; b.full = 1.12; b.hem = 0.16; b.off = 0.008; b.stiff = 0.7;
		Mesh x = finished(drape(m, man, b, {&r.mesh}), b, WOOL);
		return x;
	});
	cloth("apron", false, [=](Model& m) {
		// A half apron tied at the waist, over his own trousers.
		const Skeleton& s = m.bones;
		const Mesh& body = m.man(man);
		Mesh x;
		std::vector<std::vector<int>> at;
		std::vector<double> last(21, 0);
		for (int j = 0; j <= 22; ++j)
		{
			std::vector<int> row;
			const double y = 1.03 - j * 0.027;
			for (int i = -10; i <= 10; ++i)
			{
				// (Out along its way until it is clear of him.)
				const double a = i * 0.115;
				const V3 mid{0, y, 0.01}, way{std::sin(a), 0, std::cos(a)};
				double far = 0.05;
				for (const V3& p : body.p)
				{
					if (std::abs(p.y - y) < 0.03 && std::abs(p.x) < 0.24)
					{
						const V3 d = p - mid;
						const double along = d.x * way.x + d.z * way.z, off = std::abs(d.x * way.z - d.z * way.x);
						far = off < 0.03 ? std::max(far, along) : far;
					}
				}
				double& before = last[static_cast<size_t>(i + 10)];
				far = before = std::max(far, before * 0.997);       // (it hangs from the belly, not into the lap)
				far += 0.016 + 0.05 * smooth(0.92, 0.45, y) + 0.004 * std::sin(i * 1.7 + j * 0.3) * smooth(0.98, 0.6, y);
				const double leg = smooth(0.96, 0.6, y) * 0.55, l = smooth(-0.12, 0.12, way.x * far);
				row.push_back(x.add(mid + way * far, way, i * 0.02, j * 0.027, held({{s.find("pelvis"), 1 - leg}, {s.find("thigh_l"), leg * l}, {s.find("thigh_r"), leg * (1 - l)}}), {0, 1, 0, 0}, 0.3, way.x * far));
			}
			at.push_back(row);
		}
		for (size_t j = 0; j + 1 < at.size(); ++j)
		{
			for (size_t i = 0; i + 1 < at[j].size(); ++i)
			{
				x.face(at[j][i], at[j + 1][i], at[j + 1][i + 1], CLOTH);
				x.face(at[j][i], at[j + 1][i + 1], at[j][i + 1], CLOTH);
			}
		}
		x.normals();
		return x;
	});
	// Women's.
	cloth("abaya", true, [=](Model& m) {
		const Cut c = abaya();
		return finished(drape(m, woman, c), c, CREPE);
	});
	cloth("dress", true, [=](Model& m) {
		Cut c = abaya();
		c.waist = 0.035; c.hip = 0.035; c.flare = 0.17; c.full = 1.24; c.shoulder = 0.018; c.elbow = 0.024; c.cuff = 0.016; c.chest = 0.024; c.stiff = 0.3; c.hem = 0.08;
		const Robe r = drape(m, woman, c);
		Mesh x = finished(r, c, 0);
		x.append(collar(r, m, 0.020, 0.0025, 0.03, 0));
		return x;
	});
	cloth("coat", true, [=](Model& m) {
		Cut c = abaya();
		c.waist = 0.040; c.hip = 0.045; c.flare = 0.06; c.full = 1.05; c.shoulder = 0.026; c.elbow = 0.030; c.cuff = 0.026; c.chest = 0.034; c.stiff = 0.9; c.hem = 0.20;
		const Robe r = drape(m, woman, c);
		Mesh x = finished(r, c, WOOL);
		x.append(collar(r, m, 0.030, 0.005, 0.12, 0));
		return x;
	});
	cloth("tunic", true, [=](Model& m) {
		Cut c = abaya();
		c.waist = 0.040; c.hip = 0.045; c.flare = 0.05; c.full = 1.10; c.shoulder = 0.018; c.elbow = 0.026; c.cuff = 0.018; c.chest = 0.026; c.stiff = 0.4; c.hem = 0.52;
		const Robe r = drape(m, "female_adult_01", c);
		Mesh x = finished(r, c, 0);
		x.append(collar(r, m, 0.022, 0.0025, 0.04, 0));
		return x;
	});

	// On the head. (Main: the cloth's; second: its pattern's.)
	const auto over = [&](const std::string& name, bool female, const std::string& on, const Cover& c, bool cords) {
		cloth(name, female, [=](Model& m) {
			Mesh x = covering(m, on, c);
			shaded(x);
			if (cords)
			{
				Mesh a = agal(m, 0);
				for (auto& q : a.c)
				{
					q[1] = 0.025;
				}
				x.append(a);
			}
			return x;
		});
	};
	Cover g;
	over("ghutra", false, man, g, true);
	Cover o = g;                 // (the same over a cloak or a jacket)
	o.under = 0.036;
	over("ghutra_over", false, man, o, true);
	o.weave = CHECK;
	over("shemagh_over", false, man, o, true);
	g.ends = 1;
	over("ghutra_thrown", false, man, g, true);
	g.ends = 2;
	over("ghutra_back", false, man, g, true);
	g.weave = CHECK;
	over("shemagh_back", false, man, g, true);
	g.ends = 0;
	over("shemagh", false, man, g, true);
	g.ends = 1;
	over("shemagh_thrown", false, man, g, true);
	over("shemagh_loose", false, man, g, false);      // (no cords: a farmer's or an old man's way)
	cloth("turban", false, [](Model& m) { return turban(m, 6, 0.036, 0.0, 0.16, 0, true); });
	cloth("imma", false, [](Model& m) { return turban(m, 8, 0.062, 0.018, 0.14, 0, false); });
	cloth("kufi", false, [](Model& m) { return cap(m, 0.045, 0.12, false, 0); });
	cloth("fez", false, [](Model& m) { return cap(m, 0.055, 0.135, true, 0); });
	Cover h;
	h.face = 1; h.cords = false; h.wide = 0.80; h.deep = 0.75; h.under = 0.022; h.brow = 0.046; h.weave = 0;
	over("hijab", true, woman, h, false);
	h.wide = 0.60; h.deep = 0.62;
	over("hijab_short", true, woman, h, false);
	h.wide = 0.80; h.deep = 0.70; h.ends = 1;
	over("hijab_thrown", true, woman, h, false);
	cloth("niqab", true, [=](Model& m) {
		Cover n = h;
		n.ends = 0; n.wide = 0.68; n.deep = 0.66; n.weave = CREPE;
		Mesh x = covering(m, woman, n);
		x.append(veil(m, 0));
		shaded(x);
		return x;
	});
	Cover t;
	t.corner = false; t.wide = 1.05; t.deep = 1.25; t.cell = 0.022; t.cords = false; t.wrapped = true; t.brow = 0.06; t.under = 0.042;
	over("toub", true, woman, t, false);

	// The photographed ones: heads bare and pressed for a cloth, two faces of each; hands; shoes; clothes.
	const Face first{0.002, 0.0015, 0.002, 0.003, 0.0, 0.0012, 0, 0.01, 0.002}, other{0.0055, 0.004, -0.003, -0.004, 0.003, 0.003, 0.002, -0.035, -0.004}, third{0.001, 0.003, 0.005, 0.001, 0.005, 0.0, 0.003, 0.05, 0.010};
	const std::pair<const char*, bool> avatars[] = {{"male_adult_01", false}, {"male_adult_02", false}, {"male_adult_03", false}, {"male_adult_04", false}, {"male_adult_05", false}, {"male_adult_08", false},
		{"female_adult_01", true}, {"female_adult_02", true}, {"female_adult_04", true}};
	for (const auto& [avatar, female] : avatars)
	{
		const std::string who = avatar, tag = who.substr(who.size() - 2);
		int k = 0;
		for (const Face& f : {first, other, third})
		{
			for (const bool covered : {false, true})
			{
				// (Her own hair is only seen bare-headed; the blonde curls are nobody's here.)
				if (!covered && who == "female_adult_04")
				{
					continue;
				}
				const Face face = f;
				all.push_back({"head_" + tag + (covered ? "_covered_" : "_bare_") + std::to_string(k), female, who, [=](Model& m) { return headOf(m, who, covered, face); }});
			}
			++k;
		}
		all.push_back({"above_" + tag, female, who, [=](Model& m) { return skinOf(m, who, ABOVE); }});
		if (who != "male_adult_01")
		{
			all.push_back({"below_" + tag, female, who, [=](Model& m) { return skinOf(m, who, BELOW); }});
		}
	}
	all.push_back({"under", false, man, [=](Model& m) { return skinOf(m, man, HANDS | FEET, 0.78); }});
	all.push_back({"under", true, "female_adult_01", [=](Model& m) { return skinOf(m, "female_adult_01", HANDS | FEET, 0.78); }});
	return all;
}
