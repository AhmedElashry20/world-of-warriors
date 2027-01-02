// The life of a city as it is heard: which sounds are there at a list of places and hours in every city
// (from the very data the game reads), that people, birds and beasts stop at a shot and come back, that a
// far shot is none of their business, and that it stays within its voices.
#include "../Source/WorldOfWarriors/Rules/WowAmbience.h"
#include "harness.h"

#include <algorithm>
#include <cmath>
#include <map>
#include <set>
#include <vector>

using namespace Wow;
using namespace Wow::Ambience;

namespace
{

const char* const Levels[] = {"Riyadh", "Dubai", "Cairo", "Damascus", "Beirut", "Jeddah", "Abudhabi", "RiyadhOlaya", "JeddahHamra", "CairoDowntown", "Deira",
	"Khartoum", "Amman", "Tripoli", "Algiers", "Baghdad", "Town"};

// The data by this file's own place: the tests are run from anywhere.
std::string Data()
{
	const std::string F = __FILE__;
	return F.substr(0, F.find_last_of('/') + 1) + "../Content/Data/Ambience/";
}

const Json::Value& Table()
{
	static Json::Value V;
	static const bool bRead = Json::ParseFile(Data() + "sounds.json", V);
	(void)bRead;
	return V;
}

bool Open(Scene& S, const std::string& Level, uint64_t Seed = 7)
{
	Json::Value City;
	std::string Error;
	const bool bOk = Json::ParseFile(Data() + Level + ".json", City, &Error) && S.Load(Table(), City, Seed, &Error);
	Check(bOk, Level + " loads: " + Error);
	return bOk;
}

// What is heard at a place over `Seconds`: each sound's name and its loudest there (dB on the recording).
std::map<std::string, double> Hear(Scene& S, const Vec3& Ear, const Air& A, double Seconds)
{
	std::map<std::string, double> Out;
	for (double T = 0.0; T < Seconds; T += 0.05)
	{
		S.Step(0.05, Ear, A);
		for (const Voice& V : S.Voices())
		{
			const std::string& Id = S.Sounds()[static_cast<std::size_t>(V.Sound)].Id;
			const auto It = Out.emplace(Id, V.Db).first;
			It->second = std::max(It->second, V.Db);
		}
	}
	return Out;
}

bool bLiving(const Sound& S)
{
	return S.Of == Nature::People || S.Of == Nature::Bird || S.Of == Nature::Beast;
}

int LivingNow(const Scene& S, double Over)
{
	int N = 0;
	for (const Voice& V : S.Voices())
	{
		N += bLiving(S.Sounds()[static_cast<std::size_t>(V.Sound)]) && V.Db > Over ? 1 : 0;
	}
	return N;
}

struct Visit
{
	const char* Level;
	double X, Z, Hour;
	double Wind, Rain;
	std::vector<std::string> Must;
	std::vector<std::string> Never;
};

} // namespace

