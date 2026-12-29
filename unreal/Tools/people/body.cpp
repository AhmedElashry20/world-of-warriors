#include "body.h"

#include <map>

namespace
{
	const std::pair<const char*, const char*> KEPT[] = {
		{"pelvis", "Bip01 Pelvis"}, {"spine_1", "Bip01 Spine"}, {"spine_2", "Bip01 Spine1"}, {"spine_3", "Bip01 Spine2"}, {"neck", "Bip01 Neck"}, {"head", "Bip01 Head"},
		{"eye_l", "Bip01 LEye"}, {"eye_r", "Bip01 REye"}, {"jaw", "Bip01 MJaw"}, {"lid_l", "Bip01 LEyeBlinkTop"}, {"lid_r", "Bip01 REyeBlinkTop"},
		{"collar_l", "Bip01 L Clavicle"}, {"arm_l", "Bip01 L UpperArm"}, {"fore_l", "Bip01 L Forearm"}, {"hand_l", "Bip01 L Hand"},
		{"thumb_1_l", "Bip01 L Finger0"}, {"thumb_2_l", "Bip01 L Finger01"}, {"thumb_3_l", "Bip01 L Finger02"}, {"index_1_l", "Bip01 L Finger1"}, {"index_2_l", "Bip01 L Finger11"}, {"index_3_l", "Bip01 L Finger12"},
		{"middle_1_l", "Bip01 L Finger2"}, {"middle_2_l", "Bip01 L Finger21"}, {"middle_3_l", "Bip01 L Finger22"}, {"ring_1_l", "Bip01 L Finger3"}, {"ring_2_l", "Bip01 L Finger31"}, {"ring_3_l", "Bip01 L Finger32"},
		{"little_1_l", "Bip01 L Finger4"}, {"little_2_l", "Bip01 L Finger41"}, {"little_3_l", "Bip01 L Finger42"},
		{"collar_r", "Bip01 R Clavicle"}, {"arm_r", "Bip01 R UpperArm"}, {"fore_r", "Bip01 R Forearm"}, {"hand_r", "Bip01 R Hand"},
		{"thumb_1_r", "Bip01 R Finger0"}, {"thumb_2_r", "Bip01 R Finger01"}, {"thumb_3_r", "Bip01 R Finger02"}, {"index_1_r", "Bip01 R Finger1"}, {"index_2_r", "Bip01 R Finger11"}, {"index_3_r", "Bip01 R Finger12"},
		{"middle_1_r", "Bip01 R Finger2"}, {"middle_2_r", "Bip01 R Finger21"}, {"middle_3_r", "Bip01 R Finger22"}, {"ring_1_r", "Bip01 R Finger3"}, {"ring_2_r", "Bip01 R Finger31"}, {"ring_3_r", "Bip01 R Finger32"},
		{"little_1_r", "Bip01 R Finger4"}, {"little_2_r", "Bip01 R Finger41"}, {"little_3_r", "Bip01 R Finger42"},
		{"thigh_l", "Bip01 L Thigh"}, {"calf_l", "Bip01 L Calf"}, {"foot_l", "Bip01 L Foot"}, {"toe_l", "Bip01 L Toe0"},
		{"thigh_r", "Bip01 R Thigh"}, {"calf_r", "Bip01 R Calf"}, {"foot_r", "Bip01 R Foot"}, {"toe_r", "Bip01 R Toe0"},
	};
	constexpr double SKIRT_TOP = 0.86, SKIRT_END = 0.12;
}

int Skeleton::find(const std::string& name) const
{
	for (size_t i = 0; i < bones.size(); ++i)
	{
		if (bones[i].name == name)
		{
			return static_cast<int>(i);
		}
	}
	std::fprintf(stderr, "no bone %s\n", name.c_str());
	std::abort();
}

bool Skeleton::under(int b, const std::string& name) const
{
	for (; b >= 0; b = bones[static_cast<size_t>(b)].parent)
	{
		if (bones[static_cast<size_t>(b)].name == name)
		{
			return true;
		}
	}
	return false;
}

Skeleton skeletonOf(const Figure& f, bool female)
{
	Skeleton s;
	s.female = female;
	s.bones.push_back({"root", -1, {}});
	s.from.push_back("");
	std::map<int, int> mine;      // theirs: ours
	for (const auto& [name, theirs] : KEPT)
	{
		int t = -1;
		for (size_t i = 0; i < f.bones.size(); ++i)
		{
			t = f.bones[i].name == theirs ? static_cast<int>(i) : t;
		}
		int parent = f.bones[static_cast<size_t>(t)].parent;
		while (parent >= 0 && !mine.count(parent))
		{
			parent = f.bones[static_cast<size_t>(parent)].parent;
		}
		Bone b{name, parent >= 0 ? mine[parent] : 0, f.bones[static_cast<size_t>(t)].rest};
		if (std::string(name).rfind("thigh", 0) == 0)
		{
			b.parent = s.find("pelvis");     // (theirs hang on the spine, a habit of their maker's program)
		}
		mine[t] = static_cast<int>(s.bones.size());
		s.bones.push_back(b);
		s.from.push_back(theirs);
	}
	s.skirt = static_cast<int>(s.bones.size());
	const int pelvis = s.find("pelvis");
	const V3 middle = s.bones[static_cast<size_t>(pelvis)].rest.o;
	for (int d = 0; d < DOWN; ++d)
	{
		for (int r = 0; r < ROUND; ++r)
		{
			const double a = 2 * PI * r / ROUND, y = mix(SKIRT_TOP, SKIRT_END, static_cast<double>(d) / (DOWN - 1));
			M34 rest;
			rest.o = {middle.x + std::sin(a) * 0.19, y, middle.z + std::cos(a) * 0.15};
			s.bones.push_back({"skirt_" + std::to_string(d) + "_" + std::to_string(r), pelvis, rest});
			s.from.push_back("");
		}
	}
	for (const Bone& b : s.bones)
	{
		s.back.push_back(inv(b.rest));
	}
	return s;
}

