// World of Warriors: which sound plays when (client presentation only), the Unreal rules' Wow::Sound
// (WowSound.h/.cpp, itself the Godot test bed's range.gd _footsteps / near misses, range_fx.gd), same
// numbers, plus the time sound takes to arrive (a far shot is heard after its flash).
// - Footsteps: one each stride (0.7 m + 0.08 m per m/s of speed), louder sprinting, quieter walking,
//   crouched and prone; our own well under the others' (an enemy's are what matter). Boots on hard
//   ground (road, rock, gravel, metal), gravel crunch on sand and grass, tile indoors; a landing after
//   a fall of more than 3 m/s thumps and throws up dust in the sand.
// - Gunshots: our own close; others' close within 45 m, the far recording beyond it.
// - A near miss: a bullet passing within 2.5 m of the ear cracks where it passed closest.
// The names are the sound set's keys (the files under assets/audio/, see docs/ASSETS.md). Plain C#.
using System;
using System.Collections.Generic;

namespace Wow
{
    public static class Sound
    {
        public const double FarShot = 45.0;        // metres: beyond, the far recording
        public const double SpeedOfSound = 343.0;  // m/s, dry air at 20 °C
        public const double CrackWithin = 2.5;     // metres from the ear
        public const double LandingFall = 3.0;     // m/s down on touching the ground: a landing thump
        public const double RunDustSpeed = 4.0;    // m/s: running in sand kicks some up
        public const double TeleportStep = 2.0;    // metres in one update: moved, not walked (no step)
        public const int BootTakes = 9;
        public const int GravelTakes = 10;
        public const int TileTakes = 9;
        public const int CrackTakes = 3;

        public enum Ground { Soft = 0, Hard = 1, Indoor = 2 }

        // (The C++ Sound::Step: a C# member cannot share its type's name, so the type is Footstep and
        // its bStep is Step.)
        public struct Footstep
        {
            public bool Step;
            public bool Landing;
            public double VolumeDb;
            public double Dust;  // 0 none; else the strength of the cloud (sand only)
        }

        public struct Cue
        {
            public string Key;
            public double Delay;
            public double VolumeDb;

            public Cue(string key, double delay, double volumeDb)
            {
                Key = key;
                Delay = delay;
                VolumeDb = volumeDb;
            }
        }

        static int Wrapped(int take, int count)
        {
            int m = take % count;
            return m < 0 ? m + count : m;
        }

        static string Numbered(string stem, int take, int count) => stem + "_" + Wrapped(take, count).ToString("D3");

        // Hard under the boots: the rules' surface names ("road", "rock" ...; "metal" too).
        public static Ground GroundFor(string surface, bool indoor)
        {
            if (indoor)
            {
                return Ground.Indoor;
            }
            return surface == "road" || surface == "rock" || surface == "gravel" || surface == "metal" || surface == "concrete" ? Ground.Hard : Ground.Soft;
        }

        public static double StrideLength(double speed) => 0.7 + 0.08 * Math.Max(speed, 0.0);

        public static double StepVolumeDb(int stance, bool sprinting, bool own)
        {
            double db = stance == 2 ? -14.0 : (stance == 1 ? -8.0 : (sprinting ? 2.0 : -3.0));
            return own ? db - 18.0 : db;
        }

        // One walker's footsteps, updated as it moves (any rate).
        public class Strider
        {
            bool _started;
            Vec3 _last;
            double _walked;
            double _fall;

            public Strider Clone() => (Strider)MemberwiseClone();

            // `feet` metres; `velocity` m/s; `stance` Movement's (0 stand, 1 crouch, 2 prone); `own`:
            // the listener's own body.
            public Footstep Update(Vec3 feet, Vec3 velocity, bool grounded, bool alive, int stance, bool sprinting, Ground under, bool own)
            {
                var o = new Footstep();
                if (!_started)
                {
                    _started = true;
                    _last = feet;
                    return o;
                }
                double moved = Math.Sqrt((feet.X - _last.X) * (feet.X - _last.X) + (feet.Z - _last.Z) * (feet.Z - _last.Z));
                _last = feet;
                if (alive && !grounded)
                {
                    _fall = Math.Max(_fall, -velocity.Y);
                    return o;
                }
                // Back on the ground after a jump, a drop or a dive: a thump (and a cloud in the sand).
                if (alive && _fall > LandingFall && moved <= TeleportStep)
                {
                    o.Step = true;
                    o.Landing = true;
                    o.VolumeDb = own ? -6.0 : 0.0;
                    o.Dust = under == Ground.Soft ? WowMath.Clamp(_fall / 6.0, 0.8, 1.6) : 0.0;
                    _fall = 0.0;
                    _walked = 0.0;
                    return o;
                }
                _fall = 0.0;
                if (!alive || moved > TeleportStep)
                {
                    return o;
                }
                _walked += moved;
                double speed = Math.Sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z);
                double stride = StrideLength(speed);
                if (_walked < stride)
                {
                    return o;
                }
                _walked -= stride;
                o.Step = true;
                o.VolumeDb = StepVolumeDb(stance, sprinting, own);
                if (under == Ground.Soft && speed > RunDustSpeed && stance == 0)
                {
                    o.Dust = sprinting ? 0.75 : 0.5;
                }
                return o;
            }
        }