TEST(ambience_every_city_has_its_own)
{
	std::map<std::string, std::set<std::string>> Has;
	for (const char* L : Levels)
	{
		Scene S;
		if (!Open(S, L))
		{
			continue;
		}
		for (const Sound& One : S.Sounds())
		{
			Has[L].insert(One.Id);
			Check(One.Takes >= 1 && One.Long > 0.0 && One.Reach > One.Near, std::string(L) + ": " + One.Id + " is whole");
		}
		Check(S.Sounds().size() > 40, std::string(L) + " has much to be heard");
	}
	// By these alone, eyes closed, one knows where he is.
	Check(Has["Cairo"].count("tuktuk") && Has["Cairo"].count("kite") && Has["Cairo"].count("copper") && Has["Cairo"].count("radio_egypt"), "Cairo: tuk-tuks, kites, copper");
	Check(Has["Damascus"].count("fountain_yard") && Has["Damascus"].count("copper") && Has["Damascus"].count("swifts"), "Damascus: a fountain in its yard, copper, swifts");
	Check(Has["Dubai"].count("lapping") && Has["Dubai"].count("rope") && Has["Dubai"].count("gull") && Has["Dubai"].count("myna"), "Dubai: the creek, ropes, gulls, mynas");
	Check(Has["Beirut"].count("surf") && Has["Beirut"].count("generator_big"), "Beirut: the sea and the generators");
	Check(Has["Algiers"].count("surf") && Has["Tripoli"].count("surf"), "Algiers and Tripoli: the sea");
	Check(Has["Jeddah"].count("gull") && Has["Jeddah"].count("ship") && Has["Jeddah"].count("lattice"), "Jeddah: gulls, ships, its wooden bays");
	Check(Has["Baghdad"].count("generator_big") && Has["Baghdad"].count("lapping"), "Baghdad: generators and the river");
	Check(Has["Riyadh"].count("hiss") && Has["Riyadh"].count("mortar"), "Riyadh: sand and the coffee mortar");
	Check(Has["Town"].count("well_wheel") && Has["Town"].count("goat") && Has["Town"].count("rooster"), "the walled town: its well, goats, a rooster");
	Check(!Has["Riyadh"].count("surf") && !Has["Cairo"].count("gull") && !Has["Dubai"].count("tuktuk") && !Has["Town"].count("horn") && !Has["Town"].count("car"),
		"and nothing that is not theirs");
}

TEST(ambience_places_and_hours)
{
	const std::vector<Visit> Visits = {
		// The copper of Khan al-Khalili and of the khans by the Umayyad mosque, in working hours and not at night.
		{"Cairo", 58, 200, 17.0, 4, 0, {"copper", "market", "horn", "jam"}, {"cricket", "rain_canvas", "dog", "surf"}},
		{"Cairo", 58, 200, 3.0, 4, 0, {"night_town", "dog"}, {"copper", "sewing", "sparrow_eaves", "kite", "rain_canvas"}},
		{"Damascus", -74, 135, 11.0, 4, 0, {"copper", "market", "dove"}, {"cricket", "night_town", "dog"}},
		{"Damascus", -74, 135, 22.5, 4, 0, {"night_town", "market"}, {"copper", "sewing", "dove", "swifts"}},
		{"Dubai", -166, 36, 17.0, 4, 0, {"gull", "myna", "highway", "sparrow_palm"}, {"cricket", "tuktuk", "copper"}},
		{"Beirut", 0, 0, 17.0, 5, 0, {"jam", "horn", "gull", "car"}, {"cricket", "rain_canvas"}},
		{"Riyadh", -35, -175, 12.0, 13, 0, {"highway", "hiss"}, {"gull", "copper", "cricket"}},
		{"Baghdad", 0, 0, 22.0, 4, 0, {"night_town", "jam", "tuktuk"}, {"copper", "sparrow_eaves", "gull"}},
		{"Town", 0, 0, 5.4, 3, 0, {"rooster", "dove"}, {"horn", "jam", "car", "copper"}},
		{"Town", 0, 0, 10.0, 3, 0, {"well_wheel", "goat", "bells"}, {"horn", "cricket"}},
		{"Khartoum", 0, 0, 18.0, 4, 0, {"kite", "market", "pestle"}, {"gull", "swifts_none"}},
		{"Algiers", 276, -66, 17.8, 4, 0, {"gull", "swifts", "market", "copper"}, {"tuktuk", "cricket"}},
		{"Abudhabi", 0, 0, 13.0, 4, 0, {"highway", "gull"}, {"copper", "handcart", "tuktuk"}},
		{"JeddahHamra", 0, 0, 16.5, 4, 0, {"gull", "highway", "crow"}, {"copper", "tuktuk"}},
		{"Amman", 0, 0, 4.5, 3, 0, {"night_town", "dog"}, {"copper", "sewing"}},
	};
	for (const Visit& V : Visits)
	{
		Scene S;
		if (!Open(S, V.Level))
		{
			continue;
		}
		Air A;
		A.Hour = V.Hour;
		A.Wind = V.Wind;
		A.Rain = V.Rain;
		const std::map<std::string, double> Got = Hear(S, {V.X, 1.7, V.Z}, A, 240.0);
		const std::string Where = std::string(V.Level) + " at " + std::to_string(static_cast<int>(V.Hour)) + ": ";
		for (const std::string& M : V.Must)
		{
			Check(Got.count(M) > 0, Where + M + " is heard");
		}
		for (const std::string& N : V.Never)
		{
			Check(Got.count(N) == 0, Where + N + " is not");
		}
	}
}

