// What a place does to a sound: the kind of place from the walls round the ear, the walls' own slaps, the
// tails, and that loud things push the city down and let it back.
#include "../Source/WorldOfWarriors/Rules/WowAcoustics.h"
#include "../Source/WorldOfWarriors/Rules/WowAmbience.h"
#include "harness.h"

#include <cmath>

using namespace Wow;
using namespace Wow::Acoustics;

namespace
{

// A street `Wide` metres from wall to wall running along Z, with or without a roof.
Look Between(double Wide, double Up = -1.0)
{
	Look L;
	L.Up = Up;
	for (int I = 0; I < Rays; ++I)
	{
		const double Across = std::fabs(std::cos(6.28318530717958648 * I / Rays));
		const double D = Across > 1e-6 ? Wide * 0.5 / Across : 1e9;
		L.Side[I] = D < FarRay ? D : -1.0;
	}
	return L;
}

Look Round(double D, int Walls, double Up = -1.0)
{
	Look L;
	L.Up = Up;
	for (int I = 0; I < Walls; ++I)
	{
		L.Side[I] = D;
	}
	return L;
}

} // namespace

TEST(acoustics_kind_of_place)
{
	Check(PlaceOf(Look()) == Place::Open, "nothing round it: the open");
	Check(PlaceOf(Round(60.0, 3)) == Place::Open, "a house or two far off: still the open");
	Check(PlaceOf(Between(3.0)) == Place::Lane, "three metres from wall to wall: a lane");
	Check(PlaceOf(Between(12.0)) == Place::Street, "twelve: a street");
	Check(PlaceOf(Round(40.0, Rays)) == Place::Square, "houses forty metres off all round: a square");
	Check(PlaceOf(Between(5.0, 4.0)) == Place::Covered, "a roof over a lane: a covered market");
	Check(PlaceOf(Round(3.0, Rays, 2.8)) == Place::Room, "a roof and walls all round: a room");
	Check(PlaceOf(Round(3.0, Rays - 1, 2.8)) == Place::Room, "with its door open too");
	Check(PlaceOf(Round(3.0, 8, 2.8)) == Place::Covered, "a roof and half the walls: a gallery");
	Near(EnclosureOf(Place::Lane), 0.2, "the test bed's alley", 1e-12);
	Near(EnclosureOf(Place::Covered), 0.35, "its covered market", 1e-12);
	Near(EnclosureOf(Place::Room), 1.0, "its room", 1e-12);
}

TEST(acoustics_walls_throw_a_shot_back)
{
	// A square with walls 34 m off: one's own shot comes back after 0.2 s, from the wall, much weaker.
	const Vec3 Ear{10.0, 1.7, -4.0};
	const std::vector<Echo> Own = Echoes(Ear, Ear, Round(34.0, Rays), 3);
	Check(Own.size() == 1, "walls all as far away answer as one (" + std::to_string(Own.size()) + ")");
	if (!Own.empty())
	{
		Near(Own[0].Delay, 68.0 / 343.0, "there and back", 1e-9);
		Near((Own[0].At - Ear).Length(), 34.0, "from the wall", 1e-9);
		Check(Own[0].Db < -15.0 && Own[0].Db > -30.0, "well under the shot");
	}
	Look Uneven;
	Uneven.Side[0] = 20.0;
	Uneven.Side[8] = 60.0;
	const std::vector<Echo> Two = Echoes(Ear, Ear, Uneven, 3);
	Check(Two.size() == 2 && Two[0].Delay < Two[1].Delay && Two[0].Db > Two[1].Db, "the near wall first and louder");
	Check(Echoes(Ear, Ear, Between(3.0), 3).size() <= 1, "a lane's own walls answer too soon to be told from the shot");
	Check(Echoes(Ear, Ear, Look(), 3).empty(), "nothing answers in the desert");
	// Another's shot down the same way as the wall: the echo comes after it, never before.
	for (const Echo& E : Echoes(Ear, Ear + Vec3{50.0, 0.0, 0.0}, Uneven, 3))
	{
		Check(E.Delay >= EchoAfter && E.Db <= 0.0, "after the shot and under it");
	}
}

