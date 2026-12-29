#include "acts.h"

namespace
{
	struct Hand
	{
		V3 at;                       // where the wrist goes (the man's own metres: x his left, y up, z before him)
		V3 fingers{0, 0, 0};         // which way they point (0: as they are)
		V3 palm{0, 0, 0};            // which way the palm looks
		double much = 1;             // 0 as recorded .. 1 there
		double grip = 0;             // 0 as recorded .. 1 a fist
		V3 elbow{0, -1, -0.25};      // where the elbow would rather be
	};

	V3 joint(const Skeleton& s, const Pose& p, const std::string& bone)
	{
		const size_t b = static_cast<size_t>(s.find(bone));
		return p[b] * s.bones[b].rest.o;
	}

	// Everything from `bone` on, turned about a point.
	void turned(const Skeleton& s, Pose& p, const std::string& bone, const Q& q, const V3& about)
	{
		const M34 t = frame(q, about - q * about);
		for (size_t b = 0; b < p.size(); ++b)
		{
			if (s.under(static_cast<int>(b), bone))
			{
				p[b] = t * p[b];
			}
		}
	}

	// Which way a hand's fingers and its palm look, in the bones' rest.
	void handRest(const Skeleton& s, const std::string& side, V3& fingers, V3& palm)
	{
		const V3 w = s.at("hand" + side), m = s.at("middle_1" + side);
		fingers = unit(m - w);
		const V3 across = s.at("index_1" + side) - s.at("little_1" + side);
		palm = unit(cross(across, fingers)) * (side == "_l" ? 1.0 : -1.0);
		// (A hand hanging at rest looks at the thigh or the ground, never up.)
		if (palm.y > 0.3)
		{
			palm = -palm;
		}
	}

	void reach(const Skeleton& s, Pose& p, bool left, const Hand& h)
	{
		const std::string side = left ? "_l" : "_r";
		const V3 a = joint(s, p, "arm" + side), b = joint(s, p, "fore" + side), c = joint(s, p, "hand" + side);
		const double la = len(b - a), lb = len(c - b);
		V3 to = mix(c, h.at, h.much);
		double d = clamp(len(to - a), std::abs(la - lb) + 0.02, (la + lb) * 0.995);
		to = a + unit(to - a) * d;
		// Where the elbow bends to: between where it was and where it would rather be.
		const V3 way = unit(to - a);
		V3 out = mix(b - (a + (c - a) * 0.5), V3{h.elbow.x + (left ? 0.35 : -0.35), h.elbow.y, h.elbow.z} * 0.2, h.much);
		out = unit(out - way * dot(out, way));
		const double x = (la * la - lb * lb + d * d) / (2 * d), y = std::sqrt(std::max(0.0, la * la - x * x));
		const V3 elbow = a + way * x + out * y;
		turned(s, p, "arm" + side, between(b - a, elbow - a), a);
		const V3 b1 = joint(s, p, "fore" + side), c1 = joint(s, p, "hand" + side);
		turned(s, p, "fore" + side, between(c1 - b1, to - b1), b1);
		const size_t hand = static_cast<size_t>(s.find("hand" + side));
		V3 f0, n0;
		handRest(s, side, f0, n0);
		if (len(h.fingers) > 0)
		{
			const V3 f = p[hand].way(f0), w = joint(s, p, "hand" + side);
			const Q q1 = between(f, h.fingers);
			Q q = q1;
			if (len(h.palm) > 0)
			{
				const V3 fw = unit(h.fingers), n = q1 * p[hand].way(n0);
				const V3 n1 = unit(n - fw * dot(n, fw)), n2 = unit(h.palm - fw * dot(h.palm, fw));
				q = between(n1, n2) * q1;
			}
			turned(s, p, "hand" + side, slerp({}, q, h.much), w);
			// (Half the twist belongs to the forearm.)
		}
		if (h.grip > 0)
		{
			for (const char* finger : {"index", "middle", "ring", "little"})
			{
				for (int k = 1; k <= 3; ++k)
				{
					const std::string bone = std::string(finger) + "_" + std::to_string(k) + side;
					const V3 f = p[hand].way(f0), n = p[hand].way(n0);
					turned(s, p, bone, turn(unit(cross(f, n)), h.grip * (k == 1 ? 1.0 : 1.15)), joint(s, p, bone));
				}
			}
			const V3 f = p[hand].way(f0), n = p[hand].way(n0);
			turned(s, p, "thumb_2" + side, turn(unit(cross(f, n)), h.grip * 0.5), joint(s, p, "thumb_2" + side));
		}
	}

