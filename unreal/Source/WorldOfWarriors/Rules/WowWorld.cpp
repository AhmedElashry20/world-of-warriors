#include "WowWorld.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <functional>
#include <limits>
#include <queue>

namespace Wow::World
{
namespace
{
constexpr double Pi = 3.14159265358979323846;
constexpr std::size_t None = static_cast<std::size_t>(-1);
constexpr double Inf = std::numeric_limits<double>::infinity();
} // namespace

double Dist(Km A, Km B)
{
	return std::hypot(A.X - B.X, A.Y - B.Y);
}

Km Project(double Lat, double Lon)
{
	const double K = std::cos(ProjLat * Pi / 180.0) * KmPerDegLat;
	return Km{(Lon - ProjLon) * K, -(Lat - ProjLat) * KmPerDegLat};
}

double TravelMinutes(double RoadKm)
{
	return std::clamp(MinutesBase + RoadKm / MinutesKm, MinutesBase, MinutesMost);
}

bool Map::Load(const Json::Value& Data)
{
	*this = Map();
	if (Data.K != Json::Value::Kind::Object || Data["places"].K != Json::Value::Kind::List)
	{
		return false;
	}
	for (const Json::Value& C : Data["countries"].L)
	{
		CountryList.push_back(Country{C["iso"].Str(), C["name"].Str(), C["name_ar"].Str()});
	}
	for (const Json::Value& P : Data["places"].L)
	{
		Place X;
		X.Name = P["name"].Str();
		X.NameAr = P["name_ar"].Str();
		X.Kind = P["kind"].Str();
		X.Population = static_cast<std::int64_t>(P["population"].Num());
		X.bCapital = P["capital"].Truth();
		X.Lat = P["at"].At(0).Num();
		X.Lon = P["at"].At(1).Num();
		X.Country = P["country"].Str();
		PlaceList.push_back(std::move(X));
	}
	// Road points that are the same (lat, lon) to five places are one node: the extract keeps
	// junctions exact (the Godot game's key, "%.5f,%.5f").
	std::unordered_map<std::string, std::size_t> NodeOf;
	char Key[64];
	for (const Json::Value& R : Data["roads"].L)
	{
		++RoadCount;
		std::size_t Prev = None;
		for (const Json::Value& Q : R["pts"].L)
		{
			const double Lat = Q.At(0).Num();
			const double Lon = Q.At(1).Num();
			std::snprintf(Key, sizeof(Key), "%.5f,%.5f", Lat, Lon);
			auto It = NodeOf.find(Key);
			std::size_t N = 0;
			if (It == NodeOf.end())
			{
				N = Nodes.size();
				NodeOf.emplace(Key, N);
				Nodes.push_back(Project(Lat, Lon));
				Edges.emplace_back();
			}
			else
			{
				N = It->second;
			}
			if (Prev != None && Prev != N)
			{
				const double D = Dist(Nodes[Prev], Nodes[N]);
				Edges[Prev].emplace_back(N, D);
				Edges[N].emplace_back(Prev, D);
			}
			Prev = N;
		}
	}
	return true;
}

bool Map::LoadFile(const std::string& Path)
{
	Json::Value Data;
	return Json::ParseFile(Path, Data) && Load(Data);
}

const Place* Map::Find(const std::string& Name) const
{
	for (const Place& P : PlaceList)
	{
		if (P.Name == Name || P.NameAr == Name)
		{
			return &P;
		}
	}
	return nullptr;
}

const Place* Map::Capital(const std::string& Iso) const
{
	const Place* Best = nullptr;
	for (const Place& P : PlaceList)
	{
		if (P.Country != Iso)
		{
			continue;
		}
		if (P.bCapital)
		{
			return &P;
		}
		if (!Best)
		{
			Best = &P;
		}
	}
	return Best;
}

std::pair<std::size_t, double> Map::NearestNode(Km P) const
{
	std::size_t Best = None;
	double D2 = Inf;
	for (std::size_t i = 0; i < Nodes.size(); ++i)
	{
		const double Dx = Nodes[i].X - P.X;
		const double Dy = Nodes[i].Y - P.Y;
		const double D = Dx * Dx + Dy * Dy;
		if (D < D2)
		{
			D2 = D;
			Best = i;
		}
	}
	return {Best, std::sqrt(D2)};
}

double Map::Shortest(std::size_t From, std::size_t To, std::unordered_map<std::size_t, std::size_t>* Came) const
{
	if (From == To)
	{
		return 0.0;
	}
	std::vector<double> Best(Nodes.size(), Inf);
	using Item = std::pair<double, std::size_t>;
	std::priority_queue<Item, std::vector<Item>, std::greater<Item>> Heap;
	Best[From] = 0.0;
	Heap.emplace(0.0, From);
	while (!Heap.empty())
	{
		const auto [D, N] = Heap.top();
		Heap.pop();
		if (N == To)
		{
			return D;
		}
		if (D > Best[N])
		{
			continue;
		}
		for (const auto& [Next, Len] : Edges[N])
		{
			const double Nd = D + Len;
			if (Nd < Best[Next])
			{
				Best[Next] = Nd;
				if (Came)
				{
					(*Came)[Next] = N;
				}
				Heap.emplace(Nd, Next);
			}
		}
	}
	return Inf;
}

Way Map::Distance(const Place& A, const Place& B) const
{
	const Km Pa = A.At();
	const Km Pb = B.At();
	const double Straight = Dist(Pa, Pb) * OffRoadFactor;
	const auto [Na, Da] = NearestNode(Pa);
	const auto [Nb, Db] = NearestNode(Pb);
	if (Na == None || Da > RoadReach || Db > RoadReach)
	{
		return Way{Straight, false};
	}
	const double Road = Shortest(Na, Nb, nullptr);
	if (Road == Inf)
	{
		return Way{Straight, false};
	}
	return Way{Road + Da + Db, true};
}

std::vector<Km> Map::Route(const Place& A, const Place& B) const
{
	std::vector<Km> Out;
	const auto [Na, Da] = NearestNode(A.At());
	const auto [Nb, Db] = NearestNode(B.At());
	if (Na == None || Da > RoadReach || Db > RoadReach)
	{
		return Out;
	}
	std::unordered_map<std::size_t, std::size_t> Came;
	if (Shortest(Na, Nb, &Came) == Inf)
	{
		return Out;
	}
	Out.push_back(B.At());
	std::size_t N = Nb;
	while (true)
	{
		Out.push_back(Nodes[N]);
		if (N == Na)
		{
			break;
		}
		N = Came[N];
	}
	Out.push_back(A.At());
	std::reverse(Out.begin(), Out.end());
	return Out;
}

} // namespace Wow::World
