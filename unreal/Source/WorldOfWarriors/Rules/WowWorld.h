// World of Warriors: the Arab world's map, standard C++ (core/world/arab_world.gd, ArabWorld): the
// countries, their cities and towns and the main roads, read from data/world/arab_world.json (the
// Godot game's own file, made from the owner's OpenStreetMap extracts by tools/maps/). A road graph,
// distance along the roads (Dijkstra), the way, and the travel time between cities (5 to 15 real
// minutes, the owner's design). Positions in kilometres on a flat projection round ProjCentre (east
// +x, north -y), as the Godot game's.
#pragma once

#include "WowJson.h"

#include <cstdint>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

namespace Wow::World
{

constexpr double ProjLat = 25.0;
constexpr double ProjLon = 20.0;
constexpr double KmPerDegLat = 110.57;
// A city further than this from every road is reached across country, at OffRoadFactor the line.
constexpr double RoadReach = 40.0;
constexpr double OffRoadFactor = 1.4;
constexpr double MinutesBase = 5.0;
constexpr double MinutesMost = 15.0;
constexpr double MinutesKm = 150.0;

struct Km
{
	double X = 0.0;
	double Y = 0.0;
};
double Dist(Km A, Km B);

Km Project(double Lat, double Lon);
// Real minutes of travel for Km of road.
double TravelMinutes(double RoadKm);

struct Place
{
	std::string Name;
	std::string NameAr;
	std::string Kind;  // city, town...
	std::int64_t Population = 0;
	bool bCapital = false;
	double Lat = 0.0;
	double Lon = 0.0;
	std::string Country;  // ISO code
	Km At() const { return Project(Lat, Lon); }
};

struct Country
{
	std::string Iso;
	std::string Name;
	std::string NameAr;
};

struct Way
{
	double Km = 0.0;
	bool bByRoad = false;
};

class Map
{
public:
	// From the parsed arab_world.json; false when it is not one.
	bool Load(const Json::Value& Data);
	bool LoadFile(const std::string& Path);

	const std::vector<Place>& Places() const { return PlaceList; }
	const std::vector<Country>& Countries() const { return CountryList; }
	std::size_t RoadNodes() const { return Nodes.size(); }
	std::size_t Roads() const { return RoadCount; }

	// The place called Name (English or Arabic), the first (most populous) of that name; null if none.
	const Place* Find(const std::string& Name) const;
	// The country's capital (tagged so), or its most populous place; null when it has none.
	const Place* Capital(const std::string& Iso) const;

	// Along the main roads where both are near one and the roads join them, else across country.
	Way Distance(const Place& A, const Place& B) const;
	// The way along the roads, points in km from A to B; empty when not by road.
	std::vector<Km> Route(const Place& A, const Place& B) const;

private:
	std::vector<Place> PlaceList;
	std::vector<Country> CountryList;
	std::vector<Km> Nodes;
	std::vector<std::vector<std::pair<std::size_t, double>>> Edges;
	std::size_t RoadCount = 0;

	// The road node nearest to P, and how far; (npos, inf) with no roads.
	std::pair<std::size_t, double> NearestNode(Km P) const;
	// Dijkstra; Came gets each reached node's previous one when given.
	double Shortest(std::size_t From, std::size_t To, std::unordered_map<std::size_t, std::size_t>* Came) const;
};

} // namespace Wow::World
