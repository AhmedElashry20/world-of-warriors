#include "heads.h"
#include "locks.h"

namespace
{
	Hold allOf(int bone)
	{
		Hold h;
		h.bone[0] = bone;
		return h;
	}

	// Rows of corners joined into cloth; `keep` leaves cells out. Round: the last column joins the first.
	void weave(Mesh& m, const std::vector<std::vector<int>>& at, const std::function<bool(int, int)>& keep = {})
	{
		for (size_t j = 0; j + 1 < at.size(); ++j)
		{
			for (size_t i = 0; i + 1 < at[j].size(); ++i)
			{
				if (!keep || keep(static_cast<int>(j), static_cast<int>(i)))
				{
					m.face(at[j][i], at[j + 1][i], at[j + 1][i + 1], CLOTH);
					m.face(at[j][i], at[j + 1][i + 1], at[j][i + 1], CLOTH);
				}
			}
		}
	}

	// A ball the shape of the skull (for cloth to lie on), held by the head.
	Mesh ball(const Skeleton& s, double off, double low)
	{
		const Skull k = skullOf(s);
		Mesh m;
		std::vector<std::vector<int>> at;
		for (int j = 0; j <= 14; ++j)
		{
			std::vector<int> row;
			const double e = mix(PI / 2, -low, j / 14.0);
			for (int i = 0; i <= 28; ++i)
			{
				const double a = 2 * PI * i / 28;
				const V3 way{std::sin(a) * std::cos(e), std::sin(e), std::cos(a) * std::cos(e)};
				row.push_back(m.add(k.on(way, off), way, 0, 0, allOf(s.find("head"))));
			}
			at.push_back(row);
		}
		weave(m, at);
		m.normals();
		// (Outward: cloth is pushed the way the faces look.)
		for (size_t t = 0; t < m.tri.size(); ++t)
		{
			const V3 a = m.p[static_cast<size_t>(m.tri[t][0])], b = m.p[static_cast<size_t>(m.tri[t][1])], c = m.p[static_cast<size_t>(m.tri[t][2])];
			if (dot(cross(b - a, c - a), a - k.middle) < 0)
			{
				std::swap(m.tri[t][1], m.tri[t][2]);
			}
		}
		m.normals();
		return m;
	}

	void linked(Sheet& s, double soft)
	{
		std::map<std::pair<int, int>, std::array<int, 2>> edge;
		for (const auto& t : s.tri)
		{
			for (size_t i = 0; i < 3; ++i)
			{
				const int a = t[i], b = t[(i + 1) % 3];
				const auto [it, fresh] = edge.try_emplace({std::min(a, b), std::max(a, b)}, std::array<int, 2>{t[(i + 2) % 3], -1});
				if (!fresh)
				{
					it->second[1] = t[(i + 2) % 3];
				}
			}
		}
		const auto rest = [&](int a, int b) { return std::hypot(s.u[static_cast<size_t>(a)] - s.u[static_cast<size_t>(b)], s.v[static_cast<size_t>(a)] - s.v[static_cast<size_t>(b)]); };
		for (const auto& [e, o] : edge)
		{
			s.links.push_back({e.first, e.second, rest(e.first, e.second), 0});
			if (o[1] >= 0)
			{
				s.links.push_back({o[0], o[1], rest(o[0], o[1]), soft});
			}
		}
		Dice d(3);
		for (size_t i = s.links.size(); i > 1; --i)
		{
			std::swap(s.links[i - 1], s.links[static_cast<size_t>(d.next() * static_cast<double>(i)) % i]);
		}
	}
}

V3 Skull::on(const V3& way, double off) const
{
	// (Fuller than an egg towards the crown.)
	const V3 d = unit(way);
	const double e = 2.35;
	const double r = std::pow(std::pow(std::abs(d.x) / half.x, e) + std::pow(std::abs(d.y) / half.y, e) + std::pow(std::abs(d.z) / half.z, e), -1 / e);
	return middle + d * (r + off);
}

double Skull::outside(const V3& p) const
{
	return len(p - middle) - len(on(p - middle, 0) - middle);
}

V3 Skull::pushed(const V3& p, double off) const
{
	return on(p - middle, off);
}

Skull skullOf(const Skeleton& s)
{
	const V3 e = s.at("eye_l");
	return s.female ? Skull{{0, e.y + 0.018, e.z - 0.074}, {0.076, 0.103, 0.103}} : Skull{{0, e.y + 0.020, e.z - 0.074}, {0.080, 0.106, 0.107}};
}

