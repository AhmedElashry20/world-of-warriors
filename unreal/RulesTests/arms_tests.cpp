// The player's own arms (Rules/WowArms): the weapon's sight on the eye's line, both hands on it, the
// arms in one piece and nothing jumping, with every weapon and whatever he does.
#include "harness.h"

#include "../Source/WorldOfWarriors/Rules/WowArms.h"

#include <algorithm>
#include <functional>

using namespace Wow;

namespace
{
const char* const Guns[] = {"carbine", "ak47", "m14", "m14_scope", "m700_scope", "mp5", "mac10", "tec9", "lmg", "shotgun", "m1911"};

const Arms::Book& Facts()
{
	static const Arms::Book B = []
	{
		const std::string Here = std::string(__FILE__).substr(0, std::string(__FILE__).find_last_of('/') + 1);
		Arms::Book New;
		Json::Value Said;
		std::string Error;
		Check(Json::ParseFile(Here + "../Tools/weapon_facts.json", Said, &Error), "the weapons' facts are read: " + Error);
		Check(New.Read(Said, &Error), "and understood: " + Error);
		return New;
	}();
	return B;
}

Arms::In Holding(const std::string& Gun)
{
	Arms::In I;
	I.Dt = 1.0 / 60.0;
	I.Gun = Gun;
	I.Ammo = 20;
	I.Interval = Gun == "m700_scope" ? 1.3 : (Gun == "shotgun" ? 0.9 : 0.1);
	return I;
}

void Settle(Arms::Motion& M, const Arms::In& I, double Seconds)
{
	for (double T = 0.0; T < Seconds; T += I.Dt)
	{
		M.Step(I);
	}
}

bool Sound(const Xf& X)
{
	return std::isfinite(X.P.X + X.P.Y + X.P.Z + X.R.X + X.R.Y + X.R.Z + X.R.W) && std::fabs(X.R.X * X.R.X + X.R.Y * X.R.Y + X.R.Z * X.R.Z + X.R.W * X.R.W - 1.0) < 1e-6;
}
}

TEST(arms_every_weapon_has_its_grips)
{
	const Arms::Book& B = Facts();
	for (const std::string Gun : Guns)
	{
		Check(B.Find(Gun) != nullptr, Gun + " is there");
		for (const std::string Word : {".grip", ".grip_off", ".fore"})
		{
			const Arms::Grip* G = B.GripOf(Gun + Word);
			Check(G != nullptr && G->Side == (Word == ".fore" ? Arms::Left : Arms::Right), Gun + Word + " with its own hand");
		}
		Check(Gun == "shotgun" || (B.GripOf(Gun + ".mag") && B.GripOf(Gun + ".handle")), Gun + " can be loaded");
	}
	for (const char* Name : {"shotgun.shell", "frag.hold", "smoke.hold", "flash.hold", "bandage.hold", "injector.hold", "bottle.hold"})
	{
		Check(B.GripOf(Name) != nullptr, std::string(Name) + " is there");
	}
}

TEST(arms_models_of_the_weapon_table)
{
	Eq(Arms::KeyOf("AK47", "assault_rifle", false), "ak47", "a model by its name");
	Eq(Arms::KeyOf("M14", "dmr", true), "m14_scope", "with its scope");
	Eq(Arms::KeyOf("M14", "assault_rifle", false), "m14", "and without");
	Eq(Arms::KeyOf("", "pistol", false), "m1911", "the built-in pistol");
	Eq(Arms::KeyOf("", "assault_rifle", false), "carbine", "the built-in rifle");
}

