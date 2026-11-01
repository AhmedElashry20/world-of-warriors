// World of Warriors: Life mode's jobs, the Unreal rules' Wow::Jobs (WowJobs.h/.cpp), plain C# (the
// server runs them; nothing here trusts a client). The first job is a delivery: take a parcel at one
// place, hand it over at another before a deadline (in-game hours), and be paid once.
// - The jobs are data (data/life/jobs.json): where from, where to, the pay, the experience, the
//   hours allowed and the parcel's weight.
// - A character carries one parcel at a time; it counts in the load (Character.JobKg).
// - The pay and the experience are sent under PayId (the character, the day, the day's slot), the
//   same on every server: a retry is a duplicate, a run is never paid twice, and the day's limit
//   holds across servers.
// - Late, the run is cancelled (no pay). A death loses the parcel.
// - At most Balance.JobsPerDay finished per in-game day.
using System;
using System.Collections.Generic;
using System.Globalization;

namespace Wow
{
    public static class Jobs
    {
        public class Def
        {
            public string Id = "";
            public string From = "";  // the place it is taken at (a job point's name)
            public string To = "";    // the place it is handed over at
            public long Pay;
            public double Xp;
            public double Hours;      // in-game hours allowed
            public double WeightKg;

            public Def()
            {
            }

            public Def(string id, string from, string to, long pay, double xp, double hours, double weightKg)
            {
                Id = id ?? "";
                From = from ?? "";
                To = to ?? "";
                Pay = pay;
                Xp = xp;
                Hours = hours;
                WeightKg = weightKg;
            }

            public Def Clone() => (Def)MemberwiseClone();
        }

        // Whether a definition can be played: an id, two different places, pay and xp >= 0, hours > 0,
        // weight >= 0 (and none of them NaN).
        public static bool Valid(Def d) =>
            d != null && !string.IsNullOrEmpty(d.Id) && !string.IsNullOrEmpty(d.From) && !string.IsNullOrEmpty(d.To) && d.From != d.To && d.Pay >= 0
            && WowMath.IsFinite(d.Xp) && d.Xp >= 0.0 && WowMath.IsFinite(d.Hours) && d.Hours > 0.0 && WowMath.IsFinite(d.WeightKg) && d.WeightKg >= 0.0;

        // The job `point` offers a character today: its jobs taken in turn by the day and how many it
        // has done today (null: none start here).
        public static Def Offer(IList<Def> all, string point, int day, int doneToday)
        {
            var here = new List<Def>();
            foreach (Def d in all)
            {
                if (d.From == point && Valid(d))
                {
                    here.Add(d);
                }
            }
            if (here.Count == 0)
            {
                return null;
            }
            long n = here.Count;
            long i = ((long)day + doneToday) % n;
            if (i < 0)
            {
                i += n;
            }
            return here[(int)i];
        }

        public enum Result
        {
            None,       // nothing happened
            Taken,      // the parcel is carried
            Busy,       // one parcel at a time
            DoneToday,  // the day's jobs are done
            Delivered,  // handed over in time: pay it
            Expired,    // too late: cancelled
            Lost,       // the parcel is gone (a death)
        }

        public class Outcome
        {
            public Result R = Result.None;
            public string Key = "";       // the toast
            public string Instance = "";  // the run's id (pay it under this one)
            public string Place = "";     // where it goes
            public long Pay;
            public double Xp;
            public double Hours;          // given on taking
            public int Day = -1;          // delivered: the in-game day and which of its deliveries (0 ..)
            public int Slot = -1;
        }

        // The id a delivery is paid under: the character, the day and which of the day's deliveries
        // it is. The same on every server, so the day's limit holds across them.
        public static string PayId(string characterId, int day, int slot) =>
            "job:" + WowMath.HashString(characterId + ":" + day.ToString(CultureInfo.InvariantCulture) + ":" + slot.ToString(CultureInfo.InvariantCulture)).ToString("x16");

        // One character's job: what it carries, until when, and its day's count.
        public class Run
        {
            string _jobId = "";
            string _dest = "";
            string _inst = "";
            double _until;
            long _pay;
            double _xp;
            double _kg;
            int _doneDay = -1;
            int _done;

