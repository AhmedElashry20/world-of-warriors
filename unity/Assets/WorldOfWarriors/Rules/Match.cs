// World of Warriors: match rules (team match, the combat operation's shrinking circle, Domination,
// Hardpoint), the Unreal rules' WowMatch.h/.cpp (itself the Godot test bed's core/match). All
// decided by the server; clients only draw what it sends. Plain C#.
using System;
using System.Collections.Generic;

namespace Wow
{
    // A mode's numbers (a ScriptableObject in Unity): data/modes/tdm.tres's values.
    public class MatchRules
    {
        public int TeamSize = 4;
        public int ScoreLimit = 30;
        public double TimeLimit = 480.0;
        public double Warmup = 5.0;
        public double Results = 10.0;
        public double RespawnTime = 3.0;
        public bool FriendlyFire;

        public MatchRules Clone() => (MatchRules)MemberwiseClone();
    }

    public struct Rect
    {
        public double X;
        public double Y;
        public double W;
        public double H;

        public Rect(double x, double y, double w, double h)
        {
            X = x;
            Y = y;
            W = w;
            H = h;
        }

        public Vec2 Center() => new Vec2(X + W * 0.5, Y + H * 0.5);
        public Vec2 End() => new Vec2(X + W, Y + H);

        public bool Has(Vec2 p, double grow = 0.0) =>
            p.X >= X - grow && p.X <= X + W + grow && p.Y >= Y - grow && p.Y <= Y + H + grow;

        // The area the modes use when none is given.
        public static Rect Default => new Rect(-180, -180, 360, 360);
    }

    // Two teams, who is on which (players positive ids, bots negative), score, clock and phase.
    public class TeamMatch
    {
        public enum Phase { Warmup, Playing, Results }

        public const int Teams = 2;
        public const int Draw = -1;
        public const int KillPoints = 100;
        public const int HeadBonus = 50;
        public const int CapturePoints = 150;
        public const int TagPoints = 50;
        public const int HoldPoints = 5;
        public const int WinXp = 50;
        public const int DrawXp = 25;
        public const int LossXp = 15;

        public class Stats
        {
            public int Kills;
            public int Deaths;
            public int Score;
        }

        public class BotChange
        {
            public List<int> Added = new List<int>();
            public List<int> Removed = new List<int>();
        }

        public MatchRules Rules;
        public Phase CurrentPhase = Phase.Warmup;
        public double Clock;
        public int[] Scores = { 0, 0 };
        // (Ordered by id, as the C++ std::map.)
        public SortedDictionary<int, int> TeamOf = new SortedDictionary<int, int>();
        public SortedDictionary<int, Stats> PlayerStats = new SortedDictionary<int, Stats>();
        public int Winner = Draw;
        public bool KillsScore = true;
        public int ScoreLimitOverride;
        public int Round = 1;

        public TeamMatch(MatchRules r = null)
        {
            Rules = r != null ? r.Clone() : new MatchRules();
            Clock = Rules.Warmup;
        }

        public int Limit() => ScoreLimitOverride > 0 ? ScoreLimitOverride : Rules.ScoreLimit;

        public int Count(int team, bool humansOnly = false)
        {
            int n = 0;
            foreach (var kv in TeamOf)
            {
                if (kv.Value == team && (!humansOnly || kv.Key > 0))
                {
                    ++n;
                }
            }
            return n;
        }

        public int Join(int id)
        {
            if (TeamOf.TryGetValue(id, out int had))
            {
                return had;
            }
            int h0 = Count(0, true);
            int h1 = Count(1, true);
            int team = h0 < h1 || (h0 == h1 && Count(0) <= Count(1)) ? 0 : 1;
            TeamOf[id] = team;
            PlayerStats[id] = new Stats();
            return team;
        }

        public void Leave(int id)
        {
            TeamOf.Remove(id);
            PlayerStats.Remove(id);
        }

        int ABot(int team, List<int> skip)
        {
            foreach (var kv in TeamOf)
            {
                if (kv.Key < 0 && kv.Value == team && !skip.Contains(kv.Key))
                {
                    return kv.Key;
                }
            }
            return 0;
        }

        public BotChange BalanceBots(int nextBotId)
        {
            var change = new BotChange();
            var addTeams = new List<int>();
            for (int team = 0; team < Teams; ++team)
            {
                int have = Count(team);
                while (have > Rules.TeamSize)
                {
                    int bot = ABot(team, change.Removed);
                    if (bot == 0)
                    {
                        break;
                    }
                    change.Removed.Add(bot);
                    --have;
                }
                while (have < Rules.TeamSize)
                {
                    addTeams.Add(team);
                    ++have;
                }
            }
            int id = nextBotId;
            foreach (int team in addTeams)
            {
                while (TeamOf.ContainsKey(id))
                {
                    --id;
                }
                TeamOf[id] = team;
                PlayerStats[id] = new Stats();
                change.Added.Add(id);
                --id;
            }
            foreach (int bot in change.Removed)
            {
                Leave(bot);
            }
            return change;
        }

