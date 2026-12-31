// World of Warriors: townspeople (the test bed's scenes/range/townsfolk.gd, its server rules without
// the city map), standard C++. The server runs their day: each walks to a goal (a stall to shop at,
// a bench to sit on, someone to talk to, a spot on the street to look round), does it a while,
// then picks the next. Walking steers: they speed up and slow down gradually, keep their own pace
// and step around each other and the players. Gunfire nearby sends them running to the street spot
// furthest from it, until it has been quiet a while. They take no hits yet.
// Those with a place of their own (a seller behind his stall, a man at a cafe) keep to it. With doors
// given, gunfire sends people into the nearest house instead: nobody is seen in the street until it has
// been quiet a while, and then each goes back to what he did.
// The way between two points comes from a router the game gives (the level's navigation); without
// one they walk straight.
#pragma once

#include "WowMath.h"

#include <cstdint>
#include <functional>
#include <string>
#include <vector>

namespace Wow::Town
{

constexpr double Accel = 1.6;           // m/s each second
constexpr double Turn = 5.0;
constexpr double PersonalSpace = 1.1;   // m
constexpr double FearRange = 45.0;      // m from a shot
constexpr double FleeSpeed = 3.4;       // m/s
constexpr double TalkReach = 25.0;      // m: a free person this near is someone to talk to
constexpr size_t FleeTried = 6;         // running from a shot: the ways to the furthest few spots weighed
constexpr double ShelterReach = 40.0;   // m: a house whose door is this near is one to run into
constexpr double ShelterWay = 65.0;     // m: and whose way along the streets is no longer than this
constexpr int ShelterPeople = 5;        // at most this many in each
constexpr size_t ShelterTried = 5;      // the ways to the nearest few weighed
constexpr double RoomSize = 3.4;       // m
constexpr double NoWayApart = 3.0;      // m: further than this a spot without a way to it is not walked to
constexpr int FleePerTick = 5;          // a crowd turns to run over a few tenths of a second, not in one

enum class Doing : uint8_t
{
	Walk,    // on the way (the walk blend)
	Shop,
	Sit,
	Talk,
	Listen,
	Look,
	Wait,
	Idle,
	// A place of one's own (Post):
	Sell,
	Arrange,
	Sweep,
	Tea,
	Play,
	Chat,    // sitting and talking
	// In a house, out of the fighting: on his feet in the room, his eyes on the door.
	Inside,
};

struct Spot
{
	Vec3 At;
	double Face = 0.0;  // the yaw one stands at it with
};

// Somebody's own place: what he does there all day.
struct Post
{
	Spot S;
	Doing Kind = Doing::Sell;
};

struct Goal
{
	bool bSet = false;
	Doing Kind = Doing::Idle;
	Vec3 At;
	double Face = 0.0;
	double Time = 0.0;
	int Partner = -1;
};

struct Person
{
	Vec3 Pos;
	Vec3 Vel;
	double Yaw = 0.0;
	double Pace = 1.2;
	std::vector<Vec3> Route;
	Goal G;
	Doing Now = Doing::Walk;
	double Timer = 0.0;
	double Face = 0.0;
	int Partner = -1;
	bool bTalking = false;
	double Swap = 0.0;
	double Fear = 0.0;
	int Own = -1;            // his post
	int Shelter = -1;        // the house he runs to or is in
	bool bIndoors = false;   // on his way through a doorway: no corner is cut
	bool bScared = false;    // has heard a shot and not turned to run yet
	Vec3 Shot;
};

using Router = std::function<std::vector<Vec3>(const Vec3& From, const Vec3& To)>;

class Townsfolk
{
public:
	// `Count` people on random street spots; the same town from the same seed.
	Townsfolk(std::vector<Vec3> Streets, std::vector<Spot> Stalls, std::vector<Spot> Benches, int Count, uint64_t Seed);
	void SetRouter(Router R) { Route = std::move(R); }
	// The first people get these places, one each, and are at them.
	void SetPosts(std::vector<Post> P);
	// Rooms to run into: the places to stand in each. Those within RoomSize of one another are one house's.
	void SetShelters(std::vector<Spot> S);

	// One tick; `Others`: positions to keep clear of (the players).
	void Tick(double Dt, const std::vector<Vec3>& Others = {});
	// A shot at `From`: the people near it run.
	void HearShot(const Vec3& From);

	const std::vector<Person>& People() const { return Folk; }

private:
	double Next01();
	double Between(double A, double B) { return A + (B - A) * Next01(); }
	size_t Pick(size_t N) { return N == 0 ? 0 : static_cast<size_t>(Next01() * static_cast<double>(N)) % N; }
	std::vector<Vec3> Way(const Vec3& From, const Vec3& To) const;
	void Walk(size_t I, double Dt, const std::vector<Vec3>& Others);
	void Activity(size_t I, double Dt);
	void Arrive(size_t I);
	void Finish(size_t I);
	void Choose(size_t I);
	void Flee(size_t I);
	bool TakeShelter(size_t I);
	bool Taken(const Vec3& At) const;
	Vec3 Separation(size_t I, const std::vector<Vec3>& Others) const;

	std::vector<Vec3> Streets;
	std::vector<Spot> Stalls;
	std::vector<Spot> Benches;
	std::vector<Post> Posts;
	std::vector<Spot> Shelters;
	std::vector<std::vector<size_t>> Houses;   // which of them are one house's
	std::vector<Person> Folk;
	Router Route;
	uint64_t Rng;
};

} // namespace Wow::Town
