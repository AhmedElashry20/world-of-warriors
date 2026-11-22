#include "WowMosque.h"

#include <algorithm>
#include <cmath>
#include <utility>

namespace Wow::Mosque
{

namespace
{
Vec2 MosqueClosestOnSegment(Vec2 P, Vec2 A, Vec2 B)
{
	const Vec2 D = B - A;
	const double L2 = D.X * D.X + D.Y * D.Y;
	if (L2 <= 0.0)
	{
		return A;
	}
	const double T = std::clamp(((P.X - A.X) * D.X + (P.Y - A.Y) * D.Y) / L2, 0.0, 1.0);
	return A + D * T;
}

double MosqueDist2(Vec2 A, Vec2 B)
{
	const Vec2 D = A - B;
	return D.X * D.X + D.Y * D.Y;
}

// How far P is from the nearest of the footprint's walls.
double MosqueClearance(Vec2 P, const Footprint& Poly)
{
	double Best = 1e18;
	for (size_t I = 0; I < Poly.size(); ++I)
	{
		Best = std::min(Best, MosqueDist2(P, MosqueClosestOnSegment(P, Poly[I], Poly[(I + 1) % Poly.size()])));
	}
	return std::sqrt(Best);
}

int MosqueAt(Vec2 P, const std::vector<Footprint>& Mosques)
{
	for (size_t K = 0; K < Mosques.size(); ++K)
	{
		if (Inside(P, Mosques[K]))
		{
			return static_cast<int>(K);
		}
	}
	return -1;
}
}

bool Inside(Vec2 P, const Footprint& Poly)
{
	bool bIn = false;
	const size_t N = Poly.size();
	for (size_t I = 0, J = N - 1; I < N; J = I++)
	{
		const Vec2 A = Poly[I];
		const Vec2 B = Poly[J];
		if ((A.Y > P.Y) != (B.Y > P.Y) && P.X < (B.X - A.X) * (P.Y - A.Y) / (B.Y - A.Y) + A.X)
		{
			bIn = !bIn;
		}
	}
	return bIn;
}

std::vector<Vec2> Exits(Vec2 Here, const Footprint& Poly)
{
	std::vector<std::pair<double, Vec2>> Found;
	const size_t N = Poly.size();
	for (size_t I = 0; I < N; ++I)
	{
		const Vec2 A = Poly[I];
		const Vec2 B = Poly[(I + 1) % N];
		const double Len = (B - A).Length();
		if (Len < 0.05)
		{
			continue;
		}
		const Vec2 Dir = (B - A) * (1.0 / Len);
		const Vec2 Q = MosqueClosestOnSegment(Here, A, B);
		Vec2 Side{Dir.Y, -Dir.X};
		if (Inside((A + B) * 0.5 + Side * 0.05, Poly))
		{
			Side = Side * -1.0;
		}
		for (double K : {1.0, 2.0, 3.0})
		{
			const Vec2 P = Q + Side * (Out * K);
			if (!Inside(P, Poly) && MosqueClearance(P, Poly) > Out - 1e-6)
			{
				Found.push_back({MosqueDist2(Here, P), P});
			}
		}
	}
	std::stable_sort(Found.begin(), Found.end(), [](const auto& L, const auto& R) { return L.first < R.first; });
	std::vector<Vec2> Result;
	Result.reserve(Found.size());
	for (const auto& E : Found)
	{
		Result.push_back(E.second);
	}
	return Result;
}

PutDown OutOfMosque(Vec2 Here, const std::vector<Footprint>& Mosques, const std::function<bool(Vec2)>& Fits,
	const std::vector<Vec2>& Streets)
{
	PutDown R;
	const int K = MosqueAt(Here, Mosques);
	if (K < 0)
	{
		return R;
	}
	R.bMoved = true;
	for (const Vec2& P : Exits(Here, Mosques[static_cast<size_t>(K)]))
	{
		if (MosqueAt(P, Mosques) < 0 && (!Fits || Fits(P)))
		{
			R.bFound = true;
			R.At = P;
			return R;
		}
	}
	double Best = 0.0;
	for (const Vec2& S : Streets)
	{
		if (MosqueAt(S, Mosques) >= 0)
		{
			continue;
		}
		const double D = MosqueDist2(S, Here);
		if (!R.bFound || D < Best)
		{
			R.bFound = true;
			R.At = S;
			Best = D;
		}
	}
	return R;
}

} // namespace Wow::Mosque
