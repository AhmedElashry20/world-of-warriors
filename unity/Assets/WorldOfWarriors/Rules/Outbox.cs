// World of Warriors: what the game server still has to tell the backend (rewards, purchases, loot
// kept: economy transactions), sent until the backend has it; the Unreal rules' Wow::Backend
// (WowOutbox.h/.cpp), plain C#.
// - Each entry is a ledger transaction with its unique id, so sending it twice is harmless (the
//   backend answers "duplicate"): a lost reply is simply sent again.
// - Retries back off (1, 2, 4 ... 60 s); a refusal by the backend (malformed, or refused by the
//   state of the accounts) is not retried: it is handed to the caller to log.
// - What is still pending is saved when the server stops and loaded when it starts, so a restart
//   loses nothing.
using System;
using System.Collections.Generic;
using System.Text;

namespace Wow
{
    public static class Backend
    {
        public class Pending
        {
            public string Id = "";
            public string Body = "";   // the JSON the backend takes
            public string Route = "";  // where it goes (empty: the economy's transactions)
            public string Lane = "";   // entries of one lane go one at a time, in order (empty: no order)
            public int Attempts;
            public double NextTry;
            public bool InFlight;

            public Pending Clone() => (Pending)MemberwiseClone();
        }

        public class Outbox
        {
            public const double FirstDelay = 1.0;
            public const double MaxDelay = 60.0;
            public const int RememberDone = 4096;
            // Tries before an entry is given up (moved to the dead letters, for a person to look at).
            public const int MaxAttempts = 20;

            readonly List<Pending> _queue = new List<Pending>();
            List<Pending> _dead = new List<Pending>();
            readonly HashSet<string> _done = new HashSet<string>(StringComparer.Ordinal);
            readonly Queue<string> _doneOrder = new Queue<string>();

            static bool StartsWith(string s, string prefix) => s.StartsWith(prefix ?? "", StringComparison.Ordinal);

            // Queues a transaction; false when the same id is already queued or was done. `route`: the
            // backend path it goes to (empty: the economy's transactions). `lane` (a character's
            // account): its entries go one at a time, oldest first, nothing overtaking one that waits
            // for a retry (a date eaten never reaches the backend before the date picked); other lanes
            // are not held up.
            public bool Add(string id, string body, double now, string route = "", string lane = "")
            {
                if (string.IsNullOrEmpty(id) || _done.Contains(id) || Has(id))
                {
                    return false;
                }
                _queue.Add(new Pending { Id = id, Body = body ?? "", Route = route ?? "", Lane = lane ?? "", Attempts = 0, NextTry = now, InFlight = false });
                return true;
            }

            public int Size() => _queue.Count;

            public bool Has(string id) => _queue.Exists(p => p.Id == id);

            // Whether anything of `lane` is still to be delivered.
            public bool HasLane(string lane) => _queue.Exists(p => p.Lane == lane);

            // Whether an entry of `lane` whose id starts with `prefix` is still to be delivered.
            public bool HasInLane(string lane, string prefix) => _queue.Exists(p => p.Lane == lane && StartsWith(p.Id, prefix));

            // Drops the entries of `lane` whose id starts with `prefix` and are not in flight (a resync
            // replaces them); how many.
            public int DropLane(string lane, string prefix) => _queue.RemoveAll(p => p.Lane == lane && !p.InFlight && StartsWith(p.Id, prefix));

            // Moves the entries whose id starts with `idPrefix` from lanes starting `fromPrefix` to the
            // same lane under `toPrefix` (an older run's lanes, renamed), keeping their order; how many.
            public int MoveLanes(string idPrefix, string fromPrefix, string toPrefix)
            {
                int n = 0;
                foreach (Pending p in _queue)
                {
                    if (!p.InFlight && StartsWith(p.Id, idPrefix) && StartsWith(p.Lane, fromPrefix))
                    {
                        p.Lane = toPrefix + p.Lane.Substring(fromPrefix.Length);
                        ++n;
                    }
                }
                return n;
            }

            // The entries given up since last asked.
            public List<Pending> TakeDead()
            {
                List<Pending> o = _dead;
                _dead = new List<Pending>();
                return o;
            }

            // The entries due now, at most `max` (marked in flight until Succeeded / Failed).
            public List<Pending> Due(double now, int max)
            {
                var o = new List<Pending>();
                // A lane is held by its oldest entry: nothing behind it goes before it has.
                var held = new HashSet<string>(StringComparer.Ordinal);
                foreach (Pending p in _queue)
                {
                    if (o.Count >= max)
                    {
                        break;
                    }
                    if (p.Lane.Length != 0)
                    {
                        if (held.Contains(p.Lane))
                        {
                            continue;
                        }
                        held.Add(p.Lane);
                    }
                    if (!p.InFlight && p.NextTry <= now)
                    {
                        p.InFlight = true;
                        ++p.Attempts;
                        o.Add(p.Clone());
                    }
                }
                return o;
            }

