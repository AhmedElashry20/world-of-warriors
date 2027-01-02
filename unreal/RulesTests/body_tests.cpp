// How a soldier's body is held (WowBody.h), on a skeleton laid out as his is: the hands stay on the
// weapon in every stance and its muzzle on what he looks at, no limb is stretched, the feet do not
// slide, the head is where the server's hit shapes have it, a reload ends where it began.
#include "../Source/WorldOfWarriors/Rules/WowBody.h"
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "harness.h"

#include <cmath>
#include <string>
#include <vector>

using namespace Wow;

namespace
{
	// The bones the body's code needs, stood in a T, in metres: name, parent, where in the body.
	struct FakeBone
	{
		std::string Name;
		std::string On;
		Vec3 At;
	};
	std::vector<FakeBone> Bones()
	{
		std::vector<FakeBone> B = {
			{"RL_BoneRoot", "", {0, 0, 0}}, {"CC_Base_Hip", "RL_BoneRoot", {0, 0.98, 0}}, {"CC_Base_Pelvis", "CC_Base_Hip", {0, 0.98, 0}},
			{"CC_Base_Waist", "CC_Base_Hip", {0, 1.05, 0}}, {"CC_Base_Spine01", "CC_Base_Waist", {0, 1.15, 0}}, {"CC_Base_Spine02", "CC_Base_Spine01", {0, 1.28, 0.01}},
			{"CC_Base_NeckTwist01", "CC_Base_Spine02", {0, 1.50, 0.02}}, {"CC_Base_NeckTwist02", "CC_Base_NeckTwist01", {0, 1.54, 0.01}}, {"CC_Base_Head", "CC_Base_NeckTwist02", {0, 1.59, 0.0}},
		};
		for (int S = 0; S < 2; ++S)
		{
			const double X = S == 0 ? -1.0 : 1.0;
			const std::string P = S == 0 ? "CC_Base_L_" : "CC_Base_R_";
			B.push_back({P + "Clavicle", "CC_Base_Spine02", {0.03 * X, 1.44, 0.02}});
			B.push_back({P + "Upperarm", P + "Clavicle", {0.18 * X, 1.45, 0.03}});
			B.push_back({P + "Forearm", P + "Upperarm", {0.45 * X, 1.45, 0.035}});
			B.push_back({P + "Hand", P + "Forearm", {0.70 * X, 1.45, 0.02}});
			const char* const Fingers[5] = {"Thumb", "Index", "Mid", "Ring", "Pinky"};
			for (int F = 0; F < 5; ++F)
			{
				const double Z = F == 0 ? -0.045 : -0.035 + 0.02 * F;
				for (int K = 0; K < 3; ++K)
				{
					const std::string Up = K == 0 ? P + "Hand" : P + Fingers[F] + std::to_string(K);
					B.push_back({P + Fingers[F] + std::to_string(K + 1), Up, {(0.70 + (F == 0 ? 0.03 : 0.09) + 0.032 * K) * X, 1.45, Z}});
				}
			}
			B.push_back({P + "Thigh", "CC_Base_Pelvis", {0.10 * X, 0.95, 0.0}});
			B.push_back({P + "Calf", P + "Thigh", {0.10 * X, 0.52, -0.01}});
			B.push_back({P + "Foot", P + "Calf", {0.10 * X, 0.09, 0.02}});
			B.push_back({P + "ToeBase", P + "Foot", {0.10 * X, 0.02, -0.13}});
		}
		B.push_back({"weapon", "CC_Base_R_Hand", {0.78, 1.45, 0.0}});
		B.push_back({"mag", "weapon", {0.78, 1.45, 0.0}});
		return B;
	}

	struct Dummy
	{
		Body::Rig Rig;
		std::vector<int> Parents;
		std::vector<Place> Rest;
		bool bKnown = false;

