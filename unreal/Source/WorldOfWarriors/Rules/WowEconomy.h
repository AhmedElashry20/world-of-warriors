// World of Warriors: the economy ledger (PROJECT_NOTES.md rule 4): every reward, purchase, sale, trade,
// loot pickup and death penalty is one transaction with a unique id, applied all-or-nothing.
// - The same id applied twice changes nothing the second time and returns the first outcome
//   (a client retrying after a lost reply, a server replaying after a crash).
// - No account ever goes below zero money or below zero of an item.
// - Nothing is lost on a disconnect: a loot pickup moves the item from the container's account to
//   the player's in one step, so it is either still in the world or in the bag, never neither.
// Standard C++ only. The backend keeps the same rules in PostgreSQL (backend/: a unique index on
// the transaction id, one database transaction per game transaction); this class is what the
// dedicated server runs in memory between saves.
#pragma once

#include <cstdint>
#include <functional>
#include <map>
#include <string>
#include <vector>

namespace Wow::Economy
{

// Money is counted in whole units (no fractions, no floating point).
using Money = int64_t;
constexpr Money MaxMoney = 1'000'000'000'000;  // far above any honest total; stops overflow
constexpr int MaxStack = 999;
constexpr size_t MaxIdLength = 64;

// A player character, a loot container in the world, a shop: anything that holds things.
// Ids: "char:<id>", "container:<id>", "shop:<id>".
struct Account
{
	Money Balance = 0;
	std::map<std::string, int> Items;

	int Count(const std::string& Item) const
	{
		const auto It = Items.find(Item);
		return It == Items.end() ? 0 : It->second;
	}
};

// One change to one account.
struct Entry
{
	std::string AccountId;
	Money MoneyDelta = 0;
	std::string Item;   // "" for money only
	int ItemDelta = 0;
};

struct Transaction
{
	std::string Id;       // unique; made by whoever starts it, kept for retries
	std::string Kind;     // "reward", "purchase", "sale", "trade", "loot", "drop", "death_penalty"
	std::string Reason;   // e.g. "match:841", "mission:market_run" (for the audit log)
	std::vector<Entry> Entries;
	// death_penalty only: the share of the account's money it takes, in percent, worked out when
	// it is first applied (so a retry takes nothing more).
	int PenaltyPercent = 0;
	std::string PenaltyAccount;
};

enum class Status : int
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
};

const char* StatusName(Status S);

struct Outcome
{
	Status Result = Status::BadTransaction;
	// The entries as applied (for death_penalty: the amount it took).
	std::vector<Entry> Applied;
};

struct AuditRecord
{
	uint64_t Sequence = 0;
	std::string TransactionId;
	std::string Kind;
	std::string Reason;
	Status Result = Status::Applied;
	std::vector<Entry> Entries;
};

class Ledger
{
public:
	// `ItemKnown` says whether an item id exists (the item Data Table); null accepts any.
	explicit Ledger(std::function<bool(const std::string&)> ItemKnown = nullptr);

	// Accounts exist only once opened (a character is created, a container spawned, a shop set up).
	void Open(const std::string& AccountId, Money Balance = 0, const std::map<std::string, int>& Items = {});
	bool Has(const std::string& AccountId) const { return Accounts.count(AccountId) != 0; }
	const Account* Find(const std::string& AccountId) const;

	Outcome Apply(const Transaction& T);
	bool Seen(const std::string& TransactionId) const { return Done.count(TransactionId) != 0; }
	const std::vector<AuditRecord>& Audit() const { return Log; }

	// The total of money and of each item over all accounts (conservation checks).
	Money TotalMoney() const;
	long long TotalItems(const std::string& Item) const;

private:
	Outcome Check(const Transaction& T, std::vector<Entry>& Resolved) const;
	std::function<bool(const std::string&)> ItemKnown;
	std::map<std::string, Account> Accounts;
	std::map<std::string, Outcome> Done;
	std::vector<AuditRecord> Log;
	uint64_t NextSequence = 1;
};

// Builders for the usual transactions (the caller supplies the unique id).
Transaction Reward(const std::string& Id, const std::string& To, Money Amount, const std::string& Reason,
	const std::map<std::string, int>& Items = {});
Transaction Purchase(const std::string& Id, const std::string& Buyer, const std::string& Shop, const std::string& Item, int Count, Money UnitPrice);
Transaction Sale(const std::string& Id, const std::string& Seller, const std::string& Shop, const std::string& Item, int Count, Money UnitPrice);
Transaction Loot(const std::string& Id, const std::string& Container, const std::string& To, const std::string& Item, int Count);
Transaction Drop(const std::string& Id, const std::string& From, const std::string& Container, const std::string& Item, int Count);
// A swap between two players: each side's money and items move together, or nothing does.
Transaction Trade(const std::string& Id, const std::string& A, const std::string& B, Money AToB,
	const std::map<std::string, int>& AItems, const std::map<std::string, int>& BItems);
// Life mode death: -Percent% of the money (PROJECT_NOTES.md: 20%), gear kept.
Transaction DeathPenalty(const std::string& Id, const std::string& Who, int Percent, const std::string& Reason);

// A transaction id that is the same every time for the same event (a mission's reward for one
// character), so a replay can never pay twice: "<kind>:<a>:<b>".
std::string EventId(const std::string& Kind, const std::string& A, const std::string& B);

} // namespace Wow::Economy
