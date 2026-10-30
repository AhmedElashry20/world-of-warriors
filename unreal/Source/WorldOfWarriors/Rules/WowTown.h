// World of Warriors: townspeople (the test bed's scenes/range/townsfolk.gd, its server rules without
// the city map), standard C++. The server runs their day: each walks to a goal (a stall to shop at,
// a bench to sit on, someone to talk to, a spot on the street to look round), does it a while,
// then picks the next. Walking steers: they speed up and slow down gradually, keep their own pace
// and step around each other and the players. Gunfire nearby sends them running to the street spot
// furthest from it, until it has been quiet a while. They take no hits yet.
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
};

struct Spot
{
	Vec3 At;
	double Face = 0.0;  // the yaw one stands at it with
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
};

using Router = std::function<std::vector<Vec3>(const Vec3& From, const Vec3& To)>;

class Townsfolk
{
public:
	// `Count` people on random street spots; the same town from the same seed.
	Townsfolk(std::vector<Vec3> Streets, std::vector<Spot> Stalls, std::vector<Spot> Benches, int Count, uint64_t Seed);
	void SetRouter(Router R) { Route = std::move(R); }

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
	bool Taken(const Vec3& At) const;
	Vec3 Separation(size_t I, const std::vector<Vec3>& Others) const;

	std::vector<Vec3> Streets;
	std::vector<Spot> Stalls;
	std::vector<Spot> Benches;
	std::vector<Person> Folk;
	Router Route;
	uint64_t Rng;
};

} // namespace Wow::Town
