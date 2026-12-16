// World of Warriors: the economy ledger (PROJECT_NOTES.md rule 4), the Unreal rules' Wow::Economy
// (WowEconomy.h/.cpp): every reward, purchase, sale, trade, loot pickup and death penalty is one
// transaction with a unique id, applied all-or-nothing.
// - The same id applied twice changes nothing the second time and returns the first outcome (a
//   client retrying after a lost reply, a server replaying after a crash).
// - No account ever goes below zero money or below zero of an item.
// - Nothing is lost on a disconnect: a loot pickup moves the item from the container's account to
//   the player's in one step, so it is either still in the world or in the bag, never neither.
// The backend keeps the same rules in PostgreSQL; this class is what the dedicated server runs in
// memory between saves. Plain C#.
using System;
using System.Collections.Generic;
using System.Text;

namespace Wow
{
    public static class Economy
    {
        // Money is counted in whole units (no fractions, no floating point): a long (C++ Money, int64_t).
        public const long MaxMoney = 1000000000000L;  // far above any honest total; stops overflow
        public const int MaxStack = 999;
        public const int MaxIdLength = 64;            // bytes (UTF-8), as the C++ std::string's size

        // Item maps are ordered by the item id's bytes, as the C++ std::map.
        public static SortedDictionary<string, int> NewItems(IDictionary<string, int> items = null)
        {
            var o = new SortedDictionary<string, int>(StringComparer.Ordinal);
            if (items != null)
            {
                foreach (var kv in items)
                {
                    o[kv.Key] = kv.Value;
                }
            }
            return o;
        }

        // A player character, a loot container in the world, a shop: anything that holds things.
        // Ids: "char:<id>", "container:<id>", "shop:<id>".
        public class Account
        {
            public long Balance;
            public SortedDictionary<string, int> Items = NewItems();

            public int Count(string item) => item != null && Items.TryGetValue(item, out int n) ? n : 0;
        }

        // One change to one account.
        public struct Entry
        {
            public string AccountId;
            public long MoneyDelta;
            public string Item;  // "" for money only
            public int ItemDelta;

            public Entry(string accountId, long moneyDelta, string item, int itemDelta)
            {
                AccountId = accountId ?? "";
                MoneyDelta = moneyDelta;
                Item = item ?? "";
                ItemDelta = itemDelta;
            }
        }

        public class Transaction
        {
            public string Id = "";      // unique; made by whoever starts it, kept for retries
            public string Kind = "";    // "reward", "purchase", "sale", "trade", "loot", "drop", "death_penalty"
            public string Reason = "";  // e.g. "match:841", "mission:market_run" (for the audit log)
            public List<Entry> Entries = new List<Entry>();
            // death_penalty only: the share of the account's money it takes, in percent, worked out
            // when it is first applied (so a retry takes nothing more).
            public int PenaltyPercent;
            public string PenaltyAccount = "";

            public Transaction()
            {
            }

            public Transaction(string id, string kind, string reason, IEnumerable<Entry> entries = null, int penaltyPercent = 0, string penaltyAccount = "")
            {
                Id = id ?? "";
                Kind = kind ?? "";
                Reason = reason ?? "";
                Entries = entries != null ? new List<Entry>(entries) : new List<Entry>();
                PenaltyPercent = penaltyPercent;
                PenaltyAccount = penaltyAccount ?? "";
            }

            public Transaction Clone()
            {
                var t = (Transaction)MemberwiseClone();
                t.Entries = new List<Entry>(Entries);
                return t;
            }
        }

        public enum Status
        {
            Applied,
            Duplicate,          // already applied: nothing changed, the first outcome returned
            BadTransaction,     // malformed: empty / long id, no entries, zero entries, unknown kind
            UnknownItem,
            UnknownAccount,
            InsufficientMoney,
            InsufficientItems,
            StackFull,
            MoneyLimit,
        }

        public static string StatusName(Status s)
        {
            switch (s)
            {
                case Status.Applied: return "applied";
                case Status.Duplicate: return "duplicate";
                case Status.BadTransaction: return "bad_transaction";
                case Status.UnknownItem: return "unknown_item";
                case Status.UnknownAccount: return "unknown_account";
                case Status.InsufficientMoney: return "insufficient_money";
                case Status.InsufficientItems: return "insufficient_items";
                case Status.StackFull: return "stack_full";
                case Status.MoneyLimit: return "money_limit";
            }
            return "unknown";
        }

