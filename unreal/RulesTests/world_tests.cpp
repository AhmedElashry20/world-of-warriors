// The Arab world's map (WowWorld, WowJson): read from the Godot game's data/world/arab_world.json and
// checked against the Godot game's own answers for 18 city pairs (data/world_distances.tsv, written
// by tools/world_fixture.gd).
#include "../Source/WorldOfWarriors/Rules/WowWorld.h"
#include "harness.h"

#include <fstream>
#include <sstream>
#include <string>
#include <vector>

using namespace Wow;

namespace
{
std::string Here()
{
	std::string Dir = __FILE__;
	return Dir.substr(0, Dir.find_last_of("/\\") + 1);
}

const World::Map& TheMap()
{
	static World::Map M;
	static bool bLoaded = false;
	if (!bLoaded)
	{
		bLoaded = true;
		M.LoadFile(Here() + "../../data/world/arab_world.json");
	}
	return M;
}

std::vector<std::vector<std::string>> Fixture()
{
	std::ifstream F(Here() + "data/world_distances.tsv");
	std::vector<std::vector<std::string>> Rows;
	std::string Line;
	while (std::getline(F, Line))
	{
		if (Line.empty() || (Line[0] == '#' && Line.rfind("#counts", 0) != 0))
		{
			continue;
		}
		std::vector<std::string> Cells;
		std::stringstream S(Line);
		std::string C;
		while (std::getline(S, C, '\t'))
		{
			Cells.push_back(C);
		}
		Rows.push_back(Cells);
	}
	return Rows;
}
} // namespace

TEST(json_reads_values)
{
	Json::Value V;
	Check(Json::Parse(R"({"a": [1, -2.5e1, true, null], "t": "مصر 🌴", "o": {}})", V), "a JSON object reads");
	Check(V["a"].Size() == 4 && V["a"].At(1).Num() == -25.0 && V["a"].At(2).Truth() && V["a"].At(3).K == Json::Value::Kind::Null, "list, numbers, bool, null");
	Check(V["t"].Str() == "\xd9\x85\xd8\xb5\xd8\xb1 \xf0\x9f\x8c\xb4", "\\u escapes to UTF-8 (Arabic, a surrogate pair)");
	Check(V["o"].K == Json::Value::Kind::Object && V["none"].K == Json::Value::Kind::Null, "an empty object; a missing key is null");
	std::string Err;
	Check(!Json::Parse("{\"a\": [1, 2}", V, &Err) && !Err.empty(), "a broken one fails, saying where (" + Err + ")");
	Check(!Json::Parse("1 2", V), "more after the value fails");
}

TEST(world_loads_the_godot_file)
{
	const World::Map& M = TheMap();
	const auto Rows = Fixture();
	Check(!Rows.empty() && Rows[0].size() == 5 && Rows[0][0] == "#counts", "the fixture is there");
	if (Rows.empty() || Rows[0].size() < 5)
	{
		return;
	}
	Check(M.Countries().size() == std::stoul(Rows[0][1]), "countries as the Godot game's (" + std::to_string(M.Countries().size()) + ")");
	Check(M.Places().size() == std::stoul(Rows[0][2]), "places as the Godot game's (" + std::to_string(M.Places().size()) + ")");
	Check(M.Roads() == std::stoul(Rows[0][3]), "roads as the Godot game's");
	Check(M.RoadNodes() == std::stoul(Rows[0][4]), "road nodes as the Godot game's (" + std::to_string(M.RoadNodes()) + ")");
	const World::Place* Cairo = M.Find("القاهرة");
	Check(Cairo && Cairo->Name == "Cairo" && Cairo->Country == "EG", "a place by its Arabic name");
	const World::Place* Riyadh = M.Capital("SA");
	Check(Riyadh && Riyadh->Name == "Riyadh", "Saudi Arabia's capital");
}

TEST(world_distances_match_godot)
{
	const World::Map& M = TheMap();
	int Pairs = 0;
	for (const auto& R : Fixture())
	{
		if (R.size() != 6)
		{
			continue;
		}
		++Pairs;
		const World::Place* A = M.Find(R[0]);
		const World::Place* B = M.Find(R[1]);
		Check(A && B, R[0] + " and " + R[1] + " are on the map");
		if (!A || !B)
		{
			continue;
		}
		const World::Way W = M.Distance(*A, *B);
		const double Km = std::stod(R[2]);
		// (Godot keeps the road nodes in 32-bit floats; here doubles: well under a kilometre apart.)
		Near(W.Km, Km, R[0] + " to " + R[1] + ": " + std::to_string(W.Km) + " km against " + R[2], 0.5 + Km * 0.0005);
		Check(W.bByRoad == (R[3] == "1"), R[0] + " to " + R[1] + ": by road as in Godot");
		Near(World::TravelMinutes(W.Km), std::stod(R[4]), R[0] + " to " + R[1] + ": minutes", 0.02);
		const std::size_t Points = M.Route(*A, *B).size();
		Check(Points == std::stoul(R[5]) || (Points > 0 && R[5] != "0"), R[0] + " to " + R[1] + ": a route where Godot has one (" + std::to_string(Points) + " points against " + R[5] + ")");
	}
	Check(Pairs == 18, "18 pairs checked");
}

