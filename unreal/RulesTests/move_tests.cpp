// How a body moves (Rules/WowMove.h): its weight, going down and up, the slide, what it climbs, a
// fight's breath, being knocked down; and the camera's life (Rules/WowCamera.h).
#include "../Source/WorldOfWarriors/Rules/WowCamera.h"
#include "../Source/WorldOfWarriors/Rules/WowMove.h"
#include "../Source/WorldOfWarriors/Rules/WowWounds.h"
#include "harness.h"

#include <algorithm>
#include <vector>

using namespace Wow;
using namespace Wow::Movement;

namespace
{
struct Box
{
	Vec3 Lo;
	Vec3 Hi;
};

// Solid boxes: the walls and floors of a small world.
struct Boxes : ISolid
{
	std::vector<Box> All;

	bool Ray(const Vec3& A, const Vec3& B, Vec3& Hit) const override
	{
		double Best = 2.0;
		for (const Box& X : All)
		{
			double T0 = 0.0;
			double T1 = 1.0;
			const double O[3] = {A.X, A.Y, A.Z};
			const double D[3] = {B.X - A.X, B.Y - A.Y, B.Z - A.Z};
			const double Lo[3] = {X.Lo.X, X.Lo.Y, X.Lo.Z};
			const double Hi[3] = {X.Hi.X, X.Hi.Y, X.Hi.Z};
			bool bIn = true;
			for (int I = 0; I < 3 && bIn; ++I)
			{
				if (std::fabs(D[I]) < 1e-12)
				{
					bIn = O[I] > Lo[I] && O[I] < Hi[I];
					continue;
				}
				const double P = (Lo[I] - O[I]) / D[I];
				const double Q = (Hi[I] - O[I]) / D[I];
				T0 = std::max(T0, std::min(P, Q));
				T1 = std::min(T1, std::max(P, Q));
				bIn = T0 <= T1;
			}
			Best = bIn ? std::min(Best, T0) : Best;
		}
		Hit = A.Lerp(B, Best);
		return Best <= 1.0;
	}
	bool Room(const Vec3& F, double Height) const override
	{
		for (const Box& X : All)
		{
			if (F.X + 0.28 > X.Lo.X && F.X - 0.28 < X.Hi.X && F.Z + 0.28 > X.Lo.Z && F.Z - 0.28 < X.Hi.Z && F.Y + 0.05 < X.Hi.Y && F.Y + Height > X.Lo.Y)
			{
				return false;
			}
		}
		return true;
	}
};

Boxes Ground()
{
	Boxes W;
	W.All.push_back({{-50, -1, -50}, {50, 0, 50}});
	return W;
}

// Seconds until the speed is within a little of `Until`.
double Takes(Vec3 V, const Vec3& Wish, double Max, double Until, double Most = 3.0)
{
	double T = 0.0;
	while (T < Most && std::fabs(V.Length() - Until) > 0.05)
	{
		V = GroundVelocity(V, Wish, Max, 3.8, 1.0 / 120.0);
		T += 1.0 / 120.0;
	}
	return T;
}
}

TEST(move_weight)
{
	const Vec3 Ahead{0, 0, -1};
	const double Run = Takes({}, Ahead, 3.8, 3.8);
	Check(Run > 0.2 && Run < 0.35, "a run is gathered in about a quarter of a second");
	const double Sprint = Takes({}, Ahead, 5.6, 5.6);
	Check(Sprint > 0.5 && Sprint < 0.8, "a sprint takes about twice that");
	const double Stop = Takes({0, 0, -5.6}, {}, 5.6, 0.0);
	Check(Stop > 0.3 && Stop < 0.5, "a sprint runs out over a step or two");
	Check(Takes({0, 0, -1.6}, {}, 1.6, 0.0) < 0.2, "a walk stops at once, nearly");
	// Turned right round at a run it stops first, then comes back.
	Vec3 V{0, 0, -3.8};
	double T = 0.0;
	while (V.Z < 3.7 && T < 2.0)
	{
		V = GroundVelocity(V, {0, 0, 1}, 3.8, 3.8, 1.0 / 60.0);
		T += 1.0 / 60.0;
	}
	Check(T > 0.3 && T < 0.6, "turning back takes both");
	// Never past what is asked for, whatever the step's length.
	V = {};
	for (int I = 0; I < 40; ++I)
	{
		V = GroundVelocity(V, Ahead, 5.6, 3.8, 0.1);
	}
	Near(V.Length(), 5.6, "the pace holds");
	const Vec3 Slow = GroundVelocity({0, 0, -5.6}, Ahead, 1.6, 3.8, 0.05);
	Check(Slow.Length() < 5.6 && Slow.Length() > 4.0, "down to a slower gait, not at once");
	Near(LandKeep(3.2), 1.0, "a jump's landing keeps the pace");
	Check(LandKeep(8.0) < 0.6, "a hard one does not");
}

