#include "fbx.h"

#include <cstdio>
#include <cstring>
#include <functional>
#include <set>
#include <zlib.h>

namespace
{
	struct Prop
	{
		char kind = 0;
		double number = 0;
		int64_t id = 0;
		std::string text;
		std::vector<double> many;
	};

	struct Node
	{
		std::string name;
		std::vector<Prop> props;
		std::vector<Node> kids;

		const Node* kid(const char* n) const
		{
			for (const Node& k : kids)
			{
				if (k.name == n)
				{
					return &k;
				}
			}
			return nullptr;
		}
		int64_t id() const { return props.empty() ? 0 : props[0].id; }
		std::string title() const
		{
			const std::string t = props.size() > 1 ? props[1].text : "";
			return t.substr(0, t.find('\0'));
		}
		std::string sort() const { return props.size() > 2 ? props[2].text : ""; }
		const std::vector<double>& many(const char* n) const
		{
			static const std::vector<double> none;
			const Node* k = kid(n);
			return k && !k->props.empty() ? k->props[0].many : none;
		}
		std::string word(const char* n) const
		{
			const Node* k = kid(n);
			return k && !k->props.empty() ? k->props[0].text : "";
		}
	};

	struct Reader
	{
		std::vector<uint8_t> b;
		uint32_t version = 0;

		template <typename T> T get(size_t& at) const
		{
			T v;
			std::memcpy(&v, &b[at], sizeof(T));
			at += sizeof(T);
			return v;
		}

		template <typename T> void array(size_t& at, std::vector<double>& out) const
		{
			const uint32_t n = get<uint32_t>(at), packed = get<uint32_t>(at), bytes = get<uint32_t>(at);
			std::vector<uint8_t> raw(n * sizeof(T));
			if (packed)
			{
				uLongf size = raw.size();
				uncompress(raw.data(), &size, &b[at], bytes);
			}
			else
			{
				std::memcpy(raw.data(), &b[at], raw.size());
			}
			at += packed ? bytes : raw.size();
			out.resize(n);
			for (uint32_t i = 0; i < n; ++i)
			{
				T v;
				std::memcpy(&v, &raw[i * sizeof(T)], sizeof(T));
				out[i] = static_cast<double>(v);
			}
		}

		bool node(size_t& at, Node& out) const
		{
			const bool wide = version >= 7500;
			const uint64_t end = wide ? get<uint64_t>(at) : get<uint32_t>(at);
			const uint64_t count = wide ? get<uint64_t>(at) : get<uint32_t>(at);
			at += wide ? 8 : 4;
			const uint8_t letters = b[at++];
			if (end == 0)
			{
				at += letters;
				return false;
			}
			out.name.assign(reinterpret_cast<const char*>(&b[at]), letters);
			at += letters;
			for (uint64_t i = 0; i < count; ++i)
			{
				Prop p;
				p.kind = static_cast<char>(b[at++]);
				switch (p.kind)
				{
				case 'Y': p.id = get<int16_t>(at); p.number = static_cast<double>(p.id); break;
				case 'C': p.id = b[at++]; p.number = static_cast<double>(p.id); break;
				case 'I': p.id = get<int32_t>(at); p.number = static_cast<double>(p.id); break;
				case 'L': p.id = get<int64_t>(at); p.number = static_cast<double>(p.id); break;
				case 'F': p.number = static_cast<double>(get<float>(at)); break;
				case 'D': p.number = get<double>(at); break;
				case 'S':
				case 'R':
				{
					const uint32_t n = get<uint32_t>(at);
					p.text.assign(reinterpret_cast<const char*>(&b[at]), n);
					at += n;
					break;
				}
				case 'f': array<float>(at, p.many); break;
				case 'd': array<double>(at, p.many); break;
				case 'l': array<int64_t>(at, p.many); break;
				case 'i': array<int32_t>(at, p.many); break;
				case 'b': array<uint8_t>(at, p.many); break;
				default: std::fprintf(stderr, "fbx: property %c\n", p.kind); return false;
				}
				out.props.push_back(std::move(p));
			}
			while (at < end)
			{
				Node k;
				if (!node(at, k))
				{
					break;
				}
				out.kids.push_back(std::move(k));
			}
			at = end;
			return true;
		}
	};