Mesh headOf(Model& m, const std::string& avatar, bool covered, const Face& f, const Style& how, bool locked, uint64_t seed)
{
	const Body& b = m.body(avatar);
	const Skull k = skullOf(m.bones);
	const V3 e = m.bones.at("eye_l");
	Mesh out;
	std::vector<int> mine(b.mesh.p.size(), -1);
	std::vector<uint8_t> hairy;
	// (Its pieces, by what hangs together: a tail of hair behind is one of its own, and is left out.)
	std::map<std::array<int64_t, 3>, int> one;
	std::vector<int> root(b.mesh.p.size());
	const auto top = [&](int i) { while (root[static_cast<size_t>(i)] != i) { i = root[static_cast<size_t>(i)] = root[static_cast<size_t>(root[static_cast<size_t>(i)])]; } return i; };
	for (size_t i = 0; i < root.size(); ++i)
	{
		const V3& p = b.mesh.p[i];
		root[i] = one.try_emplace({std::llround(p.x * 1e4), std::llround(p.y * 1e4), std::llround(p.z * 1e4)}, static_cast<int>(i)).first->second;
	}
	std::map<int, std::array<double, 4>> piece;
	for (int pass = 0; pass < 2; ++pass)
	{
		for (size_t t = 0; t < b.mesh.tri.size(); ++t)
		{
			if (b.mesh.slot[t] != HEAD)
			{
				continue;
			}
			const auto& q = b.mesh.tri[t];
			if (pass == 0)
			{
				root[static_cast<size_t>(top(q[1]))] = top(q[0]);
				root[static_cast<size_t>(top(q[2]))] = top(q[0]);
				continue;
			}
			auto& w = piece[top(q[0])];
			for (const int i : q)
			{
				w[0] += b.mesh.p[static_cast<size_t>(i)].y - e.y;
				w[1] += b.mesh.p[static_cast<size_t>(i)].z - e.z;
				w[2] += 1;
			}
		}
	}
	for (size_t t = 0; t < b.mesh.tri.size(); ++t)
	{
		const uint8_t slot = b.mesh.slot[t];
		if (slot == BODY)
		{
			continue;
		}
		if (slot == HEAD)
		{
			const auto& w = piece[top(b.mesh.tri[t][0])];
			if (w[1] / w[2] < -0.13)
			{
				continue;
			}
		}
		if (slot == HEAD && (m.bones.female || avatar == "male_adult_02"))
		{
			bool tail = true;
			for (const int i : b.mesh.tri[t])
			{
				const V3& p = b.mesh.p[static_cast<size_t>(i)];
				tail = tail && p.y < e.y - 0.055 && p.z < e.z - 0.125 - 0.8 * std::max(0.0, e.y - 0.125 - p.y);
			}
			if (tail)
			{
				continue;
			}
		}
		if (slot == HAIR)
		{
			// Lashes and brows only: before the eyes, and not above them.
			bool face = true;
			for (const int i : b.mesh.tri[t])
			{
				const V3& p = b.mesh.p[static_cast<size_t>(i)];
				face = face && p.y < e.y + 0.034 && p.z > e.z - 0.03 && std::abs(p.x) < 0.075;
			}
			if (!face)
			{
				continue;
			}
		}
		int q[3];
		for (size_t i = 0; i < 3; ++i)
		{
			const size_t v = static_cast<size_t>(b.mesh.tri[t][i]);
			if (mine[v] < 0)
			{
				mine[v] = out.add(b.mesh.p[v], b.mesh.n[v], b.mesh.u[v], b.mesh.v[v], b.mesh.hold[v]);
				hairy.push_back(slot == HAIR);
			}
			q[i] = mine[v];
		}
		out.face(q[0], q[1], q[2], slot);
	}
	// What the photograph shows as hair about a corner, 0..1: the ears are kept, the curls round them are not.
	const auto dark = [&](size_t i) {
		double sum = 0;
		for (int q = 0; q < 9; ++q)
		{
			const auto c = b.head.see(out.u[i] + (q % 3 - 1) * 0.008, out.v[i] + (q / 3 - 1) * 0.008);
			sum += (c[0] * 0.30 + c[1] * 0.59 + c[2] * 0.11) / 255 / 9;
		}
		return sum;
	};
	double cheek = 0, cheeks = 0;
	for (size_t i = 0; i < out.p.size(); ++i)
	{
		const V3 r{out.p[i].x, out.p[i].y - e.y, out.p[i].z - e.z};
		if (!hairy[i] && r.z > 0 && r.y > -0.055 && r.y < -0.02 && std::abs(r.x) > 0.025 && std::abs(r.x) < 0.055)
		{
			cheek += dark(i);
			++cheeks;
		}
	}
	cheek /= std::max(cheeks, 1.0);
	const auto bump = [](double d, double r) { const double t = d / r; return t < 1 ? (1 - t * t) * (1 - t * t) : 0.0; };
	for (size_t i = 0; i < out.p.size(); ++i)
	{
		V3& p = out.p[i];
		const V3 r{p.x, p.y - e.y, p.z - e.z};
		if (r.z > -0.05 && r.y > -0.16)
		{
			// The face's own differences, each about its place.
			const double sx = p.x < 0 ? -1 : 1;
			const double tip = bump(std::hypot(std::hypot(r.x, r.y + 0.040), (r.z - 0.052) * 0.6), 0.034);
			const double top = bump(std::hypot(std::hypot(r.x * 1.4, r.y + 0.012), (r.z - 0.045) * 0.6), 0.030);
			p.z += f.nose * tip + f.bridge * top;
			p.y -= f.nose * 0.35 * tip;
			p.x += sx * std::abs(f.nose) * 0.25 * bump(std::hypot(std::hypot(std::abs(r.x) - 0.014, r.y + 0.045), r.z - 0.045), 0.02);
			p.z += f.brow * bump(std::hypot(std::max(0.0, std::abs(r.x) - 0.035), r.y - 0.018), 0.022) * smooth(0, 0.02, r.z);
			p.z += f.lips * bump(std::hypot(r.x * 0.8, r.y + 0.072), 0.022) * smooth(0.01, 0.03, r.z);
			p.z += f.chin * bump(std::hypot(std::hypot(r.x, r.y + 0.105), r.z - 0.035), 0.035);
			p.y -= std::abs(f.chin) * 0.4 * bump(std::hypot(std::hypot(r.x, r.y + 0.105), r.z - 0.035), 0.035);
			p.x += sx * f.jaw * bump(std::hypot(std::hypot(std::abs(r.x) - 0.055, r.y + 0.075), r.z + 0.01), 0.05);
			p.x += sx * f.cheek * bump(std::hypot(std::hypot(std::abs(r.x) - 0.052, r.y + 0.028), r.z - 0.02), 0.036);
			const double soft = bump(std::hypot(std::hypot(std::abs(r.x) - 0.035, r.y + 0.10), r.z + 0.005), 0.06);
			p.x += sx * f.full * soft * 0.6;
			p.y -= f.full * soft * 0.8;
			p.z += f.full * soft * 0.3;
		}
		if (r.y > -0.13)
		{
			p.x *= 1 + f.wide * smooth(-0.13, -0.08, r.y);
		}
		if (!hairy[i])
		{
			// The hair pressed to the skull, behind the brow's line and above the ears.
			// (Beside the ears it bulges lowest: there from just over them.)
			const double back = std::max({smooth(0.030, 0.050, r.y), smooth(0.020, 0.028, r.y) * smooth(0.010, -0.010, r.z), smooth(-0.095, -0.115, r.z) * smooth(-0.10, -0.05, r.y)});
			const double off = k.outside(p);
			// (Over the brow by degrees: pressed at once it made a step there.)
			const double least = 0.002 + 0.006 * smooth(-0.02, 0.01, r.z) * smooth(0.085, 0.040, r.y);
			if (back > 0 && off > least)
			{
				p = mix(p, k.pushed(p, least), back);
			}
			// (And what hangs down the neck, pressed to it.)
			const V3 a = m.bones.at("neck"), d = unit(m.bones.at("head") - a), q = p - a, away = q - d * dot(q, d);
			const double thick = 0.055 + 0.035 * smooth(-0.13, -0.21, r.y);
			const double low = smooth(-0.045, -0.075, r.y) * smooth(-0.07, -0.10, r.z) * smooth(0.0, 0.02, len(away) - thick);
			p -= unit(away) * ((len(away) - thick) * low * smooth(-0.24, -0.19, r.y));
			const double still = k.outside(p);
			const bool ear = r.y > -0.065 && r.y < 0.035 && r.z < -0.03;
			if (r.y > -0.03 && r.y < 0.05 && r.z < 0.005 && still > 0.003)
			{
				// (What stood out of curls over the ears.)
				p = mix(p, k.pushed(p, 0.003), smooth(0.62, 0.48, dark(i) / cheek));
			}
			if (covered && ear && still > 0.004)
			{
				p = k.pushed(p, 0.004 + 0.2 * (std::min(still, 0.02) - 0.004));      // (flat under the cloth: a tip came through it)
			}
		}
	}
	if (m.bones.female || avatar == "male_adult_02")
	{
		// Under long hair the photographed one has no neck behind: given one, of the skin beside it.
		const auto nearest = [&](const V3& p, bool skin) {
			size_t best = 0;
			double least = 1e9;
			for (size_t i = 0; i < b.mesh.p.size(); ++i)
			{
				const V3 d = b.mesh.p[i] - p;
				const double far = dot(d, d);
				if (far < least && (!skin || (b.mesh.p[i].z > e.z - 0.085 && b.mesh.p[i].z < e.z - 0.03)))
				{
					least = far;
					best = i;
				}
			}
			return best;
		};
		const size_t side = nearest(e + V3{0.02, -0.150, -0.06}, true);
		const V3 a = m.bones.at("neck"), up = unit(m.bones.at("head") - a);
		int last[13];
		for (int j = 0; j <= 7; ++j)
		{
			const double y = mix(-0.040, -0.205, j / 7.0);
			const V3 mid = a + up * ((e.y + y - a.y) / up.y);
			int now[13];
			for (int i = 0; i <= 12; ++i)
			{
				const double w = mix(-0.50 * PI, 0.50 * PI, i / 12.0);
				const V3 way{std::sin(w), 0, -std::cos(w)};
				const double wide = 0.0515 + 0.034 * std::pow(smooth(-0.14, -0.26, y), 1.4) * (0.35 + 0.65 * std::abs(way.x)) + 0.008 * smooth(-0.08, -0.04, y);
				const V3 p = mid + way * wide;
				now[i] = out.add(p, unit(way + V3{0, 0.35 * smooth(-0.15, -0.22, y), 0}), b.mesh.u[side], b.mesh.v[side], b.mesh.hold[nearest(p, false)]);
				hairy.push_back(1);
			}
			for (int i = 0; j > 0 && i < 12; ++i)
			{
				out.face(last[i], now[i + 1], now[i], HEAD);
				out.face(last[i], last[i + 1], now[i + 1], HEAD);
			}
			std::copy(std::begin(now), std::end(now), std::begin(last));
		}
	}
	// (Locks go on skin that knows which way it looks now.)
	const std::vector<V3> before = out.n;
	out.normals(HEAD);
	for (size_t i = 0; i < out.p.size(); ++i)
	{
		const V3 r{out.p[i].x, out.p[i].y - e.y, out.p[i].z - e.z};
		// The face keeps the normals it was photographed with; the scalp is round.
		out.n[i] = hairy[i] ? before[i] : unit(mix(before[i], out.n[i], std::max(smooth(0.03, 0.05, r.y), smooth(-0.03, -0.06, r.z))));
		out.c[i][1] = hairy[i] ? 1 : grows(r, m.bones.female, how);
	}
	Style worn = how;
	if (!locked)
	{
		// (Under a cap one still sees it round the ears and at the nape; a cloth lies over it.)
		worn.cards = m.bones.female ? 0 : 520;
		worn.way = Style::CROWN;
		worn.top = worn.side = 0.0075;
		worn.lift = 0.40;
		worn.bald = 1;
	}
	locks(out, m.bones, worn, !m.bones.female, seed);
	return out;
}

