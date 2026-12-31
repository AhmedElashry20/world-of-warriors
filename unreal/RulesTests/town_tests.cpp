// Townspeople: they go about their day (goals, activities, talking in turns), keep their personal
// space, run from a shot to the far side of town, and are the same from the same seed.
#include "../Source/WorldOfWarriors/Rules/WowTown.h"
#include "harness.h"

#include <cmath>
#include <map>
#include <set>

using namespace Wow;
using namespace Wow::Town;

namespace
{
std::vector<Vec3> Grid()
{
	std::vector<Vec3> S;
	for (int X = -2; X <= 2; ++X)
	{
		for (int Z = -2; Z <= 2; ++Z)
		{
			S.push_back({X * 10.0, 0.0, Z * 10.0});
		}
	}
	return S;
}

Townsfolk Make(uint64_t Seed)
{
	return Townsfolk(Grid(), {{{5.0, 0.0, 5.0}, 0.0}, {{-5.0, 0.0, 5.0}, 1.0}}, {{{0.0, 0.0, -5.0}, 2.0}}, 14, Seed);
}
}

TEST(town_goes_about_its_day)
{
	Townsfolk T = Make(3);
	Check(T.People().size() == 14, "fourteen people");
	std::set<int> Seen;
	bool bFinite = true;
	double Fastest = 0.0;
	for (int I = 0; I < 6000; ++I)  // ten minutes at 10 Hz
	{
		T.Tick(0.1);
		for (const Person& P : T.People())
		{
			Seen.insert(static_cast<int>(P.Now));
			bFinite = bFinite && std::isfinite(P.Pos.X) && std::isfinite(P.Pos.Z) && std::isfinite(P.Yaw);
			Fastest = std::max(Fastest, P.Vel.Length());
		}
	}
	Check(bFinite, "always somewhere real");
	Check(Seen.count(static_cast<int>(Doing::Walk)) && Seen.count(static_cast<int>(Doing::Shop)) && Seen.count(static_cast<int>(Doing::Sit)),
		"they walk, shop and sit");
	Check(Seen.count(static_cast<int>(Doing::Talk)) && Seen.count(static_cast<int>(Doing::Listen)), "and talk to each other, in turns");
	Check(Fastest < FleeSpeed, "unhurried (nobody fled: no shot)");
	for (const Person& P : T.People())
	{
		Check(std::abs(P.Pos.X) < 40.0 && std::abs(P.Pos.Z) < 40.0, "they stay in town");
	}
}

TEST(town_runs_from_a_shot)
{
	Townsfolk T = Make(5);
	for (int I = 0; I < 300; ++I)
	{
		T.Tick(0.1);
	}
	const Vec3 Shot{0.0, 0.0, 0.0};
	std::vector<double> Before;
	for (const Person& P : T.People())
	{
		Before.push_back(std::hypot(P.Pos.X, P.Pos.Z));
	}
	T.HearShot(Shot);
	double Fastest = 0.0;
	for (int I = 0; I < 80; ++I)
	{
		T.Tick(0.1);
		for (const Person& P : T.People())
		{
			Fastest = std::max(Fastest, P.Vel.Length());
		}
	}
	int Further = 0;
	for (size_t I = 0; I < T.People().size(); ++I)
	{
		Further += std::hypot(T.People()[I].Pos.X, T.People()[I].Pos.Z) > Before[I] ? 1 : 0;
		Check(T.People()[I].Fear > 0.0, "everyone in town heard it");
	}
	Check(Fastest > 2.5, "they run");
	Check(Further >= 10, "most are further from the shot than before");
	Townsfolk Far = Make(5);
	Far.HearShot({500.0, 0.0, 500.0});
	for (const Person& P : Far.People())
	{
		Check(P.Fear == 0.0, "a shot far off: nobody hears it");
	}
}

