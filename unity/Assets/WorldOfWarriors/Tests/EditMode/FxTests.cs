// How things look and the weapon's handling sounds, in Unity: tracers fly and vanish, each surface has
// its puff and sound, holes not in flesh, dust drifts with the wind, the blast's layers, the scorch
// fades; a reload's magazine out / in / bolt at the test bed's times, the pump after a pump gun's
// shot, the hit markers. The same checks as the Unreal rules' unreal/RulesTests/fx_tests.cpp, the
// same numbers and check messages. Plain NUnit: they also run outside Unity (unity/RulesCi,
// `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    public class FxTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        static void Eq(string got, string want, string what) => Assert.That(got == want, $"{what} (got \"{got}\", want \"{want}\")");

        [Test]
        public void FxTracerFliesAndEnds()
        {
            var t = new Fx.Tracer();
            Check(!t.Start(new Vec3(0.0, 1.6, 0.0), new Vec3(0.0, 1.6, -0.5)), "under a metre: nothing to draw");
            Check(t.Start(new Vec3(0.0, 1.6, 0.0), new Vec3(0.0, 1.6, -100.0)), "a 100 m shot");
            Check(t.Step(0.0, out Vec3 head, out Vec3 tail) && Math.Abs(head.Z + Fx.TracerStart) < 1e-9, "it starts ahead of the muzzle");
            Check(t.Step(0.1, out head, out tail), "flying");
            Near(-head.Z, Fx.TracerStart + 42.0, "420 m/s", 1e-9);
            Near(head.Z - tail.Z, -Fx.TracerLength, "a 2.2 m streak", 1e-9);
            int frames = 0;
            while (t.Step(1.0 / 60.0, out head, out tail))
            {
                Check(head.Z >= -100.0 - 1e-9, "never past the end");
                ++frames;
            }
            Check(!t.Active() && frames > 0 && frames < 20, "gone soon after reaching the end");
        }

        [Test]
        public void FxImpactsBySurface()
        {
            Check(Fx.SurfaceFor("sand") == Fx.Surface.Sand && Fx.SurfaceFor("grass") == Fx.Surface.Sand, "sand and grass");
            Check(Fx.SurfaceFor("road") == Fx.Surface.Concrete && Fx.SurfaceFor("rock") == Fx.Surface.Concrete, "road and rock");
            Check(Fx.SurfaceFor("metal") == Fx.Surface.Metal && Fx.SurfaceFor("flesh") == Fx.Surface.Flesh, "metal, flesh");
            Check(Fx.SurfaceFor("sky") == Fx.Surface.None, "nothing");
            Fx.Impact sand = Fx.ImpactFor(Fx.Surface.Sand);
            Fx.Impact metal = Fx.ImpactFor(Fx.Surface.Metal);
            Fx.Impact flesh = Fx.ImpactFor(Fx.Surface.Flesh);
            Check(sand.Look.Count == 14 && sand.Look.Size > metal.Look.Size, "a sand puff: many, big");
            Check(metal.Look.Additive && metal.Look.Life < 0.2, "sparks: bright and quick");
            Check(!flesh.Hole && sand.Hole && metal.Hole, "holes, but not in flesh");
            Check(flesh.Look.From.R > flesh.Look.From.G * 5.0, "blood is red");
            Eq(Fx.ImpactSoundKey(metal, 7), "impact_metal_3", "five metal takes");
            Eq(Fx.ImpactSoundKey(sand, 3), "impact_sand_2", "two sand takes");
            Check(Fx.ImpactSoundKey(Fx.ImpactFor(Fx.Surface.None), 1).Length == 0, "nothing struck: silence");
            var r = new Fx.Ring(3);
            Check(r.Next() == 0 && r.Next() == 1 && r.Next() == 2 && r.Next() == 0, "the oldest hole is reused");
        }

        [Test]
        public void FxDustBlastScorch()
        {
            var none = new Vec3();
            Fx.Puff d = Fx.Dust(1.0, none, new Vec3(5.0, 0.0, 0.0));
            Near(d.Gravity.X, 4.0, "the wind carries dust off (0.8 per m/s)", 1e-12);
            Check(d.Spread == 90.0 && Fx.Dust(1.0, new Vec3(3.0, 0.0, 0.0), none).Spread == 70.0, "a runner's dust trails narrower");
            Check(Fx.Dust(1.6, none, none).SpeedMax > Fx.Dust(0.5, none, none).SpeedMax, "a harder landing throws more");
            Fx.BlastLayer[] l = Fx.BlastLayers(new Vec3(4.0, 0.0, 0.0));
            Check(l[0].Look.Additive && !l[0].WindCarried, "the fireball: bright, not blown");
            Check(l[1].WindCarried && l[1].Look.Gravity.X > 0.0 && l[1].Look.Gravity.Y > 0.0, "the smoke rises and drifts");
            Check(l[2].Look.Flat > 0.9, "dust rolls out low");
            Check(l[3].Look.Gravity.Y < -9.0 && !l[3].WindCarried, "grit falls back");
            Near(Fx.ScorchAlpha(10.0), 1.0, "the scorch stays dark for half its time", 1e-12);
            Near(Fx.ScorchAlpha(22.5), 0.5, "then fades", 1e-12);
            Near(Fx.ScorchAlpha(40.0), 0.0, "and is gone", 1e-12);
        }

        [Test]
        public void SoundHandlingCues()
        {
            // An empty rifle: Reload starts, the cues at the test bed's shares of the reload time.
            var l = new Loadout(new[] { WeaponData.Rifle(), WeaponData.Pistol() });
            l.Current.Ammo = 0;
            var input = new Input();
            input.Buttons = Input.Reload;
            LoadoutStepResult r = l.Step(input, 1.0 / 60.0, 0.0, true, false, 4.6, 1);
            Check(r.ReloadStarted, "reloading");
            List<Sound.Cue> cues = Sound.Handling(r, l.Current);
            Check(cues.Count == 3, "out, in, bolt (it was empty)");
            double total = l.Current.ReloadLeft;
            Check(cues[0].Key == "mag_out" && cues[0].Delay == 0.0, "the magazine out at once");
            Check(cues[1].Key == "mag_in" && Math.Abs(cues[1].Delay - total * 0.55) < 1e-9, "in at 55%");
            Check(cues[2].Key == "bolt" && Math.Abs(cues[2].Delay - total * 0.85) < 1e-9, "the bolt at 85%");
            var shot = new LoadoutStepResult();
            shot.Fired = 1;
            shot.Dry = true;
            var pump = new WeaponSim(WeaponData.Shotgun());
            List<Sound.Cue> p = Sound.Handling(shot, pump);
            Check(p.Count == 2 && p[0].Key == "dry_fire" && p[1].Key == "pump" && Math.Abs(p[1].Delay - 0.28) < 1e-12,
                "a pump gun's slide after its shot");
            Check(Sound.Handling(shot, new WeaponSim(WeaponData.Rifle())).Count == 1, "a rifle has no pump");
        }

        [Test]
        public void SoundHitMarkers()
        {
            Eq(Sound.HitCue(false, false).Key, "hit_body", "a body");
            Eq(Sound.HitCue(true, false).Key, "hit_head", "a head");
            Eq(Sound.HitCue(true, true).Key, "kill", "a kill, head or not");
            Check(Sound.HitCue(false, true).VolumeDb > Sound.HitCue(false, false).VolumeDb, "the kill is the louder");
        }
    }
}
