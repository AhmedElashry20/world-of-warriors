// The economy ledger (PROJECT_NOTES.md rule 4) in Unity: unique transaction ids, all-or-nothing, no
// negatives, nothing lost or doubled, plus a randomized run of thousands of transactions with
// retries. The same checks as the Unreal rules' unreal/RulesTests/economy_tests.cpp, the same numbers
// and check messages. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;
namespace Wow.Tests
{
    // (Inside the namespace: Economy's Loot and Drop then win over the Wow.Loot and Wow.Drop classes.)
    using static Wow.Economy;

    public class EconomyTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        static Dictionary<string, int> Items(string item, int count) => new Dictionary<string, int> { { item, count } };

        static Dictionary<string, int> NoItems() => new Dictionary<string, int>();

        static Ledger Make()
        {
            var l = new Ledger(item => item.StartsWith("item.", StringComparison.Ordinal));
            l.Open("char:a", 1000);
            l.Open("char:b", 50, Items("item.canned", 3));
            l.Open("shop:souq", 100000, new Dictionary<string, int> { { "item.bread", 200 }, { "item.medkit", 10 } });
            l.Open("container:7", 0, new Dictionary<string, int> { { "item.rifle_ammo", 60 }, { "item.vest", 1 } });
            return l;
        }

        [Test]
        public void EconomyRewardOnce()
        {
            Ledger l = Make();
            Transaction t = Reward(EventId("mission", "char:a", "market_run"), "char:a", 250, "mission:market_run", Items("item.bread", 2));
            Check(l.Apply(t).Result == Status.Applied, "a mission reward is paid");
            Check(l.Find("char:a").Balance == 1250 && l.Find("char:a").Count("item.bread") == 2, "money and items arrive");
            Outcome again = l.Apply(t);
            Check(again.Result == Status.Duplicate, "the same reward again is a duplicate");
            Check(l.Find("char:a").Balance == 1250, "and pays nothing more");
            Check(again.Applied.Count == t.Entries.Count, "the first outcome is handed back");
            Check(l.Apply(Reward("r-neg", "char:a", -100, "x")).Result == Status.BadTransaction, "a reward cannot take money");
            Transaction sneaky = Reward("r-sneak", "char:a", 10, "x");
            sneaky.Entries.Add(new Entry("char:b", -10, "", 0));
            Check(l.Apply(sneaky).Result == Status.BadTransaction, "nor take it from someone else");
        }

        [Test]
        public void EconomyPurchaseAndSale()
        {
            Ledger l = Make();
            Check(l.Apply(Purchase("p1", "char:a", "shop:souq", "item.bread", 4, 15)).Result == Status.Applied, "buy 4 bread at 15");
            Check(l.Find("char:a").Balance == 940 && l.Find("char:a").Count("item.bread") == 4, "paid 60, got 4");
            Check(l.Find("shop:souq").Count("item.bread") == 196, "the shop's stock fell");
            Check(l.Apply(Purchase("p2", "char:b", "shop:souq", "item.medkit", 1, 80)).Result == Status.InsufficientMoney, "50 cannot buy an 80 kit");
            Check(l.Find("char:b").Balance == 50 && l.Find("char:b").Count("item.medkit") == 0 && l.Find("shop:souq").Count("item.medkit") == 10,
                "a refused purchase changes nothing on either side");
            Check(l.Apply(Purchase("p3", "char:a", "shop:souq", "item.medkit", 11, 1)).Result == Status.InsufficientItems, "the shop cannot sell what it has not got");
            Check(l.Apply(Purchase("p4", "char:a", "shop:souq", "item.bread", -5, 15)).Result == Status.BadTransaction, "buying a negative count is refused");
            Check(l.Apply(Purchase("p5", "char:a", "shop:souq", "item.bread", 1, -15)).Result == Status.BadTransaction, "a negative price is refused");
            Check(l.Apply(Sale("s1", "char:b", "shop:souq", "item.canned", 2, 10)).Result == Status.Applied, "sell 2 cans at 10");
            Check(l.Find("char:b").Balance == 70 && l.Find("char:b").Count("item.canned") == 1, "money in, cans out");
            Check(l.Apply(Sale("s2", "char:b", "shop:souq", "item.canned", 2, 10)).Result == Status.InsufficientItems, "cannot sell what you do not have");
        }

