// World of Warriors: who is met in the streets of each city, and what they wear there (standard C++). The
// same city, seed and number give the same person on every machine, so only the numbers are sent.
// Each piece names a mesh made by Tools/people (a man's or a woman's), with the colours it is worn in.
#pragma once

#include <cstdint>
#include <string>
#include <vector>

namespace Wow::People
{

enum class City : uint8_t
{
	Riyadh,
	Gulf,       // Dubai, Deira, Abu Dhabi
	Jeddah,
	Cairo,
	Khartoum,
	Damascus,
	Amman,
	Beirut,
	Baghdad,
	Tripoli,
	Algiers,
	Town,       // the desert town of the test range
};

// By a level's or a district's name ("Cairo", "riyadh_olaya"); a name that is none of them is the town's.
City CityOf(const std::string& Name);

// What someone is there for: it decides the age, the clothes and what is in the hands.
enum class Work : uint8_t
{
	Passing,
	Seller,     // behind his stall
	Waiter,     // among the tables with a tray of tea
	Sitter,     // at a cafe
	Elder,      // an old man on a bench
	Sweeper,
	Baker,      // with a tray of bread on his head
};

enum class Age : uint8_t
{
	Young,
	Grown,
	Old,
};

// (Light, not as seen on the screen: linear.)
struct Colour
{
	double R = 1.0;
	double G = 1.0;
	double B = 1.0;
};

struct Piece
{
	std::string Name;
	Colour Main;
	Colour Second;
};

struct Look
{
	bool bFemale = false;
	Age Years = Age::Grown;
	std::vector<Piece> Pieces;    // the head first, what covers it last
	Colour Skin;
	double Beard = 0.0;           // 0 shaven .. 1 full
	double Height = 1.0;          // of the mesh's own
	double Width = 1.0;
	std::string Carry;            // what is in the hand while walking: "bag" or nothing
};

// Everyone of one place, in order. No two of them are dressed alike.
std::vector<Look> Dress(City Where, const std::vector<Work>& Works, uint64_t Seed);

// Whether two would be taken for the same person from across a street.
bool Alike(const Look& A, const Look& B);

// Every piece `Dress` may name, for whoever must have them ready ("m_thobe", "f_abaya").
std::vector<std::string> Wardrobe();

} // namespace Wow::People
