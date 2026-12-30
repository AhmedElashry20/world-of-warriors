// Playing together (Rules/WowOnlineRules.h): what players type, kinds of control, squads and rooms on a
// local network with lost and lying words, seats kept after a drop, lines, rewind, rates.
#include "harness.h"

#include "../Source/WorldOfWarriors/Rules/WowMatch.h"
#include "../Source/WorldOfWarriors/Rules/WowOnlineRules.h"

#include <limits>
#include <memory>

using namespace Wow::Online;

TEST(online_names_codes_addresses)
{
	Eq(CleanName("  سالم  "), "سالم", "an Arabic name, trimmed");
	Eq(CleanName("Ali_7"), "Ali_7", "a Latin name");
	Eq(CleanName("a"), "", "too short");
	Eq(CleanName("1234"), "", "no letter");
	Eq(CleanName("x\"?y"), "", "signs");
	Eq(CleanName("ABCDEFGHIJKLMNOPQ"), "", "seventeen letters");

	for (uint64_t I = 0; I < 200; ++I)
	{
		const std::string C = NewCode(Wow::Math::Mix(I));
		Check(CleanCode(C) == C && C.find_first_not_of("23456789") == std::string::npos, "a new code is digits and reads back: " + C);
	}
	Eq(CleanCode("٢٣٤ ٥٦٧"), "234567", "Arabic-Indic digits, a space");
	Eq(CleanCode("۲۳۴-۵۶۷"), "234567", "Persian digits, a dash");
	Eq(CleanCode("ab2 cd3"), "AB2CD3", "small letters");
	Eq(CleanCode("\u200f234567"), "234567", "a right-to-left mark");
	Eq(CleanCode("23456"), "", "five");
	Eq(CleanCode("2345678"), "", "seven");
	Eq(CleanCode("234O67"), "", "a letter O");
	Eq(CleanCode("سسسسسس"), "", "Arabic letters");

	std::string Host;
	int Port = 0;
	Check(ReadAddress("192.168.1.20", Host, Port) && Host == "192.168.1.20" && Port == 7777, "a bare address");
	Check(ReadAddress(" ١٩٢.١٦٨.١.٢٠:٧٧٧٨ ", Host, Port) && Host == "192.168.1.20" && Port == 7778, "in Arabic digits, with a port");
	Check(ReadAddress("play.example.net:7801", Host, Port) && Host == "play.example.net", "a name");
	Check(!ReadAddress("192.168.1", Host, Port), "three numbers");
	Check(!ReadAddress("192.168.1.300", Host, Port), "300");
	Check(!ReadAddress("a?listen", Host, Port), "options");
	Check(!ReadAddress("unreal://x", Host, Port), "a scheme");
	Check(!ReadAddress("1.2.3.4:99999", Host, Port), "a port too high");
	Check(!ReadAddress("", Host, Port), "nothing");
}

TEST(online_hands_and_pools)
{
	HandWatch W;
	W.Said(Hand::Pad);
	for (int I = 0; I < 600; ++I)
	{
		W.Turned(6.0, 1.0 / 60.0, I / 60.0);  // 360 degrees a second: a stick pushed over
	}
	Check(W.Now() == Hand::Pad, "a thumb stays a thumb");
	for (int I = 0; I < HandWatch::TurnsToTell - 1; ++I)
	{
		W.Turned(30.0, 1.0 / 60.0, 20.0 + I);
	}
	Check(W.Now() == Hand::Pad, "a few flicks do not tell");
	W.Turned(-30.0, 1.0 / 60.0, 40.0);
	Check(W.Now() == Hand::Mouse, "many do");
	W.Said(Hand::Touch);
	Check(W.Now() == Hand::Mouse, "and no word changes it");

	Pool P;
	Check(P.Takes(Hand::Touch) && P.Takes(Hand::Mouse) && P.Key().empty(), "an empty match takes anybody");
	P.Came(Hand::Touch);
	P.Came(Hand::Mouse);
	Check(P.Takes(Hand::Touch) && !P.Takes(Hand::Mouse) && P.Key() == "touch", "then those like the first");
	P.bMixed = true;
	Check(P.Takes(Hand::Mouse) && P.Key() == "any", "mixed takes all");
	Hand H = Hand::Mouse;
	Check(HandNamed("pad", H) && H == Hand::Pad && !HandNamed("wheel", H), "by name");
}

