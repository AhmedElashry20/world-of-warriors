// World of Warriors: how shots, impacts, dust and blasts look (client presentation only), the Unreal
// rules' Wow::Fx (WowFx.h/.cpp), plain C#. Ported from the Godot test bed (scenes/range/range_fx.gd),
// same numbers. The engine draws them with one generic puff effect driven by these numbers, a beam
// for the tracer, decals for holes and scorch marks, and a short light for the muzzle flash.
using System;

namespace Wow
{
    public static class Fx
    {
        // ---- Tracers: a streak flying at TracerSpeed from a little ahead of the muzzle ------------
        public const double TracerSpeed = 420.0;  // m/s (slower than a bullet, so the eye can follow it)
        public const double TracerLength = 2.2;   // metres
        public const double TracerStart = 1.5;    // metres ahead of the muzzle (not over the sight)
        public const int MaxTracers = 24;

        public class Tracer
        {
            Vec3 _from;
            Vec3 _dir;
            double _travelled;
            double _total;
            bool _active;

            // False when the shot is shorter than a metre (nothing to draw).
            public bool Start(Vec3 from, Vec3 to)
            {
                Vec3 d = to - from;
                _total = d.Length();
                _active = _total >= 1.0;
                if (_active)
                {
                    _from = from;
                    _dir = d * (1.0 / _total);
                    _travelled = TracerStart;
                }
                return _active;
            }

            // Moves it on; false once it has gone past its end (hide it). `head`/`tail`: the streak now.
            public bool Step(double dt, out Vec3 head, out Vec3 tail)
            {
                head = new Vec3();
                tail = new Vec3();
                if (!_active)
                {
                    return false;
                }
                _travelled += TracerSpeed * Math.Max(dt, 0.0);
                if (_travelled - TracerLength > _total)
                {
                    _active = false;
                    return false;
                }
                head = _from + _dir * Math.Min(_travelled, _total);
                tail = _from + _dir * Math.Max(_travelled - TracerLength, 0.0);
                return true;
            }

            public bool Active() => _active;
        }

        // ---- Impacts --------------------------------------------------------------------------
        public enum Surface { None = 0, Sand = 1, Concrete = 2, Flesh = 3, Metal = 4 }

        // What a bullet struck, by the rules' surface names (a character: Flesh).
        public static Surface SurfaceFor(string name)
        {
            switch (name)
            {
                case "flesh":
                case "body":
                    return Surface.Flesh;
                case "metal":
                    return Surface.Metal;
                case "road":
                case "rock":
                case "gravel":
                case "concrete":
                    return Surface.Concrete;
                case "sand":
                case "grass":
                case "water":
                    return Surface.Sand;
                default:
                    return Surface.None;
            }
        }

        public struct Colour
        {
            public double R, G, B, A;

            public Colour(double r, double g, double b, double a)
            {
                R = r;
                G = g;
                B = b;
                A = a;
            }

            public static Colour White => new Colour(1.0, 1.0, 1.0, 1.0);
        }

        // One burst of the generic puff: `Count` cards living `Life` s, thrown out at
        // SpeedMin..SpeedMax m/s within `Spread` degrees of the direction, `Size` metres, pulled by
        // `Gravity` (m/s², up +).
        public class Puff
        {
            public int Count;
            public double Life;
            public Colour From = Colour.White;
            public Colour To = Colour.White;
            public double SpeedMin;
            public double SpeedMax;
            public double Size;
            public double Spread = 35.0;
            public Vec3 Gravity = new Vec3(0.0, -6.0, 0.0);
            public bool Additive;
            public double Flat;  // > 0 keeps it near the ground (a ring rolling outwards)

            public Puff Clone() => (Puff)MemberwiseClone();
        }

        public class Impact
        {
            public Puff Look = new Puff();
            public string SoundStem = "";  // "impact_sand" -> impact_sand_1 .. _<Takes>
            public int SoundTakes;
            public double VolumeDb;
            public bool Hole;              // a bullet hole decal (not in flesh)
        }

