// World of Warriors: what goes over the network at 100 players, standard C++. The Godot game's
// core/net/compact.gd (Compact) and scenes/range/range.gd (same_state, pack_board, nearest,
// far_every), with the same bytes: a player's own state in Compact's form, the prediction check that
// skips a replay when the server agrees, the match's table as five numbers a row, and which players
// go in a snapshot so that it fits the 1,392 bytes a packet carries.
#pragma once

#include <cstddef>
#include <cstdint>
#include <map>
#include <string>
#include <utility>
#include <vector>

// Apple's Objective-C headers define Nil as a macro.
#ifdef Nil
#undef Nil
#endif

namespace Wow::Net
{

// A value as Compact carries it: nothing, a bool, a whole number, a float, text, bytes or a list.
struct Value
{
	enum class Kind : std::uint8_t
	{
		Nil,
		Bool,
		Int,
		Float,
		Text,
		Bytes,
		List,
		Other,  // Godot's var_to_bytes of anything else, kept as it came
	};
	Kind K = Kind::Nil;
	bool B = false;
	std::int64_t I = 0;
	double F = 0.0;
	std::string S;
	std::vector<std::uint8_t> Raw;
	std::vector<Value> L;

	static Value Of(bool V) { Value X; X.K = Kind::Bool; X.B = V; return X; }
	static Value Of(int V) { Value X; X.K = Kind::Int; X.I = V; return X; }
	static Value Of(std::int64_t V) { Value X; X.K = Kind::Int; X.I = V; return X; }
	static Value Of(double V) { Value X; X.K = Kind::Float; X.F = V; return X; }
	static Value Of(std::string V) { Value X; X.K = Kind::Text; X.S = std::move(V); return X; }
	static Value Of(std::vector<Value> V) { Value X; X.K = Kind::List; X.L = std::move(V); return X; }
	static Value OfBytes(std::vector<std::uint8_t> V) { Value X; X.K = Kind::Bytes; X.Raw = std::move(V); return X; }
	bool IsNumber() const { return K == Kind::Int || K == Kind::Float; }
	double Number() const { return K == Kind::Int ? static_cast<double>(I) : F; }
};

// Compact's tags (core/net/compact.gd).
namespace Tag
{
constexpr std::uint8_t Nil = 0, False = 1, True = 2, I8 = 3, I16 = 4, I32 = 5, I64 = 6, F32 = 7, F0 = 8,
	List = 9, Text = 10, Bytes = 11, Other = 12, Small = 64, SmallMax = 191;
}

std::vector<std::uint8_t> Pack(const Value& V);
// False for bytes that are not one value (cut, an unknown tag, bytes left over).
bool Unpack(const std::vector<std::uint8_t>& Data, Value& Out);

// The server's state for our acked input (a snapshot, perhaps with the ack after it) is the one this
// client predicted: every field the same, numbers within Tol (range.gd's NetPlayer.same_state).
bool SameState(const Value& Guess, const Value& Server, double Tol = 0.001);

// The match's table: id, team, kills, deaths, points a row.
struct Row
{
	int Team = 0;
	int Kills = 0;
	int Deaths = 0;
	int Points = 0;
};
std::vector<std::int32_t> PackBoard(const std::map<std::int32_t, Row>& Board);
std::map<std::int32_t, Row> UnpackBoard(const std::vector<std::int32_t>& Packed);

// The snapshot's budget.
constexpr int FarEvery = 6;      // the far players go round in at least this many snapshots
constexpr int FarTurnMost = 11;  // and at most this many in one
constexpr int NearMost = 10;     // the nearest players in every snapshot
constexpr int BriefSize = 47;    // one other player's brief state, bytes
constexpr int PacketBytes = 1392;

int FarTurns(int Players);
// The ids of the Most nearest of Near (squared distance, id), all of them when no more, in the
// order they came then.
std::vector<std::int32_t> Nearest(std::vector<std::pair<double, std::int32_t>> Near, int Most);

} // namespace Wow::Net
