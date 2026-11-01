// Match rules in Unity: team match, the shrinking circle, Domination and Hardpoint; the same checks
// as the Unreal rules' unreal/RulesTests/match_tests.cpp (the Godot test bed's test_tdm.gd,
// test_zone.gd, test_domination.gd, test_hardpoint.gd), the same numbers and check messages.
// Plain NUnit: they also run outside Unity (unity/RulesCi, `dotnet test`).
using System;
using System.Collections.Generic;
using NUnit.Framework;

namespace Wow.Tests
{
    public class MatchTests
    {
        static void Near(double got, double want, string what, double eps = 1e-4) =>
            Assert.That(Math.Abs(got - want) <= eps, $"{what} (got {got:F6}, want {want:F6})");

        static void Check(bool ok, string what) => Assert.That(ok, what);

        static int FirstWhere(TeamMatch m, bool sameTeamAs, int team, bool botsOnly)
        {
            foreach (var kv in m.TeamOf)
            {
                if ((kv.Value == team) == sameTeamAs && (!botsOnly || kv.Key < 0))
                {
                    return kv.Key;
                }
            }
            return 0;
        }

        // {team 0, team 1} at each of the three flags.
        static int[][] At(int a0, int a1, int b0, int b1, int c0, int c1) =>
            new[] { new[] { a0, a1 }, new[] { b0, b1 }, new[] { c0, c1 } };

        [Test]
        public void TeamsFillWithBots()
        {
            var m = new TeamMatch();
            int a = m.Join(11);
            int b = m.Join(22);
            Check(a != b, "two players go to different teams");
            TeamMatch.BotChange change = m.BalanceBots(-1);
            Check(change.Added.Count == 6, "six bots make it 4 v 4");
            Check(m.Count(0) == 4 && m.Count(1) == 4, "four a side");
            m.Join(33);
            change = m.BalanceBots(-100);
            Check(change.Removed.Count == 1, "a third player takes a bot's place");
            Check(m.Count(0) == 4 && m.Count(1) == 4, "still 4 v 4");
            m.Leave(11);
            change = m.BalanceBots(-200);
            Check(m.Count(0) == 4 && m.Count(1) == 4 && change.Added.Count == 1, "a bot fills the place of a player who left");
        }

        [Test]
        public void ScoringAndFriendlyFire()
        {
            var m = new TeamMatch();
            int a = m.Join(1);
            m.BalanceBots(-1);
            int mate = FirstWhere(m, true, a, true);
            int foe = FirstWhere(m, false, a, false);
            Check(!m.CanDamage(1, foe), "nobody can be hurt during warm-up");
            m.Tick(m.Rules.Warmup + 0.01);
            Check(m.CurrentPhase == TeamMatch.Phase.Playing, "play starts after the warm-up");
            Check(m.CanDamage(1, foe) && !m.CanDamage(1, mate), "enemies can be hurt, teammates cannot");
            m.OnKill(1, foe);
            Check(m.Scores[a] == 1, "a kill scores for the killer's team");
            Check(m.PlayerStats[1].Kills == 1 && m.PlayerStats[foe].Deaths == 1, "kills and deaths count");
            m.OnKill(foe, foe);
            Check(m.Scores[1 - a] == 0, "dying by your own hand scores nothing");
            Check(m.PlayerStats[1].Score == TeamMatch.KillPoints, "a kill adds to the killer's own score");
            m.OnKill(1, foe, true);
            Check(m.PlayerStats[1].Score == TeamMatch.KillPoints * 2 + TeamMatch.HeadBonus, "a headshot kill adds the bonus");
            m.OnKill(1, mate);
            Check(m.PlayerStats[1].Score == TeamMatch.KillPoints * 2 + TeamMatch.HeadBonus, "killing a teammate adds nothing");
            m.AddScore(1, TeamMatch.TagPoints);
            Check(m.PlayerStats[1].Score == TeamMatch.KillPoints * 2 + TeamMatch.HeadBonus + TeamMatch.TagPoints, "a mode's points add to the score");
        }

