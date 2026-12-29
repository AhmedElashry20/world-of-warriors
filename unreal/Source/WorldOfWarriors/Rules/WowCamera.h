// World of Warriors: what the eye does as the body moves (client presentation only), standard C++:
// the head's dip and nod with each step, the give of a landing, the blow of a hit, the shock of a
// blast or of a round passing close, the wider view of a sprint, the lurch of a limp, the head going
// down to the hands over a wall; and where the camera stands behind the shoulder.
// None of it turns the aim: the shots' direction is the look and the weapon's recoil alone.
#pragma once

#include "WowCombat.h"
#include "WowMath.h"
#include "WowMove.h"
#include "WowRules.h"

namespace Wow::View
{

struct HeadIn
{
	double Dt = 0.0;
	double Speed = 0.0;      // m/s over the ground
	double RunSpeed = 3.8;
	double TurnRate = 0.0;   // the look's turn, rad/s (left positive)
	bool bGrounded = true;
	double Down = 0.0;       // m/s it is falling at
	bool bSprinting = false;
	bool bLimping = false;
	double Ads = 0.0;        // 0 .. 1
	Movement::Posture Body;
	bool bSliding = false;
	Movement::Traverse Over = Movement::Traverse::None;
	double OverShare = 0.0;  // how far through it, 0 .. 1
	double Shake = 1.0;      // the player's own choice, 0 .. 1: how much of the shaking he is shown
};

struct HeadOut
{
	Vec3 Offset;           // metres, view space (x right, y up, z back)
	double Pitch = 0.0;    // degrees, up
	double Yaw = 0.0;      // degrees, left
	double Roll = 0.0;     // degrees, right side down
	double Fov = 1.0;      // on the field of view
};

// One pair of steps' length (m): long at a sprint, short at a walk (the head goes down once a step).
double StrideOf(double Speed);
// The dip of the head (m) at `Speed`: most at a walk, less running, least sprinting: the eyes hold
// the view still on a running body.
double BobOf(double Speed, double RunSpeed);

class Head
{
public:
	HeadOut Step(const HeadIn& In);
	void Reset() { *this = Head(); }

	// Hit for `Damage`, the blow going along (`Right`, `Back`) in the body's own frame (unit length;
	// zeros: from nowhere in particular): the head is snapped along with it.
	void Hurt(double Damage, double Right, double Back);
	// A shock of 0 .. 1: a blast near, a round close by. Shocks add up and die away.
	void Shake(double Amount);
	// The shock of a blast `Distance` metres off, of a round passing `Distance` metres from the ear.
	static double BlastShake(double Distance);
	static double PassShake(double Distance);
	double ShakeNow() const { return Shock; }

private:
	double Phase = 0.0;     // radians: one turn is two steps
	double Bob = 0.0;       // metres, eased
	double Fell = 0.0;
	bool bWasGrounded = true;
	double Land = 0.0;
	double LandVel = 0.0;
	Vec3 Punch;             // degrees: pitch, yaw, roll
	Vec3 PunchVel;
	double Shock = 0.0;
	double ShockTime = 0.0;
	double TurnRoll = 0.0;
	double Sprint = 0.0;
	double Slide = 0.0;
};

// The camera behind the shoulder: the way out from the eye, first to the side, then back, in the
// view's own axes (x right, y up, z back), metres. `Ads` aiming brings it in close; `Low` crouched
// it stands a little higher over the head; `Lying` it comes down and back.
struct Boom
{
	Vec3 Side;
	Vec3 Back;
};
Boom ShoulderBoom(double Ads, double Low, double Lying);
// Looking up, the camera swings down with the look only this far (radians), then only turns.
constexpr double BoomUpSwing = 0.2;
// Its view is this much wider than the eye's.
constexpr double BoomFov = 1.06;
// Too close behind the head to show the body: back to the eye. `Out` metres out from the eye,
// `Aside` metres of it across the line of sight; `bWas` it was too close already.
bool BoomTooClose(double Out, double Aside, bool bWas);

}  // namespace Wow::View
