#include "WowPath.h"

#include <algorithm>

namespace Wow::Net
{

namespace
{

double TurnTo(double From, double To, double By)
{
	return From + Math::Wrap(To - From, -180.0, 180.0) * By;
}

// Between two places, through both at their own speeds (Hermite): a gap of some lost words is a curve
// and not a corner.
Vec3 Curve(const Place& A, const Place& B, double By)
{
	const double Dt = B.T - A.T;
	const double By2 = By * By;
	const double By3 = By2 * By;
	return A.At * (2.0 * By3 - 3.0 * By2 + 1.0) + A.Speed * ((By3 - 2.0 * By2 + By) * Dt) + B.At * (3.0 * By2 - 2.0 * By3) + B.Speed * ((By3 - By2) * Dt);
}

} // namespace

bool Path::Add(const Place& P)
{
	if (!Places.empty())
	{
		const Place Last = Places.back();
		if (P.T <= Last.T)
		{
			return false;
		}
		if ((P.At - Last.At).Length() > Jump)
		{
			Places.clear();  // (a new life, a seat in the plane: not a run across the map)
		}
		else if (Last.Speed.Length() < Rest && P.T - Last.T > Tick * 1.5)
		{
			Place Stood = Last;
			Stood.T = P.T - Tick;
			Places.push_back(Stood);
		}
	}
	Places.push_back(P);
	while (Places.size() > Most)
	{
		Places.pop_front();
	}
	return true;
}

bool Path::At(double T, Place& Out) const
{
	if (Places.empty())
	{
		return false;
	}
	const Place& Last = Places.back();
	if (T >= Last.T)
	{
		Out = Last;
		if (Last.Speed.Length() >= Rest)
		{
			Out.At = Last.At + Last.Speed * std::min(T - Last.T, Onward);
		}
		return true;
	}
	if (T <= Places.front().T)
	{
		Out = Places.front();
		return true;
	}
	std::size_t I = Places.size() - 1;
	while (I > 0 && Places[I - 1].T > T)
	{
		--I;
	}
	const Place& A = Places[I - 1];
	const Place& B = Places[I];
	const double By = (T - A.T) / (B.T - A.T);
	Out.T = T;
	// (Neighbouring ticks: a straight line, as the server's own log has it.)
	Out.At = B.T - A.T < Tick * 1.6 ? A.At.Lerp(B.At, By) : Curve(A, B, By);
	Out.Speed = A.Speed.Lerp(B.Speed, By);
	Out.Yaw = TurnTo(A.Yaw, B.Yaw, By);
	Out.Pitch = TurnTo(A.Pitch, B.Pitch, By);
	return true;
}

double Timeline::Date(double Own, double Now)
{
	const double Seen = Now - Own;
	if (!bKnown || std::fabs(Seen - Off) > Lost || Own < LastOwn)
	{
		Off = Seen;
		bKnown = true;
	}
	else
	{
		Off += (Seen - Off) * 0.02;
	}
	LastOwn = Own;
	const double T = Math::Clamp(Own + Off, Now - Lost, Now + 2.0 * Path::Tick);
	Last = std::max(T, Last + 0.001);
	return Last;
}

void Behind::Heard(double Before, double Now)
{
	const double Need = Now - Before;
	if (!(Need > -1.0) || Need > 1.0)
	{
		return;
	}
	// Settles where one place in fifty comes too late: up by much when one does, down by little when
	// not.
	Wanted = Math::Clamp(Wanted + (Need > Wanted ? 0.98 : -0.02) * 0.004, Least, Longest);
}

void Behind::Step(double Seconds)
{
	// The others' time runs up to a twentieth faster or slower meanwhile: not seen.
	Shown = Math::MoveToward(Shown, Wanted, 0.05 * std::max(0.0, Seconds));
}

} // namespace Wow::Net
