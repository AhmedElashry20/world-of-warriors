// The combat operation's drop: the plane crosses the area through its middle, high up, banked onto
// its line and off it; the hold is walked, sat in and run out of; jumping keeps a little of its
// speed; the free fall glides or dives with the look or the stick; the parachute opens by itself low
// down or on Jump under its earliest height; under it the fall is slow, steered, and flared.
#include "../Source/WorldOfWarriors/Rules/WowDrop.h"
#include "harness.h"

#include <algorithm>
#include <cmath>

using namespace Wow;
using namespace Wow::Drop;

TEST(drop_plane_path)
{
	const Rect Area{-180.0, -120.0, 360.0, 240.0};
	for (uint64_t Seed = 1; Seed <= 50; ++Seed)
	{
		const Flight F = Flight::For(Area, 2.0, Seed);
		Near(F.From.Y, 2.0 + Height, "its height over the ground", 1e-9);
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
	StepResult R = Step(Phase::Plane, PlaneV, In, Height, 9.8, 1.0 / 60.0, PlaneV);
	Check(R.Next == Phase::Plane && R.Velocity.X == 32.0, "aboard: carried along");
	In.Buttons = Input::Jump;
	R = Step(Phase::Plane, PlaneV, In, Height, 9.8, 1.0 / 60.0, PlaneV);
	Check(R.Next == Phase::FreeFall, "jump: out");
	Near(R.Velocity.X, 8.0, "a quarter of the plane's speed", 1e-9);
	Near(R.Velocity.Y, ExitLeap, "leaping off the ramp", 1e-9);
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
	const Vec3 Level = Fall(0.0, {1.0, 0.0});
	const Vec3 Dive = Fall(-1.4, {1.0, 0.0});
	Near(Level.Y, -FallSlow, "level: falls at the slow speed", 1e-6);
	Near(Dive.Y, -FallFast, "diving: the fast one", 1e-6);
	Near(Level.X, GlideLevel, "level: glides across fast", 1e-6);
	Near(Dive.X, GlideDiving, "diving: less across", 1e-6);
	const Vec3 Pushed = Fall(0.0, {0.0, -1.0});
	Near(Pushed.Y, -FallFast, "the stick pushed forward dives too", 1e-6);
	Near(Pushed.Z, -GlideDiving, "and goes that way", 1e-6);
	Near(Fall(-0.6, {0.0, 0.0}).Y, -(FallSlow + FallFast) * 0.5, "half a dive: half way", 1e-6);
}

TEST(drop_parachute_opens_again)
{
	Check(OpensAgain(true, 15.0, -4.0), "off a roof, falling: Jump opens it again");
	Check(!OpensAgain(false, 15.0, -4.0), "not by itself");
	Check(!OpensAgain(true, 15.0, 2.0) && !OpensAgain(true, 15.0, -1.0), "not on the way up, nor at the top of a hop");
	Check(!OpensAgain(true, AgainHeight - 0.5, -4.0), "too low for it to fill");
	// From as low as it may be, opened at once: flying, and no harm on landing.
	double Up = AgainHeight;
	Vec3 V{3.0, -AgainSink, 0.0};
	while (Up > 0.0)
	{
		V = Step(Phase::Chute, V, Input(), Up, 9.8, 1.0 / 60.0).Velocity;
		Up += V.Y / 60.0;
	}
	Check(-V.Y < 2.5, "and it lands softly from there");
}

TEST(drop_parachute_opens)
{
	Input In;
	const Vec3 V{0.0, -FallFast, -10.0};
	Check(Step(Phase::FreeFall, V, In, ChuteEarliest + 10.0, 9.8, 0.016).Next == Phase::FreeFall, "high up: still falling");
	In.Buttons = Input::Jump;
	Check(Step(Phase::FreeFall, V, In, ChuteEarliest + 10.0, 9.8, 0.016).Next == Phase::FreeFall, "jump too high to open");
	const StepResult Early = Step(Phase::FreeFall, V, In, ChuteEarliest - 1.0, 9.8, 0.016);
	Check(Early.Next == Phase::Chute, "jump under the earliest height: it opens");
	In.Buttons = 0;
	Check(Step(Phase::FreeFall, V, In, ChuteOpen, 9.8, 0.016).Next == Phase::Chute, "it opens by itself");
	// The canopy fills: a hard brake, not a wall; well over the ground it flies.
	double H = ChuteOpen;
	double Hardest = 0.0;
	double T = 0.0;
	Vec3 C = V;
	while (C.Y < -ChuteFall - 1e-6 && T < 10.0)
	{
		const Vec3 Was = C;
		C = Step(Phase::Chute, C, In, H, 9.8, 1.0 / 60.0).Velocity;
		Hardest = std::max(Hardest, (C.Y - Was.Y) * 60.0);
		H += C.Y / 60.0;
		T += 1.0 / 60.0;
	}
	Check(T > 1.0 && T < 3.0, "braked over a second or two");
	Check(Hardest > 15.0 && Hardest < 40.0, "a snatch of two to four g");
	Check(H > 40.0, "flying well over the ground");
	// Steered, slow; the stick forward comes down faster, back slower.
	const auto Settle = [](Vec2 Move) {
		Input I;
		I.Move = Move;
		Vec3 W{0.0, -ChuteFall, 0.0};
		for (int K = 0; K < 300; ++K)
		{
			const StepResult S = Step(Phase::Chute, W, I, 40.0, 9.8, 1.0 / 60.0);
			Check(S.Next == Phase::Chute, "until landing");
			W = S.Velocity;
		}
		return W;
	};
	Near(Settle({1.0, 0.0}).Y, -ChuteFall, "its own fall", 1e-9);
	Near(Settle({1.0, 0.0}).X, ChuteSpeed, "steered right", 1e-6);
	Near(Settle({0.0, -1.0}).Y, -ChuteFallFast, "forward: down faster", 1e-9);
	Near(Settle({0.0, 1.0}).Y, -ChuteFallSlow, "back: slower", 1e-9);
	// Flared: from 5 m up the sink and the speed across come off, and it is never a hard landing.
	for (const double Stick : {-1.0, 0.0, 1.0})
	{
		Input I;
		I.Move = {0.0, Stick};
		Vec3 W{0.0, -(Stick < 0.0 ? ChuteFallFast : ChuteFall), Stick * ChuteSpeed};
		double Up = 6.0;
		for (int K = 0; K < 2000 && Up > 0.0; ++K)
		{
			W = Step(Phase::Chute, W, I, Up, 9.8, 1.0 / 60.0).Velocity;
			Up += W.Y / 60.0;
		}
		Check(Up <= 0.0, "it lands");
		Check(-W.Y < 2.6, "softly");
	}
	Check(Step(Phase::Ground, {1.0, 0.0, 0.0}, In, 0.0, 9.8, 0.016).Velocity.X == 1.0, "on the ground: nothing changes");
	Check(HandsBusy(Phase::Chute) && HandsBusy(Phase::FreeFall) && HandsBusy(Phase::Plane) && !HandsBusy(Phase::Ground),
		"no weapon until landed");
	// From the plane it takes a while, as in PUBG, but not too long.
	const auto Seconds = [](double Pitch, double Move) {
		Input I;
		I.Pitch = Pitch;
		I.Move = {0.0, Move};
		double Up = Height;
		Vec3 Vel{};
		Phase P = Phase::FreeFall;
		double Gone = 0.0;
		while (Up > 0.0 && Gone < 200.0)
		{
			const StepResult S = Step(P, Vel, I, Up, 9.8, 1.0 / 60.0);
			P = S.Next;
			Vel = S.Velocity;
			Up += Vel.Y / 60.0;
			Gone += 1.0 / 60.0;
		}
		return Gone;
	};
	const double Fast = Seconds(-1.4, -1.0);
	const double Slow = Seconds(0.0, 0.0);
	Check(Fast > 14.0 && Fast < 24.0, "a diving drop takes 14-24 s to the ground");
	Check(Slow > 30.0 && Slow < 48.0, "a level one 30-48 s");
}

TEST(drop_whole_flight)
{
	const Rect Area{-180.0, -180.0, 360.0, 360.0};
	for (uint64_t Seed = 1; Seed <= 30; ++Seed)
	{
		const Flight F = Flight::For(Area, 0.0, Seed);
		// Over the area it keeps its line (the air's heave aside), and it never jumps.
		PlanePose Was = F.PoseAt(-Approach);
		for (double S = -Approach + 0.02; S < F.Duration + FlyOff; S += 0.02)
		{
			const PlanePose P = F.PoseAt(S);
			const double Gone = (P.At - Was.At).Length();
			Check(Gone < PlaneSpeed * 0.02 * 1.25 && Gone > PlaneSpeed * 0.02 * 0.75, "at its own speed, without a jump");
			Check(std::fabs(P.Roll - Was.Roll) < 0.012 && std::fabs(P.Pitch - Was.Pitch) < 0.008, "smoothly");
			if (S > 0.0 && S < F.Duration)
			{
				const Vec3 On = F.At(S);
				Check(std::hypot(P.At.X - On.X, P.At.Z - On.Z) < 1e-6, "over the area: on its line");
				Check(std::fabs(P.At.Y - On.Y) < 0.6, "and at its height");
				Check(std::fabs(P.Roll) < 0.05, "wings level");
			}
			Was = P;
		}
		double Most = 0.0;
		for (double S = -Approach; S < 0.0; S += 0.1)
		{
			Most = std::max(Most, std::fabs(F.PoseAt(S).Roll));
		}
		Check(Most > 0.3 && Most < 0.42, "banked round onto the line");
		// The bank and the turn go together: rolled right, it turns right (the rules' yaw falls).
		const PlanePose A = F.PoseAt(-14.0), B = F.PoseAt(-13.0);
		Check(Math::Wrap(B.Yaw - A.Yaw, -Math::Pi, Math::Pi) * A.Roll < 0.0, "a coordinated turn");
	}
	Near(DoorAt(-DoorLead - 1.0, 15.0), 0.0, "shut before", 1e-9);
	Near(DoorAt(0.0, 15.0), 1.0, "open over the area", 1e-9);
	Near(DoorAt(15.0, 15.0), 1.0, "to its far edge", 1e-9);
	Check(RollMetres(RollTime) > 150.0 && RollClimb(RollTime) > 5.0, "off the strip before the cut");
}

TEST(drop_hold_walk)
{
	using namespace Hold;
	const double Dt = 1.0 / 60.0;
	// Out of the hall by its door, round the commander, up the ramp, into the hold.
	State Ground;
	Ground.Ramp = RampDown;
	Ground.bApron = true;
	for (int I : {0, 3, 7, 23})
	{
		Vec3 At = Queue(I);
		Vec3 V{};
		Near(At.Y, HallFloor - Sill, "waiting on the hall's floor", 1e-9);
		double Steepest = 0.0;
		double T = 0.0;
		while (At.Z > 0.0 && T < 40.0)
		{
			const double Lane = At.Z > Chief().Z - 1.0 && At.Z < HallFront ? 1.2 : 0.3;
			const Walked W = Step(At, V, {Lane - At.X, 0.0, std::fabs(At.X) > 1.0 && At.Z > HallFront + 1.0 ? -0.2 : -1.0}, false, false, Ground, Dt);
			Steepest = std::max(Steepest, std::fabs(W.At.Y - At.Y));
			Check(std::fabs(W.At.X) <= (W.At.Z > HallFront ? HallHalf : ApronHalf), "inside the hall, and on the apron");
			Check(std::fabs(W.At.Z - HallFront) > 0.3 || std::fabs(W.At.X) < DoorHalf, "through the door, not the wall");
			Check(std::hypot(W.At.X - Chief().X, W.At.Z - Chief().Z) > ChiefRound - 1e-6, "round the commander");
			At = W.At;
			V = W.Velocity;
			T += Dt;
		}
		Check(At.Z <= 0.0 && T < 30.0, "walked aboard");
		Near(At.Y, 0.0, "on the hold's floor", 1e-9);
		Check(Steepest < 0.03, "up the slope, not a step");
	}
	// Whichever way one pushes from the hall or the apron, one stays within them.
	for (const Vec3& From : {Queue(1), Muster(4)})
	{
		for (int Way = 0; Way < 16; ++Way)
		{
			Vec3 P = From;
			Vec3 U{};
			for (int I = 0; I < 900; ++I)
			{
				const Walked W = Step(P, U, {std::cos(Way * 0.3927), 0.0, std::sin(Way * 0.3927)}, true, false, Ground, Dt);
				Check(std::fabs(W.At.Z - HallFront) > 0.29 || std::fabs(W.At.X) < DoorHalf, "no way through its front but the door");
				P = W.At;
				U = W.Velocity;
			}
			Check(std::fabs(P.X) <= ApronHalf && P.Z <= HallBack && P.Z >= Front, "within the hall, the apron and the hold");
		}
	}
	// Each has a place of his own to hear him from, before him and within the apron.
	for (int I = 0; I < 24; ++I)
	{
		const Vec3 A = Muster(I);
		Check(A.Z > Chief().Z + 2.0 && A.Z < HallFront - 1.0 && std::fabs(A.X) < ApronHalf, "before him, outside the hall");
		for (int J = 0; J < I; ++J)
		{
			Check(std::hypot(A.X - Muster(J).X, A.Z - Muster(J).Z) > 0.9, "not on one another at the talk");
			Check(std::hypot(Queue(I).X - Queue(J).X, Queue(I).Z - Queue(J).Z) > 0.9, "nor in the hall");
		}
	}
	// Not through the walls, the forward wall, nor (shut) the ramp.
	State Shut;
	for (const Vec3& Way : {Vec3{1.0, 0.0, 0.0}, Vec3{-1.0, 0.0, 0.0}, Vec3{0.0, 0.0, 1.0}, Vec3{0.0, 0.0, -1.0}})
	{
		Vec3 P{0.0, 0.0, 0.0};
		Vec3 U{};
		for (int I = 0; I < 1200; ++I)
		{
			const Walked W = Step(P, U, Way, true, false, Shut, Dt);
			P = W.At;
			U = W.Velocity;
			Check(!W.bOut, "nobody falls out of a shut plane");
		}
		Check(std::fabs(P.X) <= Half && P.Z >= Front && P.Z <= Hinge, "inside");
	}
	// Against a seat and still: sitting in it.
	Vec3 P{0.3, 0.0, -2.0};
	Vec3 U{};
	for (int I = 0; I < 120; ++I)
	{
		const Walked W = Step(P, U, {1.0, 0.0, 0.0}, false, false, Shut, Dt);
		P = W.At;
		U = W.Velocity;
	}
	Check(SeatNear(P) >= 0 && SeatNear(P) % 2 == 1, "a seat on the right");
	for (int I = 0; I < SeatCount(); ++I)
	{
		Check(SeatNear(Seat(I)) == I, "each seat is its own");
	}
	Check(SeatNear({0.0, 0.0, 0.0}) < 0, "none in the aisle");
	// Over the area: the run out, from any seat, in a few seconds; and nobody leaves before it is open.
	State Open;
	Open.Ramp = 0.0;
	Open.bOut = true;
	for (int I = 0; I < SeatCount(); ++I)
	{
		Vec3 Q = Seat(I);
		Vec3 W{};
		double Gone = 0.0;
		bool bOut = false;
		while (!bOut && Gone < 10.0)
		{
			const Walked S = Step(Q, W, {}, false, true, Open, Dt);
			Check(std::fabs(S.At.X) <= Half, "not through the wall");
			Q = S.At;
			W = S.Velocity;
			bOut = S.bOut;
			Gone += Dt;
		}
		Check(bOut && Gone < 4.2, "out in a few seconds");
		Check(std::fabs(Q.X) < 1.0, "down the middle of the ramp");
	}
	State Level;
	Level.Ramp = 0.0;
	Vec3 E{0.0, 0.0, 5.0};
	Vec3 F{};
	for (int I = 0; I < 600; ++I)
	{
		const Walked W = Step(E, F, {0.0, 0.0, 1.0}, true, false, Level, Dt);
		Check(!W.bOut, "held at the ramp until the light is green");
		E = W.At;
		F = W.Velocity;
	}
}

TEST(drop_wish_form_matches)
{
	Input In;
	In.Move = {0.6, -0.8};
	In.Yaw = 0.7;
	In.Pitch = -0.5;
	const Vec3 V{3.0, -20.0, -4.0};
	const StepResult A = Step(Phase::FreeFall, V, In, 400.0, 9.8, 0.016);
	const StepResult B = Step(Phase::FreeFall, V, Movement::WishDir(In), In.Pitch, false, 400.0, 9.8, 0.016, {}, -In.Move.Y);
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

TEST(drop_talk_in_order)
{
	// Every line once, in its order, each as long as it takes; "to the plane" the last.
	double Into = 0.0;
	Check(Talk::LineAt(0.0, Talk::GoAfter(), Into) == Talk::Nothing, "quiet till they are out");
	int Was = Talk::Nothing;
	double From = 0.0;
	for (double T = 0.0; T < Talk::GoAfter() + 6.0; T += 0.01)
	{
		const Talk::Line Now = Talk::LineAt(T, Talk::GoAfter(), Into);
		if (Now != Was)
		{
			if (Was != Talk::Nothing)
			{
				Near(T - From, Talk::Takes(static_cast<Talk::Line>(Was)), "as long as it takes", 0.03);
			}
			Check(Now == Was + 1 || (Was == Talk::Go && Now == Talk::Nothing), "in order");
			From = T;
			Was = Now;
		}
	}
	Check(Was == Talk::Nothing, "and then he is done");
	// Hurried: they are all aboard already.
	Check(Talk::LineAt(9.0, 8.5, Into) == Talk::Go && Into > 0.4 && Into < 0.6, "straight to the plane");
	Check(Talk::LineAt(12.0, 8.5, Into) == Talk::Nothing, "nothing after it");
}
