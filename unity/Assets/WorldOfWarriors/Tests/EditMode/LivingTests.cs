// The Living World mode in the game server, in Unity: who may talk, what of a line is sent, and a
// mission from a conversation played step by step (delivery, escort, hunt, clear, going somewhere,
// talking to someone), one at a time, with its deadline, kept between servers. The same checks as the
// Unreal rules' unreal/RulesTests/living_tests.cpp, the same numbers and check messages. Plain NUnit:
// they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    public class LivingTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        const string IdA = "living:0f8e2c7a-1b2c-4d5e-8f90-123456789abc";
        const string IdB = "living:aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee";

        static Living.Step Deliver(string from, string to) => new Living.Step { K = Living.Kind.Delivery, From = from, To = to };

        static Living.Step Of(Living.Kind k, string what, int count = 0)
        {
            var s = new Living.Step { K = k, Count = count };
            switch (k)
            {
                case Living.Kind.Escort: s.Escort = what; break;
                case Living.Kind.Hunt: s.Animal = what; break;
                case Living.Kind.Clear:
                case Living.Kind.Goto: s.Place = what; break;
                case Living.Kind.Talk: s.Npc = what; break;
            }
            return s;
        }

        static Living.Card CardOf(params Living.Step[] steps) =>
            new Living.Card { Id = IdA, Npc = "trader_saeed", Steps = new List<Living.Step>(steps), Money = 165, Xp = 90.0 };

        // A C++ byte string ("\xd9\x85..."): each char of `s` is one byte (0..255).
        static byte[] Bytes(string s)
        {
            var o = new byte[s.Length];
            for (int i = 0; i < s.Length; ++i)
            {
                o[i] = (byte)s[i];
            }
            return o;
        }

        // ClampLine on bytes, given back as one char a byte (to compare with Bytes' strings).
        static string Clamp(string raw, int max)
        {
            byte[] r = Living.ClampLineUtf8(Bytes(raw), max);
            var c = new char[r.Length];
            for (int i = 0; i < r.Length; ++i)
            {
                c[i] = (char)r[i];
            }
            return new string(c);
        }

        [Test]
        public void LivingCards()
        {
            Check(Living.Valid(CardOf(Deliver("village", "oasis"))), "a delivery between two places");
            Check(!Living.Valid(CardOf(Deliver("camp", "camp"))), "not from a place to itself");
            Check(!Living.Valid(CardOf()), "no steps: nothing to play");
            Check(Living.Valid(CardOf(Of(Living.Kind.Talk, "elder_mansour"), Of(Living.Kind.Goto, "oasis"), Of(Living.Kind.Clear, "oasis", 3),
                Deliver("oasis", "village"), Of(Living.Kind.Talk, "trader_saeed"))), "five steps");
            var six = new Living.Step[6];
            for (int i = 0; i < 6; ++i)
            {
                six[i] = Of(Living.Kind.Goto, "camp");
            }
            Check(!Living.Valid(CardOf(six)), "not six");
            Check(!Living.Valid(CardOf(Of(Living.Kind.Escort, "a"), Of(Living.Kind.Escort, "b"))), "one escort at most");
            Check(!Living.Valid(CardOf(Of(Living.Kind.Goto, "camp"), Of(Living.Kind.Hunt, "gazelle", 0))), "every step valid");
            Check(!Living.Valid(CardOf(Of(Living.Kind.Talk, ""))), "talk to someone");
            Living.Card c = CardOf(Deliver("village", "oasis"));
            c.Id = "living:not-a-uuid";
            Check(!Living.Valid(c), "only the backend's ids");
            c.Id = "living:0F8E2C7A-1B2C-4D5E-8F90-123456789ABC";
            Check(!Living.Valid(c), "lower-case hex, as the backend writes them");
            c = CardOf(Deliver("village", "oasis"));
            c.Money = -1;
            Check(!Living.Valid(c), "no negative money");
            c.Money = 0;
            c.Xp = double.NaN;
            Check(!Living.Valid(c), "no NaN experience");
            Check(Living.KindOf("talk") == Living.Kind.Talk && Living.KindOf("party") == Living.Kind.None, "kinds by name");
            Check(Living.KindKey(Living.Kind.Goto) == "goto", "and back");
        }

        [Test]
        public void LivingTalkGate()
        {
            var b = new Balance();
            Check(Living.CanTalk(2.0, 60.0, 10.0, b) == null, "near, calm, not too fast");
            Check(Living.CanTalk(4.0, 60.0, 10.0, b) == "living.err_far", "too far");
            Check(Living.CanTalk(2.0, 3.0, 10.0, b) == "living.err_fighting", "just fought");
            Check(Living.CanTalk(2.0, 60.0, 0.5, b) == "living.err_wait", "too fast");
            Check(Living.CanTalk(double.NaN, 60.0, 10.0, b) != null, "an unknown distance is not near");
        }

        [Test]
        public void LivingClampLine()
        {
            Check(Clamp("  hello   there \n friend ", 300) == "hello there friend", "spaces folded, trimmed");
            Check(Clamp("abcdef", 4) == "abcd", "cut to the limit");
            string ar = "Ù\u0085Ø­ØªØ§Ø¬";  // محتاج
            Check(Clamp(ar, 3) == ar.Substring(0, 6), "three letters, six bytes");
            Check(Clamp("aâ\u0080®" + "b\u0001" + "c", 10) == "abc", "direction override and control characters out");
            Check(Clamp("aÿÃ" + "b", 10) == "ab", "malformed bytes dropped");
            Check(Clamp("ab cd", 3) == "ab", "no trailing space at the cut");
            Check(Clamp("", 10).Length == 0 && Clamp("   ", 10).Length == 0, "nothing said");
        }

        [Test]
        public void LivingDelivery()
        {
            var b = new Balance();
            var r = new Living.Run();
            Check(r.Accept(CardOf(Deliver("village", "oasis")), 100.0, b).R == Living.Result.Accepted, "taken");
            Near(r.Deadline(), 100.0 + b.LivingDeliveryHours, "its hours", 1e-9);
            Check(r.Target() == "village", "first to where the parcel waits");
            Living.Card other = CardOf(Deliver("village", "oasis"));
            other.Id = IdB;
            Check(r.Accept(other, 100.0, b).R == Living.Result.Busy, "one at a time");
            Check(r.Arrive("oasis").R == Living.Result.None, "the destination before the parcel: nothing");
            Check(r.Arrive("village").R == Living.Result.Picked && r.HasParcel(), "the parcel taken");
            Check(r.Target() == "oasis", "then to the destination");
            Living.Outcome o = r.Arrive("oasis");
            Check(o.R == Living.Result.Done && o.Mission == IdA && !r.Active(), "handed over: done (the backend pays)");
        }

        [Test]
        public void LivingAWholeStory()
        {
            // "Ask Mansour what he saw; go to the oasis; clear the raiders there; bring the spice back
            // to the village; tell Saeed."
            var b = new Balance();
            var r = new Living.Run();
            Living.Outcome a = r.Accept(CardOf(Of(Living.Kind.Talk, "elder_mansour"), Of(Living.Kind.Goto, "oasis"),
                Of(Living.Kind.Clear, "oasis", 2), Deliver("oasis", "village"), Of(Living.Kind.Talk, "trader_saeed")), 0.0, b);
            Check(a.R == Living.Result.Accepted && a.Step == 0 && a.Steps == 5, "five steps, the first now");
            Near(r.Deadline(), b.LivingStepHours * 3 + b.LivingClearHours + b.LivingDeliveryHours, "the steps' hours added up", 1e-9);
            Check(r.Target() == "elder_mansour", "to Mansour");
            Check(r.Talked("trader_saeed").R == Living.Result.None, "not Saeed yet");
            Check(r.Arrive("oasis").R == Living.Result.None, "nor the oasis before asking");
            Living.Outcome t = r.Talked("elder_mansour");
            Check(t.R == Living.Result.StepDone && t.Step == 1 && r.Target() == "oasis", "asked: now the oasis");
            Check(r.Arrive("oasis").R == Living.Result.StepDone && r.Now().K == Living.Kind.Clear, "there: the raiders");
            Check(r.RaiderDown(5.0, b).R == Living.Result.Progress && r.Got() == 1, "one down");
            Check(r.RaiderDown(5.0, b).R == Living.Result.StepDone && r.Got() == 0, "cleared: the count starts again for the next step");
            Check(r.Target() == "oasis" && r.Arrive("oasis").R == Living.Result.Picked, "the spice taken at the oasis");
            Check(r.Arrive("village").R == Living.Result.StepDone && r.Target() == "trader_saeed", "brought to the village: tell Saeed");
            Check(r.Talked("trader_saeed").R == Living.Result.Done && !r.Active(), "told: done");
        }

        [Test]
        public void LivingDeadlineAndDeath()
        {
            var b = new Balance();
            var r = new Living.Run();
            r.Accept(CardOf(Deliver("village", "oasis")), 100.0, b);
            Check(r.Check(100.0 + b.LivingDeliveryHours - 0.01).R == Living.Result.None, "in time");
            Check(r.Check(100.0 + b.LivingDeliveryHours + 0.01).R == Living.Result.Failed && !r.Active(), "late: failed");
            r.Accept(CardOf(Deliver("village", "oasis")), 0.0, b);
            Check(r.Lose().R == Living.Result.None && r.Active(), "a death before the parcel loses nothing");
            r.Arrive("village");
            Living.Outcome o = r.Lose();
            Check(o.R == Living.Result.Failed && o.Key == "living.lost", "with the parcel: lost");
            Check(r.Abandon().R == Living.Result.None, "nothing left to give up");
        }

        [Test]
        public void LivingHuntClearEscort()
        {
            var b = new Balance();
            var r = new Living.Run();
            Check(r.Accept(CardOf(Of(Living.Kind.Hunt, "gazelle", 2)), 0.0, b).Need == 2, "two to hunt");
            Check(r.Killed("goat").R == Living.Result.None, "the wrong animal");
            Living.Outcome one = r.Killed("gazelle");
            Check(one.R == Living.Result.Progress && one.Got == 1 && one.Need == 2, "one of two");
            Check(r.Killed("gazelle").R == Living.Result.Done, "both: done");

            r.Accept(CardOf(Of(Living.Kind.Clear, "camp", 2)), 0.0, b);
            Check(r.RaiderDown(b.LivingClearRadius + 1.0, b).R == Living.Result.None, "a raider elsewhere does not count");
            Check(r.RaiderDown(10.0, b).R == Living.Result.Progress, "one down near it");
            Check(r.Lose().R == Living.Result.None && r.Active() && r.Got() == 1, "a death does not end a clear");
            Check(r.RaiderDown(10.0, b).R == Living.Result.Done, "cleared");

            r.Accept(CardOf(Of(Living.Kind.Escort, "camp_to_oasis")), 0.0, b);
            Near(r.Deadline(), b.LivingEscortHours, "to be started and brought in within its hours", 1e-9);
            Check(r.Target() == "camp_to_oasis", "its post");
            Check(r.EscortEnded("village_to_camp", true).R == Living.Result.None, "another escort");
            Check(r.EscortEnded("camp_to_oasis", false).R == Living.Result.Failed, "lost: failed");
            r.Accept(CardOf(Of(Living.Kind.Escort, "camp_to_oasis"), Of(Living.Kind.Talk, "elder_mansour")), 0.0, b);
            Check(r.EscortEnded("camp_to_oasis", true).R == Living.Result.StepDone, "arrived: on to the next step");
            Check(r.Check(b.LivingEscortHours + b.LivingStepHours + 0.1).R == Living.Result.Failed, "never finished: failed");
        }

        [Test]
        public void LivingSaveRestore()
        {
            var b = new Balance();
            var r = new Living.Run();
            r.Accept(CardOf(Of(Living.Kind.Talk, "elder_mansour"), Of(Living.Kind.Hunt, "goat", 3), Deliver("camp", "oasis")), 50.0, b);
            r.Talked("elder_mansour");
            r.Killed("goat");
            var back = new Living.Run();
            back.Restore(r.Save());
            Check(back.Active() && back.StepIndex() == 1 && back.Got() == 1 && back.Deadline() == r.Deadline() && back.Now().Animal == "goat",
                "the same mission back, at the same step");
            Living.Run.Saved bad = r.Save();
            bad.Mission.Id = "nope";
            back.Restore(bad);
            Check(!back.Active(), "an invalid saved card restores nothing");
            bad = r.Save();
            bad.Index = 3;
            back.Restore(bad);
            Check(!back.Active(), "nor a step past the last");
            bad = r.Save();
            bad.Count = 99;
            bad.Picked = true;
            back.Restore(bad);
            Check(back.Got() == 3 && !back.HasParcel(), "a count kept in range; no parcel on a hunt");
        }
        [Test]
        public void LivingSavedBetweenServers()
        {
            var b = new Balance();
            var s = new LifeSave.State();
            s.Health = 80.0;
            var r = new Living.Run();
            r.Accept(CardOf(Of(Living.Kind.Talk, "elder_mansour"), Deliver("village", "oasis"), Of(Living.Kind.Goto, "camp")), 30.0, b);
            r.Talked("elder_mansour");
            r.Arrive("village");
            s.HasLiving = true;
            s.Living = r.Save();
            var back = new LifeSave.State();
            Check(LifeSave.Read(LifeSave.Write(s), ref back), "reads back");
            Living.Card l = back.Living.Mission;
            Check(back.HasLiving && l.Id == IdA && l.Steps.Count == 3 && l.Steps[1].To == "oasis" && l.Steps[2].Place == "camp", "every step");
            Check(back.Living.Index == 1 && back.Living.Picked, "at the delivery, its parcel taken");
            Near(back.Living.Until, r.Deadline(), "its deadline", 1e-9);
            Check(l.Money == 165 && l.Steps[0].K == Living.Kind.Talk && l.Steps[0].Npc == "elder_mansour", "its money and kinds");

            LifeSave.State none = s.Clone();
            none.HasLiving = false;
            var o = new LifeSave.State();
            Check(LifeSave.Read(LifeSave.Write(none), ref o) && !o.HasLiving, "an older text (no mission) reads as none");
            string text = LifeSave.Write(s);
            int at = text.IndexOf("living_steps=", StringComparison.Ordinal);
            Check(at >= 0, "written");
            string bad = text.Substring(0, at) + "living_steps=talk|x;" + text.Substring(at + 13);
            Check(!LifeSave.Read(bad, ref o), "a damaged step: refused whole");
            bad = text.Remove(at, text.IndexOf('\n', at) - at + 1);
            Check(!LifeSave.Read(bad, ref o), "a mission without its steps: refused");
            LifeSave.State odd = s.Clone();
            odd.Living.Mission.Steps[1].To = "village";
            Check(LifeSave.Write(odd).IndexOf("living=", StringComparison.Ordinal) < 0, "an unplayable card is left out");
        }
    }
}