		Dummy()
		{
			const std::vector<FakeBone> B = Bones();
			std::vector<std::string> Names;
			std::vector<Place> In;
			for (const FakeBone& One : B)
			{
				int Parent = -1;
				for (size_t I = 0; I < Names.size(); ++I)
				{
					Parent = Names[I] == One.On ? static_cast<int>(I) : Parent;
				}
				// A hand's own axes: its fingers +Y, its thumb's side +Z (ahead, palms down), and so the fingers'.
				const bool bHand = One.Name.find("Hand") != std::string::npos || One.Name.find("Thumb") != std::string::npos || One.Name.find("Index") != std::string::npos
					|| One.Name.find("Mid") != std::string::npos || One.Name.find("Ring") != std::string::npos || One.Name.find("Pinky") != std::string::npos;
				Quat Q;
				if (bHand)
				{
					const Vec3 Y{One.At.X < 0.0 ? -1.0 : 1.0, 0.0, 0.0}, Z{0.0, 0.0, -1.0};
					Q = Quat::Of(Quat::Cross(Y, Z), Y, Z);
				}
				Names.push_back(One.Name);
				Parents.push_back(Parent);
				In.push_back({Q, One.At});
				Rest.push_back(Parent < 0 ? In.back() : In[static_cast<size_t>(Parent)].Inverse() * In.back());
			}
			bKnown = Rig.Learn(Names, Parents, Rest);
		}
		std::vector<Place> InBody(const std::vector<Place>& Pose) const
		{
			std::vector<Place> Out(Pose.size());
			for (size_t I = 0; I < Pose.size(); ++I)
			{
				Out[I] = Parents[I] < 0 ? Pose[I] : Out[static_cast<size_t>(Parents[I])] * Pose[I];
			}
			return Out;
		}
	};
	const Dummy& Man()
	{
		static const Dummy D;
		return D;
	}

	// Clips that step at a pace; their poses are the rest one here.
	class Steps : public Body::IClips
	{
	public:
		bool Find(const std::string& Name, Body::ClipFacts& Out) const override
		{
			Out = {1.0, Name.find("walk") != std::string::npos ? 2.9 : Name.find("jog") != std::string::npos ? 6.0 : 0.0, 1.0, 0.0};
			return true;
		}
	};

	struct Actor
	{
		Body::Mover Mover;
		Body::Order Order;
		std::vector<Place> Bones;

		Actor() { Order.bGone = true; }
		void Go(double Seconds)
		{
			constexpr double Dt = 1.0 / 60.0;
			for (double T = 0.0; T < Seconds; T += Dt)
			{
				Order.Feet += Order.Velocity * Dt;
				Mover.Step(Order, Dt, Steps());
				Order.bGone = false;
				std::vector<Place> Pose = Man().Rest;
				Mover.Solve(Man().Rig, Pose);
				Bones = Man().InBody(Pose);
			}
		}
		const Place& Bone(int I) const { return Bones[static_cast<size_t>(I)]; }
	};
	// How far a hand's palm is from the middle of what it should hold.
	double Off(const Actor& A, int S)
	{
		const Body::Gun& G = Body::GunOf(A.Order.Kind, A.Order.Key);
		const Body::Grip& On = S == Body::L ? G.Left : G.Right;
		return (A.Bone(Man().Rig.Finger[S][2][0]).P - A.Mover.WeaponAt.At(On.At * G.Size)).Length();
	}
	const char* const Kinds[4] = {"rifle", "marksman", "shotgun", "pistol"};
}

TEST(body_knows_the_skeleton)
{
	Check(Man().bKnown, "the skeleton is learnt from its bones' names");
	Body::Rig Other;
	Check(!Other.Learn({"root", "arm"}, {-1, 0}, {Place{}, Place{}}), "another skeleton is refused");
	for (int S = 0; S < 2; ++S)
	{
		Near(Man().Rig.ArmLong[S], 0.27, "an upper arm's length", 0.001);
		Near(Man().Rig.ThighLong[S], 0.43, "a thigh's length", 0.001);
	}
}