        static Puff Burst(int count, double life, Colour c, double vMin, double vMax, double size) => new Puff
        {
            Count = count, Life = life, From = c, To = new Colour(c.R, c.G, c.B, 0.0), SpeedMin = vMin, SpeedMax = vMax, Size = size,
        };

        public static Impact ImpactFor(Surface s)
        {
            var i = new Impact();
            switch (s)
            {
                case Surface.Sand:
                    i.Look = Burst(14, 0.7, new Colour(0.62, 0.5, 0.36, 0.85), 1.5, 3.5, 1.6);
                    i.SoundStem = "impact_sand";
                    i.SoundTakes = 2;
                    i.VolumeDb = -6.0;
                    i.Hole = true;
                    break;
                case Surface.Concrete:
                    i.Look = Burst(12, 0.5, new Colour(0.7, 0.68, 0.64, 0.8), 2.0, 5.0, 1.2);
                    i.SoundStem = "impact_concrete";
                    i.SoundTakes = 2;
                    i.VolumeDb = -4.0;
                    i.Hole = true;
                    break;
                case Surface.Flesh:
                    i.Look = Burst(10, 0.35, new Colour(0.45, 0.04, 0.03, 0.9), 0.8, 2.2, 1.0);
                    i.SoundStem = "impact_flesh";
                    i.SoundTakes = 2;
                    i.VolumeDb = -2.0;
                    i.Hole = false;
                    break;
                case Surface.Metal:
                    // Sparks: few, small, bright, quick, falling.
                    i.Look = Burst(8, 0.12, new Colour(1.0, 0.82, 0.45, 1.0), 3.0, 7.0, 0.35);
                    i.Look.Additive = true;
                    i.SoundStem = "impact_metal";
                    i.SoundTakes = 5;
                    i.VolumeDb = -4.0;
                    i.Hole = true;
                    break;
                case Surface.None:
                    break;
            }
            return i;
        }

        public static string ImpactSoundKey(Impact i, int take)
        {
            if (i.SoundTakes <= 0)
            {
                return "";
            }
            int m = ((take % i.SoundTakes) + i.SoundTakes) % i.SoundTakes;
            return i.SoundStem + "_" + (m + 1).ToString(System.Globalization.CultureInfo.InvariantCulture);
        }

        public const int MaxHoles = 64;
        public const double HoleSize = 0.09;  // metres across

        // A ring of `n` slots reused oldest first (bullet holes, puffs).
        public class Ring
        {
            readonly int _n;
            int _at;

            public Ring(int n)
            {
                _n = n > 0 ? n : 1;
            }

            public int Next()
            {
                int i = _at;
                _at = (_at + 1) % _n;
                return i;
            }
        }

        // ---- Dust: feet in the sand, a landing, carried by the wind ------------------------------
        public const double WindPush = 0.8;  // m/s² of drift per m/s of wind

        public static Puff Dust(double strength, Vec3 carried, Vec3 wind)
        {
            // range_fx.gd's dust: 18 cards, 1.5 s, 0.4 m (scaled 0.5..1.1 by the strength), kept low.
            var p = new Puff
            {
                Count = 18, Life = 1.5, Flat = 0.7, From = new Colour(0.9, 0.82, 0.68, 0.42), To = new Colour(0.9, 0.82, 0.68, 0.0),
            };
            double s = Math.Max(strength, 0.0);
            p.SpeedMin = 0.3 * s;
            p.SpeedMax = 1.0 * s;
            p.Size = 0.4 * 1.1 * s;
            double flat = Math.Sqrt(carried.X * carried.X + carried.Z * carried.Z);
            p.Spread = flat > 1.0 ? 70.0 : 90.0;
            p.Gravity = new Vec3(wind.X * WindPush, 0.1, wind.Z * WindPush);
            return p;
        }

