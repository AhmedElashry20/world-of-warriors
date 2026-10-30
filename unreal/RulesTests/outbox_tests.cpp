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

TEST(outbox_lanes_in_order)
{
	Outbox O;
	O.Add("pick", "{}", 0.0, "", "char:a");
	O.Add("eat", "{}", 0.0, "", "char:a");
	O.Add("other", "{}", 0.0, "", "char:b");
	O.Add("free", "{}", 0.0);
	auto D = O.Due(0.0, 8);
	Check(D.size() == 3 && D[0].Id == "pick" && D[1].Id == "other" && D[2].Id == "free", "one per lane, the oldest first; other lanes go too");
	Check(O.Due(0.0, 8).empty(), "nothing more of a lane while its entry is in flight");
	O.Failed("pick", 0.0);
	O.Succeeded("other");
	Check(O.Due(0.5, 8).empty(), "the next of the lane does not overtake its retry");
	D = O.Due(1.0, 8);
	Check(D.size() == 1 && D[0].Id == "pick", "the retry first");
	O.Succeeded("pick");
	D = O.Due(1.0, 8);
	Check(D.size() == 1 && D[0].Id == "eat", "then the next");
	O.Refused("eat");
	Check(!O.HasLane("char:a") && O.HasLane("") == true, "a refusal does not block; the free one is still pending");
}

TEST(outbox_dead_letters_and_drop)
{
	Outbox O;
	O.Add("poison", "{}", 0.0, "", "char:a");
	O.Add("behind", "{}", 0.0, "", "char:a");
	double T = 0.0;
	for (int I = 0; I < Outbox::MaxAttempts; ++I)
	{
		T += 100.0;
		const auto D = O.Due(T, 1);
		Check(D.size() == 1 && D[0].Id == "poison", "the failing one is retried");
		O.Failed("poison", T);
	}
	const auto Dead = O.TakeDead();
	Check(Dead.size() == 1 && Dead[0].Id == "poison" && O.TakeDead().empty(), "given up after the limit, handed out once");
	Check(!O.Add("poison", "{}", T, "", "char:a"), "and not queued again");
	const auto Next = O.Due(T + 100.0, 1);
	Check(Next.size() == 1 && Next[0].Id == "behind", "the lane goes on");
	O.Add("sup:1", "{}", T, "", "char:b");
	O.Add("sup:2", "{}", T, "", "char:b");
	O.Add("match:1", "{}", T, "", "char:b");
	O.Due(T + 200.0, 8);  // sup:1 in flight
	Check(O.DropLane("char:b", "sup:") == 1 && O.Has("sup:1") && !O.Has("sup:2") && O.Has("match:1"),
		"a resync drops the lane's later supply changes, not the one in flight, not the money");
	// Saved and loaded with lanes and routes.
	const std::string Saved = O.Save();
	Outbox Back;
	Check(Back.Load(Saved, 0.0) && Back.HasLane("char:b"), "lanes kept through a restart");
}

TEST(outbox_move_lanes)
{
	Outbox O;
	O.Add("sup:1", "{}", 0.0, "", "char:a");
	O.Add("xp:1", "{}", 0.0, "/x", "char:a");
	O.Add("sup:2", "{}", 0.0, "", "char:a");
	O.Add("sup:3", "{}", 0.0, "", "char:b");
	Check(O.MoveLanes("sup:", "char:", "items:") == 3, "every supply change moves");
	Check(O.HasLane("items:a") && O.HasLane("items:b") && O.HasLane("char:a") && !O.HasLane("char:b"), "the money and XP stay");
	const auto D = O.Due(1.0, 8);
	bool bFirst = false;
	for (const auto& P : D)
	{
		bFirst = bFirst || (P.Id == "sup:1" && P.Lane == "items:a");
		Check(P.Id != "sup:2", "order kept in the new lane: sup:2 waits for sup:1");
	}
	Check(bFirst, "the oldest of the new lane goes first");
	Check(O.MoveLanes("sup:", "char:", "items:") == 0, "nothing left to move");
}
