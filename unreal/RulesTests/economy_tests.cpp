// The economy ledger (PROJECT_NOTES.md rule 4): unique transaction ids, all-or-nothing, no negatives,
// nothing lost or doubled, plus a randomized run of thousands of transactions with retries.
#include "../Source/WorldOfWarriors/Rules/WowEconomy.h"
#include "../Source/WorldOfWarriors/Rules/WowMath.h"
#include "harness.h"

using namespace Wow::Economy;

namespace
{
Ledger Make()
{
	Ledger L([](const std::string& Item) { return Item.rfind("item.", 0) == 0; });
	L.Open("char:a", 1000);
	L.Open("char:b", 50, {{"item.canned", 3}});
	L.Open("shop:souq", 100000, {{"item.bread", 200}, {"item.medkit", 10}});
	L.Open("container:7", 0, {{"item.rifle_ammo", 60}, {"item.vest", 1}});
	return L;
}
}

TEST(economy_reward_once)
{
	Ledger L = Make();
	const Transaction T = Reward(EventId("mission", "char:a", "market_run"), "char:a", 250, "mission:market_run", {{"item.bread", 2}});
	Check(L.Apply(T).Result == Status::Applied, "a mission reward is paid");
	Check(L.Find("char:a")->Balance == 1250 && L.Find("char:a")->Count("item.bread") == 2, "money and items arrive");
	const Outcome Again = L.Apply(T);
	Check(Again.Result == Status::Duplicate, "the same reward again is a duplicate");
	Check(L.Find("char:a")->Balance == 1250, "and pays nothing more");
	Check(Again.Applied.size() == T.Entries.size(), "the first outcome is handed back");
	Check(L.Apply(Reward("r-neg", "char:a", -100, "x")).Result == Status::BadTransaction, "a reward cannot take money");
	Transaction Sneaky = Reward("r-sneak", "char:a", 10, "x");
	Sneaky.Entries.push_back({"char:b", -10, "", 0});
	Check(L.Apply(Sneaky).Result == Status::BadTransaction, "nor take it from someone else");
}

TEST(economy_purchase_and_sale)
{
	Ledger L = Make();
	Check(L.Apply(Purchase("p1", "char:a", "shop:souq", "item.bread", 4, 15)).Result == Status::Applied, "buy 4 bread at 15");
	Check(L.Find("char:a")->Balance == 940 && L.Find("char:a")->Count("item.bread") == 4, "paid 60, got 4");
	Check(L.Find("shop:souq")->Count("item.bread") == 196, "the shop's stock fell");
	Check(L.Apply(Purchase("p2", "char:b", "shop:souq", "item.medkit", 1, 80)).Result == Status::InsufficientMoney, "50 cannot buy an 80 kit");
	Check(L.Find("char:b")->Balance == 50 && L.Find("char:b")->Count("item.medkit") == 0 && L.Find("shop:souq")->Count("item.medkit") == 10,
		"a refused purchase changes nothing on either side");
	Check(L.Apply(Purchase("p3", "char:a", "shop:souq", "item.medkit", 11, 1)).Result == Status::InsufficientItems, "the shop cannot sell what it has not got");
	Check(L.Apply(Purchase("p4", "char:a", "shop:souq", "item.bread", -5, 15)).Result == Status::BadTransaction, "buying a negative count is refused");
	Check(L.Apply(Purchase("p5", "char:a", "shop:souq", "item.bread", 1, -15)).Result == Status::BadTransaction, "a negative price is refused");
	Check(L.Apply(Sale("s1", "char:b", "shop:souq", "item.canned", 2, 10)).Result == Status::Applied, "sell 2 cans at 10");
	Check(L.Find("char:b")->Balance == 70 && L.Find("char:b")->Count("item.canned") == 1, "money in, cans out");
	Check(L.Apply(Sale("s2", "char:b", "shop:souq", "item.canned", 2, 10)).Result == Status::InsufficientItems, "cannot sell what you do not have");
}

TEST(economy_rejected_then_retried)
{
	Ledger L = Make();
	const Transaction T = Purchase("buy-kit-1", "char:b", "shop:souq", "item.medkit", 1, 80);
	Check(L.Apply(T).Result == Status::InsufficientMoney, "too poor at first");
	Check(!L.Seen("buy-kit-1"), "a refusal is not remembered as done");
	L.Apply(Reward("pay-b", "char:b", 100, "match:1"));
	Check(L.Apply(T).Result == Status::Applied, "the same request later goes through");
	Check(L.Apply(T).Result == Status::Duplicate, "once");
	Check(L.Find("char:b")->Count("item.medkit") == 1, "one kit, not two");
}

