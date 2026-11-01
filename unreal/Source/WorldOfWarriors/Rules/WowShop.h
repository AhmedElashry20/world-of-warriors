// World of Warriors: Life mode's shops, standard C++. A stall sells one thing (an offer: so many
// of an item for a price); the backend's ledger is the bank, so a purchase is a transaction the
// game server sends (its own id, retried until the backend has it) and the goods are handed over
// only once the backend has applied it (or answers that it already had: a lost reply).
// - The offers are data (Content/Data/Shops.csv, from data/life/shops.json).
// - One purchase or sale at a time per character (a second waits for the first).
// - A sale is the other way: the goods leave the body as it is sent (and come back if refused),
//   the money comes from the shop's purse.
// - The shops are traders of the world: what is sold comes from their stores (the ledger records
//   the money going to the shop's account); see docs/DECISIONS.md.
#pragma once

#include "WowRules.h"

#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace Wow::Shop
{

struct Offer
{
	std::string Id;
	std::string Shop;  // the shop's account name ("shop:<Shop>")
	std::string Item;  // an item of the catalog (Wow::FindItem)
	int Count = 1;
	std::int64_t Price = 0;
	bool bBuys = false;  // the stall buys this from the player (a sale) instead of selling it
};

// Sellable: an id, a shop, a known item, 1..99 of it, a price > 0.
bool Valid(const Offer& O);

// What a purchase does to `C` once the backend has applied it.
void Hand(Character& C, const Offer& O);
// A sale: whether `C` carries what the stall buys, and taking it off `C` (as the sale is sent:
// it cannot be eaten meanwhile; given back if the backend refuses the sale).
bool CanSell(const Character& C, const Offer& O);
// A purchase: whether `C` may take what the stall sells (no more than the item's MaxCarry: a
// second pair of goggles is refused rather than paid for and wasted).
bool CanBuy(const Character& C, const Offer& O);
bool TakeForSale(Character& C, const Offer& O);
void GiveBack(Character& C, const std::string& Item, int Count);

// The purchases a game server is waiting on, by transaction id, one per buyer.
class Pending
{
public:
	struct Order
	{
		std::string Buyer;  // the character's key
		std::string Item;
		int Count = 0;
	};
	// A purchase sent for `Buyer`; false when it already waits on one (or the id is taken).
	bool Add(const std::string& Id, const std::string& Buyer, const Offer& O);
	bool Waiting(const std::string& Buyer) const;
	// The backend answered: applied (or a duplicate: applied before) hands the order over, once;
	// refused or given up drops it. True with `Out` filled when there is something to hand over.
	bool Settle(const std::string& Id, bool bApplied, Order& Out);
	size_t Size() const { return Orders.size(); }

private:
	std::map<std::string, Order> Orders;
};

} // namespace Wow::Shop