Body bodyOf(const std::string& folder, const std::string& name, const Skeleton& bones, bool female)
{
	Body b;
	Figure f;
	if (!readFigure(folder + "/" + name + "/" + name + ".fbx", f))
	{
		std::abort();
	}
	(void)female;
	std::vector<int> mine(f.bones.size(), 0);
	for (size_t i = 0; i < f.bones.size(); ++i)
	{
		for (int t = static_cast<int>(i); t >= 0; t = f.bones[static_cast<size_t>(t)].parent)
		{
			const auto it = std::find(bones.from.begin(), bones.from.end(), f.bones[static_cast<size_t>(t)].name);
			if (it != bones.from.end())
			{
				mine[i] = static_cast<int>(it - bones.from.begin());
				break;
			}
		}
		// (The lower lip goes with the jaw.)
	}
	for (size_t part = 0; part < f.parts.size(); ++part)
	{
		const std::string& n = f.parts[part];
		const uint8_t slot = n.find("head") != std::string::npos ? HEAD : n.find("opacity") != std::string::npos ? HAIR : BODY;
		std::map<std::array<int64_t, 6>, int> seen;
		for (const auto& face : f.faces[part])
		{
			int k[3];
			for (size_t i = 0; i < 3; ++i)
			{
				const Corner& c = face[i];
				const std::array<int64_t, 6> key{c.point, std::llround(c.u * 1e5), std::llround(c.v * 1e5), std::llround(c.normal.x * 50), std::llround(c.normal.y * 50), std::llround(c.normal.z * 50)};
				const auto [it, fresh] = seen.try_emplace(key, 0);
				if (fresh)
				{
					std::vector<std::pair<int, double>> w;
					for (const auto& [bone, much] : f.weights[static_cast<size_t>(c.point)])
					{
						w.push_back({mine[static_cast<size_t>(bone)], much});
					}
					it->second = b.mesh.add(f.points[static_cast<size_t>(c.point)], c.normal, c.u, c.v, held(w));
				}
				k[i] = it->second;
			}
			b.mesh.face(k[0], k[1], k[2], slot);
		}
	}
	readPicture(folder + "/" + name + "/head_albedo.jpg", b.head);
	readPicture(folder + "/" + name + "/body_albedo.jpg", b.skin);
	readPicture(folder + "/" + name + "/opacity.png", b.hair);
	return b;
}

bool clipOf(const std::string& path, const Skeleton& bones, Clip& out)
{
	Motion m;
	if (!readMotion(path, m))
	{
		return false;
	}
	std::vector<int> theirs(bones.bones.size(), -1);
	for (size_t i = 0; i < bones.bones.size(); ++i)
	{
		for (size_t k = 0; k < m.names.size(); ++k)
		{
			if (!bones.from[i].empty() && m.names[k] == bones.from[i])
			{
				theirs[i] = static_cast<int>(k);
			}
		}
	}
	const size_t pelvis = static_cast<size_t>(theirs[static_cast<size_t>(bones.find("pelvis"))]);
	const V3 went = m.world.back()[pelvis].o - m.world.front()[pelvis].o;
	out.pace = std::abs(went.z) > 0.3 ? went.z / m.seconds : 0;
	for (int i = 0; i < m.frames; ++i)
	{
		const std::vector<M34>& w = m.world[static_cast<size_t>(i)];
		const V3 off{0, 0, -out.pace * i / 30.0};
		Pose p(bones.bones.size());
		for (size_t k = 0; k < p.size(); ++k)
		{
			const int t = theirs[k];
			if (t >= 0)
			{
				M34 now = w[static_cast<size_t>(t)];
				now.o += off;
				p[k] = now * bones.back[k];
			}
			else if (bones.bones[k].parent > 0)
			{
				p[k] = p[static_cast<size_t>(bones.bones[k].parent)];
			}
		}
		out.frames.push_back(std::move(p));
	}
	return true;
}

void skirtByLegs(const Skeleton& bones, Pose& p)
{
	const M34 hip = p[static_cast<size_t>(bones.find("pelvis"))], left = p[static_cast<size_t>(bones.find("thigh_l"))], right = p[static_cast<size_t>(bones.find("thigh_r"))];
	const Q qh = turnOf(hip), ql = turnOf(left), qr = turnOf(right);
	for (int d = 0; d < DOWN; ++d)
	{
		for (int r = 0; r < ROUND; ++r)
		{
			const size_t b = static_cast<size_t>(bones.skirt + d * ROUND + r);
			const V3 at = bones.bones[b].rest.o;
			const double leg = smooth(0, 1.6, d) * 0.9, l = smooth(-0.12, 0.12, at.x);
			const V3 o = (hip * at) * (1 - leg) + (left * at) * (leg * l) + (right * at) * (leg * (1 - l));
			const Q q = slerp(qh, slerp(qr, ql, l), leg);
			p[b] = frame(q, o) * inv(frame({}, at));
		}
	}
}