TEST(economy_loot_is_never_lost_or_doubled)
{
	Ledger L = Make();
	const long long Before = L.TotalItems("item.vest");
	const Transaction Grab = Loot("loot:container:7:vest:char:a", "container:7", "char:a", "item.vest", 1);
	Check(L.Apply(Grab).Result == Status::Applied, "a picks up the vest");
	// b's client asks a moment later: the container is empty.
	Check(L.Apply(Loot("loot:container:7:vest:char:b", "container:7", "char:b", "item.vest", 1)).Result == Status::InsufficientItems, "b cannot take the same vest");
	// a's reply was lost; the client retries with the same id.
	Check(L.Apply(Grab).Result == Status::Duplicate, "a's retry is a duplicate");
	Check(L.Find("char:a")->Count("item.vest") == 1 && L.Find("container:7")->Count("item.vest") == 0, "one vest, in a's bag");
	Check(L.TotalItems("item.vest") == Before, "no vest made or lost");
	Check(L.Apply(Drop("drop-1", "char:a", "container:7", "item.vest", 1)).Result == Status::Applied, "dropped back into the world");
	Check(L.TotalItems("item.vest") == Before && L.Find("container:7")->Count("item.vest") == 1, "and it is there again");
}

TEST(economy_trade_all_or_nothing)
{
	Ledger L = Make();
	Check(L.Apply(Trade("t1", "char:a", "char:b", 100, {}, {{"item.canned", 2}})).Result == Status::Applied, "a pays 100 for b's two cans");
	Check(L.Find("char:a")->Balance == 900 && L.Find("char:a")->Count("item.canned") == 2, "a: money out, cans in");
	Check(L.Find("char:b")->Balance == 150 && L.Find("char:b")->Count("item.canned") == 1, "b: money in, cans out");
	Check(L.Apply(Trade("t2", "char:a", "char:b", 100, {}, {{"item.canned", 5}})).Result == Status::InsufficientItems, "b has only one can left");
	Check(L.Find("char:a")->Balance == 900 && L.Find("char:b")->Balance == 150, "the money did not move either");
	Check(L.Apply(Trade("t3", "char:a", "char:a", 0, {{"item.canned", 1}}, {})).Result == Status::BadTransaction, "trading with yourself is refused");
	Check(L.Apply(Trade("t4", "char:a", "char:b", 10, {{"item.canned", -1}}, {})).Result == Status::BadTransaction, "negative counts are refused");
}

TEST(economy_death_penalty)
{
	Ledger L = Make();
	const Transaction T = DeathPenalty(EventId("death", "char:a", "841"), "char:a", 20, "death:841");
	const Outcome O = L.Apply(T);
	Check(O.Result == Status::Applied && L.Find("char:a")->Balance == 800, "dying costs 20% of 1000");
	Check(O.Applied.size() == 1 && O.Applied[0].MoneyDelta == -200, "the amount taken is recorded");
	Check(L.Apply(T).Result == Status::Duplicate && L.Find("char:a")->Balance == 800, "replayed, it takes nothing more (not 20% of 800)");
	L.Open("char:poor", 7);
	L.Apply(DeathPenalty("d2", "char:poor", 20, "x"));
	Check(L.Find("char:poor")->Balance == 6, "rounded down: never more than the share");
	Check(L.Apply(DeathPenalty("d3", "char:a", 0, "x")).Result == Status::BadTransaction, "a 0% penalty is malformed");
	Check(L.Apply(DeathPenalty("d4", "char:nobody", 20, "x")).Result == Status::UnknownAccount, "unknown account");
}

TEST(economy_malformed)
{
	Ledger L = Make();
	Check(L.Apply(Reward("", "char:a", 10, "x")).Result == Status::BadTransaction, "an empty id is refused");
	Check(L.Apply(Reward(std::string(65, 'x'), "char:a", 10, "x")).Result == Status::BadTransaction, "an over-long id is refused");
	Check(L.Apply(Reward("k1", "char:ghost", 10, "x")).Result == Status::UnknownAccount, "unknown account");
	Check(L.Apply(Reward("k2", "char:a", 10, "x", {{"gold_bar", 1}})).Result == Status::UnknownItem, "unknown item");
	Transaction Odd{"k3", "magic", "x", {{"char:a", 10, "", 0}}, 0, ""};
	Check(L.Apply(Odd).Result == Status::BadTransaction, "unknown kind");
	Check(L.Apply(Reward("k4", "char:a", MaxMoney, "x")).Result == Status::MoneyLimit, "past the money limit");
	Check(L.Apply(Reward("k5", "char:a", 0, "x", {{"item.bread", MaxStack + 1}})).Result == Status::BadTransaction, "past the stack limit in one go");
	L.Apply(Reward("k6", "char:a", 0, "x", {{"item.bread", MaxStack}}));
	Check(L.Apply(Reward("k7", "char:a", 0, "x", {{"item.bread", 1}})).Result == Status::StackFull, "a full stack takes no more");
	Check(L.Find("char:a")->Balance == 1000, "none of these changed the money");
}