TEST(body_hands_stay_on_the_weapon)
{
	for (int K = 0; K < 4; ++K)
	{
		for (int Stance = 0; Stance < 3; ++Stance)
		{
			for (int Aimed = 0; Aimed < 2; ++Aimed)
			{
				for (const double Pitch : {-0.5, 0.0, 0.5})
				{
					Actor A;
					A.Order.Kind = static_cast<Body::Hold>(K);
					A.Order.Stance = Stance;
					A.Order.Ads = Aimed;
					A.Order.Pitch = Stance == Movement::Prone ? Pitch * 0.4 : Pitch;
					A.Go(2.5);
					const std::string What = std::string(Kinds[K]) + (Stance == 0 ? " standing" : Stance == 1 ? " crouched" : " prone") + (Aimed ? " aimed" : "") + (Pitch < 0.0 ? " down" : Pitch > 0.0 ? " up" : "");
					Check(Off(A, Body::R) < 0.075, What + ": the right hand on the grip (" + std::to_string(Off(A, Body::R)) + " m)");
					Check(Off(A, Body::L) < 0.085, What + ": the left hand on its own (" + std::to_string(Off(A, Body::L)) + " m)");
					const Vec3 Muzzle = A.Mover.WeaponAt.Q.Turn({0.0, 0.0, -1.0});
					const Vec3 Look{0.0, std::sin(A.Order.Pitch), -std::cos(A.Order.Pitch)};
					Check(Muzzle.Dot(Look) > (Aimed ? 0.9985 : 0.985), What + ": the muzzle on what he looks at");
				}
			}
		}
	}
}

TEST(body_holds_each_weapon_by_its_own_grips)
{
	for (const char* Key : {"ak47", "m14", "m14_scope", "m700_scope", "lmg", "mp5", "mac10", "tec9"})
	{
		for (int Aimed = 0; Aimed < 2; ++Aimed)
		{
			Actor A;
			A.Order.Key = Key;
			A.Order.Ads = Aimed;
			A.Go(2.0);
			const std::string What = std::string(Key) + (Aimed ? " aimed" : "");
			Check(Off(A, Body::R) < 0.075, What + ": the right hand on the grip (" + std::to_string(Off(A, Body::R)) + " m)");
			Check(Off(A, Body::L) < 0.095, What + ": the left hand on its own (" + std::to_string(Off(A, Body::L)) + " m)");
			if (Aimed)
			{
				const std::string Row = Key;
				const Body::Gun& G = Body::GunOf(A.Order.Kind, Row);
				const Vec3 Eye = A.Mover.WeaponAt.Inverse().At(A.Bone(Man().Rig.Head).At(Man().Rig.HeadEye)) - G.Sight * G.Size;
				Check(std::hypot(Eye.X, Eye.Y) < 0.025 && Eye.Z > 0.03, What + ": the eye behind the sight (" + std::to_string(std::hypot(Eye.X, Eye.Y)) + " m off)");
			}
		}
	}
	Check(&Body::GunOf(Body::Hold::Shotgun, "no such") == &Body::GunOf(Body::Hold::Shotgun), "a model that is not known is held as its kind");
}

TEST(body_goes_upright_at_ease_and_at_a_run)
{
	const auto Bare = [](const Actor& A)
	{
		double Share = 0.0;
		for (const Body::Played& P : A.Mover.Clips())
		{
			Share += P.Name.rfind("bare_", 0) == 0 ? P.Weight : 0.0;
		}
		return Share;
	};
	Actor A;
	A.Order.Velocity = {0.0, 0.0, -1.6};
	A.Order.bThreat = false;
	A.Go(3.0);
	Check(Bare(A) > 0.95, "at ease he walks upright");
	A.Order.bThreat = true;
	A.Order.Ads = 1.0;
	A.Go(1.5);
	Check(Bare(A) < 0.5, "aiming he goes in a fighter's step");
	A.Order.Ads = 0.0;
	A.Order.bSprinting = true;
	A.Order.Velocity = {0.0, 0.0, -5.8};
	A.Go(1.5);
	Check(Bare(A) > 0.9, "and runs with a runner's stride");
	A.Order.bSprinting = false;
	A.Order.Stance = Movement::Crouch;
	A.Order.Velocity = {0.0, 0.0, -1.6};
	A.Go(1.5);
	Check(Bare(A) < 0.1, "crouched he keeps low");
}

