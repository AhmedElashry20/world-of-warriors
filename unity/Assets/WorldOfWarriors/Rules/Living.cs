// World of Warriors: the Living World mode's rules in the game server (docs/LIVING_WORLD.md), the
// Unreal rules' Wow::Living (WowLiving.h/.cpp), plain C#. The backend's language model writes what a
// person says and may propose a mission; the backend checks the proposal and gives back a mission
// card: a title, a brief, and 1 to 5 steps built from the pieces the game already runs, each with a
// line of the story. Here the game server decides:
// - when a character may talk to a person: near enough, not fighting, not faster than a line every
//   few seconds, and what part of its line is sent (cut to a number of characters, never inside one);
// - how the card's steps are played, one after another: a delivery (taken at one job point, handed
//   over at another), an escort (the caravan arrives), a hunt (so many of an animal), a clear (so
//   many raiders down near a place), going to a place, talking to a person. One mission at a time,
//   with a deadline in in-game hours (the steps' hours added up).
// The money and the experience are the backend's to pay, once, under the card's id, when told the
// mission is done (POST /v1/living/missions/{id}); nothing here pays.
using System;
using System.Collections.Generic;
using System.Text;

namespace Wow
{
    public static class Living
    {
        public enum Kind
        {
            None,
            Delivery,
            Escort,
            Hunt,
            Clear,
            Goto,
            Talk,
        }

        // "delivery", "escort", "hunt", "clear", "goto", "talk" (anything else: None).
        public static Kind KindOf(string key)
        {
            switch (key)
            {
                case "delivery": return Kind.Delivery;
                case "escort": return Kind.Escort;
                case "hunt": return Kind.Hunt;
                case "clear": return Kind.Clear;
                case "goto": return Kind.Goto;
                case "talk": return Kind.Talk;
                default: return Kind.None;
            }
        }

        public static string KindKey(Kind k)
        {
            switch (k)
            {
                case Kind.Delivery: return "delivery";
                case Kind.Escort: return "escort";
                case Kind.Hunt: return "hunt";
                case Kind.Clear: return "clear";
                case Kind.Goto: return "goto";
                case Kind.Talk: return "talk";
                default: return "";
            }
        }

        // One step of a mission.
        public class Step
        {
            public Kind K = Kind.None;
            public string From = "", To = "";  // delivery: job points
            public string Escort = "";         // escort: its id (the escorts' table)
            public string Animal = "";         // hunt: its id (the animals' table)
            public string Place = "";          // clear, goto: a job point
            public string Npc = "";            // talk: a person's id
            public int Count;                  // hunt: animals; clear: raiders
            public string Line = "";           // the story's line for it, in the player's language (not saved)

            public Step Clone() => (Step)MemberwiseClone();
        }

        // A step the game can play: the fields its kind needs (two different places for a delivery;
        // 1..20 for a count).
        public static bool Valid(Step s)
        {
            if (s == null)
            {
                return false;
            }
            switch (s.K)
            {
                case Kind.Delivery: return !string.IsNullOrEmpty(s.From) && !string.IsNullOrEmpty(s.To) && s.From != s.To;
                case Kind.Escort: return !string.IsNullOrEmpty(s.Escort);
                case Kind.Hunt: return !string.IsNullOrEmpty(s.Animal) && s.Count >= 1 && s.Count <= 20;
                case Kind.Clear: return !string.IsNullOrEmpty(s.Place) && s.Count >= 1 && s.Count <= 20;
                case Kind.Goto: return !string.IsNullOrEmpty(s.Place);
                case Kind.Talk: return !string.IsNullOrEmpty(s.Npc);
                default: return false;
            }
        }

        // A mission card as the backend offers it.
        public class Card
        {
            public string Id = "";     // "living:<uuid>"
            public string Npc = "";    // who offered it
            public string Title = "";  // (not saved)
            public string Brief = "";  // one sentence, in the player's language (not saved)
            public List<Step> Steps = new List<Step>();
            public long Money;
            public double Xp;

            public Card Clone()
            {
                var c = (Card)MemberwiseClone();
                c.Steps = new List<Step>();
                foreach (Step s in Steps)
                {
                    c.Steps.Add(s.Clone());
                }
                return c;
            }
        }

        public const int MaxSteps = 5;

