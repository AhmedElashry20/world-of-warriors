// World of Warriors: what the game server still has to tell the backend (rewards, purchases, loot
// kept: economy transactions), sent until the backend has it, standard C++.
// - Each entry is a ledger transaction with its unique id, so sending it twice is harmless (the
//   backend answers "duplicate"): a lost reply is simply sent again.
// - Retries back off (1, 2, 4 ... 60 s); a refusal by the backend (malformed, or refused by the
//   state of the accounts) is not retried: it is handed to the caller to log.
// - What is still pending is saved when the server stops and loaded when it starts, so a restart
//   loses nothing.
#pragma once

#include <cstdint>
#include <deque>
#include <set>
#include <string>
#include <vector>

namespace Wow::Backend
{

struct Pending
{
	std::string Id;
	std::string Body;   // the JSON the backend takes
	std::string Route;  // where it goes (empty: the economy's transactions)
	std::string Lane;   // entries of one lane go one at a time, in order (empty: no order)
	int Attempts = 0;
	double NextTry = 0.0;
	bool bInFlight = false;
};

class Outbox
{
public:
	static constexpr double FirstDelay = 1.0;
	static constexpr double MaxDelay = 60.0;
	static constexpr size_t RememberDone = 4096;
	// Tries before an entry is given up (moved to the dead letters, for a person to look at).
	static constexpr int MaxAttempts = 20;

	// Queues a transaction; false when the same id is already queued or was done. `Route`: the
	// backend path it goes to (empty: the economy's transactions). `Lane` (a character's account):
	// its entries go one at a time, oldest first, nothing overtaking one that waits for a retry (a
	// date eaten never reaches the backend before the date picked); other lanes are not held up.
	bool Add(const std::string& Id, const std::string& Body, double Now, const std::string& Route = "", const std::string& Lane = "");
	// The entries due now, at most `Max` (marked in flight until Succeeded / Failed).
	std::vector<Pending> Due(double Now, size_t Max);
	// The backend has it (applied or duplicate).
	void Succeeded(const std::string& Id);
	// No answer, or a server error: try again later.
	void Failed(const std::string& Id, double Now);
	// Refused for good (malformed, insufficient money ...): dropped, remembered as done.
	void Refused(const std::string& Id);

	size_t Size() const { return Queue.size(); }
	bool Has(const std::string& Id) const;
	// Whether anything of `Lane` is still to be delivered.
	bool HasLane(const std::string& Lane) const;
	// Whether an entry of `Lane` whose id starts with `Prefix` is still to be delivered.
	bool HasInLane(const std::string& Lane, const std::string& Prefix) const;
	// Drops the entries of `Lane` whose id starts with `Prefix` and are not in flight (a resync
	// replaces them); how many.
	int DropLane(const std::string& Lane, const std::string& Prefix);
	// Moves the entries whose id starts with `IdPrefix` from lanes starting `FromPrefix` to the same
	// lane under `ToPrefix` (an older run's lanes, renamed), keeping their order; how many.
	int MoveLanes(const std::string& IdPrefix, const std::string& FromPrefix, const std::string& ToPrefix);
	// The entries given up since last asked.
	std::vector<Pending> TakeDead();

	// One line per entry: id, attempts, body, route, lane (tabs and newlines escaped; lines without
	// a route or a lane, as earlier versions wrote them, still load). In flight counts as pending.
	std::string Save() const;
	// Adds what Save wrote (entries already queued or done are skipped); false on a damaged line.
	bool Load(const std::string& Text, double Now);

private:
	void Remember(const std::string& Id);
	std::deque<Pending> Queue;
	std::vector<Pending> Dead;
	std::set<std::string> Done;
	std::deque<std::string> DoneOrder;
};

} // namespace Wow::Backend
