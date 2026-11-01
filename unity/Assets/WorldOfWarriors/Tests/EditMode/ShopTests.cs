// Life mode's shops in Unity: an offer is sold whole, handed over once the backend has applied it
// (or had it already), never twice, one purchase waiting per buyer; the outbox can tell a lane's
// purchases. The same checks as the Unreal rules' unreal/RulesTests/shop_tests.cpp, the same numbers
// and check messages. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Shop;

    public class ShopTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        [Test]
        public void ShopOffersValid()
        {
            Check(Valid(new Offer("bread", "camp", "item.bread", 2, 15)), "two breads for 15");
            Check(!Valid(new Offer("x", "camp", "item.gold_bar", 1, 15)), "only known items");
            Check(!Valid(new Offer("x", "camp", "item.bread", 0, 15)) && !Valid(new Offer("x", "camp", "item.bread", 100, 15)), "1 to 99");
            Check(!Valid(new Offer("x", "camp", "item.bread", 1, 0)), "never free");
            Check(!Valid(new Offer("x", "", "item.bread", 1, 5)) && !Valid(new Offer("", "camp", "item.bread", 1, 5)), "an id and a shop");
        }

        [Test]
        public void ShopHandedOverOnce()
        {
            var b = new Balance();
            Character c = Character.New(Character.DefaultAttributes(b), b);
            c.Supplies.Clear();
            var bread = new Offer("bread", "camp", "item.bread", 2, 15);
            var p = new Pending();
            Check(p.Add("buy:1", "char:a", bread) && p.Waiting("char:a"), "sent, waiting");
            Check(!p.Add("buy:2", "char:a", bread), "one at a time per buyer");
            Check(p.Add("buy:3", "char:b", bread), "another buyer is not held up");
            Check(!p.Add("buy:3", "char:c", bread), "an id once");
            Check(p.Settle("buy:1", true, out Pending.Order o) && o.Buyer == "char:a" && o.Item == "item.bread" && o.Count == 2, "applied: hand it over");
            Hand(c, bread);
            Check(c.Supplies["item.bread"] == 2, "two breads");
            Check(!p.Settle("buy:1", true, out o), "a second answer hands nothing");
            Check(!p.Waiting("char:a"), "free to buy again");
            Check(!p.Settle("buy:3", false, out o) && p.Size() == 0, "refused: nothing, dropped");
            Check(!p.Settle("buy:9", true, out o), "an unknown id (a run before a restart): nothing here");
        }

        [Test]
        public void OutboxHasInLane()
        {
            var ob = new Backend.Outbox();
            ob.Add("buy:1", "{}", 0.0, "", "char:a");
            ob.Add("xp:1", "{}", 0.0, "/x", "char:a");
            Check(ob.HasInLane("char:a", "buy:") && !ob.HasInLane("char:a", "sup:") && !ob.HasInLane("char:b", "buy:"), "a lane's purchases");
            ob.Succeeded("buy:1");
            Check(!ob.HasInLane("char:a", "buy:") && ob.HasLane("char:a"), "done: no longer there, the rest stays");
        }

        [Test]
        public void ShopSaleTakesAndGivesBack()
        {
            var b = new Balance();
            Character c = Character.New(Character.DefaultAttributes(b), b);
            c.Supplies.Clear();
            var meat = new Offer("camp_meat", "camp", "item.meat_raw", 2, 12);
            Check(!CanSell(c, meat), "a selling stall buys nothing");
            meat.Buys = true;
            Check(!CanSell(c, meat) && !TakeForSale(c, meat), "nothing carried: nothing sold");
            c.Supplies["item.meat_raw"] = 3;
            Check(TakeForSale(c, meat) && c.Supplies["item.meat_raw"] == 1, "two taken off as the sale is sent");
            Check(!TakeForSale(c, meat) && c.Supplies["item.meat_raw"] == 1, "one left: not enough for another");
            GiveBack(c, "item.meat_raw", 2);
            Check(c.Supplies["item.meat_raw"] == 3, "refused: given back");
            c.Supplies["item.meat_raw"] = 2;
            Check(TakeForSale(c, meat) && !c.Supplies.ContainsKey("item.meat_raw"), "the last ones: the stack goes");
            GiveBack(c, "item.gold_bar", 5);
            Check(!c.Supplies.ContainsKey("item.gold_bar"), "no unknown items given");
        }

        [Test]
        public void ShopOnePairOfGoggles()
        {
            var b = new Balance();
            Character c = Character.New(Character.DefaultAttributes(b), b);
            var goggles = new Offer();
            goggles.Id = "camp_nvg";
            goggles.Shop = "camp";
            goggles.Item = "item.nvg";
            goggles.Count = 1;
            goggles.Price = 900;
            Check(CanBuy(c, goggles), "none carried: may buy a pair");
            Hand(c, goggles);
            Check(!CanBuy(c, goggles), "one carried: a second is refused before it is paid for");
            Needs.AddItem(c, "item.nvg", 3);
            Check(c.Supplies["item.nvg"] == 1, "never more than one carried");
            Offer bread = goggles.Clone();
            bread.Item = "item.bread";
            bread.Count = 2;
            Check(CanBuy(c, bread), "food is bought as before");
            Offer sale = bread.Clone();
            sale.Buys = true;
            Check(!CanBuy(c, sale), "a stall's buying offer is not a purchase");
        }
    }
}