TEST(town_space_seed_and_router)
{
	Townsfolk A = Make(9);
	Townsfolk B = Make(9);
	for (int I = 0; I < 500; ++I)
	{
		A.Tick(0.1);
		B.Tick(0.1);
	}
	bool bSame = true;
	for (size_t I = 0; I < A.People().size(); ++I)
	{
		bSame = bSame && A.People()[I].Pos.X == B.People()[I].Pos.X && A.People()[I].Pos.Z == B.People()[I].Pos.Z;
	}
	Check(bSame, "the same seed, the same town");
	// A player standing in someone's way: they step round (never through the same spot).
	Townsfolk C(std::vector<Vec3>{{0.0, 0.0, 0.0}, {0.0, 0.0, -20.0}}, {}, {}, 1, 1);
	int Calls = 0;
	C.SetRouter([&Calls](const Vec3&, const Vec3& To) {
		++Calls;
		return std::vector<Vec3>{To};
	});
	double Closest = 1e9;
	for (int I = 0; I < 600; ++I)
	{
		C.Tick(0.1, {{0.0, 0.0, -10.0}});
		Closest = std::min(Closest, std::hypot(C.People()[0].Pos.X, C.People()[0].Pos.Z + 10.0));
	}
	Check(Calls > 0, "the game's router is asked for the way");
	Check(Closest > 0.3, "the player's space is kept");
	Townsfolk Empty({}, {}, {}, 5, 1);
	Empty.Tick(0.1);
	Check(Empty.People().empty(), "no streets: nobody");
	Townsfolk T = Make(2);
	T.Tick(std::nan(""));
	T.Tick(-1.0);
	Check(std::isfinite(T.People()[0].Pos.X), "odd ticks do nothing");
}

TEST(town_flee_skips_unreachable_and_heights_follow)
{
	// A router that reaches nothing on the far side: they run only where a way exists.
	Townsfolk T(std::vector<Vec3>{{0.0, 0.0, 0.0}, {30.0, 0.0, 0.0}, {-30.0, 2.0, 0.0}}, {}, {}, 1, 4);
	T.SetRouter([](const Vec3&, const Vec3& To) {
		return To.X > 10.0 ? std::vector<Vec3>{} : std::vector<Vec3>{To};
	});
	for (int I = 0; I < 50; ++I)
	{
		T.Tick(0.1);
	}
	T.HearShot({5.0, 0.0, 0.0});
	Check(T.People()[0].G.bSet && T.People()[0].G.At.X <= 0.0, "away from the shot by a way that exists");
	for (int I = 0; I < 400; ++I)
	{
		T.Tick(0.1);
	}
	Check(T.People()[0].Pos.Y > 0.5 || T.People()[0].Pos.X > -25.0, "the height follows the way (or still on it)");
}

TEST(town_shelters_empty_the_street_and_fill_it_again)
{
	std::vector<Spot> Doors;
	for (int X = -2; X <= 2; ++X)
	{
		Doors.push_back({{X * 10.0, 0.0, 26.0}, Math::Pi});
		Doors.push_back({{X * 10.0, 0.0, -26.0}, 0.0});
	}
	Townsfolk T(Grid(), {{{5.0, 0.0, 5.0}, 0.0}}, {}, 40, 11);
	T.SetPosts({{{{3.0, 0.0, 3.0}, 1.0}, Doing::Sell}, {{{-3.0, 0.0, 3.0}, 2.0}, Doing::Tea}});
	T.SetShelters(Doors);
	for (int I = 0; I < 300; ++I)
	{
		T.Tick(0.1);
	}
	Check(T.People()[0].Now == Doing::Sell && T.People()[1].Now == Doing::Tea, "the seller and the man at his tea keep to their places");
	Near(T.People()[0].Pos.X, 3.0, "at his own stall", 0.05);
	T.HearShot({0.0, 0.0, 0.0});
	double Fastest = 0.0;
	for (int I = 0; I < 160; ++I)
	{
		T.Tick(0.1);
		for (const Person& P : T.People())
		{
			Fastest = std::max(Fastest, P.Vel.Length());
		}
	}
	int In = 0;
	int Most = 0;
	std::map<int, int> Each;
	for (const Person& P : T.People())
	{
		In += P.Now == Doing::Inside;
		Most = std::max(Most, P.Shelter >= 0 ? ++Each[P.Shelter] : 0);
	}
	Check(Fastest > FleeSpeed - 0.6, "they ran");
	Check(In >= 36, "the street is left to the fighters: " + std::to_string(In) + " of 40 inside");
	Check(Most <= ShelterPeople, "no house takes more than its share");
	// Shots again: they stay in.
	T.HearShot({0.0, 0.0, 0.0});
	for (int I = 0; I < 120; ++I)
	{
		T.Tick(0.1);
	}
	int Still = 0;
	for (const Person& P : T.People())
	{
		Still += P.Now == Doing::Inside;
	}
	Check(Still >= In - 4, "while it goes on they stay in");
	for (int I = 0; I < 1200; ++I)
	{
		T.Tick(0.1);
	}
	int Out = 0;
	for (const Person& P : T.People())
	{
		Out += P.Now != Doing::Inside;
	}
	Check(Out == 40, "two quiet minutes later all are out again");
	Check(T.People()[0].Now == Doing::Sell && std::abs(T.People()[0].Pos.X - 3.0) < 0.3, "and the seller is back at his stall");
}