TEST(body_swims)
{
	Actor A;
	A.Order.bHandsFree = true;
	A.Order.bSwims = true;
	A.Go(1.5);
	const Body::Rig& G = Man().Rig;
	Check(A.Bone(G.Head).P.Y - A.Bone(G.Hip).P.Y > 0.5, "staying in one place he hangs upright in the water");
	A.Order.Velocity = {0.0, 0.0, -1.5};
	double Near_ = 1e9, Far = 0.0;
	for (int I = 0; I < 180; ++I)
	{
		A.Go(1.0 / 60.0);
		if (I < 60)
		{
			continue;
		}
		const double Apart = (A.Bone(G.Hand[Body::L]).P - A.Bone(G.Hand[Body::R]).P).Length();
		Near_ = std::min(Near_, Apart);
		Far = std::max(Far, Apart);
		Check(A.Bone(G.Foot[Body::L]).P.Z > A.Bone(G.Hip).P.Z + 0.2 && A.Bone(G.Head).P.Y > 1.2, "going, his legs are behind him and his head is out of the water");
	}
	Check(Near_ < 0.3 && Far > 0.7, "his hands come together ahead and sweep out (" + std::to_string(Near_) + " to " + std::to_string(Far) + " m)");
}

TEST(body_knocked_down)
{
	const Body::Rig& G = Man().Rig;
	Actor Well, A;
	Well.Order.bHandsFree = A.Order.bHandsFree = true;
	Well.Order.Stance = A.Order.Stance = Movement::Prone;
	A.Order.bHurt = true;
	Well.Go(3.0);
	A.Go(3.0);
	const auto Wound = [&G](Actor& Of) { return (Of.Bone(G.Hand[Body::R]).P - Of.Bone(G.Spine[0]).P).Length(); };
	Check(Wound(A) < 0.34 && Wound(Well) > Wound(A) + 0.15, "down, his right hand is on his side (" + std::to_string(Wound(A)) + " m from his waist; who only lies, " + std::to_string(Wound(Well)) + ")");
	Check(A.Bone(G.Head).P.Y < Well.Bone(G.Head).P.Y + 0.01 && A.Bone(G.Head).P.Y > 0.1, "his head lower");
	Check(A.Bone(G.Arm[Body::R]).P.Y > A.Bone(G.Arm[Body::L]).P.Y + 0.05, "he lies on his left side");
	// Going he drags himself on the other arm, and the hand stays where it hurts.
	A.Order.Velocity = {0.0, 0.0, -0.45};
	double Most = 0.0, Ahead_ = 1e9, Back = -1e9, Low = 1e9;
	for (int I = 0; I < 360; ++I)
	{
		A.Go(1.0 / 60.0);
		if (I < 60)
		{
			continue;
		}
		Most = std::max(Most, Wound(A));
		const double Z = A.Bone(G.Hand[Body::L]).P.Z - A.Bone(G.Arm[Body::L]).P.Z;
		Ahead_ = std::min(Ahead_, Z);
		Back = std::max(Back, Z);
		for (const int B : {G.Hand[Body::L], G.Hand[Body::R], G.Head, G.Hip, G.Foot[Body::L], G.Foot[Body::R]})
		{
			Low = std::min(Low, A.Bone(B).P.Y);
		}
	}
	Check(Most < 0.42, "it stays there as he crawls (" + std::to_string(Most) + " m at most)");
	Check(Back - Ahead_ > 0.2, "the left arm reaches out and pulls (" + std::to_string(Back - Ahead_) + " m)");
	Check(Low > 0.0, "and nothing of him goes into the ground (" + std::to_string(Low) + ")");
	A.Order.bHurt = false;
	A.Order.Velocity = {};
	A.Order.Stance = Movement::Stand;
	A.Go(3.0);
	Check(A.Bone(G.Head).P.Y > 1.45 && Wound(A) > 0.2, "raised he stands like anybody");
}