TEST(online_lines)
{
	Check(Bars({30.0, 4.0, 0.0}) == 4, "good");
	Check(Bars({120.0, 4.0, 0.0}) == 3, "fair by ping");
	Check(Bars({30.0, 40.0, 0.0}) == 2, "weak by jitter");
	Check(Bars({30.0, 4.0, 0.2}) == 1, "bad by loss");
	PingMeter M;
	for (int I = 0; I < 400; ++I)
	{
		M.Add(I % 2 ? 110.0 : 90.0);
	}
	Near(M.Ping(), 100.0, "the ping settles in the middle", 2.0);
	Near(M.Jitter(), 20.0, "each trip 20 ms off the last", 1.0);
	M.Add(-1.0);
	M.Add(std::numeric_limits<double>::quiet_NaN());
	Near(M.Ping(), 100.0, "nonsense is dropped", 2.0);
	Check(BestRegion({-1.0, 80.0, 40.0}) == 2, "the nearest region");
	Check(BestRegion({42.0, 40.0}) == 0, "two milliseconds are no difference");
	Check(BestRegion({-1.0, -1.0}) == -1, "none answered");
}

TEST(online_rewind)
{
	const double Now = 100.0;
	Near(RewindTo(99.85, Now, 0.06, 0.1), 99.85, "what the line explains is given");
	Near(RewindTo(99.0, Now, 0.06, 0.1), Now - 0.06 - 0.1 - RewindSlack, "a good line cannot ask for the far past");
	Near(RewindTo(99.0, Now, 2.0, 0.1), Now - MaxRewind, "nobody for longer than the most");
	Near(RewindTo(101.0, Now, 0.06, 0.1), Now, "nor for the future");
	Near(RewindTo(std::numeric_limits<double>::quiet_NaN(), Now, 0.06, 0.1), Now, "nonsense: now");
}

TEST(online_rates)
{
	Bucket B(2.0, 3.0);
	Check(B.Take(0.0) && B.Take(0.0) && B.Take(0.0) && !B.Take(0.0), "three at once");
	Check(!B.Take(0.4) && B.Take(0.6), "then two a second");
	Check(B.Take(100.0) && B.Take(100.0) && B.Take(100.0) && !B.Take(100.0), "never more than the most saved up");
}

TEST(online_seats)
{
	Seats S;
	const uint32_t A = S.Give(1, "secret-a", 7);
	const uint32_t B = S.Give(2, "secret-b", 7);
	Check(A != 0 && B != 0 && A != B, "two seats, two numbers");
	Check(!S.Waits(A, 0.0) && S.Has(A, 0.0) && !S.Has(A + 1, 0.0), "somebody sits in it");
	Check(S.Claim(A, "secret-b", 0.0) == 0 && S.Claim(A, "secret-a", 0.0) == 1, "back before the server noticed: with its secret");
	S.Left(1, 10.0);
	Check(S.Waits(A, 10.0) && S.Waiting(10.0) == 1 && S.IsAway(1), "it waits");
	Check(S.Claim(A, "secret-b", 20.0) == 0 && S.Claim(A, "", 20.0) == 0 && S.Waits(A, 20.0), "not without its secret");
	Check(S.Claim(A, "secret-a", 129.0) == 1 && !S.IsAway(1), "back within two minutes");
	S.Left(1, 200.0);
	Check(S.Claim(A, "secret-a", 320.5) == 0, "too late");
	const std::vector<int> Gone = S.Expired(320.5);
	Check(Gone.size() == 1 && Gone[0] == 1 && S.Expired(320.5).empty(), "said once");
	S.Left(2, 400.0);
	S.Free(2);
	Check(!S.Waits(B, 400.0), "a kicked player's seat is gone");
	Check(SameSecret("abc", "abc") && !SameSecret("abc", "abd") && !SameSecret("abc", "ab") && !SameSecret("", "a"), "secrets");
}