TEST(economy_audit_log)
{
	Ledger L = Make();
	L.Apply(Reward("a1", "char:a", 5, "match:2"));
	L.Apply(Purchase("a2", "char:b", "shop:souq", "item.medkit", 1, 80));
	const auto& Log = L.Audit();
	Check(Log.size() == 2, "both attempts logged, the refused one too");
	Check(Log[0].Sequence == 1 && Log[1].Sequence == 2, "in order");
	Check(Log[0].Result == Status::Applied && Log[1].Result == Status::InsufficientMoney, "with their outcome");
	Check(Log[0].Reason == "match:2", "and why");
}

TEST(economy_randomized_conservation)
{
	// Thousands of random trades, loots, drops, purchases and sales between a few accounts, each
	// sometimes sent twice: money and items are only ever moved (rewards and penalties aside), no
	// account goes negative, and every id applies at most once.
	Ledger L([](const std::string&) { return true; });
	const std::vector<std::string> Who = {"char:1", "char:2", "char:3", "shop:1", "container:1", "container:2"};
	const std::vector<std::string> What = {"item.a", "item.b", "item.c"};
	for (const std::string& W : Who)
	{
		L.Open(W, 500, {{"item.a", 20}, {"item.b", 20}, {"item.c", 20}});
	}
	Wow::Math::Random R(2026);
	auto Pick = [&R](const std::vector<std::string>& V) { return V[static_cast<size_t>(R.Next() % V.size())]; };
	int Applied = 0;
	int Duplicates = 0;
	std::vector<Transaction> Sent;
	for (int I = 0; I < 5000; ++I)
	{
		const std::string Id = "tx" + std::to_string(I);
		const std::string A = Pick(Who);
		std::string B = Pick(Who);
		if (B == A)
		{
			B = Who[(static_cast<size_t>(I) + 1) % Who.size()] == A ? Who[0] : Who[(static_cast<size_t>(I) + 1) % Who.size()];
		}
		const int Count = static_cast<int>(R.Next() % 8) + 1;
		const Money Price = static_cast<Money>(R.Next() % 60);
		// (Every random draw in its own statement: the order function arguments are worked out
		// in differs between compilers, and the run must be the same everywhere.)
		const std::string Item = Pick(What);
		const Money Pay = static_cast<Money>(R.Next() % 100);
		Transaction T;
		switch (R.Next() % 5)
		{
		case 0: T = Trade(Id, A, B, Pay, {{Item, Count}}, {}); break;
		case 1: T = Loot(Id, A, B, Item, Count); break;
		case 2: T = Drop(Id, A, B, Item, Count); break;
		case 3: T = Purchase(Id, A, B, Item, Count, Price); break;
		default: T = Sale(Id, A, B, Item, Count, Price); break;
		}
		Sent.push_back(T);
		if (L.Apply(T).Result == Status::Applied)
		{
			++Applied;
		}
		// Now and then an old request comes again (a retry, a replay).
		if (R.Next() % 4 == 0)
		{
			const Transaction& Old = Sent[static_cast<size_t>(R.Next() % Sent.size())];
			const bool bWasDone = L.Seen(Old.Id);
			const Status S = L.Apply(Old).Result;
			if (bWasDone)
			{
				Duplicates += S == Status::Duplicate ? 1 : 0;
				Check(S == Status::Duplicate, "a done id is always a duplicate");
			}
			else if (S == Status::Applied)
			{
				++Applied;
			}
		}
	}
	Check(L.TotalMoney() == 500 * static_cast<Money>(Who.size()), "no money made or lost");
	for (const std::string& W : What)
	{
		Check(L.TotalItems(W) == 20 * static_cast<long long>(Who.size()), "no " + W + " made or lost");
	}
	bool bNonNegative = true;
	for (const std::string& W : Who)
	{
		const Account* Acc = L.Find(W);
		bNonNegative = bNonNegative && Acc->Balance >= 0;
		for (const auto& [Item, N] : Acc->Items)
		{
			bNonNegative = bNonNegative && N >= 0;
		}
	}
	Check(bNonNegative, "no account ever below zero");
	Check(Applied > 1000 && Duplicates > 100, "a real mix: " + std::to_string(Applied) + " applied, " + std::to_string(Duplicates) + " duplicates refused");
}
