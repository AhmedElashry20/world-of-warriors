// World of Warriors: the cities that are fetched from inside the game, standard C++ (no engine). The
// first download holds the game and one city; each other city is a pack of its own on the owner's file
// server: three files (the engine's .pak, .ucas, .utoc) named in a list with their sizes and SHA-256 sums.
// Here is what does not depend on the engine: the list read and mistrusted, the sums, which bytes to ask
// for next, when to try again. Fetching, writing and mounting: Online/WowPacks.h.
#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace Wow::Packs
{

struct File
{
	std::string Name;          // no folders in it, and one of the three endings
	std::int64_t Bytes = 0;
	std::string Sha;           // SHA-256, 64 small hex digits
};

struct Pack
{
	std::string City;          // the level's name
	std::vector<File> Files;   // the .pak last: it is the one that is mounted
	std::int64_t Bytes() const;
};

struct List
{
	std::string Build;         // a pack fits only the build it was cooked with
	std::vector<Pack> All;
	const Pack* Of(const std::string& City) const;
};

// The list as the server sends it. Anything odd in it and none of it is taken (`Why` says what): it names
// files that are written to the player's disk.
bool Read(const std::string& Text, List& Out, std::string* Why = nullptr);

constexpr std::int64_t Largest = 8LL << 30;    // no file is larger
constexpr std::int64_t Block = 8LL << 20;      // asked for at a time
constexpr std::int64_t Spare = 300LL << 20;    // left free on the disk

// The next bytes to ask for of a file of which `Have` are on the disk.
struct Span
{
	std::int64_t From = 0;
	std::int64_t To = -1;      // the last one asked for, as HTTP counts
	bool Any() const { return To >= From; }
	std::int64_t Size() const { return To - From + 1; }
};
Span Next(std::int64_t Have, std::int64_t Whole);

// What came back for it: whether it is those bytes and no others. `Code` 206 with the right Content-Range,
// or 200 with the whole of a file that was asked for from its start.
bool Fits(const Span& Asked, std::int64_t Whole, int Code, const std::string& ContentRange, std::int64_t Came);

// Seconds to wait before the next try after `Failed` in a row; below 0: give up, and let the player ask again.
double Wait(int Failed);

bool HasRoom(std::int64_t Free, std::int64_t StillToCome);

// SHA-256 (FIPS 180-4).
class Sha256
{
public:
	Sha256();
	void Add(const void* Data, std::size_t Size);
	std::string Hex();         // ends it

private:
	void Turn(const std::uint8_t* Piece);
	std::array<std::uint32_t, 8> H;
	std::array<std::uint8_t, 64> Left{};
	std::size_t Held = 0;
	std::uint64_t Total = 0;
};

} // namespace Wow::Packs
