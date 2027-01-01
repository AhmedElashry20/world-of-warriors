// Who is met in each city: dressed as its people are, no two alike, the same on every machine.
#include "../Source/WorldOfWarriors/Rules/WowPeople.h"
#include "harness.h"

#include <algorithm>
#include <map>
#include <set>

using namespace Wow;
using namespace Wow::People;

namespace
{
std::vector<Work> Crowd()
{
	std::vector<Work> W(80, Work::Passing);
	for (size_t I = 0; I < 18; ++I)
	{
		W[I] = static_cast<Work>(1 + I % 6);
	}
	return W;
}

double With(const std::vector<Look>& All, const std::string& Part, bool bFemale)
{
	double N = 0.0;
	double Of = 0.0;
	for (const Look& L : All)
	{
		if (L.bFemale == bFemale)
		{
			++Of;
			N += std::any_of(L.Pieces.begin(), L.Pieces.end(), [&Part](const Piece& P) { return P.Name.find(Part) != std::string::npos; });
		}
	}
	return Of > 0.0 ? N / Of : 0.0;
}
}

TEST(people_no_two_alike_and_the_same_everywhere)
{
	for (int K = 0; K <= static_cast<int>(City::Town); ++K)
	{
		const City Where = static_cast<City>(K);
		const std::vector<Look> A = Dress(Where, Crowd(), 5), B = Dress(Where, Crowd(), 5);
		Check(A.size() == 80, "everyone is dressed");
		int Twins = 0;
		int Faces = 0;
		bool bSame = true;
		for (size_t I = 0; I < A.size(); ++I)
		{
			bSame = bSame && Alike(A[I], B[I]) && A[I].Height == B[I].Height && A[I].Beard == B[I].Beard;
			for (size_t J = I + 1; J < A.size(); ++J)
			{
				Twins += Alike(A[I], A[J]);
			}
			Faces += I > 0 && A[I].Pieces[0].Name == A[I - 1].Pieces[0].Name;
			Check(A[I].Pieces.size() >= 3, "a head and clothes");
			Check(A[I].Pieces[0].Name.rfind("head_", 0) == 0, "the head first");
			Check(A[I].Height > 0.9 && A[I].Height < 1.05 && A[I].Width > 0.9 && A[I].Width < 1.15, "nobody a giant");
		}
		Check(bSame, "the same people from the same seed");
		Check(Twins == 0, "city " + std::to_string(K) + ": no two alike, " + std::to_string(Twins));
		Check(Faces == 0, "nor the same face twice running");
	}
}

TEST(people_dress_as_their_city_does)
{
	std::map<City, std::vector<Look>> All;
	for (int K = 0; K <= static_cast<int>(City::Town); ++K)
	{
		// (In small lots: a crowd of fifteen hundred has no wardrobe that size.)
		std::vector<Look>& Out = All[static_cast<City>(K)];
		for (uint64_t S = 0; S < 25; ++S)
		{
			const std::vector<Look> Lot = Dress(static_cast<City>(K), std::vector<Work>(60, Work::Passing), S);
			Out.insert(Out.end(), Lot.begin(), Lot.end());
		}
	}
	Check(With(All[City::Riyadh], "thobe", false) > 0.7, "Riyadh's men wear the thobe");
	Check(With(All[City::Riyadh], "abaya", true) > 0.85, "and its women the abaya");
	Check(With(All[City::Gulf], "kandura", false) > 0.45, "Dubai's the kandura");
	Check(With(All[City::Gulf], "thobe", false) == 0.0, "with no collar to it");
	Check(With(All[City::Jeddah], "turban", false) > 0.12, "old Jeddah's turbans");
	Check(With(All[City::Cairo], "galabiya", false) > 0.2 && With(All[City::Cairo], "above", false) > 0.5, "Cairo: galabiyas, and more in shirt and trousers");
	Check(With(All[City::Khartoum], "imma", false) > 0.35 && With(All[City::Khartoum], "toub", true) > 0.55, "Khartoum: the imma and the toub");
	Check(With(All[City::Damascus], "coat", true) > 0.25, "Damascus: long coats");
	Check(With(All[City::Beirut], "bare", true) > 0.45 && With(All[City::Damascus], "bare", true) > 0.18, "scarved and bare-headed both, where both are");
	Check(With(All[City::Baghdad], "shemagh", false) > 0.2 && With(All[City::Baghdad], "above_03", false) > 0.1, "Baghdad: the black-white headcloth, and jackets");
	Check(With(All[City::Tripoli], "fez", false) > 0.08 && With(All[City::Algiers], "barnous", false) > 0.04, "the Maghreb's caps and cloaks");
	Check(With(All[City::Riyadh], "bare", true) == 0.0, "nobody bare-headed where nobody is");
	double Dark = 0.0;
	double Fair = 0.0;
	for (const Look& L : All[City::Khartoum])
	{
		Dark += L.Skin.R / static_cast<double>(All[City::Khartoum].size());
	}
	for (const Look& L : All[City::Damascus])
	{
		Fair += L.Skin.R / static_cast<double>(All[City::Damascus].size());
	}
	Check(Dark < 0.5 * Fair, "each people of its own colour");
}

TEST(people_work_and_names)
{
	const std::vector<Look> W = Dress(City::Cairo, {Work::Waiter, Work::Elder, Work::Baker, Work::Seller}, 3);
	Check(std::any_of(W[0].Pieces.begin(), W[0].Pieces.end(), [](const Piece& P) { return P.Name == "apron"; }), "the waiter in his apron");
	Check(W[1].Years == Age::Old && W[2].Years == Age::Young, "an old man on the bench, a young one under the tray");
	for (const Look& L : W)
	{
		Check(!L.bFemale, "men at these");
	}
	Check(CityOf("Riyadh") == City::Riyadh && CityOf("riyadh_olaya") == City::Riyadh && CityOf("cairo_downtown") == City::Cairo && CityOf("deira") == City::Gulf && CityOf("AbuDhabi") == City::Gulf
		&& CityOf("jeddah_hamra") == City::Jeddah && CityOf("town") == City::Town && CityOf("") == City::Town, "each district its city");
	Check(CityOf("RiyadhKafd") == City::Riyadh && CityOf("capital_cbd") == City::Cairo && CityOf("dubai_marina") == City::Gulf && CityOf("DohaWestbay") == City::Gulf, "and each district of today");
	const std::vector<std::string> Names = Wardrobe();
	Check(Names.size() > 60 && std::find(Names.begin(), Names.end(), "f_toub") != Names.end(), "every piece that may be wanted is named");
}
