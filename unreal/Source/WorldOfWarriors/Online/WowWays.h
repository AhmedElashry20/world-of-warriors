// The ways there are (WowWay.h), each in a file of its own; null: not in this build.
#pragma once

#include "Online/WowWay.h"

namespace WowWays
{
	TUniquePtr<FWowWay> Lan(UWowOnline& Online);      // WowWayLan.cpp
	TUniquePtr<FWowWay> Service(UWowOnline& Online);  // WowWayService.cpp
	// Epic's own is a module apart (Source/WorldOfWarriorsEpic), for the platforms its library is made for:
	// it says that it is here when it starts. Null: not in this build.
	using FMaker = TUniquePtr<FWowWay> (*)(UWowOnline& Online);
	WORLDOFWARRIORS_API extern FMaker EpicMaker;
	// Asks that device to come into this one's squad (the local network's way only).
	void Call(FWowWay& Lan, const FString& Id);
}
