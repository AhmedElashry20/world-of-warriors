// World of Warriors: playing together, standard C++ (no engine, no sockets), so every rule here is
// tested by itself: names and codes as players type them, which kind of control somebody plays with,
// the squad and the rooms on a local network (the words their devices say to each other), who gets
// which seat of a match and has it back after the line drops, how good a line is, how far back a
// shot is judged, and how fast a client may ask for things.
// The game's own service (backend/README.md, "Finding a match") and Epic's are other ways to the same
// squads and rooms: Online/WowOnline.h.
#pragma once

#include "WowMath.h"

#include <array>
#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace Wow::Online
{

// ---- Names and codes ---------------------------------------------------------------------

// A player's name as the game allows it (NameRules), or "" for one it does not.
std::string CleanName(const std::string& Utf8);

// A squad's or a room's code: six of the service's letters and digits (none that look alike). The
// codes made here are digits only, 2 to 9: they are read out and typed the same in Arabic and
// English, with either keyboard's digits.
constexpr int CodeLength = 6;
constexpr const char* CodeLetters = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";
std::string NewCode(uint64_t Random);
// What somebody typed: Arabic and Persian digits, small letters, spaces and dashes; "" if no code.
std::string CleanCode(const std::string& Utf8);

// An address as somebody typed it ("192.168.1.20", "192.168.1.20:7777", "play.example.net"), its
// digits in any script; false when it is none. No scheme, no options: nothing but a host and a port.
constexpr int DefaultPort = 7777;
bool ReadAddress(const std::string& Utf8, std::string& Host, int& Port);

// ---- Kinds of control --------------------------------------------------------------------

// From the least exact to the most: a squad of friends with different ones plays among those of its
// most exact (the service's rule too).
enum class Hand : uint8_t
{
	Touch,
	Pad,
	Mouse,
};
const char* HandKey(Hand H);  // "touch", "pad", "mouse"
bool HandNamed(const std::string& Key, Hand& Out);

// What a server believes somebody plays with: what their device says about its last real input,
// unless the view turns as no thumb does. Several such turns within a minute make it a mouse for the
// rest of the match, whatever is said.
class HandWatch
{
public:
	// A thumb on a stick or glass at the highest sensitivity stays under this.
	static constexpr double ThumbTurn = 900.0;  // degrees a second
	static constexpr int TurnsToTell = 12;      // input frames
	static constexpr double Window = 60.0;

	void Said(Hand H) { Word = H; }
	// One input frame's turn of the view.
	void Turned(double Degrees, double Seconds, double Now);
	Hand Now() const { return bMouseSeen ? Hand::Mouse : Word; }

private:
	Hand Word = Hand::Mouse;
	bool bMouseSeen = false;
	int Turns = 0;
	double Since = 0.0;
};

// Who may play together: a match among one kind, or a mixed one ("" pool: open to every kind until
// the first player comes).
struct Pool
{
	bool bMixed = false;
	bool bSet = false;
	Hand Kind = Hand::Mouse;

	bool Takes(Hand H) const { return bMixed || !bSet || Kind == H; }
	void Came(Hand H);
	std::string Key() const;  // "any", "touch", "pad", "mouse" or ""
};

// ---- How good a line is ------------------------------------------------------------------

struct Line
{
	double PingMs = 0.0;
	double JitterMs = 0.0;
	double Loss = 0.0;  // 0..1
};
// Bars to show: 4 good, 3 fair, 2 weak, 1 bad (what is worst about it decides).
int Bars(const Line& L);

// Jitter as RFC 3550 smooths it: the change from one round trip to the next, a sixteenth at a time.
class PingMeter
{
public:
	void Add(double Ms);
	double Ping() const { return Smooth; }
	double Jitter() const { return Spread; }
	int Count() const { return N; }

private:
	int N = 0;
	double Smooth = 0.0;
	double Spread = 0.0;
	double Last = 0.0;
};

// The region to play in: the nearest (a few milliseconds are no difference: the first of the list
// then); -1 when none answered. Pings under 0 did not answer.
int BestRegion(const std::vector<double>& PingsMs);

// ---- Shots judged in the past ------------------------------------------------------------

// Others are drawn a little in the past (their moves arrive late and are drawn evenly), so a shot is
// judged where the shooter saw them. A device says which moment it was drawing; the server takes that
// back only as far as the shooter's own line explains, and never further than MaxRewind: behind
// cover for that long is behind cover.
constexpr double MaxRewind = 0.4;      // seconds
constexpr double RewindSlack = 0.06;   // what jitter adds to a line's own delay
double RewindTo(double AskedSeconds, double NowSeconds, double PingSeconds, double DrawnBehind);

// ---- Asking too often --------------------------------------------------------------------

struct Bucket
{
	double PerSecond = 1.0;
	double Most = 1.0;
	double Have = 0.0;
	double At = -1.0;

	Bucket(double InPerSecond, double InMost) : PerSecond(InPerSecond), Most(InMost), Have(InMost) {}
	bool Take(double Now, double Cost = 1.0);
};

// ---- Seats: who is in a match, and coming back after a drop --------------------------------

// Each player gets a seat: a number anybody may see and a secret only their device is told (by the
// server, over the game's own line; never in an address or a log). Whoever leaves, by a dropped line
// or by choice, keeps the seat for KeepFor seconds; showing the number at the door lets them past a
// full house, and the secret inside proves it is them.
class Seats
{
public:
	static constexpr double KeepFor = 120.0;

	struct Seat
	{
		int Player = 0;       // the match's id for them
		std::string Secret;
		bool bAway = false;
		double AwaySince = 0.0;
	};

	// A new seat for `Player`; its number.
	uint32_t Give(int Player, const std::string& Secret, uint64_t Random);
	// Away now: the seat is kept.
	void Left(int Player, double Now);
	// Given up for good (kicked, or the match is over).
	void Free(int Player);
	// Whether seat `Number` waits for its player.
	bool Waits(uint32_t Number, double Now) const;
	// Whether there is such a seat, waiting or not: who comes back sooner than the server noticed that
	// they were gone still finds "themselves" in it.
	bool Has(uint32_t Number, double Now) const;
	// The player who comes back, with proof: their match id, else 0. The seat is theirs again.
	int Claim(uint32_t Number, const std::string& Secret, double Now);
	// The players whose time ran out since the last call (their seats are gone).
	std::vector<int> Expired(double Now);
	int Waiting(double Now) const;
	bool IsAway(int Player) const;

private:
	std::map<uint32_t, Seat> ByNumber;
};

// Two secrets the same, in a time that does not tell how much of them agrees.
bool SameSecret(const std::string& A, const std::string& B);

// The team for a squad's member: where most of its squad is, when there is a seat for them there
// (bots make room), else -1 (the match's own choice).
int TeamFor(const std::string& Squad, const std::map<int, std::string>& SquadOf, const std::map<int, int>& TeamOf, int TeamSize);

// ---- Rooms on a local network --------------------------------------------------------------

// A device that is hosting says so once a second to everybody on its network; a list of rooms is
// whoever was heard lately. A word is small JSON text; anything else heard is dropped.
constexpr int WordPort = 7778;
constexpr double WordEvery = 1.0;
constexpr double WordForget = 3.5;
constexpr std::size_t WordMost = 900;  // (a packet that is never cut up on the way)
constexpr int RoomsMost = 32;

struct Room
{
	std::string Id;       // of this hosting, random
	std::string Name;     // the host's
	std::string Mode;
	std::string City;
	std::string Version;
	std::string PoolKey;  // "", "any", "touch", "pad", "mouse"
	std::string Lock;     // a private room: its code scrambled (CodeLock), else ""
	int Players = 0;
	int Size = 0;
	int Port = DefaultPort;
	// As heard:
	std::string From;     // where the word came from: the only address believed
	double Seen = 0.0;
};
std::string RoomWord(const Room& R);
bool ReadRoom(const std::string& Word, Room& Out);
// A private room's word shows that it exists and not its code.
std::string CodeLock(const std::string& Code, const std::string& RoomId);

// The rooms heard lately, in the order they were first heard.
class RoomList
{
public:
	// True when the list changed.
	bool Hear(const Room& R, double Now);
	bool Forget(double Now);
	const std::vector<Room>& All() const { return Rooms; }
	const Room* ByCode(const std::string& Code) const;

private:
	std::vector<Room> Rooms;
};

// What somebody wants to play ("any" city: whichever is on).
struct Want
{
	std::string Mode = "tdm";
	std::string City = "any";
	std::string Version;
	Hand Kind = Hand::Mouse;
	bool bMixed = false;
	int Seats = 1;  // the whole squad's
};
// The open room to go to: the fullest that has seats for all of them; null: none, open one.
const Room* RoomFor(const std::vector<Room>& Rooms, const Want& W);

// ---- Friends on the same network, and asking them to come ------------------------------------

// A device in the menus says that it is there, so that a friend beside it can be asked with one press
// and no code; the one asked sees who asks and says yes or no.
struct Friend
{
	std::string Id;
	std::string Name;
	Hand Kind = Hand::Mouse;
	bool bBusy = false;  // in a squad already, or playing
	std::string From;
	double Seen = 0.0;
};
std::string NearWord(const Friend& F);
bool ReadNear(const std::string& Word, Friend& Out);

struct Call
{
	std::string To;    // the device asked
	std::string Code;  // the squad's
	std::string Id;    // who asks
	std::string Name;
};
std::string CallWord(const Call& C);
bool ReadCall(const std::string& Word, Call& Out);

// Who is about, in the order they were first heard; the friends played with before stay known.
class FriendList
{
public:
	static constexpr double Away = 6.0;
	static constexpr int NearMost = 24;
	static constexpr int KnownMost = 50;

	// True when the list changed.
	bool Hear(const Friend& F, double Now);
	bool Forget(double Now);
	// Played with in a squad: kept, the latest first.
	void Played(const std::string& Id, const std::string& Name);
	void Drop(const std::string& Id);
	const std::vector<Friend>& Near() const { return Around; }
	const std::vector<Friend>& Known() const { return Kept; }
	bool IsKnown(const std::string& Id) const;

private:
	std::vector<Friend> Around;
	std::vector<Friend> Kept;
};

// ---- Back to the match after the line dropped --------------------------------------------------

// Tried at once, then every few seconds, for as long as the seat is kept (Seats::KeepFor).
class Comeback
{
public:
	void Lost(double Now);
	void Stop() { *this = Comeback(); }
	bool IsOn() const { return Since >= 0.0; }
	// True: try now (once for each time).
	bool Try(double Now);
	double Left(double Now) const;
	int Tries() const { return N; }

private:
	double Since = -1.0;
	double Next = 0.0;
	int N = 0;
};
// A refusal that asking again will not change ("full" may: somebody leaves).
bool IsFinal(const std::string& Key);

// ---- A squad on a local network -----------------------------------------------------------

// Up to four friends with one code, no server between them: each device says every second what it
// knows, so a lost word costs a second and nothing else. The leader's word is the squad (who is in
// it, where it plays); a member's is "I am here". When the leader leaves or falls silent the next in
// the list leads.
constexpr int SquadMost = 4;

struct Mate
{
	std::string Id;
	std::string Name;
	Hand Kind = Hand::Mouse;
	double Seen = 0.0;
};

class Party
{
public:
	static constexpr double Silent = 6.0;     // a member gone, a leader to replace
	static constexpr double GiveUp = 8.0;     // nobody answers to this code

	enum class State : uint8_t
	{
		None,
		Asking,  // a code was typed; no answer yet
		In,
	};
	enum class Trouble : uint8_t
	{
		None,
		NotFound,
		Full,
		Version,
		Kicked,
	};

	void Make(const std::string& Code, const Mate& Me, const std::string& Version, double Now);
	void Join(const std::string& Code, const Mate& Me, const std::string& Version, double Now);
	// The word to say on the way out ("" when there is none).
	std::string Leave();
	void Me(const std::string& Name, Hand Kind);

	// The leader: where the squad plays now ("" : nowhere, the menu; ":7777": at the leader's own
	// address; "host:7777": elsewhere). Each call is a new departure, even to the same place.
	void Go(const std::string& Where);
	void Kick(const std::string& Id);

	// Every frame; true when what there is to see has changed.
	bool Step(double Now);
	// What to say now (to everybody on the network): nothing when it is not time yet.
	std::vector<std::string> Say(double Now);
	// A word heard. True when what there is to see has changed.
	bool Hear(const std::string& Word, const std::string& From, double Now);

	State Now() const { return Where; }
	Trouble Problem() const { return Wrong; }
	const std::string& Code() const { return MyCode; }
	const std::vector<Mate>& Mates() const { return List; }
	bool IsLeader() const { return Where == State::In && !List.empty() && List.front().Id == Mine.Id; }
	// A departure this device has not been told of yet: the address to join ("" with true: back to
	// the menu). The leader's own departures are not repeated to it.
	bool TakeGo(std::string& Address);

private:
	std::string LeaderWord() const;
	Mate Mine;
	std::string MyCode;
	std::string MyVersion;
	std::vector<Mate> List;  // the leader first
	State Where = State::None;
	Trouble Wrong = Trouble::None;
	std::string Dest;
	std::string LeaderFrom;
	int Trip = 0;      // departures so far
	int Taken = 0;     // of them, those this device has made
	double Asked = 0.0;
	double LeaderSeen = 0.0;
	double Said = -1.0;
	std::vector<std::string> Kicked;  // the last few: not let in again
};

} // namespace Wow::Online
