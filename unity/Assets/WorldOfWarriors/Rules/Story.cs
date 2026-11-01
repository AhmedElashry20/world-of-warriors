// World of Warriors: story missions (the test bed's core/story/story_mission.gd) and running one on
// the server (scenes/range/story_director.gd, its rules without the map), the Unreal rules'
// Wow::Story (WowStory.h/.cpp, WowStoryDirector.h/.cpp), plain C#. A mission is a briefing and steps
// done one after the other; the server runs it and sends clients (state, step, held, overrun). Places
// are names the level resolves (`At`); every text is a key in localization/strings.csv. Armies and
// people are fictional.
// Step kinds:
//   goto     reach At (within Radius m)
//   clear    no enemy left within Radius m of At (after Count were sent there)
//   hold     stay within Radius m of At for Seconds while enemies come (being away pauses it; away
//            while OverrunEnemies or more are in it for OverrunTime s: lost)
//   plant    at At (within Radius), hold Use for Seconds; what is done stays done if let go
//   extract  reach At to end the mission (won)
// Each step may carry radio lines {who, say, after s}, said in order once the step starts.
// The data: data/story/<id>.json, made into unreal/Content/Data/Story/<id>.story (one "key=value" a
// line; Parse reads it).
using System;
using System.Collections.Generic;
using System.Globalization;

namespace Wow
{
    public static class Story
    {
        public enum Kind
        {
            Goto,
            Clear,
            Hold,
            Plant,
            Extract,
        }

        public enum State
        {
            Briefing,
            Playing,
            Won,
            Failed,
        }

        public class Line
        {
            public string Who = "";
            public string Say = "";
            public double After;

            public Line Clone() => (Line)MemberwiseClone();
        }

        public class Step
        {
            public Kind K = Kind.Goto;
            public string At = "";
            public string Objective = "";
            public double Radius = 6.0;
            public double Seconds;
            public int Count;
            public List<Line> Lines = new List<Line>();

            public Step Clone()
            {
                var s = (Step)MemberwiseClone();
                s.Lines = new List<Line>();
                foreach (Line l in Lines)
                {
                    s.Lines.Add(l.Clone());
                }
                return s;
            }
        }

        public const int OverrunEnemies = 3;
        public const double OverrunTime = 12.0;

        public class TickResult
        {
            public bool Done;
            public List<Line> Lines = new List<Line>();  // to show now
        }

        static string N(int i) => i.ToString(CultureInfo.InvariantCulture);

        public class Mission
        {
            public string Id = "";
            public string TitleKey = "";
            public string Map = "";
            public string Time = "noon";
            public List<string> Briefing = new List<string>();
            public List<string> Allies = new List<string>();
            public bool AlliesFollow;
            public double Xp;  // given once per character, the first time it is won
            public List<Step> Steps = new List<Step>();

            int _index;
            double _heldFor;
            double _stepTime;
            double _over;
            int _said;
            State _s = State.Briefing;

            // A copy of its own (the C++ Mission is copied by value).
            public Mission Clone()
            {
                var m = (Mission)MemberwiseClone();
                m.Briefing = new List<string>(Briefing);
                m.Allies = new List<string>(Allies);
                m.Steps = new List<Step>();
                foreach (Step s in Steps)
                {
                    m.Steps.Add(s.Clone());
                }
                return m;
            }

            // Problems with the data (empty: sound).
            public List<string> Problems()
            {
                var o = new List<string>();
                if (string.IsNullOrEmpty(Id) || string.IsNullOrEmpty(TitleKey) || string.IsNullOrEmpty(Map))
                {
                    o.Add("id, title and map are needed");
                }
                if (Steps.Count == 0)
                {
                    o.Add("no steps");
                }
                else if (Steps[Steps.Count - 1].K != Kind.Extract)
                {
                    o.Add("the last step must be an extract");
                }
                for (int i = 0; i < Steps.Count; ++i)
                {
                    Step st = Steps[i];
                    if (string.IsNullOrEmpty(st.At) || string.IsNullOrEmpty(st.Objective))
                    {
                        o.Add("step " + N(i) + ": needs at and objective");
                    }
                    if ((st.K == Kind.Hold || st.K == Kind.Plant) && !(st.Seconds > 0.0))
                    {
                        o.Add("step " + N(i) + ": needs seconds");
                    }
                    if (st.K == Kind.Clear && st.Count <= 0)
                    {
                        o.Add("step " + N(i) + ": clear needs a count");
                    }
                }
                return o;
            }

