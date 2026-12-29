// World of Warriors: the city's pigeons (the test bed's core/match/flocks.gd), standard C++. By day a few
// flocks feed on its lanes and squares. Whoever runs into one puts it up, and it wheels over the roofs for
// all to see and hear: the city tells on him. Crouched he goes by them; a shot or a blast puts them up too.
// The server says when a flock goes up; they come down again by themselves.
#pragma once

#include "WowMath.h"

#include <cstddef>
#include <vector>

namespace Wow::Flocks
{

// How near (m) each gait puts them up; a shot, a blast.
constexpr double ReachSprint = 8.5;
constexpr double ReachRun = 6.0;
constexpr double ReachWalk = 3.2;
constexpr double ReachCrouch = 1.1;
constexpr double ReachCrawl = 0.6;
constexpr double Shot = 42.0;
constexpr double Blast = 85.0;
// Seconds in the air, and on the ground again before they can be put up once more.
constexpr double Up = 24.0;
constexpr double Calm = 6.0;
// Birds in a flock, how far they spread on the ground (m), how far out they wheel.
constexpr int Birds = 16;
constexpr double Spread = 2.3;
constexpr double Wheel = 11.0;

// How near someone who moves so puts them up (0: standing still, he does not). Speeds in m/s.
double ReachOf(double Speed, bool bSprinting, bool bCrouching, bool bProne);

class Flight
{
public:
	explicit Flight(std::vector<Vec3> Places);
	void Tick(double Dt);
	// The flocks that something at `At`, heard or seen within `Reach`, puts up; they are up from now.
	std::vector<size_t> Startle(const Vec3& At, double Reach);
	bool IsDown(size_t I) const { return I < Since.size() && Since[I] >= Up; }

private:
	std::vector<Vec3> Where;
	std::vector<double> Since;    // seconds since each went up
};

} // namespace Wow::Flocks
