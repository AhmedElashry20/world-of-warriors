// The game server's outbox to the backend: nothing sent twice at once, retries back off, refusals
// are not retried, a restart loses nothing.
#include "../Source/WorldOfWarriors/Rules/WowOutbox.h"
#include "harness.h"

using namespace Wow::Backend;

TEST(outbox_queue_and_dedupe)
{
	Outbox O;
	Check(O.Add("match:eu1:7:c1", "{\"a\":1}", 0.0), "queued");
	Check(!O.Add("match:eu1:7:c1", "{\"a\":1}", 0.0), "the same id is not queued twice");
	auto Due = O.Due(0.0, 10);
	Check(Due.size() == 1 && Due[0].Attempts == 1, "due at once, first attempt");
	Check(O.Due(0.0, 10).empty(), "in flight: not handed out again");
	O.Succeeded("match:eu1:7:c1");
	Check(O.Size() == 0, "done: gone");
	Check(!O.Add("match:eu1:7:c1", "{\"a\":1}", 5.0), "and not queued again (the match end replayed)");
}

TEST(outbox_backoff_exact)
{
	Outbox O;
	O.Add("t", "{}", 0.0);
	O.Due(0.0, 1);
	O.Failed("t", 0.0);
	Check(O.Due(0.9, 1).empty() && O.Due(1.0, 1).size() == 1, "first retry after 1 s");
	O.Failed("t", 1.0);
	Check(O.Due(2.9, 1).empty() && O.Due(3.0, 1).size() == 1, "then 2 s");
	O.Failed("t", 3.0);
	Check(O.Due(6.9, 1).empty() && O.Due(7.0, 1).size() == 1, "then 4 s");
	for (int K = 0; K < 10; ++K)
	{
		O.Failed("t", 100.0);
		O.Due(1000.0, 1);
	}
	O.Failed("t", 2000.0);
	Check(O.Due(2000.0 + Outbox::MaxDelay - 0.1, 1).empty() && O.Due(2000.0 + Outbox::MaxDelay, 1).size() == 1, "never more than a minute");
}

TEST(outbox_refused_not_retried)
{
	Outbox O;
	O.Add("bad", "{}", 0.0);
	O.Due(0.0, 1);
	O.Refused("bad");
	Check(O.Size() == 0 && !O.Add("bad", "{}", 1.0), "a refusal is dropped and not queued again");
}

TEST(outbox_save_and_load)
{
	Outbox O;
	O.Add("a\tb", "{\"reason\":\"line1\\nline2\"}", 0.0);
	O.Add("c", "{\"x\":\"tab\there\"}", 0.0);
	O.Due(0.0, 1);  // one in flight when the server stops: still pending
	const std::string Saved = O.Save();
	Outbox Back;
	Check(Back.Load(Saved, 100.0), "loads");
	Check(Back.Size() == 2 && Back.Has("a\tb") && Back.Has("c"), "both back, ids with tabs intact");
	auto Due = Back.Due(100.0, 10);
	Check(Due.size() == 2 && Due[0].Body == "{\"reason\":\"line1\\nline2\"}" && Due[1].Body == "{\"x\":\"tab\there\"}", "bodies intact");
	Check(Due[0].Attempts == 2, "the attempt count kept");
	Outbox Damaged;
	Check(!Damaged.Load("no tabs here\n" + Saved, 0.0) && Damaged.Size() == 2, "a damaged line is reported, the good ones kept");
}

TEST(outbox_routes)
{
	Outbox O;
	O.Add("m1", "{\"kind\":\"reward\"}", 0.0);
	O.Add("xp:match:a:1:c", "{\"xp\":120}", 0.0, "/characters/c/xp");
	const std::string Saved = O.Save();
	Outbox Back;
	Check(Back.Load(Saved, 0.0), "loads");
	auto Due = Back.Due(0.0, 10);
	Check(Due.size() == 2 && Due[0].Route.empty() && Due[1].Route == "/characters/c/xp", "each keeps where it goes");
	Check(Due[1].Body == "{\"xp\":120}", "and its body");
	// A file written before routes existed: three fields, the economy's.
	Outbox Old;
	Check(Old.Load("old1\t2\t{\"a\":1}\n", 0.0) && Old.Has("old1"), "an old line loads");
	Check(Old.Due(0.0, 1)[0].Route.empty(), "as an economy transaction");
	Outbox Bad;
	Check(!Bad.Load("x\t1\t{}\t/r\\q\n", 0.0), "a damaged route is reported");
}

TEST(outbox_in_order)
{
	Outbox O;
	O.bInOrder = true;
	O.Add("pick", "{}", 0.0);
	O.Add("eat", "{}", 0.0);
	auto D = O.Due(0.0, 8);
	Check(D.size() == 1 && D[0].Id == "pick", "one at a time, the oldest first");
	Check(O.Due(0.0, 8).empty(), "nothing more while it is in flight");
	O.Failed("pick", 0.0);
	Check(O.Due(0.5, 8).empty(), "the next one does not overtake a retry");
	D = O.Due(1.0, 8);
	Check(D.size() == 1 && D[0].Id == "pick", "the retry first");
	O.Succeeded("pick");
	D = O.Due(1.0, 8);
	Check(D.size() == 1 && D[0].Id == "eat", "then the next");
	O.Refused("eat");
	Check(O.Size() == 0 && O.Due(2.0, 8).empty(), "a refusal does not block");
}
