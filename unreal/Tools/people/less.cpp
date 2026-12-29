#include "less.h"

#include <map>
#include <queue>
#include <set>

namespace
{
	// How far a point lies from a set of planes, squared and summed.
	struct Planes
	{
		double a[10] = {0};
		void add(const V3& n, double d, double w)
		{
			const double v[4] = {n.x, n.y, n.z, d};
			int k = 0;
			for (int i = 0; i < 4; ++i)
			{
				for (int j = i; j < 4; ++j)
				{
					a[k++] += v[i] * v[j] * w;
				}
			}
		}
		void add(const Planes& o)
		{
			for (int k = 0; k < 10; ++k)
			{
				a[k] += o.a[k];
			}
		}
		double at(const V3& p) const
		{
			return a[0] * p.x * p.x + 2 * a[1] * p.x * p.y + 2 * a[2] * p.x * p.z + 2 * a[3] * p.x + a[4] * p.y * p.y + 2 * a[5] * p.y * p.z + 2 * a[6] * p.y + a[7] * p.z * p.z + 2 * a[8] * p.z + a[9];
		}
	};
}

Mesh fewer(const Mesh& m, size_t want)
{
	// Corners at one place are one node, however many pictures meet there.
	std::map<std::array<int64_t, 3>, int> place;
	std::vector<int> node(m.p.size());
	std::vector<V3> at;
	for (size_t i = 0; i < m.p.size(); ++i)
	{
		const auto [it, fresh] = place.try_emplace({std::llround(m.p[i].x * 1e5), std::llround(m.p[i].y * 1e5), std::llround(m.p[i].z * 1e5)}, static_cast<int>(at.size()));
		if (fresh)
		{
			at.push_back(m.p[i]);
		}
		node[i] = it->second;
	}
	std::vector<std::array<int, 3>> tri = m.tri;
	std::vector<uint8_t> dead(tri.size(), 0);
	std::vector<std::set<int>> round(at.size());
	std::vector<Planes> q(at.size());
	const auto way = [&](const std::array<int, 3>& t) {
		const V3 &a = at[static_cast<size_t>(node[static_cast<size_t>(t[0])])], &b = at[static_cast<size_t>(node[static_cast<size_t>(t[1])])], &c = at[static_cast<size_t>(node[static_cast<size_t>(t[2])])];
		return cross(b - a, c - a);
	};
	std::map<std::pair<int, int>, std::pair<int, V3>> edge;
	size_t live = 0;
	for (size_t t = 0; t < tri.size(); ++t)
	{
		const int n[3] = {node[static_cast<size_t>(tri[t][0])], node[static_cast<size_t>(tri[t][1])], node[static_cast<size_t>(tri[t][2])]};
		if (n[0] == n[1] || n[1] == n[2] || n[0] == n[2])
		{
			dead[t] = 1;
			continue;
		}
		++live;
		const V3 c = way(tri[t]);
		const double area = len(c);
		const V3 u = unit(c);
		for (size_t i = 0; i < 3; ++i)
		{
			round[static_cast<size_t>(n[i])].insert(static_cast<int>(t));
			q[static_cast<size_t>(n[i])].add(u, -dot(u, at[static_cast<size_t>(n[0])]), area);
			auto& e = edge[{std::min(n[i], n[(i + 1) % 3]), std::max(n[i], n[(i + 1) % 3])}];
			++e.first;
			e.second = u;
		}
	}
	for (const auto& [e, f] : edge)
	{
		if (f.first == 1)
		{
			// (An open edge keeps its line.)
			const V3 a = at[static_cast<size_t>(e.first)], b = at[static_cast<size_t>(e.second)], n = unit(cross(b - a, f.second));
			const double l = len(b - a);
			q[static_cast<size_t>(e.first)].add(n, -dot(n, a), l * l * 4);
			q[static_cast<size_t>(e.second)].add(n, -dot(n, a), l * l * 4);
		}
	}
	struct Close { double cost; int from, to; int age; };
	const auto later = [](const Close& a, const Close& b) { return a.cost > b.cost; };
	std::priority_queue<Close, std::vector<Close>, decltype(later)> todo(later);
	std::vector<int> age(at.size(), 0);
	const auto offer = [&](int a, int b) {
		Planes s = q[static_cast<size_t>(a)];
		s.add(q[static_cast<size_t>(b)]);
		// (A little for its length too: flat cloth is thinned evenly.)
		const double l = dot(at[static_cast<size_t>(a)] - at[static_cast<size_t>(b)], at[static_cast<size_t>(a)] - at[static_cast<size_t>(b)]);
		todo.push({s.at(at[static_cast<size_t>(b)]) + l * l * 1e-3, a, b, age[static_cast<size_t>(a)] + age[static_cast<size_t>(b)]});
		todo.push({s.at(at[static_cast<size_t>(a)]) + l * l * 1e-3, b, a, age[static_cast<size_t>(a)] + age[static_cast<size_t>(b)]});
	};
	for (const auto& [e, f] : edge)
	{
		offer(e.first, e.second);
	}
	while (live > want && !todo.empty())
	{
		const Close c = todo.top();
		todo.pop();
		const size_t a = static_cast<size_t>(c.from), b = static_cast<size_t>(c.to);
		if (age[a] + age[b] != c.age || round[a].empty() || round[b].empty())
		{
			continue;
		}
		// Each picture's corner here must have one to become over there.
		std::map<int, int> as;
		for (const int t : round[a])
		{
			const auto& k = tri[static_cast<size_t>(t)];
			for (size_t i = 0; i < 3; ++i)
			{
				for (size_t j = 0; j < 3; ++j)
				{
					if (node[static_cast<size_t>(k[i])] == c.from && node[static_cast<size_t>(k[j])] == c.to)
					{
						as[k[i]] = k[j];
					}
				}
			}
		}
		bool fine = !as.empty();
		for (const int t : round[a])
		{
			auto k = tri[static_cast<size_t>(t)];
			bool both = false;
			int mine = 0;
			for (size_t i = 0; i < 3; ++i)
			{
				both = both || node[static_cast<size_t>(k[i])] == c.to;
				mine = node[static_cast<size_t>(k[i])] == c.from ? static_cast<int>(i) : mine;
			}
			if (both || !fine)
			{
				continue;
			}
			const auto it = as.find(k[static_cast<size_t>(mine)]);
			if (it == as.end())
			{
				fine = false;
				break;
			}
			const V3 was = way(k);
			k[static_cast<size_t>(mine)] = it->second;
			const V3 is = way(k);
			fine = dot(was, is) > 0.25 * len(was) * len(is);
		}
		if (!fine)
		{
			continue;
		}
		const std::set<int> mine = round[a];
		for (const int t : mine)
		{
			auto& k = tri[static_cast<size_t>(t)];
			bool both = false;
			for (const int i : k)
			{
				both = both || node[static_cast<size_t>(i)] == c.to;
			}
			if (both)
			{
				dead[static_cast<size_t>(t)] = 1;
				--live;
				for (const int i : k)
				{
					round[static_cast<size_t>(node[static_cast<size_t>(i)])].erase(t);
				}
				continue;
			}
			for (int& i : k)
			{
				i = node[static_cast<size_t>(i)] == c.from ? as[i] : i;
			}
			round[b].insert(t);
		}
		round[a].clear();
		q[b].add(q[a]);
		++age[a];
		++age[b];
		std::set<int> near;
		for (const int t : round[b])
		{
			for (const int i : tri[static_cast<size_t>(t)])
			{
				near.insert(node[static_cast<size_t>(i)]);
			}
		}
		near.erase(c.to);
		for (const int n : near)
		{
			offer(c.to, n);
		}
	}
	Mesh out;
	std::vector<int> again(m.p.size(), -1);
	for (size_t t = 0; t < tri.size(); ++t)
	{
		if (dead[t])
		{
			continue;
		}
		int k[3];
		for (size_t i = 0; i < 3; ++i)
		{
			const size_t v = static_cast<size_t>(tri[t][i]);
			if (again[v] < 0)
			{
				again[v] = out.add(m.p[v], m.n[v], m.u[v], m.v[v], m.hold[v], m.c[v], m.u1[v], m.v1[v]);
			}
			k[i] = again[v];
		}
		out.face(k[0], k[1], k[2], m.slot[t]);
	}
	return out;
}