Mesh skinOf(Model& m, const std::string& avatar, int shows, double thin)
{
	const Body& b = m.body(avatar);
	const Skeleton& s = m.bones;
	// The picture's islands: each is one piece of what he wears.
	std::vector<int> root(b.mesh.p.size());
	for (size_t i = 0; i < root.size(); ++i)
	{
		root[i] = static_cast<int>(i);
	}
	const auto top = [&](int i) { while (root[static_cast<size_t>(i)] != i) { i = root[static_cast<size_t>(i)] = root[static_cast<size_t>(root[static_cast<size_t>(i)])]; } return i; };
	std::map<std::array<int64_t, 5>, int> one;
	for (size_t i = 0; i < b.mesh.p.size(); ++i)
	{
		const V3& p = b.mesh.p[i];
		const auto [it, fresh] = one.try_emplace({std::llround(p.x * 1e4), std::llround(p.y * 1e4), std::llround(p.z * 1e4), std::llround(b.mesh.u[i] * 1e4), std::llround(b.mesh.v[i] * 1e4)}, static_cast<int>(i));
		root[static_cast<size_t>(top(static_cast<int>(i)))] = top(it->second);
	}
	struct Piece { double high = 0, area = 0; };
	std::map<int, Piece> pieces;
	for (int pass = 0; pass < 2; ++pass)
	{
		for (size_t t = 0; t < b.mesh.tri.size(); ++t)
		{
			if (b.mesh.slot[t] == BODY)
			{
				const auto& q = b.mesh.tri[t];
				if (pass == 0)
				{
					root[static_cast<size_t>(top(q[1]))] = top(q[0]);
					root[static_cast<size_t>(top(q[2]))] = top(q[0]);
				}
				else
				{
					const V3 a0 = b.mesh.p[static_cast<size_t>(q[0])], a1 = b.mesh.p[static_cast<size_t>(q[1])], a2 = b.mesh.p[static_cast<size_t>(q[2])];
					const double area = len(cross(a1 - a0, a2 - a0));
					Piece& p = pieces[top(q[0])];
					p.high += (a0.y + a1.y + a2.y) / 3 * area;
					p.area += area;
				}
			}
		}
	}
	Mesh out;
	std::vector<int> mine(b.mesh.p.size(), -1);
	for (size_t t = 0; t < b.mesh.tri.size(); ++t)
	{
		if (b.mesh.slot[t] != BODY)
		{
			continue;
		}
		const Piece& piece = pieces[top(b.mesh.tri[t][0])];
		// (A jacket's lining hangs about the hips: no part of the trousers.)
		const bool above = piece.high / std::max(piece.area, 1e-9) > (avatar == "male_adult_03" ? 0.72 : 0.90);
		double hand = 0, foot = 0;
		for (const int i : b.mesh.tri[t])
		{
			const Hold& h = b.mesh.hold[static_cast<size_t>(i)];
			for (size_t k = 0; k < 4; ++k)
			{
				hand += s.under(h.bone[k], "hand_l") || s.under(h.bone[k], "hand_r") ? h.share[k] / 3 : 0;
				foot += b.mesh.p[static_cast<size_t>(i)].y < 0.42 && k == 0 ? 1.0 / 3 : 0;
			}
		}
		if (!((shows & ALL) || ((shows & ABOVE) && above) || ((shows & BELOW) && !above) || ((shows & HANDS) && hand > 0.12) || ((shows & FEET) && foot > 0.9)))
		{
			continue;
		}
		int q[3];
		for (size_t i = 0; i < 3; ++i)
		{
			const size_t v = static_cast<size_t>(b.mesh.tri[t][i]);
			if (mine[v] < 0)
			{
				mine[v] = out.add(b.mesh.p[v], b.mesh.n[v], b.mesh.u[v], b.mesh.v[v], b.mesh.hold[v]);
			}
			q[i] = mine[v];
		}
		out.face(q[0], q[1], q[2], BODY);
	}
	if ((shows & BELOW) && !(shows & ALL))
	{
		// The trousers go on up under the shirt: arms lifted, one saw the street between the two.
		std::map<std::pair<std::array<int64_t, 3>, std::array<int64_t, 3>>, std::array<int, 4>> edge;  // (its ends, how many faces have it, the last corner of one)
		const auto place = [&](int i) { const V3& p = out.p[static_cast<size_t>(i)]; return std::array<int64_t, 3>{std::llround(p.x * 1e4), std::llround(p.y * 1e4), std::llround(p.z * 1e4)}; };
		const Mesh was = out;
		for (const auto& t : was.tri)
		{
			for (size_t i = 0; i < 3; ++i)
			{
				const int a = t[i], c = t[(i + 1) % 3];
				const auto x = place(a), y = place(c);
				auto& e = edge.try_emplace({std::min(x, y), std::max(x, y)}, std::array<int, 4>{a, c, 0, t[(i + 2) % 3]}).first->second;
				++e[2];
			}
		}
		// (Whose bones carry the body at a place, and where the plain cloth of the trousers is in the photograph.)
		const auto nearest = [&](const Mesh& of, const V3& p, double low, double high) {
			size_t best = 0;
			double least = 1e9;
			for (size_t i = 0; i < of.p.size(); ++i)
			{
				const V3 d = of.p[i] - p;
				const double far = dot(d, d);
				if (far < least && of.p[i].y > low && of.p[i].y < high && std::abs(of.p[i].x) < 0.24)
				{
					least = far;
					best = i;
				}
			}
			return best;
		};
		std::map<int, std::array<int, 3>> up;
		std::map<int, std::array<double, 3>> down;  // how the photograph runs on, a metre down from the rim, and of how many faces
		const V3 hip = s.at("pelvis");
		// (One man's shirt hung over his hips: his trousers end so low that what is added shows under a short jumper. It
		// goes on flush from the cloth there, where the others' step in, out of sight.)
		double rim = 0, rims = 0;
		for (const auto& [key, e] : edge)
		{
			if (e[2] == 1 && was.p[static_cast<size_t>(e[0])].y > hip.y - 0.30)
			{
				rim += was.p[static_cast<size_t>(e[0])].y - hip.y;
				++rims;
			}
		}
		const bool low = rims > 0 && rim / rims < -0.03;
		const double steps[3] = {low ? 0.0 : 0.006, low ? 0.004 : 0.028, low ? 0.030 : 0.036};
		for (const auto& [key, e] : edge)
		{
			// (Straight down from the rim's edge, within the face under it.)
			const size_t a = static_cast<size_t>(e[0]), c = static_cast<size_t>(e[1]), o = static_cast<size_t>(e[3]);
			const V3 ac = was.p[c] - was.p[a], ao = was.p[o] - was.p[a], n = cross(ac, ao);
			const double all = dot(n, n);
			if (e[2] != 1 || all < 1e-14)
			{
				continue;
			}
			const V3 way = V3{0, -1, 0} - n * (-n.y / all);
			const double k = dot(cross(way, ao), n) / all, m2 = dot(cross(ac, way), n) / all;
			const double du = k * (was.u[c] - was.u[a]) + m2 * (was.u[o] - was.u[a]), dv = k * (was.v[c] - was.v[a]) + m2 * (was.v[o] - was.v[a]);
			for (const int i : {e[0], e[1]})
			{
				auto& d = down[i];
				d[0] += du;
				d[1] += dv;
				++d[2];
			}
		}
		for (const auto& [key, e] : edge)
		{
			if (e[2] != 1 || was.p[static_cast<size_t>(e[0])].y < hip.y - 0.30 || was.p[static_cast<size_t>(e[1])].y < hip.y - 0.30)
			{
				continue;
			}
			for (const int i : {e[0], e[1]})
			{
				if (up.count(i))
				{
					continue;
				}
				const V3 p = was.p[static_cast<size_t>(i)], in = unit(V3{-p.x, 0, hip.z - p.z});
				const size_t cloth = nearest(was, p - V3{0, 0.09, 0} + in * -0.01, p.y - 0.14, p.y - 0.05);
				std::array<int, 3> column{};
				const double tall = std::max(0.13, hip.y + 0.16 - p.y), rise[3] = {low ? 0.0 : -0.012, 0.40 * tall, tall};
				for (size_t j = 0; j < 3; ++j)
				{
					const V3 at = p + V3{0, rise[j], 0} + in * steps[j];
					const size_t body = nearest(b.mesh, at, at.y - 0.05, at.y + 0.05);
					if (low)
					{
						// (The same cloth over again, mirrored at the rim: no seam there, and its threads as large.)
						const auto& d = down[i];
						const double by = std::abs(rise[j]) / std::max(d[2], 1.0);
						const size_t k = static_cast<size_t>(i);
						column[j] = out.add(at, was.n[k], was.u[k] + d[0] * by, was.v[k] + d[1] * by, b.mesh.hold[body]);
						continue;
					}
					column[j] = out.add(at, -in, was.u[cloth], was.v[cloth] + (was.v[cloth] < 0.5 ? 0.004 : -0.004) * static_cast<double>(j), b.mesh.hold[body]);
				}
				up[i] = column;
			}
			for (size_t j = 0; j < 2; ++j)
			{
				out.face(up[e[0]][j], up[e[1]][j + 1], up[e[1]][j], BODY);
				out.face(up[e[0]][j], up[e[0]][j + 1], up[e[1]][j + 1], BODY);
			}
		}
	}
	if (thin < 1)
	{
		// (Legs under a robe a little thinner: they must not come through it.)
		for (V3& p : out.p)
		{
			if (p.y > 0.08 && p.y < 0.45)
			{
				const std::string side = p.x > 0 ? "_l" : "_r";
				const V3 a = s.at("calf" + side), c = s.at("foot" + side);
				const V3 o = mix(a, c, clamp((a.y - p.y) / (a.y - c.y), 0, 1));
				const double k = mix(1, thin, smooth(0.08, 0.16, p.y));
				p.x = o.x + (p.x - o.x) * k;
				p.z = o.z + (p.z - o.z) * k;
			}
		}
	}
	return out;
}

