// A side's bots together (Rules/WowSquad.h): on a street of our own, 200 m long, with something to get
// behind every six metres on both sides.
#include "../Source/WorldOfWarriors/Rules/WowAi.h"
#include "../Source/WorldOfWarriors/Rules/WowSquad.h"
#include "harness.h"

#include <algorithm>

using namespace Wow;

namespace
{
	class FStreet final : public Squad::IGround
	{
	public:
		bool bBare = false;
		std::vector<Squad::Spot> Spots;
		FStreet()
		{
			for (int I = 0; I < 34; ++I)
			{
				for (const double Side : {-5.0, 5.0})
				{
					Squad::Spot S;
					S.At = {I * 6.0 + (Side > 0 ? 3.0 : 0.0), 0.0, Side};
					// Low against both ends of the street, nothing high.
					S.Low = static_cast<uint16_t>(0b1000000111000001u | (0b111u << 7));
					Spots.push_back(S);
				}
			}
		}
		std::vector<Vec3> Way(const Vec3& From, const Vec3& To) const override { return {From, To}; }
		void SpotsNear(const Vec3& At, double Within, std::vector<Squad::Spot>& Out) const override
		{
			for (const Squad::Spot& S : Spots)
			{
				if (!bBare && std::hypot(S.At.X - At.X, S.At.Z - At.Z) <= Within)
				{
					Out.push_back(S);
				}
			}
		}
		bool Clear(const Vec3&, const Vec3&) const override { return true; }
	};

	// Walks everybody as ordered for `Seconds`; how many of the side were on the move at once, at most.
	struct FMarch
	{
		int MostMoving = 0;
		double Together = 0.0;
		double Apart = 0.0;
		std::vector<Squad::Call> Calls;
	};
	FMarch March(Squad::Leader& L, std::vector<Squad::Man>& Men, const Squad::Goal& G, const FStreet& Street, double Seconds, bool bSeen = false)
	{
		FMarch Out;
		int Thrown = 0;
		for (double T = 0.0; T < Seconds; T += 0.1)
		{
			if (bSeen)
			{
				L.Seen({180.0, 0.0, 0.0});
			}
			L.Step(0.1, Men, {G}, {200.0, 0.0, 0.0}, Street);
			int Moving = 0;
			for (Squad::Man& M : Men)
			{
				const Squad::Order& O = L.OrderFor(M.Id);
				const Vec3 D = O.To - M.At;
				if (O.What == Squad::Order::Kind::Go && D.Length() > 0.3)
				{
					M.At += D.Normalized() * std::min(D.Length(), 0.45);
					++Moving;
				}
				if (O.What == Squad::Order::Kind::Smoke && O.Smoke != Thrown)
				{
					Thrown = O.Smoke;
					--M.Smokes;
				}
			}
			Out.MostMoving = std::max(Out.MostMoving, Moving);
			(Moving > 1 ? Out.Together : Out.Apart) += 0.1;
			for (const Squad::Call& C : L.TakeCalls())
			{
				Out.Calls.push_back(C);
			}
		}
		return Out;
	}
}

TEST(squad_spots)
{
	Squad::Spot S;
	S.Low = 0b11;
	Check(Squad::Hides(S, 0) && Squad::Shoots(S, 0) && Squad::Worth(S, 0) == 3, "low cover: hidden, and over it");
	S.High = 0b11111;
	Check(Squad::Worth(S, 1) == 3, "a high wall: past its corner");
	S.High = 0xffff;
	Check(Squad::Worth(S, 1) == 2, "walls all round: hidden only");
	Check(Squad::Worth(S, 8) == 1, "nothing on that side");
	Check(Squad::Sector({0, 0, 0}, {1, 0, 0}) == 0 && Squad::Sector({0, 0, 0}, {0, 0, 1}) == 4 && Squad::Sector({0, 0, 0}, {-1, 0, 0}) == 8, "directions");
}

