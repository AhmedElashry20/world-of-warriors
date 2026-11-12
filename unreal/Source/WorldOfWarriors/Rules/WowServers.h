// World of Warriors: the game's own servers (core/net/official_servers.gd, OfficialServers), standard
// C++: data/online/servers.json names one host and, on it, one server process for each map and mode on
// its own port. Play joins the one for that map and mode, else the same mode on another map; with no
// host set (or none answering) the match is played on the device with bots.
#pragma once

#include "WowJson.h"

#include <string>

namespace Wow::Servers
{

struct Server
{
	std::string Address;
	int Port = 0;
	std::string Map;
	std::string Match;
	bool Found() const { return !Address.empty(); }
};

// The server for Map in Match from the parsed servers.json; not Found() when there is none.
Server Find(const Json::Value& List, const std::string& Map, const std::string& Match);

} // namespace Wow::Servers
