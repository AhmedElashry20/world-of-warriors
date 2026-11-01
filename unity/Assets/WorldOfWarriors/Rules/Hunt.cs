// World of Warriors: Life mode's hunting, the Unreal rules' Wow::Hunt (WowHunt.h/.cpp), plain C# (the
// server runs every animal; the clients only see them move). A herd animal grazes and wanders near
// its home, runs from a soldier it senses (less far when the soldier crouches or lies down) or a shot
// it hears, and is hit by the same hitscan as soldiers (a body capsule along its spine and a head
// sphere). A kill leaves a carcass to butcher once, for raw meat (cooked at a campfire).
// The kinds of animal are data (data/life/animals.json).
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Hunt
    {
        public class AnimalDef
        {
            public string Id = "";
            public double Health = 60.0;
            public double WalkSpeed = 1.2;     // m/s
            public double RunSpeed = 11.0;
            public double SenseRange = 45.0;   // m, a soldier standing
            public double CrouchSense = 0.55;  // share of it for a crouching soldier
            public double ProneSense = 0.3;
            public double HearShot = 150.0;    // m
            public double FleeSeconds = 8.0;   // running after the last scare
            public double Roam = 40.0;         // m from home it wanders
            // The body, in metres from the feet (forward is the way it faces).
            public double BodyHeight = 0.8;
            public double BodyLength = 1.1;
            public double BodyRadius = 0.28;
            public double HeadForward = 0.7;
            public double HeadHeight = 1.1;
            public double HeadRadius = 0.13;
            public string MeatItem = "item.meat_raw";
            public int Meat = 3;
            public double RespawnSeconds = 600.0;

            public AnimalDef Clone() => (AnimalDef)MemberwiseClone();
        }

        static bool Positive(double v) => WowMath.IsFinite(v) && v > 0.0;

        // Playable: an id, health > 0, speeds 0 < walk < run, senses > 0 with 0 < prone <= crouch <=
        // 1, a body, a known meat item, 1..20 of it.
        public static bool Valid(AnimalDef d) =>
            d != null && !string.IsNullOrEmpty(d.Id) && Positive(d.Health) && Positive(d.WalkSpeed) && Positive(d.RunSpeed) && d.WalkSpeed < d.RunSpeed
            && Positive(d.SenseRange) && Positive(d.CrouchSense) && Positive(d.ProneSense) && d.ProneSense <= d.CrouchSense && d.CrouchSense <= 1.0
            && Positive(d.HearShot) && Positive(d.FleeSeconds) && Positive(d.Roam) && Positive(d.BodyHeight) && Positive(d.BodyLength)
            && Positive(d.BodyRadius) && Positive(d.HeadHeight) && Positive(d.HeadRadius) && WowMath.IsFinite(d.HeadForward)
            && Items.Find(d.MeatItem) != null && d.Meat >= 1 && d.Meat <= 20 && Positive(d.RespawnSeconds);

        // How far `d` senses a soldier in `stance` (Movement.Stand / Crouch / Prone / Slide).
        public static double SenseRange(AnimalDef d, int stance)
        {
            if (stance == Movement.Prone)
            {
                return d.SenseRange * d.ProneSense;
            }
            return d.SenseRange * (stance == Movement.Crouch ? d.CrouchSense : 1.0);
        }

        // The ray `o` + t `d` (unit) against the animal at `feet` facing `yaw` (radians, as soldiers).
        public static Hit HitAnimal(Vec3 o, Vec3 d, Vec3 feet, double yaw, AnimalDef def, double maxDist)
        {
            double half = def.BodyLength * 0.5;
            Vec3 back = feet + WowMath.RotateYaw(new Vec3(0.0, def.BodyHeight, half), yaw);
            Vec3 front = feet + WowMath.RotateYaw(new Vec3(0.0, def.BodyHeight, -half), yaw);
            Vec3 headC = feet + WowMath.RotateYaw(new Vec3(0.0, def.HeadHeight, -def.HeadForward), yaw);
            double th = Hitscan.RaySphere(o, d, headC, def.HeadRadius);
            double tb = Hitscan.RayCapsule(o, d, back, front, def.BodyRadius);
            var best = new Hit();
            if (th >= 0.0 && th <= maxDist)
            {
                best = new Hit(true, th, true);
            }
            if (tb >= 0.0 && tb <= maxDist && (!best.Struck || tb < best.Dist))
            {
                best = new Hit(true, tb, false);
            }
            return best;
        }

        // The yaw that faces along flat `v` (0 when it is still).
        public static double YawOf(Vec3 v) => v.X == 0.0 && v.Z == 0.0 ? 0.0 : Math.Atan2(-v.X, -v.Z);

        public enum Mood
        {
            Graze,
            Walk,
            Flee,
            Dead,
        }

        public struct Threat
        {
            public Vec3 At;
            public int Stance;

            public Threat(Vec3 at, int stance)
            {
                At = at;
                Stance = stance;
            }
        }

        public struct Steer
        {
            public Vec3 Velocity;  // flat, m/s
            public double Yaw;
            public bool Moving;
        }

        // One animal: its health and its mind. Deterministic from its seed.
        public class Animal
        {
            readonly AnimalDef _d;
            readonly Vec3 _home;
            ulong _rng;
            Mood _state = Mood.Graze;
            double _hp;
            double _timer;
            double _heading;  // yaw it walks or runs along
            double _side;     // its swerve while it flees (chosen as the fright starts)
            double _yaw;
            Vec3 _fleeFrom;

            public Animal(AnimalDef def, Vec3 home, ulong seed)
            {
                _d = def.Clone();
                _home = home;
                _rng = seed;
                _hp = def.Health;
                _timer = 1.0 + Next01() * 4.0;
                _heading = Next01() * 2.0 * WowMath.Pi;
                _yaw = _heading;
            }

            public Mood GetMood() => _state;
            public bool IsAlive() => _state != Mood.Dead;
            public double Health() => _hp;
            public AnimalDef Def() => _d;

            double Next01()
            {
                ulong r = _rng;
                unchecked
                {
                    ++_rng;
                }
                return (WowMath.Mix(r) >> 11) * (1.0 / 9007199254740992.0);
            }

            void Scare(Vec3 feet, Vec3 from)
            {
                var away = new Vec3(feet.X - from.X, 0.0, feet.Z - from.Z);
                if (away.Length() < 1e-6)
                {
                    away = WowMath.Direction(Next01() * 2.0 * WowMath.Pi, 0.0);
                }
                // Away, a little to one side or the other (no two run the same line): the side chosen
                // once per fright, so it runs a steady line while the danger stays.
                if (_state != Mood.Flee)
                {
                    _side = (Next01() - 0.5) * 0.6;
                }
                _heading = YawOf(away) + _side;
                _fleeFrom = from;
                _state = Mood.Flee;
                _timer = _d.FleeSeconds;
            }

            static double Hypot(double a, double b) => Math.Sqrt(a * a + b * b);

            // A step of `dt` s at `feet`: the soldiers around it (`threats`), and whether a shot was
            // heard from `shotFrom` this step. What it wants to do.
            public Steer Step(double dt, Vec3 feet, IList<Threat> threats, bool shotHeard, Vec3 shotFrom)
            {
                var o = new Steer { Yaw = _yaw };
                if (_state == Mood.Dead || !(dt > 0.0) || !WowMath.IsFinite(dt))
                {
                    return o;
                }
                // The nearest soldier it senses, and a shot it heard: it runs (and keeps running while sensed).
                bool found = false;
                Threat near = default;
                double nearD = 0.0;
                if (threats != null)
                {
                    foreach (Threat t in threats)
                    {
                        double dist = Hypot(t.At.X - feet.X, t.At.Z - feet.Z);
                        if (dist <= SenseRange(_d, t.Stance) && (!found || dist < nearD))
                        {
                            found = true;
                            near = t;
                            nearD = dist;
                        }
                    }
                }
                if (found)
                {
                    Scare(feet, near.At);
                }
                else if (shotHeard && Hypot(shotFrom.X - feet.X, shotFrom.Z - feet.Z) <= _d.HearShot)
                {
                    Scare(feet, shotFrom);
                }
                _timer -= dt;
                double speed = 0.0;
                switch (_state)
                {
                    case Mood.Flee:
                        speed = _d.RunSpeed;
                        if (_timer <= 0.0)
                        {
                            _state = Mood.Graze;
                            _timer = 3.0 + Next01() * 5.0;
                            speed = 0.0;
                        }
                        break;
                    case Mood.Walk:
                        speed = _d.WalkSpeed;
                        if (_timer <= 0.0)
                        {
                            _state = Mood.Graze;
                            _timer = 3.0 + Next01() * 5.0;
                            speed = 0.0;
                        }
                        break;
                    case Mood.Graze:
                        if (_timer <= 0.0)
                        {
                            _state = Mood.Walk;
                            _timer = 4.0 + Next01() * 6.0;
                            // Too far from home: back toward it; else anywhere.
                            var toHome = new Vec3(_home.X - feet.X, 0.0, _home.Z - feet.Z);
                            _heading = toHome.Length() > _d.Roam ? YawOf(toHome) + (Next01() - 0.5) * 0.5 : Next01() * 2.0 * WowMath.Pi;
                            speed = _d.WalkSpeed;
                        }
                        break;
                    case Mood.Dead:
                        break;
                }
                if (speed > 0.0)
                {
                    o.Velocity = WowMath.Direction(_heading, 0.0) * speed;
                    o.Moving = true;
                    // It turns toward where it goes (quickly when running).
                    _yaw = WowMath.LerpAngle(_yaw, _heading, WowMath.Clamp(dt * (_state == Mood.Flee ? 8.0 : 3.0), 0.0, 1.0));
                }
                o.Yaw = _yaw;
                return o;
            }

            // Hit at `feet` for `damage` from `from`: true when this killed it (it runs from `from` otherwise).
            public bool Hurt(double damage, Vec3 feet, Vec3 from)
            {
                if (_state == Mood.Dead || !(damage > 0.0) || !WowMath.IsFinite(damage))
                {
                    return false;
                }
                _hp -= damage;
                if (_hp <= 0.0)
                {
                    _hp = 0.0;
                    _state = Mood.Dead;
                    return true;
                }
                Scare(feet, from);
                return false;
            }
        }

        // What a kill leaves: butchered once for its meat.
        public class Carcass
        {
            readonly AnimalDef _d;
            bool _done;

            public Carcass(AnimalDef def)
            {
                _d = def.Clone();
            }

            public bool Butchered() => _done;
            public AnimalDef Def() => _d;

            // Into `c`'s supplies; how many (0: already butchered).
            public int Butcher(Character c)
            {
                if (_done || !Valid(_d))
                {
                    return 0;
                }
                _done = true;
                Needs.AddItem(c, _d.MeatItem, _d.Meat);
                return _d.Meat;
            }
        }
    }
}
