// World of Warriors: what a Life character carries between servers that is not money or items (those
// are the backend's ledger): its body's state, its gear, the day's takes, its parcel and the day's
// counts; the Unreal rules' Wow::LifeSave (WowLifeState.h/.cpp), plain C#. Written as text (Write)
// the backend keeps as it is (backend schema 9), read back on whichever server the character joins
// next (Read).
// Format: version 1, one "key=value" per line (unknown keys are ignored, for later versions to add
// to); lists "a,b"; a day's take "source@day"; a gun "id/ammo/reserve". Ids must be plain (letters,
// digits, '.', '_', '-', ':'): Write leaves out what is not (a gun, a job, a take), so what it writes
// always reads back; a damaged text, another version or a number out of range is refused whole.
// Numbers are written and read in the C locale (the game server's), as the C++ writes them (%.17g).
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Wow
{
    public static class LifeSave
    {
        public class State
        {
            public double Health;
            public double Fatigue;
            public double Hunger;
            public double Thirst;
            public double FlaskMl;
            public double Vest;
            public double Helmet;
            // Wounds (optional keys: a text without them reads as none).
            public double BleedRate;
            public bool LegWound;
            public bool ArmWound;
            public bool HasKit;
            public Loadout.Kit Kit = new Loadout.Kit();
            public SortedDictionary<string, int> Daily = new SortedDictionary<string, int>(StringComparer.Ordinal);  // source -> day last taken
            public List<string> TakenToday = new List<string>();
            public int TakenDay = -1;
            public Jobs.Run.Saved Job = new Jobs.Run.Saved();
            public Escort.Run.Counts Escorts = new Escort.Run.Counts();
            // A mission from a Living World conversation (optional key "living": a text without it
            // reads as none). Its one-sentence brief is not kept (the HUD shows the kind and the place).
            public bool HasLiving;
            public Living.Run.Saved Living = new Living.Run.Saved();

            // A copy of its own (the C++ State is copied by value).
            public State Clone()
            {
                var s = (State)MemberwiseClone();
                s.Kit = Kit.Clone();
                s.Daily = new SortedDictionary<string, int>(Daily, StringComparer.Ordinal);
                s.TakenToday = new List<string>(TakenToday);
                s.Job = Job.Clone();
                s.Escorts = Escorts.Clone();
                s.Living = Living.Clone();
                return s;
            }
        }

        const int Version = 1;

        static readonly CultureInfo C = CultureInfo.InvariantCulture;

        static string I(long v) => v.ToString(C);

        // As the C++'s "%.17g" (never NaN, never below zero: what Read takes).
        static string Num(double v)
        {
            if (!WowMath.IsFinite(v) || v < 0.0)
            {
                v = 0.0;
            }
            return v.ToString("G17", C).Replace('E', 'e');
        }

        static bool ToDouble(string s, double lo, double hi, out double v)
        {
            v = 0.0;
            if (string.IsNullOrEmpty(s) || s.Length > 32 || !WowMath.ParseDouble(s, out double d) || !WowMath.IsFinite(d) || d < lo || d > hi)
            {
                return false;
            }
            v = d;
            return true;
        }

        // strtoll in base 10 over the whole string (leading white space and a sign allowed).
        static bool ToLong(string s, long lo, long hi, out long v)
        {
            v = 0;
            if (string.IsNullOrEmpty(s) || s.Length > 20 || char.IsWhiteSpace(s[s.Length - 1])
                || !long.TryParse(s, NumberStyles.AllowLeadingWhite | NumberStyles.AllowLeadingSign, C, out long n) || n < lo || n > hi)
            {
                return false;
            }
            v = n;
            return true;
        }

        static bool ToInt(string s, int lo, int hi, out int v)
        {
            v = 0;
            if (!ToLong(s, lo, hi, out long n))
            {
                return false;
            }
            v = (int)n;
            return true;
        }

        static List<string> Split(string s, char by)
        {
            var o = new List<string>();
            if (string.IsNullOrEmpty(s))
            {
                return o;
            }
            o.AddRange(s.Split(by));
            return o;
        }

        static int Clamp(int v, int hi) => v < 0 ? 0 : (v > hi ? hi : v);

        // "id/ammo/reserve" (id empty: no gun; an id that is not plain is written as none).
        static string GunText(Loadout.Kit.Gun g)
        {
            if (string.IsNullOrEmpty(g.Id) || !PlainId(g.Id))
            {
                return "/0/0";
            }
            return g.Id + "/" + I(Clamp(g.Ammo, 1000)) + "/" + I(Clamp(g.Reserve, 10000));
        }

        static bool ReadGun(string s, Loadout.Kit.Gun g)
        {
            List<string> p = Split(s, '/');
            if (p.Count != 3 || (p[0].Length != 0 && !PlainId(p[0])) || !ToInt(p[1], 0, 1000, out int ammo) || !ToInt(p[2], 0, 10000, out int reserve))
            {
                return false;
            }
            g.Id = p[0];
            g.Ammo = ammo;
            g.Reserve = reserve;
            return true;
        }

        // Whether `id` is a plain id (1..64 of letters, digits, '.', '_', '-', ':').
        public static bool PlainId(string id)
        {
            if (string.IsNullOrEmpty(id) || id.Length > 64)
            {
                return false;
            }
            foreach (char c in id)
            {
                bool ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-' || c == ':';
                if (!ok)
                {
                    return false;
                }
            }
            return true;
        }

        public static string Write(State s)
        {
            var o = new StringBuilder();
            o.Append("v=").Append(I(Version)).Append('\n');
            o.Append("health=").Append(Num(s.Health)).Append("\nfatigue=").Append(Num(s.Fatigue)).Append("\nhunger=").Append(Num(s.Hunger))
                .Append("\nthirst=").Append(Num(s.Thirst)).Append("\nflask=").Append(Num(s.FlaskMl)).Append("\nvest=").Append(Num(s.Vest))
                .Append("\nhelmet=").Append(Num(s.Helmet)).Append('\n');
            o.Append("bleed=").Append(Num(s.BleedRate)).Append("\nleg=").Append(s.LegWound ? "1" : "0").Append("\narm=").Append(s.ArmWound ? "1" : "0").Append('\n');
            if (s.HasKit)
            {
                Loadout.Kit k = s.Kit;
                o.Append("kit=").Append(GunText(k.Primary)).Append(',').Append(GunText(k.Pistol)).Append(',').Append(GunText(k.Primary2)).Append(',')
                    .Append(I(Clamp(k.Slot, 3))).Append(',').Append(I(Clamp(k.Grenades, 20))).Append(',').Append(I(Clamp(k.Smokes, 20))).Append(',')
                    .Append(I(Clamp(k.Flashes, 20))).Append(',').Append(I(Clamp(k.Bandages, 50))).Append(',').Append(I(Clamp(k.Kits, 50))).Append('\n');
            }
            o.Append("daily=");
            bool first = true;
            foreach (var kv in s.Daily)
            {
                if (PlainId(kv.Key))
                {
                    o.Append(first ? "" : ",").Append(kv.Key).Append('@').Append(I(kv.Value));
                    first = false;
                }
            }
            o.Append("\ntaken_day=").Append(I(s.TakenDay)).Append("\ntaken=");
            first = true;
            foreach (string t in s.TakenToday)
            {
                if (PlainId(t))
                {
                    o.Append(first ? "" : ",").Append(t);
                    first = false;
                }
            }
            // A job whose ids are not plain is left out whole (it would not read back).
            Jobs.Run.Saved job = s.Job;
            bool hasJob = !string.IsNullOrEmpty(job.JobId) && PlainId(job.JobId) && PlainId(job.Dest) && (string.IsNullOrEmpty(job.Inst) || PlainId(job.Inst));
            Jobs.Run.Saved j = hasJob ? job.Clone() : new Jobs.Run.Saved();
            j.DoneDay = job.DoneDay;
            j.Done = job.Done < 0 ? 0 : (job.Done > 1000 ? 1000 : job.Done);
            o.Append("\njob=").Append(j.JobId).Append(',').Append(j.Dest).Append(',').Append(j.Inst).Append(',').Append(Num(j.Until)).Append(',')
                .Append(I(j.Pay)).Append(',').Append(Num(j.Xp)).Append(',').Append(Num(j.Kg)).Append(',').Append(I(j.DoneDay)).Append(',').Append(I(j.Done))
                .Append('\n');
            Escort.Run.Counts e = s.Escorts;
            o.Append("escorts=").Append(I(e.DoneDay)).Append(',').Append(I(e.Done)).Append(',').Append(I(e.StartDay)).Append(',').Append(I(e.Starts)).Append('\n');
            // A Living World mission, whole or not at all (ids plain, the card one the game can play):
            // "living" its id, person, money, xp, deadline, step, parcel, count; "living_steps" the
            // steps, ';' between them, '|' between a step's fields (kind, from, to, escort, animal,
            // place, person, count).
            Living.Card l = s.Living.Mission;
            bool plain = s.HasLiving && Wow.Living.Valid(l) && PlainId(l.Id) && PlainId(l.Npc);
            var steps = new StringBuilder();
            for (int i = 0; plain && i < l.Steps.Count; ++i)
            {
                Living.Step t = l.Steps[i];
                foreach (string f in new[] { t.From, t.To, t.Escort, t.Animal, t.Place, t.Npc })
                {
                    plain = plain && (string.IsNullOrEmpty(f) || PlainId(f));
                }
                steps.Append(i != 0 ? ";" : "").Append(Wow.Living.KindKey(t.K)).Append('|').Append(t.From).Append('|').Append(t.To).Append('|')
                    .Append(t.Escort).Append('|').Append(t.Animal).Append('|').Append(t.Place).Append('|').Append(t.Npc).Append('|').Append(I(t.Count));
            }
            if (plain)
            {
                o.Append("living=").Append(l.Id).Append(',').Append(l.Npc).Append(',').Append(I(l.Money)).Append(',').Append(Num(l.Xp)).Append(',')
                    .Append(Num(s.Living.Until)).Append(',').Append(I(s.Living.Index)).Append(',').Append(s.Living.Picked ? "1" : "0").Append(',')
                    .Append(I(s.Living.Count)).Append('\n');
                o.Append("living_steps=").Append(steps).Append('\n');
            }
            return o.ToString();
        }

        // False (and `result` untouched) when the text is damaged, of another version, or out of range.
        public static bool Read(string text, ref State result)
        {
            if (text == null || text.Length > 16384)
            {
                return false;
            }
            var lines = new Dictionary<string, string>(StringComparer.Ordinal);
            foreach (string l in Split(text, '\n'))
            {
                if (l.Length == 0)
                {
                    continue;
                }
                int eq = l.IndexOf('=');
                if (eq < 0 || lines.ContainsKey(l.Substring(0, eq)))
                {
                    return false;
                }
                lines[l.Substring(0, eq)] = l.Substring(eq + 1);
            }
            bool Get(string key, out string value) => lines.TryGetValue(key, out value);

            if (!Get("v", out string v) || !ToInt(v, 1, 1000, out int ver) || ver != Version)
            {
                return false;
            }
            var s = new State();
            if (!Get("health", out v) || !ToDouble(v, 0.0, 100000.0, out s.Health)
                || !Get("fatigue", out v) || !ToDouble(v, 0.0, 100000.0, out s.Fatigue)
                || !Get("hunger", out v) || !ToDouble(v, 0.0, 100000.0, out s.Hunger)
                || !Get("thirst", out v) || !ToDouble(v, 0.0, 100000.0, out s.Thirst)
                || !Get("flask", out v) || !ToDouble(v, 0.0, 100000.0, out s.FlaskMl)
                || !Get("vest", out v) || !ToDouble(v, 0.0, 100000.0, out s.Vest)
                || !Get("helmet", out v) || !ToDouble(v, 0.0, 100000.0, out s.Helmet))
            {
                return false;
            }
            // Wounds: optional (an older text has none); present, they must read.
            if (Get("bleed", out v) && !ToDouble(v, 0.0, 100.0, out s.BleedRate))
            {
                return false;
            }
            int flag;
            if (Get("leg", out v))
            {
                if (!ToInt(v, 0, 1, out flag))
                {
                    return false;
                }
                s.LegWound = flag == 1;
            }
            if (Get("arm", out v))
            {
                if (!ToInt(v, 0, 1, out flag))
                {
                    return false;
                }
                s.ArmWound = flag == 1;
            }
            if (Get("kit", out v))
            {
                List<string> p = Split(v, ',');
                Loadout.Kit k = s.Kit;
                if (p.Count != 9 || !ReadGun(p[0], k.Primary) || !ReadGun(p[1], k.Pistol) || !ReadGun(p[2], k.Primary2) || !ToInt(p[3], 0, 3, out k.Slot)
                    || !ToInt(p[4], 0, 20, out k.Grenades) || !ToInt(p[5], 0, 20, out k.Smokes) || !ToInt(p[6], 0, 20, out k.Flashes)
                    || !ToInt(p[7], 0, 50, out k.Bandages) || !ToInt(p[8], 0, 50, out k.Kits))
                {
                    return false;
                }
                s.HasKit = true;
            }
            if (!Get("daily", out v))
            {
                return false;
            }
            foreach (string d in Split(v, ','))
            {
                int at = d.LastIndexOf('@');
                if (at < 0 || !PlainId(d.Substring(0, at)) || !ToInt(d.Substring(at + 1), -1000000, 1000000, out int day))
                {
                    return false;
                }
                s.Daily[d.Substring(0, at)] = day;
            }
            if (!Get("taken_day", out v) || !ToInt(v, -1, 1000000, out s.TakenDay) || !Get("taken", out v))
            {
                return false;
            }
            foreach (string t in Split(v, ','))
            {
                if (!PlainId(t))
                {
                    return false;
                }
                s.TakenToday.Add(t);
            }
            if (!Get("job", out v))
            {
                return false;
            }
            {
                List<string> p = Split(v, ',');
                Jobs.Run.Saved j = s.Job;
                if (p.Count != 9 || (p[0].Length != 0 && !PlainId(p[0])) || (p[1].Length != 0 && !PlainId(p[1])) || (p[2].Length != 0 && !PlainId(p[2]))
                    || !ToDouble(p[3], -1e9, 1e9, out j.Until) || !ToLong(p[4], 0L, 1000000000L, out long pay) || !ToDouble(p[5], 0.0, 100000.0, out j.Xp)
                    || !ToDouble(p[6], 0.0, 1000.0, out j.Kg) || !ToInt(p[7], -1, 1000000, out j.DoneDay) || !ToInt(p[8], 0, 1000, out j.Done))
                {
                    return false;
                }
                j.JobId = p[0];
                j.Dest = p[1];
                j.Inst = p[2];
                j.Pay = pay;
                // A job is whole or none: an id without a place (or the other way) is damage.
                if ((j.JobId.Length == 0) != (j.Dest.Length == 0))
                {
                    return false;
                }
            }
            if (!Get("escorts", out v))
            {
                return false;
            }
            {
                List<string> p = Split(v, ',');
                Escort.Run.Counts e = s.Escorts;
                if (p.Count != 4 || !ToInt(p[0], -1, 1000000, out e.DoneDay) || !ToInt(p[1], 0, 1000, out e.Done) || !ToInt(p[2], -1, 1000000, out e.StartDay)
                    || !ToInt(p[3], 0, 1000, out e.Starts))
                {
                    return false;
                }
            }
            // A Living World mission: optional; present, it must read whole and be playable.
            if (Get("living", out v))
            {
                List<string> p = Split(v, ',');
                Living.Card l = s.Living.Mission;
                if (p.Count != 8 || !PlainId(p[0]) || !PlainId(p[1]) || !ToLong(p[2], 0L, 1000000L, out long money) || !ToDouble(p[3], 0.0, 100000.0, out l.Xp)
                    || !ToDouble(p[4], -1e9, 1e9, out s.Living.Until) || !ToInt(p[5], 0, Wow.Living.MaxSteps - 1, out s.Living.Index)
                    || !ToInt(p[6], 0, 1, out int picked) || !ToInt(p[7], 0, 20, out s.Living.Count) || !Get("living_steps", out string stepsText))
                {
                    return false;
                }
                l.Id = p[0];
                l.Npc = p[1];
                l.Money = money;
                s.Living.Picked = picked == 1;
                foreach (string one in Split(stepsText, ';'))
                {
                    List<string> f = Split(one, '|');
                    if (f.Count != 8)
                    {
                        return false;
                    }
                    for (int i = 1; i < 7; ++i)
                    {
                        if (f[i].Length != 0 && !PlainId(f[i]))
                        {
                            return false;
                        }
                    }
                    var t = new Living.Step
                    {
                        K = Wow.Living.KindOf(f[0]), From = f[1], To = f[2], Escort = f[3], Animal = f[4], Place = f[5], Npc = f[6],
                    };
                    if (!ToInt(f[7], 0, 20, out t.Count))
                    {
                        return false;
                    }
                    l.Steps.Add(t);
                }
                if (!Wow.Living.Valid(l) || s.Living.Index >= l.Steps.Count)
                {
                    return false;
                }
                s.HasLiving = true;
            }
            result = s;
            return true;
        }
    }
}
