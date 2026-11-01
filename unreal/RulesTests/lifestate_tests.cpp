// A Life character's state between servers: written and read back the same; damage, another
// version, odd ids and out-of-range numbers are refused whole.
#include "../Source/WorldOfWarriors/Rules/WowLifeState.h"
#include "harness.h"

#include <limits>

using namespace Wow;
using namespace Wow::LifeSave;

namespace
{
State Sample()
{
	State S;
	S.Health = 73.25;
	S.Fatigue = 41.0;
	S.Hunger = 55.5;
	S.Thirst = 12.125;
	S.FlaskMl = 600.0;
	S.Vest = 80.0;
	S.Helmet = 0.0;
	S.bKit = true;
	S.Kit.Primary = {"rifle", 24, 90};
	S.Kit.Pistol = {"pistol", 12, 36};
	S.Kit.Slot = 1;
	S.Kit.Grenades = 2;
	S.Kit.Bandages = 3;
	S.Daily = {{"palm_1", 12}, {"tent", 13}};
	S.TakenToday = {"palm_1", "Rations_Crate_2"};
	S.TakenDay = 12;
	S.Job = {"camp_to_village", "village", "job:abc", 300.5, 120, 60.0, 8.0, 12, 3};
	S.Escorts = {12, 1, 12, 2};
	return S;
}
}

TEST(lifestate_round_trip)
{
	const State S = Sample();
	State Back;
	Check(Read(Write(S), Back), "read back");
	Check(Back.Health == S.Health && Back.Thirst == S.Thirst && Back.FlaskMl == S.FlaskMl && Back.Vest == S.Vest, "the body exactly");
	Check(Back.bKit && Back.Kit.Primary.Id == "rifle" && Back.Kit.Primary.Ammo == 24 && Back.Kit.Pistol.Reserve == 36 && Back.Kit.Primary2.Id.empty()
			&& Back.Kit.Slot == 1 && Back.Kit.Grenades == 2 && Back.Kit.Bandages == 3,
		"the kit");
	Check(Back.Daily == S.Daily && Back.TakenToday == S.TakenToday && Back.TakenDay == 12, "the day's takes");
	Check(Back.Job.JobId == "camp_to_village" && Back.Job.Until == 300.5 && Back.Job.Pay == 120 && Back.Job.Done == 3, "the parcel and the day's jobs");
	Check(Back.Escorts.Done == 1 && Back.Escorts.Starts == 2, "the day's escorts");
	State NoKit = S;
	NoKit.bKit = false;
	NoKit.Job = {};
	NoKit.Daily.clear();
	NoKit.TakenToday.clear();
	Check(Read(Write(NoKit), Back) && !Back.bKit && Back.Job.JobId.empty() && Back.Daily.empty() && Back.TakenToday.empty(), "empty parts too");
}

TEST(lifestate_refuses_damage)
{
	const std::string Good = Write(Sample());
	State Back = Sample();
	Back.Health = 1.0;
	auto Swap = [&Good](const std::string& From, const std::string& To) {
		std::string T = Good;
		const size_t At = T.find(From);
		return At == std::string::npos ? std::string() : T.replace(At, From.size(), To);
	};
	Check(!Read("", Back) && !Read("garbage", Back), "no text, nonsense");
	Check(!Read(Swap("v=1", "v=2"), Back), "another version");
	Check(!Read(Swap("health=73.25", "health=nan"), Back) && !Read(Swap("health=73.25", "health=-5"), Back), "no NaN, no negative");
	Check(!Read(Swap("palm_1@12", "palm 1@12"), Back), "a source with a space");
	Check(!Read(Swap("rifle/24/90", "rifle/24"), Back), "a gun cut short");
	Check(!Read(Swap("escorts=12,1,12,2", "escorts=12,1"), Back), "counts cut short");
	Check(!Read(Good + "health=1\n", Back), "a key twice");
	Check(!Read(Swap("job=camp_to_village,village", "job=camp_to_village,"), Back), "half a job");
	Check(Back.Health == 1.0, "a refused text changes nothing");
	Check(PlainId("item.meat_raw") && PlainId("job:ab12") && !PlainId("") && !PlainId("a,b") && !PlainId("a\nb") && !PlainId(std::string(65, 'a')),
		"plain ids");
}

TEST(lifestate_writes_only_what_reads_back)
{
	State S = Sample();
	S.Health = std::numeric_limits<double>::quiet_NaN();
	S.Kit.Primary.Id = "bad gun,id";
	S.Job.JobId = "job with space";
	State Back;
	Check(Read(Write(S), Back), "still reads back");
	Check(Back.Health == 0.0 && Back.Kit.Primary.Id.empty() && Back.Kit.Pistol.Id == "pistol", "NaN as 0, the odd gun left out, the rest kept");
	Check(Back.Job.JobId.empty() && Back.Job.Done == S.Job.Done, "the odd job left out, the day's count kept");
	Check(Read(Write(S) + "later_key=1\n", Back), "a later version's extra key is ignored");
}