TEST(body_throws_strikes_and_treats)
{
	const Body::Rig& G = Man().Rig;
	for (int Stance = 0; Stance < 3; ++Stance)
	{
		const std::string Who = Stance == 0 ? "standing" : Stance == 1 ? "crouched" : "prone";
		Actor A;
		A.Order.Stance = Stance;
		A.Go(2.0);
		A.Order.Does = 1;
		A.Go(0.6);
		const Vec3 Head = A.Bone(G.Head).P, Back = A.Bone(G.Hand[Body::R]).P;
		Check(Back.Y > Head.Y - 0.15 && Back.Z > Head.Z - 0.05, Who + ": the grenade is held back beside the head");
		Check(Off(A, Body::L) < 0.06, Who + ": the weapon stays in the other hand");
		A.Order.Does = 0;
		++A.Order.Throws;
		double Furthest = 1e9;
		for (int I = 0; I < 30; ++I)
		{
			A.Go(1.0 / 60.0);
			Furthest = std::min(Furthest, A.Bone(G.Hand[Body::R]).P.Z);
		}
		Check(Furthest < Head.Z - 0.35, Who + ": and goes over and forward (" + std::to_string(Head.Z - Furthest) + " m ahead of the head)");
		A.Go(1.0);
		Check(Off(A, Body::R) < 0.06, Who + ": the hand is back on the grip after it");
		const double Before = A.Bone(G.Hand[Body::R]).P.Z;
		++A.Order.Strikes;
		A.Go(0.15);
		Check(A.Bone(G.Hand[Body::R]).P.Z < Before - 0.12, Who + ": a blow goes out");
		A.Go(1.0);
		Check(Off(A, Body::R) < 0.06, Who + ": and comes back");
		A.Order.Does = 2;
		A.Go(1.0);
		Check((A.Bone(G.Hand[Body::R]).P - A.Bone(G.Hand[Body::L]).P).Length() < 0.25, Who + ": treating himself, one hand works at the other arm");
	}
}

TEST(body_eye_is_at_the_sight)
{
	for (int K = 0; K < 4; ++K)
	{
		Actor A;
		A.Order.Kind = static_cast<Body::Hold>(K);
		A.Order.Ads = 1.0;
		A.Go(2.0);
		const Body::Gun& G = Body::GunOf(A.Order.Kind);
		const Vec3 Eye = A.Mover.WeaponAt.Inverse().At(A.Bone(Man().Rig.Head).At(Man().Rig.HeadEye)) - G.Sight * G.Size;
		Check(std::hypot(Eye.X, Eye.Y) < 0.02, std::string(Kinds[K]) + ": the eye on the line of sight (" + std::to_string(std::hypot(Eye.X, Eye.Y)) + " m off)");
		Check(Eye.Z > 0.03, std::string(Kinds[K]) + ": and behind it");
	}
}

TEST(body_head_is_where_it_is_hit)
{
	// (The server's shapes: standing 1.66 up, crouched 1.0 and a little ahead, prone low and out in front.)
	const Vec3 Want[3] = {{0.0, 1.66, 0.0}, {0.0, 1.0, -0.25}, {0.0, 0.24, -0.6}};
	for (int Stance = 0; Stance < 3; ++Stance)
	{
		Actor A;
		A.Order.Stance = Stance;
		A.Order.Ads = 1.0;
		A.Go(2.5);
		const Vec3 Head = A.Bone(Man().Rig.Head).P + Vec3{0.0, 0.07, 0.0};
		Check((Head - Want[Stance]).Length() < 0.24, "stance " + std::to_string(Stance) + ": the head near its hit shape (it is " + std::to_string(Head.X) + ", " + std::to_string(Head.Y) + ", " + std::to_string(Head.Z) + ")");
	}
	for (const double Lean : {-1.0, 1.0})
	{
		Actor A;
		A.Go(1.0);
		const double Was = A.Bone(Man().Rig.Head).P.X;
		A.Order.Lean = Lean;
		A.Go(1.0);
		const double Out = (A.Bone(Man().Rig.Head).P.X - Was) * Lean;
		Check(Out > 0.24 && Out < 0.46, "a lean takes the head out by a third of a metre (" + std::to_string(Out) + ")");
	}
}

TEST(body_no_limb_is_stretched)
{
	const auto Long = [](const Actor& A, int From, int To) { return (A.Bone(To).P - A.Bone(From).P).Length(); };
	Actor A;
	const Body::Rig& G = Man().Rig;
	const int Path[6] = {Movement::Stand, Movement::Prone, Movement::Stand, Movement::Crouch, Movement::Slide, Movement::Prone};
	double Worst = 0.0;
	for (const int Stance : Path)
	{
		A.Order.Stance = Stance;
		for (int I = 0; I < 20; ++I)
		{
			A.Go(0.07);
			for (int S = 0; S < 2; ++S)
			{
				Worst = std::max({Worst, std::fabs(Long(A, G.Arm[S], G.Fore[S]) - G.ArmLong[S]), std::fabs(Long(A, G.Fore[S], G.Hand[S]) - G.ForeLong[S]),
					std::fabs(Long(A, G.Thigh[S], G.Calf[S]) - G.ThighLong[S]), std::fabs(Long(A, G.Calf[S], G.Foot[S]) - G.CalfLong[S])});
			}
		}
	}
	Check(Worst < 0.002, "arms and legs keep their length going down, up, crouching and sliding (" + std::to_string(Worst) + " m)");
}

