// World of Warriors: enemy AI rules (PROJECT_NOTES.md section 4), the Unreal rules' Wow::Ai (WowAi.h/.cpp).
// patrol -> investigate (a sound, a teammate's report) -> combat -> retreat (morale) -> search the
// last known place -> patrol. An enemy knows about a player only by sight (a cone and a clear line),
// by sound (shots, footsteps), by a teammate's report, or when the player is very close. Sight
// shrinks at night, against a crouched or prone player, and with the player's Tactical awareness.
//
// The brain decides intent (where to go, where to look, fire or not, crouch, sprint); the engine
// side turns that into the same Input frames a player sends, so a bot obeys exactly the movement and
// weapon rules a player does. Plain C#.
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Ai
    {
        public enum State { Patrol, Investigate, Combat, Retreat, Search }

        public static string StateName(State s)
        {
            switch (s)
            {
                case State.Patrol: return "patrol";
                case State.Investigate: return "investigate";
                case State.Combat: return "combat";
                case State.Retreat: return "retreat";
                case State.Search: return "search";
            }
            return "?";
        }

        public static class Senses
        {
            public const double SightRange = 75.0;
            public const double SightCone = 1.13;      // half-angle, radians (65 degrees)
            public const double NoticeRange = 7.0;     // all round, any light
            public const double Hearing = 45.0;        // a shot
            public const double NightSight = 0.45;     // share of the range at night
            public const double NightCone = 0.8;       // share of the cone at night
            public const double CrouchSight = 0.7;
            public const double ProneSight = 0.45;
            public const double TacticalPerPoint = 0.03;  // each point of the player's Tactical above 5
            public const double TacticalFloor = 0.6;
            // Footsteps heard within: sprinting, running / walking, crouched or prone.
            public const double StepsSprint = 15.0;
            public const double StepsRun = 6.0;
            public const double StepsQuiet = 2.0;
        }

        // What the AI can know of one player this tick (the server fills it in).
        public class Contact
        {
            public int Id;
            public Vec3 Position;          // feet
            public double ChestHeight = 1.3;
            public bool Alive = true;
            public int Stance;             // Movement.Stand / Crouch / Prone
            public double Speed;
            public bool Sprinting;
            public double Tactical = 5.0;  // the player's Tactical awareness attribute
            public bool SpawnProtected;

            public Contact Clone() => (Contact)MemberwiseClone();
        }

        public interface IAiWorld
        {
            // True when nothing solid is between the two points.
            bool Clear(Vec3 from, Vec3 to);
        }

        static double Flat(Vec3 a, Vec3 b)
        {
            double x = a.X - b.X;
            double z = a.Z - b.Z;
            return Math.Sqrt(x * x + z * z);
        }

        static double TacticalFactor(double tactical) =>
            WowMath.Clamp(1.0 - (tactical - 5.0) * Senses.TacticalPerPoint, Senses.TacticalFloor, 1.0);

        // How far this observer can see `c` (0: not at all). `sightScale`: the share of sight the
        // air leaves (dust and sandstorms).
        public static double SightRangeFor(Contact c, bool night, double sightScale = 1.0)
        {
            if (!c.Alive || c.SpawnProtected)
            {
                return 0.0;
            }
            double r = Senses.SightRange * (night ? Senses.NightSight : 1.0);
            if (c.Stance == 1)
            {
                r *= Senses.CrouchSight;
            }
            else if (c.Stance == 2)
            {
                r *= Senses.ProneSight;
            }
            double air = WowMath.IsFinite(sightScale) ? WowMath.Clamp(sightScale, 0.0, 1.0) : 1.0;
            return r * TacticalFactor(c.Tactical) * air;
        }

        // How far its footsteps are heard.
        public static double StepsHeardWithin(Contact c)
        {
            if (!c.Alive || c.Speed < 0.3)
            {
                return 0.0;
            }
            double r = c.Sprinting ? Senses.StepsSprint : (c.Stance != 0 ? Senses.StepsQuiet : Senses.StepsRun);
            return r * TacticalFactor(c.Tactical);
        }

        // Whether an observer at `eye` facing `yaw` sees `c` now.
        public static bool CanSee(Vec3 eye, double yaw, Contact c, bool night, bool alreadyFighting, IAiWorld world, double sightScale = 1.0)
        {
            double range = SightRangeFor(c, night, sightScale);
            if (range <= 0.0)
            {
                return false;
            }
            Vec3 chest = c.Position + new Vec3(0.0, c.ChestHeight, 0.0);
            Vec3 to = chest - eye;
            double d = to.Length();
            bool notice = d < Senses.NoticeRange;
            if (d > range && !notice)
            {
                return false;
            }
            Vec3 forward = WowMath.RotateYaw(new Vec3(0.0, 0.0, -1.0), yaw);
            Vec3 flatTo = new Vec3(to.X, 0.0, to.Z).Normalized();
            double angle = Math.Acos(WowMath.Clamp(forward.Dot(flatTo), -1.0, 1.0));
            bool inCone = angle < Senses.SightCone * (night ? Senses.NightCone : 1.0);
            // Someone already being fought stays in view a little longer, out of the cone too.
            if (!(inCone || notice || (alreadyFighting && d < range * 0.5)))
            {
                return false;
            }
            return world.Clear(eye, chest);
        }

        public class Intent
        {
            public State Mode = State.Patrol;
            public bool Move;
            public Vec3 MoveTo;
            public bool Look;
            public Vec3 LookAt;
            public bool Fire;
            public bool Aim;
            public bool Reload;
            public bool Crouch;
            public bool Sprint;
            public int Target;  // the contact's id in combat, 0 none
        }

        public class Brain
        {
            public const double Reaction = 0.75;        // seconds from first sight to first shot
            public const double LoseAfter = 3.0;        // seconds unseen before searching
            public const double SearchFor = 12.0;       // seconds of searching before patrol
            public const double InvestigateFor = 15.0;
            public const double ArriveWithin = 2.0;
            public const double ReportRange = 60.0;
            // Morale 0..1: falls with wounds and fallen teammates, climbs back slowly; below
            // RetreatBelow (and hurt) the bot falls back, until it is back over RallyAbove.
            public const double RetreatBelow = 0.3;
            public const double RallyAbove = 0.6;
            public const double MoraleRecovery = 0.04;  // per second
            public const double WoundMorale = 1.2;      // times the share of health lost
            public const double FriendDownMorale = 0.2;
            public const double RetreatDistance = 25.0;
            public const double RetreatMax = 12.0;      // seconds at most
            public const double HurryBeyond = 15.0;

            public State Mode = State.Patrol;
            public double Morale = 1.0;
            public double Skill = 1.0;       // lower: slower reaction (easier enemies)
            public double SightScale = 1.0;  // the share of sight the air leaves (dust, a sandstorm, rain)
            public double HearScale = 1.0;   // the share of footsteps' range heard (rain covers them)
            // The patrol is the mode's objective (a flag, the hardpoint): run there while far.
            public bool Objective;
            public Vec3 LastKnown;
            public int Target;

            WowRandom _rng;
            double _seen;
            double _unseen;
            double _inState;
            double _fireLeft;
            double _pause;
            int _patrolIndex;
            double _wait;
            Vec3 _retreatTo;
            Vec3 _searchAt;
            double _blindLeft;

            public Brain(ulong seed = 1)
            {
                _rng = new WowRandom(WowMath.Mix(seed));
            }

            public Brain Clone() => (Brain)MemberwiseClone();

            public double SeenFor() => _seen;

            // Seconds since the target was last in sight (in combat).
            public double UnseenFor() => _unseen;

            // A stun grenade: sees nobody new and fires at nothing for `seconds`.
            public void Blind(double seconds) => _blindLeft = Math.Max(_blindLeft, seconds);

            public bool IsBlind() => _blindLeft > 0.0;

            void SetState(State s)
            {
                Mode = s;
                _inState = 0.0;
                _wait = 0.0;
                if (s == State.Investigate || s == State.Search)
                {
                    _unseen = 0.0;
                }
            }

            // Events from the server.
            public void HearShot(Vec3 from, Vec3 me)
            {
                if (Mode == State.Combat || Mode == State.Retreat || (from - me).Length() > Senses.Hearing)
                {
                    return;
                }
                LastKnown = from;
                SetState(State.Investigate);
            }

            public bool HearReport(Vec3 at, Vec3 me)
            {
                if (Mode == State.Combat || Mode == State.Retreat || (at - me).Length() > ReportRange)
                {
                    return false;
                }
                LastKnown = at;
                SetState(State.Investigate);
                return true;
            }

            public void TakeDamage(double amount, double maxHealth, Vec3 from)
            {
                Morale = Math.Max(0.0, Morale - amount / Math.Max(maxHealth, 1.0) * WoundMorale);
                if (Mode != State.Combat && Mode != State.Retreat)
                {
                    // Shot at from somewhere unseen: it knows the direction.
                    LastKnown = from;
                    SetState(State.Investigate);
                }
            }

            public void FriendDown(Vec3 where, Vec3 me)
            {
                if ((where - me).Length() < 30.0)
                {
                    Morale = Math.Max(0.0, Morale - FriendDownMorale);
                }
            }

            // One decision. `patrol`: places to walk between (empty: stand guard).
            public Intent Think(double dt, Vec3 me, Vec3 eye, double yaw, double healthShare, bool night,
                IList<Contact> enemies, IList<Vec3> patrol, IAiWorld world)
            {
                _inState += dt;
                Morale = Math.Min(1.0, Morale + MoraleRecovery * dt);
                _blindLeft = Math.Max(0.0, _blindLeft - dt);

                // Perception: the nearest enemy in sight; else footsteps close enough to hear.
                Contact best = null;
                double bestD = 1e300;
                Contact heard = null;
                foreach (Contact c in enemies)
                {
                    double d = (c.Position - me).Length();
                    if (_blindLeft <= 0.0 && d < bestD && CanSee(eye, yaw, c, night, Mode == State.Combat && c.Id == Target, world, SightScale))
                    {
                        best = c;
                        bestD = d;
                    }
                    if (heard == null && d < StepsHeardWithin(c) * (WowMath.IsFinite(HearScale) ? WowMath.Clamp(HearScale, 0.0, 1.0) : 1.0))
                    {
                        heard = c;
                    }
                }
                bool visible = best != null;
                if (visible)
                {
                    if (best.Id != Target || Mode != State.Combat)
                    {
                        _seen = 0.0;
                    }
                    Target = best.Id;
                    LastKnown = best.Position;
                    _unseen = 0.0;
                    if (Mode != State.Combat && Mode != State.Retreat)
                    {
                        SetState(State.Combat);
                    }
                }
                else if (heard != null && (Mode == State.Patrol || Mode == State.Search))
                {
                    LastKnown = heard.Position;
                    SetState(State.Investigate);
                }

                // Falling back when the fight goes badly.
                if (Mode == State.Combat && Morale < RetreatBelow && healthShare < 0.5)
                {
                    var away = new Vec3(me.X - LastKnown.X, 0.0, me.Z - LastKnown.Z);
                    if (away.Length() < 0.01)
                    {
                        away = WowMath.RotateYaw(new Vec3(0.0, 0.0, 1.0), yaw);
                    }
                    _retreatTo = me + away.Normalized() * RetreatDistance;
                    SetState(State.Retreat);
                }

                var o = new Intent();
                switch (Mode)
                {
                    case State.Patrol:
                    {
                        if (patrol.Count == 0)
                        {
                            break;
                        }
                        Vec3 goal = patrol[_patrolIndex % patrol.Count];
                        if (_wait > 0.0)
                        {
                            _wait -= dt;
                            if (_wait <= 0.0)
                            {
                                ++_patrolIndex;
                            }
                            o.Look = true;
                            o.LookAt = eye + WowMath.RotateYaw(new Vec3(0.0, 0.0, -1.0), yaw + Math.Sin(_inState * 0.8) * 0.9);
                        }
                        else if (Flat(me, goal) < ArriveWithin)
                        {
                            _wait = _rng.Range(2.0, 5.0);
                        }
                        else
                        {
                            o.Move = true;
                            o.MoveTo = goal;
                            o.Sprint = Objective && Flat(me, goal) > HurryBeyond;
                        }
                        break;
                    }
                    case State.Investigate:
                    {
                        o.Look = true;
                        o.LookAt = LastKnown + new Vec3(0.0, 1.4, 0.0);
                        if (Flat(me, LastKnown) < ArriveWithin || _inState > InvestigateFor)
                        {
                            SetState(State.Search);
                            break;
                        }
                        o.Move = true;
                        o.MoveTo = LastKnown;
                        o.Sprint = Flat(me, LastKnown) > 20.0;
                        break;
                    }
                    case State.Combat:
                    {
                        if (visible)
                        {
                            _seen += dt;
                        }
                        else
                        {
                            _unseen += dt;
                            if (_unseen > LoseAfter)
                            {
                                SetState(State.Search);
                                break;
                            }
                        }
                        o.Target = Target;
                        o.Look = true;
                        o.LookAt = LastKnown + new Vec3(0.0, 1.3, 0.0);
                        double dist = Flat(me, LastKnown);
                        o.Aim = dist > 14.0;
                        o.Crouch = dist > 20.0;
                        // Hold a distance band: close in from far, back off when too close.
                        if (dist > 30.0)
                        {
                            o.Move = true;
                            o.MoveTo = LastKnown;
                        }
                        else if (dist < 9.0)
                        {
                            o.Move = true;
                            o.MoveTo = me + new Vec3(me.X - LastKnown.X, 0.0, me.Z - LastKnown.Z).Normalized() * 4.0;
                        }
                        // Fire in bursts once the reaction time has passed, a pause between for the recoil.
                        if (visible && _blindLeft <= 0.0 && _seen >= Reaction / Math.Max(Skill, 0.1))
                        {
                            if (_pause > 0.0)
                            {
                                _pause -= dt;
                            }
                            else
                            {
                                if (_fireLeft <= 0.0)
                                {
                                    _fireLeft = dist > 25.0 ? _rng.Range(0.18, 0.45) : _rng.Range(0.3, 0.7);
                                }
                                _fireLeft -= dt;
                                o.Fire = true;
                                if (_fireLeft <= 0.0)
                                {
                                    _pause = _rng.Range(0.5, 1.1);
                                }
                            }
                        }
                        break;
                    }
                    case State.Retreat:
                    {
                        o.Target = Target;
                        o.Look = true;
                        o.LookAt = LastKnown + new Vec3(0.0, 1.3, 0.0);
                        if (Morale > RallyAbove || _inState > RetreatMax)
                        {
                            SetState(State.Search);
                            break;
                        }
                        if (Flat(me, _retreatTo) > ArriveWithin)
                        {
                            o.Move = true;
                            o.MoveTo = _retreatTo;
                            o.Sprint = true;
                        }
                        else
                        {
                            o.Crouch = true;
                        }
                        // Only fires back at someone very close.
                        o.Fire = visible && Flat(me, LastKnown) < 9.0;
                        break;
                    }
                    case State.Search:
                    {
                        if (_inState > SearchFor)
                        {
                            SetState(State.Patrol);
                            break;
                        }
                        o.Look = true;
                        o.LookAt = eye + WowMath.RotateYaw(new Vec3(0.0, 0.0, -1.0), yaw + Math.Sin(_inState * 1.3) * 1.2);
                        if (_wait <= 0.0)
                        {
                            // The next place to check, round where the player was last known to be.
                            double a = _rng.Unit() * WowMath.Tau;
                            double r = _rng.Range(2.0, 8.0);
                            _searchAt = LastKnown + new Vec3(Math.Cos(a) * r, 0.0, Math.Sin(a) * r);
                            _wait = _rng.Range(3.0, 5.0);
                        }
                        _wait -= dt;
                        o.Move = Flat(me, _searchAt) > ArriveWithin;
                        o.MoveTo = _searchAt;
                        break;
                    }
                }
                o.Mode = Mode;
                return o;
            }
        }

        // When a fighting bot throws a fragmentation grenade where its target was last seen (gone
        // behind cover), and how: the bot then holds the grenade button for `Cook` seconds looking
        // along {Yaw, Pitch} and lets go, so the throw itself obeys a player's rules.
        public class ThrowPlan
        {
            public bool Throw;
            public double Yaw;
            public double Pitch;
            public double Cook;    // seconds to hold before letting go
            public double Flight;  // seconds in the air
            public Vec3 At;        // where it should land
        }

        public class Thrower
        {
            public const double MinRange = 9.0;       // beyond its own blast (GrenadeSim.Outer)
            public const double MaxRange = 26.0;
            public const double HiddenFor = 1.5;      // seconds the target has been out of sight
            public const double Cooldown = 15.0;      // seconds between two throws of one bot
            public const double Rate = 0.35;          // chance per second once everything holds
            public const double FriendClear = 8.0;    // no teammate this close to where it lands
            public const double FuseAtLanding = 0.8;  // a full cook leaves this much fuse when it lands
            public const double MaxCook = 2.0;

            WowRandom _rng;
            double _wait;

            public Thrower(ulong seed = 1)
            {
                _rng = new WowRandom(WowMath.Mix(seed ^ 0x7468726f77UL));
            }

            public Thrower Clone() => (Thrower)MemberwiseClone();

            // The low arc or, when something is in its way, the high lob; Throw false when neither
            // is clear.
            public static ThrowPlan Aim(Vec3 hand, Vec3 at, IAiWorld world, double skill)
            {
                var flat = new Vec3(at.X - hand.X, 0.0, at.Z - hand.Z);
                double yaw = Math.Atan2(-flat.X, -flat.Z);
                foreach (bool high in new[] { false, true })
                {
                    Vec3 solved = GrenadeSim.AimToLand(hand, at, 9.8, high);
                    if (solved.Z == 0.0)
                    {
                        continue;
                    }
                    // The arc must be clear up to its last stretch (the last one falls in behind the cover).
                    List<Vec3> arc = GrenadeSim.FlightPoints(hand, yaw, solved.X, solved.Y, 10);
                    bool clear = true;
                    for (int i = 0; i + 2 < arc.Count && clear; ++i)
                    {
                        clear = world.Clear(arc[i], arc[i + 1]);
                    }
                    if (!clear)
                    {
                        continue;
                    }
                    var p = new ThrowPlan();
                    p.Throw = true;
                    p.Yaw = yaw;
                    p.Pitch = solved.X;
                    p.Flight = solved.Y;
                    p.At = at;
                    // Cooked so it goes off soon after landing; a less skilled bot cooks less (more time to run).
                    double full = WowMath.Clamp(GrenadeSim.Fuse - solved.Y - FuseAtLanding, 0.0, MaxCook);
                    p.Cook = full * WowMath.Clamp(skill, 0.0, 1.0);
                    return p;
                }
                return new ThrowPlan();
            }

            // One decision a tick. `hand`: where the grenade leaves; `friends`: teammates' feet.
            public ThrowPlan Decide(double dt, Brain b, Vec3 hand, int grenades, IList<Vec3> friends, IAiWorld world)
            {
                _wait = Math.Max(0.0, _wait - dt);
                if (grenades <= 0 || _wait > 0.0 || b.Mode != State.Combat || b.Target == 0 || b.IsBlind() || b.UnseenFor() < HiddenFor)
                {
                    return new ThrowPlan();
                }
                double d = Flat(b.LastKnown, hand);
                if (d < MinRange || d > MaxRange)
                {
                    return new ThrowPlan();
                }
                foreach (Vec3 f in friends)
                {
                    if ((f - b.LastKnown).Length() < FriendClear)
                    {
                        return new ThrowPlan();
                    }
                }
                double roll = _rng.Unit();
                if (roll >= 1.0 - Math.Exp(-Rate * dt))
                {
                    return new ThrowPlan();
                }
                ThrowPlan p = Aim(hand, b.LastKnown + new Vec3(0.0, 0.1, 0.0), world, b.Skill);
                // Thrown or not (nothing clear), the bot waits before thinking of it again.
                _wait = p.Throw ? Cooldown : Cooldown * 0.25;
                return p;
            }
        }
    }
}
