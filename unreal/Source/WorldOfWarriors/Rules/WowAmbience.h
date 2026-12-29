// World of Warriors: the life of a city as it is heard, standard C++ (client presentation only: nothing
// here is told to a server or taken from one). What sounds there are and how each behaves is a table
// (Content/Data/Ambience/sounds.json); where they can be in a city is a list of places taken from the
// city itself (Content/Data/Ambience/<Level>.json, Tools/make_ambience_places.py). From these, the ear's
// place, the hour and the weather, a Scene says which sounds are heard now, where and how loud.
// - The hour: smiths and scissors by day, cafes into the night, sparrows before sunset, crickets, a dog.
// - The weather: wind moves palms, washing and awnings, and rises before a storm; rain empties the
//   street and drums on canvas and tin; birds keep quiet in both.
// - A shot: people, birds and beasts within its reach stop at once and come back slowly, each by its own
//   distance from it (the test bed's 9 s of quiet and 14 s of return); water, wind and engines go on. So
//   a silent street tells that somebody has been fighting in it.
// - Few at a time: the loudest are kept (MaxVoices), a far one costs nothing.
#pragma once

#include "WowJson.h"
#include "WowMath.h"

#include <cstdint>
#include <string>
#include <utility>
#include <vector>

namespace Wow::Ambience
{

constexpr int MaxVoices = 26;          // sounding at once, beds and all
constexpr double Every = 0.25;         // seconds between two looks at what is round the ear
constexpr double HushSeconds = 9.0;    // quiet after a shot
constexpr double ReturnSeconds = 14.0; // and slowly back
constexpr double HushWithin = 160.0;   // metres from an open shot: nobody goes on working
constexpr double HushQuiet = 25.0;     // ... from a suppressed one
constexpr double StormAhead = 90.0;    // seconds before a storm that its wind is felt
constexpr double FloorDb = -60.0;      // quieter than this is not heard

enum class Kind : int
{
	Loop,    // goes on at its place
	Once,    // now and then, at one of its places
	Far,     // now and then, somewhere out there (no place: a horn, a dog, a ship)
	Bed,     // everywhere: the city itself, no direction
	Moving,  // goes along its lane as it sounds (a handcart)
};

// What makes it: who falls silent at a shot, and who does not care.
enum class Nature : int { People, Bird, Beast, Machine, Water, Air, Music };

struct Place
{
	Vec3 At;
	double DirX = 1.0;   // a lane's way
	double DirZ = 0.0;
	double Size = 0.0;   // a market's shops
};

struct Sound
{
	std::string Id;
	std::string Key;          // the sound set's name; with takes: Key_1 .. Key_<Takes>
	int Takes = 1;
	Kind How = Kind::Once;
	Nature Of = Nature::People;
	std::string At;           // the kind of place (none for Far and Bed)
	double Db = -20.0;        // at Near metres
	double Near = 3.0;
	double Reach = 40.0;      // metres: past this, nothing
	double Least = 0.0;       // not nearer than this (a cart one would have to see)
	double GapLow = 6.0;      // seconds from one to the next, for one place
	double GapHigh = 20.0;
	int Most = 1;             // of this sound at once
	int Places = 4;           // more places than this in earshot do not make it come oftener
	double Long = 3.0;        // seconds one lasts
	double Loud = -16.0;      // the recording's own loudness (LUFS; a short one's loudest moment)
	double Speed = 0.0;       // m/s along the lane
	double Weight = 1.0;      // how much of it this city has (0: none)
	double WindFrom = 0.0, WindFull = 0.0;    // m/s: silent below, all of it above (0, 0: does not care)
	double CalmTo = 0.0, CalmEnd = 0.0;       // m/s: all of it below, none above (0, 0: does not care)
	double RainFrom = 0.0;                    // needs this much rain (0: none needed)
	double RainFactor = 1.0;                  // what is left of it in full rain
	double StormFactor = 1.0;                 // ... with a storm coming
	double DustFactor = 0.0;                  // dust brings it as wind does
	double InDb = 0.0;                        // under a roof and inside walls
	std::vector<std::pair<double, double>> Hours;   // (hour, how much of it) round the day; none: always
	int PlaceList = -1;                       // which of the city's lists
};

struct Air
{
	double Hour = 17.0;       // 0 .. 24
	double Wind = 4.0;        // m/s
	double Rain = 0.0;        // 0 .. 1
	double Dust = 0.0;        // 0 .. 1
	double Coming = 0.0;      // 0 .. 1: a storm on its way (StormComing)
	double Enclosure = 0.0;   // 0 open .. 1 inside (Wow::Sound::EnclosureOf)
};

// One sound being heard. The same Id from step to step is the same voice: a new Id starts, one that is
// gone fades out.
struct Voice
{
	int Id = 0;
	int Sound = 0;       // index into Scene::Table
	int Take = 0;        // 0 .. Takes-1
	Vec3 At;
	double Db = 0.0;     // as heard: distance, hour, weather and hush all in it
	double Pitch = 1.0;
	bool bLoop = false;
	bool bFlat = false;  // no direction
	double Distance = 0.0;
};

// The bare wind's loop under all this (dB, 0 or less; `Strength` 0 .. 1, Wow::Wind::Strength): where palms, cloth
// and sand sound for themselves, a light air is hardly heard by itself, and a gale is all of it.
double BareWind(double Strength);
// How much of a storm is felt before it is here: `NextIn` seconds to a change of weather, for the worse.
double StormComing(bool bWorse, double NextIn);
// The wind as it is heard with a storm coming (m/s).
double WindFelt(double Wind, double Coming);
double ByHour(const std::vector<std::pair<double, double>>& Hours, double Hour);
// What a distance leaves (dB, 0 or less): by the square of it, and to nothing at its reach.
double FallOff(double Distance, double Near, double Reach);

class Scene
{
public:
	// The table and one city's places. False with why when either is not what it should be.
	bool Load(const Json::Value& Sounds, const Json::Value& City, uint64_t Seed, std::string* Error = nullptr);
	bool IsLoaded() const { return !Table.empty(); }