	// The spine bent forward (radians) and turned to his left, shared by its three parts; the head keeps its look.
	void bent(const Skeleton& s, Pose& p, double forward, double left, double keep = 0.7)
	{
		for (const char* b : {"spine_1", "spine_2", "spine_3"})
		{
			const V3 o = joint(s, p, b);
			turned(s, p, b, turn({1, 0, 0}, forward / 3) * turn({0, 1, 0}, left / 3), o);
		}
		turned(s, p, "neck", turn({1, 0, 0}, -forward * keep), joint(s, p, "neck"));
	}

	void nod(const Skeleton& s, Pose& p, double down, double left)
	{
		turned(s, p, "head", turn({0, 1, 0}, left) * turn({1, 0, 0}, down), joint(s, p, "head"));
	}

	void mouth(const Skeleton& s, Pose& p, double open)
	{
		const size_t j = static_cast<size_t>(s.find("jaw")), h = static_cast<size_t>(s.find("head"));
		const V3 o = p[h] * s.bones[j].rest.o, axis = p[h].way({1, 0, 0});
		const Q q = turn(axis, open);
		p[j] = frame(q, o - q * o) * p[h];
	}

	void lids(const Skeleton& s, Pose& p, double shut)
	{
		for (const char* b : {"lid_l", "lid_r"})
		{
			const size_t j = static_cast<size_t>(s.find(b)), h = static_cast<size_t>(s.find("head")), e = static_cast<size_t>(s.find(std::string("eye") + (b + 3)));
			const V3 o = p[h] * s.bones[e].rest.o, axis = p[h].way({1, 0, 0});
			const Q q = turn(axis, shut * 0.62);
			p[j] = frame(q, o - q * o) * p[h];
		}
	}

	Pose mixed(const Skeleton& s, const Pose& a, const Pose& b, double t) { return between(s, a, b, t); }

	double apart(const Skeleton& s, const Pose& a, const Pose& b)
	{
		double sum = 0;
		for (const char* n : {"head", "hand_l", "hand_r", "fore_l", "fore_r", "foot_l", "foot_r", "pelvis", "spine_3"})
		{
			const V3 d = joint(s, a, n) - joint(s, b, n);
			sum += dot(d, d);
		}
		return sum;
	}

	// The best stretch of a long clip, of about so many seconds, that ends as it begins; its last part
	// melts into what came before its first, so that it goes round for good.
	void round(const Skeleton& s, Clip& c, double least, double most)
	{
		const int n = static_cast<int>(c.frames.size()), melt = 14;
		const int a = std::min(n - melt - 2, static_cast<int>(least * 30)), z = std::min(n - melt - 1, static_cast<int>(most * 30));
		double best = 1e9;
		int from = melt, all = std::max(2, n - melt - 1);
		for (int i = melt; i + a < n; i += 3)
		{
			for (int l = a; l <= z && i + l < n; l += 3)
			{
				const double d = apart(s, c.frames[static_cast<size_t>(i)], c.frames[static_cast<size_t>(i + l)]) * (1 + 0.2 * (z - l) / std::max(1, z - a));
				if (d < best)
				{
					best = d;
					from = i;
					all = l;
				}
			}
		}
		std::vector<Pose> out;
		for (int i = 0; i <= all; ++i)
		{
			const int left = all - i;
			Pose p = c.frames[static_cast<size_t>(from + i)];
			if (left < melt)
			{
				p = mixed(s, c.frames[static_cast<size_t>(from - left)], p, smooth(0, melt, left));
			}
			out.push_back(p);
		}
		c.frames = std::move(out);
	}