        // Sound set keys. `take` picks among the recordings (any number; wrapped).
        public static string StepKey(Ground under, int take)
        {
            switch (under)
            {
                case Ground.Indoor: return Numbered("footstep_tile", take, TileTakes);
                case Ground.Hard: return Numbered("footstep_boots", take, BootTakes);
            }
            return Numbered("footstep_gravel", take, GravelTakes);
        }

        public static string GunshotKey(string kind, double distance, bool own) => kind + (!own && distance > FarShot ? "_far" : "_close");

        public static string CrackKey(int take) => "crack_" + (Wrapped(take, CrackTakes) + 1);

        // Seconds a sound takes to reach an ear `distance` metres away.
        public static double Delay(double distance) => distance > 0.0 ? distance / SpeedOfSound : 0.0;

        // The weapon's handling heard by its holder (range.gd _local_effects): the magazine out at
        // the start of a reload and in at 55% of it, the bolt at 85% when it was empty; the click of
        // an empty gun; a weapon drawn; a grenade's pin; a shotgun shell going in; the pump 0.28 s
        // after each shot of a pump gun. `held` is the weapon after the step.
        public static List<Cue> Handling(LoadoutStepResult step, WeaponSim held)
        {
            var o = new List<Cue>();
            if (step.ReloadStarted)
            {
                double total = held.ReloadLeft;
                o.Add(new Cue("mag_out", 0.0, -4.0));
                o.Add(new Cue("mag_in", total * 0.55, -3.0));
                if (held.Ammo == 0)
                {
                    o.Add(new Cue("bolt", total * 0.85, -3.0));
                }
            }
            if (step.Dry)
            {
                o.Add(new Cue("dry_fire", 0.0, -6.0));
            }
            if (step.Switched)
            {
                o.Add(new Cue("weapon_draw", 0.0, -8.0));
            }
            if (step.Pin)
            {
                o.Add(new Cue("pin_pull", 0.0, -6.0));
            }
            if (step.RoundIn)
            {
                o.Add(new Cue("shell_in", 0.0, -6.0));
            }
            if (held.Data.ReloadPerRound)
            {
                for (int i = 0; i < step.Fired; ++i)
                {
                    o.Add(new Cue("pump", 0.28, -5.0));
                }
            }
            return o;
        }

        // The hit marker's sound for the shooter (range_hud.gd): a kill, else a head, else a body.
        public static Cue HitCue(bool head, bool killed) =>
            killed ? new Cue("kill", 0.0, -3.0) : new Cue(head ? "hit_head" : "hit_body", 0.0, -6.0);

        // Whether a bullet from `from` to `to` passes close to `ear` (not its own shooter's: it must
        // have travelled a little first, and not end at the ear); `where` the closest point on its way.
        public static bool NearMiss(Vec3 from, Vec3 to, Vec3 ear, out Vec3 where)
        {
            Vec3 seg = to - from;
            double l2 = seg.Dot(seg);
            double t = WowMath.Clamp((ear - from).Dot(seg) / Math.Max(l2, 0.001), 0.0, 1.0);
            where = from + seg * t;
            return t > 0.05 && t < 0.999 && (where - ear).Length() < CrackWithin;
        }

        // The place round the listener (scenes/range/ambience.gd): open (no roof over it), covered (a
        // roof, open sides: a souq), inside (a roof and walls nearly all round: WallsRound of WallRays
        // rays meet a wall). Its enclosure: 0, 0.35, 1.
        public const double RoofRay = 10.0;   // metres up for a roof
        public const double WallRay = 12.5;   // metres round for a wall
        public const int WallRays = 8;
        public const int WallsRound = 7;
        public static readonly double[] WallHeights = { -0.7, 1.0 };  // from the eye: under sills, over lintels
        public const double PlaceEvery = 0.25;  // seconds between looks

        public static double EnclosureOf(bool roof, int wallsHit)
        {
            if (!roof)
            {
                return 0.0;
            }
            return wallsHit >= WallsRound ? 1.0 : 0.35;
        }

        // The wind's loop (dB): -8 in the open as the test bed, -20 heard through walls; quieter in a
        // calm (-6 dB), louder in a gale (+2 dB) and a sandstorm (+4 dB more). `strength`
        // Wind.Strength 0..1.
        public static double WindDb(double enclosure, double strength, double dust)
        {
            double e = WowMath.IsFinite(enclosure) ? Math.Min(Math.Max(enclosure, 0.0), 1.0) : 0.0;
            double s = WowMath.IsFinite(strength) ? Math.Min(Math.Max(strength, 0.0), 1.0) : 0.0;
            double d = WowMath.IsFinite(dust) ? Math.Min(Math.Max(dust, 0.0), 1.0) : 0.0;
            return (-8.0 + (-20.0 + 8.0) * e) + (-6.0 + 8.0 * s) + 4.0 * d;
        }
    }
}
