// The game server's outbox to the backend in Unity: nothing sent twice at once, retries back off,
// refusals are not retried, a restart loses nothing. The same checks as the Unreal rules'
// unreal/RulesTests/outbox_tests.cpp, the same numbers and check messages. Plain NUnit: they also run
// outside Unity (unity/RulesCi, `dotnet test`).
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.Backend;

    public class OutboxTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        [Test]
        public void OutboxQueueAndDedupe()
        {
            var o = new Outbox();
            Check(o.Add("match:eu1:7:c1", "{\"a\":1}", 0.0), "queued");
            Check(!o.Add("match:eu1:7:c1", "{\"a\":1}", 0.0), "the same id is not queued twice");
            var due = o.Due(0.0, 10);
            Check(due.Count == 1 && due[0].Attempts == 1, "due at once, first attempt");
            Check(o.Due(0.0, 10).Count == 0, "in flight: not handed out again");
            o.Succeeded("match:eu1:7:c1");
            Check(o.Size() == 0, "done: gone");
            Check(!o.Add("match:eu1:7:c1", "{\"a\":1}", 5.0), "and not queued again (the match end replayed)");
        }

        [Test]
        public void OutboxBackoffExact()
        {
            var o = new Outbox();
            o.Add("t", "{}", 0.0);
            o.Due(0.0, 1);
            o.Failed("t", 0.0);
            Check(o.Due(0.9, 1).Count == 0 && o.Due(1.0, 1).Count == 1, "first retry after 1 s");
            o.Failed("t", 1.0);
            Check(o.Due(2.9, 1).Count == 0 && o.Due(3.0, 1).Count == 1, "then 2 s");
            o.Failed("t", 3.0);
            Check(o.Due(6.9, 1).Count == 0 && o.Due(7.0, 1).Count == 1, "then 4 s");
            for (int k = 0; k < 10; ++k)
            {
                o.Failed("t", 100.0);
                o.Due(1000.0, 1);
            }
            o.Failed("t", 2000.0);
            Check(o.Due(2000.0 + Outbox.MaxDelay - 0.1, 1).Count == 0 && o.Due(2000.0 + Outbox.MaxDelay, 1).Count == 1, "never more than a minute");
        }

        [Test]
        public void OutboxRefusedNotRetried()
        {
            var o = new Outbox();
            o.Add("bad", "{}", 0.0);
            o.Due(0.0, 1);
            o.Refused("bad");
            Check(o.Size() == 0 && !o.Add("bad", "{}", 1.0), "a refusal is dropped and not queued again");
        }

        [Test]
        public void OutboxSaveAndLoad()
        {
            var o = new Outbox();
            o.Add("a\tb", "{\"reason\":\"line1\\nline2\"}", 0.0);
            o.Add("c", "{\"x\":\"tab\there\"}", 0.0);
            o.Due(0.0, 1);  // one in flight when the server stops: still pending
            string saved = o.Save();
            var back = new Outbox();
            Check(back.Load(saved, 100.0), "loads");
            Check(back.Size() == 2 && back.Has("a\tb") && back.Has("c"), "both back, ids with tabs intact");
            var due = back.Due(100.0, 10);
            Check(due.Count == 2 && due[0].Body == "{\"reason\":\"line1\\nline2\"}" && due[1].Body == "{\"x\":\"tab\there\"}", "bodies intact");
            Check(due[0].Attempts == 2, "the attempt count kept");
            var damaged = new Outbox();
            Check(!damaged.Load("no tabs here\n" + saved, 0.0) && damaged.Size() == 2, "a damaged line is reported, the good ones kept");
        }

        [Test]
        public void OutboxRoutes()
        {
            var o = new Outbox();
            o.Add("m1", "{\"kind\":\"reward\"}", 0.0);
            o.Add("xp:match:a:1:c", "{\"xp\":120}", 0.0, "/characters/c/xp");
            string saved = o.Save();
            var back = new Outbox();
            Check(back.Load(saved, 0.0), "loads");
            var due = back.Due(0.0, 10);
            Check(due.Count == 2 && due[0].Route.Length == 0 && due[1].Route == "/characters/c/xp", "each keeps where it goes");
            Check(due[1].Body == "{\"xp\":120}", "and its body");
            // A file written before routes existed: three fields, the economy's.
            var old = new Outbox();
            Check(old.Load("old1\t2\t{\"a\":1}\n", 0.0) && old.Has("old1"), "an old line loads");
            Check(old.Due(0.0, 1)[0].Route.Length == 0, "as an economy transaction");
            var bad = new Outbox();
            Check(!bad.Load("x\t1\t{}\t/r\\q\n", 0.0), "a damaged route is reported");
        }

        [Test]
        public void OutboxLanesInOrder()
        {
            var o = new Outbox();
            o.Add("pick", "{}", 0.0, "", "char:a");
            o.Add("eat", "{}", 0.0, "", "char:a");
            o.Add("other", "{}", 0.0, "", "char:b");
            o.Add("free", "{}", 0.0);
            var d = o.Due(0.0, 8);
            Check(d.Count == 3 && d[0].Id == "pick" && d[1].Id == "other" && d[2].Id == "free", "one per lane, the oldest first; other lanes go too");
            Check(o.Due(0.0, 8).Count == 0, "nothing more of a lane while its entry is in flight");
            o.Failed("pick", 0.0);
            o.Succeeded("other");
            Check(o.Due(0.5, 8).Count == 0, "the next of the lane does not overtake its retry");
            d = o.Due(1.0, 8);
            Check(d.Count == 1 && d[0].Id == "pick", "the retry first");
            o.Succeeded("pick");
            d = o.Due(1.0, 8);
            Check(d.Count == 1 && d[0].Id == "eat", "then the next");
            o.Refused("eat");
            Check(!o.HasLane("char:a") && o.HasLane("") == true, "a refusal does not block; the free one is still pending");
        }

        [Test]
        public void OutboxDeadLettersAndDrop()
        {
            var o = new Outbox();
            o.Add("poison", "{}", 0.0, "", "char:a");
            o.Add("behind", "{}", 0.0, "", "char:a");
            double t = 0.0;
            for (int i = 0; i < Outbox.MaxAttempts; ++i)
            {
                t += 100.0;
                var d = o.Due(t, 1);
                Check(d.Count == 1 && d[0].Id == "poison", "the failing one is retried");
                o.Failed("poison", t);
            }
            var dead = o.TakeDead();
            Check(dead.Count == 1 && dead[0].Id == "poison" && o.TakeDead().Count == 0, "given up after the limit, handed out once");
            Check(!o.Add("poison", "{}", t, "", "char:a"), "and not queued again");
            var next = o.Due(t + 100.0, 1);
            Check(next.Count == 1 && next[0].Id == "behind", "the lane goes on");
            o.Add("sup:1", "{}", t, "", "char:b");
            o.Add("sup:2", "{}", t, "", "char:b");
            o.Add("match:1", "{}", t, "", "char:b");
            o.Due(t + 200.0, 8);  // sup:1 in flight
            Check(o.DropLane("char:b", "sup:") == 1 && o.Has("sup:1") && !o.Has("sup:2") && o.Has("match:1"),
                "a resync drops the lane's later supply changes, not the one in flight, not the money");
            // Saved and loaded with lanes and routes.
            string saved = o.Save();
            var back = new Outbox();
            Check(back.Load(saved, 0.0) && back.HasLane("char:b"), "lanes kept through a restart");
        }

        [Test]
        public void OutboxMoveLanes()
        {
            var o = new Outbox();
            o.Add("sup:1", "{}", 0.0, "", "char:a");
            o.Add("xp:1", "{}", 0.0, "/x", "char:a");
            o.Add("sup:2", "{}", 0.0, "", "char:a");
            o.Add("sup:3", "{}", 0.0, "", "char:b");
            Check(o.MoveLanes("sup:", "char:", "items:") == 3, "every supply change moves");
            Check(o.HasLane("items:a") && o.HasLane("items:b") && o.HasLane("char:a") && !o.HasLane("char:b"), "the money and XP stay");
            var d = o.Due(1.0, 8);
            bool first = false;
            foreach (var p in d)
            {
                first = first || (p.Id == "sup:1" && p.Lane == "items:a");
                Check(p.Id != "sup:2", "order kept in the new lane: sup:2 waits for sup:1");
            }
            Check(first, "the oldest of the new lane goes first");
            Check(o.MoveLanes("sup:", "char:", "items:") == 0, "nothing left to move");
        }
    }
}
