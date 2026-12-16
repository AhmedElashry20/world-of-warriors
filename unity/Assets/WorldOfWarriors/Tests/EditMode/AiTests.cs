// Enemy AI in Unity (PROJECT_NOTES.md section 4): senses, the state machine, retreat by morale. The same
// checks as the Unreal rules' unreal/RulesTests/ai_tests.cpp, the same numbers and check messages.
// Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;
using static Wow.Ai;

namespace Wow.Tests
{
    public class AiTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        sealed class Open : IAiWorld
        {
            public bool Clear(Vec3 from, Vec3 to) => true;
        }

        sealed class Wall : IAiWorld
        {
            public bool Clear(Vec3 from, Vec3 to) => false;
        }

        static Contact At(double x, double z, int id = 1) => new Contact { Id = id, Position = new Vec3(x, 0.0, z) };

        static Contact[] Few(params Contact[] c) => c;

        static readonly Contact[] Nobody = new Contact[0];
        static readonly Vec3[] Nowhere = new Vec3[0];
        static readonly Vec3 Eye = new Vec3(0.0, 1.6, 0.0);
        static readonly Vec3 Me = new Vec3(0.0, 0.0, 0.0);

        [Test]
        public void AiSightRanges()
        {
            Contact c = At(0, -50);
            Near(SightRangeFor(c, false), 75.0, "a standing average player is seen at 75 m by day");
            Near(SightRangeFor(c, true), 75.0 * 0.45, "less at night");
            c.Stance = 1;
            Near(SightRangeFor(c, false), 75.0 * 0.7, "less against a crouched player");
            c.Stance = 2;
            Near(SightRangeFor(c, false), 75.0 * 0.45, "less still against a prone one");
            c.Stance = 0;
            c.Tactical = 15.0;
            Near(SightRangeFor(c, false), 75.0 * 0.7, "a tactically aware player is harder to spot");
            c.Tactical = 50.0;
            Near(SightRangeFor(c, false), 75.0 * Senses.TacticalFloor, "but never invisible");
            c.SpawnProtected = true;
            Check(SightRangeFor(c, false) == 0.0, "a player just back is left alone");
        }

        [Test]
        public void AiSeesOnlyInConeAndLine()
        {
            var o = new Open();
            var w = new Wall();
            Check(CanSee(Eye, 0.0, At(0, -50), false, false, o), "ahead at 50 m: seen");
            Check(!CanSee(Eye, 0.0, At(0, 50), false, false, o), "behind at 50 m: not seen");
            Check(CanSee(Eye, 0.0, At(0, 5), false, false, o), "behind but within 7 m: noticed");
            Check(!CanSee(Eye, 0.0, At(0, -50), false, false, w), "a wall between: not seen");
            Check(!CanSee(Eye, 0.0, At(0, -50), true, false, o), "50 m at night: too far");
            Check(CanSee(Eye, 0.0, At(0, -30), true, false, o), "30 m at night: seen");
            Check(!CanSee(Eye, 0.0, At(60, -20), false, false, o), "far off to the side: outside the cone");
            Check(CanSee(Eye, 0.0, At(30, 10), false, true, o), "already fighting: kept in view out of the cone at close range");
        }

        [Test]
        public void AiFootsteps()
        {
            Contact c = At(0, 10);
            c.Speed = 5.0;
            c.Sprinting = true;
            Near(StepsHeardWithin(c), 15.0, "sprinting is heard at 15 m");
            c.Sprinting = false;
            c.Stance = 1;
            Near(StepsHeardWithin(c), 2.0, "creeping only at 2 m");
            c.Speed = 0.0;
            Check(StepsHeardWithin(c) == 0.0, "standing still makes no sound");
        }