	bool load(const std::string& path, Node& root)
	{
		FILE* f = std::fopen(path.c_str(), "rb");
		if (!f)
		{
			std::fprintf(stderr, "fbx: no %s\n", path.c_str());
			return false;
		}
		Reader r;
		uint8_t part[65536];
		for (size_t n; (n = std::fread(part, 1, sizeof(part), f)) > 0;)
		{
			r.b.insert(r.b.end(), part, part + n);
		}
		std::fclose(f);
		if (r.b.size() < 27 || std::memcmp(r.b.data(), "Kaydara FBX Binary", 18) != 0)
		{
			std::fprintf(stderr, "fbx: %s is not binary\n", path.c_str());
			return false;
		}
		size_t at = 23;
		r.version = r.get<uint32_t>(at);
		while (at + 13 < r.b.size())
		{
			Node k;
			if (!r.node(at, k))
			{
				break;
			}
			root.kids.push_back(std::move(k));
		}
		return true;
	}

	// (Rows of the file's matrices are the axes: row vectors, as 3ds Max writes them.)
	M34 matrix(const std::vector<double>& m)
	{
		if (m.size() < 16)
		{
			return {};
		}
		return {{m[0], m[1], m[2]}, {m[4], m[5], m[6]}, {m[8], m[9], m[10]}, {m[12], m[13], m[14]}};
	}

	V3 prop3(const Node& model, const char* name, const V3& other)
	{
		if (const Node* p = model.kid("Properties70"))
		{
			for (const Node& k : p->kids)
			{
				if (k.props.size() >= 7 && k.props[0].text == name)
				{
					return {k.props[4].number, k.props[5].number, k.props[6].number};
				}
			}
		}
		return other;
	}

	Q euler(const V3& degrees)
	{
		const double k = PI / 180;
		return turn({0, 0, 1}, degrees.z * k) * turn({0, 1, 0}, degrees.y * k) * turn({1, 0, 0}, degrees.x * k);
	}

	struct File
	{
		Node root;
		std::map<int64_t, const Node*> things;
		std::map<int64_t, std::vector<std::pair<int64_t, std::string>>> under;    // parent: (child, by which property)
		std::map<int64_t, std::vector<std::pair<int64_t, std::string>>> over;
		double scale = 0.01;
		int upAxis = 1;

		bool open(const std::string& path)
		{
			if (!load(path, root))
			{
				return false;
			}
			if (const Node* o = root.kid("Objects"))
			{
				for (const Node& k : o->kids)
				{
					things[k.id()] = &k;
				}
			}
			if (const Node* c = root.kid("Connections"))
			{
				for (const Node& k : c->kids)
				{
					if (k.props.size() >= 3)
					{
						const std::string by = k.props.size() > 3 ? k.props[3].text : "";
						under[k.props[2].id].push_back({k.props[1].id, by});
						over[k.props[1].id].push_back({k.props[2].id, by});
					}
				}
			}
			if (const Node* g = root.kid("GlobalSettings"))
			{
				if (const Node* p = g->kid("Properties70"))
				{
					for (const Node& k : p->kids)
					{
						if (k.props.size() >= 5 && k.props[0].text == "UnitScaleFactor")
						{
							scale = k.props[4].number * 0.01;
						}
						if (k.props.size() >= 5 && k.props[0].text == "UpAxis")
						{
							upAxis = static_cast<int>(k.props[4].number);
						}
					}
				}
			}
			return true;
		}

		// The file's own axes to ours: metres, y up.
		M34 home() const
		{
			M34 m;
			if (upAxis == 2)
			{
				m = {{1, 0, 0}, {0, 0, -1}, {0, 1, 0}, {}};
			}
			m.x = m.x * scale;
			m.y = m.y * scale;
			m.z = m.z * scale;
			return m;
		}
	};