TEST(online_squad_team)
{
	Wow::MatchRules R;
	R.TeamSize = 2;
	Wow::TeamMatch M(R);
	std::map<int, std::string> Squad;
	Squad[1] = "234567";
	M.Join(1);
	M.Join(2);
	Squad[3] = "234567";
	const int T = TeamFor("234567", Squad, M.TeamOf, R.TeamSize);
	Check(T == M.TeamFor(1), "with the friend");
	Check(M.JoinTeam(3, T) == T && M.TeamFor(3) == T, "seated there");
	Check(TeamFor("234567", Squad, M.TeamOf, R.TeamSize) == -1, "that side is full of people");
	Check(TeamFor("", Squad, M.TeamOf, R.TeamSize) == -1 && TeamFor("999999", Squad, M.TeamOf, R.TeamSize) == -1, "no squad, or nobody of it here");
	Check(M.JoinTeam(3, 1 - T) == T, "who is in stays where they are");
	Check(M.JoinTeam(4, 7) >= 0, "a team there is not: the match's own choice");
}

TEST(online_rooms)
{
	Room R;
	R.Id = "a1b2c3";
	R.Name = "سالم";
	R.Mode = "tdm";
	R.City = "Riyadh";
	R.Version = "1.0.3";
	R.PoolKey = "touch";
	R.Players = 3;
	R.Size = 16;
	R.Port = 7779;
	const std::string W = RoomWord(R);
	Room G;
	Check(W.size() < WordMost && ReadRoom(W, G), "a word reads back");
	Check(G.Name == R.Name && G.City == "Riyadh" && G.Players == 3 && G.Port == 7779 && G.PoolKey == "touch" && G.Lock.empty(), "as it was");
	for (std::size_t I = 0; I < W.size(); ++I)
	{
		Room X;
		Check(!ReadRoom(W.substr(0, I), X), "cut short");
	}
	Check(!ReadRoom("{\"wow\":1,\"k\":\"room\",\"i\":\"a\",\"n\":\"Ali\",\"m\":\"tdm?x=1\",\"c\":\"Riyadh\",\"v\":\"1\",\"h\":\"\",\"l\":\"\",\"p\":1,\"s\":8,\"o\":7777}", G),
		"options smuggled in a mode");
	Check(!ReadRoom("{\"wow\":1,\"k\":\"room\",\"i\":\"a\",\"n\":\"Ali\",\"m\":\"tdm\",\"c\":\"Riyadh\",\"v\":\"1\",\"h\":\"\",\"l\":\"\",\"p\":1,\"s\":8,\"o\":0}", G), "port 0");
	Check(!ReadRoom(std::string(WordMost + 1, '{'), G), "too long");

	RoomList L;
	R.From = "192.168.1.5";
	Check(L.Hear(R, 0.0), "heard");
	R.From = "10.0.0.5";
	Check(!L.Hear(R, 1.0) && L.All().size() == 1 && L.All()[0].From == "192.168.1.5", "once, from the first address");
	R.Players = 4;
	Check(L.Hear(R, 2.0), "more people in it");
	Check(!L.Forget(5.0) && L.Forget(5.6) && L.All().empty(), "silent: gone");
	R.Lock = CodeLock("234567", R.Id);
	L.Hear(R, 6.0);
	Check(RoomWord(R).find("234567") == std::string::npos, "a private room's word does not tell its code");
	Check(L.ByCode("234567") && !L.ByCode("234568") && !L.ByCode(""), "found by it");
	for (int I = 0; I < 100; ++I)
	{
		R.Id = "x" + std::to_string(I);
		L.Hear(R, 6.0);
	}
	Check(static_cast<int>(L.All().size()) == RoomsMost, "a flood of rooms ends at the most");
}

namespace
{

// Devices on one network; each word reaches everybody (its sender too), but Loss of them.
struct Net
{
	std::vector<std::unique_ptr<Party>> D;
	std::vector<bool> Off;
	double Now = 0.0;
	double Loss = 0.0;
	Wow::Math::Random Rng{5};

