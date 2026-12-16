// World of Warriors: the compass strip across the top of the screen (PROJECT_NOTES.md section 4's HUD;
// the Godot test bed's scenes/range/hud_compass.gd), standard C++. The heading the view faces in
// the middle, ticks every 5 degrees, numbers every 15, the eight winds named, fading towards the
// ends; marks (objectives) at their bearing.
//
// Rules axes: north is -Z, east is +X; headings are degrees clockwise from north, 0 .. 360.
#pragma once

#include "WowMath.h"

#include <vector>

namespace Wow::Compass
{

constexpr double Span = 120.0;  // degrees the strip shows, centred on the heading

// The heading of a way (any length; level part only; straight up or down: 0).
double HeadingOf(const Vec3& Forward);
// The bearing from `From` to `To` (level), and how far off the heading `H` it is (-180 .. 180).
double BearingTo(const Vec3& From, const Vec3& To);
double OffHeading(double H, double Bearing);

enum class TickKind : int { Minor, Number, Wind, Cardinal };

struct Tick
{
	int Degrees = 0;         // 0 .. 355
	double Offset = 0.0;     // degrees from the middle (-Span/2 .. Span/2)
	TickKind Kind = TickKind::Minor;
	double Alpha = 1.0;      // fades to 0 at the ends
	const char* WindKey = nullptr;  // the wind's string key (compass.n ... compass.nw), winds only
};
// The strip's ticks at heading `H`, left to right.
std::vector<Tick> Ticks(double H);

// Gunfire on the strip (as CoD Mobile marks it): an enemy heard firing `AgeSeconds` ago,
// `Distance` metres off, shows at its bearing this strongly (0: not at all; beyond GunfireShown
// seconds or GunfireHeard metres), stronger the nearer and the newer.
constexpr double GunfireShown = 2.5;
constexpr double GunfireHeard = 90.0;
double GunfireStrength(double AgeSeconds, double Distance);

// Where a mark at `Offset` degrees sits along a strip `Width` wide (0 at the left edge), or
// whether it is beyond the strip (then it is not drawn).
bool Place(double Offset, double Width, double& OutX);

}  // namespace Wow::Compass
