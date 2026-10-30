// World of Warriors: the economy ledger (see WowEconomy.h). Standard C++ only.
#include "WowEconomy.h"

#include <cstdlib>
#include <set>

namespace Wow::Economy
{
namespace
{
	const std::set<std::string>& Kinds()
	{
		static const std::set<std::string> K = {"reward", "purchase", "sale", "trade", "loot", "drop", "death_penalty"};
		return K;
	}

	Outcome Fail(Status S) { return {S, {}}; }

	// A builder given a non-positive count or a negative price returns a transaction with no
	// entries, which the ledger refuses (a "purchase of -5" would otherwise be a sale at the
	// buyer's price).
	bool BadAmounts(int Count, Money UnitPrice)
	{
		return Count <= 0 || Count > MaxStack || UnitPrice < 0 || UnitPrice > MaxMoney / MaxStack;
	}

	bool BadItems(const std::map<std::string, int>& Items)
	{
		for (const auto& [Item, Count] : Items)
		{
			if (Item.empty() || Count <= 0 || Count > MaxStack)
			{
				return true;
			}
		}
		return false;
	}
}

const char* StatusName(Status S)
{
	switch (S)
	{
	case Status::Applied: return "applied";
	case Status::Duplicate: return "duplicate";
	case Status::BadTransaction: return "bad_transaction";
	case Status::UnknownItem: return "unknown_item";
	case Status::UnknownAccount: return "unknown_account";
	case Status::InsufficientMoney: return "insufficient_money";
	case Status::InsufficientItems: return "insufficient_items";
	case Status::StackFull: return "stack_full";
	case Status::MoneyLimit: return "money_limit";
	}
	return "unknown";
}

Ledger::Ledger(std::function<bool(const std::string&)> InItemKnown) : ItemKnown(std::move(InItemKnown)) {}

void Ledger::Open(const std::string& AccountId, Money Balance, const std::map<std::string, int>& Items)
{
	Account& A = Accounts[AccountId];
	A.Balance = Balance;
	A.Items = Items;
}

const Account* Ledger::Find(const std::string& AccountId) const
{
	const auto It = Accounts.find(AccountId);
	return It == Accounts.end() ? nullptr : &It->second;
}

Outcome Ledger::Check(const Transaction& T, std::vector<Entry>& Resolved) const
{
	if (T.Id.empty() || T.Id.size() > MaxIdLength || Kinds().count(T.Kind) == 0)
	{
		return Fail(Status::BadTransaction);
	}
	Resolved = T.Entries;
	if (T.Kind == "death_penalty")
	{
		const Account* A = Find(T.PenaltyAccount);
		if (A == nullptr)
		{
			return Fail(Status::UnknownAccount);
		}
		if (T.PenaltyPercent <= 0 || T.PenaltyPercent > 100 || !T.Entries.empty())
		{
			return Fail(Status::BadTransaction);
		}
		// Rounded down: never more than the share.
		Resolved = {{T.PenaltyAccount, -(A->Balance * T.PenaltyPercent / 100), "", 0}};
		return {Status::Applied, Resolved};
	}
	if (Resolved.empty())
	{
		return Fail(Status::BadTransaction);
	}
	// A reward only ever gives.
	if (T.Kind == "reward")
	{
		for (const Entry& E : Resolved)
		{
			if (E.MoneyDelta < 0 || E.ItemDelta < 0)
			{
				return Fail(Status::BadTransaction);
			}
		}
	}
	// What each account's money and items come to after every entry together.
	std::map<std::string, Money> MoneyAfter;
	std::map<std::pair<std::string, std::string>, long long> ItemsAfter;
	for (const Entry& E : Resolved)
	{
		const Account* A = Find(E.AccountId);
		if (A == nullptr)
		{
			return Fail(Status::UnknownAccount);
		}
		const bool bItem = !E.Item.empty();
		if ((E.MoneyDelta == 0 && E.ItemDelta == 0) || bItem != (E.ItemDelta != 0)
			|| std::llabs(E.MoneyDelta) > MaxMoney || std::abs(E.ItemDelta) > MaxStack)
		{
			return Fail(Status::BadTransaction);
		}
		if (bItem && ItemKnown && !ItemKnown(E.Item))
		{
			return Fail(Status::UnknownItem);
		}
		if (MoneyAfter.count(E.AccountId) == 0)
		{
			MoneyAfter[E.AccountId] = A->Balance;
		}
		MoneyAfter[E.AccountId] += E.MoneyDelta;
		if (bItem)
		{
			const auto Key = std::make_pair(E.AccountId, E.Item);
			if (ItemsAfter.count(Key) == 0)
			{
				ItemsAfter[Key] = A->Count(E.Item);
			}
			ItemsAfter[Key] += E.ItemDelta;
		}
	}
	for (const auto& [Id, M] : MoneyAfter)
	{
		if (M < 0)
		{
			return Fail(Status::InsufficientMoney);
		}
		if (M > MaxMoney)
		{
			return Fail(Status::MoneyLimit);
		}
	}
	for (const auto& [Key, N] : ItemsAfter)
	{
		if (N < 0)
		{
			return Fail(Status::InsufficientItems);
		}
		if (N > MaxStack)
		{
			return Fail(Status::StackFull);
		}
	}
	return {Status::Applied, Resolved};
}

Outcome Ledger::Apply(const Transaction& T)
{
	const auto Prior = Done.find(T.Id);
	if (Prior != Done.end())
	{
		Outcome Again = Prior->second;
		Again.Result = Status::Duplicate;
		return Again;
	}
	std::vector<Entry> Resolved;
	const Outcome O = Check(T, Resolved);
	if (O.Result == Status::Applied)
	{
		for (const Entry& E : Resolved)
		{
			Account& A = Accounts[E.AccountId];
			A.Balance += E.MoneyDelta;
			if (!E.Item.empty())
			{
				const int N = A.Count(E.Item) + E.ItemDelta;
				if (N == 0)
				{
					A.Items.erase(E.Item);
				}
				else
				{
					A.Items[E.Item] = N;
				}
			}
		}
		// Only what was applied is remembered: a rejected id changed nothing, so trying it again
		// later (when the money is there) can still apply it, once.
		Done[T.Id] = O;
	}
	Log.push_back({NextSequence++, T.Id, T.Kind, T.Reason, O.Result, O.Result == Status::Applied ? O.Applied : T.Entries});
	return O;
}

Money Ledger::TotalMoney() const
{
	Money Sum = 0;
	for (const auto& [Id, A] : Accounts)
	{
		Sum += A.Balance;
	}
	return Sum;
}

long long Ledger::TotalItems(const std::string& Item) const
{
	long long Sum = 0;
	for (const auto& [Id, A] : Accounts)
	{
		Sum += A.Count(Item);
	}
	return Sum;
}

// ---- Builders ----------------------------------------------------------------------------

Transaction Reward(const std::string& Id, const std::string& To, Money Amount, const std::string& Reason, const std::map<std::string, int>& Items)
{
	Transaction T{Id, "reward", Reason, {}, 0, ""};
	if (Amount < 0 || BadItems(Items))
	{
		return T;
	}
	if (Amount != 0)
	{
		T.Entries.push_back({To, Amount, "", 0});
	}
	for (const auto& [Item, Count] : Items)
	{
		T.Entries.push_back({To, 0, Item, Count});
	}
	return T;
}

Transaction Purchase(const std::string& Id, const std::string& Buyer, const std::string& Shop, const std::string& Item, int Count, Money UnitPrice)
{
	if (BadAmounts(Count, UnitPrice))
	{
		return {Id, "purchase", Shop, {}, 0, ""};
	}
	const Money Total = UnitPrice * Count;
	return {Id, "purchase", Shop, {{Buyer, -Total, "", 0}, {Shop, Total, "", 0}, {Shop, 0, Item, -Count}, {Buyer, 0, Item, Count}}, 0, ""};
}

Transaction Sale(const std::string& Id, const std::string& Seller, const std::string& Shop, const std::string& Item, int Count, Money UnitPrice)
{
	if (BadAmounts(Count, UnitPrice))
	{
		return {Id, "sale", Shop, {}, 0, ""};
	}
	const Money Total = UnitPrice * Count;
	return {Id, "sale", Shop, {{Shop, -Total, "", 0}, {Seller, Total, "", 0}, {Seller, 0, Item, -Count}, {Shop, 0, Item, Count}}, 0, ""};
}

Transaction Loot(const std::string& Id, const std::string& Container, const std::string& To, const std::string& Item, int Count)
{
	if (BadAmounts(Count, 0))
	{
		return {Id, "loot", Container, {}, 0, ""};
	}
	return {Id, "loot", Container, {{Container, 0, Item, -Count}, {To, 0, Item, Count}}, 0, ""};
}

Transaction Drop(const std::string& Id, const std::string& From, const std::string& Container, const std::string& Item, int Count)
{
	if (BadAmounts(Count, 0))
	{
		return {Id, "drop", Container, {}, 0, ""};
	}
	return {Id, "drop", Container, {{From, 0, Item, -Count}, {Container, 0, Item, Count}}, 0, ""};
}

Transaction Trade(const std::string& Id, const std::string& A, const std::string& B, Money AToB,
	const std::map<std::string, int>& AItems, const std::map<std::string, int>& BItems)
{
	Transaction T{Id, "trade", A + "<->" + B, {}, 0, ""};
	if (A == B || BadItems(AItems) || BadItems(BItems))
	{
		return T;
	}
	if (AToB != 0)
	{
		T.Entries.push_back({A, -AToB, "", 0});
		T.Entries.push_back({B, AToB, "", 0});
	}
	for (const auto& [Item, Count] : AItems)
	{
		T.Entries.push_back({A, 0, Item, -Count});
		T.Entries.push_back({B, 0, Item, Count});
	}
	for (const auto& [Item, Count] : BItems)
	{
		T.Entries.push_back({B, 0, Item, -Count});
		T.Entries.push_back({A, 0, Item, Count});
	}
	return T;
}

Transaction DeathPenalty(const std::string& Id, const std::string& Who, int Percent, const std::string& Reason)
{
	return {Id, "death_penalty", Reason, {}, Percent, Who};
}

std::string EventId(const std::string& Kind, const std::string& A, const std::string& B)
{
	return Kind + ":" + A + ":" + B;
}

} // namespace Wow::Economy
