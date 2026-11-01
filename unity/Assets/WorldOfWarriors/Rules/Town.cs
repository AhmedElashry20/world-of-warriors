// World of Warriors: townspeople (the test bed's scenes/range/townsfolk.gd, its server rules without
// the city map), the Unreal rules' Wow::Town (WowTown.h/.cpp), plain C#. The server runs their day:
// each walks to a goal (a stall to shop at, a bench to sit on, someone to talk to, a spot on the
// street to look round), does it a while, then picks the next. Walking steers: they speed up and slow
// down gradually, keep their own pace and step around each other and the players. Gunfire nearby
// sends them running to the street spot furthest from it, until it has been quiet a while. They take
// no hits yet. The way between two points comes from a router the game gives (the level's
// navigation); without one they walk straight.
using System;
using System.Collections.Generic;
using System.Linq;

namespace Wow
{
    public static class Town
    {
        public const double Accel = 1.6;          // m/s each second
        public const double Turn = 5.0;
        public const double PersonalSpace = 1.1;  // m
        public const double FearRange = 45.0;     // m from a shot
        public const double FleeSpeed = 3.4;      // m/s
        public const double TalkReach = 25.0;     // m: a free person this near is someone to talk to
        public const int FleeTried = 6;           // running from a shot: the ways to the furthest few spots weighed

        public enum Doing : byte
        {
            Walk,    // on the way (the walk blend)
            Shop,
            Sit,
            Talk,
            Listen,
            Look,
            Wait,
            Idle,
        }

        public struct Spot
        {
            public Vec3 At;
            public double Face;  // the yaw one stands at it with

            public Spot(Vec3 at, double face)
            {
                At = at;
                Face = face;
            }
        }

        // (Never changed once set: a person is given a new one.)
        public class Goal
        {
            public bool Set;
            public Doing Kind = Doing.Idle;
            public Vec3 At;
            public double Face;
            public double Time;
            public int Partner = -1;

            public Goal()
            {
            }

            public Goal(bool set, Doing kind, Vec3 at, double face, double time, int partner)
            {
                Set = set;
                Kind = kind;
                At = at;
                Face = face;
                Time = time;
                Partner = partner;
            }
        }

        public class Person
        {
            public Vec3 Pos;
            public Vec3 Vel;
            public double Yaw;
            public double Pace = 1.2;
            public List<Vec3> Route = new List<Vec3>();
            public Goal G = new Goal();
            public Doing Now = Doing.Walk;
            public double Timer;
            public double Face;
            public int Partner = -1;
            public bool Talking;
            public double Swap;
            public double Fear;
        }

        static Vec3 Flat(Vec3 v) => new Vec3(v.X, 0.0, v.Z);

        static Vec3 MoveToward(Vec3 from, Vec3 to, double delta)
        {
            Vec3 d = to - from;
            double l = d.Length();
            return l <= delta || l < 1e-9 ? to : from + d * (delta / l);
        }

        static Vec3 Away(Vec3 pos, Vec3 from)
        {
            Vec3 d = Flat(pos - from);
            double l = d.Length();
            if (l < 0.01 || l > PersonalSpace)
            {
                return new Vec3();
            }
            return d * ((PersonalSpace - l) * 1.8 / l);
        }

        static double YawOf(Vec3 v) => Math.Atan2(-v.X, -v.Z);

        public class Townsfolk
        {
            readonly List<Vec3> _streets;
            readonly List<Spot> _stalls;
            readonly List<Spot> _benches;
            readonly List<Person> _folk = new List<Person>();
            Func<Vec3, Vec3, List<Vec3>> _route;
            ulong _rng;

