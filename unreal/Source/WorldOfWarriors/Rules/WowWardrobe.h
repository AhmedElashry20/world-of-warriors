// World of Warriors: the store, the season pass and the player's own level, standard C++ (no engine): the
// rules of the Godot game's core/shop.gd and core/warrior_level.gd, reading the same data
// (data/shop.json), with the wardrobe's pieces and sets beside it (data made by Tools/make_data.py).
//   Looks only, never power. Two coins that are never traded for one another: warrior stars, earned in
// play, buy the cities' collection; elite buys the rest and is bought for money (through a shop that is
// not connected yet: AddElite is called by nothing).
//   Fair by rule: every price is a number on the card, nothing is drawn by chance, no offer runs out. A
// look given that is owned already pays its price in stars; a set costs less by the pieces of it that are
// owned; what a season's experience had reached is handed over when it ends.
//   Here on the player's own device the state can be forged by who owns the device. Nothing but what he
// himself wears hangs on it; money will be counted by the backend (backend/).
#pragma once

#include <map>
#include <set>
#include <string>
#include <vector>

namespace Wow::Store
{

// What can be worn: slots, each with its choices in order, and whole sets.
struct Wardrobe
{
	struct Choice
	{
		std::string Name;
		std::vector<unsigned> Stops;   // four colours from dark to light (0xRRGGBB); none: as issued
		bool bStore = false;           // locked until owned
		std::string City;              // one of the cities' collection: whose
		int Main = -1;                 // and which of its four covers most of it
		std::string Print;             // how the four lie on a cloth: blobs, plain, woven, city
		std::string Figure, Turns;     // and over a parachute: diamond, check, chevron, arcade; the colours in turn
		int Slope = 0;
		bool bBody = false;            // a whole body of another kind: nothing to draw it with yet

		// The one colour a small card, or a sleeve near the eye, has of it.
		unsigned Shown() const;
		// A soldier's cloth: greys, or from sand to green, none of it bright; and whether it is of the sandy and green ones.
		bool IsSober(bool* bEarth = nullptr) const;
	};
	struct Set
	{
		std::string Name;
		std::map<std::string, std::string> Pieces;   // slot -> choice
		bool bFree = false;
		bool bCivilian = false;
	};
	std::vector<std::string> Slots;
	std::map<std::string, std::vector<Choice>> Choices;
	std::vector<Set> Sets;

	const Choice* Find(const std::string& Slot, const std::string& Name) const;
	// For the wire: each slot's choice as its number (a slot not in `O`, or unknown: 0), and back.
	std::vector<unsigned char> Pack(const std::map<std::string, std::string>& O) const;
	std::map<std::string, std::string> Unpack(const std::vector<unsigned char>& Numbers) const;
	const Set* SetOf(const std::string& Name) const;
};

bool ReadWardrobe(const std::string& Text, Wardrobe& Out, std::string* Why = nullptr);

// An outfit: a choice for each slot that is not as issued.
using Outfit = std::map<std::string, std::string>;

// The colour (0 .. 3) of a parachute's cell `Across` of `Cells`, `Along` of `Rows` back from its front edge.
int CellOf(const Wardrobe::Choice& C, int Across, int Cells, int Along, int Rows);
// A bot's own, the same on every machine (from its number): two of five as issued, the others in a whole
// outfit, a third of those with a shirt of their own that goes with it. Soldiers' cloth, nothing loud and nobody in
// his street clothes: the bright things are for players to be told by. None of the cities' collection either: what a
// player has earned is told at a glance from a bot's.
Outfit OfBot(const Wardrobe& W, unsigned Number);

struct Item
{
	std::string Id;
	std::string Grant;   // "slot:choice" or "set:name"
	int Stars = 0;       // one price, in one coin
	int Elite = 0;
	std::string Side;    // cities, civilian, military, weapons, chutes
};

struct Reward
{
	int Tier = 0;
	int Stars = 0;
	int Elite = 0;
	std::string Grant;
};

struct Season
{
	std::string Id, Name;
	int Tiers = 0, XpPerTier = 0, PaidPrice = 0;
	std::map<int, Reward> Free, Paid;
	const std::map<int, Reward>& Track(bool bPaid) const { return bPaid ? Paid : Free; }
};

struct Catalog
{
	Wardrobe Wear;
	std::vector<Item> Items;
	struct Pack
	{
		std::string Sku;
		int Elite = 0;
	};
	std::vector<Pack> Packs;
	Season Now;
	std::map<std::string, Season> Past;
	double StarsPerXp = 0.0, PassPerXp = 0.0;
	int LeastStars = 0, MostStars = 0;
	int LevelStars = 0, FifthStars = 0;
	std::map<int, std::string> LevelGrants;
	std::set<std::string> Locked;