TEST(acoustics_tails)
{
	Eq(TailKey(Place::Lane, WeightOf("rifle"), 4), "tail_lane_heavy_1", "a rifle in a lane");
	Eq(TailKey(Place::Square, WeightOf("smg"), 1), "tail_square_light_2", "a light gun in a square");
	Eq(TailKey(Place::Room, WeightOf("explosion_close"), 9), "tail_room_boom", "a blast in a room");
	Check(TailDb(Place::Room, Weight::Heavy, 0, true, false) > TailDb(Place::Lane, Weight::Heavy, 0, true, false)
			&& TailDb(Place::Lane, Weight::Heavy, 0, true, false) > TailDb(Place::Open, Weight::Heavy, 0, true, false),
		"the more shut in, the more comes back");
	Check(TailDb(Place::Street, Weight::Heavy, 200, false, false) < TailDb(Place::Street, Weight::Heavy, 30, false, false), "a far shot's tail is weaker");
	const double Fall = TailDb(Place::Street, Weight::Heavy, 48, false, false) - TailDb(Place::Street, Weight::Heavy, 96, false, false);
	Check(Fall > 2.0 && Fall < 6.0, "but falls slower than the shot (" + std::to_string(Fall) + " dB a doubling)");
	Check(TailDb(Place::Street, Weight::Heavy, 0, true, true) < TailDb(Place::Street, Weight::Heavy, 0, true, false) - 12.0, "a suppressed one leaves little");
}

TEST(acoustics_loud_things_push_the_city_down)
{
	Duck D;
	Near(D.Step(0.016), 0.0, "nothing: as it is", 1e-12);
	D.Push(DuckOfShot(0.0, true, false), 0.12, 0.8);
	for (int I = 0; I < 6; ++I)
	{
		D.Step(0.016);
	}
	Near(D.Db(), -9.0, "one's own shot: nine under within a tenth of a second", 1e-9);
	for (int I = 0; I < 80; ++I)
	{
		D.Step(0.016);
	}
	Near(D.Db(), 0.0, "and back after it", 1e-9);
	D.Push(BlastDuckDb, 0.8, BlastDuckSeconds - 0.8);
	for (int I = 0; I < 10; ++I)
	{
		D.Step(0.016);
	}
	D.Push(DuckOfShot(30.0, false, false), 0.12, 0.8);
	D.Step(0.016);
	Near(D.Db(), BlastDuckDb, "a shot after a blast does not lift it", 1e-9);
	Check(DuckOfShot(20.0, false, false) < DuckOfShot(80.0, false, false) && DuckOfShot(200.0, false, false) >= 0.0, "a far shot leaves the city as it is");
	Near(RingAfterBlast(0.0), -1.0, "ears ring beside a blast", 1e-9);
	Check(RingAfterBlast(20.0) <= -79.0, "not at twenty metres");
	Near(Frightens(false), Ambience::HushWithin, "a shot frightens as far as the city's rule has it", 1e-12);
	Near(Frightens(true), Ambience::HushQuiet, "and a suppressed one", 1e-12);
}

TEST(acoustics_a_shot_falls_with_its_way_as_in_the_test_bed)
{
	Near(ShotDb("rifle", 10.0, false), 2.0, "near: the close recording, a little up", 1e-9);
	Near(ShotDb("rifle", 120.0, false) - ShotDb("rifle", 240.0, false), 6.02, "six decibels with each doubling", 0.01);
	Check(ShotDb("sniper", 1100.0, false) > -79.0 && ShotDb("pistol", 1100.0, false) <= -79.0, "a sniper's rifle carries where a pistol does not");
	Check(ShotDb("rifle", 70.0, true) <= -79.0 && ShotDb("rifle", 30.0, true) > -79.0, "a can keeps it near");
	Check(ShotDb("rifle", 30.0, true) < ShotDb("rifle", 30.0, false) - 10.0, "and quiet");
	Check(AirTop(20.0) > 19000.0 && AirTop(300.0) < 6000.0 && AirTop(5000.0) >= 1300.0, "the air takes the top first");
	Check(BlastDb(900.0) > -40.0 && BlastDb(1300.0) <= -79.0, "a blast is heard out to twelve hundred metres");
	Vec3 Where;
	const Vec3 From{0, 1.6, 0}, To{100, 1.6, 0};
	Check(Passing(From, To, {50, 1.6, 5}, WhizzWithin, Where) && std::fabs(Where.X - 50.0) < 1e-9, "a bullet five metres off hisses by, at its nearest");
	Check(!Passing(From, To, {50, 1.6, 12}, WhizzWithin, Where), "not at twelve");
	Check(!Passing(From, To, {101, 1.6, 0.5}, WhizzWithin, Where), "nor where it struck");
	Check(WhizzKey(0) == "whizz_1" && WhizzKey(5) == "whizz_6" && WhizzKey(-1) == "whizz_6", "six takes of it");
}
