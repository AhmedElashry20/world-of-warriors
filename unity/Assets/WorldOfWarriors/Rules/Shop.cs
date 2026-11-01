// World of Warriors: Life mode's shops, the Unreal rules' Wow::Shop (WowShop.h/.cpp), plain C#. A
// stall sells one thing (an offer: so many of an item for a price); the backend's ledger is the bank,
// so a purchase is a transaction the game server sends (its own id, retried until the backend has
// it) and the goods are handed over only once the backend has applied it (or answers that it already
// had: a lost reply).
// - The offers are data (data/life/shops.json).
// - One purchase or sale at a time per character (a second waits for the first).
// - A sale is the other way: the goods leave the body as it is sent (and come back if refused), the
//   money comes from the shop's purse.
using System.Collections.Generic;

namespace Wow
{
    public static class Shop
    {
        public class Offer
        {
            public string Id = "";
            public string Shop = "";  // the shop's account name ("shop:<Shop>")
            public string Item = "";  // an item of the catalog (Items.Find)
            public int Count = 1;
            public long Price;
            public bool Buys;  // the stall buys this from the player (a sale) instead of selling it

            public Offer()
            {
            }

            public Offer(string id, string shop, string item, int count, long price, bool buys = false)
            {
                Id = id ?? "";
                Shop = shop ?? "";
                Item = item ?? "";
                Count = count;
                Price = price;
                Buys = buys;
            }

            public Offer Clone() => (Offer)MemberwiseClone();
        }

        // Sellable: an id, a shop, a known item, 1..99 of it, a price > 0.
        public static bool Valid(Offer o) =>
            o != null && !string.IsNullOrEmpty(o.Id) && !string.IsNullOrEmpty(o.Shop) && Items.Find(o.Item) != null && o.Count >= 1 && o.Count <= 99 && o.Price > 0;

        // What a purchase does to `c` once the backend has applied it.
        public static void Hand(Character c, Offer o)
        {
            if (Valid(o))
            {
                Needs.AddItem(c, o.Item, o.Count);
            }
        }

        // A purchase: whether `c` may take what the stall sells (no more than the item's MaxCarry: a
        // second pair of goggles is refused rather than paid for and wasted).
        public static bool CanBuy(Character c, Offer o)
        {
            if (o == null || o.Buys || !Valid(o))
            {
                return false;
            }
            c.Supplies.TryGetValue(o.Item, out int have);
            return have + o.Count <= Items.Find(o.Item).MaxCarry;
        }

        // A sale: whether `c` carries what the stall buys, and taking it off `c` (as the sale is sent:
        // it cannot be eaten meanwhile; given back if the backend refuses the sale).
        public static bool CanSell(Character c, Offer o) =>
            o != null && o.Buys && Valid(o) && c.Supplies.TryGetValue(o.Item, out int have) && have >= o.Count;

        public static bool TakeForSale(Character c, Offer o)
        {
            if (!CanSell(c, o))
            {
                return false;
            }
            int have = c.Supplies[o.Item] - o.Count;
            if (have <= 0)
            {
                c.Supplies.Remove(o.Item);
            }
            else
            {
                c.Supplies[o.Item] = have;
            }
            return true;
        }

        public static void GiveBack(Character c, string item, int count)
        {
            if (count > 0 && Items.Find(item) != null)
            {
                Needs.AddItem(c, item, count);
            }
        }

        // The purchases a game server is waiting on, by transaction id, one per buyer.
        public class Pending
        {
            public struct Order
            {
                public string Buyer;  // the character's key
                public string Item;
                public int Count;
            }

            readonly SortedDictionary<string, Order> _orders = new SortedDictionary<string, Order>(System.StringComparer.Ordinal);

            // A purchase sent for `buyer`; false when it already waits on one (or the id is taken).
            public bool Add(string id, string buyer, Offer o)
            {
                if (string.IsNullOrEmpty(id) || string.IsNullOrEmpty(buyer) || !Valid(o) || Waiting(buyer) || _orders.ContainsKey(id))
                {
                    return false;
                }
                _orders[id] = new Order { Buyer = buyer, Item = o.Item, Count = o.Count };
                return true;
            }

            public bool Waiting(string buyer)
            {
                foreach (var kv in _orders)
                {
                    if (kv.Value.Buyer == buyer)
                    {
                        return true;
                    }
                }
                return false;
            }

            // The backend answered: applied (or a duplicate: applied before) hands the order over,
            // once; refused or given up drops it. True with `order` filled when there is something to
            // hand over.
            public bool Settle(string id, bool applied, out Order order)
            {
                order = default;
                if (id == null || !_orders.TryGetValue(id, out Order found))
                {
                    return false;
                }
                order = found;
                _orders.Remove(id);
                return applied;
            }

            public int Size() => _orders.Count;
        }
    }
}