TEST(arms_the_sight_comes_to_the_eye)
{
	for (const std::string Gun : Guns)
	{
		Arms::Motion M(Facts());
		Arms::In I = Holding(Gun);
		I.bBreathHeld = true;
		Settle(M, I, 1.5);
		const Xf Hip = M.Step(I).GunAt;
		I.Ads = 1.0;
		Settle(M, I, 1.0);
		const Arms::Out& O = M.Step(I);
		const Arms::Thing* T = Facts().Find(Gun);
		if (T->bSight)
		{
			const Vec3 At = O.GunAt * T->Sight;
			Near(At.X, 0.0, Gun + ": the sight in the middle", 0.0015);
			Near(At.Y, 0.0, Gun + ": the sight level with the eye", 0.0015);
			Check(At.Z < -0.09, Gun + ": before the eye");
		}
		const Vec3 Ahead = O.GunAt.R * Vec3{0.0, 0.0, -1.0};
		Check(Ahead.Z < -0.998, Gun + ": pointing where he looks");
		Check(Hip.P.X > 0.06 && (Hip.R * Vec3{0.0, 0.0, -1.0}).X < 0.0, Gun + ": at the hip it is on the right, turned inward");
	}
}

TEST(arms_nothing_jumps_and_nothing_breaks)
{
	const Arms::Rig& R = Facts().Skeleton;
	struct Does
	{
		const char* Name;
		double Seconds;
		std::function<void(Arms::In&, double)> How;
	};
	const Does All[] = {
		{"aim", 1.0, [](Arms::In& I, double T) { I.Ads = std::min(1.0, T / 0.2); }},
		{"fire", 1.6, [](Arms::In& I, double T) { I.bTrigger = T < 1.0; I.Shots = static_cast<unsigned>(std::min(T, 1.0) / std::max(I.Interval, 0.08)) + 1; }},
		{"reload", 2.6, [](Arms::In& I, double T) { I.bReloading = T < 2.1; I.ReloadShare = std::min(T / 2.1, 1.0); I.bPerRound = I.Gun == "shotgun"; }},
		{"dry", 3.1, [](Arms::In& I, double T) { I.bReloading = T < 2.6; I.bEmptied = true; I.Ammo = T < 2.6 ? 0 : 20; I.ReloadShare = std::min(T / 2.6, 1.0); I.bPerRound = I.Gun == "shotgun"; }},
		{"run", 3.4, [](Arms::In& I, double T) { I.bSprinting = T < 2.6; I.Velocity = {0.0, 0.0, T < 2.6 ? -5.4 : 0.0}; }},
		{"throw", 2.0, [](Arms::In& I, double T) { I.Grenade = T < 0.9 ? 1 : 0; I.Throws = T < 0.9 ? 0 : 1; }},
		{"toss", 1.5, [](Arms::In& I, double T) { I.Grenade = T < 0.15 ? 2 : 0; I.Throws = T < 0.15 ? 0 : 1; }},
		{"bandage", 4.6, [](Arms::In& I, double T) { I.Heal = T < 4.0 ? "bandage" : ""; I.HealShare = T / 4.0; I.HealTime = 4.0; }},
		{"kit", 6.6, [](Arms::In& I, double T) { I.Heal = T < 6.0 ? "kit" : ""; I.HealShare = T / 6.0; I.HealTime = 6.0; }},
		{"pills", 2.6, [](Arms::In& I, double T) { I.Heal = T < 2.0 ? "pills" : ""; I.HealShare = T / 2.0; I.HealTime = 2.0; }},
		{"fists", 3.0, [](Arms::In& I, double T) { I.bAway = T < 2.0; I.Strikes = T < 0.8 ? 0 : 1; }},
		{"look", 4.0, [](Arms::In& I, double) { I.Looks = 1; }},
	};
	for (const std::string Gun : Guns)
	{
		for (const Does& D : All)
		{
			Arms::Motion M(Facts());
			Arms::In I = Holding(Gun);
			Settle(M, I, 1.5);
			Arms::Out Was = M.Step(I);
			double Fastest = 0.0;
			bool bSound = true;
			bool bWhole = true;
			for (double T = 0.0; T < D.Seconds; T += I.Dt)
			{
				D.How(I, T);
				const Arms::Out& O = M.Step(I);
				for (int Side = 0; Side < 2; ++Side)
				{
					Fastest = std::max(Fastest, (O.Hands[Side].P - Was.Hands[Side].P).Length());
					const Arms::Rig::Arm& A = R.Arms[static_cast<size_t>(Side)];
					const auto At = [&O](int B) { return O.Bones[static_cast<size_t>(B)].P; };
					bWhole = bWhole && std::fabs((At(A.Elbow) - At(A.Upper)).Length() - A.UpperLength) < 1e-4 && std::fabs((At(A.Hand) - At(A.Elbow)).Length() - A.ForeLength) < 2e-3;
				}
				for (const Xf& B : O.Bones)
				{
					bSound = bSound && Sound(B);
				}
				Was = O;
			}
			Check(bSound, Gun + ", " + D.Name + ": every bone's place is a number");
			Check(bWhole, Gun + ", " + D.Name + ": no arm is stretched");
			// (Eight metres a second is a quick hand, thirteen one that throws; a jump is faster.)
			const std::string Name = D.Name;
			Check(Fastest < (Name == "throw" || Name == "toss" ? 0.22 : 0.14), Gun + ", " + D.Name + ": no hand jumps (" + std::to_string(Fastest) + " m in a frame)");
			// And all of it ends as it began: both hands where they hold it.
			I.bReloading = I.bSprinting = I.bAway = false;
			I.Ads = 0.0;
			I.Velocity = {};
			Settle(M, I, 1.5);
			const Arms::Out& End = M.Step(I);
			for (const auto& [Word, Side] : {std::pair<const char*, int>{".grip", Arms::Right}, {".fore", Arms::Left}})
			{
				const Xf On = End.GunAt * Facts().GripOf(Gun + Word)->Hand;
				Near((End.Hands[Side].P - On.P).Length(), 0.0, Gun + ", " + D.Name + ": the hand is back on the weapon", 0.002);
			}
			Eq(End.Prop, "", Gun + ", " + D.Name + ": nothing else is left in the hands");
		}
	}
}