            // Briefing read: play starts at the first step.
            public void Begin()
            {
                if (_s == State.Briefing)
                {
                    _s = State.Playing;
                    Enter(0);
                }
            }

            public void Fail()
            {
                if (_s == State.Playing)
                {
                    _s = State.Failed;
                }
            }

            void Enter(int i)
            {
                _index = i;
                _heldFor = 0.0;
                _over = 0.0;
                _stepTime = 0.0;
                _said = 0;
            }

            public Step Current() => _index >= 0 && _index < Steps.Count ? Steps[_index] : null;
            public State GetState() => _s;
            public int StepIndex() => _index;
            public double Held() => _heldFor;
            public double Overrun() => _over;

            // One server tick: the player's distance (m) to the step's place, enemies alive within its
            // radius (for clear: how many of its count are left), whether Use is held.
            public TickResult Tick(double dt, double dist, int enemiesNear, bool usingIt = false)
            {
                var o = new TickResult();
                Step st = Current();
                if (_s != State.Playing || st == null || !WowMath.IsFinite(dt) || dt < 0.0)
                {
                    return o;
                }
                _stepTime += dt;
                while (_said < st.Lines.Count && _stepTime >= st.Lines[_said].After)
                {
                    o.Lines.Add(st.Lines[_said]);
                    ++_said;
                }
                bool inside = WowMath.IsFinite(dist) && dist <= st.Radius;
                bool finished = false;
                switch (st.K)
                {
                    case Kind.Goto:
                    case Kind.Extract:
                        finished = inside;
                        break;
                    case Kind.Clear:
                        finished = enemiesNear == 0 && _stepTime > 0.5;
                        break;
                    case Kind.Hold:
                        if (inside)
                        {
                            _heldFor += dt;
                        }
                        finished = _heldFor >= st.Seconds;
                        if (!inside && enemiesNear >= OverrunEnemies)
                        {
                            _over += dt;
                        }
                        else
                        {
                            _over = Math.Max(_over - dt, 0.0);
                        }
                        if (_over >= OverrunTime && !finished)
                        {
                            _s = State.Failed;
                            return o;
                        }
                        break;
                    case Kind.Plant:
                        if (inside && usingIt)
                        {
                            _heldFor += dt;
                        }
                        finished = _heldFor >= st.Seconds;
                        break;
                }
                if (finished)
                {
                    o.Done = true;
                    if (_index + 1 >= Steps.Count)
                    {
                        _s = State.Won;
                    }
                    else
                    {
                        Enter(_index + 1);
                    }
                }
                return o;
            }

            // Seconds left to hold (hold or plant), else 0.
            public double HoldLeft()
            {
                Step st = Current();
                return st != null && (st.K == Kind.Hold || st.K == Kind.Plant) ? Math.Max(st.Seconds - _heldFor, 0.0) : 0.0;
            }

            // What clients get, and setting it there.
            public void SetFromServer(State state, int index, double held, double overrun)
            {
                _s = state;
                if (index != _index)
                {
                    Enter(Math.Max(0, Math.Min(index, Steps.Count == 0 ? 0 : Steps.Count - 1)));
                }
                _heldFor = WowMath.IsFinite(held) ? held : 0.0;
                _over = WowMath.IsFinite(overrun) ? overrun : 0.0;
            }
        }

        static bool KindOf(string name, out Kind k)
        {
            switch (name)
            {
                case "goto": k = Kind.Goto; return true;
                case "clear": k = Kind.Clear; return true;
                case "hold": k = Kind.Hold; return true;
                case "plant": k = Kind.Plant; return true;
                case "extract": k = Kind.Extract; return true;
                default: k = Kind.Goto; return false;
            }
        }

        static bool Number(string s, out double v) => WowMath.ParseDouble(s, out v) && WowMath.IsFinite(v);

