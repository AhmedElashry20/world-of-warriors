// World of Warriors: Life mode's caravan escort, the Unreal rules' Wow::Escort (WowEscort.h/.cpp),
// plain C# (the server runs it). A character takes a caravan at its post; the caravan rolls along its
// route at a walking pace while its escort keeps near it (it stops when the escort falls behind, and
// the job is lost after LeashSeconds away); raiders come in waves along the way and harm the caravan
// while they are at it; it arrives (paid once, under a pay id of the character, the day and the day's
// slot, the same on every server) or is lost (the caravan destroyed, the escort dead or gone).
// The escorts are data (data/life/escorts.json).
using System;
using System.Collections.Generic;
using System.Globalization;

namespace Wow
{
    public static class Escort
    {
        public class Def
        {
            public string Id = "";
            public string Route = "";          // the route's name in the level
            public long Pay;
            public double Xp;
            public double Speed = 1.6;         // m/s
            public double Health = 400.0;      // the caravan's
            public int Waves = 2;              // raids along the way (evenly spaced)
            public int RaidersPerWave = 3;
            public double RaidRange = 6.0;     // m: a raider this near harms the caravan
            public double RaidDamagePerSec = 4.0;
            public double Leash = 35.0;        // m: the escort keeps within this of the caravan
            public double LeashSeconds = 45.0; // away longer: lost

            public Def Clone() => (Def)MemberwiseClone();
        }

        static bool Positive(double v) => WowMath.IsFinite(v) && v > 0.0;

        // Playable: an id and a route, pay and xp >= 0, positive speed, health, range, damage, leash,
        // 0..5 waves of 1..8 raiders.
        public static bool Valid(Def d) =>
            d != null && !string.IsNullOrEmpty(d.Id) && !string.IsNullOrEmpty(d.Route) && d.Pay >= 0 && WowMath.IsFinite(d.Xp) && d.Xp >= 0.0
            && Positive(d.Speed) && Positive(d.Health) && d.Waves >= 0 && d.Waves <= 5 && d.RaidersPerWave >= 1 && d.RaidersPerWave <= 8
            && Positive(d.RaidRange) && Positive(d.RaidDamagePerSec) && Positive(d.Leash) && Positive(d.LeashSeconds);

        public enum Result
        {
            None,
            Started,
            Busy,       // one job at a time
            DoneToday,  // the day's escorts done (or started: EscortStartsPerDay, so raids are not farmed)
            Wave,       // raiders come now (Raiders of them)
            Arrived,    // in: pay it
            Lost,       // the caravan destroyed, or the escort away too long, dead or gone
        }

        public class Event
        {
            public Result R = Result.None;
            public string Key = "";  // the toast
            public int Raiders;
            public int Wave;         // which (0 ..)
            public long Pay;
            public double Xp;
            public int Day = -1;     // arrived: the day and the day's slot (for PayId)
            public int Slot = -1;
        }

        // The id an escort is paid under ("escort:<16 hex>").
        public static string PayId(string characterId, int day, int slot) =>
            "escort:" + WowMath.HashString("escort:" + characterId + ":" + day.ToString(CultureInfo.InvariantCulture) + ":"
                + slot.ToString(CultureInfo.InvariantCulture)).ToString("x16");

        public class Run
        {
            string _escortId = "";
            Def _d = new Def();
            double _len;
            double _pos;
            double _hp;
            double _away;
            int _nextWave;
            bool _moving;
            int _doneDay = -1;
            int _done;
            int _startDay = -1;
            int _starts;

            public bool Active() => _escortId.Length != 0;
            public string Escort() => _escortId;
            // Metres along the route, and its length.
            public double Along() => _pos;
            public double Length() => _len;
            public double CaravanHealth() => _hp;
            public bool Moving() => _moving;
            public Def Definition() => _d;
            public int DoneOn(int day) => day == _doneDay ? _done : 0;
            public int StartedOn(int day) => day == _startDay ? _starts : 0;

