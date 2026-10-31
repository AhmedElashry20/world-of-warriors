// The compass strip: headings clockwise from north (-Z), bearings to marks, the ticks across the
// strip (as the Godot test bed's hud_compass.gd draws them).
#include "../Source/WorldOfWarriors/Rules/WowCompass.h"
#include "harness.h"

#include <cmath>
#include <string>

using namespace Wow;

TEST(compass_headings_and_bearings)
{
	Near(Compass::HeadingOf({0.0, 0.0, -1.0}), 0.0, "facing -Z: north", 1e-9);
	Near(Compass::HeadingOf({1.0, 0.0, 0.0}), 90.0, "facing +X: east", 1e-9);
	Near(Compass::HeadingOf({0.0, 0.0, 1.0}), 180.0, "south", 1e-9);
	Near(Compass::HeadingOf({-1.0, 0.0, 0.0}), 270.0, "west", 1e-9);
	Near(Compass::HeadingOf({1.0, -5.0, -1.0}), 45.0, "looking down does not change it", 1e-9);
	Near(Compass::HeadingOf({0.0, 1.0, 0.0}), 0.0, "straight up: north", 1e-9);
	// The rules' yaw turns left (counter-clockwise from above): a quarter turn left faces west.
	Near(Compass::HeadingOf(Math::Direction(Math::Pi * 0.5, 0.0)), 270.0, "yaw +90 degrees: west", 1e-6);
	Near(Compass::BearingTo({10.0, 0.0, 10.0}, {20.0, 3.0, 0.0}), 45.0, "a mark north-east", 1e-9);
	Near(Compass::OffHeading(350.0, 10.0), 20.0, "across north: 20 to the right", 1e-9);
	Near(Compass::OffHeading(10.0, 350.0), -20.0, "and 20 to the left", 1e-9);
	Near(Compass::OffHeading(0.0, 180.0), 180.0, "behind", 1e-9);
	Check(std::isfinite(Compass::OffHeading(std::nan(""), 10.0)), "no number: still a number");
}

TEST(compass_ticks)
{
	const auto T = Compass::Ticks(0.0);
	Check(T.size() == 25, "120 degrees in 5s: 25 ticks");
	Check(T.front().Offset == -60.0 && T.back().Offset == 60.0, "from -60 to +60");
	const Compass::Tick& Mid = T[12];
	Check(Mid.Degrees == 0 && Mid.Kind == Compass::TickKind::Cardinal && std::string(Mid.WindKey) == "compass.n", "north in the middle, named");
	Near(Mid.Alpha, 1.0, "full in the middle", 1e-9);
	Near(T.front().Alpha, 0.0, "faded at the ends", 1e-9);
	Check(T.front().Degrees == 300 && T.back().Degrees == 60, "wrapped: 300 on the left, 60 on the right");
	bool bNe = false;
	bool bNumber = false;
	for (const auto& K : T)
	{
		bNe = bNe || (K.Degrees == 45 && K.Kind == Compass::TickKind::Wind && std::string(K.WindKey) == "compass.ne");
		bNumber = bNumber || (K.Degrees == 15 && K.Kind == Compass::TickKind::Number && K.WindKey == nullptr);
	}
	Check(bNe && bNumber, "45 is a named wind, 15 a number");
	const auto U = Compass::Ticks(93.0);
	Check(U.front().Offset >= -60.0 && U.back().Offset <= 60.0 && U.front().Degrees % 5 == 0, "an odd heading: ticks on the 5s within the span");
	double X = 0.0;
	Check(Compass::Place(0.0, 440.0, X) && X == 220.0, "the heading in the middle");
	Check(Compass::Place(60.0, 440.0, X) && X == 440.0, "the right edge");
	Check(!Compass::Place(61.0, 440.0, X), "beyond: not drawn");
}

TEST(compass_gunfire)
{
	Near(Compass::GunfireStrength(0.0, 10.0), 1.0, "a shot just now, near: full", 1e-9);
	Near(Compass::GunfireStrength(1.25, 10.0), 0.5, "half its time later: half", 1e-9);
	Check(Compass::GunfireStrength(2.6, 10.0) == 0.0, "after 2.5 s: gone");
	Check(Compass::GunfireStrength(0.0, 91.0) == 0.0, "beyond 90 m: not heard");
	Near(Compass::GunfireStrength(0.0, 90.0), 0.35, "at the edge of hearing: faint, not gone", 1e-9);
	Check(Compass::GunfireStrength(0.0, 30.0) > Compass::GunfireStrength(0.0, 60.0), "nearer: stronger");
	Check(Compass::GunfireStrength(-1.0, 10.0) == 0.0 && Compass::GunfireStrength(std::nan(""), 10.0) == 0.0, "nonsense: nothing");
}