Mesh covering(Model& m, const std::string& on, const Cover& w)
{
	const Skeleton& s = m.bones;
	const Skull k = skullOf(s);
	const Mesh skull = ball(s, 0.006, 0.9);
	const V3 e = s.at("eye_l");
	Sheet c;
	const double g = w.cell;
	const int half = static_cast<int>(w.wide / g), n = static_cast<int>(w.deep / g);
	const auto reach = [&](int j) { return w.corner ? half - static_cast<int>(static_cast<double>(j) * half / n) : half; };
	std::map<std::pair<int, int>, int> at;
	for (int j = 0; j <= n; ++j)
	{
		for (int i = -reach(j); i <= reach(j); ++i)
		{
			at[{i, j}] = static_cast<int>(c.x.size());
			c.u.push_back(i * g);
			c.v.push_back(j * g);
			// (Laid over the head like a saddle to begin with: it finds its own way down.)
			const double x = std::abs(i * g), z = j * g, sx = i < 0 ? -1 : 1;
			const double top = k.middle.y + k.half.y + 0.012, back = k.middle.z - k.half.z - 0.012, front = k.middle.z + k.half.z;
			const double far = std::max(0.0, z - (front - back));
			c.x.push_back({sx * (x < 0.13 ? x : 0.13 + (x - 0.13) * 0.45), top - std::max(0.0, x - 0.13) * 0.85 - far * 0.88, std::max(back, front - z) - far * 0.35});
			c.free.push_back(1);
			c.edge.push_back(j == 0 || std::abs(i) == reach(j) ? 1 : 0);
			c.part.push_back(0);
		}
	}
	for (const auto& [ij, a] : at)
	{
		const auto [i, j] = ij;
		const auto r = at.find({i + 1, j}), u = at.find({i, j + 1}), ru = at.find({i + 1, j + 1});
		if (r != at.end() && u != at.end())
		{
			c.tri.push_back({a, u->second, r->second});
		}
		if (r != at.end() && u != at.end() && ru != at.end())
		{
			c.tri.push_back({r->second, u->second, ru->second});
		}
		if (r != at.end() && u == at.end() && ru != at.end())
		{
			c.tri.push_back({a, ru->second, r->second});
		}
	}
	linked(c, w.stiff);
	c.shape = c.was = c.x;
	c.off = 0.004;
	// The brow's edge is held where it is worn: over the brow only, or on round the cheeks to under the chin.
	const double fw = s.female ? 0.070 : 0.074;
	const std::vector<V3> face = {{0, w.brow, 0.022}, {fw * 0.55, w.brow - 0.004, 0.008}, {fw * 0.92, w.brow - 0.024, -0.024}, {fw, 0.0, -0.040}, {fw * 0.98, -0.030, -0.042}, {fw * 0.86, -0.066, -0.034}, {fw * 0.58, -0.098, -0.018}, {fw * 0.25, -0.118, -0.004}, {0.004, -0.128, 0.000}, {0.004, -0.196, 0.004}};
	double round = 0;
	for (size_t i = 0; i + 1 < face.size(); ++i)
	{
		round += len(face[i + 1] - face[i]);
	}
	const double held0 = w.face > 0 ? round * w.face : 0.095;
	std::vector<V3> hem(c.x.size());
	for (size_t i = 0; i < c.x.size(); ++i)
	{
		if (c.v[i] < g * 0.5 && std::abs(c.u[i]) < held0 + g * 0.5)
		{
			c.free[i] = 0;
			if (w.face > 0)
			{
				double far = std::abs(c.u[i]);
				size_t q = 0;
				while (q + 2 < face.size() && far > len(face[q + 1] - face[q]))
				{
					far -= len(face[q + 1] - face[q]);
					++q;
				}
				V3 p = mix(face[q], face[q + 1], clamp(far / len(face[q + 1] - face[q]), 0, 1));
				p.x *= c.u[i] < 0 ? -1 : 1;
				hem[i] = e + p + V3{-e.x, 0, 0} + unit(V3{p.x, std::max(p.y, -0.1) + 0.03, 0.02}) * 0.004;
			}
			else
			{
				const double a = c.u[i] / 0.094;
				V3 way{std::sin(a), 0, std::cos(a)};
				way.y = (e.y + w.brow - k.middle.y) / 0.105;
				hem[i] = k.on(way, 0.011);
				hem[i].y = e.y + w.brow + 0.004 * std::cos(a * 2);
			}
		}
	}
	if (!w.corner)
	{
		// (A long cloth would slide off behind: it lies fast along the crown.)
		for (size_t i = 0; i < c.x.size(); ++i)
		{
			if (std::abs(c.u[i]) < 0.055 && c.v[i] >= g * 0.5 && c.v[i] < 0.20)
			{
				c.free[i] = 0;
				const double a = mix(0.45, 2.1, c.v[i] / 0.20);
				hem[i] = k.on({c.u[i] / 0.12, std::sin(a), std::cos(a)}, 0.010);
			}
		}
	}
	c.ropes();
	Under head = underOf(skull, [](int) { return true; }), body = underOf(m.man(on), [](int) { return true; });
	for (int i = 0; i < 2; ++i)
	{
		movedTo(head, skull, m.stand, {});
		movedTo(body, m.man(on), m.stand, {});
	}
	std::fill(body.gap.begin(), body.gap.end(), w.under);
	const std::vector<V3> start = c.x;
	const M34 headAt = m.stand[static_cast<size_t>(s.find("head"))];
	for (V3& x : c.x)
	{
		x = headAt * x;
	}
	c.was = c.x;
	const int all = w.ends > 0 || w.wrapped ? 130 : 95;
	const V3 chest = m.stand[static_cast<size_t>(s.find("spine_3"))] * s.at("spine_3");
	const double from = w.corner ? 0.42 : 0.55;
	for (int f = 0; f < all; ++f)
	{
		const double t = smooth(0, 14, f);
		for (size_t i = 0; i < c.x.size(); ++i)
		{
			if (c.free[i] <= 0 && f < 82)
			{
				c.x[i] = c.was[i] = headAt * mix(start[i], hem[i], t);
			}
		}
		if (w.ends > 0 && f >= 45 && f < 78)
		{
			// One end (or both) lifted and laid over a shoulder.
			for (size_t i = 0; i < c.x.size(); ++i)
			{
				const double u = c.u[i];
				if ((u > from || (w.ends == 2 && u < -from)) && c.v[i] < 0.34)
				{
					const double way = u > 0 ? 1.0 : -1.0;
					const double far = clamp((std::abs(u) - from) / (w.wide - from), 0, 1), q = smooth(45, 76, f);
					// Under the chin and up over the far shoulder; or straight back over its own.
					const V3 goal = w.ends == 2 ? chest + V3{way * mix(0.13, 0.15, far), mix(0.17, 0.02, far) - c.v[i] * 0.3, mix(-0.02, -0.17, far)}
						: chest + V3{mix(0.03, -0.19, far), mix(0.095, 0.115, std::sin(far * PI)) - c.v[i] * 0.55, mix(0.165, -0.13, far)};
					const V3 lift{way * 0.05, 0.05 * std::sin(q * PI), w.ends == 2 ? 0 : 0.09 * std::sin(q * PI)};
					c.x[i] = c.was[i] = mix(c.x[i], goal + lift, 0.03 + 0.22 * q);
				}
			}
		}
		if (w.wrapped && f >= 45 && f < 82)
		{
			// Her left side of it drawn round before her and up over the other shoulder.
			const double q = smooth(45, 80, f);
			for (size_t i = 0; i < c.x.size(); ++i)
			{
				const double far = clamp((c.u[i] - 0.30) / (w.wide - 0.30), 0, 1);
				if (far > 0 && c.v[i] < 0.95)
				{
					const double a = mix(0.9, -2.4, far), down = c.v[i];
					const double high = mix(-0.02, 0.16, smooth(0.1, 0.75, far)) - down * mix(0.95, 0.6, far);
					const V3 goal = chest + V3{std::sin(a) * (0.20 + 0.03 * q), high, std::cos(a) * 0.17 + 0.02};
					c.x[i] = c.was[i] = mix(c.x[i], goal, 0.02 + 0.16 * q);
					// (Tucked in there, as she does: friction alone would let it slide.)
					c.free[i] = f == 81 && far > 0.55 && down < 0.10 ? 0 : c.free[i];
				}
			}
		}
		if (w.cords && f > all - 34)
		{
			// The cords press it to the skull all round.
			const double y = e.y + 0.066;
			for (size_t i = 0; i < c.x.size(); ++i)
			{
				const V3 p = inv(headAt) * c.x[i];
				if (std::abs(p.y - (y - (p.z < k.middle.z ? 0.016 : 0))) < 0.012 && k.outside(p) < 0.05)
				{
					c.x[i] = mix(c.x[i], headAt * k.pushed(p, 0.0075), 0.3);
				}
			}
		}
		c.fall(1 / 30.0, 9, {&head, &body});
	}
	Mesh out;
	const int hd = s.find("head"), nk = s.find("neck");
	const double chin = e.y - 0.12;
	// (Below the shoulders it moves as the robe there does.)
	std::vector<V3> lay;
	std::vector<double> part;
	const V3 al = m.stand[static_cast<size_t>(s.find("arm_l"))] * s.at("arm_l"), ar = m.stand[static_cast<size_t>(s.find("arm_r"))] * s.at("arm_r");
	(void)al;
	(void)ar;
	const std::array<const char*, 4> trunk = {"spine_3", "spine_2", "spine_1", "pelvis"};
	const double level[4] = {1.30, 1.14, 1.02, 0.92};
	for (size_t i = 0; i < c.x.size(); ++i)
	{
		const V3 p = inv(headAt) * c.x[i];
		const double down = smooth(chin + 0.03, chin - 0.09, p.y);
		std::vector<std::pair<int, double>> h = {{hd, 1 - down}, {nk, 0.18 * down}};
		const double y = c.x[i].y;
		int q = 0;
		while (q < 2 && y < level[q + 1])
		{
			++q;
		}
		const double t = clamp((level[q] - y) / (level[q] - level[q + 1]), 0, 1);
		if (y < 0.86)
		{
			// The skirt's bones, by the way round and the height.
			const double a = std::atan2(c.x[i].x, c.x[i].z) / (2 * PI) * ROUND, r = clamp((0.86 - y) / (0.86 - 0.12) * (DOWN - 1), 0, DOWN - 1.001);
			const int r0 = static_cast<int>(r), a0 = static_cast<int>(std::floor(a));
			const double ta = a - a0, tr = r - r0;
			for (const auto& [da, dr, much] : {std::tuple{0, 0, (1 - ta) * (1 - tr)}, {1, 0, ta * (1 - tr)}, {0, 1, (1 - ta) * tr}, {1, 1, ta * tr}})
			{
				h.push_back({s.skirt + (r0 + dr) * ROUND + ((a0 + da) % ROUND + ROUND) % ROUND, 0.82 * down * much});
			}
		}
		else
		{
			h.push_back({s.find(trunk[static_cast<size_t>(q)]), 0.82 * down * (1 - t)});
			h.push_back({s.find(trunk[static_cast<size_t>(q + 1)]), 0.82 * down * t});
		}
		const double rim = std::min({c.v[i], w.corner ? (w.wide - std::abs(c.u[i]) - c.v[i] * w.wide / w.deep) * 0.7071 : w.wide - std::abs(c.u[i]), w.corner ? 9.0 : w.deep - c.v[i]});
		out.add(c.x[i], {0, 1, 0}, c.u[i], c.v[i], held(h), {w.colour, 1, w.weave, 0}, std::max(0.0, rim), 1);
	}
	out.tri = c.tri;
	out.slot.assign(out.tri.size(), CLOTH);
	out.normals();
	undo(out, m.stand);
	return out;
}