TEST(move_going_down)
{
	Posture P;
	Near(P.Eye(false), EyeStand, "standing");
	for (int I = 0; I < 120; ++I)
	{
		P.Step(true, false, false, 1.0 / 120.0);
	}
	Near(P.Eye(false), EyeCrouch, "crouched");
	Check(P.Stance(false) == Crouch, "and the rules know it");
	P = Posture();
	double WentLow = 0.0;
	double T = 0.0;
	double Was = P.Eye(false);
	bool bSmooth = true;
	while (P.Lying < 1.0 && T < 3.0)
	{
		P.Step(false, true, false, 1.0 / 60.0);
		T += 1.0 / 60.0;
		bSmooth = bSmooth && std::fabs(P.Eye(false) - Was) < 0.12;
		Was = P.Eye(false);
		if (P.Stance(false) == Prone && WentLow == 0.0)
		{
			WentLow = T;
		}
	}
	Near(T, DownTime, "down in its time", 0.05);
	Check(WentLow > 0.3 && WentLow < T, "lying once the chest is down, not on the key");
	Check(bSmooth, "the eye never jumps");
	Near(P.Eye(false), EyeProne, "lying");
	Near(P.Ahead(), ProneEyeAhead, "the eye over the hands");
	Check(P.Settled() && !P.Busy(), "at rest there");
	P.Step(false, false, false, 0.2);
	Check(P.Busy(), "getting up takes time too");
}

TEST(move_slide)
{
	const Balance B;
	Check(!SlideStarts(B.RunSpeed, true, B) && SlideStarts(B.SprintSpeed, true, B), "only out of a sprint");
	Check(!SlideStarts(B.SprintSpeed, false, B), "and on the ground");
	Vec3 V = Vec3{0, 0, -1} * (B.SprintSpeed * SlideBoost);
	double Way = 0.0;
	double T = 0.0;
	while (T < SlideTime && V.Length() > SlideMinSpeed)
	{
		V = SlideStep(V, {0, 1, 0}, 9.8, 1.0 / 60.0);
		Way += V.Length() / 60.0;
		T += 1.0 / 60.0;
	}
	Check(Way > 2.0 && Way < 4.0, "about three metres");
	const Vec3 Hill = Vec3{0, std::cos(0.3), -std::sin(0.3)};
	Check(SlideStep({0, 0, -5}, Hill, 9.8, 0.1).Length() > SlideStep({0, 0, -5}, {0, 1, 0}, 9.8, 0.1).Length(), "further downhill");
}

TEST(move_vault_climb_over)
{
	Boxes W = Ground();
	TraversePath P;
	Check(!FindTraverse(W, {}, 0.0, P), "nothing ahead: nothing to climb");
	W.All.push_back({{-3, 0, -4}, {3, 1.0, -1}});   // a metre high, three deep
	Check(FindTraverse(W, {}, 0.0, P) && P.Kind == Traverse::Vault, "a crate is vaulted onto");
	Near(P.To.Y, 1.02, "onto its top");
	Near(P.Total, VaultTime, "quickly");
	Check(!FindTraverse(W, {}, Math::Pi, P), "not with the back to it");
	Check(!FindTraverse(W, {0, 0, 1}, 0.0, P), "nor out of reach");
	W.All.back().Hi.Y = 2.0;
	Check(FindTraverse(W, {}, 0.0, P) && P.Kind == Traverse::Climb && P.Total == ClimbTime, "a high ledge is climbed");
	W.All.back().Hi.Y = 2.6;
	{
		// Pulled up along it, not flung up: halfway through the feet are still under its edge, and the
		// body goes in over it only once they are nearly there.
		TraversePath C;
		W.All.back().Hi.Y = 2.0;
		FindTraverse(W, {}, 0.0, C);
		Check(C.At(0.35).Y < 1.0 && C.At(0.5).Y < 1.75, "a high ledge takes its time");
		for (double T = 0.0; T <= 1.0; T += 0.01)
		{
			Check(C.At(T).Z > -0.75 || C.At(T).Y > 2.0 - 0.36, "not through its face");
			Check(C.At(T).Y < 2.12, "nor high over it");
		}
		W.All.back().Hi.Y = 2.6;
	}
	Check(!FindTraverse(W, {}, 0.0, P), "one out of reach is not");
	W.All.back().Hi.Y = 1.0;
	W.All.push_back({{-3, 2.0, -4}, {3, 3.0, -1}});
	Check(!FindTraverse(W, {}, 0.0, P), "nor where there is no room to stand");
	// A garden wall: over it to the other side.
	W = Ground();
	W.All.push_back({{-3, 0, -1.2}, {3, 0.95, -1.0}});
	Check(FindTraverse(W, {}, 0.0, P) && P.Kind == Traverse::Over, "a thin wall is gone over");
	Check(P.To.Z < -1.2 - 0.2, "set down past it");
	Check(P.At(0.5).Y > 0.95 - 0.25, "at its top halfway, the legs drawn up");
	Near(P.At(0.0).Y, 0.0, "from the feet");
	Near((P.At(1.0) - P.To).Length(), 0.0, "to the end of it");
	Near(P.To.Y, 0.02, "down to the ground behind it");
	double Lowest = 9.0;
	double Highest = 0.0;
	for (double T = 0.0; T <= 1.0; T += 0.01)
	{
		const Vec3 F = P.At(T);
		Highest = std::max(Highest, F.Y);
		if (F.Z < -1.0 && F.Z > -1.2)
		{
			Lowest = std::min(Lowest, F.Y);
		}
	}
	Check(Lowest > 0.95 - 0.36 && Highest < 1.0, "close over its top with the legs drawn up, not in a great leap");
	// The same wall with a drop behind it.
	W.All = {{{-9, -0.2, -1.2}, {9, 0.0, 9}}, {{-3, 0, -1.2}, {3, 0.95, -1.0}}};
	Check(FindTraverse(W, {}, 0.0, P) && P.Kind == Traverse::Over && P.To.Y < -0.1 && P.To.Y > -0.6, "over a drop it lets itself down, and falls from there");
}