        [Test]
        public void MatchEndsAndRestarts()
        {
            var r = new MatchRules();
            r.ScoreLimit = 3;
            var m = new TeamMatch(r);
            int a = m.Join(1);
            m.BalanceBots(-1);
            int foe = FirstWhere(m, false, a, false);
            m.Tick(r.Warmup + 0.01);
            bool ended = false;
            for (int i = 0; i < 3; ++i)
            {
                ended = m.OnKill(1, foe);
            }
            Check(ended && m.CurrentPhase == TeamMatch.Phase.Results && m.Winner == a, "the score limit ends the match with a winner");
            Check(!m.OnKill(1, foe) && m.Scores[a] == 3, "no scoring on the results screen");
            m.Tick(r.Results + 0.01);
            Check(m.CurrentPhase == TeamMatch.Phase.Warmup && m.Scores[0] == 0 && m.Round == 2, "a new match starts after the results");
            m.Tick(r.Warmup + 0.01);
            m.Tick(r.TimeLimit + 0.01);
            Check(m.CurrentPhase == TeamMatch.Phase.Results && m.Winner == TeamMatch.Draw, "time up with no score is a draw");
        }

        [Test]
        public void MatchXp()
        {
            Check(TeamMatch.MatchXp(450, 0, 0) == 45 + TeamMatch.WinXp, "a win: score / 10 and the win bonus");
            Check(TeamMatch.MatchXp(450, 1, 0) == 45 + TeamMatch.LossXp, "a loss: the smaller bonus");
            Check(TeamMatch.MatchXp(0, TeamMatch.Draw, 1) == TeamMatch.DrawXp, "a draw with no score");
            Check(TeamMatch.MatchXp(-50, 1, 1) == TeamMatch.WinXp, "never less than the bonus");
        }

        [Test]
        public void ZoneStartsRoundTheWholeArea()
        {
            var area = new Rect(-180, -180, 360, 360);
            var z = new ShrinkingZone(area, 7);
            foreach (Vec2 c in new[] { new Vec2(area.X, area.Y), area.End(), new Vec2(area.X, area.Y + area.H), new Vec2(area.X + area.W, area.Y) })
            {
                Check(z.Contains(c), "a corner is inside the first circle");
            }
            Check(z.CurrentState == ShrinkingZone.State.Waiting, "it waits first");
        }

        [Test]
        public void ZoneNextCirclesNest()
        {
            var area = new Rect(100, -300, 360, 360);
            var z = new ShrinkingZone(area, 3);
            int phases = 0;
            while (z.CurrentState != ShrinkingZone.State.Done && phases < 10)
            {
                Check((z.NextCentre - z.Centre).Length() + z.NextRadius <= z.Radius + 0.01, "the next circle lies inside this one");
                Check(area.Has(z.NextCentre, 0.5), "its centre is inside the area");
                int was = z.PhaseIndex;
                while (z.PhaseIndex == was && z.CurrentState != ShrinkingZone.State.Done)
                {
                    z.Tick(0.5);
                }
                ++phases;
            }
            Check(z.CurrentState == ShrinkingZone.State.Done, "after the last phase it is over");
            Near(z.Radius, 0.0, "it ends at nothing");
        }

        [Test]
        public void ZoneClosesSmoothlyAndHurtsOutside()
        {
            var z = new ShrinkingZone(new Rect(-180, -180, 360, 360), 11);
            double r0 = z.Radius;
            z.Tick(ShrinkingZone.Phases[0].Wait + 0.01);
            Check(z.CurrentState == ShrinkingZone.State.Shrinking, "after the wait it closes");
            z.Tick(ShrinkingZone.Phases[0].Close * 0.5);
            Near(z.Radius, WowMath.Lerp(r0, z.NextRadius, 0.5), "half way through the close, half way in radius", 0.5);
            Check(!z.Contains(z.Centre + new Vec2(z.Radius + 5.0, 0)) && z.Contains(z.Centre), "outside is outside, the middle is safe");
            Check(z.DamagePerSecond() > 0.0, "outside hurts");
            Check(ShrinkingZone.Phases[ShrinkingZone.Phases.Length - 1].DamagePerSecond > z.DamagePerSecond(), "later phases hurt more");
        }

        [Test]
        public void ZoneSameSeedSameCircles()
        {
            var a = new ShrinkingZone(new Rect(0, 0, 300, 300), 42);
            var b = new ShrinkingZone(new Rect(0, 0, 300, 300), 42);
            var c = new ShrinkingZone(new Rect(0, 0, 300, 300), 43);
            for (int i = 0; i < 300; ++i)
            {
                a.Tick(0.25);
                b.Tick(0.25);
                c.Tick(0.25);
            }
            Check(a.Centre.X == b.Centre.X && a.Centre.Y == b.Centre.Y && a.Radius == b.Radius && a.NextCentre.X == b.NextCentre.X,
                "the same seed gives the same circles");
            Check(a.NextCentre.X != c.NextCentre.X || a.NextCentre.Y != c.NextCentre.Y, "another seed, other circles");
        }