	// A body's upper half as it moves in another clip.
	void upper(const Skeleton& s, Clip& c, const Clip& from)
	{
		const size_t hip = static_cast<size_t>(s.find("pelvis"));
		const std::vector<Pose> own = c.frames;
		c.frames.clear();
		for (size_t i = 0; i < from.frames.size(); ++i)
		{
			Pose p = own[i % own.size()];
			const Pose& u = from.frames[i];
			// (By the hips' turn alone: a man on a chair leans as he sits, not as he stood.)
			const Q q = turnOf(p[hip]) * inv(turnOf(u[hip]));
			const V3 a = joint(s, p, "spine_1"), b = joint(s, u, "spine_1");
			const M34 t = frame(slerp(q, {}, 0.6), a) * frame({}, -b);
			for (size_t k = 0; k < p.size(); ++k)
			{
				if (s.under(static_cast<int>(k), "spine_1"))
				{
					p[k] = t * u[k];
				}
			}
			c.frames.push_back(p);
		}
	}

	void each(Clip& c, const std::function<void(Pose&, double, double)>& f)
	{
		// (t seconds in, and how far round, 0..1.)
		for (size_t i = 0; i < c.frames.size(); ++i)
		{
			f(c.frames[i], static_cast<double>(i) / 30, static_cast<double>(i) / static_cast<double>(c.frames.size() - 1));
		}
	}

	double pulse(double t, double from, double to, double in)
	{
		return smooth(from, from + in, t) * smooth(to, to - in, t);
	}

	void talking(const Skeleton& s, Clip& c, double from, double to, double loud)
	{
		each(c, [&](Pose& p, double t, double r) {
			(void)r;
			const double v = std::abs(std::sin(t * 13.1)) * (0.6 + 0.4 * std::sin(t * 5.3)) * (std::sin(t * 2.1) > -0.55 ? 1 : 0);
			mouth(s, p, loud * 0.14 * v * pulse(t, from, to, 0.15));
		});
	}

	void blinking(const Skeleton& s, Clip& c, uint64_t seed)
	{
		Dice d(seed);
		double next = d.in(0.8, 3.0);
		each(c, [&](Pose& p, double t, double) {
			const double q = std::abs(t - next);
			lids(s, p, q < 0.10 ? 1 - q / 0.10 : 0);
			if (t > next + 0.12)
			{
				next = t + d.in(1.6, 4.5);
			}
		});
	}

	// A clip on the other sex's bones: every bone's own turn, its places by its own limbs.
	Clip lent(const Clip& c, const Skeleton& from, const Skeleton& to)
	{
		Clip out = c;
		out.frames.clear();
		const size_t hip = static_cast<size_t>(to.find("pelvis"));
		const double k = to.bones[hip].rest.o.y / from.bones[hip].rest.o.y;
		out.pace = c.pace * k;
		for (const Pose& u : c.frames)
		{
			Pose p(u.size());
			for (size_t b = 0; b < p.size(); ++b)
			{
				const int parent = to.bones[b].parent;
				const Q q = turnOf(u[b]);
				const V3 rest = to.bones[b].rest.o;
				V3 at;
				if (b == hip)
				{
					at = (u[b] * from.bones[b].rest.o) * k;
				}
				else if (parent >= 0)
				{
					at = p[static_cast<size_t>(parent)] * rest;
				}
				p[b] = frame(q, at - q * rest);
			}
			out.frames.push_back(p);
		}
		return out;
	}
}

