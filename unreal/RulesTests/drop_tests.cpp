// The combat operation's drop: the plane crosses the area through its middle, high up; jumping
// keeps a little of its speed; the free fall glides or dives with the look; the parachute opens
// by itself low down or on Jump under its earliest height; under it the fall is slow and steered.
#include "../Source/WorldOfWarriors/Rules/WowDrop.h"
#include "harness.h"

#include <cmath>

using namespace Wow;
using namespace Wow::Drop;

TEST(drop_plane_path)
{
	const Rect Area{-180.0, -120.0, 360.0, 240.0};
	for (uint64_t Seed = 1; Seed <= 50; ++Seed)
	{
		const Flight F = Flight::For(Area, 2.0, Seed);
		Near(F.From.Y, 222.0, "220 m over the ground", 1e-9);
		Near(F.Velocity.Length(), PlaneSpeed, "at the plane's speed", 1e-9);
		Check(F.Velocity.Y == 0.0, "level");
		// The middle of the path is near the middle of the area.
		const Vec3 Mid = F.At(F.Duration * 0.5);
		Check(std::hypot(Mid.X - 0.0, Mid.Z - 0.0) <= 0.15 * std::hypot(360.0, 240.0) * 0.5 + 1e-6, "through the middle");
		// It starts and ends outside the area.
		const auto Outside = [&Area](const Vec3& P) {
			return P.X < Area.X - 1.0 || P.X > Area.X + Area.W + 1.0 || P.Z < Area.Y - 1.0 || P.Z > Area.Y + Area.H + 1.0;
		};
		Check(Outside(F.At(0.0)) && Outside(F.At(F.Duration)), "from outside to outside");
		Near(F.Share(F.Duration), 1.0, "share 1 at the far end", 1e-12);
		const double J = BotJumpShare(Seed);
		Check(J >= BotJumpFirst && J <= BotJumpLast, "bots jump along the middle of the path");
	}
	const Flight A = Flight::For(Area, 0.0, 7);
	const Flight B = Flight::For(Area, 0.0, 7);
	const Flight C = Flight::For(Area, 0.0, 8);
	Check(A.From.X == B.From.X && A.Velocity.Z == B.Velocity.Z, "the same round, the same path (every machine agrees)");
	Check(A.Velocity.X != C.Velocity.X, "another round, another direction");
}

TEST(drop_leave_and_fall)
{
	Input In;
	const Vec3 PlaneV{32.0, 0.0, 0.0};
	StepResult R = Step(Phase::Plane, PlaneV, In, 220.0, 9.8, 1.0 / 60.0, PlaneV);
	Check(R.Next == Phase::Plane && R.Velocity.X == 32.0, "aboard: carried along");
	In.Buttons = Input::Jump;
	R = Step(Phase::Plane, PlaneV, In, 220.0, 9.8, 1.0 / 60.0, PlaneV);
	Check(R.Next == Phase::FreeFall, "jump: out");
	Near(R.Velocity.X, 8.0, "a quarter of the plane's speed", 1e-9);
	// Falling looking level vs straight down, for 6 s.
	auto Fall = [](double Pitch, Vec2 Move) {
		Input I;
		I.Pitch = Pitch;
		I.Move = Move;
		Vec3 V{};
		for (int T = 0; T < 360; ++T)
		{
			V = Step(Phase::FreeFall, V, I, 1000.0, 9.8, 1.0 / 60.0).Velocity;
		}
		return V;
	};
	const Vec3 Level = Fall(0.0, {0.0, -1.0});
	const Vec3 Dive = Fall(-1.4, {0.0, -1.0});
	Near(Level.Y, -FallSlow, "level: falls at the slow speed", 1e-6);
	Near(Dive.Y, -FallFast, "diving: the fast one", 1e-6);
	Near(Level.Z, -GlideLevel, "level: glides forward fast", 1e-6);
	Near(Dive.Z, -GlideDiving, "diving: less across", 1e-6);
	Near(Fall(-0.6, {0.0, 0.0}).Y, -(FallSlow + FallFast) * 0.5, "half a dive: half way", 1e-6);
}