        [Test]
        public void EconomyRejectedThenRetried()
        {
            Ledger l = Make();
            Transaction t = Purchase("buy-kit-1", "char:b", "shop:souq", "item.medkit", 1, 80);
            Check(l.Apply(t).Result == Status.InsufficientMoney, "too poor at first");
            Check(!l.Seen("buy-kit-1"), "a refusal is not remembered as done");
            l.Apply(Reward("pay-b", "char:b", 100, "match:1"));
            Check(l.Apply(t).Result == Status.Applied, "the same request later goes through");
            Check(l.Apply(t).Result == Status.Duplicate, "once");
            Check(l.Find("char:b").Count("item.medkit") == 1, "one kit, not two");
        }

        [Test]
        public void EconomyLootIsNeverLostOrDoubled()
        {
            Ledger l = Make();
            long before = l.TotalItems("item.vest");
            Transaction grab = Loot("loot:container:7:vest:char:a", "container:7", "char:a", "item.vest", 1);
            Check(l.Apply(grab).Result == Status.Applied, "a picks up the vest");
            // b's client asks a moment later: the container is empty.
            Check(l.Apply(Loot("loot:container:7:vest:char:b", "container:7", "char:b", "item.vest", 1)).Result == Status.InsufficientItems, "b cannot take the same vest");
            // a's reply was lost; the client retries with the same id.
            Check(l.Apply(grab).Result == Status.Duplicate, "a's retry is a duplicate");
            Check(l.Find("char:a").Count("item.vest") == 1 && l.Find("container:7").Count("item.vest") == 0, "one vest, in a's bag");
            Check(l.TotalItems("item.vest") == before, "no vest made or lost");
            Check(l.Apply(Drop("drop-1", "char:a", "container:7", "item.vest", 1)).Result == Status.Applied, "dropped back into the world");
            Check(l.TotalItems("item.vest") == before && l.Find("container:7").Count("item.vest") == 1, "and it is there again");
        }

        [Test]
        public void EconomyTradeAllOrNothing()
        {
            Ledger l = Make();
            Check(l.Apply(Trade("t1", "char:a", "char:b", 100, NoItems(), Items("item.canned", 2))).Result == Status.Applied, "a pays 100 for b's two cans");
            Check(l.Find("char:a").Balance == 900 && l.Find("char:a").Count("item.canned") == 2, "a: money out, cans in");
            Check(l.Find("char:b").Balance == 150 && l.Find("char:b").Count("item.canned") == 1, "b: money in, cans out");
            Check(l.Apply(Trade("t2", "char:a", "char:b", 100, NoItems(), Items("item.canned", 5))).Result == Status.InsufficientItems, "b has only one can left");
            Check(l.Find("char:a").Balance == 900 && l.Find("char:b").Balance == 150, "the money did not move either");
            Check(l.Apply(Trade("t3", "char:a", "char:a", 0, Items("item.canned", 1), NoItems())).Result == Status.BadTransaction, "trading with yourself is refused");
            Check(l.Apply(Trade("t4", "char:a", "char:b", 10, Items("item.canned", -1), NoItems())).Result == Status.BadTransaction, "negative counts are refused");
        }

        [Test]
        public void EconomyDeathPenalty()
        {
            Ledger l = Make();
            Transaction t = DeathPenalty(EventId("death", "char:a", "841"), "char:a", 20, "death:841");
            Outcome o = l.Apply(t);
            Check(o.Result == Status.Applied && l.Find("char:a").Balance == 800, "dying costs 20% of 1000");
            Check(o.Applied.Count == 1 && o.Applied[0].MoneyDelta == -200, "the amount taken is recorded");
            Check(l.Apply(t).Result == Status.Duplicate && l.Find("char:a").Balance == 800, "replayed, it takes nothing more (not 20% of 800)");
            l.Open("char:poor", 7);
            l.Apply(DeathPenalty("d2", "char:poor", 20, "x"));
            Check(l.Find("char:poor").Balance == 6, "rounded down: never more than the share");
            Check(l.Apply(DeathPenalty("d3", "char:a", 0, "x")).Result == Status.BadTransaction, "a 0% penalty is malformed");
            Check(l.Apply(DeathPenalty("d4", "char:nobody", 20, "x")).Result == Status.UnknownAccount, "unknown account");
        }