            // `count` people on random street spots; the same town from the same seed.
            public Townsfolk(IEnumerable<Vec3> streets, IEnumerable<Spot> stalls, IEnumerable<Spot> benches, int count, ulong seed)
            {
                _streets = streets != null ? new List<Vec3>(streets) : new List<Vec3>();
                _stalls = stalls != null ? new List<Spot>(stalls) : new List<Spot>();
                _benches = benches != null ? new List<Spot>(benches) : new List<Spot>();
                _rng = seed;
                if (_streets.Count == 0)
                {
                    return;
                }
                for (int i = 0; i < count; ++i)
                {
                    var p = new Person();
                    p.Pos = _streets[Pick(_streets.Count)];
                    p.Yaw = Next01() * 2.0 * WowMath.Pi;
                    p.Pace = Between(1.0, 1.4);
                    _folk.Add(p);
                }
            }

            // The way between two points (the level's navigation): empty when there is none.
            public void SetRouter(Func<Vec3, Vec3, List<Vec3>> r) => _route = r;

            public IReadOnlyList<Person> People() => _folk;

            double Next01()
            {
                ulong r = _rng;
                unchecked
                {
                    ++_rng;
                }
                return (WowMath.Mix(r) >> 11) * (1.0 / 9007199254740992.0);
            }

            double Between(double a, double b) => a + (b - a) * Next01();

            int Pick(int n) => n == 0 ? 0 : (int)((ulong)(Next01() * n) % (ulong)n);

            List<Vec3> Way(Vec3 from, Vec3 to)
            {
                if (_route != null)
                {
                    List<Vec3> w = _route(from, to);
                    if (w != null && w.Count != 0)
                    {
                        return new List<Vec3>(w);
                    }
                }
                return new List<Vec3> { to };
            }

            // One tick; `others`: positions to keep clear of (the players).
            public void Tick(double dt, IList<Vec3> others = null)
            {
                if (!WowMath.IsFinite(dt) || dt <= 0.0)
                {
                    return;
                }
                IList<Vec3> o = others ?? new Vec3[0];
                for (int i = 0; i < _folk.Count; ++i)
                {
                    Person p = _folk[i];
                    p.Fear = Math.Max(p.Fear - dt, 0.0);
                    if (p.Now == Doing.Walk)
                    {
                        Walk(i, dt, o);
                    }
                    else
                    {
                        Activity(i, dt);
                    }
                }
            }

            void Walk(int i, double dt, IList<Vec3> others)
            {
                Person p = _folk[i];
                var desired = new Vec3();
                if (p.Route.Count == 0)
                {
                    Arrive(i);
                }
                else
                {
                    Vec3 target = p.Route[0];
                    Vec3 to = Flat(target - p.Pos);
                    double dist = to.Length();
                    bool last = p.Route.Count == 1;
                    // Each corner cut a little before the turn; eased in to the final spot.
                    if ((!last && dist < 1.6) || (last && dist < 0.12))
                    {
                        p.Route.RemoveAt(0);
                    }
                    // The height follows the way (its points are on the ground: the walk itself is flat).
                    if (dist > 1e-6)
                    {
                        p.Pos.Y += (target.Y - p.Pos.Y) * Math.Min(1.0, p.Vel.Length() * dt / dist);
                    }
                    double speed = p.Fear > 0.0 ? FleeSpeed + (p.Pace - 1.2) : p.Pace;
                    if (last)
                    {
                        speed *= WowMath.Clamp(dist / 1.4, 0.12, 1.0);
                    }
                    if (dist > 0.001)
                    {
                        desired = to * (speed / dist);
                    }
                }
                desired = desired + Separation(i, others);
                p.Vel = MoveToward(p.Vel, desired, Accel * dt);
                p.Pos = p.Pos + p.Vel * dt;
                if (p.Vel.Length() > 0.15)
                {
                    p.Yaw = WowMath.LerpAngle(p.Yaw, YawOf(p.Vel), 1.0 - Math.Exp(-Turn * dt));
                }
            }