	Party& Add()
	{
		D.push_back(std::make_unique<Party>());
		Off.push_back(false);
		return *D.back();
	}
	void Tell(std::size_t From, const std::string& W)
	{
		for (std::size_t J = 0; J < D.size(); ++J)
		{
			if (!Off[From] && !Off[J] && Rng.Unit() >= Loss)
			{
				D[J]->Hear(W, "10.0.0." + std::to_string(From + 1), Now);
			}
		}
	}
	void Run(double Seconds)
	{
		for (const double End = Now + Seconds; Now < End; Now += 0.1)
		{
			for (std::size_t I = 0; I < D.size(); ++I)
			{
				D[I]->Step(Now);
				for (const std::string& W : D[I]->Say(Now))
				{
					Check(W.size() < WordMost, "a word fits its packet");
					Tell(I, W);
				}
			}
		}
	}
};

Mate Who(int I) { return {"id" + std::to_string(I), "Soldier" + std::to_string(I), I % 2 ? Hand::Pad : Hand::Touch, 0.0}; }

}

TEST(online_squad_lan)
{
	Net N;
	for (int I = 0; I < 5; ++I)
	{
		N.Add();
	}
	N.D[0]->Make("234567", Who(0), "1", 0.0);
	N.Run(1.0);
	N.D[1]->Join("234567", Who(1), "1", N.Now);
	N.D[2]->Join("234567", Who(2), "1", N.Now);
	N.Run(2.0);
	Check(N.D[0]->Mates().size() == 3 && N.D[1]->Mates().size() == 3 && N.D[2]->Mates().size() == 3, "all three see three");
	Check(N.D[0]->IsLeader() && !N.D[1]->IsLeader() && N.D[1]->Mates()[0].Name == "Soldier0", "the maker leads");
	std::string At;
	Check(!N.D[1]->TakeGo(At), "nowhere to go yet");
	N.D[0]->Go(":7777");
	N.Run(1.5);
	Check(N.D[1]->TakeGo(At) && At == "10.0.0.1:7777" && !N.D[1]->TakeGo(At), "to the leader's own device, once");
	Check(!N.D[0]->TakeGo(At), "the leader is there already");
	N.D[3]->Join("234567", Who(3), "1", N.Now);
	N.Run(2.0);
	Check(N.D[3]->TakeGo(At) && At == "10.0.0.1:7777", "a late friend goes straight in");
	N.D[4]->Join("234567", Who(4), "1", N.Now);
	N.Run(2.0);
	Check(N.D[4]->Now() == Party::State::None && N.D[4]->Problem() == Party::Trouble::Full, "a fifth is told it is full");
	N.D[0]->Go("play.example.net:7801");
	N.Run(1.5);
	Check(N.D[2]->TakeGo(At) && At == "play.example.net:7801", "to a server elsewhere");
	N.D[0]->Go("");
	N.Run(1.5);
	Check(N.D[2]->TakeGo(At) && At.empty(), "and back to the menu");
	N.D[0]->Kick("id3");
	N.Run(1.5);
	Check(N.D[3]->Problem() == Party::Trouble::Kicked && N.D[0]->Mates().size() == 3, "put out");
	N.D[3]->Join("234567", Who(3), "1", N.Now);
	N.Run(Party::GiveUp + 1.0);
	Check(N.D[3]->Now() == Party::State::None && N.D[0]->Mates().size() == 3, "and not let in again");
	N.D[4]->Join("222222", Who(4), "1", N.Now);
	N.Run(Party::GiveUp + 1.0);
	Check(N.D[4]->Problem() == Party::Trouble::NotFound, "a wrong code is said to be wrong");
	N.D[4]->Join("234567", Who(4), "2", N.Now);
	N.Run(2.0);
	Check(N.D[4]->Problem() == Party::Trouble::Version, "another version is told so");
}