Mesh veil(Model& m, double colour)
{
	const Skeleton& s = m.bones;
	const V3 e = s.at("eye_l");
	Mesh out;
	std::vector<std::vector<int>> at;
	for (int j = 0; j <= 12; ++j)
	{
		std::vector<int> row;
		const double t = j / 12.0;
		for (int i = 0; i <= 20; ++i)
		{
			const double a = (i / 10.0 - 1) * 1.25;
			// Over the nose's bridge, off the lips, and hanging from the chin.
			const double nose = std::exp(-a * a / 0.03) * 0.022 * (1 - t * 0.7);
			const double z = e.z + mix(0.038, 0.060, smooth(0, 0.35, t)) + nose - (1 - std::cos(a)) * 0.082 - smooth(0.6, 1, t) * 0.012;
			row.push_back(out.add({std::sin(a) * mix(0.076, 0.088, t), e.y - 0.024 - t * 0.17 + (1 - std::cos(a)) * 0.012 * (1 - t), z}, {0, 0, 1}, a * 0.08, t * 0.17, allOf(s.find(t < 0.75 ? "head" : "neck")), {colour, 1, 0, 0}));
		}
		at.push_back(row);
	}
	weave(out, at);
	out.normals();
	return out;
}

Mesh agal(Model& m, double colour)
{
	const Skeleton& s = m.bones;
	const Skull k = skullOf(s);
	const V3 e = s.at("eye_l");
	Mesh out;
	constexpr int N = 40, S = 7;
	for (int cord = 0; cord < 2; ++cord)
	{
		std::vector<std::vector<int>> at;
		for (int i = 0; i <= N; ++i)
		{
			const double a = 2 * PI * i / N;
			const V3 side{std::sin(a), 0, std::cos(a)};
			const double y = e.y + 0.058 + cord * 0.0125 - (side.z < 0 ? 0.016 * -side.z : 0);
			V3 way = side;
			way.y = (y - k.middle.y) / 0.095;
			V3 mid = k.on(way, 0.0145);
			mid.y = y;
			std::vector<int> row;
			for (int j = 0; j <= S; ++j)
			{
				const double b = 2 * PI * j / S;
				const V3 n = side * std::cos(b) + V3{0, 1, 0} * std::sin(b);
				row.push_back(out.add(mid + n * 0.0066, n, i * 0.12, j * 0.01, allOf(s.find("head")), {colour, 1, 0, 0}));
			}
			at.push_back(row);
		}
		weave(out, at);
	}
	return out;
}