TEST(drop_parachute_opens)
{
	Input In;
	const Vec3 V{0.0, -40.0, -10.0};
	Check(Step(Phase::FreeFall, V, In, 160.0, 9.8, 0.016).Next == Phase::FreeFall, "high up: still falling");
	In.Buttons = Input::Jump;
	Check(Step(Phase::FreeFall, V, In, 160.0, 9.8, 0.016).Next == Phase::FreeFall, "jump over 150 m: too high to open");
	const StepResult Early = Step(Phase::FreeFall, V, In, 149.0, 9.8, 0.016);
	Check(Early.Next == Phase::Chute, "jump under 150 m: it opens");
	Near(Early.Velocity.Y, -ChuteFall, "braked to the parachute's fall", 1e-9);
	In.Buttons = 0;
	Check(Step(Phase::FreeFall, V, In, 55.0, 9.8, 0.016).Next == Phase::Chute, "55 m: it opens by itself");
	// Under the parachute: steered, slow.
	In.Move = {1.0, 0.0};
	Vec3 C = Early.Velocity;
	for (int T = 0; T < 300; ++T)
	{
		const StepResult S = Step(Phase::Chute, C, In, 40.0, 9.8, 1.0 / 60.0);
		Check(S.Next == Phase::Chute, "until landing");
		C = S.Velocity;
	}
	Near(C.Y, -ChuteFall, "falls at 5.5 m/s", 1e-9);
	Near(C.X, ChuteSpeed, "steered right at 7 m/s", 1e-6);
	Check(std::fabs(C.Z) < 1e-6, "the forward speed bled off");
	Check(Step(Phase::Ground, {1.0, 0.0, 0.0}, In, 0.0, 9.8, 0.016).Velocity.X == 1.0, "on the ground: nothing changes");
	Check(HandsBusy(Phase::Chute) && HandsBusy(Phase::FreeFall) && HandsBusy(Phase::Plane) && !HandsBusy(Phase::Ground),
		"no weapon until landed");
	// From 220 m it takes a while, as in PUBG, but not too long.
	Input Down;
	Down.Pitch = -1.4;
	double H = 220.0;
	Vec3 Vel{};
	Phase P = Phase::FreeFall;
	double T = 0.0;
	while (H > 0.0 && T < 120.0)
	{
		const StepResult S = Step(P, Vel, Down, H, 9.8, 1.0 / 60.0);
		P = S.Next;
		Vel = S.Velocity;
		H += Vel.Y / 60.0;
		T += 1.0 / 60.0;
	}
	Check(T > 12.0 && T < 25.0, "a diving drop takes 12-25 s to the ground");
}

TEST(drop_wish_form_matches)
{
	Input In;
	In.Move = {0.6, -0.8};
	In.Yaw = 0.7;
	In.Pitch = -0.5;
	const Vec3 V{3.0, -20.0, -4.0};
	const StepResult A = Step(Phase::FreeFall, V, In, 400.0, 9.8, 0.016);
	const StepResult B = Step(Phase::FreeFall, V, Movement::WishDir(In), In.Pitch, false, 400.0, 9.8, 0.016);
	Check(A.Next == B.Next && (A.Velocity - B.Velocity).Length() < 1e-12, "the frame form and the movement's form agree");
	const StepResult Big = Step(Phase::Chute, {}, Vec3{5.0, 3.0, 0.0}, 0.0, false, 40.0, 9.8, 10.0);
	Near(Big.Velocity.X, ChuteSpeed, "a stick over unit length is cut to unit (and its height ignored)", 1e-9);
}

TEST(drop_hands_buttons)
{
	Input In;
	In.Buttons = Input::AllButtons;
	In.Buttons &= ~HandButtons;
	Check(!In.Has(Input::Fire) && !In.Has(Input::Aim) && !In.Has(Input::Grenade) && !In.Has(Input::Reload) && !In.Has(Input::Heal),
		"no firing, aiming, throwing, reloading or healing in the air");
	Check(In.Has(Input::Jump) && In.Has(Input::Sprint), "jump (the parachute) and the rest still work");
}