        // ---- The muzzle flash: a short light (and a flash card) ---------------------------------
        public const double FlashTime = 0.05;      // seconds
        public const double FlashSize = 0.35;      // metres
        public const double FlashLightTime = 0.06; // seconds the light lasts
        public const double FlashLightRange = 4.0; // metres it lights

        // ---- A grenade's blast: four layers, a flash, three lights and a scorch mark ---------------
        public class BlastLayer
        {
            public double Height;  // metres over the point
            public Puff Look = new Puff();
            public bool WindCarried;
        }

        struct Row
        {
            public double H;
            public int Count;
            public double Life;
            public Colour From, To;
            public double VMin, VMax, Size, Rise;
            public bool Additive;
            public double Flat;

            public Row(double h, int count, double life, Colour from, Colour to, double vMin, double vMax, double size, double rise, bool additive, double flat)
            {
                H = h;
                Count = count;
                Life = life;
                From = from;
                To = to;
                VMin = vMin;
                VMax = vMax;
                Size = size;
                Rise = rise;
                Additive = additive;
                Flat = flat;
            }
        }

        // [height, count, life, from, to, vmin, vmax, size, gravity, additive, flat] as range_fx.gd's
        // BLAST_LAYERS: a fireball; smoke and dust rising and thinning; dust rolling out along the
        // ground; grit thrown up and falling back.
        static readonly Row[] Rows =
        {
            new Row(0.5, 22, 0.4, new Colour(2.0, 1.1, 0.45, 0.95), new Colour(0.6, 0.25, 0.05, 0.0), 1.5, 5.0, 2.6, 0.0, true, 0.0),
            new Row(0.6, 36, 4.0, new Colour(0.42, 0.38, 0.32, 0.5), new Colour(0.55, 0.51, 0.45, 0.0), 2.0, 6.0, 4.0, 0.5, false, 0.0),
            new Row(0.2, 24, 2.4, new Colour(0.62, 0.52, 0.38, 0.55), new Colour(0.66, 0.58, 0.46, 0.0), 6.0, 10.0, 2.6, 0.0, false, 0.92),
            new Row(0.1, 40, 1.1, new Colour(0.18, 0.15, 0.11, 1.0), new Colour(0.18, 0.15, 0.11, 0.0), 6.0, 14.0, 0.12, -9.8, false, 0.0),
        };

        // Always four.
        public static BlastLayer[] BlastLayers(Vec3 wind)
        {
            var o = new BlastLayer[4];
            for (int i = 0; i < 4; ++i)
            {
                Row r = Rows[i];
                var l = new BlastLayer { Height = r.H };
                l.Look.Count = r.Count;
                l.Look.Life = r.Life;
                l.Look.From = r.From;
                l.Look.To = r.To;
                l.Look.SpeedMin = r.VMin;
                l.Look.SpeedMax = r.VMax;
                l.Look.Size = r.Size;
                l.Look.Spread = 180.0;
                l.Look.Additive = r.Additive;
                l.Look.Flat = r.Flat;
                // Smoke and dust (not the fireball or the falling grit) drift with the wind.
                l.WindCarried = !r.Additive && r.Rise >= 0.0;
                l.Look.Gravity = l.WindCarried ? new Vec3(wind.X * WindPush, r.Rise, wind.Z * WindPush) : new Vec3(0.0, r.Rise, 0.0);
                o[i] = l;
            }
            return o;
        }

        public const double BlastFlashSize = 6.0;
        public const double BlastFlashTime = 0.1;
        public const double ScorchTime = 30.0;
        public const double ScorchSize = 3.2;

        // How dark the scorch mark still is `age` seconds on (full for half its time, then fading).
        public static double ScorchAlpha(double age)
        {
            if (age <= ScorchTime * 0.5)
            {
                return 1.0;
            }
            return WowMath.Clamp(1.0 - (age - ScorchTime * 0.5) / (ScorchTime * 0.5), 0.0, 1.0);
        }
    }
}