        public class Outcome
        {
            public Status Result = Status.BadTransaction;
            // The entries as applied (for death_penalty: the amount it took).
            public List<Entry> Applied = new List<Entry>();

            public Outcome Clone()
            {
                var o = (Outcome)MemberwiseClone();
                o.Applied = new List<Entry>(Applied);
                return o;
            }
        }

        public class AuditRecord
        {
            public ulong Sequence;
            public string TransactionId = "";
            public string Kind = "";
            public string Reason = "";
            public Status Result = Status.Applied;
            public List<Entry> Entries = new List<Entry>();
        }

        static readonly HashSet<string> Kinds = new HashSet<string> { "reward", "purchase", "sale", "trade", "loot", "drop", "death_penalty" };

        static Outcome Fail(Status s) => new Outcome { Result = s };

        // A builder given a non-positive count or a negative price returns a transaction with no
        // entries, which the ledger refuses (a "purchase of -5" would otherwise be a sale at the
        // buyer's price).
        static bool BadAmounts(int count, long unitPrice) =>
            count <= 0 || count > MaxStack || unitPrice < 0 || unitPrice > MaxMoney / MaxStack;

        static bool BadItems(IDictionary<string, int> items)
        {
            if (items == null)
            {
                return false;
            }
            foreach (var kv in items)
            {
                if (string.IsNullOrEmpty(kv.Key) || kv.Value <= 0 || kv.Value > MaxStack)
                {
                    return true;
                }
            }
            return false;
        }

        // (account, item) keys ordered as the C++ std::pair<std::string, std::string>.
        sealed class PairOrder : IComparer<(string, string)>
        {
            public int Compare((string, string) a, (string, string) b)
            {
                int c = string.CompareOrdinal(a.Item1, b.Item1);
                return c != 0 ? c : string.CompareOrdinal(a.Item2, b.Item2);
            }
        }

        public class Ledger
        {
            readonly Func<string, bool> _itemKnown;
            readonly Dictionary<string, Account> _accounts = new Dictionary<string, Account>();
            readonly Dictionary<string, Outcome> _done = new Dictionary<string, Outcome>();
            readonly List<AuditRecord> _log = new List<AuditRecord>();
            ulong _nextSequence = 1;

            // `itemKnown` says whether an item id exists (the item table); null accepts any.
            public Ledger(Func<string, bool> itemKnown = null)
            {
                _itemKnown = itemKnown;
            }

            // Accounts exist only once opened (a character is created, a container spawned, a shop set up).
            public void Open(string accountId, long balance = 0, IDictionary<string, int> items = null)
            {
                if (!_accounts.TryGetValue(accountId, out Account a))
                {
                    a = new Account();
                    _accounts[accountId] = a;
                }
                a.Balance = balance;
                a.Items = NewItems(items);
            }

            public bool Has(string accountId) => accountId != null && _accounts.ContainsKey(accountId);

            public Account Find(string accountId) => accountId != null && _accounts.TryGetValue(accountId, out Account a) ? a : null;

            public bool Seen(string transactionId) => transactionId != null && _done.ContainsKey(transactionId);

            public IReadOnlyList<AuditRecord> Audit() => _log;

