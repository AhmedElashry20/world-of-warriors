// World of Warriors: the places of a body's bones (standard C++ only). The same axes as the
// rules' other maths (WowMath.h: metres, Y up, -Z ahead); a bone's place is where it is in its
// parent, or in the body when the comment says so.
#pragma once

#include "WowSpace.h"

namespace Wow
{

// Where something is and how it is turned. A * B is B's place, given in A, seen from outside A.
struct Place
{
	Quat Q;
	Vec3 P;

	Place operator*(const Place& O) const { return {Q * O.Q, P + Q.Turn(O.P)}; }
	Vec3 At(const Vec3& V) const { return P + Q.Turn(V); }
	Place Inverse() const
	{
		const Quat I = Q.Inverse();
		return {I, -I.Turn(P)};
	}
	Place Toward(const Place& To, double T) const { return {Q.Toward(To.Q, T), P.Lerp(To.P, T)}; }
};

} // namespace Wow