        public int TeamFor(int id) => TeamOf.TryGetValue(id, out int t) ? t : -1;

        public bool Enemies(int a, int b) => TeamFor(a) != TeamFor(b) && TeamFor(a) >= 0 && TeamFor(b) >= 0;

        public bool CanDamage(int shooter, int victim) =>
            CurrentPhase == Phase.Playing && (Rules.FriendlyFire || Enemies(shooter, victim) || shooter == victim);

        public static int MatchXp(int score, int winnerTeam, int team)
        {
            int bonus = winnerTeam == Draw ? DrawXp : (winnerTeam == team ? WinXp : LossXp);
            return Math.Max(score, 0) / 10 + bonus;
        }

        public void AddScore(int id, int points)
        {
            if (CurrentPhase == Phase.Playing && PlayerStats.TryGetValue(id, out Stats s))
            {
                s.Score += points;
            }
        }

        public bool OnKill(int killer, int victim, bool head = false)
        {
            if (CurrentPhase != Phase.Playing)
            {
                return false;
            }
            if (PlayerStats.TryGetValue(victim, out Stats v))
            {
                ++v.Deaths;
            }
            if (Enemies(killer, victim))
            {
                if (!PlayerStats.TryGetValue(killer, out Stats k))
                {
                    k = new Stats();
                    PlayerStats[killer] = k;
                }
                ++k.Kills;
                AddScore(killer, KillPoints + (head ? HeadBonus : 0));
                if (!KillsScore)
                {
                    return false;
                }
                int t = TeamFor(killer);
                ++Scores[t];
                if (Scores[t] >= Limit())
                {
                    Finish();
                    return true;
                }
            }
            return false;
        }

        // The phase that just started, or -1.
        public int Tick(double dt)
        {
            Clock -= dt;
            if (Clock > 0.0)
            {
                return -1;
            }
            switch (CurrentPhase)
            {
                case Phase.Warmup:
                    CurrentPhase = Phase.Playing;
                    Clock = Rules.TimeLimit;
                    break;
                case Phase.Playing:
                    Finish();
                    break;
                case Phase.Results:
                    Restart();
                    break;
            }
            return (int)CurrentPhase;
        }

        public void EndRound(int team)
        {
            if (CurrentPhase != Phase.Playing)
            {
                return;
            }
            CurrentPhase = Phase.Results;
            Clock = Rules.Results;
            Winner = team;
        }

        public bool AddPoints(int[] earned)
        {
            if (CurrentPhase != Phase.Playing)
            {
                return false;
            }
            Scores[0] += earned[0];
            Scores[1] += earned[1];
            if (Scores[0] >= Limit() || Scores[1] >= Limit())
            {
                Finish();
                return true;
            }
            return false;
        }

        void Finish()
        {
            CurrentPhase = Phase.Results;
            Clock = Rules.Results;
            Winner = Scores[0] == Scores[1] ? Draw : (Scores[0] > Scores[1] ? 0 : 1);
        }

        void Restart()
        {
            CurrentPhase = Phase.Warmup;
            Clock = Rules.Warmup;
            Scores = new[] { 0, 0 };
            Winner = Draw;
            ++Round;
            foreach (int id in new List<int>(PlayerStats.Keys))
            {
                PlayerStats[id] = new Stats();
            }
        }
    }

    // The combat operation's safe circle (PUBG): waits, shows the next, closes; hurts outside.
    public class ShrinkingZone
    {
        public enum State { Waiting, Shrinking, Done }

        public struct PhaseSpec
        {
            public double Wait;
            public double Close;
            public double Share;
            public double DamagePerSecond;

            public PhaseSpec(double wait, double close, double share, double damagePerSecond)
            {
                Wait = wait;
                Close = close;
                Share = share;
                DamagePerSecond = damagePerSecond;
            }
        }

        public static readonly PhaseSpec[] Phases =
        {
            new PhaseSpec(40.0, 30.0, 0.6, 2.0),
            new PhaseSpec(30.0, 25.0, 0.6, 4.0),
            new PhaseSpec(25.0, 20.0, 0.55, 6.0),
            new PhaseSpec(20.0, 15.0, 0.5, 9.0),
            new PhaseSpec(15.0, 15.0, 0.0, 14.0),
        };

        public State CurrentState = State.Waiting;
        public int PhaseIndex;
        public double Clock;
        public Vec2 Centre;
        public double Radius;
        public Vec2 NextCentre;
        public double NextRadius;