        [Test]
        public void EconomyMalformed()
        {
            Ledger l = Make();
            Check(l.Apply(Reward("", "char:a", 10, "x")).Result == Status.BadTransaction, "an empty id is refused");
            Check(l.Apply(Reward(new string('x', 65), "char:a", 10, "x")).Result == Status.BadTransaction, "an over-long id is refused");
            Check(l.Apply(Reward("k1", "char:ghost", 10, "x")).Result == Status.UnknownAccount, "unknown account");
            Check(l.Apply(Reward("k2", "char:a", 10, "x", Items("gold_bar", 1))).Result == Status.UnknownItem, "unknown item");
            var odd = new Transaction("k3", "magic", "x", new[] { new Entry("char:a", 10, "", 0) });
            Check(l.Apply(odd).Result == Status.BadTransaction, "unknown kind");
            Check(l.Apply(Reward("k4", "char:a", MaxMoney, "x")).Result == Status.MoneyLimit, "past the money limit");
            Check(l.Apply(Reward("k5", "char:a", 0, "x", Items("item.bread", MaxStack + 1))).Result == Status.BadTransaction, "past the stack limit in one go");
            l.Apply(Reward("k6", "char:a", 0, "x", Items("item.bread", MaxStack)));
            Check(l.Apply(Reward("k7", "char:a", 0, "x", Items("item.bread", 1))).Result == Status.StackFull, "a full stack takes no more");
            Check(l.Find("char:a").Balance == 1000, "none of these changed the money");
        }

        [Test]
        public void EconomyAuditLog()
        {
            Ledger l = Make();
            l.Apply(Reward("a1", "char:a", 5, "match:2"));
            l.Apply(Purchase("a2", "char:b", "shop:souq", "item.medkit", 1, 80));
            IReadOnlyList<AuditRecord> log = l.Audit();
            Check(log.Count == 2, "both attempts logged, the refused one too");
            Check(log[0].Sequence == 1 && log[1].Sequence == 2, "in order");
            Check(log[0].Result == Status.Applied && log[1].Result == Status.InsufficientMoney, "with their outcome");
            Check(log[0].Reason == "match:2", "and why");
        }

        [Test]
        public void EconomyRandomizedConservation()
        {
            // Thousands of random trades, loots, drops, purchases and sales between a few accounts,
            // each sometimes sent twice: money and items are only ever moved (rewards and penalties
            // aside), no account goes negative, and every id applies at most once.
            var l = new Ledger(_ => true);
            var who = new List<string> { "char:1", "char:2", "char:3", "shop:1", "container:1", "container:2" };
            var what = new List<string> { "item.a", "item.b", "item.c" };
            foreach (string w in who)
            {
                l.Open(w, 500, new Dictionary<string, int> { { "item.a", 20 }, { "item.b", 20 }, { "item.c", 20 } });
            }
            var r = new WowRandom(2026);
            string Pick(List<string> v) => v[(int)(r.Next() % (ulong)v.Count)];
            int applied = 0;
            int duplicates = 0;
            var sent = new List<Transaction>();
            for (int i = 0; i < 5000; ++i)
            {
                string id = "tx" + i;
                string a = Pick(who);
                string b = Pick(who);
                if (b == a)
                {
                    b = who[(i + 1) % who.Count] == a ? who[0] : who[(i + 1) % who.Count];
                }
                int count = (int)(r.Next() % 8) + 1;
                long price = (long)(r.Next() % 60);
                string item = Pick(what);
                long pay = (long)(r.Next() % 100);
                Transaction t;
                switch (r.Next() % 5)
                {
                    case 0: t = Trade(id, a, b, pay, Items(item, count), NoItems()); break;
                    case 1: t = Loot(id, a, b, item, count); break;
                    case 2: t = Drop(id, a, b, item, count); break;
                    case 3: t = Purchase(id, a, b, item, count, price); break;
                    default: t = Sale(id, a, b, item, count, price); break;
                }
                sent.Add(t);
                if (l.Apply(t).Result == Status.Applied)
                {
                    ++applied;
                }
                // Now and then an old request comes again (a retry, a replay).
                if (r.Next() % 4 == 0)
                {
                    Transaction old = sent[(int)(r.Next() % (ulong)sent.Count)];
                    bool wasDone = l.Seen(old.Id);
                    Status s = l.Apply(old).Result;
                    if (wasDone)
                    {
                        duplicates += s == Status.Duplicate ? 1 : 0;
                        Check(s == Status.Duplicate, "a done id is always a duplicate");
                    }
                    else if (s == Status.Applied)
                    {
                        ++applied;
                    }
                }
            }
            Check(l.TotalMoney() == 500L * who.Count, "no money made or lost");
            foreach (string w in what)
            {
                Check(l.TotalItems(w) == 20L * who.Count, "no " + w + " made or lost");
            }
            bool nonNegative = true;
            foreach (string w in who)
            {
                Account acc = l.Find(w);
                nonNegative = nonNegative && acc.Balance >= 0;
                foreach (var kv in acc.Items)
                {
                    nonNegative = nonNegative && kv.Value >= 0;
                }
            }
            Check(nonNegative, "no account ever below zero");
            Check(applied > 1000 && duplicates > 100, "a real mix: " + applied + " applied, " + duplicates + " duplicates refused");
        }
    }
}