TEST(squad_moves_out_together)
{
	FStreet Street;
	Squad::Leader L;
	std::vector<Squad::Man> Men{{-1, {0, 0, -1}}, {-2, {0, 0, 1}}, {-3, {-3, 0, -2}}, {-4, {-3, 0, 2}}};
	Squad::Goal G;
	G.At = {190.0, 0.0, 0.0};
	const FMarch M = March(L, Men, G, Street, 12.0);
	Check(M.MostMoving == 4, "nothing heard and far to go: all four on the move");
	Check(Men[0].At.X > 25.0, "and they get on");
	for (size_t I = 0; I < Men.size(); ++I)
	{
		for (size_t J = I + 1; J < Men.size(); ++J)
		{
			Check((Men[I].At - Men[J].At).Length() > 1.5, "spread out (" + std::to_string(I) + "-" + std::to_string(J) + " " + std::to_string((Men[I].At - Men[J].At).Length()) + ")");
		}
	}
}

TEST(squad_by_bounds_under_the_enemys_eye)
{
	FStreet Street;
	Squad::Leader L;
	std::vector<Squad::Man> Men{{-1, {80, 0, -5}}, {-2, {80, 0, 5}}};
	Squad::Goal G;
	G.At = {150.0, 0.0, 0.0};
	const FMarch M = March(L, Men, G, Street, 40.0, true);
	Check(M.Apart > M.Together * 3.0, "one moves while the other watches");
	Check(Men[0].At.X > 140.0 && Men[1].At.X > 140.0, "and both get there");
	Check(std::any_of(M.Calls.begin(), M.Calls.end(), [](const Squad::Call& C) { return C.What == Squad::Say::Moving; }), "said on the radio");
}

TEST(squad_holds_the_ways_in)
{
	FStreet Street;
	Squad::Leader L;
	std::vector<Squad::Man> Men{{-1, {100, 0, -3}}, {-2, {100, 0, 3}}, {-3, {96, 0, -3}}, {-4, {96, 0, 3}}};
	Squad::Goal G;
	G.At = {106.0, 0.0, 0.0};
	G.Radius = 8.0;
	G.Ways = {{130.0, 0.0, 0.0}, {80.0, 0.0, 0.0}};
	March(L, Men, G, Street, 15.0);
	int East = 0;
	int West = 0;
	for (const Squad::Man& M : Men)
	{
		const Squad::Order& O = L.OrderFor(M.Id);
		Check(O.What == Squad::Order::Kind::Hold && O.bLook, "each holds");
		Check((M.At - G.At).Length() < G.Radius, "inside it, or it is not theirs");
		(O.LookAt.X > 106.0 ? East : West) += 1;
	}
	Check(East == 2 && West == 2, "two facing each way in");
}

TEST(squad_guards_change_their_posts)
{
	FStreet Street;
	Squad::Leader L;
	std::vector<Squad::Man> Men{{-1, {100, 0, -3}}, {-2, {100, 0, 3}}, {-3, {96, 0, -3}}, {-4, {96, 0, 3}}};
	Squad::Goal G;
	G.At = {106.0, 0.0, 0.0};
	G.Radius = 8.0;
	G.Ways = {{130.0, 0.0, 0.0}, {80.0, 0.0, 0.0}};
	March(L, Men, G, Street, 15.0);
	std::vector<double> Still(Men.size(), 0.0), Longest(Men.size(), 0.0);
	std::vector<Vec3> At;
	for (const Squad::Man& M : Men)
	{
		At.push_back(M.At);
	}
	int Calls = 0;
	int Most = 0;
	for (double T = 0.0; T < 120.0; T += 1.0)
	{
		const FMarch Did = March(L, Men, G, Street, 1.0);
		Calls += static_cast<int>(Did.Calls.size());
		Most = std::max(Most, Did.MostMoving);
		for (size_t I = 0; I < Men.size(); ++I)
		{
			Still[I] = (Men[I].At - At[I]).Length() > 1.0 ? 0.0 : Still[I] + 1.0;
			Longest[I] = std::max(Longest[I], Still[I]);
			At[I] = Still[I] > 0.0 ? At[I] : Men[I].At;
			Check((Men[I].At - G.At).Length() < G.Radius + 5.5, "never away from the place");
		}
	}
	for (const double S : Longest)
	{
		Check(S < 45.0, "nobody stands in one post the whole match");
	}
	Check(Most < 4, "somebody always stays and watches");
	Check(Calls <= 2, "and nothing is said about it");
}