TEST(online_squad_leader_leaves)
{
	Net N;
	for (int I = 0; I < 3; ++I)
	{
		N.Add();
	}
	N.D[0]->Make("234567", Who(0), "1", 0.0);
	N.D[1]->Join("234567", Who(1), "1", 0.0);
	N.Run(1.5);
	N.D[2]->Join("234567", Who(2), "1", N.Now);
	N.Run(1.5);
	N.Tell(0, N.D[0]->Leave());
	N.Run(2.0);
	Check(N.D[1]->IsLeader() && N.D[1]->Mates().size() == 2 && N.D[2]->Mates().size() == 2 && !N.D[2]->IsLeader(), "said goodbye: the next leads at once");
	std::string At;
	N.D[1]->Go(":7779");
	N.Run(1.5);
	Check(N.D[2]->TakeGo(At) && At == "10.0.0.2:7779", "and moves the squad");
	N.Off[1] = true;
	N.Run(Party::Silent + 2.5);
	Check(N.D[2]->IsLeader() && N.D[2]->Mates().size() == 1, "gone without a word: the next leads");
	N.Off[1] = false;
	N.Run(12.0);
	const bool bOne = N.D[1]->IsLeader() != N.D[2]->IsLeader();
	Check(bOne && N.D[1]->Mates().size() == 2 && N.D[2]->Mates().size() == 2, "back again: one squad, one leader");
}

TEST(online_squad_bad_network)
{
	Net N;
	N.Loss = 0.3;
	for (int I = 0; I < 4; ++I)
	{
		N.Add();
	}
	N.D[0]->Make("234567", Who(0), "1", 0.0);
	for (std::size_t I = 1; I < 4; ++I)
	{
		N.D[I]->Join("234567", Who(static_cast<int>(I)), "1", 0.0);
	}
	double In = 0.0;
	while (In < 30.0 && !(N.D[0]->Mates().size() == 4 && N.D[1]->Mates().size() == 4 && N.D[2]->Mates().size() == 4 && N.D[3]->Mates().size() == 4))
	{
		N.Run(0.5);
		In += 0.5;
	}
	Check(In <= 7.0, "with three words in ten lost, all four are in within seconds (took " + std::to_string(In) + ")");
	N.D[0]->Go(":7777");
	N.Run(6.0);
	std::string At;
	for (std::size_t I = 1; I < 4; ++I)
	{
		Check(N.D[I]->TakeGo(At), "and all are told to go");
	}

	// What somebody else on the network makes up.
	Party& A = *N.D[1];
	for (const char* W : {"", "{", "{}", "[]", "{\"wow\":1}", "{\"wow\":1,\"k\":\"squad\",\"c\":\"234567\"}",
			 "{\"wow\":1,\"k\":\"squad\",\"c\":\"234567\",\"v\":\"1\",\"t\":99,\"g\":\"evil.example/x\",\"m\":[{\"i\":\"id0\",\"n\":\"Soldier0\",\"h\":\"touch\"},{\"i\":\"id1\",\"n\":\"Soldier1\",\"h\":\"pad\"}]}",
			 "{\"wow\":1,\"k\":\"squad\",\"c\":\"234567\",\"v\":\"1\",\"t\":99,\"g\":\"9.9.9.9:7777\",\"m\":[{\"i\":\"thief\",\"n\":\"Thief\",\"h\":\"touch\"},{\"i\":\"id1\",\"n\":\"Soldier1\",\"h\":\"pad\"}]}"})
	{
		Check(!A.Hear(W, "10.0.0.9", N.Now) && !A.TakeGo(At), std::string("made up: ") + W);
	}
}

