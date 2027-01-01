// The cities fetched from inside the game (Rules/WowPackList.h): a list that is not as it should be is not
// taken, the sums are SHA-256, a broken download goes on where it stopped.
#include "../Source/WorldOfWarriors/Rules/WowPackList.h"
#include "harness.h"

#include <algorithm>

#define CHECK(What) Check((What), std::string(#What) + " (line " + std::to_string(__LINE__) + ")")

using namespace Wow::Packs;

namespace
{
	const std::string SumA(64, 'a');

	std::string One(const std::string& City, const std::string& Stem, const std::string& Bytes = "1000", const std::string& Sum = SumA)
	{
		std::string Out = "{\"city\":\"" + City + "\",\"files\":[";
		for (const char* End : {".pak", ".ucas", ".utoc"})
		{
			Out += std::string(End) == ".pak" ? "" : ",";
			Out += "{\"name\":\"" + Stem + End + "\",\"bytes\":" + Bytes + ",\"sha256\":\"" + Sum + "\"}";
		}
		return Out + "]}";
	}
	std::string Whole(const std::string& Packs, const std::string& Build = "2027.01.01-abc") { return "{\"build\":\"" + Build + "\",\"packs\":[" + Packs + "]}"; }

	std::string SumOf(const std::string& Text)
	{
		Sha256 S;
		S.Add(Text.data(), Text.size());
		return S.Hex();
	}
}

TEST(packs_list_is_read)
{
	List L;
	std::string Why;
	CHECK(Read(Whole(One("Cairo", "pakchunk101-Mac") + "," + One("Doha", "pakchunk102-Mac", "5")), L, &Why));
	CHECK(L.Build == "2027.01.01-abc");
	CHECK(L.All.size() == 2);
	CHECK(L.Of("Cairo") && L.Of("Cairo")->Bytes() == 3000);
	CHECK(L.Of("Doha") && L.Of("Doha")->Files[2].Name == "pakchunk102-Mac.pak");
	CHECK(!L.Of("Paris"));
	CHECK(Read(Whole(""), L) && L.All.empty());
}

TEST(packs_odd_lists_are_not_taken)
{
	List L;
	CHECK(Read(Whole(One("Cairo", "a")), L));
	const std::string Odd[] = {
		"", "[]", "{", Whole(One("Cairo", "a"), ""), Whole(One("Cairo", "a"), "../x"), Whole(One("Cairo", "a"), "a..b"),
		Whole(One("", "a")), Whole(One("../Cairo", "a")), Whole(One("Cairo", "../a")), Whole(One("Cairo", "/etc/a")), Whole(One("Cairo", "a\\\\b")), Whole(One("Cairo", "a.b")),
		Whole(One("Cairo", "")), Whole(One("Cairo", "a", "0")), Whole(One("Cairo", "a", "-5")), Whole(One("Cairo", "a", "1.5")), Whole(One("Cairo", "a", "99999999999999")),
		Whole(One("Cairo", "a", "\"5\"")), Whole(One("Cairo", "a", "5", "abc")), Whole(One("Cairo", "a", "5", std::string(64, 'G'))),
		Whole(One("Cairo", "a") + "," + One("Cairo", "b")), Whole(One("Cairo", "a") + "," + One("Doha", "a")),
		"{\"build\":\"x\",\"packs\":[{\"city\":\"Cairo\",\"files\":[]}]}",
		"{\"build\":\"x\",\"packs\":[{\"city\":\"Cairo\",\"files\":[{\"name\":\"run.sh\",\"bytes\":5,\"sha256\":\"" + SumA + "\"},{\"name\":\"a.ucas\",\"bytes\":5,\"sha256\":\"" + SumA
			+ "\"},{\"name\":\"a.utoc\",\"bytes\":5,\"sha256\":\"" + SumA + "\"}]}]}",
		"{\"build\":\"x\",\"packs\":[{\"city\":\"Cairo\",\"files\":[{\"name\":\"b.pak\",\"bytes\":5,\"sha256\":\"" + SumA + "\"},{\"name\":\"a.ucas\",\"bytes\":5,\"sha256\":\"" + SumA
			+ "\"},{\"name\":\"a.utoc\",\"bytes\":5,\"sha256\":\"" + SumA + "\"}]}]}",
	};
	for (const std::string& Text : Odd)
	{
		std::string Why;
		CHECK(!Read(Text, L, &Why));
		CHECK(!Why.empty());
	}
	// What was known stays.
	CHECK(L.All.size() == 1 && L.Of("Cairo"));
}

TEST(packs_sums_are_sha256)
{
	CHECK(SumOf("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
	CHECK(SumOf("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
	CHECK(SumOf("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq") == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1");
	Sha256 Million;
	const std::string Thousand(1000, 'a');
	for (int I = 0; I < 1000; ++I)
	{
		Million.Add(Thousand.data(), Thousand.size());
	}
	CHECK(Million.Hex() == "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0");
	// However it is cut up.
	std::string Text;
	for (int I = 0; I < 700; ++I)
	{
		Text += static_cast<char>(I * 31 % 251);
	}
	for (std::size_t Cut = 1; Cut < 200; Cut += 7)
	{
		Sha256 S;
		for (std::size_t At = 0; At < Text.size(); At += Cut)
		{
			S.Add(Text.data() + At, std::min(Cut, Text.size() - At));
		}
		CHECK(S.Hex() == SumOf(Text));
	}
}

TEST(packs_go_on_where_they_stopped)
{
	const std::int64_t Size = Block * 2 + 77;
	std::int64_t Have = 0;
	int Asked = 0;
	for (Span S = Next(Have, Size); S.Any(); S = Next(Have, Size))
	{
		CHECK(S.From == Have && S.Size() <= Block && S.To < Size);
		Have += S.Size();
		++Asked;
	}
	CHECK(Have == Size && Asked == 3);
	CHECK(Next(Size - 1, Size).Size() == 1);
	CHECK(Next(Size + 1, Size).From == 0);
	CHECK(Next(-1, Size).From == 0);

	const Span S = Next(Block, Size);
	const std::string Range = "bytes " + std::to_string(Block) + "-" + std::to_string(Block * 2 - 1) + "/" + std::to_string(Size);
	CHECK(Fits(S, Size, 206, Range, Block));
	CHECK(!Fits(S, Size, 206, Range, Block - 1));
	CHECK(!Fits(S, Size, 206, "bytes 0-99/100", Block));
	CHECK(!Fits(S, Size, 206, "", Block));
	CHECK(!Fits(S, Size, 200, "", Size));
	CHECK(!Fits(S, Size, 404, Range, Block));
	CHECK(Fits(Next(0, 50), 50, 200, "", 50));
	CHECK(!Fits(Next(0, 50), 50, 200, "", 49));
}

TEST(packs_are_tried_again_and_need_room)
{
	CHECK(Wait(0) == 0.0);
	double Sum = 0.0;
	for (int I = 1; I <= 6; ++I)
	{
		CHECK(Wait(I) >= Wait(I - 1) && Wait(I) > 0.0);
		Sum += Wait(I);
	}
	CHECK(Sum > 30.0 && Sum < 120.0);
	CHECK(Wait(7) < 0.0);
	CHECK(HasRoom(Spare + 10, 10));
	CHECK(!HasRoom(Spare + 9, 10));
}