TEST(ambience_every_city_at_every_hour)
{
	for (const char* L : Levels)
	{
		Scene S;
		if (!Open(S, L))
		{
			continue;
		}
		Json::Value City;
		Json::ParseFile(Data() + L + ".json", City);
		const Vec3 Middle{City["centre"].At(0).Num(), 1.7, City["centre"].At(1).Num()};
		double DayDb = -99.0, NightDb = -99.0;
		for (const double Hour : {0.0, 3.0, 6.0, 9.0, 12.0, 15.0, 18.0, 21.0})
		{
			Air A;
			A.Hour = Hour;
			double Power = 0.0;
			int Steps = 0;
			std::size_t Most = 0;
			for (double T = 0.0; T < 60.0; T += 0.1)
			{
				S.Step(0.1, Middle, A);
				Most = std::max(Most, S.Voices().size());
				for (const Voice& V : S.Voices())
				{
					const Sound& One = S.Sounds()[static_cast<std::size_t>(V.Sound)];
					Check(std::isfinite(V.Db) && V.Db < 0.0 && V.Take >= 0 && V.Take < One.Takes, std::string(L) + ": " + One.Id + " within its bounds");
					Power += std::pow(10.0, (V.Db + One.Loud) / 10.0);
				}
				++Steps;
			}
			const double Heard = 10.0 * std::log10(Power / Steps + 1e-9);
			Check(Most <= static_cast<std::size_t>(MaxVoices), std::string(L) + ": never more than its voices");
			Check(Heard < -24.0, std::string(L) + ": a city stays under a fight (" + std::to_string(Heard) + ")");
			// (The walled town at three in the night may be as good as silent.)
			Check(Heard > (std::string(L) == "Town" ? -75.0 : -50.0), std::string(L) + " is never dead at " + std::to_string(Hour) + " (" + std::to_string(Heard) + ")");
			DayDb = std::fabs(Hour - 18.0) < 0.1 ? Heard : DayDb;
			NightDb = std::fabs(Hour - 3.0) < 0.1 ? Heard : NightDb;
		}
		Check(NightDb < DayDb + 1.0, std::string(L) + ": the night is not louder than the evening");
	}
}

TEST(ambience_hush_at_a_shot)
{
	for (const char* L : {"Cairo", "Damascus", "Dubai", "Algiers", "Deira", "Khartoum"})
	{
		Scene S;
		if (!Open(S, L))
		{
			continue;
		}
		Json::Value City;
		Json::ParseFile(Data() + L + ".json", City);
		const Json::Value& M = City["places"]["market"].At(0);
		const Vec3 Ear{M.At(0).Num() + 5.0, 1.7, M.At(2).Num()};
		Air A;
		A.Hour = 17.5;
		// Living at its fullest over a minute and a half.
		int Before = 0;
		for (double T = 0.0; T < 90.0; T += 0.05)
		{
			S.Step(0.05, Ear, A);
			Before = std::max(Before, LivingNow(S, -45.0));
		}
		Check(Before >= 3, std::string(L) + ": a market with people and birds in it (" + std::to_string(Before) + ")");
		S.Bang(Ear + Vec3{8.0, 0.0, 3.0}, HushWithin);
		S.Step(0.05, Ear, A);
		int After = 0, Machines = 0;
		for (double T = 0.05; T < HushSeconds - 0.5; T += 0.05)
		{
			// (What is past the shot's reach, a gull at two hundred metres, has not heard it.)
			for (const Voice& V : S.Voices())
			{
				const Sound& One = S.Sounds()[static_cast<std::size_t>(V.Sound)];
				After += bLiving(One) && (V.At - Ear).Length() < HushWithin * 0.6 ? 1 : 0;
				Machines += !bLiving(One) ? 1 : 0;
			}
			S.Step(0.05, Ear, A);
		}
		Check(After == 0, std::string(L) + ": at a shot everything living near stops (" + std::to_string(After) + ")");
		Check(Machines > 0, std::string(L) + ": engines and water do not care");
		Check(S.Hushed(Ear) > 0.99, "silence holds nine seconds");
		int Back = 0;
		double First = -1.0;
		for (double T = HushSeconds - 0.5; T < HushSeconds + ReturnSeconds + 30.0; T += 0.05)
		{
			S.Step(0.05, Ear, A);
			Back = std::max(Back, LivingNow(S, -45.0));
			First = First < 0.0 && LivingNow(S, -45.0) > 0 ? T : First;
		}
		Check(First > HushSeconds + 1.0, std::string(L) + ": it does not begin again at once (" + std::to_string(First) + " s)");
		Check(Back >= 2, std::string(L) + ": and it comes back");
	}
}