            // Takes `d` on a route `routeLength` m long (> 0), on `day`.
            public Event Start(Def d, double routeLength, int day, Balance b)
            {
                var o = new Event();
                if (Active())
                {
                    o.R = Result.Busy;
                    o.Key = "toast.escort_busy";
                    return o;
                }
                if (!Valid(d) || !WowMath.IsFinite(routeLength) || routeLength <= 1.0)
                {
                    return o;
                }
                if (DoneOn(day) >= (int)b.EscortsPerDay || StartedOn(day) >= (int)b.EscortStartsPerDay)
                {
                    o.R = Result.DoneToday;
                    o.Key = "toast.escort_none_today";
                    return o;
                }
                if (_startDay != day)
                {
                    _startDay = day;
                    _starts = 0;
                }
                ++_starts;
                _d = d.Clone();
                _escortId = _d.Id;
                _len = routeLength;
                _pos = 0.0;
                _hp = _d.Health;
                _away = 0.0;
                _nextWave = 0;
                _moving = false;
                o.R = Result.Started;
                o.Key = "toast.escort_started";
                return o;
            }

            Event End(Result r, string key)
            {
                var o = new Event { R = r, Key = key };
                _escortId = "";
                _moving = false;
                return o;
            }

            // A step of `dt` s: how far the escort is from the caravan (m), how many raiders are within
            // RaidRange of it, and whether the escort is alive. The events in order (a wave, then the end).
            public List<Event> Step(double dt, double escortDistance, int raidersNear, bool escortAlive, int day)
            {
                var o = new List<Event>();
                if (!Active() || !(dt > 0.0) || !WowMath.IsFinite(dt))
                {
                    return o;
                }
                if (!escortAlive)
                {
                    o.Add(End(Result.Lost, "toast.escort_lost"));
                    return o;
                }
                // The escort near: it rolls on; behind: it waits, and the escort has so long to catch up.
                bool near = WowMath.IsFinite(escortDistance) && escortDistance <= _d.Leash;
                _moving = near;
                _away = near ? 0.0 : _away + dt;
                if (_away > _d.LeashSeconds)
                {
                    o.Add(End(Result.Lost, "toast.escort_left_behind"));
                    return o;
                }
                if (_moving)
                {
                    _pos = Math.Min(_len, _pos + _d.Speed * dt);
                }
                // Raiders at it: harm.
                if (raidersNear > 0)
                {
                    _hp -= _d.RaidDamagePerSec * raidersNear * dt;
                    if (_hp <= 0.0)
                    {
                        _hp = 0.0;
                        o.Add(End(Result.Lost, "toast.escort_destroyed"));
                        return o;
                    }
                }
                // A wave at each (Waves + 1)th of the way.
                while (_nextWave < _d.Waves && _pos >= _len * (_nextWave + 1) / (double)(_d.Waves + 1))
                {
                    o.Add(new Event { R = Result.Wave, Key = "toast.escort_raid", Raiders = _d.RaidersPerWave, Wave = _nextWave });
                    ++_nextWave;
                }
                if (_pos >= _len)
                {
                    Event a = End(Result.Arrived, "toast.escort_arrived");
                    a.Pay = _d.Pay;
                    a.Xp = _d.Xp;
                    if (_doneDay != day)
                    {
                        _doneDay = day;
                        _done = 0;
                    }
                    a.Day = day;
                    a.Slot = _done;
                    ++_done;
                    o.Add(a);
                }
                return o;
            }

            // The escort left (a logout) or died outside a step: lost.
            public Event Abandon() => Active() ? End(Result.Lost, "toast.escort_lost") : new Event();

            // The day's counts, saved with the character (a running escort is not: it ends with the server).
            public class Counts
            {
                public int DoneDay = -1;
                public int Done;
                public int StartDay = -1;
                public int Starts;

                public Counts Clone() => (Counts)MemberwiseClone();
            }

            public Counts GetCounts() => new Counts { DoneDay = _doneDay, Done = _done, StartDay = _startDay, Starts = _starts };

            public void SetCounts(Counts c)
            {
                _doneDay = c.DoneDay;
                _done = c.Done;
                _startDay = c.StartDay;
                _starts = c.Starts;
            }
        }
    }
}
