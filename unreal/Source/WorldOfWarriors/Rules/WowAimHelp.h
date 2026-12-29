// World of Warriors: a little help for a thumb on glass or on a stick, never for a mouse (standard
// C++; the test bed's core/weapons/aim_assist.gd): with an enemy in plain sight near the crosshair
// the look turns slower, so it does not run past them; and aimed in, it is drawn lightly after them.
// Only this machine's look moves: the server takes it as any look, and decides the hit by itself.
// The caller gives only enemies the eye can see: not through a wall, not through smoke.
#pragma once

namespace Wow::AimHelp
{

struct Numbers
{
	double BodyHalf = 0.9;      // metres round the target's middle that count as on them
	double MinDegrees = 1.15;   // the slow ring, never narrower nor wider than these
	double MaxDegrees = 6.9;
	double Slow = 0.45;         // the look's share kept inside the ring; all of it at twice the ring
	double Snap = 0.5;          // the share of the way to a near enemy taken as the sights come up
	double SnapDegrees = 4.0;
	double Follow = 2.5;        // how fast the aim follows them while held, 1 over seconds
	double FollowMost = 14.0;   // and never faster than this, degrees a second
	double Reach = 120.0;       // metres; farther is the player's own
	void Clean();
};

struct Turn
{
	double Yaw = 0.0;
	double Pitch = 0.0;
};

double Ring(double Metres, const Numbers& N);
// The share of a turn kept with an enemy `Off` degrees from the crosshair.
double Slow(double Off, double Metres, const Numbers& N);
// Degrees to turn this frame towards an enemy `Off` away. `bBegan`: the sights have just come up.
// `bHand`: the player's thumb is moving something (a pad left alone never turns by itself).
Turn Pull(Turn Off, double Metres, bool bBegan, bool bAimed, bool bHand, double Dt, const Numbers& N);

}  // namespace Wow::AimHelp
