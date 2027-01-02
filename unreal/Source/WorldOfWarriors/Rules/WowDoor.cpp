#include "WowDoor.h"

#include <algorithm>
#include <cmath>

namespace Wow::Door
{

namespace
{
	constexpr double Cell = 4.0;  // m; wider than any reach asked for

	long long KeyOf(int X, int Z)
	{
		return static_cast<long long>((static_cast<unsigned long long>(static_cast<unsigned int>(X)) << 32) | static_cast<unsigned int>(Z));
	}

	int CellOf(double V)
	{
		return static_cast<int>(std::floor(V / Cell));
	}

	double Eased(double T, double From, double To)
	{
		const double K = std::clamp((T - From) / (To - From), 0.0, 1.0);
		return K * K * (3.0 - 2.0 * K);
	}

	double Off(const Vec3& A, const Vec3& B)
	{
		return std::hypot(A.X - B.X, A.Z - B.Z);
	}
}

double Swung(double T)
{
	constexpr double Pi = 3.14159265358979323846;
	return 0.5 - 0.5 * std::cos(Pi * std::clamp(T / SwingTime, 0.0, 1.0));
}

double Pushed(double T)
{
	return T < 0.0 || T > PushTime ? 0.0 : Eased(T, 0.0, 0.12) * (1.0 - Eased(T, PushTime * 0.6, PushTime));
}

void Ways::Set(std::vector<Vec3> InMiddles)
{
	Middles = std::move(InMiddles);
	Cells.clear();
	for (size_t I = 0; I < Middles.size(); ++I)
	{
		Cells[KeyOf(CellOf(Middles[I].X), CellOf(Middles[I].Z))].push_back(static_cast<int>(I));
	}
}

template <typename F>
void Ways::Each(const Vec3& At, F&& Do) const
{
	const int X = CellOf(At.X), Z = CellOf(At.Z);
	for (int Dx = -1; Dx <= 1; ++Dx)
	{
		for (int Dz = -1; Dz <= 1; ++Dz)
		{
			const auto It = Cells.find(KeyOf(X + Dx, Z + Dz));
			if (It == Cells.end())
			{
				continue;
			}
			for (const int I : It->second)
			{
				if (std::fabs(Middle(I).Y - At.Y) < High)
				{
					Do(I);
				}
			}
		}
	}
}

int Ways::Near(const Vec3& At, double Within) const
{
	int Best = -1;
	double BestD = std::min(Within, Cell);
	Each(At, [&](int I)
	{
		if (const double D = Off(Middle(I), At); D < BestD)
		{
			Best = I;
			BestD = D;
		}
	});
	return Best;
}

int Ways::Before(const Vec3& At, const Vec3& Way, double Within) const
{
	const double Long = std::hypot(Way.X, Way.Z);
	if (Long < 1e-6)
	{
		return -1;
	}
	int Best = -1;
	double BestD = std::min(Within, Cell);
	Each(At, [&](int I)
	{
		const double X = Middle(I).X - At.X, Z = Middle(I).Z - At.Z, D = std::hypot(X, Z);
		// (Toward it, not past it along the wall; in the doorway already, whichever way.)
		if (D < BestD && (D < 0.3 || (X * Way.X + Z * Way.Z) / (D * Long) > 0.6))
		{
			Best = I;
			BestD = D;
		}
	});
	return Best;
}

bool MayShut(const Vec3& Middle, const std::vector<Vec3>& Feet)
{
	return std::none_of(Feet.begin(), Feet.end(), [&](const Vec3& F) { return Off(F, Middle) < Clear && std::fabs(F.Y - Middle.Y) < High; });
}

} // namespace Wow::Door