	// A shot or a blast at `Where`, heard out to `Within` metres by those who would stop for it.
	void Bang(const Vec3& Where, double Within);
	// More places found while playing (what another part of the game has put in the street).
	void Add(const std::string& PlaceKind, const Place& P);
	// `Dt` seconds on. What is heard is in Voices().
	void Step(double Dt, const Vec3& Ear, const Air& A);

	const std::vector<Voice>& Voices() const { return Heard; }
	const std::vector<Sound>& Sounds() const { return Table; }
	const std::vector<Place>& PlacesOf(const std::string& PlaceKind) const;
	// How quiet a shot keeps the living at `At` now (1 silent .. 0 as ever).
	double Hushed(const Vec3& At) const;
	const std::string& City() const { return Name; }

	// How much of `S` there is now (0 .. 1), whatever the place: the hour and the weather.
	double Share(const Sound& S, const Air& A) const;

private:
	struct FBang
	{
		Vec3 At;
		double Within = 0.0;
		double Age = 0.0;
	};
	struct FLive
	{
		Voice V;
		double Age = 0.0;
		double Base = 0.0;   // dB at Near before the distance (a market's size, a take's own chance)
		Vec3 Way;            // m/s
		bool bTold = false;  // heard already: a voice under the floor is dropped, not kept waiting
	};
	void Look(double Dt, const Vec3& Ear, const Air& A);
	void Weigh(FLive& L, const Vec3& Ear, const Air& A) const;
	int PickTake(int SoundIndex);
	int ListOf(const std::string& PlaceKind);
	double HushDb(const Sound& S, const Vec3& At) const;

	std::string Name;
	std::vector<Sound> Table;
	std::vector<std::pair<std::string, std::vector<Place>>> Lists;
	std::vector<FBang> Bangs;
	std::vector<FLive> Live;
	std::vector<Voice> Heard;
	std::vector<int> LastTake, TakeBefore;
	double Left = 0.0;
	double Waited = 0.0;
	int NextId = 1;
	Math::Random Rng{1};
};

} // namespace Wow::Ambience