	M34 straight(M34 m)
	{
		m.x = unit(m.x);
		m.y = unit(m.y - m.x * dot(m.x, m.y));
		m.z = cross(m.x, m.y);
		return m;
	}
}

void dumpFbx(const std::string& path, int deep)
{
	File f;
	if (!f.open(path))
	{
		return;
	}
	std::printf("scale %g up %d\n", f.scale, f.upAxis);
	std::function<void(const Node&, int)> show = [&](const Node& n, int in) {
		std::printf("%*s%s", in * 2, "", n.name.c_str());
		for (size_t i = 0; i < n.props.size() && i < 8; ++i)
		{
			const Prop& p = n.props[i];
			if (p.kind == 'S' || p.kind == 'R')
			{
				std::printf(" '%s'", p.text.substr(0, 40).c_str());
			}
			else if (!p.many.empty())
			{
				std::printf(" [%zu: %g %g %g]", p.many.size(), p.many[0], p.many.size() > 1 ? p.many[1] : 0, p.many.size() > 2 ? p.many[2] : 0);
			}
			else
			{
				std::printf(" %.6g", p.number);
			}
		}
		std::printf("\n");
		if (in < deep)
		{
			for (const Node& k : n.kids)
			{
				show(k, in + 1);
			}
		}
	};
	for (const Node& k : f.root.kids)
	{
		show(k, 0);
	}
}