TEST(online_room_for)
{
	const auto R = [](const char* Id, const char* City, const char* Pool, int Players, int Size) {
		Room X;
		X.Id = Id;
		X.Mode = "tdm";
		X.City = City;
		X.Version = "1";
		X.PoolKey = Pool;
		X.Players = Players;
		X.Size = Size;
		return X;
	};
	std::vector<Room> All{R("a", "Riyadh", "mouse", 2, 16), R("b", "Cairo", "mouse", 5, 16), R("c", "Cairo", "touch", 9, 16), R("d", "Cairo", "any", 3, 16), R("e", "Cairo", "", 0, 16)};
	Want W;
	W.Version = "1";
	const auto Id = [&All, &W]() {
		const Room* Best = RoomFor(All, W);
		return Best ? Best->Id : std::string("-");
	};
	Eq(Id(), "b", "the fullest of those alike");
	W.City = "Riyadh";
	Eq(Id(), "a", "in the city asked for");
	W.City = "Beirut";
	Eq(Id(), "-", "none there");
	W.City = "any";
	W.Seats = 12;
	Eq(Id(), "a", "with seats for the whole squad");
	W.Seats = 1;
	W.Kind = Hand::Touch;
	Eq(Id(), "c", "a thumb among thumbs");
	W.bMixed = true;
	Eq(Id(), "d", "who plays with everybody: where everybody plays");
	W.Version = "2";
	Eq(Id(), "-", "another version");
	W.Version = "1";
	W.bMixed = false;
	All[2].Lock = "x";
	Eq(Id(), "e", "a private room is not for strangers; an empty one takes any kind");
}

TEST(online_friends_near)
{
	Friend F;
	F.Id = "id7";
	F.Name = "سارة";
	F.Kind = Hand::Touch;
	F.bBusy = true;
	Friend G;
	Check(ReadNear(NearWord(F), G) && G.Name == F.Name && G.Kind == Hand::Touch && G.bBusy, "a word reads back");
	Check(!ReadNear("{\"wow\":1,\"k\":\"near\",\"i\":\"a b\",\"n\":\"Ali\",\"h\":\"pad\",\"b\":0}", G), "a bad id");
	Check(!ReadNear("{\"wow\":1,\"k\":\"near\",\"i\":\"a\",\"n\":\"Ali\",\"h\":\"pad\",\"b\":7}", G), "a bad flag");
	FriendList L;
	Check(L.Hear(F, 0.0) && !L.Hear(F, 1.0) && L.Near().size() == 1, "once");
	F.bBusy = false;
	Check(L.Hear(F, 2.0), "free now");
	Check(!L.Forget(7.9) && L.Forget(8.1) && L.Near().empty(), "silent: gone");
	for (int I = 0; I < 60; ++I)
	{
		L.Played("p" + std::to_string(I), "Soldier");
	}
	L.Played("p30", "Sami");
	Check(static_cast<int>(L.Known().size()) == FriendList::KnownMost && L.Known()[0].Name == "Sami" && L.IsKnown("p59") && !L.IsKnown("p3"), "the latest are kept");
	F.Id = "p30";
	F.Name = "Samir";
	L.Hear(F, 9.0);
	Check(L.Known()[0].Name == "Samir", "a new name is learnt");
	L.Drop("p30");
	Check(!L.IsKnown("p30"), "taken off");
	for (int I = 0; I < 100; ++I)
	{
		F.Id = "n" + std::to_string(I);
		L.Hear(F, 9.0);
	}
	Check(static_cast<int>(L.Near().size()) == FriendList::NearMost, "a flood ends at the most");

	Call C{"id7", "234567", "id1", "Ali"};
	Call D;
	Check(ReadCall(CallWord(C), D) && D.To == "id7" && D.Code == "234567" && D.Name == "Ali", "an invitation");
	C.Code = "23";
	Check(!ReadCall(CallWord(C), D), "to no squad");
}

TEST(online_comeback)
{
	Comeback B;
	Check(!B.IsOn() && !B.Try(0.0), "nothing lost");
	B.Lost(100.0);
	Check(B.Try(100.0) && !B.Try(100.1) && !B.Try(110.0), "at once, and once");
	B.Lost(104.0);
	Check(!B.Try(105.0) && B.Try(107.1) && B.Tries() == 2, "then some seconds after each that failed");
	Near(B.Left(160.0), 60.0, "a minute left");
	B.Lost(219.0);
	Check(!B.Try(222.5) && B.Left(222.5) == 0.0, "the seat is gone");
	B.Stop();
	Check(!B.IsOn(), "given up");
	Check(IsFinal("online.err_version") && IsFinal("online.host_left") && !IsFinal("online.err_full") && !IsFinal(""), "what is worth another try");
}