Mesh cap(Model& m, double low, double high, bool flat, double colour)
{
	const Skeleton& s = m.bones;
	const Skull k = skullOf(s);
	const V3 e = s.at("eye_l");
	Mesh out;
	std::vector<std::vector<int>> at;
	// It is cut to the head and not to the skull's egg: how far out the heads it may sit on come, each way.
	std::vector<std::pair<V3, double>> under;
	for (const char* who : {"male_adult_01", "male_adult_02", "male_adult_03", "male_adult_04", "male_adult_05"})
	{
		const Mesh head = onlyOf(headOf(m, who, true, {}, styleOf(who, 0), false, 1), false);
		for (const V3& p : head.p)
		{
			if (p.y > e.y + low - 0.03)
			{
				under.push_back({unit(p - k.middle), k.outside(p)});
			}
		}
	}
	const auto fit = [&](const V3& way, double loose) {
		const V3 d = unit(way);
		double sum = 0, all = 0;
		for (const auto& [u, off] : under)
		{
			const double near = dot(u, d);
			if (near > 0.97)
			{
				// (The furthest out counts most: it lies on what stands highest.)
				const double w = std::pow((near - 0.97) / 0.03, 2) * std::exp(off * 500);
				sum += off * w;
				all += w;
			}
		}
		return k.on(d, (all > 0 ? std::max(-0.012, sum / all) : 0.0) + loose);
	};
	constexpr int N = 48;
	const int rows = flat ? 11 : 14;
	for (int j = 0; j <= rows; ++j)
	{
		std::vector<int> row;
		for (int i = 0; i <= N; ++i)
		{
			const double a = 2 * PI * i / N;
			const V3 side{std::sin(a), 0, std::cos(a)};
			const double rim = e.y + low - (side.z < 0 ? 0.018 * -side.z : 0);
			V3 p;
			if (flat)
			{
				// Straight up from the brow, and a flat top with a soft edge.
				V3 way = side;
				way.y = (rim - k.middle.y) / 0.09;
				const V3 foot = fit(way, 0.0045);
				const double top = e.y + high;
				const double t = j / 7.0;
				if (j <= 7)
				{
					p = {foot.x * mix(1, 0.93, t), mix(rim, top - 0.004, t), k.middle.z + (foot.z - k.middle.z) * mix(1, 0.93, t)};
				}
				else
				{
					const double in = 1 - (j - 7) / 4.0;
					p = {foot.x * 0.93 * (in * 0.98), top + 0.003 * (1 - in), k.middle.z + (foot.z - k.middle.z) * 0.93 * (in * 0.98)};
				}
			}
			else
			{
				const double t = static_cast<double>(j) / rows;
				V3 way = side * std::cos(t * PI / 2);
				way.y = mix((rim - k.middle.y) / 0.09, 1, t);
				p = fit(way, 0.0040 + 0.003 * std::sin(t * PI) + (high - 0.12) * t * t);
				p.y = j == 0 ? rim : p.y;
			}
			row.push_back(out.add(p, side, i * 0.014, j * 0.014, allOf(s.find("head")), {colour, 1, 0, 0}));
		}
		at.push_back(row);
	}
	weave(out, at);
	// (Its thickness at the rim.)
	std::vector<std::vector<int>> rim(2);
	for (int i = 0; i <= N; ++i)
	{
		const V3 p = out.p[static_cast<size_t>(at[0][static_cast<size_t>(i)])], in = unit(V3{k.middle.x - p.x, 0, k.middle.z - p.z});
		rim[0].push_back(out.add(p + in * 0.005, {0, -1, 0}, i * 0.014, -0.005, allOf(s.find("head")), {colour, 0.8, 0, 0}));
		rim[1].push_back(out.add(p, {0, -1, 0}, i * 0.014, 0, allOf(s.find("head")), {colour, 0.9, 0, 0}));
	}
	weave(out, rim);
	out.normals();
	for (size_t i = 0; i < out.p.size(); ++i)
	{
		out.n[i] = dot(out.n[i], out.p[i] - k.middle) < 0 ? -out.n[i] : out.n[i];
	}
	// (And its faces look out as well: a white cap was lit from within, and came out black.)
	for (auto& t : out.tri)
	{
		const V3 a = out.p[static_cast<size_t>(t[0])], b = out.p[static_cast<size_t>(t[1])], c = out.p[static_cast<size_t>(t[2])];
		if (dot(cross(b - a, c - a), a - k.middle) < 0)
		{
			std::swap(t[1], t[2]);
		}
	}
	return out;
}

