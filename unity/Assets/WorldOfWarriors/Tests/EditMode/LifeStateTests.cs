// A Life character's state between servers, in Unity: written and read back the same; damage,
// another version, odd ids and out-of-range numbers are refused whole. The same checks as the Unreal
// rules' unreal/RulesTests/lifestate_tests.cpp, the same numbers and check messages. Plain NUnit: they
// also run outside Unity (unity/RulesCi, `dotnet test`).
using System.Linq;
using NUnit.Framework;

namespace Wow.Tests
{
    using static Wow.LifeSave;

    public class LifeStateTests
    {
        static void Check(bool ok, string what) => Assert.That(ok, what);

        static State Sample()
        {
            var s = new State();
            s.Health = 73.25;
            s.Fatigue = 41.0;
            s.Hunger = 55.5;
            s.Thirst = 12.125;
            s.FlaskMl = 600.0;
            s.Vest = 80.0;
            s.Helmet = 0.0;
            s.HasKit = true;
            s.Kit.Primary = new Loadout.Kit.Gun("rifle", 24, 90);
            s.Kit.Pistol = new Loadout.Kit.Gun("pistol", 12, 36);
            s.Kit.Slot = 1;
            s.Kit.Grenades = 2;
            s.Kit.Bandages = 3;
            s.Daily["palm_1"] = 12;
            s.Daily["tent"] = 13;
            s.TakenToday.Add("palm_1");
            s.TakenToday.Add("Rations_Crate_2");
            s.TakenDay = 12;
            s.Job = new Jobs.Run.Saved
            {
                JobId = "camp_to_village", Dest = "village", Inst = "job:abc", Until = 300.5, Pay = 120, Xp = 60.0, Kg = 8.0, DoneDay = 12, Done = 3,
            };
            s.Escorts = new Escort.Run.Counts { DoneDay = 12, Done = 1, StartDay = 12, Starts = 2 };
            return s;
        }

        [Test]
        public void LifestateRoundTrip()
        {
            State s = Sample();
            var back = new State();
            Check(Read(Write(s), ref back), "read back");
            Check(back.Health == s.Health && back.Thirst == s.Thirst && back.FlaskMl == s.FlaskMl && back.Vest == s.Vest, "the body exactly");
            Check(back.HasKit && back.Kit.Primary.Id == "rifle" && back.Kit.Primary.Ammo == 24 && back.Kit.Pistol.Reserve == 36 && back.Kit.Primary2.Id.Length == 0
                    && back.Kit.Slot == 1 && back.Kit.Grenades == 2 && back.Kit.Bandages == 3,
                "the kit");
            Check(back.Daily.SequenceEqual(s.Daily) && back.TakenToday.SequenceEqual(s.TakenToday) && back.TakenDay == 12, "the day's takes");
            Check(back.Job.JobId == "camp_to_village" && back.Job.Until == 300.5 && back.Job.Pay == 120 && back.Job.Done == 3, "the parcel and the day's jobs");
            Check(back.Escorts.Done == 1 && back.Escorts.Starts == 2, "the day's escorts");
            State noKit = s.Clone();
            noKit.HasKit = false;
            noKit.Job = new Jobs.Run.Saved();
            noKit.Daily.Clear();
            noKit.TakenToday.Clear();
            Check(Read(Write(noKit), ref back) && !back.HasKit && back.Job.JobId.Length == 0 && back.Daily.Count == 0 && back.TakenToday.Count == 0, "empty parts too");
        }

        [Test]
        public void LifestateRefusesDamage()
        {
            string good = Write(Sample());
            State back = Sample();
            back.Health = 1.0;
            string Swap(string from, string to)
            {
                int at = good.IndexOf(from, System.StringComparison.Ordinal);
                return at < 0 ? "" : good.Substring(0, at) + to + good.Substring(at + from.Length);
            }
            Check(!Read("", ref back) && !Read("garbage", ref back), "no text, nonsense");
            Check(!Read(Swap("v=1", "v=2"), ref back), "another version");
            Check(!Read(Swap("health=73.25", "health=nan"), ref back) && !Read(Swap("health=73.25", "health=-5"), ref back), "no NaN, no negative");
            Check(!Read(Swap("palm_1@12", "palm 1@12"), ref back), "a source with a space");
            Check(!Read(Swap("rifle/24/90", "rifle/24"), ref back), "a gun cut short");
            Check(!Read(Swap("escorts=12,1,12,2", "escorts=12,1"), ref back), "counts cut short");
            Check(!Read(good + "health=1\n", ref back), "a key twice");
            Check(!Read(Swap("job=camp_to_village,village", "job=camp_to_village,"), ref back), "half a job");
            Check(back.Health == 1.0, "a refused text changes nothing");
            Check(PlainId("item.meat_raw") && PlainId("job:ab12") && !PlainId("") && !PlainId("a,b") && !PlainId("a\nb") && !PlainId(new string('a', 65)),
                "plain ids");
        }

        [Test]
        public void LifestateWritesOnlyWhatReadsBack()
        {
            State s = Sample();
            s.Health = double.NaN;
            s.Kit.Primary.Id = "bad gun,id";
            s.Job.JobId = "job with space";
            var back = new State();
            Check(Read(Write(s), ref back), "still reads back");
            Check(back.Health == 0.0 && back.Kit.Primary.Id.Length == 0 && back.Kit.Pistol.Id == "pistol", "NaN as 0, the odd gun left out, the rest kept");
            Check(back.Job.JobId.Length == 0 && back.Job.Done == s.Job.Done, "the odd job left out, the day's count kept");
            Check(Read(Write(s) + "later_key=1\n", ref back), "a later version's extra key is ignored");
        }
    }
}
