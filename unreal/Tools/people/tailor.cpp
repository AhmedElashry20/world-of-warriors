// Makes the people of the cities: reads the Rocketbox avatars and clips of assets/characters, sews what
// each city wears, and writes it all where Tools/import_people.py takes it into the project.
//   tailor <assets/characters> <unreal/Import/People>
#include "acts.h"
#include "less.h"
#include "locks.h"
#include "view.h"
#include "paint.h"
#include "things.h"

#include <chrono>
#include <cstdio>
#include <mutex>

namespace
{
	struct Out
	{
		std::FILE* f;
		explicit Out(const std::string& path) : f(std::fopen(path.c_str(), "wb")) {}
		~Out() { std::fclose(f); }
		void put(int32_t v) { std::fwrite(&v, 4, 1, f); }
		void put(double v) { const float q = static_cast<float>(v); std::fwrite(&q, 4, 1, f); }
		void put(const std::string& s) { put(static_cast<int32_t>(s.size())); std::fwrite(s.data(), 1, s.size(), f); }
	};

	// Ours to Unreal's axes: x before him, y to his right, z up; centimetres.
	V3 there(const V3& p) { return V3{p.z, -p.x, p.y} * 100; }
	V3 thereWay(const V3& p) { return {p.z, -p.x, p.y}; }

	struct Made
	{
		std::string name, avatar, act;
		bool female = false;
		std::vector<Mesh> levels;
	};

	void write(Out& o, const Mesh& m)
	{
		o.put(static_cast<int32_t>(m.p.size()));
		for (size_t i = 0; i < m.p.size(); ++i)
		{
			const V3 p = there(m.p[i]), n = thereWay(m.n[i]);
			for (const double v : {p.x, p.y, p.z, n.x, n.y, n.z, m.u[i], m.v[i], m.u1[i], m.v1[i]})
			{
				o.put(v);
			}
			for (size_t k = 0; k < 4; ++k)
			{
				o.put(static_cast<int32_t>(m.hold[i].bone[k]));
			}
			for (size_t k = 0; k < 4; ++k)
			{
				o.put(m.hold[i].share[k]);
			}
			for (size_t k = 0; k < 4; ++k)
			{
				o.put(m.c[i][k]);
			}
		}
		o.put(static_cast<int32_t>(m.tri.size()));
		for (size_t t = 0; t < m.tri.size(); ++t)
		{
			// (The mirror between the two turns every face round.)
			o.put(static_cast<int32_t>(m.tri[t][0]));
			o.put(static_cast<int32_t>(m.tri[t][2]));
			o.put(static_cast<int32_t>(m.tri[t][1]));
			o.put(static_cast<int32_t>(m.slot[t]));
		}
	}

	double seconds()
	{
		static const auto start = std::chrono::steady_clock::now();
		return std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();
	}
}