TEST(ambience_hush_by_distance)
{
	Scene S;
	if (!Open(S, "Cairo"))
	{
		return;
	}
	const Vec3 Ear{58.0, 1.7, 200.0};
	S.Bang(Ear + Vec3{300.0, 0.0, 0.0}, HushWithin);
	Near(S.Hushed(Ear), 0.0, "a shot three streets away is not theirs", 1e-12);
	S.Bang(Ear + Vec3{40.0, 0.0, 0.0}, HushQuiet);
	Near(S.Hushed(Ear), 0.0, "nor a suppressed one at forty metres", 1e-12);
	S.Bang(Ear + Vec3{5.0, 0.0, 0.0}, HushQuiet);
	Check(S.Hushed(Ear) > 0.99, "a suppressed one beside them is");
	S.Bang(Ear + Vec3{140.0, 0.0, 0.0}, HushWithin);
	Check(S.Hushed(Ear + Vec3{0.0, 0.0, 60.0}) < 1.0 && S.Hushed(Ear + Vec3{0.0, 0.0, 60.0}) > 0.0, "at the edge of its reach some go on");
}

TEST(ambience_weather_and_storm)
{
	Near(StormComing(true, 90.0), 0.0, "a storm a minute and a half off is not felt yet", 1e-12);
	Near(StormComing(true, 0.0), 1.0, "it is here", 1e-12);
	Near(StormComing(false, 5.0), 0.0, "clearing weather brings no wind", 1e-12);
	Near(BareWind(1.0), 0.0, "a gale is all of it", 1e-12);
	Check(BareWind(0.2) < -12.0 && BareWind(0.2) > -20.0 && BareWind(0.7) > -7.0, "a light air leaves the street to itself");
	Check(WindFelt(4.0, 0.7) > 7.0 && WindFelt(4.0, 0.7) < 10.0, "the wind gets up before a storm");
	Near(WindFelt(14.0, 1.0), 14.0, "a strong wind is not made weaker by it", 1e-12);
	Scene S;
	if (!Open(S, "Cairo"))
	{
		return;
	}
	const Vec3 Ear{58.0, 1.7, 200.0};
	Air Dry, Wet, Before;
	Dry.Hour = Wet.Hour = Before.Hour = 17.0;
	Wet.Rain = 1.0;
	Before.Coming = 1.0;
	std::map<std::string, const Sound*> By;
	for (const Sound& One : S.Sounds())
	{
		By[One.Id] = &One;
	}
	Check(S.Share(*By["rain_canvas"], Dry) <= 0.0 && S.Share(*By["rain_canvas"], Wet) > 0.9, "rain drums on the awnings when it rains");
	Check(S.Share(*By["sparrow_eaves"], Wet) <= 0.0, "and the sparrows keep quiet");
	Check(S.Share(*By["awning"], Before) > S.Share(*By["awning"], Dry) + 0.3, "awnings begin to beat before a storm");
	Check(S.Share(*By["market"], Before) < S.Share(*By["market"], Dry) * 0.6, "and the street empties");
	const std::map<std::string, double> InRain = Hear(S, Ear, Wet, 40.0);
	Check(InRain.count("rain_canvas") > 0, "heard under them");
}