	const Item* Find(const std::string& Id) const;
	bool GrantFits(const std::string& Grant) const;
	// Whether the game can draw it: what it cannot is not offered.
	bool IsDrawn(const std::string& Grant) const;
	// What a grant unlocks: itself, and a set's own pieces with it.
	std::vector<std::string> Pieces(const std::string& Grant) const;
	// What the store asks in stars for it (0: not sold for stars).
	int StarValue(const std::string& Grant) const;
};

// Broken entries are left out (`Dropped` counts them); a file that cannot be read sells nothing.
bool ReadCatalog(const std::string& Text, const Wardrobe& Wear, Catalog& Out, int* Dropped = nullptr, std::string* Why = nullptr);

// ---- The player's own level, over every mode ----
constexpr int LastLevel = 100;
int NeedOf(int Level);        // experience from it to the next (0 at the last)
struct LevelAt
{
	int Level = 1, Into = 0, Need = 0;
};
LevelAt LevelOf(long long TotalXp);
const char* TitleOf(int Level);   // recruit .. legend: the strings' level.t_<title>

// ---- What a player has ----
struct State
{
	long long Stars = 0, Elite = 0;
	std::vector<std::string> Owned;
	struct
	{
		std::string Season;
		long long Xp = 0;
		bool bPaid = false;
		std::vector<int> Taken[2];   // free, paid
	} Pass;
	std::vector<std::string> Seen;   // matches and orders already counted, newest last
	long long TotalXp = 0;
	int PaidLevel = 1;
	std::string Goal;
	Outfit Worn;

	bool Owns(const std::string& Piece) const;
};

// Each field checked, and a season that is over settled.
State Load(const std::string& Text, const Catalog& C);
std::string Save(const State& S);

enum class No { None, Unknown, Owned, NoStars, NoElite, NotYet, Taken, NeedPaid };

bool CanWear(const State& S, const Catalog& C, const std::string& Slot, const std::string& Choice);
bool CanWearSet(const State& S, const Catalog& C, const std::string& Name);
// What is not owned, back to as issued.
Outfit Wearable(const State& S, const Catalog& C, const Outfit& O);
bool OwnsAll(const State& S, const Catalog& C, const std::string& Grant);
int PriceNow(const State& S, const Catalog& C, const Item& I);
No WhyNotBuy(const State& S, const Catalog& C, const std::string& Id);
bool Buy(State& S, const Catalog& C, const std::string& Id);

int TierOf(const State& S, const Catalog& C);
bool OpenPaid(State& S, const Catalog& C);
No WhyNotTake(const State& S, const Catalog& C, bool bPaid, int Tier);
bool Take(State& S, const Catalog& C, bool bPaid, int Tier);
std::vector<std::pair<bool, int>> Ready(const State& S, const Catalog& C);

struct Pay
{
	bool bPaid = false;        // false: this match was counted before
	int Stars = 0, PassXp = 0, Tiers = 0;
};
Pay PayOf(const Catalog& C, int Xp);
// A match's experience: a tenth of his own score and the end's (core/match/tdm_match.gd).
int XpOf(int Score, bool bWon, bool bDraw);
Pay TakeMatch(State& S, const Catalog& C, const std::string& Match, int Xp);

struct LevelPay
{
	int Level = 0, Stars = 0;
	std::string Grant;
};
// Every level reached and not yet paid, lowest first.
std::vector<LevelPay> Settle(State& S, const Catalog& C);

// Elite bought with money, once for each order.
bool AddElite(State& S, const Catalog& C, const std::string& Sku, const std::string& Order);

} // namespace Wow::Store