int main(int count, char** args)
{
	if (count < 3)
	{
		std::fprintf(stderr, "tailor <assets/characters> <out>\n");
		return 1;
	}
	const std::string avatars = args[1], out = args[2];
	seconds();
	Model men(avatars, false), women(avatars, true);
	for (const char* a : {"male_adult_01", "male_adult_02", "male_adult_03", "male_adult_04", "male_adult_05", "male_adult_08"})
	{
		men.body(a);
	}
	for (const char* a : {"female_adult_01", "female_adult_02", "female_adult_04"})
	{
		women.body(a);
	}
	men.man("male_adult_08");
	women.man("female_adult_01");
	women.man("female_adult_02");
	std::printf("%.0f s: bodies\n", seconds());

	if (count > 4 && std::string(args[3]) == "heads")
	{
		// A quick look at the heads alone (the pictures made before are read back): <out> heads <picture.png>
		std::vector<Shown> all;
		std::vector<std::unique_ptr<Mesh>> meshes;
		std::vector<std::unique_ptr<Picture>> pictures;
		const Picture hair = tufts();
		int at = 0;
		for (const Piece& p : wardrobe())
		{
			const bool head = p.name.rfind("head", 0) == 0;
			if (!head || p.name.find(count > 5 ? args[5] : "bare") == std::string::npos)
			{
				continue;
			}
			Model& m = p.female ? women : men;
			meshes.push_back(std::make_unique<Mesh>(p.make(m)));
			marked(*meshes.back(), m.bones, true, p.female);
			const std::string tag = p.avatar.substr(p.avatar.size() - 2) + (p.female ? "f" : "m");
			auto head_ = std::make_unique<Picture>(), lash = std::make_unique<Picture>();
			readPicture(out + "/head_" + tag + ".png", *head_);
			readPicture(out + "/hair_" + tag + ".png", *lash);
			for (const double yaw : {0.45, 2.4})
			{
				Shown s;
				s.mesh = meshes.back().get();
				s.p = s.mesh->p;
				s.n = s.mesh->n;
				const V3 e = m.bones.at("eye_l");
				s.head = head_.get();
				s.hair = lash.get();
				s.tufts = &hair;
				s.beard = at % 3 == 0 ? 0.9 : at % 3 == 1 ? 0.5 : 0.0;
				const bool old = tag == "03m" || tag == "05m";
				s.hairs = old ? V3{0.36, 0.35, 0.34} : V3{0.016, 0.0115, 0.009} * (0.7 + 0.3 * (at % 4));
				s.yaw = yaw;
				s.at = V3{(at % 8) * 0.34, 1.0 - e.y - (at / 8) * 0.40 + 2.0, 0};
				s.at.x -= 1.19;
				all.push_back(s);
				++at;
			}
			pictures.push_back(std::move(head_));
			pictures.push_back(std::move(lash));
		}
		const int rows = (at + 7) / 8;
		const double middle = 3.0 - (rows - 1) * 0.20;
		writePng(args[4], look(all, {0, middle, 7}, {0, middle, 0}, 2 * std::atan(rows * 0.205 / 7) * 180 / PI, 1960, rows * 290));
		return 0;
	}
	paint(men, women, out);
	if (count > 3 && std::string(args[3]) == "pictures")
	{
		return 0;
	}
	std::printf("%.0f s: pictures\n", seconds());

	std::vector<Clip> clips[2] = {acts(men, women, false), acts(men, women, true)};
	std::vector<Made> made;
	for (int sex = 0; sex < 2; ++sex)
	{
		for (const Carried& c : things((sex ? women : men).bones, clips[sex]))
		{
			made.push_back({c.name, "", c.act, sex == 1, {c.mesh}});
		}
	}

	// The robes' skirts, swung through every clip.
	const Robe robes[2] = {plain(men, 0.021), plain(women, 0.021)};
	std::vector<std::pair<int, size_t>> all;
	for (int sex = 0; sex < 2; ++sex)
	{
		for (size_t i = 0; i < clips[sex].size(); ++i)
		{
			all.push_back({sex, i});
		}
	}
	std::mutex one;
	share(static_cast<int>(all.size()), [&](int k) {
		const auto [sex, i] = all[static_cast<size_t>(k)];
		Model& m = sex ? women : men;
		Clip& c = clips[sex][i];
		const Robe& r = robes[sex];
		// (A chair under him who sits.)
		const bool sits = c.name.rfind("sit", 0) == 0;
		Mesh seat;
		if (sits)
		{
			const V3 hip = c.frames[0][static_cast<size_t>(m.bones.find("pelvis"))] * m.bones.at("pelvis");
			const double top = hip.y - 0.115, z0 = hip.z - 0.20, z1 = hip.z + 0.26;
			const V3 corner[8] = {{-0.22, top, z0}, {0.22, top, z0}, {0.22, top, z1}, {-0.22, top, z1}, {-0.20, top - 0.10, z0}, {0.20, top - 0.10, z0}, {0.20, top - 0.10, z1 - 0.03}, {-0.20, top - 0.10, z1 - 0.03}};
			for (const V3& p : corner)
			{
				seat.add(p, {0, 1, 0}, 0, 0, {});
			}
			for (const auto& q : {std::array<int, 4>{0, 3, 2, 1}, {4, 5, 6, 7}, {0, 1, 5, 4}, {2, 3, 7, 6}, {1, 2, 6, 5}, {3, 0, 4, 7}})
			{
				seat.face(q[0], q[1], q[2], CLOTH);
				seat.face(q[0], q[2], q[3], CLOTH);
			}
			seat.normals();
		}
		const Pose still(m.bones.bones.size());
		swing(c, m.bones, m.man(sex ? "female_adult_02" : "male_adult_08"), r.raw, r.byBody, r.holds, r.sheet.x, m.stand, [&](Fall& f, int) {
			if (sits)
			{
				if (f.more.empty())
				{
					f.more.push_back(underOf(seat, [](int) { return true; }));
				}
				movedTo(f.more[0], seat, still, {});
			}
		});
		const std::lock_guard<std::mutex> lock(one);
		std::printf("%.0f s: %s %s\n", seconds(), sex ? "f" : "m", c.name.c_str());
		std::fflush(stdout);
	});

	// The clothes, the heads.
	const std::vector<Piece> pieces = wardrobe();
	std::vector<Made> sewn(pieces.size());
	share(static_cast<int>(pieces.size()), [&](int k) {
		const Piece& p = pieces[static_cast<size_t>(k)];
		Made& q = sewn[static_cast<size_t>(k)];
		q = {p.name, p.avatar, "", p.female, {p.make(p.female ? women : men)}};
		if (!p.avatar.empty())
		{
			marked(q.levels[0], (p.female ? women : men).bones, p.name.rfind("head", 0) == 0, p.female);
		}
		const std::lock_guard<std::mutex> lock(one);
		std::printf("%.0f s: %s\n", seconds(), p.name.c_str());
		std::fflush(stdout);
	});
	// How freely each corner of cloth hangs, for the wind to find (with the trim's gold in the one number: 0.56 and up is trimmed).
	for (Made& m : sewn)
	{
		const std::string& n = m.name;
		const auto is = [&](std::initializer_list<const char*> of) { return std::any_of(of.begin(), of.end(), [&](const char* w) { return n.rfind(w, 0) == 0; }); };
		const double skirt = is({"bisht", "barnous", "abaya", "toub"}) ? 1.0 : is({"thobe", "kandura", "galabiya", "jalabiya", "dress"}) ? 0.72 : is({"coat", "tunic", "apron"}) ? 0.45 : 0.0;
		const double cloth = is({"ghutra", "shemagh", "hijab", "niqab", "toub"}) ? 0.55 : is({"turban", "imma"}) ? 0.35 : 0.0;
		Mesh& x = m.levels[0];
		std::vector<uint8_t> sewnOf(x.p.size(), 0);
		for (size_t t = 0; t < x.tri.size(); ++t)
		{
			for (const int i : x.tri[t])
			{
				sewnOf[static_cast<size_t>(i)] = x.slot[t] == CLOTH;
			}
		}
		for (size_t i = 0; i < x.p.size(); ++i)
		{
			if (sewnOf[i])
			{
				const double y = x.p[i].y, free = std::max(skirt * std::pow(smooth(0.95, 0.10, y), 1.3), cloth * smooth(1.50, 1.18, y));
				x.c[i][3] = (x.c[i][3] > 0.5 ? 0.56 : 0.0) + 0.43 * clamp(free, 0, 1);
			}
		}
	}
	made.insert(made.end(), sewn.begin(), sewn.end());
	share(static_cast<int>(made.size()), [&](int k) {
		Made& m = made[static_cast<size_t>(k)];
		const size_t n = m.levels[0].tri.size();
		// (A whole person: some nine thousand triangles near, a hundred and fifty at the street's end.)
		const bool robe = n > 9000;
		if (std::find(m.levels[0].slot.begin(), m.levels[0].slot.end(), STRAND) != m.levels[0].slot.end())
		{
			// A head and its locks: these grow fewer and wider, and at the street's end are only painted.
			const Mesh bare = onlyOf(m.levels[0], false), hair = onlyOf(m.levels[0], true);
			const double whole = static_cast<double>(bare.tri.size());
			for (const auto& [part, left] : {std::pair<double, double>{0.45, 0.30}, {0.14, 0.09}, {0.040, 0.0}})
			{
				Mesh l = fewer(bare, std::max<size_t>(24, static_cast<size_t>(whole * part)));
				if (left > 0)
				{
					l.append(fewerLocks(hair, left));
				}
				m.levels.push_back(l);
			}
			return;
		}
		m.levels[0] = robe ? fewer(m.levels[0], 8000) : m.levels[0];
		const double near = static_cast<double>(m.levels[0].tri.size());
		for (const double part : {0.34, 0.10, 0.030})
		{
			m.levels.push_back(fewer(m.levels[0], std::max<size_t>(24, static_cast<size_t>(near * part))));
		}
	});

	// Every bone in every frame: its turn, and where it takes the ground's middle.
	Out o(out + "/people.bin");
	o.put(std::string("WOWP1"));
	std::vector<Pose> frames;
	o.put(static_cast<int32_t>(all.size()));
	std::vector<double> texels;
	for (const auto& [sex, i] : all)
	{
		const Clip& c = clips[sex][i];
		const Skeleton& s = (sex ? women : men).bones;
		const double time = static_cast<double>(c.frames.size() - 1) / 30;
		const bool quick = c.pace > 0;
		const int n = std::max(2, static_cast<int>(std::lround(time * (quick ? 30 : 15))));
		o.put(c.name);
		o.put(static_cast<int32_t>(sex));
		o.put(static_cast<int32_t>(frames.size()));
		o.put(static_cast<int32_t>(n));
		o.put(time);
		o.put(c.pace);
		// (One more than the clip has: its first again, so that going round needs no thought.)
		for (int k = 0; k <= n; ++k)
		{
			const double at = clamp(time * 30 * k / n, 0, static_cast<double>(c.frames.size()) - 1.0001);
			const size_t f = static_cast<size_t>(at);
			frames.push_back(between(s, c.frames[f], c.frames[f + 1], at - static_cast<double>(f)));
		}
	}
	o.put(static_cast<int32_t>(men.bones.bones.size()));
	o.put(static_cast<int32_t>(frames.size()));
	for (const Pose& p : frames)
	{
		for (const M34& m : p)
		{
			const Q q = turnOf(m);
			// (Mirrored with everything else.)
			const V3 v = -thereWay({q.x, q.y, q.z}), t = there(m.o);
			for (const double x : {v.x, v.y, v.z, q.w, t.x, t.y, t.z})
			{
				o.put(x);
			}
		}
	}
	// Where a hand, a seat and the eyes are, for whoever places them.
	o.put(static_cast<int32_t>(made.size()));
	size_t triangles = 0;
	for (const Made& m : made)
	{
		o.put(m.name);
		o.put(m.avatar.empty() ? std::string() : m.avatar.substr(m.avatar.size() - 2) + (m.female ? "f" : "m"));
		o.put(m.act);
		o.put(static_cast<int32_t>(m.female ? 1 : 0));
		o.put(static_cast<int32_t>(m.levels.size()));
		for (const Mesh& l : m.levels)
		{
			write(o, l);
		}
		triangles += m.levels[0].tri.size();
	}
	std::printf("%.0f s: %zu pieces, %zu triangles, %zu clips, %zu frames\n", seconds(), made.size(), triangles, all.size(), frames.size());
	return 0;
}
