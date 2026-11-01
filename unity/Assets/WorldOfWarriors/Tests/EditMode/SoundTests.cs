// Which sound plays when, in Unity: steps each stride by speed, the right recording for the ground,
// our own steps quieter, a landing thump, close and far shots, a crack only for a bullet passing the
// ear. The same checks as the Unreal rules' unreal/RulesTests/sound_tests.cpp, the same numbers and
// check messages. Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using NUnit.Framework;
using static Wow.Sound;

namespace Wow.Tests
{
    public class SoundTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        static void Eq(string got, string want, string what) => Assert.That(got == want, $"{what} (got \"{got}\", want \"{want}\")");

        // Steps heard walking 30 m at `speed` m/s, updated at 60 Hz.
        static int StepsOver30m(double speed, int stance = 0, bool sprint = false)
        {
            var s = new Strider();
            int steps = 0;
            var p = new Vec3();
            var v = new Vec3(0.0, 0.0, -speed);
            for (double walked = 0.0; walked <= 30.0; walked += speed / 60.0)
            {
                steps += s.Update(p, v, true, true, stance, sprint, Ground.Hard, false).Step ? 1 : 0;
                p = p + v * (1.0 / 60.0);
            }
            return steps;
        }

        [Test]
        public void SoundStepsByStride()
        {
            // 0.7 m + 0.08 m per m/s: a walk at 1.5 m/s is a step each 0.82 m, a sprint at 6.5 m/s each 1.22 m.
            Near(StrideLength(1.5), 0.82, "walking stride", 1e-12);
            Near(StrideLength(6.5), 1.22, "sprinting stride", 1e-12);
            int walk = StepsOver30m(1.5);
            int sprint = StepsOver30m(6.5, 0, true);
            Check(walk >= 35 && walk <= 37, "30 m walked: about 36 steps");
            Check(sprint >= 23 && sprint <= 25, "30 m sprinted: about 24 (longer strides)");
            var s = new Strider();
            s.Update(new Vec3(), new Vec3(), true, true, 0, false, Ground.Hard, false);
            Check(!s.Update(new Vec3(5.0, 0.0, 0.0), new Vec3(), true, true, 0, false, Ground.Hard, false).Step, "a teleport is no step");
            var dead = new Strider();
            dead.Update(new Vec3(), new Vec3(), true, false, 0, false, Ground.Hard, false);
            Check(!dead.Update(new Vec3(0.9, 0.0, 0.0), new Vec3(1.0, 0.0, 0.0), true, false, 0, false, Ground.Hard, false).Step, "the dead make no steps");
        }

        [Test]
        public void SoundStepLoudnessAndGround()
        {
            Near(StepVolumeDb(0, true, false), 2.0, "sprinting: loud", 1e-12);
            Near(StepVolumeDb(0, false, false), -3.0, "running", 1e-12);
            Near(StepVolumeDb(1, false, false), -8.0, "crouched", 1e-12);
            Near(StepVolumeDb(2, false, false), -14.0, "prone", 1e-12);
            Near(StepVolumeDb(0, false, true), -21.0, "our own: well under the others'", 1e-12);
            Check(GroundFor("road", false) == Ground.Hard && GroundFor("rock", false) == Ground.Hard && GroundFor("gravel", false) == Ground.Hard,
                "boots on hard ground");
            Check(GroundFor("sand", false) == Ground.Soft && GroundFor("grass", false) == Ground.Soft, "a crunch on sand and grass");
            Check(GroundFor("sand", true) == Ground.Indoor, "tile indoors");
            Eq(StepKey(Ground.Hard, 3), "footstep_boots_003", "boots take 3");
            Eq(StepKey(Ground.Soft, 12), "footstep_gravel_002", "gravel takes wrap (ten of them)");
            Eq(StepKey(Ground.Indoor, -1), "footstep_tile_008", "any take");
        }