            Vec3 Separation(int i, IList<Vec3> others)
            {
                var push = new Vec3();
                for (int j = 0; j < _folk.Count; ++j)
                {
                    if (j != i)
                    {
                        push = push + Away(_folk[i].Pos, _folk[j].Pos);
                    }
                }
                foreach (Vec3 o in others)
                {
                    push = push + Away(_folk[i].Pos, o) * 1.5;
                }
                return push;
            }

            void Arrive(int i)
            {
                Person p = _folk[i];
                if (!p.G.Set)
                {
                    Choose(i);
                    return;
                }
                p.Now = p.G.Kind;
                p.Timer = p.G.Time;
                p.Face = p.G.Face;
                if (p.G.Kind == Doing.Talk && p.G.Partner >= 0 && p.G.Partner < _folk.Count)
                {
                    Person other = _folk[p.G.Partner];
                    other.Face = YawOf(Flat(p.Pos - other.Pos));
                    other.Timer = p.G.Time;
                    other.Swap = 0.0;
                    p.Swap = 0.0;
                    p.Talking = true;
                    other.Talking = false;
                }
            }

            void Activity(int i, double dt)
            {
                Person p = _folk[i];
                p.Vel = MoveToward(p.Vel, new Vec3(), Accel * 2.0 * dt);
                p.Pos = p.Pos + p.Vel * dt;
                p.Yaw = WowMath.LerpAngle(p.Yaw, p.Face, 1.0 - Math.Exp(-3.0 * dt));
                if ((p.Now == Doing.Talk || p.Now == Doing.Listen) && p.Partner >= 0 && p.Partner < _folk.Count)
                {
                    // Partners take turns: one talks, the other listens, swapping every few seconds.
                    Person other = _folk[p.Partner];
                    p.Swap -= dt;
                    if (p.Swap <= 0.0 && p.Talking)
                    {
                        p.Swap = Between(2.5, 5.0);
                        other.Swap = p.Swap;
                        p.Talking = false;
                        other.Talking = true;
                    }
                    p.Now = p.Talking ? Doing.Talk : Doing.Listen;
                }
                p.Timer -= dt;
                if (p.Timer <= 0.0)
                {
                    Finish(i);
                }
            }

            void Finish(int i)
            {
                Person p = _folk[i];
                if (p.Partner >= 0 && p.Partner < _folk.Count)
                {
                    Person other = _folk[p.Partner];
                    other.Partner = -1;
                    other.Now = Doing.Walk;
                    other.G = new Goal();
                    other.Route.Clear();
                }
                p.Partner = -1;
                p.Now = Doing.Walk;
                p.G = new Goal();
                p.Route.Clear();
            }

            bool Taken(Vec3 at)
            {
                foreach (Person p in _folk)
                {
                    if (p.G.Set && Flat(p.G.At - at).Length() < 0.5)
                    {
                        return true;
                    }
                }
                return false;
            }

