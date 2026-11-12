// Which of the game's own servers Play joins (WowServers), the cases of the Godot game's
// tests/unit/test_official_servers.gd, and the shipped data/online/servers.json.
#include "../Source/WorldOfWarriors/Rules/WowServers.h"
#include "harness.h"

#include <string>

using namespace Wow;

namespace
{
Json::Value List(const std::string& Host)
{
	Json::Value V;
	Json::Parse(R"({"host": ")" + Host + R"(", "servers": [
		{"map": "riyadh", "match": "op", "port": 7801},
		{"map": "cairo", "match": "op", "port": 7802},
		{"map": "riyadh", "match": "tdm", "port": 7811}]})", V);
	return V;
}
} // namespace

TEST(servers_same_map_and_mode)
{
	const Servers::Server S = Servers::Find(List("203.0.113.7"), "cairo", "op");
	Check(S.Address == "203.0.113.7" && S.Port == 7802 && S.Map == "cairo" && S.Match == "op", "cairo op joins cairo's op server");
}

TEST(servers_other_map_same_mode)
{
	const Servers::Server S = Servers::Find(List("203.0.113.7"), "baghdad", "op");
	Check(S.Port == 7801 && S.Map == "riyadh", "a map with no server joins the mode's first");
}

TEST(servers_none)
{
	Check(!Servers::Find(List(""), "riyadh", "op").Found(), "no host set: played on the device");
	Check(!Servers::Find(List("203.0.113.7"), "riyadh", "story").Found(), "a mode with no server: none");
}

TEST(servers_shipped_file)
{
	std::string Dir = __FILE__;
	Dir = Dir.substr(0, Dir.find_last_of("/\\") + 1);
	Json::Value All;
	Check(Json::ParseFile(Dir + "../../data/online/servers.json", All) && All.Has("host") && All["servers"].Size() >= 1,
		"data/online/servers.json reads as the list");
	int Ports = 0;
	for (const Json::Value& S : All["servers"].L)
	{
		Ports += S["port"].Int() > 1024 ? 1 : 0;
	}
	Check(Ports == static_cast<int>(All["servers"].Size()), "every server on its own port above 1024");
}