            public bool Active() => _jobId.Length != 0;
            public string Job() => _jobId;
            public string To() => _dest;
            public string Instance() => _inst;
            public double Deadline() => _until;
            public double Weight() => _kg;
            public int DoneOn(int day) => day == _doneDay ? _done : 0;

            // Takes `d` at `now` (absolute in-game hours; `day` the in-game day), its id `instance`
            // (unique: the caller names it). The parcel's weight goes on `c`.
            public Outcome Take(Character c, Def d, double now, int day, string instance, Balance b)
            {
                var o = new Outcome();
                if (Active())
                {
                    o.R = Result.Busy;
                    o.Key = "toast.job_busy";
                    return o;
                }
                if (!Valid(d) || string.IsNullOrEmpty(instance) || !WowMath.IsFinite(now))
                {
                    return o;
                }
                if (DoneOn(day) >= (int)b.JobsPerDay)
                {
                    o.R = Result.DoneToday;
                    o.Key = "toast.job_none_today";
                    return o;
                }
                _jobId = d.Id;
                _dest = d.To;
                _inst = instance;
                _until = now + d.Hours;
                _pay = d.Pay;
                _xp = d.Xp;
                _kg = d.WeightKg;
                c.JobKg += _kg;
                o.R = Result.Taken;
                o.Key = "toast.job_taken";
                o.Instance = _inst;
                o.Place = _dest;
                o.Pay = _pay;
                o.Xp = _xp;
                o.Hours = d.Hours;
                return o;
            }

            // At `point` at `now`: handed over if it is the place and in time.
            public Outcome Deliver(Character c, string point, double now, int day)
            {
                Outcome o = Check(c, now);
                if (o.R != Result.None || !Active() || point != _dest)
                {
                    return o;
                }
                o.R = Result.Delivered;
                o.Key = "toast.job_paid";
                o.Instance = _inst;
                o.Place = _dest;
                o.Pay = _pay;
                o.Xp = _xp;
                if (_doneDay != day)
                {
                    _doneDay = day;
                    _done = 0;
                }
                o.Day = day;
                o.Slot = _done;
                ++_done;
                Clear(c);
                return o;
            }

            // Each tick: cancelled once `now` passes the deadline.
            public Outcome Check(Character c, double now)
            {
                var o = new Outcome();
                if (Active() && !(now <= _until))
                {
                    o.R = Result.Expired;
                    o.Key = "toast.job_expired";
                    o.Instance = _inst;
                    o.Place = _dest;
                    Clear(c);
                }
                return o;
            }

            // The body died: the parcel is lost.
            public Outcome Lose(Character c)
            {
                var o = new Outcome();
                if (Active())
                {
                    o.R = Result.Lost;
                    o.Key = "toast.job_lost";
                    o.Instance = _inst;
                    o.Place = _dest;
                    Clear(c);
                }
                return o;
            }

            // Everything of it, to save with the character and restore on another server.
            public class Saved
            {
                public string JobId = "";
                public string Dest = "";
                public string Inst = "";
                public double Until;
                public long Pay;
                public double Xp;
                public double Kg;
                public int DoneDay = -1;
                public int Done;

                public Saved Clone() => (Saved)MemberwiseClone();
            }

            public Saved Save() => new Saved
            {
                JobId = _jobId, Dest = _dest, Inst = _inst, Until = _until, Pay = _pay, Xp = _xp, Kg = _kg, DoneDay = _doneDay, Done = _done,
            };

            // (A parcel's weight goes back on the load by the caller: Character.JobKg.)
            public void Restore(Saved s)
            {
                _jobId = s.JobId ?? "";
                _dest = s.Dest ?? "";
                _inst = s.Inst ?? "";
                _until = s.Until;
                _pay = s.Pay;
                _xp = s.Xp;
                _kg = s.Kg;
                _doneDay = s.DoneDay;
                _done = s.Done;
            }

            void Clear(Character c)
            {
                c.JobKg = Math.Max(0.0, c.JobKg - _kg);
                _jobId = "";
                _dest = "";
                _inst = "";
                _until = 0.0;
                _pay = 0;
                _xp = 0.0;
                _kg = 0.0;
            }
        }
    }
}