        [Test]
        public void AiPatrolToCombatToSearchToPatrol()
        {
            var o = new Open();
            var b = new Brain(5);
            var patrol = new[] { new Vec3(0, 0, -20), new Vec3(20, 0, -20) };
            Intent i = b.Think(0.1, Me, Eye, 0.0, 1.0, false, Nobody, patrol, o);
            Check(i.Mode == State.Patrol && i.Move, "alone: it walks its patrol");
            // A player appears ahead.
            i = b.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(At(0, -40, 7)), patrol, o);
            Check(i.Mode == State.Combat && i.Target == 7, "a player in sight: combat");
            Check(!i.Fire, "it does not fire before its reaction time");
            bool fired = false;
            for (int k = 0; k < 20; ++k)
            {
                i = b.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(At(0, -40, 7)), patrol, o);
                fired = fired || i.Fire;
            }
            Check(fired && b.SeenFor() >= Brain.Reaction, "after the reaction time it fires");
            // The player ducks out of sight.
            var w = new Wall();
            for (int k = 0; k < 25; ++k)
            {
                i = b.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(At(0, -40, 7)), patrol, w);
            }
            Check(i.Mode == State.Combat, "unseen for 2.5 s it is still fighting");
            for (int k = 0; k < 10; ++k)
            {
                i = b.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(At(0, -40, 7)), patrol, w);
            }
            Check(i.Mode == State.Search, "unseen past 3 s it searches");
            Check(i.Move && (i.MoveTo - new Vec3(0, 0, -40)).Length() < 8.5, "round where the player was last seen");
            for (int k = 0; k < 130; ++k)
            {
                i = b.Think(0.1, Me, Eye, 0.0, 1.0, false, Nobody, patrol, w);
            }
            Check(i.Mode == State.Patrol, "found nobody: back to patrol");
        }

        [Test]
        public void AiHearsAndInvestigates()
        {
            var w = new Wall();
            var b = new Brain(9);
            b.HearShot(new Vec3(0, 0, -60), Me);
            Check(b.Mode == State.Patrol, "a shot 60 m away is out of hearing");
            b.HearShot(new Vec3(30, 0, 0), Me);
            Check(b.Mode == State.Investigate, "a shot 30 m away: it goes to look");
            Intent i = b.Think(0.1, Me, Eye, 0.0, 1.0, false, Nobody, Nowhere, w);
            Check(i.Move && i.MoveTo.X == 30.0 && i.Sprint, "running towards where it came from");
            var quiet = new Brain(3);
            Contact sneak = At(0, 3);
            sneak.Speed = 1.0;
            sneak.Stance = 1;
            quiet.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(sneak), Nowhere, w);
            Check(quiet.Mode == State.Patrol, "a crouched player 3 m behind a wall is not heard");
            Contact runner = At(0, 10);
            runner.Speed = 5.6;
            runner.Sprinting = true;
            quiet.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(runner), Nowhere, w);
            Check(quiet.Mode == State.Investigate, "a sprinting one 10 m off is");
        }

        [Test]
        public void AiTeammateReports()
        {
            var b = new Brain(1);
            Check(!b.HearReport(new Vec3(0, 0, -100), Me), "a report 100 m away is not acted on");
            Check(b.HearReport(new Vec3(0, 0, -40), Me) && b.Mode == State.Investigate, "one 40 m away is");
            Check(b.LastKnown.Z == -40.0, "it goes where it was told");
        }

        [Test]
        public void AiNoKnowledgeWithoutSenses()
        {
            // A player standing in plain view of nobody: behind a wall, out of earshot, no report.
            var w = new Wall();
            var b = new Brain(2);
            for (int k = 0; k < 100; ++k)
            {
                b.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(At(0, -20, 4)), Nowhere, w);
            }
            Check(b.Mode == State.Patrol && b.Target == 0, "it never learns of the player");
        }

        [Test]
        public void AiRetreatsByMoraleAndRallies()
        {
            var o = new Open();
            var b = new Brain(4);
            b.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(At(0, -20, 7)), Nowhere, o);
            Check(b.Mode == State.Combat, "fighting");
            b.TakeDamage(45.0, 100.0, new Vec3(0, 0, -20));
            b.FriendDown(new Vec3(3, 0, 0), Me);
            Intent i = b.Think(0.1, Me, Eye, 0.0, 0.55, false, Few(At(0, -20, 7)), Nowhere, o);
            Check(i.Mode == State.Combat, "hurt and shaken but over half health: it fights on");
            b.TakeDamage(20.0, 100.0, new Vec3(0, 0, -20));
            i = b.Think(0.1, Me, Eye, 0.0, 0.35, false, Few(At(0, -20, 7)), Nowhere, o);
            Check(i.Mode == State.Retreat, "low morale and badly hurt: it falls back");
            Check(i.Move && i.Sprint && i.MoveTo.Z > 20.0, "away from the enemy, running");
            Check(!i.Fire, "not shooting at someone 20 m off while running");
            for (int k = 0; k < 130; ++k)
            {
                i = b.Think(0.1, Me, Eye, 0.0, 0.35, false, Nobody, Nowhere, o);
            }
            Check(i.Mode == State.Search || i.Mode == State.Patrol, "after a while it comes back to look for the player");
            Check(b.Morale > 0.0, "morale recovers with time");
        }

        [Test]
        public void AiEasierEnemiesReactSlower()
        {
            var o = new Open();
            double FirstShot(double skill)
            {
                var b = new Brain(11);
                b.Skill = skill;
                for (int k = 0; k < 100; ++k)
                {
                    if (b.Think(0.05, Me, Eye, 0.0, 1.0, false, Few(At(0, -40, 7)), Nowhere, o).Fire)
                    {
                        return k * 0.05;
                    }
                }
                return 99.0;
            }
            Check(FirstShot(0.5) > FirstShot(1.0) + 0.5, "a skill of 0.5 takes twice as long to open fire");
        }

        [Test]
        public void AiBlindedByAStunGrenade()
        {
            var o = new Open();
            var b = new Brain(6);
            for (int k = 0; k < 20; ++k)
            {
                b.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(At(0, -30, 7)), Nowhere, o);
            }
            Check(b.Mode == State.Combat, "fighting");
            b.Blind(Throwables.FlashMax);
            bool fired = false;
            for (int k = 0; k < 40; ++k)
            {
                fired = fired || b.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(At(0, -30, 7)), Nowhere, o).Fire;
            }
            Check(!fired && b.Mode == State.Search, "blinded: it stops firing and loses the player");
            for (int k = 0; k < 10; ++k)
            {
                b.Think(0.1, Me, Eye, 0.0, 1.0, false, Few(At(0, -30, 7)), Nowhere, o);
            }
            Check(!b.IsBlind() && b.Mode == State.Combat, "its sight back, it sees the player again");
        }
    }
}