            void Remember(string id)
            {
                if (_done.Add(id))
                {
                    _doneOrder.Enqueue(id);
                    if (_doneOrder.Count > RememberDone)
                    {
                        _done.Remove(_doneOrder.Dequeue());
                    }
                }
            }

            // The backend has it (applied or duplicate).
            public void Succeeded(string id)
            {
                _queue.RemoveAll(p => p.Id == id);
                Remember(id);
            }

            // Refused for good (malformed, insufficient money ...): dropped, remembered as done.
            public void Refused(string id) => Succeeded(id);

            // No answer, or a server error: try again later.
            public void Failed(string id, double now)
            {
                for (int i = 0; i < _queue.Count; ++i)
                {
                    Pending p = _queue[i];
                    if (p.Id == id && p.Attempts >= MaxAttempts)
                    {
                        // Given up: a person looks at it (the lane goes on without it).
                        p.InFlight = false;
                        _dead.Add(p.Clone());
                        Remember(id);
                        _queue.RemoveAt(i);
                        return;
                    }
                    if (p.Id == id)
                    {
                        p.InFlight = false;
                        int shift = Math.Max(0, Math.Min(p.Attempts - 1, 16));
                        double delay = Math.Min(MaxDelay, FirstDelay * (double)(1UL << shift));
                        p.NextTry = now + delay;
                        return;
                    }
                }
            }

            static string Escape(string s)
            {
                var o = new StringBuilder();
                foreach (char c in s)
                {
                    switch (c)
                    {
                        case '\\': o.Append("\\\\"); break;
                        case '\t': o.Append("\\t"); break;
                        case '\n': o.Append("\\n"); break;
                        case '\r': o.Append("\\r"); break;
                        default: o.Append(c); break;
                    }
                }
                return o.ToString();
            }

            static bool Unescape(string s, out string result)
            {
                var o = new StringBuilder();
                result = "";
                for (int i = 0; i < s.Length; ++i)
                {
                    if (s[i] != '\\')
                    {
                        o.Append(s[i]);
                        continue;
                    }
                    if (++i >= s.Length)
                    {
                        return false;
                    }
                    switch (s[i])
                    {
                        case '\\': o.Append('\\'); break;
                        case 't': o.Append('\t'); break;
                        case 'n': o.Append('\n'); break;
                        case 'r': o.Append('\r'); break;
                        default: return false;
                    }
                }
                result = o.ToString();
                return true;
            }

            // One line per entry: id, attempts, body, route, lane (tabs and newlines escaped; lines
            // without a route or a lane, as earlier versions wrote them, still load). In flight counts
            // as pending.
            public string Save()
            {
                var o = new StringBuilder();
                foreach (Pending p in _queue)
                {
                    o.Append(Escape(p.Id)).Append('\t').Append(p.Attempts).Append('\t').Append(Escape(p.Body));
                    if (p.Route.Length != 0 || p.Lane.Length != 0)
                    {
                        o.Append('\t').Append(Escape(p.Route));
                    }
                    if (p.Lane.Length != 0)
                    {
                        o.Append('\t').Append(Escape(p.Lane));
                    }
                    o.Append('\n');
                }
                return o.ToString();
            }

            // Adds what Save wrote (entries already queued or done are skipped); false on a damaged line.
            public bool Load(string text, double now)
            {
                bool ok = true;
                foreach (string line in (text ?? "").Split('\n'))
                {
                    if (line.Length == 0)
                    {
                        continue;
                    }
                    // id, attempts, body[, route[, lane]] (no field holds a raw tab: they are escaped).
                    string[] fields = line.Split('\t');
                    string id = "";
                    string body = "";
                    string route = "";
                    string lane = "";
                    if (fields.Length < 3 || fields.Length > 5 || !Unescape(fields[0], out id) || !Unescape(fields[2], out body)
                        || (fields.Length > 3 && !Unescape(fields[3], out route)) || (fields.Length > 4 && !Unescape(fields[4], out lane)))
                    {
                        ok = false;
                        continue;
                    }
                    int attempts = WowMath.Atoi(fields[1]);
                    if (Add(id, body, now, route, lane))
                    {
                        _queue[_queue.Count - 1].Attempts = Math.Max(0, attempts);
                    }
                }
                return ok;
            }
        }
    }
}
