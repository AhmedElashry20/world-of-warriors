// Where on a map people can really go: open ground with a way to it from where the soldiers start.
// A mode's places (flags, zones) and a bot's landing are put there, whatever the city has built on
// the spot the rules named: a flag inside a shut house is nobody's.
#pragma once

#include "CoreMinimal.h"

namespace WowGround
{
	// The most open such ground within `Reach` cm of `Near`, room of `Radius` cm round it being best;
	// false: none (or a map without a navigation mesh).
	// `bSky`: with nothing over it (somebody is to come down there).
	WORLDOFWARRIORS_API bool Open(UWorld* World, const FVector& Near, double Reach, double Radius, FVector& Out, bool bSky = false);

	// The middles of the two sides' starts (tagged Team0, Team1); false: the map has none.
	WORLDOFWARRIORS_API bool Ends(UWorld* World, FVector (&Out)[2]);

	// Places between the two ends: `Shares` of the way from the first to the second and across it (in
	// half widths, right positive), each on open ground. Empty: the map has no ends.
	WORLDOFWARRIORS_API TArray<FVector> Between(UWorld* World, const TArray<FVector2D>& Shares, double Radius);
}