        Rect _area;
        WowRandom _rng;
        Vec2 _fromCentre;
        double _fromRadius;

        public ShrinkingZone() : this(Rect.Default, 1)
        {
        }

        public ShrinkingZone(Rect area, ulong seed = 1)
        {
            _area = area;
            _rng = new WowRandom(WowMath.Mix(seed));
            Centre = _area.Center();
            Radius = Hypot(_area.W, _area.H) * 0.5;
            _fromCentre = Centre;
            _fromRadius = Radius;
            Clock = Phases[0].Wait;
            PickNext();
        }

        static double Hypot(double a, double b) => Math.Sqrt(a * a + b * b);

        public bool Contains(Vec2 p) => (p - Centre).Length() <= Radius;

        public void Tick(double dt)
        {
            if (CurrentState == State.Done)
            {
                return;
            }
            Clock -= dt;
            PhaseSpec p = Phases[PhaseIndex];
            if (CurrentState == State.Shrinking)
            {
                double t = WowMath.Clamp(1.0 - Clock / p.Close, 0.0, 1.0);
                Centre = _fromCentre + (NextCentre - _fromCentre) * t;
                Radius = WowMath.Lerp(_fromRadius, NextRadius, t);
            }
            if (Clock > 0.0)
            {
                return;
            }
            if (CurrentState == State.Waiting)
            {
                CurrentState = State.Shrinking;
                Clock = p.Close;
                _fromCentre = Centre;
                _fromRadius = Radius;
                return;
            }
            // Closed: the next phase waits, or it is over.
            Centre = NextCentre;
            Radius = NextRadius;
            ++PhaseIndex;
            if (PhaseIndex >= Phases.Length)
            {
                CurrentState = State.Done;
                Clock = 0.0;
                return;
            }
            CurrentState = State.Waiting;
            Clock = Phases[PhaseIndex].Wait;
            PickNext();
        }

        public double DamagePerSecond() => Phases[Math.Min(PhaseIndex, Phases.Length - 1)].DamagePerSecond;

        void PickNext()
        {
            NextRadius = Radius * Phases[PhaseIndex].Share;
            double room = Math.Max(Radius - NextRadius, 0.0);
            double a = _rng.Unit() * WowMath.Tau;
            double r = room * Math.Sqrt(_rng.Unit());
            Vec2 c = Centre + new Vec2(Math.Cos(a), Math.Sin(a)) * r;
            double inset = Math.Min(NextRadius, _area.W * 0.5);
            c.X = WowMath.Clamp(c.X, _area.X + inset, _area.X + _area.W - inset);
            c.Y = WowMath.Clamp(c.Y, _area.Y + inset, _area.Y + _area.H - inset);
            // Clamping into the area must not push it out of the current circle.
            Vec2 d = c - Centre;
            double l = d.Length();
            if (l > room && l > 0.0)
            {
                c = Centre + d * (room / l);
            }
            NextCentre = c;
        }
    }

    // Call of Duty's Domination: three flags; standing alone at one takes it; held flags earn points.
    public class Domination
    {
        public const double Radius = 6.0;
        public const double CaptureTime = 8.0;
        public const double PointsPerSecond = 1.0 / 3.0;

        public class Flag
        {
            public Vec2 Position;
            public int Owner = -1;   // -1 nobody, 0, 1
            public double Progress;  // -1 team 0 .. +1 team 1
        }

        public List<Flag> Flags = new List<Flag>();
        readonly double[] _points = { 0.0, 0.0 };

        public Domination() : this(Rect.Default)
        {
        }

        public Domination(Rect area)
        {
            bool longX = area.W >= area.H;
            Vec2 c = area.Center();
            foreach (double f in new[] { 0.2, 0.5, 0.8 })
            {
                Vec2 p = longX ? new Vec2(area.X + area.W * f, c.Y) : new Vec2(c.X, area.Y + area.H * f);
                Flags.Add(new Flag { Position = p, Owner = -1, Progress = 0.0 });
            }
        }

        // atFlags[i] = {count of team 0, count of team 1} at flag i. Whole points earned this tick.
        public int[] Tick(double dt, IList<int[]> atFlags)
        {
            for (int i = 0; i < Flags.Count && i < atFlags.Count; ++i)
            {
                int n0 = atFlags[i][0];
                int n1 = atFlags[i][1];
                Flag f = Flags[i];
                if ((n0 > 0) != (n1 > 0))
                {
                    double dir = n0 > 0 ? -1.0 : 1.0;
                    double rate = dt / CaptureTime * Math.Min((double)Math.Max(n0, n1), 2.0);
                    f.Progress = WowMath.Clamp(f.Progress + dir * rate, -1.0, 1.0);
                    if (f.Progress <= -1.0)
                    {
                        f.Owner = 0;
                    }
                    else if (f.Progress >= 1.0)
                    {
                        f.Owner = 1;
                    }
                    else if ((f.Owner == 0 && f.Progress > 0.0) || (f.Owner == 1 && f.Progress < 0.0))
                    {
                        // Pulled past the middle: no longer anyone's.
                        f.Owner = -1;
                    }
                }
            }
            var earned = new[] { 0, 0 };
            for (int t = 0; t < 2; ++t)
            {
                foreach (Flag f in Flags)
                {
                    if (f.Owner == t)
                    {
                        _points[t] += PointsPerSecond * dt;
                    }
                }
                earned[t] = (int)Math.Floor(_points[t]);
                _points[t] -= earned[t];
            }
            return earned;
        }
    }