TEST(town_no_door_reached_past_the_shot)
{
	// One door behind the shot, one a little further the other way: the second.
	Townsfolk T({{0.0, 0.0, 0.0}}, {}, {}, 1, 2);
	T.SetShelters({{{12.0, 0.0, 0.0}, 0.0}, {{-16.0, 0.0, 0.0}, 0.0}});
	T.HearShot({6.0, 0.0, 0.0});
	T.Tick(0.1);
	Check(T.People()[0].Shelter == 1, "away from the shot, not past it");
	Townsfolk Shut({{0.0, 0.0, 0.0}, {60.0, 0.0, 0.0}}, {}, {}, 1, 2);
	Shut.SetShelters({{{12.0, 0.0, 0.0}, 0.0}});
	Shut.SetRouter([](const Vec3&, const Vec3& To) { return To.X < 20.0 ? std::vector<Vec3>{} : std::vector<Vec3>{To}; });
	Shut.HearShot({-6.0, 0.0, 0.0});
	Shut.Tick(0.1);
	Check(Shut.People()[0].Shelter < 0, "a door no way leads to is none");
}

TEST(town_each_his_own_place_in_a_room)
{
	// A room behind a doorway at x 10, four places in it; five run there from the west.
	const std::vector<Spot> Room = {{{12.0, 0.0, 0.0}, 0.0}, {{13.0, 0.0, 0.0}, 0.0}, {{12.0, 0.0, 1.0}, 0.0}, {{13.0, 0.0, 1.2}, 0.0}};
	std::vector<Vec3> Street;
	for (int K = 0; K < 5; ++K)
	{
		Street.push_back({2.0, 0.0, -6.0 + 3.0 * K});
	}
	Townsfolk T(Street, {}, {}, 5, 4);
	T.SetShelters(Room);
	bool bIn = false;
	T.SetRouter([&bIn](const Vec3& From, const Vec3& To) {
		const bool bA = From.X > 10.0, bB = To.X > 10.0;
		bIn = bIn || bB;
		return bA == bB ? std::vector<Vec3>{To} : std::vector<Vec3>{{10.0, 0.0, 0.0}, To};
	});
	for (int I = 0; I < 50; ++I)
	{
		T.Tick(0.1);
	}
	T.HearShot({-8.0, 0.0, 0.0});
	double Worst = 0.0;
	std::vector<double> Was(5, 0.0);
	for (int I = 0; I < 1500; ++I)
	{
		for (size_t K = 0; K < 5; ++K)
		{
			Was[K] = T.People()[K].Pos.X;
		}
		T.Tick(0.1);
		for (size_t K = 0; K < 5; ++K)
		{
			const Person& P = T.People()[K];
			if ((Was[K] - 10.0) * (P.Pos.X - 10.0) < 0.0)
			{
				Worst = std::max(Worst, std::abs(P.Pos.Z));
			}
		}
		if (I == 110)
		{
			int Inside = 0;
			double Nearest = 99.0;
			for (size_t K = 0; K < 5; ++K)
			{
				Inside += T.People()[K].Now == Doing::Inside;
				for (size_t J = 0; J < K; ++J)
				{
					if (T.People()[K].Now == Doing::Inside && T.People()[J].Now == Doing::Inside && T.People()[K].Shelter != T.People()[J].Shelter)
					{
						Nearest = std::min(Nearest, (T.People()[K].Pos - T.People()[J].Pos).Length());
					}
				}
			}
			Check(Inside == 5, "all five are in: " + std::to_string(Inside));
			Check(Nearest > 0.5, "and not in one another: " + std::to_string(Nearest));
		}
	}
	Check(Worst < 0.55, "in and out by the doorway, not through the wall beside it: " + std::to_string(Worst));
	for (const Person& P : T.People())
	{
		Check(P.Now != Doing::Inside, "and out again when it is quiet");
	}
}