std::vector<Clip> acts(Model& men, Model& women, bool female)
{
	Model& m = female ? women : men;
	const Skeleton& s = m.bones;
	const std::string dir = m.folder + "/animations/" + (female ? "f_" : "m_");
	std::vector<Clip> all;
	const auto read = [&](const std::string& name, const std::string& file, double least = 0, double most = 0) -> Clip {
		Clip c;
		if (!clipOf(dir + file + ".fbx", s, c))
		{
			std::fprintf(stderr, "no clip %s\n", file.c_str());
			std::abort();
		}
		c.name = name;
		if (least > 0)
		{
			round(s, c, least, most);
		}
		return c;
	};
	const double high = s.at("spine_3").y;
	const auto lap = [&](Pose& p, bool left, double much) {
		Hand h;
		const V3 knee = joint(s, p, left ? "calf_l" : "calf_r"), hip = joint(s, p, left ? "thigh_l" : "thigh_r");
		h.at = mix(hip, knee, 0.62) + V3{0, 0.105, 0};
		h.fingers = unit(knee - hip) + V3{0, -0.15, 0};
		h.palm = {0, -1, 0};
		h.much = much;
		h.elbow = {left ? 0.5 : -0.5, -0.5, -0.5};
		reach(s, p, left, h);
	};
	const auto keep = [&](Clip c, uint64_t seed) {
		if (c.name.rfind("sit", 0) == 0)
		{
			// (Who sits is placed by his seat, not by his feet: the hips over the middle of it.)
			V3 hips;
			for (const Pose& p : c.frames)
			{
				hips += joint(s, p, "pelvis") * (1.0 / static_cast<double>(c.frames.size()));
			}
			for (Pose& p : c.frames)
			{
				for (M34& m : p)
				{
					m.o -= V3{hips.x, 0, hips.z};
				}
			}
			std::printf("%s: the seat %.2f m high\n", c.name.c_str(), hips.y - 0.115);
		}
		blinking(s, c, seed);
		all.push_back(std::move(c));
	};
	keep(read("walk", "walk_neutral_01"), 1);
	keep(read("stroll", "walk_stroll_01"), 2);
	keep(read("slow", "walk_slow_01"), 3);
	if (female)
	{
		Clip c;
		clipOf(men.folder + "/animations/m_run_neutral_01.fbx", men.bones, c);
		c = lent(c, men.bones, s);
		c.name = "run";
		keep(c, 4);
	}
	else
	{
		keep(read("walk_2", "walk_neutral_02"), 4);
		keep(read("run", "run_neutral_01"), 5);
	}
	keep(read("idle", "idle_neutral_01", 6, 9), 6);
	keep(read("idle_2", "idle_neutral_02", 6, 9), 7);
	keep(read("look", "idle_look_around_01", 6, 10), 8);
	keep(read("think", "gestic_thoughtful_01", 6, 10), 9);
	Clip talk = read("talk", "gestic_talk_neutral_01", 7, 11);
	talking(s, talk, 0.2, static_cast<double>(talk.frames.size()) / 30 - 0.6, 1);
	keep(talk, 10);
	keep(read("listen", "gestic_listen_neutral_01", 6, 10), 11);
	Clip sit = read("sit", "sit_chair_idle_neutral_01", 6, 9);
	keep(sit, 12);
	Clip relaxed = talk;
	if (!female)
	{
		keep(read("wait", "idle_waiting_01", 6, 10), 13);
		relaxed = read("talk_2", "gestic_talk_relaxed_01", 7, 11);
		talking(s, relaxed, 0.4, static_cast<double>(relaxed.frames.size()) / 30 - 1.0, 1);
		keep(relaxed, 14);
		keep(read("sit_look", "sit_chair_idle_look_around", 6, 10), 15);
	}
	{
		// Talking on a bench.
		Clip c = sit;
		c.name = "sit_talk";
		upper(s, c, relaxed);
		// (A hand that is not talking lies in the lap.)
		each(c, [&](Pose& p, double, double) {
			for (const bool left : {true, false})
			{
				lap(p, left, smooth(0.98, 0.80, joint(s, p, left ? "hand_l" : "hand_r").y));
			}
		});
		keep(c, 16);
	}

	// Carrying: the arm hangs with the weight, and hardly swings.
	{
		Clip c = read("walk_bag", "walk_neutral_01");
		each(c, [&](Pose& p, double, double r) {
			const V3 a = joint(s, p, "arm_r");
			Hand h;
			h.at = a + V3{-0.05, -0.525 * high / 1.33, 0.03 + 0.035 * std::sin(r * 2 * PI)};
			h.fingers = {0, -1, 0.05};
			h.palm = {1, 0, 0};
			h.grip = 0.95;
			reach(s, p, false, h);
		});
		keep(c, 17);
	}
	// Standing at work: over a counter with both hands.
	{
		Clip c = read("arrange", "idle_neutral_01", 6, 9);
		each(c, [&](Pose& p, double, double r) {
			const double w = r * 2 * PI;
			bent(s, p, 0.30 + 0.05 * std::sin(w), 0.22 * std::sin(w), 0.35);
			nod(s, p, 0.22, 0.10 * std::sin(w));
			for (const bool left : {true, false})
			{
				const double sx = left ? 1 : -1, k = left ? 2 : 3, ph = left ? 0.4 : 2.0;
				Hand h;
				h.at = {sx * 0.15 + 0.13 * std::sin(w * k + ph), 0.98 * high / 1.33 + 0.045 * std::max(0.0, std::sin(w * k * 2 + ph)), 0.40 + 0.06 * std::cos(w * k + ph)};
				h.fingers = {-sx * 0.25, -0.45, 1};
				h.palm = {0, -1, -0.3};
				h.grip = 0.35 + 0.25 * std::sin(w * k * 2 + ph);
				reach(s, p, left, h);
			}
		});
		keep(c, 18);
	}
	if (female)
	{
		return all;
	}
	{
		Clip c = read("walk_tray", "walk_neutral_01");
		// A long tray of bread on the head, one hand up to it.
		each(c, [&](Pose& p, double, double) {
			const V3 h0 = joint(s, p, "head");
			Hand h;
			h.at = h0 + V3{-0.30, 0.145, 0.05};
			h.fingers = {0.35, 0.9, 0.1};
			h.palm = {0.75, 0.0, 0.2};
			h.grip = 0.35;
			h.elbow = {-0.6, -0.3, 0.2};
			reach(s, p, false, h);
		});
		keep(c, 19);
	}
	{
		Clip c = read("walk_tea", "walk_stroll_01");
		// A small tray of tea, level before him.
		each(c, [&](Pose& p, double, double r) {
			Hand h;
			h.at = {-0.16, 1.10 + 0.006 * std::sin(r * 4 * PI), 0.33};
			h.fingers = {0.25, 0.0, 1};
			h.palm = {0, 1, 0};
			h.elbow = {-0.1, -1, -0.1};
			reach(s, p, false, h);
		});
		keep(c, 20);
	}
	{
		// Calling his wares: a hand by the mouth, then the arm out over them.
		Clip c = read("sell", "idle_neutral_02", 7, 10);
		const double all0 = static_cast<double>(c.frames.size()) / 30;
		each(c, [&](Pose& p, double t, double r) {
			const double call = pulse(t, 0.5, 3.0, 0.5), show = pulse(t, 3.6, all0 - 0.5, 0.6);
			bent(s, p, 0.05 + 0.07 * show, 0.28 * show * std::sin(r * 2 * PI), 0.6);
			const V3 hd = joint(s, p, "head");
			Hand h;
			h.at = mix(hd + V3{-0.135, -0.085, 0.13}, V3{-0.30 + 0.24 * std::sin(t * 1.9), 1.12 + 0.03 * std::sin(t * 3.7), 0.46}, show > call ? 1 : 0);
			h.fingers = show > call ? V3{0.05, 0.05, 1} : V3{0.35, 0.85, 0.15};
			h.palm = show > call ? V3{0.3, 1, 0} : V3{0.8, 0, -0.45};
			h.much = std::max(call, show);
			reach(s, p, false, h);
			Hand l;
			l.at = {0.20, 1.02, 0.30};
			l.fingers = {-0.3, 0, 1};
			l.palm = {0, -1, 0};
			l.much = 0.8 * std::max(call, show);
			reach(s, p, true, l);
			mouth(s, p, 0.20 * call * (0.55 + 0.45 * std::sin(t * 7)) + 0.10 * show * std::abs(std::sin(t * 11)));
		});
		keep(c, 21);
	}
	{
		// Sweeping his doorstep: both hands on the stick, to and fro.
		Clip c = read("sweep", "idle_neutral_01", 3.6, 4.4);
		each(c, [&](Pose& p, double, double r) {
			const double w = r * 4 * PI, x = std::sin(w);
			bent(s, p, 0.42 + 0.04 * std::cos(w), 0.24 * x, 0.55);
			nod(s, p, 0.20, -0.10 * x);
			Hand h;
			// (Upper hand still, the lower one swinging the broom.)
			h.at = {0.05 + 0.05 * x, 1.16, 0.30};
			h.fingers = {-0.8, 0.1, 0.5};
			h.palm = {-0.3, -0.2, -1};
			h.grip = 1.1;
			reach(s, p, true, h);
			h.at = {-0.05 - 0.10 * x, 0.83, 0.42};
			h.fingers = {0.8, 0.0, 0.5};
			h.palm = {0.3, 0.2, -1};
			reach(s, p, false, h);
		});
		keep(c, 22);
	}
	{
		// Tea at a table: the glass to the lips, and down again.
		Clip c = sit;
		c.name = "sit_tea";
		const double all0 = static_cast<double>(c.frames.size()) / 30;
		each(c, [&](Pose& p, double t, double) {
			const double up = pulse(t, 1.2, 3.6, 0.8) + (all0 > 7 ? pulse(t, 5.0, 6.6, 0.7) * 0.75 : 0);
			const V3 hd = joint(s, p, "head");
			Hand h;
			h.at = mix(V3{-0.14, 0.80, hd.z + 0.34}, hd + V3{-0.075, -0.045, 0.165}, up);
			h.fingers = mix(V3{0.35, 0.1, 1}, V3{0.75, 0.35, -0.15}, up);
			h.palm = mix(V3{1, 0.2, -0.2}, V3{0.5, 0, -1}, up);
			h.grip = 0.75;
			h.elbow = {-0.4, -0.8, 0};
			reach(s, p, false, h);
			nod(s, p, -0.10 * up, 0);
			lap(p, true, 1);
		});
		keep(c, 23);
	}
	{
		// A game of tables: leaning in, a throw, a piece moved.
		Clip c = sit;
		c.name = "sit_play";
		each(c, [&](Pose& p, double t, double r) {
			(void)r;
			const double all0 = static_cast<double>(c.frames.size()) / 30;
			const double out = pulse(t, 0.9, std::min(4.2, all0 - 1), 0.6), in = 0.30 + 0.12 * out;
			bent(s, p, in, 0, 0.4);
			nod(s, p, 0.20, 0.08 * std::sin(t));
			const V3 c0 = joint(s, p, "spine_3");
			Hand h;
			h.at = {-0.10 + 0.16 * std::sin(t * 2.4), 0.83 + 0.05 * std::max(0.0, std::sin(t * 4.8)), c0.z + 0.42};
			h.fingers = {0.2, -0.5, 1};
			h.palm = {0, -1, 0};
			h.grip = 0.6;
			h.much = out;
			reach(s, p, false, h);
			lap(p, true, 1);
			lap(p, false, 1 - out);
		});
		keep(c, 24);
	}
	return all;
}