TEST(squad_smoke_before_open_ground)
{
	FStreet Street;
	// Open from 60 to 90.
	Street.Spots.erase(std::remove_if(Street.Spots.begin(), Street.Spots.end(), [](const Squad::Spot& S) { return S.At.X > 61.0 && S.At.X < 75.0; }), Street.Spots.end());
	Squad::Leader L;
	std::vector<Squad::Man> Men{{-1, {60, 0, -5}, 100.0, 1}, {-2, {57, 0, 5}, 100.0, 1}};
	Squad::Goal G;
	G.At = {150.0, 0.0, 0.0};
	const FMarch M = March(L, Men, G, Street, 20.0, true);
	Check(std::any_of(M.Calls.begin(), M.Calls.end(), [](const Squad::Call& C) { return C.What == Squad::Say::Smoke; }), "a smoke before the crossing");
	Check(Men[0].Smokes + Men[1].Smokes == 1, "one, not everybody's");
	Check(std::max(Men[0].At.X, Men[1].At.X) > 74.0, "then across");
}

TEST(squad_no_cover_still_goes_on)
{
	FStreet Street;
	Street.bBare = true;
	Squad::Leader L;
	std::vector<Squad::Man> Men{{-1, {0, 0, 0}}};
	Squad::Goal G;
	G.At = {60.0, 0.0, 0.0};
	March(L, Men, G, Street, 40.0);
	Check((Men[0].At - G.At).Length() < G.Radius, "bare ground does not stop him");
}

TEST(squad_second_pair_goes_round)
{
	FStreet Street;
	Squad::Leader L;
	std::vector<Squad::Man> Men{{-1, {0, 0, -1}}, {-2, {0, 0, 1}}, {-3, {-3, 0, -2}}, {-4, {-3, 0, 2}}};
	Squad::Goal G;
	G.At = {100.0, 0.0, 0.0};
	G.Ways = {{70.0, 0.0, 0.0}, {100.0, 0.0, 30.0}, {130.0, 0.0, 0.0}};
	const FMarch M = March(L, Men, G, Street, 1.0);
	Check(std::any_of(M.Calls.begin(), M.Calls.end(), [](const Squad::Call& C) { return C.What == Squad::Say::Flanking; }), "said so");
}

TEST(squad_order_only_when_quiet)
{
	Squad::Order O;
	O.What = Squad::Order::Kind::Watch;
	O.To = {1, 0, 0};
	O.bLook = true;
	O.LookAt = {50, 1, 0};
	O.bCrouch = true;
	Ai::Intent I;
	I.Mode = Ai::State::Combat;
	I.bMove = true;
	Squad::Carry(O, {1, 0, 0}, I);
	Check(I.bMove && !I.bCrouch, "a fight is his own");
	I.Mode = Ai::State::Patrol;
	Squad::Carry(O, {1, 0, 0}, I);
	Check(!I.bMove && I.bCrouch && I.bLook && I.LookAt.X == 50.0, "else as ordered");
}

TEST(squad_radio_is_not_a_chatter)
{
	Squad::Radio R;
	int Said = 0;
	for (int I = 0; I < 600; ++I)
	{
		R.Step(0.1);
		Said += R.May(Squad::Say::Moving) ? 1 : 0;
		Said += R.May(Squad::Say::Covering) ? 1 : 0;
	}
	Check(Said <= 10 && Said >= 6, "a call now and then in a minute");
}