    // Call of Duty's Hardpoint: one zone moving every RotateTime; one team alone in it earns.
    public class Hardpoint
    {
        public const double Radius = 7.0;
        public const double RotateTime = 60.0;
        public const double PointsPerSecond = 1.0;
        public const int Nobody = -1;
        public const int Contested = 2;

        public List<Vec2> Places = new List<Vec2>();
        public int Index;
        public double Clock = RotateTime;
        public int Holder = Nobody;
        double[] _points = { 0.0, 0.0 };

        public Hardpoint() : this(Rect.Default)
        {
        }

        public Hardpoint(Rect area)
        {
            bool longX = area.W >= area.H;
            foreach (Vec2 f in new[] { new Vec2(0.5, 0.5), new Vec2(0.25, 0.35), new Vec2(0.75, 0.65), new Vec2(0.45, 0.72) })
            {
                double along = longX ? f.X : f.Y;
                double across = longX ? f.Y : f.X;
                Vec2 k = longX ? new Vec2(along, across) : new Vec2(across, along);
                Places.Add(new Vec2(area.X + area.W * k.X, area.Y + area.H * k.Y));
            }
        }

        public Vec2 Position() => Places.Count == 0 ? new Vec2() : Places[Index];

        public Vec2 NextPosition() => Places.Count == 0 ? new Vec2() : Places[(Index + 1) % Places.Count];

        public int[] Tick(double dt, int n0, int n1)
        {
            Clock -= dt;
            if (Clock <= 0.0)
            {
                Index = (Index + 1) % Math.Max(Places.Count, 1);
                Clock += RotateTime;
                _points = new[] { 0.0, 0.0 };
            }
            Holder = n0 > 0 && n1 > 0 ? Contested : (n0 > 0 ? 0 : (n1 > 0 ? 1 : Nobody));
            var earned = new[] { 0, 0 };
            if (Holder == 0 || Holder == 1)
            {
                _points[Holder] += PointsPerSecond * dt;
                earned[Holder] = (int)Math.Floor(_points[Holder]);
                _points[Holder] -= earned[Holder];
            }
            return earned;
        }
    }

    // Where a bot goes when nothing else is going on, in the objective modes (the brain's patrol).
    public static class Objective
    {
        // Hardpoint: the zone; in its last `HardpointSoon` seconds, the next one (to be there first).
        public const double HardpointSoon = 10.0;

        // Domination: the nearest flag its team does not hold; all held: the nearest one being
        // taken back (progress against it), else the nearest.
        public static Vec2 ForDomination(Domination d, int team, Vec2 me)
        {
            Domination.Flag best = null;
            int bestRank = 3;
            double bestD = 1e300;
            // Against `team`: progress towards the other side (-1 is team 0's, +1 team 1's).
            double toward = team == 0 ? -1.0 : 1.0;
            foreach (Domination.Flag f in d.Flags)
            {
                int rank = f.Owner != team ? 0 : (f.Progress * toward < 1.0 - 1e-9 ? 1 : 2);
                double dist = (f.Position - me).Length();
                if (rank < bestRank || (rank == bestRank && dist < bestD))
                {
                    best = f;
                    bestRank = rank;
                    bestD = dist;
                }
            }
            return best != null ? best.Position : me;
        }

        public static Vec2 ForHardpoint(Hardpoint h) => h.Clock <= HardpointSoon ? h.NextPosition() : h.Position();

        // A place to stand inside a circle of `radius` round `centre`, spread by `id` (bots do not
        // stack on one spot), within 60% of the radius.
        public static Vec2 SpotIn(Vec2 centre, double radius, int id)
        {
            // The golden angle and a square-root radius: evenly spread, the same spot for the same id.
            uint k = unchecked((uint)id) % 16u;
            double angle = k * 2.399963229728653;
            double r = radius * 0.6 * Math.Sqrt((k + 0.5) / 16.0);
            return new Vec2(centre.X + Math.Cos(angle) * r, centre.Y + Math.Sin(angle) * r);
        }
    }
}