bool readFigure(const std::string& path, Figure& out)
{
	File f;
	if (!f.open(path))
	{
		return false;
	}
	const M34 home = f.home();
	// The bones: every limb of the scene, parents first.
	std::map<int64_t, int> boneOf;
	std::function<void(int64_t, int)> walk = [&](int64_t id, int parent) {
		for (const auto& [kid, by] : f.under[id])
		{
			const auto it = f.things.find(kid);
			if (it == f.things.end() || it->second->name != "Model" || !by.empty())
			{
				continue;
			}
			const std::string sort = it->second->sort();
			int me = parent;
			if (sort != "Mesh")
			{
				me = static_cast<int>(out.bones.size());
				boneOf[kid] = me;
				Bone b;
				b.name = it->second->title();
				b.parent = parent;
				out.bones.push_back(b);
			}
			walk(kid, me);
		}
	};
	walk(0, -1);
	std::vector<bool> bound(out.bones.size(), false);
	// (Those that hold no skin are where the file's own pose has them.)
	std::map<int64_t, M34> posed;
	for (const auto& [id, n] : f.things)
	{
		if (n->name == "Pose")
		{
			for (const Node& k : n->kids)
			{
				if (k.name == "PoseNode" && k.kid("Node") && k.kid("Matrix"))
				{
					posed[k.kid("Node")->props[0].id] = matrix(k.many("Matrix"));
				}
			}
		}
	}
	for (const auto& [id, n] : f.things)
	{
		if (n->name != "Geometry" || n->sort() != "Mesh")
		{
			continue;
		}
		const std::vector<double>& v = n->many("Vertices");
		const std::vector<double>& idx = n->many("PolygonVertexIndex");
		const int base = static_cast<int>(out.points.size());
		std::vector<V3> pts(v.size() / 3);
		for (size_t i = 0; i < pts.size(); ++i)
		{
			pts[i] = {v[i * 3], v[i * 3 + 1], v[i * 3 + 2]};
		}
		out.weights.resize(out.weights.size() + pts.size());
		M34 meshAt;
		for (const auto& [skin, a] : f.under[id])
		{
			for (const auto& [cluster, b] : f.under[skin])
			{
				const Node* c = f.things.count(cluster) ? f.things[cluster] : nullptr;
				if (!c || c->sort() != "Cluster")
				{
					continue;
				}
				const M34 link = matrix(c->many("TransformLink"));
				meshAt = link * matrix(c->many("Transform"));
				for (const auto& [limb, e] : f.under[cluster])
				{
					const auto it = boneOf.find(limb);
					if (it == boneOf.end())
					{
						continue;
					}
					out.bones[static_cast<size_t>(it->second)].rest = straight(home * link);
					bound[static_cast<size_t>(it->second)] = true;
					const std::vector<double>& i = c->many("Indexes");
					const std::vector<double>& w = c->many("Weights");
					for (size_t k = 0; k < i.size() && k < w.size(); ++k)
					{
						out.weights[static_cast<size_t>(base + static_cast<int>(i[k]))].push_back({it->second, w[k]});
					}
				}
			}
		}
		const M34 put = home * meshAt;
		for (const V3& p : pts)
		{
			out.points.push_back(put * p);
		}
		// Its materials' names, in the order the faces count them.
		std::vector<int> part;
		for (const auto& [model, a] : f.over[id])
		{
			for (const auto& [kid, b] : f.under[model])
			{
				if (f.things.count(kid) && f.things[kid]->name == "Material")
				{
					part.push_back(static_cast<int>(out.parts.size()));
					out.parts.push_back(f.things[kid]->title());
				}
			}
		}
		if (part.empty())
		{
			part.push_back(static_cast<int>(out.parts.size()));
			out.parts.push_back("none");
		}
		out.faces.resize(out.parts.size());
		const Node* ln = n->kid("LayerElementNormal");
		const Node* lu = n->kid("LayerElementUV");
		const Node* lm = n->kid("LayerElementMaterial");
		const std::vector<double> none;
		const std::vector<double>& nv = ln ? ln->many("Normals") : none;
		const std::vector<double>& ni = ln ? ln->many("NormalsIndex") : none;
		const std::vector<double>& uv = lu ? lu->many("UV") : none;
		const std::vector<double>& ui = lu ? lu->many("UVIndex") : none;
		const std::vector<double>& mi = lm ? lm->many("Materials") : none;
		const bool nByPoint = ln && ln->word("MappingInformationType").find("Vertice") != std::string::npos;
		std::vector<Corner> face;
		size_t faceAt = 0;
		for (size_t i = 0; i < idx.size(); ++i)
		{
			int p = static_cast<int>(idx[i]);
			const bool last = p < 0;
			p = last ? -p - 1 : p;
			Corner c;
			c.point = base + p;
			const size_t nk = nByPoint ? static_cast<size_t>(p) : i;
			const size_t n0 = !ni.empty() ? static_cast<size_t>(ni[nk]) : nk;
			if (n0 * 3 + 2 < nv.size())
			{
				c.normal = unit(put.way({nv[n0 * 3], nv[n0 * 3 + 1], nv[n0 * 3 + 2]}));
			}
			const size_t u0 = !ui.empty() ? static_cast<size_t>(ui[i]) : i;
			if (u0 * 2 + 1 < uv.size())
			{
				c.u = uv[u0 * 2];
				c.v = 1 - uv[u0 * 2 + 1];
			}
			face.push_back(c);
			if (last)
			{
				const size_t m = mi.empty() ? 0 : static_cast<size_t>(mi.size() == 1 ? mi[0] : mi[faceAt]);
				auto& into = out.faces[static_cast<size_t>(part[std::min(m, part.size() - 1)])];
				for (size_t k = 2; k < face.size(); ++k)
				{
					into.push_back({face[0], face[k - 1], face[k]});
				}
				face.clear();
				++faceAt;
			}
		}
	}
	for (const auto& [id, b] : boneOf)
	{
		const size_t k = static_cast<size_t>(b);
		if (!bound[k] && posed.count(id))
		{
			out.bones[k].rest = straight(home * posed[id]);
			bound[k] = true;
		}
	}
	return !out.points.empty();
}