TEST(move_window)
{
	Boxes W = Ground();
	// A wall with an opening: sill at 0.9, lintel at 2.0, one metre and a half wide.
	W.All.push_back({{-3, 0, -1.25}, {3, 0.9, -1.0}});
	W.All.push_back({{-3, 2.0, -1.25}, {3, 3.0, -1.0}});
	W.All.push_back({{-3, 0.9, -1.25}, {-0.75, 2.0, -1.0}});
	W.All.push_back({{0.75, 0.9, -1.25}, {3, 2.0, -1.0}});
	TraversePath P;
	Check(FindTraverse(W, {}, 0.0, P) && P.Kind == Traverse::Window, "through the opening");
	Near(P.To.Y, 0.02, "onto the floor inside");
	Check(P.To.Z < -1.6, "well past the wall");
	double Lowest = 9.0;
	for (double T = 0.0; T <= 1.0; T += 0.01)
	{
		const Vec3 F = P.At(T);
		if (F.Z < -1.0 && F.Z > -1.25)
		{
			Lowest = std::min(Lowest, F.Y);
		}
	}
	Check(Lowest > 0.9, "over the sill, not through it");
	for (double T = 0.0; T <= 1.0; T += 0.01)
	{
		const EyeOver E = OverEye(P.Kind, T);
		const Vec3 Eye = P.At(T) + Vec3{0.0, EyeStand - E.Down, -E.Ahead};
		Check(Eye.Z > -0.85 || Eye.Z < -1.4 || (Eye.Y > 0.95 && Eye.Y < 1.9), "the eye through the opening too, not through the wall over it");
	}
	Check(!FindTraverse(W, {-0.7, 0, 0}, 0.0, P), "not where a shoulder would catch");
	// A narrow slot is no window.
	W.All[3].Hi.X = -0.15;
	W.All[4].Lo.X = 0.15;
	Check(!FindTraverse(W, {}, 0.0, P), "a slot is none");
}

TEST(move_breath)
{
	const Balance B;
	FightBreath F;
	F.Reset(B);
	double T = 0.0;
	while (!F.bWinded && T < 100.0)
	{
		F.Step(true, 1.0, false, 0.1, B);
		T += 0.1;
	}
	Near(T, B.FightStamina / B.FightSprintPerSec, "a sprint lasts as long as the breath", 0.2);
	Check(!F.Jump(B) && F.AimFactor(B) > 1.0, "spent: no jump, and the hands shake");
	F.Step(false, 1.0, false, B.FightRegenDelay * 0.9, B);
	Check(F.Stamina <= 0.0, "it waits before it comes back");
	F.Step(false, 1.0, false, 0.5, B);
	Check(F.bWinded, "not yet");
	F.Step(false, 1.0, false, 2.0, B);
	Check(!F.bWinded && F.Jump(B), "back: it runs and jumps again");
	Character C;
	Near(Wounds::KickFactor(C, B), 1.0, "whole arms hold the kick");
	C.bArmWound = true;
	Near(Wounds::KickFactor(C, B), B.WoundArmKick, "a hurt one less");
}