            Outcome Check(Transaction t, out List<Entry> resolved)
            {
                resolved = new List<Entry>();
                if (string.IsNullOrEmpty(t.Id) || Encoding.UTF8.GetByteCount(t.Id) > MaxIdLength || !Kinds.Contains(t.Kind ?? ""))
                {
                    return Fail(Status.BadTransaction);
                }
                resolved = new List<Entry>(t.Entries);
                if (t.Kind == "death_penalty")
                {
                    Account a = Find(t.PenaltyAccount);
                    if (a == null)
                    {
                        return Fail(Status.UnknownAccount);
                    }
                    if (t.PenaltyPercent <= 0 || t.PenaltyPercent > 100 || t.Entries.Count != 0)
                    {
                        return Fail(Status.BadTransaction);
                    }
                    // Rounded down: never more than the share.
                    resolved = new List<Entry> { new Entry(t.PenaltyAccount, -(a.Balance * t.PenaltyPercent / 100), "", 0) };
                    return new Outcome { Result = Status.Applied, Applied = new List<Entry>(resolved) };
                }
                if (resolved.Count == 0)
                {
                    return Fail(Status.BadTransaction);
                }
                // A reward only ever gives.
                if (t.Kind == "reward")
                {
                    foreach (Entry e in resolved)
                    {
                        if (e.MoneyDelta < 0 || e.ItemDelta < 0)
                        {
                            return Fail(Status.BadTransaction);
                        }
                    }
                }
                // What each account's money and items come to after every entry together.
                var moneyAfter = new SortedDictionary<string, long>(StringComparer.Ordinal);
                var itemsAfter = new SortedDictionary<(string, string), long>(new PairOrder());
                foreach (Entry e in resolved)
                {
                    Account a = Find(e.AccountId);
                    if (a == null)
                    {
                        return Fail(Status.UnknownAccount);
                    }
                    bool item = !string.IsNullOrEmpty(e.Item);
                    // (|delta| > the limit, written without Math.Abs, which throws on long.MinValue.)
                    if ((e.MoneyDelta == 0 && e.ItemDelta == 0) || item != (e.ItemDelta != 0)
                        || e.MoneyDelta > MaxMoney || e.MoneyDelta < -MaxMoney || e.ItemDelta > MaxStack || e.ItemDelta < -MaxStack)
                    {
                        return Fail(Status.BadTransaction);
                    }
                    if (item && _itemKnown != null && !_itemKnown(e.Item))
                    {
                        return Fail(Status.UnknownItem);
                    }
                    if (!moneyAfter.ContainsKey(e.AccountId))
                    {
                        moneyAfter[e.AccountId] = a.Balance;
                    }
                    moneyAfter[e.AccountId] += e.MoneyDelta;
                    if (item)
                    {
                        var key = (e.AccountId, e.Item);
                        if (!itemsAfter.ContainsKey(key))
                        {
                            itemsAfter[key] = a.Count(e.Item);
                        }
                        itemsAfter[key] += e.ItemDelta;
                    }
                }
                foreach (var kv in moneyAfter)
                {
                    if (kv.Value < 0)
                    {
                        return Fail(Status.InsufficientMoney);
                    }
                    if (kv.Value > MaxMoney)
                    {
                        return Fail(Status.MoneyLimit);
                    }
                }
                foreach (var kv in itemsAfter)
                {
                    if (kv.Value < 0)
                    {
                        return Fail(Status.InsufficientItems);
                    }
                    if (kv.Value > MaxStack)
                    {
                        return Fail(Status.StackFull);
                    }
                }
                return new Outcome { Result = Status.Applied, Applied = new List<Entry>(resolved) };
            }

            public Outcome Apply(Transaction t)
            {
                if (t.Id != null && _done.TryGetValue(t.Id, out Outcome prior))
                {
                    Outcome again = prior.Clone();
                    again.Result = Status.Duplicate;
                    return again;
                }
                Outcome o = Check(t, out List<Entry> resolved);
                if (o.Result == Status.Applied)
                {
                    foreach (Entry e in resolved)
                    {
                        Account a = _accounts[e.AccountId];
                        a.Balance += e.MoneyDelta;
                        if (!string.IsNullOrEmpty(e.Item))
                        {
                            int n = a.Count(e.Item) + e.ItemDelta;
                            if (n == 0)
                            {
                                a.Items.Remove(e.Item);
                            }
                            else
                            {
                                a.Items[e.Item] = n;
                            }
                        }
                    }
                    // Only what was applied is remembered: a rejected id changed nothing, so trying it
                    // again later (when the money is there) can still apply it, once.
                    _done[t.Id] = o.Clone();
                }
                _log.Add(new AuditRecord
                {
                    Sequence = _nextSequence++, TransactionId = t.Id, Kind = t.Kind, Reason = t.Reason, Result = o.Result,
                    Entries = new List<Entry>(o.Result == Status.Applied ? o.Applied : t.Entries),
                });
                return o;
            }

