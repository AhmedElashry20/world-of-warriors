#include "WowServers.h"

namespace Wow::Servers
{

Server Find(const Json::Value& List, const std::string& Map, const std::string& Match)
{
	const std::string& Address = List["host"].Str();
	if (Address.empty())
	{
		return Server();
	}
	Server SameMode;
	for (const Json::Value& S : List["servers"].L)
	{
		if (S["match"].Str() != Match)
		{
			continue;
		}
		Server Found{Address, S["port"].Int(), S["map"].Str(), Match};
		if (Found.Map == Map)
		{
			return Found;
		}
		if (!SameMode.Found())
		{
			SameMode = Found;
		}
	}
	return SameMode;
}

} // namespace Wow::Servers