TEST(ambience_no_take_twice_and_the_same_again)
{
	Scene A, B;
	if (!Open(A, "Damascus", 11) || !Open(B, "Damascus", 11))
	{
		return;
	}
	const Vec3 Ear{-74.0, 1.7, 135.0};
	Air W;
	W.Hour = 11.0;
	std::map<int, int> LastTake;
	std::set<int> Seen;
	int Twice = 0, Starts = 0;
	bool bSame = true;
	for (double T = 0.0; T < 300.0; T += 0.05)
	{
		A.Step(0.05, Ear, W);
		B.Step(0.05, Ear, W);
		bSame = bSame && A.Voices().size() == B.Voices().size();
		for (const Voice& V : A.Voices())
		{
			if (V.bLoop || !Seen.insert(V.Id).second)
			{
				continue;
			}
			++Starts;
			const auto It = LastTake.find(V.Sound);
			Twice += A.Sounds()[static_cast<std::size_t>(V.Sound)].Takes > 1 && It != LastTake.end() && It->second == V.Take ? 1 : 0;
			LastTake[V.Sound] = V.Take;
		}
	}
	Check(Starts > 60, "much happens in five minutes (" + std::to_string(Starts) + ")");
	Check(Twice == 0, "no recording twice running (" + std::to_string(Twice) + ")");
	Check(bSame, "the same seed gives the same city");
}

TEST(ambience_nothing_by_a_house_of_prayer)
{
	// The places are written with this in mind (Tools/make_ambience_places.py); here it is proved again on
	// what was written: the Hussein mosque's own ground in Cairo.
	Scene S;
	if (!Open(S, "Cairo"))
	{
		return;
	}
	const double Poly[4][2] = {{159.87, 97.95}, {122.64, 190.76}, {173.93, 212.92}, {207.01, 116.84}};
	for (const char* K : {"radio_egypt", "cafe", "market", "smith", "generator", "awning", "bakery", "juice"})
	{
		for (const Place& P : S.PlacesOf(K))
		{
			bool bIn = false;
			for (int I = 0, J = 3; I < 4; J = I++)
			{
				if ((Poly[I][1] > P.At.Z) != (Poly[J][1] > P.At.Z)
					&& P.At.X < (Poly[J][0] - Poly[I][0]) * (P.At.Z - Poly[I][1]) / (Poly[J][1] - Poly[I][1]) + Poly[I][0])
				{
					bIn = !bIn;
				}
			}
			Check(!bIn, std::string(K) + " stands outside the mosque");
		}
	}
}

TEST(ambience_distance_and_hours)
{
	Near(FallOff(2.0, 4.0, 40.0), 0.0, "nearer than its measure: as it is", 1e-9);
	Near(FallOff(8.0, 4.0, 400.0), -6.0206, "twice as far, six dB less", 1e-3);
	Check(FallOff(40.0, 4.0, 40.0) <= -79.0, "nothing at its reach");
	const std::vector<std::pair<double, double>> H = {{6.0, 0.0}, {12.0, 1.0}, {18.0, 0.0}};
	Near(ByHour(H, 9.0), 0.5, "half way up at nine", 1e-9);
	Near(ByHour(H, 23.0), 0.0, "round midnight", 1e-9);
	Near(ByHour(H, 2.0), 0.0, "and past it", 1e-9);
	Near(ByHour({}, 5.0), 1.0, "no hours: always", 1e-9);
	Near(ByHour({{22.0, 1.0}, {23.0, 0.0}}, 22.5), 0.5, "one that starts late", 1e-9);
}
