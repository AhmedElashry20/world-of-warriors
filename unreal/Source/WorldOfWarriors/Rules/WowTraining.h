// World of Warriors: what trains the skills as a body moves (the Godot test bed's player.gd
// meters), standard C++. Sprinting adds the metres times the effort; hard going that is not a
// sprint (sand, a slope, a headwind) adds (effort - 1) x 4 a metre to a march. Each full unit is
// one Progression::Train of that activity. Jumps, strikes and aimed hits train one unit each.
#pragma once

#include "WowRules.h"

#include <map>
#include <string>
#include <vector>

namespace Wow::Training
{

// The march counts effort above this (easy going adds nothing).
constexpr double MarchFrom = 1.05;

struct Meters
{
	double Sprint = 0.0;
	double March = 0.0;

	// One step of `Metres` on the ground: the activities that came due ("sprint", "march"), at most
	// a few (a teleport is not a marathon).
	std::vector<std::string> Step(double Metres, bool bSprinting, double Effort, const Balance& B);
};

// Training not yet sent to the backend, one batch per activity, summed (one event per batch, not
// per unit). A batch holds one day's practice and stays within one event's limits: at most
// MaxIntensity of intensity and MaxGain of each skill.
struct Batch
{
	std::string Activity;
	int Day = -1;
	double Intensity = 0.0;
	double Xp = 0.0;
	std::map<std::string, double> Gains;
};

struct Pending
{
	static constexpr double MaxIntensity = 10.0;
	static constexpr double MaxGain = 5.0;
	std::vector<Batch> Batches;

	// Adds one training (`R` from Progression::Train): the batches that must go now (the one this
	// would overfill, or another day's).
	std::vector<Batch> Add(const std::string& Activity, double Intensity, int Day, const Progression::TrainResult& R);
	// Everything held, and nothing left.
	std::vector<Batch> TakeAll();
	bool Empty() const { return Batches.empty(); }
};

// What `Trained` (the body) learned kept in `Into` (an older copy of the same character: a record
// read before the training reached the backend): each skill the higher (skills only grow), each
// activity's practice the later day's (or the larger on the same day), and the further level and
// experience with the points the extra levels gave. Attributes are not inferred from the body (a
// body may not have been built from this character yet): spent points are applied by name.
void Merge(Character& Into, const Character& Trained, const Balance& B);

} // namespace Wow::Training
