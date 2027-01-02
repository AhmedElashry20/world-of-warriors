// Finds the graphics levels this machine can hold: the city before it (the menu's, or the match behind the
// settings) is drawn at level High for two seconds, and the levels and the picture's size are reckoned from
// what a frame took (Rules/WowMachine.h). Once by itself at the first start, and whenever the player asks.
#pragma once

#include "CoreMinimal.h"
#include "Scalability.h"

class FWowFitting
{
public:
	void Begin();
	// Each frame. `bQuiet`: nothing else is going on (no map is being opened).
	void Step(UWorld* World, bool bQuiet);
	bool IsOn() const { return Began > 0.0; }
	// Phones and consoles are known machines, and tests want what they asked for.
	static bool CanMeasure();
	// A phone at its first start: the levels, the frames a second and the picture's size of its plan.
	static void ByPlan();

private:
	void End(bool bKeep);

	double Began = 0.0;
	double Quiet = 0.0;
	double Sum = 0.0;
	double SumGpu = 0.0;
	double Pixels = 0.0;
	int32 Counted = 0;
	bool bHeld = false;
	Scalability::FQualityLevels Before;
};
