// Life mode's shops: an offer is sold whole, handed over once the backend has applied it (or had
// it already), never twice, one purchase waiting per buyer; the outbox can tell a lane's purchases.
#include "../Source/WorldOfWarriors/Rules/WowOutbox.h"
#include "../Source/WorldOfWarriors/Rules/WowShop.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Shop;

TEST(shop_offers_valid)
{
	Check(Valid({"bread", "camp", "item.bread", 2, 15}), "two breads for 15");
	Check(!Valid({"x", "camp", "item.gold_bar", 1, 15}), "only known items");
	Check(!Valid({"x", "camp", "item.bread", 0, 15}) && !Valid({"x", "camp", "item.bread", 100, 15}), "1 to 99");
	Check(!Valid({"x", "camp", "item.bread", 1, 0}), "never free");
	Check(!Valid({"x", "", "item.bread", 1, 5}) && !Valid({"", "camp", "item.bread", 1, 5}), "an id and a shop");
}

TEST(shop_handed_over_once)
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	C.Supplies.clear();
	const Offer Bread{"bread", "camp", "item.bread", 2, 15};
	Pending P;
	Check(P.Add("buy:1", "char:a", Bread) && P.Waiting("char:a"), "sent, waiting");
	Check(!P.Add("buy:2", "char:a", Bread), "one at a time per buyer");
	Check(P.Add("buy:3", "char:b", Bread), "another buyer is not held up");
	Check(!P.Add("buy:3", "char:c", Bread), "an id once");
	Pending::Order O;
	Check(P.Settle("buy:1", true, O) && O.Buyer == "char:a" && O.Item == "item.bread" && O.Count == 2, "applied: hand it over");
	Hand(C, Bread);
	Check(C.Supplies["item.bread"] == 2, "two breads");
	Check(!P.Settle("buy:1", true, O), "a second answer hands nothing");
	Check(!P.Waiting("char:a"), "free to buy again");
	Check(!P.Settle("buy:3", false, O) && P.Size() == 0, "refused: nothing, dropped");
	Check(!P.Settle("buy:9", true, O), "an unknown id (a run before a restart): nothing here");
}

TEST(outbox_has_in_lane)
{
	Backend::Outbox Ob;
	Ob.Add("buy:1", "{}", 0.0, "", "char:a");
	Ob.Add("xp:1", "{}", 0.0, "/x", "char:a");
	Check(Ob.HasInLane("char:a", "buy:") && !Ob.HasInLane("char:a", "sup:") && !Ob.HasInLane("char:b", "buy:"), "a lane's purchases");
	Ob.Succeeded("buy:1");
	Check(!Ob.HasInLane("char:a", "buy:") && Ob.HasLane("char:a"), "done: no longer there, the rest stays");
}

TEST(shop_sale_takes_and_gives_back)
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	C.Supplies.clear();
	Offer Meat{"camp_meat", "camp", "item.meat_raw", 2, 12};
	Check(!CanSell(C, Meat), "a selling stall buys nothing");
	Meat.bBuys = true;
	Check(!CanSell(C, Meat) && !TakeForSale(C, Meat), "nothing carried: nothing sold");
	C.Supplies["item.meat_raw"] = 3;
	Check(TakeForSale(C, Meat) && C.Supplies["item.meat_raw"] == 1, "two taken off as the sale is sent");
	Check(!TakeForSale(C, Meat) && C.Supplies["item.meat_raw"] == 1, "one left: not enough for another");
	GiveBack(C, "item.meat_raw", 2);
	Check(C.Supplies["item.meat_raw"] == 3, "refused: given back");
	C.Supplies["item.meat_raw"] = 2;
	Check(TakeForSale(C, Meat) && C.Supplies.count("item.meat_raw") == 0, "the last ones: the stack goes");
	GiveBack(C, "item.gold_bar", 5);
	Check(C.Supplies.count("item.gold_bar") == 0, "no unknown items given");
}

TEST(shop_one_pair_of_goggles)
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	Shop::Offer Goggles;
	Goggles.Id = "camp_nvg";
	Goggles.Shop = "camp";
	Goggles.Item = "item.nvg";
	Goggles.Count = 1;
	Goggles.Price = 900;
	Check(Shop::CanBuy(C, Goggles), "none carried: may buy a pair");
	Shop::Hand(C, Goggles);
	Check(!Shop::CanBuy(C, Goggles), "one carried: a second is refused before it is paid for");
	Needs::AddItem(C, "item.nvg", 3);
	Check(C.Supplies["item.nvg"] == 1, "never more than one carried");
	Shop::Offer Bread = Goggles;
	Bread.Item = "item.bread";
	Bread.Count = 2;
	Check(Shop::CanBuy(C, Bread), "food is bought as before");
	Shop::Offer Sale = Bread;
	Sale.bBuys = true;
	Check(!Shop::CanBuy(C, Sale), "a stall's buying offer is not a purchase");
}