TEST(world_travel_minutes)
{
	Near(World::TravelMinutes(0.0), 5.0, "next door: 5 minutes");
	Near(World::TravelMinutes(921.4), 11.143, "Riyadh to Jeddah's 921 km: about 11 minutes", 0.01);
	Near(World::TravelMinutes(5000.0), 15.0, "never over 15");
}

namespace
{
const World::Districts& TheDistricts()
{
	static World::Districts D;
	static bool bLoaded = false;
	if (!bLoaded)
	{
		bLoaded = true;
		D.LoadFile(Here() + "../../data/world/districts.json", TheMap());
	}
	return D;
}

std::vector<std::vector<std::string>> DistrictFixture()
{
	std::ifstream F(Here() + "data/world_districts.tsv");
	std::vector<std::vector<std::string>> Rows;
	std::string Line;
	while (std::getline(F, Line))
	{
		if (Line.empty() || Line[0] == '#')
		{
			continue;
		}
		std::vector<std::string> Cells;
		std::stringstream S(Line);
		std::string C;
		while (std::getline(S, C, '\t'))
		{
			Cells.push_back(C);
		}
		Rows.push_back(Cells);
	}
	return Rows;
}
} // namespace

// The playable districts (data/world/districts.json) against the Godot game's WorldDistricts
// (data/world_districts.tsv, written by tools/world_fixture.gd).
TEST(world_districts_belong_to_godots_cities)
{
	const World::Map& M = TheMap();
	const World::Districts& D = TheDistricts();
	int Seen = 0;
	for (const auto& R : DistrictFixture())
	{
		if (R.size() != 4 || R[0] != "in")
		{
			continue;
		}
		++Seen;
		const World::District* X = D.Find(R[1]);
		Check(X != nullptr && X->Place >= 0, R[1] + " is on the map, in a city");
		if (!X || X->Place < 0)
		{
			continue;
		}
		const World::Place& P = M.Places()[static_cast<std::size_t>(X->Place)];
		Check(P.Name == R[2] && P.Country == R[3], R[1] + " is in " + R[2] + ", " + R[3] + " (got " + P.Name + ", " + P.Country + ")");
	}
	Check(Seen >= 15 && static_cast<std::size_t>(Seen) == D.List().size(), "every district checked (" + std::to_string(Seen) + ")");
	const World::District* Tripoli = D.Find("tripoli");
	Check(Tripoli && Tripoli->Place >= 0 && M.Places()[static_cast<std::size_t>(Tripoli->Place)].Country == "LY", "Tripoli is Libya's, not Lebanon's");
	const World::District* Riyadh = D.Find("riyadh");
	Check(Riyadh && D.InCity(Riyadh->Place).size() == 2, "Riyadh has its two districts");
	Check(D.InCity(-1).empty(), "no city: no districts");
}

TEST(world_district_travel_matches_godot)
{
	const World::Map& M = TheMap();
	const World::Districts& D = TheDistricts();
	int Seen = 0;
	for (const auto& R : DistrictFixture())
	{
		if (R.size() != 6 || R[0] != "go")
		{
			continue;
		}
		++Seen;
		const World::Travel T = D.Between(M, R[1], R[2]);
		Check(T.bKnown, R[1] + " to " + R[2] + ": known");
		const double Km = std::stod(R[3]);
		Near(T.Km, Km, R[1] + " to " + R[2] + ": " + std::to_string(T.Km) + " km against " + R[3], 0.5 + Km * 0.0005);
		Check(T.bByRoad == (R[4] == "1"), R[1] + " to " + R[2] + ": by road as in Godot");
		Near(T.Minutes, std::stod(R[5]), R[1] + " to " + R[2] + ": minutes", 0.02);
	}
	Check(Seen == 10, "10 travels checked");
	Check(!D.Between(M, "riyadh", "nowhere").bKnown, "an unknown district: no travel");
	const World::Travel Same = D.Between(M, "riyadh", "riyadh_olaya");
	Check(Same.bKnown && Same.Km == 0.0 && Same.Minutes == World::MinutesBase, "two districts of one city: the shortest travel");
}