        [Test]
        public void DominationFlagsAcrossTheArea()
        {
            var d = new Domination(new Rect(0, 0, 300, 100));
            Check(d.Flags.Count == 3, "three flags");
            Check(d.Flags[0].Position.X < d.Flags[1].Position.X && d.Flags[1].Position.X < d.Flags[2].Position.X && d.Flags[1].Position.Y == 50.0,
                "A, B, C along the long side");
        }

        [Test]
        public void DominationCaptureContestAndPoints()
        {
            var d = new Domination();
            int captureTicks = (int)(Domination.CaptureTime * 10.0) + 1;
            for (int i = 0; i < captureTicks; ++i)
            {
                d.Tick(0.1, At(1, 0, 0, 0, 0, 0));
            }
            Check(d.Flags[0].Owner == 0, "one player alone takes a neutral flag in CAPTURE_TIME");
            var d2 = new Domination();
            for (int i = 0; i < (int)(Domination.CaptureTime * 5.0) + 1; ++i)
            {
                d2.Tick(0.1, At(2, 0, 0, 0, 0, 0));
            }
            Check(d2.Flags[0].Owner == 0, "two take it in half the time");
            double before = d.Flags[1].Progress;
            for (int i = 0; i < 50; ++i)
            {
                d.Tick(0.1, At(0, 0, 1, 1, 0, 0));
            }
            Near(d.Flags[1].Progress, before, "a contested flag does not move");
            int points = 0;
            for (int i = 0; i < 300; ++i)
            {
                points += d.Tick(0.1, At(0, 0, 0, 0, 0, 0))[0];
            }
            Check(points == 10, "one flag held for 30 s earns 10 points (" + points + ")");
        }

        [Test]
        public void DominationTakingAnEnemyFlag()
        {
            var d = new Domination();
            for (int i = 0; i < 100; ++i)
            {
                d.Tick(0.1, At(0, 0, 0, 0, 0, 1));
            }
            Check(d.Flags[2].Owner == 1, "team 1 holds C");
            for (int i = 0; i < (int)(Domination.CaptureTime * 10.0 * 1.2); ++i)
            {
                d.Tick(0.1, At(0, 0, 0, 0, 1, 0));
            }
            Check(d.Flags[2].Owner == -1, "pulled past the middle by team 0, C is nobody's");
        }

        [Test]
        public void HardpointPlacesOverTheArea()
        {
            var area = new Rect(0, 0, 300, 100);
            var h = new Hardpoint(area);
            Check(h.Places.Count == 4, "four places");
            Check(h.Position().X == 150.0 && h.Position().Y == 50.0, "the first is the middle");
            bool inside = true;
            foreach (Vec2 p in h.Places)
            {
                inside = inside && area.Has(p);
            }
            Check(inside && Math.Abs(h.Places[1].X - h.Places[2].X) > 100.0, "all inside, spread along the long side");
        }

        [Test]
        public void HardpointHoldContestAndMove()
        {
            var h = new Hardpoint();
            var points = new[] { 0, 0 };
            for (int i = 0; i < 101; ++i)
            {
                int[] e = h.Tick(0.1, 1, 0);
                points[0] += e[0];
                points[1] += e[1];
            }
            Check(points[0] == 10, "one team alone for 10 s earns 10 points");
            Check(h.Holder == 0, "and holds it");
            var e2 = new[] { 0, 0 };
            for (int i = 0; i < 50; ++i)
            {
                int[] e = h.Tick(0.1, 2, 1);
                e2[0] += e[0];
                e2[1] += e[1];
            }
            Check(e2[0] == 0 && e2[1] == 0 && h.Holder == Hardpoint.Contested, "contested: nobody earns");
            h.Tick(0.1, 0, 0);
            Check(h.Holder == Hardpoint.Nobody, "empty: nobody holds it");
            Vec2 first = h.Position();
            Vec2 next = h.NextPosition();
            int ticks = 0;
            while (h.Position().X == first.X && h.Position().Y == first.Y && ticks < 1000)
            {
                h.Tick(0.1, 0, 0);
                ++ticks;
            }
            Check(h.Position().X == next.X && h.Position().Y == next.Y, "when its time is up it moves to the next place");
            Check(Math.Abs(ticks * 0.1 + 15.2 - Hardpoint.RotateTime) < 0.15, "after ROTATE_TIME in all");
            Check(h.Clock > Hardpoint.RotateTime - 0.15, "with a fresh clock");
        }
    }
}