TEST(move_knocked_down)
{
	Downed::State S;
	Check(!S.Falls(false) && S.Falls(true), "only while a mate stands");
	S.Knock();
	Check(S.Step(false, 1.0) == 0 && S.Hp < Downed::BleedHp, "it bleeds");
	for (int I = 0; I < 4; ++I)
	{
		S.Step(true, 1.0);
	}
	const double Was = S.Hp;
	S.Step(true, 0.5);
	Near(S.Hp, Was, "not while someone works on it");
	S.Step(false, 1.0);
	Near(S.Revive, 2.5, "let go of, the work is lost");
	int R = 0;
	for (int I = 0; I < 10 && R == 0; ++I)
	{
		R = S.Step(true, 0.5);
	}
	Check(R == 1 && !S.bDown && !S.Falls(true), "raised, and the next time is the end");
	Downed::State D;
	D.Knock();
	R = 0;
	double T = 0.0;
	while (R == 0 && T < 60.0)
	{
		R = D.Step(false, 0.1);
		T += 0.1;
	}
	Check(R == -1, "nobody came");
	Near(T, Downed::BleedHp / Downed::BleedRate, "in its time", 0.2);
	D.Knock();
	Check(D.Hurt(40.0) && !D.Hurt(70.0), "shot on the ground, it dies of it");
}

TEST(view_head)
{
	View::Head H;
	View::HeadIn In;
	In.Dt = 1.0 / 60.0;
	View::HeadOut O = H.Step(In);
	Near(O.Offset.Length() + std::fabs(O.Pitch) + std::fabs(O.Roll), 0.0, "standing still the view is still");
	In.Speed = 1.6;
	double Most = 0.0;
	double Turned = 0.0;
	for (int I = 0; I < 300; ++I)
	{
		O = H.Step(In);
		Most = std::max(Most, std::fabs(O.Offset.Y));
		Turned = std::max({Turned, std::fabs(O.Pitch), std::fabs(O.Roll)});
	}
	Check(Most > 0.01 && Most < 0.03, "walking the head dips a centimetre or two");
	Check(Turned < 0.5, "and hardly turns: nobody gets sick");
	In.Speed = 5.6;
	In.bSprinting = true;
	for (int I = 0; I < 120; ++I)
	{
		O = H.Step(In);
	}
	Check(O.Fov > 1.04, "a sprint opens the view");
	// A landing dips and comes back.
	H.Reset();
	In = {};
	In.Dt = 1.0 / 60.0;
	In.bGrounded = false;
	In.Down = 6.0;
	H.Step(In);
	In.bGrounded = true;
	double Deep = 0.0;
	for (int I = 0; I < 90; ++I)
	{
		O = H.Step(In);
		Deep = std::min(Deep, O.Offset.Y);
	}
	Check(Deep < -0.04 && Deep > -0.36, "the knees give");
	Check(std::fabs(O.Offset.Y) < 0.004, "and straighten");
	// A hit from the front throws the head up; it settles.
	H.Hurt(30.0, 0.0, 1.0);
	double Up = 0.0;
	for (int I = 0; I < 60; ++I)
	{
		O = H.Step(In);
		Up = std::max(Up, O.Pitch);
	}
	Check(Up > 1.5 && Up <= 9.0 && std::fabs(O.Pitch) < 0.1, "a blow, then steady");
	// Shocks: near ones more, never past the most, gone in a second or so.
	Check(View::Head::BlastShake(4.0) > View::Head::BlastShake(20.0) && View::Head::BlastShake(60.0) == 0.0, "a near blast more than a far one");
	Check(View::Head::PassShake(0.5) > 0.05 && View::Head::PassShake(3.0) == 0.0, "a round close by");
	H.Shake(5.0);
	Near(H.ShakeNow(), 1.0, "at most the most");
	for (int I = 0; I < 180; ++I)
	{
		O = H.Step(In);
	}
	Check(H.ShakeNow() == 0.0 && std::fabs(O.Roll) < 0.01, "and gone");
}

TEST(view_shoulder)
{
	const View::Boom Far = View::ShoulderBoom(0.0, 0.0, 0.0);
	const View::Boom Close = View::ShoulderBoom(1.0, 0.0, 0.0);
	Check(Far.Back.Z > Close.Back.Z && Close.Back.Z > 1.0, "aiming brings it in, still outside the body");
	Check(Far.Side.X > 0.4, "over the right shoulder");
	Check(View::BoomTooClose(0.4, 0.3, false) && !View::BoomTooClose(2.5, 0.5, false), "against a wall: the eye's own view");
	Check(View::BoomTooClose(0.65, 0.5, true) && !View::BoomTooClose(0.65, 0.5, false), "without flickering at the edge");
}