        // Reads a mission from its .story text; false (with `error`) when it cannot be read.
        public static bool Parse(string text, out Mission result, out string error)
        {
            result = null;
            error = "";
            var m = new Mission();
            Step cur = null;
            int lineNo = 0;
            foreach (string raw in (text ?? "").Split('\n'))
            {
                ++lineNo;
                string l = raw.Length != 0 && raw[raw.Length - 1] == '\r' ? raw.Substring(0, raw.Length - 1) : raw;
                if (l.Length == 0 || l[0] == '#')
                {
                    continue;
                }
                int eq = l.IndexOf('=');
                if (eq < 0)
                {
                    error = "line " + N(lineNo) + ": no '='";
                    return false;
                }
                string key = l.Substring(0, eq);
                string val = l.Substring(eq + 1);
                string bad = null;
                if (key == "step")
                {
                    if (!KindOf(val, out Kind k))
                    {
                        bad = "unknown step kind '" + val + "'";
                    }
                    else
                    {
                        cur = new Step { K = k };
                        m.Steps.Add(cur);
                    }
                }
                else if (cur != null && (key == "at" || key == "objective" || key == "radius" || key == "seconds" || key == "count" || key == "line"))
                {
                    if (key == "at")
                    {
                        cur.At = val;
                    }
                    else if (key == "objective")
                    {
                        cur.Objective = val;
                    }
                    else if (key == "line")
                    {
                        int a = val.IndexOf('|');
                        int bb = a < 0 ? -1 : val.IndexOf('|', a + 1);
                        double after = 0.0;
                        if (bb < 0 || !Number(val.Substring(bb + 1), out after) || after < 0.0)
                        {
                            bad = "a line is who|say|after";
                        }
                        else
                        {
                            cur.Lines.Add(new Line { Who = val.Substring(0, a), Say = val.Substring(a + 1, bb - a - 1), After = after });
                        }
                    }
                    else if (!Number(val, out double n) || n < 0.0)
                    {
                        bad = "'" + key + "' needs a number >= 0";
                    }
                    else if (key == "radius")
                    {
                        cur.Radius = n;
                    }
                    else if (key == "seconds")
                    {
                        cur.Seconds = n;
                    }
                    else
                    {
                        cur.Count = (int)Math.Min(n, int.MaxValue);
                    }
                }
                else if (key == "id")
                {
                    m.Id = val;
                }
                else if (key == "title")
                {
                    m.TitleKey = val;
                }
                else if (key == "map")
                {
                    m.Map = val;
                }
                else if (key == "time")
                {
                    m.Time = val;
                }
                else if (key == "briefing")
                {
                    m.Briefing.Add(val);
                }
                else if (key == "ally")
                {
                    m.Allies.Add(val);
                }
                else if (key == "follow")
                {
                    m.AlliesFollow = val == "1";
                }
                else if (key == "xp")
                {
                    if (!Number(val, out double n) || n < 0.0 || n > 100000.0)
                    {
                        bad = "'xp' needs a number 0..100000";
                    }
                    else
                    {
                        m.Xp = n;
                    }
                }
                else
                {
                    bad = "unknown key '" + key + "'";
                }
                if (bad != null)
                {
                    error = "line " + N(lineNo) + ": " + bad;
                    return false;
                }
            }
            result = m;
            return true;
        }

        // The order missions are played in (ids), the next one to play, and the ones open.
        public static string NextId(IList<string> order, IList<string> done)
        {
            foreach (string id in order)
            {
                if (!done.Contains(id))
                {
                    return id;
                }
            }
            return order.Count == 0 ? "" : order[order.Count - 1];
        }

        public static List<string> OpenIds(IList<string> order, IList<string> done)
        {
            var o = new List<string>();
            foreach (string id in order)
            {
                o.Add(id);
                if (!done.Contains(id))
                {
                    break;
                }
            }
            return o;
        }

        // ---- Running a mission on the server (WowStoryDirector) ---------------------------------
        // Which enemies each step sends and where from, the hold's waves, enemies that fled a square
        // or fell, the stragglers who come for the player, the checkpoint a fallen player comes back
        // at, and what the clients are told. The level gives the places by name ("start",
        // "landmark", "landmark_approach", "extract", or any a mission names); the game mode spawns,
        // removes and steers the bots as it is told.