            void Choose(int i)
            {
                Person p = _folk[i];
                double r = Next01();
                var g = new Goal();
                if (r < 0.3 && _stalls.Count != 0)
                {
                    Spot s = _stalls[Pick(_stalls.Count)];
                    if (!Taken(s.At))
                    {
                        g = new Goal(true, Doing.Shop, s.At, s.Face, Between(6.0, 14.0), -1);
                    }
                }
                else if (r < 0.45 && _benches.Count != 0)
                {
                    Spot s = _benches[Pick(_benches.Count)];
                    if (!Taken(s.At))
                    {
                        g = new Goal(true, Doing.Sit, s.At, s.Face, Between(15.0, 35.0), -1);
                    }
                }
                else if (r < 0.65)
                {
                    // The nearest free person within reach, standing or walking: a walker stops and waits.
                    int best = -1;
                    double bestD = TalkReach;
                    for (int k = 0; k < _folk.Count; ++k)
                    {
                        Person q = _folk[k];
                        bool free = q.Partner < 0 && (q.Now == Doing.Walk || q.Now == Doing.Look || q.Now == Doing.Wait || q.Now == Doing.Idle);
                        double d = Flat(q.Pos - p.Pos).Length();
                        if (k != i && free && q.Fear <= 0.0 && d < bestD)
                        {
                            bestD = d;
                            best = k;
                        }
                    }
                    if (best >= 0)
                    {
                        Person other = _folk[best];
                        other.Route.Clear();
                        other.G = new Goal();
                        other.Talking = false;
                        other.Swap = 0.0;
                        // Stand 1.3 m in front of them; they turn to face us on arrival.
                        Vec3 ahead = WowMath.Direction(other.Yaw, 0.0);
                        g = new Goal(true, Doing.Talk, other.Pos + ahead * 1.3, YawOf(ahead * -1.0), Between(12.0, 25.0), best);
                        p.Partner = best;
                        other.Partner = i;
                        other.Now = Doing.Listen;
                        other.Timer = 60.0;
                    }
                }
                if (!g.Set)
                {
                    Doing kind = Kinds[Pick(3)];
                    Vec3 at = _streets[Pick(_streets.Count)];
                    double face = Next01() * 2.0 * WowMath.Pi;
                    g = new Goal(true, kind, at, face, Between(3.0, 10.0), -1);
                }
                p.G = g;
                p.Route = Way(p.Pos, g.At);
            }

            static readonly Doing[] Kinds = { Doing.Look, Doing.Wait, Doing.Idle };

            // A shot at `from`: the people near it run.
            public void HearShot(Vec3 from)
            {
                for (int i = 0; i < _folk.Count; ++i)
                {
                    Person p = _folk[i];
                    if (Flat(p.Pos - from).Length() > FearRange)
                    {
                        continue;
                    }
                    bool running = p.Fear > 0.0;
                    p.Fear = Between(12.0, 20.0);
                    if (running)
                    {
                        continue;
                    }
                    Finish(i);
                    // Far from the shot, by a way that never leads back past it (the closest it comes counts).
                    double here = Flat(p.Pos - from).Length();
                    Vec3 best = p.Pos;
                    var bestWay = new List<Vec3> { p.Pos };
                    double bestScore = -1e18;
                    // (The ways of the best few by a first guess only: a way is a navigation query. The
                    // guess: far from the shot, and a straight line there that does not pass near it.)
                    Vec3 pos = p.Pos;
                    double Guess(Vec3 s)
                    {
                        Vec3 seg = Flat(s - pos);
                        double l2 = seg.Dot(seg);
                        double t = l2 > 1e-9 ? WowMath.Clamp(Flat(from - pos).Dot(seg) / l2, 0.0, 1.0) : 0.0;
                        double pass = Flat(pos + seg * t - from).Length();
                        return Flat(s - from).Length() + 4.0 * (Math.Min(pass, here) - here);
                    }
                    // (A stable order: spots that guess the same keep the streets' order.)
                    List<Vec3> far = _streets.OrderByDescending(Guess).Take(FleeTried).ToList();
                    foreach (Vec3 s in far)
                    {
                        // A spot the navigation cannot reach is no way out (not a straight run through a wall).
                        List<Vec3> w = _route != null ? _route(p.Pos, s) : new List<Vec3> { s };
                        if (w == null || w.Count == 0)
                        {
                            continue;
                        }
                        double closest = here;
                        foreach (Vec3 q in w)
                        {
                            closest = Math.Min(closest, Flat(q - from).Length());
                        }
                        double score = Flat(s - from).Length() + 4.0 * (closest - here) + Next01() * 3.0;
                        if (score > bestScore)
                        {
                            best = s;
                            bestWay = new List<Vec3>(w);
                            bestScore = score;
                        }
                    }
                    Vec3 awayFrom = Flat(best - from);
                    p.G = new Goal(true, Doing.Look, best, YawOf(awayFrom), p.Fear, -1);
                    p.Route = bestWay;
                }
            }
        }
    }
}