        // "living:" and a UUID's 36 characters (hex digits and dashes), as the backend makes them.
        static bool IsMissionId(string id)
        {
            const string prefix = "living:";
            if (id == null || id.Length != prefix.Length + 36 || !id.StartsWith(prefix, StringComparison.Ordinal))
            {
                return false;
            }
            for (int i = prefix.Length; i < id.Length; ++i)
            {
                char ch = id[i];
                if (!((ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f') || ch == '-'))
                {
                    return false;
                }
            }
            return true;
        }

        // A card the game can play: an id of the backend's form, a person, 1..MaxSteps steps all
        // valid, at most one escort, money and xp >= 0 (and none NaN).
        public static bool Valid(Card c)
        {
            if (c == null || !IsMissionId(c.Id) || string.IsNullOrEmpty(c.Npc) || c.Money < 0 || !WowMath.IsFinite(c.Xp) || c.Xp < 0.0
                || c.Steps == null || c.Steps.Count == 0 || c.Steps.Count > MaxSteps)
            {
                return false;
            }
            int escorts = 0;
            foreach (Step s in c.Steps)
            {
                if (!Valid(s))
                {
                    return false;
                }
                escorts += s.K == Kind.Escort ? 1 : 0;
            }
            return escorts <= 1;
        }

        // The in-game hours a step is given (the mission's deadline is them added up).
        public static double HoursFor(Kind k, Balance b)
        {
            switch (k)
            {
                case Kind.Delivery: return b.LivingDeliveryHours;
                case Kind.Hunt: return b.LivingHuntHours;
                case Kind.Clear: return b.LivingClearHours;
                case Kind.Escort: return b.LivingEscortHours;
                case Kind.Goto:
                case Kind.Talk: return b.LivingStepHours;
                default: return 0.0;
            }
        }

        // Whether a character may say a line to a person now; null when it may, else the toast's key:
        // living.err_far (beyond LivingTalkRange m), living.err_fighting (hurt or fired within
        // LivingCalmSeconds), living.err_wait (a line within LivingTalkCooldown s).
        public static string CanTalk(double distanceM, double sinceCombatS, double sinceLastLineS, Balance b)
        {
            if (!(distanceM <= b.LivingTalkRange))
            {
                return "living.err_far";
            }
            if (!(sinceCombatS >= b.LivingCalmSeconds))
            {
                return "living.err_fighting";
            }
            if (!(sinceLastLineS >= b.LivingTalkCooldown))
            {
                return "living.err_wait";
            }
            return null;
        }

        // The player's line as sent, as UTF-8 bytes: control characters out, runs of spaces as one,
        // trimmed, at most `maxChars` characters (code points: a character is never cut in two; a
        // malformed byte is dropped).
        public static byte[] ClampLineUtf8(byte[] utf8, int maxChars)
        {
            var o = new List<byte>();
            if (utf8 == null)
            {
                return o.ToArray();
            }
            int chars = 0;
            bool space = false;
            int i = 0;
            while (i < utf8.Length && chars < maxChars)
            {
                int lead = utf8[i];
                int len = 0;
                if (lead < 0x80)
                {
                    len = 1;
                }
                else if ((lead & 0xE0) == 0xC0 && lead >= 0xC2)
                {
                    len = 2;
                }
                else if ((lead & 0xF0) == 0xE0)
                {
                    len = 3;
                }
                else if ((lead & 0xF8) == 0xF0 && lead <= 0xF4)
                {
                    len = 4;
                }
                bool good = len > 0 && i + len <= utf8.Length;
                for (int k = 1; good && k < len; ++k)
                {
                    good = (utf8[i + k] & 0xC0) == 0x80;
                }
                if (!good)
                {
                    ++i;  // a malformed byte: dropped
                    continue;
                }
                // The code point, to drop the control and direction-override characters.
                uint cp = len == 1 ? (uint)lead : (len == 2 ? (uint)(lead & 0x1F) : (len == 3 ? (uint)(lead & 0x0F) : (uint)(lead & 0x07)));
                for (int k = 1; k < len; ++k)
                {
                    cp = (cp << 6) | (uint)(utf8[i + k] & 0x3F);
                }
                bool white = cp == ' ' || cp == '\t' || cp == '\n' || cp == '\r';
                bool control = (cp < 0x20 && !white) || cp == 0x7F || (cp >= 0x200B && cp <= 0x200F) || (cp >= 0x202A && cp <= 0x202E)
                    || (cp >= 0x2066 && cp <= 0x2069);
                if (control)
                {
                    i += len;
                    continue;
                }
                if (white)
                {
                    space = o.Count != 0;
                    i += len;
                    continue;
                }
                if (space)
                {
                    if (chars + 1 >= maxChars)
                    {
                        break;
                    }
                    o.Add((byte)' ');
                    ++chars;
                    space = false;
                }
                for (int k = 0; k < len; ++k)
                {
                    o.Add(utf8[i + k]);
                }
                ++chars;
                i += len;
            }
            return o.ToArray();
        }

        // The same for a C# string (taken and given back as UTF-8).
        public static string ClampLine(string line, int maxChars) =>
            Encoding.UTF8.GetString(ClampLineUtf8(Encoding.UTF8.GetBytes(line ?? ""), maxChars));

        public enum Result
        {
            None,
            Accepted,   // the card is the character's mission now
            Busy,       // one at a time
            Invalid,    // not a card the game can play
            Picked,     // delivery: the parcel taken at From
            Progress,   // hunt / clear: one more (Got of Need)
            StepDone,   // a step done, the next one begins (Step of Steps)
            Done,       // the last step done: tell the backend, it pays
            Failed,     // tell the backend: nothing paid
        }

        public class Outcome
        {
            public Result R = Result.None;
            public string Key = "";      // the toast
            public string Mission = "";  // the card's id
            public int Got;
            public int Need;
            public int Step;             // the step now (0 ..), of Steps
            public int Steps;

            public Outcome()
            {
            }

            public Outcome(Result r, string key, string mission)
            {
                R = r;
                Key = key ?? "";
                Mission = mission ?? "";
            }
        }

        // One character's mission from a conversation.
        public class Run
        {
            static readonly Step NoStep = new Step();

            Card _mission = new Card();
            double _until = -1.0;  // < 0: no deadline
            int _index;
            bool _picked;
            int _count;

            public bool Active() => _mission.Id.Length != 0;
            public Card Current() => _mission;

            // The step being played now (an empty step when none).
            public Step Now() => Active() && _index >= 0 && _index < _mission.Steps.Count ? _mission.Steps[_index] : NoStep;

            public int StepIndex() => _index;
            public bool HasParcel() => _picked;
            public int Got() => _count;
            public double Deadline() => _until;

            // Where to head for now: a job point (delivery: From, then To; clear, goto: Place), an
            // escort's id (its post), a person's id (talk); empty for a hunt.
            public string Target()
            {
                Step s = Now();
                switch (s.K)
                {
                    case Kind.Delivery: return _picked ? s.To : s.From;
                    case Kind.Clear:
                    case Kind.Goto: return s.Place;
                    case Kind.Escort: return s.Escort;
                    case Kind.Talk: return s.Npc;
                    default: return "";
                }
            }

            Outcome Here(Result r, string key)
            {
                var o = new Outcome(r, key, _mission.Id);
                o.Got = _count;
                o.Need = Now().K == Kind.Delivery ? 1 : Now().Count;
                o.Step = _index;
                o.Steps = _mission.Steps.Count;
                return o;
            }

            // Takes `c` at `nowHours` (absolute in-game hours): its deadline is the steps' hours added up.
            public Outcome Accept(Card c, double nowHours, Balance b)
            {
                if (Active())
                {
                    return new Outcome(Result.Busy, "living.busy", _mission.Id);
                }
                if (!Valid(c) || !WowMath.IsFinite(nowHours))
                {
                    return new Outcome(Result.Invalid, "living.npc_confused", c?.Id);
                }
                _mission = c.Clone();
                _index = 0;
                _picked = false;
                _count = 0;
                double hours = 0.0;
                foreach (Step s in c.Steps)
                {
                    hours += HoursFor(s.K, b);
                }
                _until = hours > 0.0 ? nowHours + hours : -1.0;
                return Here(Result.Accepted, "living.accepted");
            }

            // The current step is done: the next one, or the mission.
            Outcome Advance()
            {
                if (_index + 1 >= _mission.Steps.Count)
                {
                    return End(Result.Done, "living.done");
                }
                ++_index;
                _picked = false;
                _count = 0;
                return Here(Result.StepDone, "living.step");
            }

            Outcome End(Result r, string key)
            {
                Outcome o = Here(r, key);
                _mission = new Card();
                _until = -1.0;
                _index = 0;
                _picked = false;
                _count = 0;
                return o;
            }

            // At job point `point` (F there): a delivery's parcel taken at From or handed over at To; a
            // goto step reached.
            public Outcome Arrive(string point)
            {
                Step s = Now();
                if (!Active() || string.IsNullOrEmpty(point))
                {
                    return new Outcome();
                }
                if (s.K == Kind.Goto && point == s.Place)
                {
                    return Advance();
                }
                if (s.K != Kind.Delivery)
                {
                    return new Outcome();
                }
                if (!_picked && point == s.From)
                {
                    _picked = true;
                    return Here(Result.Picked, "living.picked");
                }
                if (_picked && point == s.To)
                {
                    return Advance();
                }
                return new Outcome();
            }

            // The character talked to person `npc` (F at them).
            public Outcome Talked(string npc)
            {
                if (!Active() || Now().K != Kind.Talk || string.IsNullOrEmpty(npc) || npc != Now().Npc)
                {
                    return new Outcome();
                }
                return Advance();
            }

            // The character killed one of `animal`.
            public Outcome Killed(string animal)
            {
                if (!Active() || Now().K != Kind.Hunt || animal != Now().Animal)
                {
                    return new Outcome();
                }
                if (++_count >= Now().Count)
                {
                    return Advance();
                }
                return Here(Result.Progress, "living.progress");
            }

            // The character brought down a raider `distanceM` from the clear's place.
            public Outcome RaiderDown(double distanceM, Balance b)
            {
                if (!Active() || Now().K != Kind.Clear || !(distanceM <= b.LivingClearRadius))
                {
                    return new Outcome();
                }
                if (++_count >= Now().Count)
                {
                    return Advance();
                }
                return Here(Result.Progress, "living.progress");
            }

            // An escort the character took ended (arrived or lost).
            public Outcome EscortEnded(string escortId, bool arrived)
            {
                if (!Active() || Now().K != Kind.Escort || escortId != Now().Escort)
                {
                    return new Outcome();
                }
                return arrived ? Advance() : End(Result.Failed, "living.failed");
            }

            // Each tick: failed once `nowHours` passes the deadline.
            public Outcome Check(double nowHours)
            {
                if (!Active() || _until < 0.0 || !(nowHours > _until))
                {
                    return new Outcome();
                }
                return End(Result.Failed, "living.late");
            }

            // The body died: a carried parcel is lost (the mission fails); the other steps go on.
            public Outcome Lose()
            {
                if (!Active() || Now().K != Kind.Delivery || !_picked)
                {
                    return new Outcome();
                }
                return End(Result.Failed, "living.lost");
            }

            // The player gave it up.
            public Outcome Abandon() => Active() ? End(Result.Failed, "living.abandoned") : new Outcome();

            // Everything of it, to save with the character.
            public class Saved
            {
                public Card Mission = new Card();
                public double Until = -1.0;
                public int Index;
                public bool Picked;
                public int Count;

                public Saved Clone()
                {
                    var s = (Saved)MemberwiseClone();
                    s.Mission = Mission.Clone();
                    return s;
                }
            }

            public Saved Save() => new Saved { Mission = _mission.Clone(), Until = _until, Index = _index, Picked = _picked, Count = _count };

            // (An invalid saved card restores nothing.)
            public void Restore(Saved s)
            {
                if (s == null || !Valid(s.Mission) || s.Index < 0 || s.Index >= s.Mission.Steps.Count)
                {
                    _mission = new Card();
                    _until = -1.0;
                    _index = 0;
                    _picked = false;
                    _count = 0;
                    return;
                }
                _mission = s.Mission.Clone();
                _index = s.Index;
                _until = WowMath.IsFinite(s.Until) ? s.Until : -1.0;
                Step cur = _mission.Steps[_index];
                _picked = cur.K == Kind.Delivery && s.Picked;
                _count = s.Count < 0 ? 0 : (s.Count > cur.Count ? cur.Count : s.Count);
            }
        }
    }
}