TEST(arms_the_weapon_changes_out_of_sight)
{
	Arms::Motion M(Facts());
	Arms::In I = Holding("carbine");
	Settle(M, I, 1.5);
	I.Gun = "m1911";
	++I.Pull;
	bool bOldSeen = false;
	bool bUp = false;
	std::string Was = "carbine";
	for (int N = 0; N < 60; ++N)
	{
		const Arms::Out& O = M.Step(I);
		if (O.Gun != Was)
		{
			Check((O.GunAt * Facts().Find(O.Gun)->Muzzle).Y < -0.2, "the new one is put in the hands below the view");
			Was = O.Gun;
		}
		bOldSeen = bOldSeen || O.Gun == "carbine";
		bUp = O.Gun == "m1911" && (O.GunAt.P.Y > -0.2);
	}
	Check(bOldSeen, "the old one goes down first");
	Check(bUp, "and the new one is up within a second");
}

TEST(arms_a_shot_is_felt_and_passes)
{
	Arms::Motion M(Facts());
	Arms::In I = Holding("ak47");
	I.bBreathHeld = true;
	Settle(M, I, 1.5);
	const Xf Rest = M.Step(I).GunAt;
	I.Shots = 1;
	double Back = 0.0;
	double Bolt = 0.0;
	for (int N = 0; N < 12; ++N)
	{
		const Arms::Out& O = M.Step(I);
		Back = std::max(Back, O.GunAt.P.Z - Rest.P.Z);
		for (const Arms::PartAt& P : O.Parts)
		{
			if (P.Name == "bolt")
			{
				Bolt = std::max(Bolt, (O.GunAt.Back() * P.At.P).Z);
			}
		}
	}
	Check(Back > 0.015 && Back < 0.06, "the weapon jumps back in the hands");
	Check(Bolt > 0.03, "its bolt is thrown back");
	Settle(M, I, 1.2);
	Near((M.Step(I).GunAt.P - Rest.P).Length(), 0.0, "and it comes to rest where it was", 0.004);
}