            // The total of money and of each item over all accounts (conservation checks).
            public long TotalMoney()
            {
                long sum = 0;
                foreach (Account a in _accounts.Values)
                {
                    sum += a.Balance;
                }
                return sum;
            }

            public long TotalItems(string item)
            {
                long sum = 0;
                foreach (Account a in _accounts.Values)
                {
                    sum += a.Count(item);
                }
                return sum;
            }
        }

        // ---- Builders (the caller supplies the unique id) -------------------------------------

        public static Transaction Reward(string id, string to, long amount, string reason, IDictionary<string, int> items = null)
        {
            var t = new Transaction(id, "reward", reason);
            if (amount < 0 || BadItems(items))
            {
                return t;
            }
            if (amount != 0)
            {
                t.Entries.Add(new Entry(to, amount, "", 0));
            }
            foreach (var kv in NewItems(items))
            {
                t.Entries.Add(new Entry(to, 0, kv.Key, kv.Value));
            }
            return t;
        }

        public static Transaction Purchase(string id, string buyer, string shop, string item, int count, long unitPrice)
        {
            if (BadAmounts(count, unitPrice))
            {
                return new Transaction(id, "purchase", shop);
            }
            long total = unitPrice * count;
            return new Transaction(id, "purchase", shop, new[]
            {
                new Entry(buyer, -total, "", 0), new Entry(shop, total, "", 0), new Entry(shop, 0, item, -count), new Entry(buyer, 0, item, count),
            });
        }

        public static Transaction Sale(string id, string seller, string shop, string item, int count, long unitPrice)
        {
            if (BadAmounts(count, unitPrice))
            {
                return new Transaction(id, "sale", shop);
            }
            long total = unitPrice * count;
            return new Transaction(id, "sale", shop, new[]
            {
                new Entry(shop, -total, "", 0), new Entry(seller, total, "", 0), new Entry(seller, 0, item, -count), new Entry(shop, 0, item, count),
            });
        }

        public static Transaction Loot(string id, string container, string to, string item, int count)
        {
            if (BadAmounts(count, 0))
            {
                return new Transaction(id, "loot", container);
            }
            return new Transaction(id, "loot", container, new[] { new Entry(container, 0, item, -count), new Entry(to, 0, item, count) });
        }

        public static Transaction Drop(string id, string from, string container, string item, int count)
        {
            if (BadAmounts(count, 0))
            {
                return new Transaction(id, "drop", container);
            }
            return new Transaction(id, "drop", container, new[] { new Entry(from, 0, item, -count), new Entry(container, 0, item, count) });
        }

        // A swap between two players: each side's money and items move together, or nothing does.
        public static Transaction Trade(string id, string a, string b, long aToB, IDictionary<string, int> aItems, IDictionary<string, int> bItems)
        {
            var t = new Transaction(id, "trade", a + "<->" + b);
            if (a == b || BadItems(aItems) || BadItems(bItems))
            {
                return t;
            }
            if (aToB != 0)
            {
                t.Entries.Add(new Entry(a, -aToB, "", 0));
                t.Entries.Add(new Entry(b, aToB, "", 0));
            }
            foreach (var kv in NewItems(aItems))
            {
                t.Entries.Add(new Entry(a, 0, kv.Key, -kv.Value));
                t.Entries.Add(new Entry(b, 0, kv.Key, kv.Value));
            }
            foreach (var kv in NewItems(bItems))
            {
                t.Entries.Add(new Entry(b, 0, kv.Key, -kv.Value));
                t.Entries.Add(new Entry(a, 0, kv.Key, kv.Value));
            }
            return t;
        }

        // Life mode death: -percent% of the money (PROJECT_NOTES.md: 20%), gear kept.
        public static Transaction DeathPenalty(string id, string who, int percent, string reason) =>
            new Transaction(id, "death_penalty", reason, null, percent, who);

        // A transaction id that is the same every time for the same event (a mission's reward for one
        // character), so a replay can never pay twice: "<kind>:<a>:<b>".
        public static string EventId(string kind, string a, string b) => kind + ":" + a + ":" + b;
    }
}
