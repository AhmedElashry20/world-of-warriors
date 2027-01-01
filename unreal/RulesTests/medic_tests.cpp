// Wounds dressed by hand (Rules/WowMedic.h): the hands' moves last what the rules say, begin and end out
// of sight, stay whole at every moment, and the bandage only ever goes on. The two rigs are the
// project's own arms and body at rest (RulesTests/data/rig_*.txt: a bone, its parent, its place, its axes).
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "../Source/WorldOfWarriors/Rules/WowMedic.h"
#include "harness.h"

#include <cmath>
#include <fstream>
#include <sstream>

using namespace Wow;
using namespace Wow::Medic;

namespace
{
	std::vector<RigBone> Rest(const std::string& File)
	{
		std::vector<RigBone> Bones;
		std::string Dir = __FILE__;
		Dir = Dir.substr(0, Dir.find_last_of('/') + 1);
		std::ifstream In(Dir + "data/" + File);
		std::string Line;
		while (std::getline(In, Line))
		{
			std::istringstream S(Line);
			RigBone B;
			double D[12] = {};
			S >> B.Name >> B.Parent;
			for (double& V : D)
			{
				S >> V;
			}
			B.Rest = {{D[0], D[1], D[2]}, Turn::Facing({D[6], D[7], D[8]}, {D[9], D[10], D[11]})};
			Bones.push_back(B);
		}
		return Bones;
	}
	bool Whole(const Scene& S, const Rig& R)
	{
		for (int Side = 0; Side < 2; ++Side)
		{
			const Rig::Arm& A = S.Arms[static_cast<size_t>(Side)];
			if (A.Bones.size() < 18)
			{
				return false;
			}
			for (const Rig::Posed& B : A.Bones)
			{
				const double Turn_ = B.At.By.X * B.At.By.X + B.At.By.Y * B.At.By.Y + B.At.By.Z * B.At.By.Z + B.At.By.W * B.At.By.W;
				if (!std::isfinite(B.At.At.Length()) || std::fabs(Turn_ - 1.0) > 0.01)
				{
					return false;
				}
			}
			// (No arm longer than it is.)
			if ((A.Hand.At - A.Bones[0].At.At).Length() > R.ArmLength() + 0.001)
			{
				return false;
			}
		}
		return true;
	}
}

TEST(medic_dressings)
{
	for (const char* File : {"rig_arms.txt", "rig_body.txt"})
	{
		Rig R;
		Check(R.Learn(Rest(File)), "both arms are found by their bones' names");
		const Stage On = std::string(File).find("body") == std::string::npos ? OwnArms(R) : Seen(R, R.RestShoulder(0), R.RestShoulder(1));
		for (const char* Kind : {"bandage", "kit", "syringe", "pills"})
		{
			const Act A = ActOf(Kind);
			const double Long = Loadout::UseTime(Kind);
			Near(TimeOf(A), Long, "a dressing takes what the rules say", 1e-9);
			bool bWhole = true, bOn = true, bSmooth = true;
			double Was = 0.0;
			Vec3 Hand[2];
			for (double T = 0.0; T <= Long; T += 1.0 / 60.0)
			{
				const Scene S = Perform(A, T, Long, On);
				bWhole &= Whole(S, R);
				bOn &= S.Wrapped >= Was - 1e-9 && S.Wrapped <= 1.0;
				Was = S.Wrapped;
				for (size_t K = 0; K < 2; ++K)
				{
					// (Nothing jumps: no hand goes faster than 6 m a second.)
					bSmooth &= T == 0.0 || (S.Arms[K].Hand.At - Hand[K]).Length() < 0.10;
					Hand[K] = S.Arms[K].Hand.At;
				}
			}
			Check(bWhole, "every bone has its place at every moment");
			Check(bOn, "the bandage only goes on");
			Check(bSmooth, "no hand jumps");
			Check(Perform(A, 0.0, Long, On).WeaponDown < 0.01 && Perform(A, Long, Long, On).WeaponDown < 0.01, "the weapon is in the hands at both ends");
			Check(Perform(A, Long * 0.5, Long, On).WeaponDown > 0.99, "and out of them between");
		}
		Check(Perform(Act::Bandage, 3.3, Loadout::UseTime("bandage"), On).Wrapped > 0.99, "the bandage is all on before it is pressed");
	}
	for (const Act A : {Act::Bandage, Act::Kit, Act::Syringe, Act::Pills, Act::Take})
	{
		double Was = 0.0;
		bool bOrder = !Cues(A).empty();
		for (const Cue& C : Cues(A))
		{
			bOrder &= C.At >= Was && C.At < TimeOf(A) && C.Sound != nullptr;
			Was = C.At;
		}
		Check(bOrder, "its sounds come in order, within its time");
	}
	// Over a mate who is down: both hands at work, the roll in the right, and it goes on as long as it takes.
	{
		Rig R;
		R.Learn(Rest("rig_arms.txt"));
		Stage On = OwnArms(R);
		On.Thing = {0.05, -0.35, -0.45};
		const Scene S = Perform(Act::Revive, 3.0, 60.0, On);
		Check(S.Held[0] > 0.99 && S.Held[1] > 0.99 && S.Roll.bSeen && S.Strip.bSeen && S.StripLength < 0.5, "a mate is dressed with both hands, off a roll");
	}
	Check(ActOf("") == Act::None && Cues(Act::None).empty() && Perform(Act::None, 0.0, 1.0, {}).Arms[0].Bones.empty(), "nothing is nothing");
}