bool readMotion(const std::string& path, Motion& out)
{
	File f;
	if (!f.open(path))
	{
		return false;
	}
	const M34 home = f.home();
	constexpr double TICKS = 46186158000.0;
	struct Limb
	{
		V3 t, r, s{1, 1, 1}, pre, post;
		const Node* curves[9] = {};
	};
	std::vector<Limb> limbs;
	std::function<void(int64_t, int)> walk = [&](int64_t id, int parent) {
		for (const auto& [kid, by] : f.under[id])
		{
			const auto it = f.things.find(kid);
			if (it == f.things.end() || it->second->name != "Model" || !by.empty())
			{
				continue;
			}
			const int me = static_cast<int>(limbs.size());
			Limb l;
			l.t = prop3(*it->second, "Lcl Translation", {});
			l.r = prop3(*it->second, "Lcl Rotation", {});
			l.s = prop3(*it->second, "Lcl Scaling", {1, 1, 1});
			l.pre = prop3(*it->second, "PreRotation", {});
			l.post = prop3(*it->second, "PostRotation", {});
			for (const auto& [node, which] : f.under[kid])
			{
				if (!f.things.count(node) || f.things[node]->name != "AnimationCurveNode")
				{
					continue;
				}
				const int g = which == "Lcl Translation" ? 0 : which == "Lcl Rotation" ? 1 : which == "Lcl Scaling" ? 2 : -1;
				for (const auto& [curve, axis] : f.under[node])
				{
					if (g >= 0 && f.things.count(curve) && f.things[curve]->name == "AnimationCurve")
					{
						const int k = axis == "d|X" ? 0 : axis == "d|Y" ? 1 : 2;
						l.curves[g * 3 + k] = f.things[curve];
					}
				}
			}
			limbs.push_back(l);
			out.names.push_back(it->second->title());
			out.parents.push_back(parent);
			walk(kid, me);
		}
	};
	walk(0, -1);
	double first = 1e300, last = -1e300;
	for (const Limb& l : limbs)
	{
		for (const Node* c : l.curves)
		{
			if (c && !c->many("KeyTime").empty())
			{
				first = std::min(first, c->many("KeyTime").front());
				last = std::max(last, c->many("KeyTime").back());
			}
		}
	}
	if (first > last)
	{
		return false;
	}
	out.seconds = (last - first) / TICKS;
	out.frames = static_cast<int>(std::lround(out.seconds * 30)) + 1;
	const auto at = [](const Node* c, double time, double other) {
		if (!c)
		{
			return other;
		}
		const std::vector<double>& t = c->many("KeyTime");
		const std::vector<double>& v = c->many("KeyValueFloat");
		const size_t k = static_cast<size_t>(std::lower_bound(t.begin(), t.end(), time) - t.begin());
		if (k == 0)
		{
			return v.front();
		}
		if (k >= t.size())
		{
			return v.back();
		}
		return mix(v[k - 1], v[k], (time - t[k - 1]) / (t[k] - t[k - 1]));
	};
	out.world.resize(static_cast<size_t>(out.frames));
	for (int i = 0; i < out.frames; ++i)
	{
		const double time = first + i * TICKS / 30;
		std::vector<M34>& w = out.world[static_cast<size_t>(i)];
		std::vector<M34> raw(limbs.size());
		w.resize(limbs.size());
		for (size_t k = 0; k < limbs.size(); ++k)
		{
			const Limb& l = limbs[k];
			const V3 t{at(l.curves[0], time, l.t.x), at(l.curves[1], time, l.t.y), at(l.curves[2], time, l.t.z)};
			const V3 r{at(l.curves[3], time, l.r.x), at(l.curves[4], time, l.r.y), at(l.curves[5], time, l.r.z)};
			const V3 s{at(l.curves[6], time, l.s.x), at(l.curves[7], time, l.s.y), at(l.curves[8], time, l.s.z)};
			M34 m = frame(euler(l.pre) * euler(r) * inv(euler(l.post)), t);
			m.x = m.x * s.x;
			m.y = m.y * s.y;
			m.z = m.z * s.z;
			raw[k] = out.parents[k] >= 0 ? raw[static_cast<size_t>(out.parents[k])] * m : m;
			w[k] = straight(home * raw[k]);
		}
	}
	return true;
}