TEST(body_feet_hold_the_ground)
{
	// Turning on the spot: a foot is still, or it is stepping (off the ground).
	Actor A;
	A.Go(1.0);
	Vec3 Was[2] = {A.Mover.FootAt[0], A.Mover.FootAt[1]};
	double Slid = 0.0, Turned = 0.0;
	for (int I = 0; I < 180; ++I)
	{
		A.Order.Yaw += 1.2 / 60.0;
		A.Go(1.0 / 120.0);
		for (int S = 0; S < 2; ++S)
		{
			const Vec3 Now = A.Mover.FootAt[S];
			const double Moved = std::hypot(Now.X - Was[S].X, Now.Z - Was[S].Z);
			Turned += Moved;
			if (Now.Y < Man().Rig.AnkleHigh + 0.012 && Was[S].Y < Man().Rig.AnkleHigh + 0.012)
			{
				Slid += Moved;
			}
			Was[S] = Now;
		}
	}
	Check(Turned > 0.3, "he turns by stepping (" + std::to_string(Turned) + " m)");
	Check(Slid < 0.3 * Turned, "and hardly slides (" + std::to_string(Slid) + " m of it)");
	// On a step: one foot higher than the other.
	A.Order.Floor[Body::R] = 0.18;
	A.Go(1.0);
	Near(A.Mover.FootAt[Body::R].Y - A.Mover.FootAt[Body::L].Y, 0.18, "a foot on a step stands on it", 0.03);
}

TEST(body_reload_goes_round)
{
	for (int K = 0; K < 4; ++K)
	{
		Actor A;
		A.Order.Kind = static_cast<Body::Hold>(K);
		A.Go(1.0);
		double Far = 0.0;
		bool bHidden = false;
		for (int I = 0; I <= 60; ++I)
		{
			A.Order.Reload = I / 60.0;
			A.Go(1.0 / 60.0 + 1e-6);
			Far = std::max(Far, Off(A, Body::L));
			bHidden = bHidden || !A.Mover.bMagazineShown;
			Check(Off(A, Body::R) < 0.075, std::string(Kinds[K]) + ": the right hand stays on the grip through it");
		}
		A.Order.Reload = -1.0;
		A.Go(0.5);
		Check(Far > 0.15, std::string(Kinds[K]) + ": the left hand leaves the weapon");
		Check(Off(A, Body::L) < 0.085, std::string(Kinds[K]) + ": and is back on it at the end");
		Check(A.Mover.bMagazineShown && (A.Mover.MagazineAt.P - A.Mover.WeaponAt.P).Length() < 1e-6, std::string(Kinds[K]) + ": the magazine is in the weapon");
		Check(bHidden == (K != static_cast<int>(Body::Hold::Shotgun)), std::string(Kinds[K]) + ": a new magazine is fetched");
	}
}

TEST(body_gives_way_where_it_is_hit)
{
	Actor A;
	A.Go(1.0);
	const Vec3 Was = A.Bone(Man().Rig.Head).P;
	A.Mover.Hit({{0.0, 1.35, -0.12}, {0.0, 0.0, 1.0}, 1.0});
	double Back = 0.0;
	for (int I = 0; I < 20; ++I)
	{
		A.Go(1.0 / 60.0);
		Back = std::max(Back, A.Bone(Man().Rig.Head).P.Z - Was.Z);
	}
	Check(Back > 0.02 && Back < 0.4, "shot from the front the head goes back (" + std::to_string(Back) + " m)");
	A.Go(1.5);
	Check((A.Bone(Man().Rig.Head).P - Was).Length() < 0.03, "and he stands as he did after");
}
