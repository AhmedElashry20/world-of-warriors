// The network at 100 players (WowNet): Compact's bytes equal to the Godot game's
// (data/compact_state.bin, written by tools/compact_fixture.gd from tests/data/compact_state.gd), the
// prediction check, the match's table, and the snapshot's budget.
#include "../Source/WorldOfWarriors/Rules/WowNet.h"
#include "harness.h"

#include <fstream>
#include <iterator>
#include <string>
#include <vector>

using namespace Wow;
using Net::Value;

namespace
{
std::vector<std::uint8_t> Fixture()
{
	std::string Dir = __FILE__;
	Dir = Dir.substr(0, Dir.find_last_of("/\\") + 1);
	std::ifstream F(Dir + "data/compact_state.bin", std::ios::binary);
	return std::vector<std::uint8_t>((std::istreambuf_iterator<char>(F)), std::istreambuf_iterator<char>());
}

Value I(int V) { return Value::Of(V); }
Value I64(std::int64_t V) { return Value::Of(V); }
Value F(double V) { return Value::Of(V); }
Value L(std::vector<Value> V) { return Value::Of(std::move(V)); }

// tests/data/compact_state.gd's STATE.
Value State()
{
	return L({I(123456789), F(-486.33273), F(269.0), F(-239.24132), F(30.466619), F(0.0), F(9.786988), F(-2.4628394), F(0.0),
		I(1), I(0), F(100.0), I(1),
		L({I(0), F(0.0), I(2), F(0.0), F(0.0), I(0), I(1), F(0.0), I(-1), I(0), I(3), I(1), F(0.0), Value::Of(std::string()), I(0),
			F(0.0), I(0), I(0), F(0.0), I(1), L({I(30), I(90), I(0), I(1)}), L({I(7), I(21), I(0), I(0)})}),
		F(0.0), F(0.0), L({}), L({F(100.0), F(100.0), I(2), I(1), I(0), F(0.0), I(0)}), I(2), L({I(0), F(0.0)}),
		L({F(0.0), F(0.0), F(80.123456), I(0), F(0.0)}), I(4211)});
}
} // namespace

TEST(net_compact_bytes_match_godot)
{
	const std::vector<std::uint8_t> Godot = Fixture();
	Check(Godot.size() == 132, "the fixture is there (" + std::to_string(Godot.size()) + " bytes)");
	Check(Net::Pack(State()) == Godot, "the same bytes as the Godot game's Compact");
	Value Back;
	Check(Net::Unpack(Godot, Back) && Net::SameState(State(), Back), "Godot's bytes read back as the state");
}

TEST(net_compact_types_and_junk)
{
	const Value V = L({I(0), F(0.0), I(7), F(7.5), I(-3), I(300), I(-70000), I64(5000000000), Value::Of(std::string("NIMR")),
		Value::Of(true), Value(), Value::OfBytes({1, 2})});
	Value Back;
	Check(Net::Unpack(Net::Pack(V), Back) && Back.L.size() == 12, "a list of each kind comes back");
	Check(Back.L[0].K == Value::Kind::Int && Back.L[1].K == Value::Kind::Float && Back.L[3].F == 7.5, "whole stays whole, float float");
	Check(Back.L[4].I == -3 && Back.L[5].I == 300 && Back.L[6].I == -70000 && Back.L[7].I == 5000000000, "8, 16, 32, 64-bit");
	Check(Back.L[8].S == "NIMR" && Back.L[9].B && Back.L[10].K == Value::Kind::Nil && Back.L[11].Raw.size() == 2, "text, bool, nil, bytes");
	std::vector<std::uint8_t> Cut = Net::Pack(State());
	Cut.resize(Cut.size() - 3);
	Check(!Net::Unpack(Cut, Back), "cut bytes: nothing");
	Check(!Net::Unpack({250, 1, 2}, Back), "an unknown tag: nothing");
	std::vector<std::uint8_t> More = Net::Pack(State());
	More.push_back(0);
	Check(!Net::Unpack(More, Back), "a byte too many: nothing");
}

TEST(net_same_state)
{
	Value Server = State();
	Check(Net::SameState(State(), Server), "the same state");
	Server.L[1].F += 0.0004;
	Check(Net::SameState(State(), Server), "0.4 mm apart: the same");
	Server.L[1].F += 0.05;
	Check(!Net::SameState(State(), Server), "5 cm apart: rewound");
	Value Hit = State();
	Hit.L[11].F = 76.0;
	Check(!Net::SameState(State(), Hit), "hp lower on the server: rewound");
	Value Round = State();
	Round.L[13].L[20].L[0].I = 29;
	Check(!Net::SameState(State(), Round), "a round fewer in the magazine: rewound");
	Value Cut = State();
	Cut.L.resize(10);
	Check(!Net::SameState(State(), Cut), "a cut state: rewound");
}

TEST(net_board)
{
	const std::map<std::int32_t, Net::Row> Board = {{7, {0, 4, 2, 650}}, {-3, {1, 0, 5, 40}}, {123456789, {1, 12, 0, 2100}}};
	const std::vector<std::int32_t> Packed = Net::PackBoard(Board);
	Check(Packed.size() == 15, "five numbers a row");
	const auto Back = Net::UnpackBoard(Packed);
	Check(Back.size() == 3 && Back.at(-3).Deaths == 5 && Back.at(123456789).Points == 2100 && Back.at(7).Team == 0, "rows back");
	Check(Net::UnpackBoard({}).empty(), "an empty table");
}

TEST(net_snapshot_budget)
{
	Check(Net::FarTurns(16) == Net::FarEvery && Net::FarTurns(100) == 10, "16 players in six turns, 100 in ten");
	int Worst = 0;
	for (int N = 1; N < 160; ++N)
	{
		const int T = Net::FarTurns(N);
		Worst = std::max(Worst, (N + T - 1) / T);
	}
	Check(Worst <= Net::FarTurnMost, "never more than 11 far ones in a snapshot");
	Check(200 + (Net::FarTurnMost + Net::NearMost) * Net::BriefSize + 120 < Net::PacketBytes, "own, a turn and the nearest fit a packet");
	std::vector<std::pair<double, std::int32_t>> Near;
	for (int i = 0; i < 30; ++i)
	{
		Near.emplace_back(static_cast<double>((i * 7) % 30), i);
	}
	const std::vector<std::int32_t> Got = Net::Nearest(Near, Net::NearMost);
	Check(Got.size() == 10, "a crowd of 30: the 10 nearest");
	bool bNearOnly = true;
	for (const std::int32_t Id : Got)
	{
		bNearOnly = bNearOnly && (Id * 7) % 30 < 10;
	}
	Check(bNearOnly, "and only the nearest");
	Check(Net::Nearest({{9.0, 3}, {1.0, 4}}, 10) == std::vector<std::int32_t>{3, 4}, "few: all, in their order");
}
