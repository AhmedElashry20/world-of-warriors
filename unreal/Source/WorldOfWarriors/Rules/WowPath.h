// World of Warriors: how other soldiers are drawn from what the server sends, standard C++. Each
// place a soldier was at comes with the server's own time for it, and everybody is drawn at one
// moment a little in the past, between two places that are known: evenly, whatever the line does. That
// moment goes to the server with each shot, which puts the others back where they stood in it
// (Wow::PoseHistory), so what the shooter saw is what is judged.
// The Godot game drew others 100 ms back always (INTERP_DELAY); here it is as little as the line
// allows. Units and axes are the caller's.
#pragma once

#include "WowMath.h"

#include <deque>

namespace Wow::Net
{

struct Place
{
	double T = 0.0;  // the server's seconds
	Vec3 At;
	Vec3 Speed;
	double Yaw = 0.0;  // degrees
	double Pitch = 0.0;
};

// One soldier's last places, oldest first.
class Path
{
public:
	static constexpr std::size_t Most = 48;
	// The server sends a place each of its ticks while the soldier moves and none while it stands: a
	// gap after a place at rest is standing still until this long before the next.
	static constexpr double Tick = 1.0 / 60.0;
	static constexpr double Rest = 5.0;        // slower than this is standing
	static constexpr double Onward = 0.15;     // how long it is taken on along its way when no word comes
	static constexpr double Jump = 400.0;      // moved further than this between two places: it was put there

	// False when it is older than the newest known (dropped).
	bool Add(const Place& P);
	// Where it was at T; false when nothing is known.
	bool At(double T, Place& Out) const;
	bool IsEmpty() const { return Places.empty(); }
	const Place& Newest() const { return Places.back(); }
	void Clear() { Places.clear(); }

private:
	std::deque<Place> Places;
};

// How far in the past to draw everybody: enough that the next place is nearly always there in time.
// Follows the line (a steady one: about 40 ms; a rough one: more), slowly, so that it is not seen.
class Behind
{
public:
	static constexpr double Least = 0.035;
	static constexpr double Longest = 0.2;
	static constexpr double Start = 0.08;

	// A place came at `Now` (the server's time, as this machine reckons it) for a soldier whose place
	// before it was `Before`: until this one came, it could be drawn between known places only up to then.
	void Heard(double Before, double Now);
	void Step(double Seconds);
	double Get() const { return Shown; }

private:
	double Wanted = Start;
	double Shown = Start;
};

// A player's moves reach the server unevenly, but were made evenly: each is dated by the player's own
// clock, brought to the server's by the usual difference between the two. Others draw them at those
// times and the pose log keeps them at those times, so an uneven line is not seen as an uneven walk.
class Timeline
{
public:
	static constexpr double Lost = 0.25;  // further off than this is a new clock (or a long stall)

	// The server's time of a move made at `Own` on the player's clock and taken at `Now`; always later
	// than the one before, never after Now by more than a tick or two.
	double Date(double Own, double Now);
	void Reset() { *this = Timeline(); }

private:
	bool bKnown = false;
	double Off = 0.0;
	double Last = -1.0;
	double LastOwn = 0.0;
};

} // namespace Wow::Net
