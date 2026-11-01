// Life mode's hunting: an animal grazes and wanders near home, runs from a soldier it senses
// (nearer when crouched or prone) or a shot it hears, is hit body or head by the hitscan, dies,
// and its carcass is butchered once for meat.
#include "../Source/WorldOfWarriors/Rules/WowHunt.h"
#include "harness.h"

#include <cmath>
#include <limits>

using namespace Wow;
using namespace Wow::Hunt;

namespace
{
const Vec3 Origin{0.0, 0.0, 0.0};

Steer Run(Animal& A, Vec3& Feet, double Seconds, const std::vector<Threat>& T = {})
{
	Steer S;
	for (double t = 0.0; t < Seconds; t += 0.1)
	{
		S = A.Step(0.1, Feet, T, false, Origin);
		Feet = Feet + S.Velocity * 0.1;
	}
	return S;
}
}

TEST(hunt_def_and_senses)
{
	AnimalDef D;
	D.Id = "gazelle";
	Check(Valid(D), "the default gazelle is valid");
	AnimalDef Bad = D;
	Bad.RunSpeed = D.WalkSpeed;
	Check(!Valid(Bad), "it runs faster than it walks");
	Bad = D;
	Bad.MeatItem = "item.unknown";
	Check(!Valid(Bad), "its meat is an item");
	Bad = D;
	Bad.Health = std::numeric_limits<double>::quiet_NaN();
	Check(!Valid(Bad), "no NaN");
	Bad = D;
	Bad.CrouchSense = 1.5;
	Check(!Valid(Bad), "crouching is never seen further than standing");
	Bad = D;
	Bad.ProneSense = 0.9;
	Check(!Valid(Bad), "nor prone further than crouching");
	Check(SenseRange(D, Movement::Stand) > SenseRange(D, Movement::Crouch) && SenseRange(D, Movement::Crouch) > SenseRange(D, Movement::Prone),
		"standing is seen furthest, prone nearest");
}

TEST(hunt_wanders_near_home)
{
	AnimalDef D;
	D.Id = "gazelle";
	Animal A(D, Origin, 7);
	Vec3 Feet = Origin;
	bool bWalked = false;
	double Far = 0.0;
	for (int I = 0; I < 6000; ++I)  // ten minutes
	{
		const Steer S = A.Step(0.1, Feet, {}, false, Origin);
		bWalked = bWalked || S.bMoving;
		Check(!S.bMoving || std::abs(S.Velocity.Length() - D.WalkSpeed) < 1e-9, "unscared, it only walks");
		Feet = Feet + S.Velocity * 0.1;
		Far = std::max(Far, std::hypot(Feet.X, Feet.Z));
	}
	Check(bWalked, "it moves now and then");
	Check(Far < D.Roam + 25.0, "it stays near home");
	Animal Same(D, Origin, 7);
	Vec3 F2 = Origin;
	Animal Again(D, Origin, 7);
	Vec3 F3 = Origin;
	Run(Same, F2, 30.0);
	Run(Again, F3, 30.0);
	Check(F2.X == F3.X && F2.Z == F3.Z, "the same seed, the same walk");
}

TEST(hunt_flees_soldiers_and_shots)
{
	AnimalDef D;
	D.Id = "gazelle";
	Animal A(D, Origin, 3);
	Vec3 Feet = Origin;
	// A soldier crouching at 30 m: not sensed (45 x 0.55 = 24.75); standing there: sensed.
	Steer S = A.Step(0.1, Feet, {{{30.0, 0.0, 0.0}, Movement::Crouch}}, false, Origin);
	Check(A.GetMood() != Mood::Flee, "a crouching hunter at 30 m is not sensed");
	S = A.Step(0.1, Feet, {{{30.0, 0.0, 0.0}, Movement::Stand}}, false, Origin);
	Check(A.GetMood() == Mood::Flee && std::abs(S.Velocity.Length() - D.RunSpeed) < 1e-9, "standing: it runs");
	Check(S.Velocity.X < 0.0, "away from the soldier (he is at +X)");
	// A steady line while the danger stays (no zigzag).
	const Steer S1 = A.Step(0.1, Feet, {{{30.0, 0.0, 0.0}, Movement::Stand}}, false, Origin);
	const Steer S2 = A.Step(0.1, Feet, {{{30.0, 0.0, 0.0}, Movement::Stand}}, false, Origin);
	Check(std::abs(YawOf(S1.Velocity) - YawOf(S2.Velocity)) < 1e-12, "the same heading, think after think");
	Vec3 F = Feet;
	Run(A, F, D.FleeSeconds + 1.0);
	Check(A.GetMood() != Mood::Flee, "it calms down once out of sight");
	Animal B(D, Origin, 4);
	B.Step(0.1, Origin, {}, true, Vec3{0.0, 0.0, 100.0});
	Check(B.GetMood() == Mood::Flee, "a shot at 100 m: it runs");
	Animal C(D, Origin, 5);
	C.Step(0.1, Origin, {}, true, Vec3{0.0, 0.0, 400.0});
	Check(C.GetMood() != Mood::Flee, "a shot at 400 m: not heard");
}

TEST(hunt_hit_kill_butcher)
{
	AnimalDef D;
	D.Id = "gazelle";
	// Facing yaw 0 (-Z): a shot from the side at body height hits the body, at head height the head.
	const Vec3 From{-20.0, D.BodyHeight, 0.0};
	const Hit Body = HitAnimal(From, {1.0, 0.0, 0.0}, Origin, 0.0, D, 100.0);
	Check(Body.bHit && !Body.bHead && std::abs(Body.Dist - (20.0 - D.BodyRadius)) < 1e-6, "the body");
	const Hit Head = HitAnimal({-20.0, D.HeadHeight, -D.HeadForward}, {1.0, 0.0, 0.0}, Origin, 0.0, D, 100.0);
	Check(Head.bHit && Head.bHead, "the head");
	Check(!HitAnimal({-20.0, 2.5, 0.0}, {1.0, 0.0, 0.0}, Origin, 0.0, D, 100.0).bHit, "over its back: a miss");
	Check(!HitAnimal(From, {1.0, 0.0, 0.0}, Origin, 0.0, D, 10.0).bHit, "beyond the wall: no hit");
	Check(HitAnimal({0.0, D.BodyHeight, 20.0}, {0.0, 0.0, -1.0}, Origin, 0.0, D, 100.0).bHit, "from behind, along the spine");
	Animal A(D, Origin, 9);
	Check(!A.Hurt(30.0, Origin, From) && A.GetMood() == Mood::Flee, "wounded: it runs");
	Check(!A.Hurt(-5.0, Origin, From) && !A.Hurt(std::numeric_limits<double>::infinity(), Origin, From), "no healing, no infinities");
	Check(A.Hurt(40.0, Origin, From) && !A.IsAlive(), "killed");
	Check(!A.Hurt(10.0, Origin, From), "killed once");
	Check(!A.Step(0.1, Origin, {}, true, Origin).bMoving, "the dead do not run");
	const Balance B;
	Character Me = NewCharacter(DefaultAttributes(B), B);
	Me.Supplies.clear();
	Carcass K(D);
	Check(K.Butcher(Me) == D.Meat && Me.Supplies["item.meat_raw"] == D.Meat, "butchered: raw meat");
	Check(K.Butcher(Me) == 0 && Me.Supplies["item.meat_raw"] == D.Meat && K.Butchered(), "once");
}