Mesh turban(Model& m, int turns, double roll, double high, double lean, double colour, bool tail)
{
	const Skeleton& s = m.bones;
	const Skull k = skullOf(s);
	const V3 e = s.at("eye_l");
	Mesh out;
	Dice d(static_cast<uint64_t>(turns) * 7 + 5);
	// One surface over the skull, raised where the turns lie: each a band of folded cloth, tilted its own
	// way across the ones under it, so that they cross over the brow.
	struct Turn { double at, tilt, nod, wide, over, seed; };
	std::vector<Turn> all;
	for (int t = 0; t < turns; ++t)
	{
		const double f = turns > 1 ? static_cast<double>(t) / (turns - 1) : 0;
		all.push_back({mix(0.10, 0.80, f), lean * (t % 2 ? 1 : -1) * mix(1, 0.6, f) * d.in(0.8, 1.2), d.in(-0.05, 0.05), d.in(0.13, 0.18), d.in(0, 0.35), d.in(0, 6)});
	}
	constexpr int N = 72, ROWS = 34;
	std::vector<std::vector<int>> at;
	for (int j = -2; j <= ROWS; ++j)
	{
		std::vector<int> row;
		const double v = std::max(0.0, static_cast<double>(j) / ROWS);
		for (int i = 0; i <= N; ++i)
		{
			const double a = 2 * PI * i / N;
			const V3 side{std::sin(a), 0, std::cos(a)};
			const double rim = e.y + 0.050 - (side.z < 0 ? 0.022 * -side.z : 0) - 0.006 * std::abs(side.x);
			V3 way = side * std::cos(v * PI / 2);
			way.y = mix((rim - k.middle.y) / 0.09, 1.05, v);
			double rise = 0, fold = 0;
			for (const Turn& t : all)
			{
				const double c = t.at + t.tilt * std::sin(a) + t.nod * std::cos(a), q = (v - c) / t.wide;
				if (std::abs(q) < 1)
				{
					const double h = std::pow(1 - q * q, 0.38) * (0.8 + t.over);
					if (h > rise)
					{
						rise = h;
						// (Creases along the band: it is gathered, not a hose.)
						fold = std::sin(q * 9 + 1.2 * std::sin(a * 2 + t.seed)) * 0.5 + std::sin(q * 21 + 2 * std::sin(a * 3 + t.seed * 2)) * 0.22;
					}
				}
			}
			const double full = std::pow(std::sin(PI * clamp(v * 0.86 + 0.14, 0, 1)), 0.7);
			double off = 0.006 + roll * full * 0.62 + (roll * 0.34) * rise * smooth(1.05, 0.72, v) + 0.0016 * fold * smooth(1, 0.7, v);
			off = j < 0 ? (j == -2 ? 0.001 : 0.004 + roll * 0.2) : off;
			V3 p = k.on(way, off);
			p.y += high * smooth(0.25, 1, v);
			row.push_back(out.add(p, side, a * 0.10, v * 0.2, allOf(s.find("head")), {colour, mix(0.72, 1, clamp(rise, 0, 1)), 0, 0}));
		}
		at.push_back(row);
	}
	weave(out, at);
	if (tail)
	{
		// Its end, let down behind an ear onto the shoulder.
		std::vector<std::vector<int>> at;
		const int hd = s.find("head"), sp = s.find("spine_3");
		for (int j = 0; j <= 16; ++j)
		{
			const double t = j / 16.0;
			std::vector<int> row;
			for (int i = 0; i <= 8; ++i)
			{
				const double x = i / 8.0 - 0.5;
				const V3 p{0.072 + x * 0.055 * mix(0.6, 1.2, t) + 0.02 * t, e.y + 0.05 - t * 0.33, k.middle.z - 0.075 - 0.045 * t + 0.010 * std::sin(i * 1.9 + t * 3)};
				const double down = smooth(0.35, 0.9, t);
				row.push_back(out.add(p, {0, 0, -1}, x * 0.1, t * 0.33, held({{hd, 1 - down}, {sp, down}}), {colour, 0.97, 0, 0}));
			}
			at.push_back(row);
		}
		weave(out, at);
	}
	out.normals();
	return out;
}