        [Test]
        public void SoundLandingAndDust()
        {
            var s = new Strider();
            s.Update(new Vec3(0.0, 3.0, 0.0), new Vec3(), false, true, 0, false, Ground.Soft, false);
            s.Update(new Vec3(0.0, 1.0, 0.0), new Vec3(0.0, -7.0, 0.0), false, true, 0, false, Ground.Soft, false);
            Footstep l = s.Update(new Vec3(0.0, 0.0, 0.0), new Vec3(), true, true, 0, false, Ground.Soft, false);
            Check(l.Step && l.Landing, "a fall of 7 m/s lands with a thump");
            Near(l.Dust, 7.0 / 6.0, "and a cloud in the sand", 1e-12);
            var small = new Strider();
            small.Update(new Vec3(), new Vec3(), false, true, 0, false, Ground.Hard, false);
            small.Update(new Vec3(), new Vec3(0.0, -2.0, 0.0), false, true, 0, false, Ground.Hard, false);
            Check(!small.Update(new Vec3(), new Vec3(), true, true, 0, false, Ground.Hard, false).Landing, "a little hop does not");
            // Running in sand kicks dust; on the road it does not.
            double DustAt(Ground g, bool sprint)
            {
                var r = new Strider();
                double d = 0.0;
                var p = new Vec3();
                for (int i = 0; i < 120; ++i)
                {
                    d = Math.Max(d, r.Update(p, new Vec3(6.0, 0.0, 0.0), true, true, 0, sprint, g, false).Dust);
                    p.X += 0.1;
                }
                return d;
            }
            Near(DustAt(Ground.Soft, true), 0.75, "sprinting in sand", 1e-12);
            Near(DustAt(Ground.Soft, false), 0.5, "running in sand", 1e-12);
            Check(DustAt(Ground.Hard, true) == 0.0, "none on the road");
        }

        [Test]
        public void SoundShotsAndCracks()
        {
            Eq(GunshotKey("rifle", 10.0, false), "rifle_close", "near: close");
            Eq(GunshotKey("rifle", 60.0, false), "rifle_far", "beyond 45 m: far");
            Eq(GunshotKey("sniper", 300.0, true), "sniper_close", "our own: always close");
            Eq(GunshotKey(WeaponData.Rifle().SoundKind, 1.0, false), "rifle_close", "a weapon without a sound uses its id");
            Near(Delay(343.0), 1.0, "343 m: heard a second later", 1e-12);
            Check(Delay(0.0) == 0.0 && Delay(-3.0) == 0.0, "none at the ear");
            Check(NearMiss(new Vec3(0.0, 1.6, 0.0), new Vec3(0.0, 1.6, -100.0), new Vec3(1.0, 1.6, -40.0), out Vec3 w) && Math.Abs(w.Z + 40.0) < 1e-9,
                "a bullet 1 m away cracks where it passed");
            Check(!NearMiss(new Vec3(0.0, 1.6, 0.0), new Vec3(0.0, 1.6, -100.0), new Vec3(4.0, 1.6, -40.0), out w), "4 m away: no crack");
            Check(!NearMiss(new Vec3(0.0, 1.6, 0.0), new Vec3(0.0, 1.6, -100.0), new Vec3(0.0, 1.6, 0.5), out w), "not the shooter's own ear");
            Check(!NearMiss(new Vec3(0.0, 1.6, 0.0), new Vec3(0.0, 1.6, -40.0), new Vec3(0.0, 1.6, -40.0), out w), "not one that ends at the ear (a hit)");
            Eq(CrackKey(0), "crack_1", "cracks 1-3");
            Eq(CrackKey(5), "crack_3", "wrapped");
        }

        [Test]
        public void SoundWindAndThePlace()
        {
            Near(EnclosureOf(false, 8), 0.0, "no roof: open, whatever the walls");
            Near(EnclosureOf(true, 3), 0.35, "a roof and open sides: covered");
            Near(EnclosureOf(true, WallsRound), 1.0, "a roof and walls round: inside");
            Near(WindDb(0.0, 0.75, 0.0), -8.0, "the open in a fair wind: the test bed's -8 dB");
            Check(WindDb(1.0, 0.75, 0.0) < WindDb(0.35, 0.75, 0.0) && WindDb(0.35, 0.75, 0.0) < WindDb(0.0, 0.75, 0.0), "walls muffle it");
            Check(WindDb(0.0, 0.0, 0.0) < WindDb(0.0, 1.0, 0.0), "a gale is louder than a calm");
            Near(WindDb(0.0, 1.0, 1.0) - WindDb(0.0, 1.0, 0.0), 4.0, "a sandstorm louder still");
            Check(WowMath.IsFinite(WindDb(double.NaN, double.NaN, double.NaN)), "no numbers: a number");
        }
    }
}