        // The test bed's numbers.
        public const double HoldEvery = 18.0;      // a wave every so many seconds while holding
        public const int HoldWave = 2;             // of so many
        public const double HoldNear = 55.0;       // from between these distances (m) off the place
        public const double HoldFar = 85.0;
        public const int HoldMax = 4;              // never more alive at once
        public const double FledBeyond = 1.5;      // clearing: further than this x the radius has fled
        public const double BodyTime = 6.0;        // a fallen enemy lies so long, then goes
        public const int Stragglers = 2;           // clearing, StraggleAfter s in, so few left: they come
        public const double StraggleAfter = 25.0;
        public const double StragglersFlee = 60.0; // ... and a minute in, they have fled
        public const int Friends = 2;              // friendly bots with the player
        public const double EnemySkill = 0.6;      // the mercenaries' aim (bots' Skill)

        public struct Enemy
        {
            public int Id;
            public Vec3 At;
            public bool Alive;

            public Enemy(int id, Vec3 at, bool alive)
            {
                Id = id;
                At = at;
                Alive = alive;
            }
        }

        // What the game mode is to do after a step of the director.
        public class Orders
        {
            // Enemies to send: how many, around which place, between which distances.
            public int Spawn;
            public string SpawnAt = "";
            public double SpawnNear;
            public double SpawnFar;
            public List<int> Remove = new List<int>();     // bots to take away (fled, fallen a while, stragglers gone)
            public List<Line> Lines = new List<Line>();    // radio lines to show now
            public bool StepDone;
            public bool Won;
            public bool Failed;
            public List<string> Blasts = new List<string>();  // won: what was planted goes up (the places)
            // Friendly bots to send at the start: how many, where they wait.
            public int FriendsToSpawn;
            public string FriendsAt = "";
        }

        static readonly Enemy[] NoEnemies = new Enemy[0];

        public class Director
        {
            double _elapsed;  // in the step in play
            readonly Mission _m;
            readonly List<int> _mine = new List<int>();
            readonly SortedDictionary<int, double> _fallen = new SortedDictionary<int, double>();
            double _waveLeft;

            public Director(Mission mission)
            {
                _m = mission.Clone();
            }

            public Mission GetMission() => _m;

            // The game mode sent an enemy (its bot id), and one of them fell.
            public void Sent(int id) => _mine.Add(id);

            public void Down(int id)
            {
                if (IsEnemy(id))
                {
                    _fallen[id] = BodyTime;
                }
            }

            public bool IsEnemy(int id) => _mine.Contains(id);

            static bool Find(IDictionary<string, Vec3> places, string name, out Vec3 at)
            {
                if (places.TryGetValue(name, out at))
                {
                    return true;
                }
                return places.TryGetValue("landmark", out at);
            }

            // Where the step's enemies head for (the place, or the player once only stragglers are
            // left), and where the HUD's marker points.
            public string Place()
            {
                Step st = _m.Current();
                return st != null ? st.At : "landmark";
            }

            // Where a fallen player comes back: the start for the first step, else where the last one led.
            public string Checkpoint()
            {
                if (_m.StepIndex() == 0 || _m.StepIndex() >= _m.Steps.Count)
                {
                    return "start";
                }
                return _m.Steps[_m.StepIndex() - 1].At;
            }

            int AliveMine(IList<Enemy> enemies)
            {
                int n = 0;
                foreach (Enemy e in enemies)
                {
                    n += e.Alive && IsEnemy(e.Id) ? 1 : 0;
                }
                return n;
            }

            public bool StragglersCome(IList<Enemy> enemies)
            {
                Step st = _m.Current();
                return st != null && st.K == Kind.Clear && _m.GetState() == State.Playing && _elapsed > StraggleAfter
                    && AliveMine(enemies ?? NoEnemies) <= Stragglers;
            }

            // The briefing read: play starts (friends, the first step's enemies).
            public Orders Begin()
            {
                var o = new Orders();
                if (_m.GetState() != State.Briefing)
                {
                    return o;
                }
                _m.Begin();
                o.FriendsToSpawn = Friends;
                // Those who come along wait where the player meets them; a section that holds, at the place.
                o.FriendsAt = _m.AlliesFollow ? "landmark_approach" : "landmark";
                Orders first = Enter();
                o.Spawn = first.Spawn;
                o.SpawnAt = first.SpawnAt;
                o.SpawnNear = first.SpawnNear;
                o.SpawnFar = first.SpawnFar;
                return o;
            }

            Orders Enter()
            {
                var o = new Orders();
                _elapsed = 0.0;
                Step st = _m.Current();
                if (st == null)
                {
                    return o;
                }
                if (st.K == Kind.Clear)
                {
                    o.Spawn = st.Count;
                    o.SpawnAt = st.At;
                    o.SpawnNear = 12.0;
                    o.SpawnFar = Math.Max(12.0, st.Radius * 0.8);
                }
                else if (st.K == Kind.Hold)
                {
                    _waveLeft = 3.0;
                }
                return o;
            }

            static double Hypot(double a, double b) => Math.Sqrt(a * a + b * b);

            // One server tick. `places` by name; the hero (the player: its feet, alive, holding Use);
            // the mission's enemies as they are now.
            public Orders Tick(double dt, IDictionary<string, Vec3> places, Vec3 hero, bool heroAlive, bool usingIt, IList<Enemy> enemies)
            {
                var o = new Orders();
                IList<Enemy> all = enemies ?? NoEnemies;
                if (_m.GetState() != State.Playing || !WowMath.IsFinite(dt) || dt < 0.0)
                {
                    return o;
                }
                _elapsed += dt;
                Step st = _m.Current();
                Vec3 at = new Vec3();
                if (st == null || !Find(places, st.At, out at))
                {
                    return o;
                }
                double dist = heroAlive ? Hypot(hero.X - at.X, hero.Z - at.Z) : double.PositiveInfinity;
                // The enemies in the step's place; in a square to clear, one far off has fled.
                int near = 0;
                foreach (Enemy e in all)
                {
                    if (!e.Alive || !IsEnemy(e.Id))
                    {
                        continue;
                    }
                    double d = Hypot(e.At.X - at.X, e.At.Z - at.Z);
                    if (st.K == Kind.Clear && d > st.Radius * FledBeyond)
                    {
                        o.Remove.Add(e.Id);
                        continue;
                    }
                    near += d <= st.Radius ? 1 : 0;
                }
                // (The fled are no longer the mission's: not counted for the hold's room below.)
                foreach (int id in o.Remove)
                {
                    _mine.RemoveAll(x => x == id);
                }
                if (st.K == Kind.Hold)
                {
                    _waveLeft -= dt;
                    if (_waveLeft <= 0.0)
                    {
                        _waveLeft = HoldEvery;
                        int room = HoldMax - AliveMine(all);
                        o.Spawn = Math.Max(0, Math.Min(HoldWave, room));
                        o.SpawnAt = st.At;
                        o.SpawnNear = HoldNear;
                        o.SpawnFar = HoldFar;
                    }
                }
                // A minute into clearing with the last few still up: they have fled.
                if (st.K == Kind.Clear && _elapsed > StragglersFlee && near <= Stragglers)
                {
                    foreach (Enemy e in all)
                    {
                        if (e.Alive && IsEnemy(e.Id) && !o.Remove.Contains(e.Id))
                        {
                            o.Remove.Add(e.Id);
                        }
                    }
                    near = 0;
                }
                TickResult r = _m.Tick(dt, dist, near, usingIt && heroAlive);
                o.Lines = r.Lines;
                o.Failed = _m.GetState() == State.Failed;
                if (r.Done)
                {
                    o.StepDone = true;
                    if (_m.GetState() == State.Won)
                    {
                        o.Won = true;
                        foreach (Step s in _m.Steps)
                        {
                            if (s.K == Kind.Plant)
                            {
                                o.Blasts.Add(s.At);
                            }
                        }
                    }
                    else
                    {
                        Orders next = Enter();
                        if (o.Spawn == 0)
                        {
                            o.Spawn = next.Spawn;
                            o.SpawnAt = next.SpawnAt;
                            o.SpawnNear = next.SpawnNear;
                            o.SpawnFar = next.SpawnFar;
                        }
                    }
                }
                // The fallen lie a while, then go.
                var gone = new List<int>();
                foreach (int id in new List<int>(_fallen.Keys))
                {
                    double left = _fallen[id] - dt;
                    if (left <= 0.0)
                    {
                        o.Remove.Add(id);
                        gone.Add(id);
                    }
                    else
                    {
                        _fallen[id] = left;
                    }
                }
                foreach (int id in gone)
                {
                    _fallen.Remove(id);
                }
                foreach (int id in o.Remove)
                {
                    _mine.RemoveAll(x => x == id);
                    _fallen.Remove(id);
                }
                return o;
            }
        }
    }
}
