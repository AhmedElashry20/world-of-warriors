// Sets a soldier's bones by what his body does (WowBody.h): the stance's shape on the hips, back and
// legs; then the weapon where it is held; then the head, the arms and the fingers to it.
#include "WowBody.h"

#include "WowBodySums.h"
#include "WowDoor.h"

#include <algorithm>
#include <iterator>

namespace Wow::Body
{

using namespace Sums;

namespace
{
	// Where a butt sits, from the shoulder's joint: in the hollow beside it.
	const Vec3 PocketOff{-0.052, -0.005, -0.085};
	constexpr double PalmThick = 0.021, FingerThick = 0.0085, FingerEnd = 0.021;  // of a gloved hand, metres
}

// The bones where they are in the body, moved in whole branches.
struct Mover::Work
{
	const Rig& G;
	std::vector<Place>& Pose;
	std::vector<Place> In;

	Work(const Rig& InRig, std::vector<Place>& InPose) : G(InRig), Pose(InPose), In(InPose.size())
	{
		for (size_t B = 0; B < Pose.size(); ++B)
		{
			In[B] = G.Parent[B] < 0 ? Pose[B] : In[I(G.Parent[B])] * Pose[B];
		}
	}
	void Done()
	{
		for (size_t B = 0; B < Pose.size(); ++B)
		{
			Pose[B] = G.Parent[B] < 0 ? In[B] : In[I(G.Parent[B])].Inverse() * In[B];
			Pose[B].Q = Pose[B].Q.Normalized();
		}
	}
	const Vec3& P(int B) const { return In[I(B)].P; }
	const Quat& Q(int B) const { return In[I(B)].Q; }
	// How a bone is turned against the same bone standing straight.
	Quat Turned(int B) const { return In[I(B)].Q * G.RestIn[I(B)].Q.Inverse(); }
	void Put(int B, const Place& To)
	{
		const Place By = To * In[I(B)].Inverse();
		for (const int U : G.Under[I(B)])
		{
			In[I(U)] = By * In[I(U)];
		}
		In[I(B)] = To;
	}
	void Turn(int B, const Quat& By) { Put(B, {(By * Q(B)).Normalized(), P(B)}); }
	// A bone turned in its parent: its rest there, then `By` in its own axes.
	void Bend(int B, const Quat& By) { Put(B, {(Q(G.Parent[I(B)]) * G.Rest[I(B)].Q * By).Normalized(), P(B)}); }

	// Two bones and an end: the end put at `To` (as near as the limb is long), the joint between
	// them toward `Pole`. Returns how far short it came.
	double Reach(int Upper, int Lower, int End, double LongA, double LongB, const Vec3& AlongA, const Vec3& HingeA, const Vec3& AlongB, const Vec3& HingeB, const Place& To, const Vec3& Pole)
	{
		const Vec3 A = P(Upper);
		const Vec3 D = To.P - A;
		const double Far = D.Length();
		const double Reached = Math::Clamp(Far, std::fabs(LongA - LongB) + 0.02, (LongA + LongB) * 0.9985);
		const Vec3 Way = Far > 1e-6 ? D * (1.0 / Far) : Vec3{0.0, -1.0, 0.0};
		const Vec3 Out = Square(Pole, Way, Ahead);
		const double Cos = Math::Clamp((LongA * LongA + Reached * Reached - LongB * LongB) / (2.0 * LongA * Reached), -1.0, 1.0);
		const Vec3 X1 = Way * Cos + Out * std::sqrt(1.0 - Cos * Cos);
		const Vec3 Joint = A + X1 * LongA;
		const Vec3 Tip = A + Way * Reached;
		const Vec3 X2 = (Tip - Joint).Normalized();
		const Vec3 N = Quat::Cross(Out, Way).Normalized();
		Put(Upper, {Match(AlongA, HingeA, X1, N), A});
		Put(Lower, {Match(AlongB, HingeB, X2, N), Joint});
		Put(End, {To.Q, Tip});
		return Far - Reached;
	}
	double ReachArm(int S, const Place& To, const Vec3& Pole)
	{
		const double Short = Reach(G.Arm[S], G.Fore[S], G.Hand[S], G.ArmLong[S], G.ForeLong[S], G.ArmAlong[S], G.ElbowHinge[S], G.ForeAlong[S], G.ForeHinge[S], To, Pole);
		// The hand's turn about the forearm is taken up along it, none at the elbow; the upper arm's
		// about itself likewise, none at the shoulder: else the sleeve would be wrung like a cloth.
		const Quat HandRest = G.Rest[I(G.Hand[S])].Q;
		const double Wrung = (Q(G.Fore[S]).Inverse() * Q(G.Hand[S]) * HandRest.Inverse()).Normalized().TwistAbout(G.ForeAlong[S]);
		const Quat ArmRest = G.Rest[I(G.Arm[S])].Q;
		const double Rolled_ = (Q(G.Clavicle[S]).Inverse() * Q(G.Arm[S]) * ArmRest.Inverse()).Normalized().TwistAbout(ArmRest.Turn(G.ArmAlong[S]));
		constexpr double ForeShare[2] = {0.3, 0.75}, ArmShare[2] = {-0.65, -0.2};
		for (int K = 0; K < 2; ++K)
		{
			// (The second twist bone hangs on the first.)
			if (G.ForeTwist[S][K] >= 0)
			{
				const double Turn_ = Wrung * (K == 0 ? ForeShare[0] : ForeShare[1] - ForeShare[0]);
				const int B = G.ForeTwist[S][K];
				Put(B, {(Quat::About(Q(G.Fore[S]).Turn(G.ForeAlong[S]), Turn_) * Q(G.Parent[I(B)]) * G.Rest[I(B)].Q).Normalized(), P(B)});
			}
			if (G.ArmTwist[S][K] >= 0)
			{
				const double Turn_ = Rolled_ * (K == 0 ? ArmShare[0] : ArmShare[1] - ArmShare[0]);
				const int B = G.ArmTwist[S][K];
				Put(B, {(Quat::About(Q(G.Arm[S]).Turn(G.ArmAlong[S]), Turn_) * Q(G.Parent[I(B)]) * G.Rest[I(B)].Q).Normalized(), P(B)});
			}
		}
		return Short;
	}
	double ReachLeg(int S, const Place& To, const Vec3& Pole)
	{
		return Reach(G.Thigh[S], G.Calf[S], G.Foot[S], G.ThighLong[S], G.CalfLong[S], G.ThighAlong[S], G.KneeHinge[S], G.CalfAlong[S], G.CalfHinge[S], To, Pole);
	}

	// A finger closed: each joint bent this far toward the palm.
	void Curl(int S, int F, double A, double B, double C, double Spread = 0.0)
	{
		const double Angles[3] = {A, B, C};
		for (int K = 0; K < 3; ++K)
		{
			const int Bone = G.Finger[S][F][K];
			if (Bone < 0)
			{
				return;
			}
			const Quat Own = G.RestIn[I(Bone)].Q.Inverse() * G.RestIn[I(G.Hand[S])].Q;
			const Vec3 Across = Own.Turn({0.0, 0.0, 1.0});
			Quat By = Quat::About(Across, S == R ? Angles[K] : -Angles[K]);
			if (K == 0 && Spread != 0.0)
			{
				By = Quat::About(Own.Turn({1.0, 0.0, 0.0}), Spread) * By;
			}
			Bend(Bone, By);
		}
	}
	// The thumb's three bones, each along a direction given in the hand's space (X out of the palm).
	void Thumb(int S, const Vec3& A, const Vec3& B, const Vec3& C)
	{
		const Vec3 Along[3] = {A, B, C};
		for (int K = 0; K < 3; ++K)
		{
			const int Bone = G.Finger[S][0][K];
			if (Bone < 0)
			{
				return;
			}
			Bend(Bone, {});
			const Vec3 Wanted = Q(G.Hand[S]).Turn(Vec3{Along[K].X * G.HandAcross[S].X, Along[K].Y, Along[K].Z}.Normalized());
			const Vec3 Now_ = Q(Bone).Turn(Top);  // (a finger bone runs along its own Y)
			Turn(Bone, Quat::Between(Now_, Wanted));
		}
	}
	// The hand's place for its palm to close on a grip.
	Place HandOn(int S, const Place& Weapon, const Grip& On, double Size) const
	{
		const Vec3 Bar = Weapon.Q.Turn(On.Bar).Normalized();
		const Vec3 Palm = Square(Weapon.Q.Turn(On.Palm), Bar, ToRight);
		// X out of the palm; the fingers run square to the bar, but for the slant.
		const Vec3 X = Palm * G.HandAcross[S].X;
		const Vec3 Along = Quat::Cross(Bar, X);
		const Vec3 Y = Along * std::cos(On.Slant) + Bar * std::sin(On.Slant);
		const Quat Turn_ = Quat::Of(X, Y, Quat::Cross(X, Y));
		const Vec3 InHand{(On.Thick * Size + PalmThick) * G.HandAcross[S].X, On.Along, 0.004};
		return {Turn_, Weapon.At(On.At * Size) - Turn_.Turn(InHand)};
	}
};

// ---- The fingers round what he holds ---------------------------------------------------------
// Each joint is closed until its bone touches the grip, from the knuckle out, as a hand does.
void Mover::Fit(const Rig& G)
{
	const Gun& Of = GunOf(Now.Kind, Now.Key);
	Fitted = &Of;
	std::vector<Place> Rest = G.Rest;
	const Work W(G, Rest);
	for (int S = 0; S < 2; ++S)
	{
		const Grip& On = S == L ? Of.Left : Of.Right;
		const Place Hand = W.HandOn(S, {}, On, Of.Size);
		const Vec3 Bar = On.Bar.Normalized(), Palm = Square(On.Palm, Bar, ToRight), Over = Quat::Cross(Bar, Palm);
		// How far a point is from the grip's skin: a bar with rounded edges.
		const auto Off = [&](const Vec3& P)
		{
			constexpr double Round = 0.010;
			const Vec3 D = P - On.At * Of.Size;
			const double X = std::fabs(D.Dot(Palm)) - On.Thick * Of.Size + Round, Y = std::fabs(D.Dot(Over)) - On.Wide * Of.Size + Round;
			return std::hypot(std::max(X, 0.0), std::max(Y, 0.0)) + std::min(std::max(X, Y), 0.0) - Round;
		};
		const auto Joint = [&](const Place& In, int F, int K, double Bent, double Aside)
		{
			const int Bone = G.Finger[S][F][K];
			const Quat Own = G.RestIn[I(Bone)].Q.Inverse() * G.RestIn[I(G.Hand[S])].Q;
			Quat By = Quat::About(Own.Turn({0.0, 0.0, 1.0}), S == R ? Bent : -Bent);
			if (Aside != 0.0)
			{
				By = Quat::About(Own.Turn({1.0, 0.0, 0.0}), Aside) * By;
			}
			return In * Place{(G.Rest[I(Bone)].Q * By).Normalized(), G.Rest[I(Bone)].P};
		};
		for (int F = 1; F < 5; ++F)
		{
			constexpr double Most[3] = {86.0 * Deg, 104.0 * Deg, 62.0 * Deg};
			Place In = Hand;
			for (int K = 0; K < 3; ++K)
			{
				if (G.Finger[S][F][K] < 0)
				{
					return;
				}
				const double Long = K < 2 ? G.Rest[I(G.Finger[S][F][K + 1])].P.Length() : FingerEnd;
				double Bent = 4.0 * Deg;
				for (; Bent < Most[K]; Bent += 1.5 * Deg)
				{
					const Place B = Joint(In, F, K, Bent, 0.0);
					if (std::min(Off(B.At({0.0, Long * 0.55, 0.0})), Off(B.At({0.0, Long, 0.0}))) < FingerThick)
					{
						break;
					}
				}
				Fingers[S][F][K] = Bent;
				In = Joint(In, F, K, Bent, 0.0);
			}
		}
		if (S == L)
		{
			continue;
		}
		// The first finger: its end laid along the guard, and on the trigger.
		const Vec3 Ends[2] = {Of.Trigger * Of.Size + Vec3{0.019, 0.020, -0.028}, Of.Trigger * Of.Size + Vec3{0.006, 0.0, -0.007}};
		for (int T = 0; T < 2; ++T)
		{
			double Best = 1e9;
			for (double Aside = -16.0; Aside <= 16.0; Aside += 4.0)
			{
				for (double A = 0.0; A <= 70.0; A += 3.0)
				{
					for (double B = T == 0 ? 6.0 : 14.0; B <= 80.0; B += 4.0)
					{
						const double C = B * 0.6;
						const Place End = Joint(Joint(Joint(Hand, 1, 0, A * Deg, Aside * Deg), 1, 1, B * Deg, 0.0), 1, 2, C * Deg, 0.0);
						const double Miss = (End.At({0.0, FingerEnd * 0.7, 0.0}) - Ends[T]).Length() + 0.00004 * (std::fabs(Aside) + B);
						if (Miss < Best)
						{
							Best = Miss;
							Trigger[T][0] = A * Deg;
							Trigger[T][1] = B * Deg;
							Trigger[T][2] = C * Deg;
							Trigger[T][3] = Aside * Deg;
						}
					}
				}
			}
		}
	}
}

// ---- The stances there is no clip of ---------------------------------------------------------

Shape Mover::Kneel(const Rig& G) const
{
	// On the right knee, sat back on that heel, the left foot flat ahead, the back leant to the weapon.
	Shape K;
	const double Breath = std::sin(Clock * 1.5) * 0.004;
	K.Hip = {Yawed(-26 * Deg) * Pitched(-12 * Deg), {0.015, 0.425 + Breath, 0.06}};
	K.Chest = Yawed(-14 * Deg) * Pitched(-31 * Deg);
	K.Foot[L] = {Yawed(6 * Deg), {-0.13, G.AnkleHigh, -0.40}};
	K.Foot[R] = {Yawed(-22 * Deg) * Pitched(-62 * Deg), {0.19, 0.175, 0.27}};
	K.Knee[L] = Vec3{-0.30, 0.6, -0.8}.Normalized();
	K.Knee[R] = Vec3{0.35, -0.9, -0.5}.Normalized();
	K.Toe[L] = G.ToeRest[L];
	K.Toe[R] = G.ToeRest[R] * Quat::About(ToRight, -58 * Deg);
	return K;
}

Shape Mover::CrouchGo(const Shape& Walk) const
{
	// The walk's own steps, the hips let down and the back bent over them.
	Shape C = Walk;
	C.Hip.P.Y = Walk.Hip.P.Y * 0.62 + 0.06;
	C.Hip.P.Z += 0.10;
	C.Hip.Q = Pitched(-14 * Deg) * Walk.Hip.Q;
	C.Chest = Pitched(-24 * Deg) * Walk.Chest;
	for (int S = 0; S < 2; ++S)
	{
		C.Knee[S] = (Walk.Knee[S] + Vec3{S == L ? -0.25 : 0.25, 0.15, 0.0}).Normalized();
	}
	return C;
}

Shape Mover::AllFours(const Rig& G) const
{
	// Between standing and lying: on both knees and a hand, the weapon in the other.
	Shape A;
	A.Hip = {Pitched(-62 * Deg), {0.02, 0.44, 0.22}};
	A.Chest = Yawed(6 * Deg) * Pitched(-58 * Deg);
	for (int S = 0; S < 2; ++S)
	{
		const double Out = S == L ? -1.0 : 1.0;
		A.Foot[S] = {Yawed(-12 * Deg * Out) * Pitched(-68 * Deg), {0.15 * Out, 0.17, S == L ? 0.70 : 0.60}};
		A.Knee[S] = Vec3{0.2 * Out, -0.9, -0.45}.Normalized();
		A.Toe[S] = G.ToeRest[S] * Quat::About(ToRight, -52 * Deg);
	}
	return A;
}

Shape Mover::Lie(const Rig& G) const
{
	// Flat behind the weapon, on the elbows, the legs apart and the feet turned out, heels down.
	Shape F;
	const double Breath = std::sin(Clock * 1.4) * 0.004;
	F.Hip = {Yawed(-5 * Deg) * Pitched(-86 * Deg), {-0.05, 0.125 + Breath * 0.5, 0.05}};
	F.Chest = Yawed(-3 * Deg) * Pitched((-74.0 + PitchNow / Deg * 0.25) * Deg);
	for (int S = 0; S < 2; ++S)
	{
		const double Out = S == L ? -1.0 : 1.0;
		F.Foot[S] = {Quat::Look({0.80 * Out, -0.10, 0.60}, {0.15 * Out, 0.10, -1.0}), {-0.05 + 0.27 * Out, 0.075, S == L ? 0.825 : 0.785}};
		F.Knee[S] = Vec3{0.75 * Out, -0.55, -0.15}.Normalized();
		F.Toe[S] = G.ToeRest[S];
	}
	if (Hurts > 0.0)
	{
		// Sunk down on his left side off the wound, breathing hard, a knee drawn up.
		const double H = Smooth(Hurts), Pant = std::sin(Clock * 2.7);
		Shape P = F;
		P.Hip = {Yawed(-9 * Deg) * Rolled(-20 * Deg) * Pitched(-87 * Deg), {-0.05, 0.135 + 0.004 * Pant, 0.06}};
		P.Chest = Yawed(-6 * Deg) * Rolled(-17 * Deg) * Pitched((-79.0 + 1.1 * Pant) * Deg);
		P.Foot[R] = {Quat::Look({0.75, -0.15, 0.65}, {0.30, 0.0, -1.0}), {0.30, 0.095, 0.60}};
		P.Knee[R] = Vec3{0.95, -0.25, -0.35}.Normalized();
		F = F.Toward(P, H);
	}
	return F;
}

Shape Mover::Crawl(const Rig& G) const
{
	// Low on the elbows and the inner sides of the knees: a knee drawn up beside the hip as the other
	// side's elbow goes ahead, then pushed back; the hips and shoulders swing with them.
	Shape C;
	const double A = Strides * 2.0 * Pi;
	const double Sway = std::sin(A);
	C.Hip = {Yawed(10 * Deg * Sway) * Rolled(7 * Deg * Sway) * Pitched(-80 * Deg), {0.035 * Sway, 0.205 + 0.018 * std::cos(2.0 * A), 0.10}};
	C.Chest = Yawed(-9 * Deg * Sway) * Rolled(-6 * Deg * Sway) * Pitched(-71 * Deg);
	for (int S = 0; S < 2; ++S)
	{
		const double Out = S == L ? -1.0 : 1.0;
		// A leg pushes for the longer half of its stroke at the ground's own speed, then is drawn up.
		const double T = Math::Wrap(Strides + (S == L ? 0.0 : 0.5), 0.0, 1.0);
		constexpr double Pushes = 0.55;
		const double Far = 0.22 * 2.0;
		double Z, Lift = 0.0;
		if (T < Pushes)
		{
			Z = Far * (T / Pushes - 0.5);
		}
		else
		{
			const double U = (T - Pushes) / (1.0 - Pushes);
			Z = Far * (0.5 - Smooth(U));
			Lift = 0.035 * std::sin(U * Pi);
		}
		const double Drawn = 0.5 - Z / Far;  // 0: out behind, 1: drawn up
		C.Foot[S] = {Quat::Look({0.55 * Out, -0.25, 0.80}, {0.35 * Out, -0.35, -0.85}), {(0.20 + 0.10 * Drawn) * Out, 0.085 + Lift, 0.665 + Z}};
		C.Knee[S] = Vec3{(0.7 + 0.5 * Drawn) * Out, -0.50 + 0.1 * Drawn, -0.3}.Normalized();
		C.Toe[S] = G.ToeRest[S] * Quat::About(ToRight, -14 * Deg);
	}
	if (Hurts > 0.0)
	{
		// One leg pushes and the other trails; he goes on his left side.
		const double H = Smooth(Hurts);
		const Shape Resting = Lie(G);
		C.Hip.Q = Rolled(-15 * Deg * H) * C.Hip.Q;
		C.Chest = Rolled(-13 * Deg * H) * C.Chest;
		C.Foot[R] = C.Foot[R].Toward({Quat::Look({0.80, -0.10, 0.60}, {0.15, 0.10, -1.0}), {0.20, 0.080, 0.80 + 0.02 * std::sin(A)}}, H);
		C.Knee[R] = C.Knee[R].Lerp(Vec3{0.75, -0.55, -0.15}, H).Normalized();
		C.Toe[R] = Resting.Toe[R];
	}
	return C;
}

Shape Mover::SlideDown(const Rig& G) const
{
	// Down on the right hip and thigh, that leg folded under, the left one out ahead.
	Shape S;
	S.Hip = {Yawed(-30 * Deg) * Pitched(34 * Deg), {0.02, 0.23, 0.10}};
	S.Chest = Yawed(-8 * Deg) * Pitched(26 * Deg);
	S.Foot[L] = {Yawed(8 * Deg) * Pitched(38 * Deg), {-0.10, 0.13, -0.66}};
	S.Foot[R] = {Yawed(70 * Deg) * Pitched(-30 * Deg), {0.02, 0.10, -0.12}};
	S.Knee[L] = Vec3{-0.1, 1.0, -0.2}.Normalized();
	S.Knee[R] = Vec3{0.9, 0.35, -0.5}.Normalized();
	S.Toe[L] = G.ToeRest[L];
	S.Toe[R] = G.ToeRest[R];
	return S;
}

Shape Mover::GoOver(const Rig& G) const
{
	// A hand on it and the weapon in the other, the legs drawn up and brought through.
	const double T = Math::Clamp(OverAt, 0.0, 1.0), Up_ = std::sin(T * Pi);
	Shape S;
	S.Toe[L] = G.ToeRest[L];
	S.Toe[R] = G.ToeRest[R];
	if (OverKind == 4)
	{
		// Through a window level, head first, then drawn together to land.
		const double In = Smooth(T / 0.25) * (1.0 - Smooth((T - 0.62) / 0.38));
		S.Hip = {Pitched(Math::Lerp(-24.0, -80.0, In) * Deg), {0.0, Math::Lerp(0.62, 0.42, In), 0.12}};
		S.Chest = Pitched(Math::Lerp(-38.0, -78.0, In) * Deg);
		for (int K = 0; K < 2; ++K)
		{
			const double Out = K == L ? -1.0 : 1.0;
			S.Foot[K] = {Pitched(Math::Lerp(0.0, -80.0, In) * Deg), {0.13 * Out, Math::Lerp(G.AnkleHigh, 0.44 + 0.05 * Out, In), Math::Lerp(-0.05 + 0.12 * Out, 0.86, In)}};
			S.Knee[K] = Vec3{0.25 * Out, -0.55 * In + 0.1, -1.0}.Normalized();
		}
		return S;
	}
	if (OverKind == 2)
	{
		// Up onto a ledge: pulled up along it, one knee brought over the edge, then stood on.
		S.Hip = {Pitched(-26 * Deg * Up_), {0.0, 0.92 - 0.24 * Up_, 0.10 * Up_}};
		S.Chest = Pitched(-40 * Deg * Up_);
		S.Foot[L] = {Pitched(-35 * Deg * Up_), {-0.11, G.AnkleHigh + 0.02 * Up_, 0.10 + 0.22 * Up_}};
		S.Foot[R] = {Pitched(10 * Deg * Up_), {0.15, G.AnkleHigh + 0.42 * Up_, -0.05 - 0.20 * Up_}};
		S.Knee[L] = Vec3{-0.2, 0.0, -1.0}.Normalized();
		S.Knee[R] = Vec3{0.5, 0.5, -1.0}.Normalized();
		return S;
	}
	// Over a low wall: the hips swung over the hand, both legs past on the right.
	S.Hip = {Yawed(16 * Deg * Up_) * Rolled(-16 * Deg * Up_) * Pitched(-22 * Deg * Up_), {0.06 * Up_, 0.92 - 0.16 * Up_, 0.04}};
	S.Chest = Rolled(-10 * Deg * Up_) * Pitched(-38 * Deg * Up_);
	S.Foot[L] = {Pitched(-18 * Deg * Up_), {-0.11 + 0.16 * Up_, G.AnkleHigh + 0.36 * Up_, Math::Lerp(0.18, -0.30, Smooth(T))}};
	S.Foot[R] = {Pitched(-30 * Deg * Up_), {0.13 + 0.16 * Up_, G.AnkleHigh + 0.30 * Up_, Math::Lerp(0.32, -0.08, Smooth(T))}};
	S.Knee[L] = Vec3{0.1, 0.5, -1.0}.Normalized();
	S.Knee[R] = Vec3{0.6, 0.4, -1.0}.Normalized();
	return S;
}

Shape Mover::Swim() const
{
	// Going, he lies in the water with his legs kicking out behind; staying, he hangs in it and treads.
	const double Go = Smooth(Moving), A = Stroke * 2.0 * Pi;
	Shape S;
	const double Bob = 0.025 * std::sin(A);
	S.Hip = {Pitched(Math::Lerp(-10.0, -62.0, Go) * Deg), {0.0, Math::Lerp(0.80, 0.98, Go) + Bob, Math::Lerp(0.0, 0.18, Go)}};
	S.Chest = Pitched(Math::Lerp(-14.0, -54.0, Go) * Deg);
	for (int K = 0; K < 2; ++K)
	{
		const double Out = K == L ? -1.0 : 1.0;
		const double Kicks = std::sin(3.0 * A + (K == L ? 0.0 : Pi)), Treads = A * 2.0 + (K == L ? 0.0 : Pi);
		const Place Behind{Pitched((-104.0 + 16.0 * Kicks) * Deg), S.Hip.P + Vec3{0.10 * Out, -0.36 + 0.11 * Kicks, 0.66}};
		const Place Below{Yawed(-0.25 * Out) * Pitched((-34.0 + 14.0 * std::sin(Treads)) * Deg), S.Hip.P + Vec3{(0.17 + 0.05 * std::cos(Treads)) * Out, -0.66 + 0.09 * std::sin(Treads), -0.02 + 0.14 * std::cos(Treads)}};
		S.Foot[K] = Below.Toward(Behind, Go);
		S.Knee[K] = Vec3{0.35 * Out * (1.0 - Go) + 0.12 * Out, -0.55 * Go + 0.1, -1.0}.Normalized();
		S.Toe[K] = Quat{};
	}
	return S;
}

// ---- What a hand does off the weapon ---------------------------------------------------------

double Mover::Doing(const Rig& G, int S, const Vec3& By, Place& At, double& Shut) const
{
	const double Out = S == L ? -1.0 : 1.0;
	// A hand by the way its palm faces and its fingers point, at a place off the shoulders' middle.
	const auto Laid = [&](const Vec3& Palm, const Vec3& Points, const Vec3& P)
	{
		const Vec3 X = Palm.Normalized() * G.HandAcross[S].X, Y = Square(Points, X, Ahead);
		return Place{Quat::Of(X, Y, Quat::Cross(X, Y)), {By.X + P.X, std::max(By.Y + P.Y, 0.05), By.Z + P.Z}};
	};
	double Is = 0.0;
	if (S == R && (Cocked > 0.0 || ThrowFor >= 0.0))
	{
		// Drawn back beside the head, whipped over the shoulder, and through across the body.
		const Place Back = Laid({0.15, 0.30, -1.0}, {0.25, 1.0, 0.35}, {0.40, 0.17, 0.20});
		const Place Over = Laid({-0.20, 0.25, -1.0}, {-0.05, 1.0, -0.10}, {0.27, 0.42, -0.06});
		const Place Away = Laid({-0.10, -0.75, -0.70}, {-0.10, 0.45, -1.0}, {0.12, 0.27, -0.52});
		const Place Through = Laid({-0.35, -0.70, 0.65}, {-0.45, -0.75, -0.65}, {-0.10, -0.24, -0.42});
		At = Back;
		Shut = 0.62;
		Is = Smooth(Cocked);
		if (ThrowFor >= 0.0)
		{
			const double T = ThrowFor;
			At = T < 0.07 ? Back.Toward(Over, T / 0.07) : T < 0.14 ? Over.Toward(Away, (T - 0.07) / 0.07) : Away.Toward(Through, Smooth((T - 0.14) / 0.20));
			Shut = Math::Lerp(0.62, 0.12, Smooth((T - 0.09) / 0.05));
			Is = std::max(Is * (1.0 - Smooth((T - 0.42) / 0.36)), 1.0 - Smooth((T - 0.42) / 0.36));
		}
	}
	if (S == StrikeSide && StrikeFor >= 0.0)
	{
		const double T = StrikeFor, Goes = Smooth(T / 0.12) * (1.0 - Smooth((T - 0.17) / 0.18));
		const double Part = Smooth(T / 0.07) * (1.0 - Smooth((T - 0.28) / 0.16));
		if (Part > Is)
		{
			At = Laid({-0.65 * Out * (1.0 - Goes), -1.0, 0.0}, {-0.10 * Out, 0.10, -1.0}, Vec3{0.15 * Out, -0.10, -0.30}.Lerp({0.02 * Out, 0.03, -0.66}, Goes));
			Shut = 1.0;
			Is = Part;
		}
	}
	if (S == L && PushFor >= 0.0 && Door::Pushed(PushFor) > Is)
	{
		// Flat out to the door from the left shoulder, no further than an arm goes, the fingers up.
		const Vec3 Shoulder{-0.19, -0.02, 0.0};
		Vec3 To = Math::RotateYaw(Now.PushAt - Now.Feet, -Now.Yaw) - By - Shoulder;
		To.Z = std::min(To.Z, -0.12);
		const double Long = To.Length();
		At = Laid({0.0, 0.0, -1.0}, {0.10, 1.0, -0.15}, Shoulder + To * (std::min(Long, Door::Arm) / std::max(Long, 0.01)));
		Shut = 0.12;
		Is = Door::Pushed(PushFor);
	}
	if (Treats > 0.0 && Smooth(Treats) > Is)
	{
		// The left forearm held out before him, the right hand winding round it.
		const double A = Clock * 2.0 * Pi * 0.9;
		At = S == L ? Laid({0.15, 0.80, 0.60}, {0.90, 0.10, -0.55}, {0.00, -0.33 + 0.008 * std::sin(A), -0.37})
			: Laid({-0.35, -0.75 * std::cos(A) - 0.3, 0.65 * std::sin(A) + 0.2}, {-1.0, 0.05, -0.15}, {-0.02 + 0.02 * std::sin(A * 0.5), -0.30 + 0.055 * std::cos(A), -0.34 + 0.055 * std::sin(A)});
		Shut = S == L ? 0.45 : 0.40;
		Is = Smooth(Treats);
	}
	return Is;
}

// ---- The whole body --------------------------------------------------------------------------

void Mover::Solve(const Rig& G, std::vector<Place>& Pose)
{
	Work W(G, Pose);
	Shape Clip;
	Clip.Hip = {W.Turned(G.Hip), W.P(G.Hip)};
	Clip.Chest = W.Turned(G.Spine[2]);
	for (int S = 0; S < 2; ++S)
	{
		const Vec3 A = W.P(G.Thigh[S]), K = W.P(G.Calf[S]), F = W.P(G.Foot[S]);
		Clip.Foot[S] = {W.Q(G.Foot[S]) * G.FootFlat[S].Inverse(), F};
		// (A nearly straight leg says little of its knee: the foot's own way then.)
		const Vec3 Way = (F - A).Normalized();
		const Vec3 Out = (K - A) - Way * (K - A).Dot(Way);
		Clip.Knee[S] = (Out * 12.0 + Square(Clip.Foot[S].Q.Turn(Ahead), Way, Ahead) * 0.4).Normalized();
		Clip.Toe[S] = Pose[I(G.Toe[S])].Q;
	}
	if (StrideSize < 0.999 && Moving > 0.0)
	{
		// Shorter steps than the clip's: the feet nearer under the hips along the way he goes, and
		// the hips higher over them.
		const Vec3 Way = Vec3{Going.X, 0.0, Going.Z}.Normalized();
		const double Less = (1.0 - StrideSize) * Smooth(Moving) * (1.0 - Air);
		for (int S = 0; S < 2; ++S)
		{
			const double Along = (Clip.Foot[S].P - Clip.Hip.P).Dot(Way);
			Clip.Foot[S].P += Way * (-Along * Less);
			Clip.Foot[S].P.Y = Math::Lerp(Clip.Foot[S].P.Y, std::min(Clip.Foot[S].P.Y, G.AnkleHigh + 0.02), 0.55 * Less);
			Clip.Foot[S].Q = Clip.Foot[S].Q.Toward(Yawed(std::atan2(-Clip.Foot[S].Q.Turn(Ahead).X, -Clip.Foot[S].Q.Turn(Ahead).Z)), 0.6 * Less);
		}
		Clip.Hip.P.Y += (1.0 - Low) * Less * 0.10;
	}
	if (Air > 0.0)
	{
		// The clip leaps over something, its knees at the belt. A hop pushes off with the legs near
		// straight and the toes last, draws them up at the top with one knee ahead, and reaches down
		// for the ground with the soles level.
		const double Rise = Math::Clamp(Now.Velocity.Y / 3.0, 0.0, 1.0), Fall = Math::Clamp(-Now.Velocity.Y / 3.0, 0.0, 1.0);
		const double Top_ = 1.0 - std::max(Rise, Fall), Run = Smooth(std::hypot(Going.X, Going.Z) / 3.5);
		const Vec3 Way = Run > 0.0 ? Vec3{Going.X, 0.0, Going.Z}.Normalized() : Ahead;
		for (int S = 0; S < 2; ++S)
		{
			const double Out = S == L ? -1.0 : 1.0, Led = S == L ? 1.0 : 0.0;
			const double Along = Math::Lerp(-0.13 - 0.10 * Top_, 0.05 + 0.14 * Top_ * Run, Led) + Run * (0.24 * Led - 0.12);
			const double Up_ = 0.03 + (0.12 + 0.07 * Led) * Top_ + 0.05 * Fall * (1.0 - Led);
			const double Toes = -(30.0 * Rise + (30.0 - 16.0 * Led) * Top_ + 5.0 * Fall) - 16.0 * (1.0 - Led) * Top_ * Run;
			const Place Hangs{Yawed(-0.12 * Out) * Pitched(Toes * Deg), Clip.Hip.P + Way * Along + Vec3{0.115 * Out, -0.80 + Up_, 0.02}};
			Clip.Foot[S] = Clip.Foot[S].Toward(Hangs, 0.9 * Air);
			Clip.Knee[S] = Clip.Knee[S].Lerp(Vec3{0.22 * Out, 0.15, -1.0}.Normalized(), 0.9 * Air).Normalized();
		}
		Clip.Hip.Q = Pitched(-7 * Deg * Air) * Clip.Hip.Q;
		Clip.Chest = Pitched(-6 * Deg * Air * (Top_ + Fall)) * Clip.Chest;
	}
	Shape Now_ = Clip;

	// ---- The stance
	const double Go = Smooth(Moving);
	if (Low > 0.0)
	{
		const Shape Down = Kneel(G).Toward(CrouchGo(Clip), Go);
		Now_ = Now_.Toward(Down, Smooth(Low));
		// (A knee does not go down through the other: the hips dip first.)
	}
	if (Sliding > 0.0)
	{
		Now_ = Now_.Toward(SlideDown(G), Smooth(Sliding));
	}
	double HandDown = 0.0;
	if (Flat > 0.0)
	{
		const Shape Down = Lie(G).Toward(Crawl(G), Go);
		constexpr double Knees = 0.45;
		if (Flat < Knees)
		{
			Now_ = Now_.Toward(AllFours(G), Smooth(Flat / Knees));
			HandDown = Smooth(Flat / Knees);
		}
		else
		{
			const double T = Smooth((Flat - Knees) / (1.0 - Knees));
			Now_ = AllFours(G).Toward(Down, T);
			HandDown = 1.0 - T;
		}
	}
	if (OverNow > 0.0)
	{
		Now_ = Now_.Toward(GoOver(G), Smooth(OverNow));
		HandDown = std::max(HandDown, Smooth(OverNow) * std::min(1.0, std::sin(Math::Clamp(OverAt, 0.0, 1.0) * Pi) * 1.6));
	}
	if (Swims > 0.0)
	{
		Shape In = Swim();
		In.Toe[L] = G.ToeRest[L];
		In.Toe[R] = G.ToeRest[R];
		Now_ = Now_.Toward(In, Smooth(Swims));
	}
	if (Landing > 0.0)
	{
		const double Dip = Landing * Smooth(std::min(1.0, (1.0 - Landing) * 5.0 + 0.35));
		Now_.Hip.P.Y -= 0.22 * Dip * (1.0 - Low);
		Now_.Chest = Pitched(-16 * Deg * Dip) * Now_.Chest;
	}

	// ---- Where he stands: the feet held to the ground they were put on, the hips turned by them
	for (int S = 0; S < 2; ++S)
	{
		Ideal[S] = Now_.Foot[S].P;
		const Vec3 Toes = Now_.Foot[S].Q.Turn(Ahead);
		IdealYaw[S] = std::hypot(Toes.X, Toes.Z) > 0.2 ? std::atan2(-Toes.X, -Toes.Z) : 0.0;
	}
	double Want = 0.0;
	if (Held > 0.0)
	{
		for (int S = 0; S < 2; ++S)
		{
			const Vec3 B = Math::RotateYaw(Stands[S].At - Now.Feet, -Now.Yaw);
			const double Lift = Stands[S].Stepping >= 0.0 ? std::sin(Math::Clamp(Stands[S].Stepping / Stands[S].For, 0.0, 1.0) * Pi) * 0.06 : 0.0;
			const double Off = Math::Wrap(Stands[S].Yaw - Now.Yaw - IdealYaw[S], -Pi, Pi);
			Want += 0.5 * Off;
			Place F = Now_.Foot[S];
			F.P = {B.X, Now_.Foot[S].P.Y + Lift, B.Z};
			F.Q = Yawed(Off) * Pitched(-Lift * 2.0) * F.Q;
			Now_.Foot[S] = Now_.Foot[S].Toward(F, Held);
			Now_.Knee[S] = Yawed(Off * 0.8 * Held).Turn(Now_.Knee[S]);
		}
		Want *= 0.75 * Held;
	}
	Twist = bFirst ? Want : Want + (Twist - Want) * std::exp(-16.0 * Dt_);
	Now_.Hip.Q = Yawed(Math::Clamp(Twist, -1.0, 1.0)) * Now_.Hip.Q;
	const Vec3 Middle = (Now_.Foot[L].P + Now_.Foot[R].P - Ideal[L] - Ideal[R]) * (0.5 * Held);
	Now_.Hip.P += Vec3{Middle.X, 0.0, Middle.Z};

	// ---- What bends him: his own start and stop, the look up and down, a lean, a hit
	const double Stood = 1.0 - Smooth(Flat);
	const Vec3 Into = Pull * (0.016 * Stood * (1.0 - Air));
	const Quat Leant = Quat::About(ToRight, Into.Z) * Quat::About({0.0, 0.0, 1.0}, -Into.X);
	Now_.Chest = Leant * Now_.Chest;
	Now_.Hip.Q = Leant.Part(0.4) * Now_.Hip.Q;
	const double Tip = PitchNow * (PitchNow > 0.0 ? 0.40 : 0.48) * Stood;
	Now_.Chest = Pitched(Tip) * Now_.Chest;
	Now_.Hip.P.Z -= std::sin(PitchNow) * 0.05 * Stood;
	const double Leans = LeanNow * Stood;
	Now_.Hip.P += Vec3{0.115 * Leans, -0.015 * std::fabs(Leans), 0.0};
	Now_.Hip.Q = Rolled(7 * Deg * Leans) * Now_.Hip.Q;
	Now_.Chest = Rolled(21 * Deg * Leans) * Now_.Chest;
	if (Cocked > 0.0 || ThrowFor >= 0.0)
	{
		// The shoulders are wound up for a throw and turned through with it.
		const double Goes = ThrowFor < 0.0 ? 0.0 : Smooth(ThrowFor / 0.20), Over = ThrowFor < 0.0 ? 0.0 : Smooth((ThrowFor - 0.36) / 0.40);
		const double Wound = std::max(Smooth(Cocked), ThrowFor < 0.0 ? 0.0 : 1.0) * (1.0 - Over);
		Now_.Chest = Yawed(Math::Lerp(-27.0, 24.0, Goes) * Deg * Wound) * Pitched(Math::Lerp(7.0, -15.0, Goes) * Deg * Wound * Stood) * Now_.Chest;
		Now_.Hip.Q = Yawed(Math::Lerp(-9.0, 9.0, Goes) * Deg * Wound * Stood) * Now_.Hip.Q;
		Now_.Hip.P.Z += Math::Lerp(0.04, -0.07, Goes) * Wound * Stood;
	}
	if (StrikeFor >= 0.0)
	{
		const double Goes = Smooth(StrikeFor / 0.12) * (1.0 - Smooth((StrikeFor - 0.17) / 0.25)) * (StrikeSide == R ? 1.0 : -1.0);
		Now_.Chest = Yawed(26 * Deg * Goes) * Pitched(-7 * Deg * std::fabs(Goes)) * Now_.Chest;
		Now_.Hip.P.Z -= 0.06 * std::fabs(Goes) * Stood;
	}
	Now_.Chest = Pitched(-9 * Deg * Smooth(Treats) * Stood) * Now_.Chest;
	if (Bends > 0.0)
	{
		// From the hips as much as from the back, a little to and fro with the work.
		const double Over = Smooth(Bends) * Stood * (1.0 + 0.05 * std::sin(Clock * 3.1));
		Now_.Hip.Q = Pitched(-16 * Deg * Over) * Now_.Hip.Q;
		Now_.Hip.P += Vec3{0.0, -0.03, -0.07} * Over;
		Now_.Chest = Pitched(-46 * Deg * Over) * Now_.Chest;
	}
	const double Breath = std::sin(Clock * 1.55);
	Now_.Chest = Pitched(0.007 * Breath * (1.0 - Go * 0.5)) * Now_.Chest;
	Now_.Chest = Vector(Jolt.At) * Now_.Chest;
	Now_.Hip.Q = Vector(Jolt.At * 0.35) * Now_.Hip.Q;
	Now_.Hip.P += Shove.At;
	Now_.Hip.P.Y += HipDrop;

	// ---- The hips and the back
	for (int S = 0; S < 2; ++S)
	{
		Place& F = Now_.Foot[S];
		F.P.Y += Drop[S] * Stood + HipDrop * (1.0 - Stood);
		F.Q = Quat::Between(Top, FloorNow[S]).Part(Stood) * F.Q;
		// The leg is only so long: the hips come down to a foot that is far.
		const Vec3 Joint = Now_.Hip.P + Now_.Hip.Q.Turn(G.RestIn[I(G.Thigh[S])].P - G.RestIn[I(G.Hip)].P);
		const double Long = (G.ThighLong[S] + G.CalfLong[S]) * 0.997;
		const Vec3 D = F.P - Joint;
		const double Flat_ = std::hypot(D.X, D.Z);
		if (Air < 0.5 && D.Length() > Long && Flat_ < Long)
		{
			Now_.Hip.P.Y -= std::min(0.3, -D.Y - std::sqrt(Long * Long - Flat_ * Flat_));
		}
	}
	W.Put(G.Hip, {(Now_.Hip.Q * G.RestIn[I(G.Hip)].Q).Normalized(), Now_.Hip.P});
	for (int K = 0; K < 3; ++K)
	{
		const Quat Left = (Now_.Chest * G.RestIn[I(G.Spine[2])].Q) * W.Q(G.Spine[2]).Inverse();
		W.Turn(G.Spine[K], Left.Normalized().Part(1.0 / (3 - K)));
	}
	for (int S = 0; S < 2; ++S)
	{
		W.ReachLeg(S, {(Now_.Foot[S].Q * G.FootFlat[S]).Normalized(), Now_.Foot[S].P}, Now_.Knee[S]);
		W.Put(G.Toe[S], {(W.Q(G.Foot[S]) * Now_.Toe[S]).Normalized(), W.P(G.Toe[S])});
		Been[S] = Now.Feet + Math::RotateYaw(Now_.Foot[S].P, Now.Yaw);
		const Vec3 Toes = Now_.Foot[S].Q.Turn(Ahead);
		BeenYaw[S] = Now.Yaw + (std::hypot(Toes.X, Toes.Z) > 0.2 ? std::atan2(-Toes.X, -Toes.Z) : 0.0);
		FootAt[S] = Been[S];
	}
	bPosed = true;
	Arms(W, HandDown);
	W.Done();
}

void Mover::Arms(Work& W, double HandDown)
{
	const Rig& G = W.G;
	const bool bBare = Now.bHandsFree || Now.Kind == Hold::Bare;
	const Gun& Held_ = bBare ? GunOf(Hold::Rifle) : GunOf(Now.Kind, Now.Key);
	const double Size = Held_.Size;
	const double Lying = Smooth((Flat - 0.45) / 0.55), Stood = 1.0 - Smooth(Flat);
	const double Go = Smooth(Moving);
	if (Held_.bShouldered && !bBare)
	{
		// A weapon held far out: he turns his left shoulder to it, as far as that arm needs.
		const double Reaches = std::max(Smooth(Up), Smooth(Aimed)) * (1.0 - Port) * (1.0 - Go * Lying);
		const Quat To = Pitched(PitchNow);
		const double Long = (G.ArmLong[L] + G.ForeLong[L]) * 0.965;
		for (int Try = 0; Try < 4 && Reaches > 0.0; ++Try)
		{
			const Place At{To, W.P(G.Arm[R]) + W.Turned(G.Spine[2]).Turn(PocketOff) - To.Turn(Held_.Butt * Size)};
			const double Short = (W.HandOn(L, At, Held_.Left, Size).P - W.P(G.Arm[L])).Length() - Long;
			if (Short < 0.003)
			{
				break;
			}
			const Quat By = Yawed(-std::min(Short * 3.2, 0.2) * Reaches);
			for (int K = 0; K < 3; ++K)
			{
				W.Turn(G.Spine[K], By.Part(1.0 / 3.0));
			}
		}
	}
	const Quat Chest = W.Turned(G.Spine[2]);
	const Vec3 Shoulders = (W.P(G.Arm[L]) + W.P(G.Arm[R])) * 0.5;
	const auto OnChest = [&](const Vec3& V) { return Shoulders + Chest.Turn(V); };

	// ---- The way he looks, and the head to it
	const Quat Look = Pitched(PitchNow);
	const auto HeadTo = [&](const Quat& To, double Share)
	{
		// Shared among the neck and the head, so that the neck is not broken.
		const Quat Want = To * G.RestIn[I(G.Head)].Q;
		const int Bones[3] = {G.Neck[0], G.Neck[1] >= 0 ? G.Neck[1] : G.Neck[0], G.Head};
		const double Part[3] = {0.35 * Share, 0.4 * Share, Share};
		for (int K = 0; K < 3; ++K)
		{
			W.Turn(Bones[K], ((Want * W.Q(G.Head).Inverse()).Normalized()).Part(Part[K]));
		}
	};
	const double Glance = std::sin(Clock * 0.43) * std::sin(Clock * 0.29 + 1.0);
	const double Easy = (1.0 - Up) * Stood * (1.0 - Go);
	const double Loaded = Smooth(Loads);
	const double Ache = Smooth(Hurts) * Smooth(Flat);   // (his head hangs)
	HeadTo(Vector(JoltHead.At) * Yawed(Glance * 0.38 * Easy) * Look * Rolled(-0.16 * Ache) * Pitched(-0.03 - 0.20 * Loaded - 0.52 * Smooth(Treats) - Ache * (0.40 - 0.18 * Go + 0.05 * std::sin(Clock * 2.7))), 1.0);
	if (bBare)
	{
		const double Down = std::max(Lying, HandDown);
		if (Swims > 0.0)
		{
			// Both hands reach ahead together, sweep out and are drawn in under the chest; staying in one
			// place they push the water to and fro at his sides.
			struct Mark
			{
				double When;
				Vec3 At;
				double Turned;   // the palm: 0 down, 1 out and back
			};
			static const Mark Way[] = {{0.0, {0.07, -0.02, -0.64}, 0.0}, {0.22, {0.09, -0.02, -0.66}, 0.15}, {0.50, {0.50, -0.14, -0.34}, 1.0}, {0.68, {0.30, -0.30, -0.16}, 0.7}, {0.82, {0.10, -0.24, -0.26}, 0.1}, {1.0, {0.07, -0.02, -0.64}, 0.0}};
			const double T = Math::Wrap(Stroke, 0.0, 1.0), Sculls = std::sin(Stroke * 4.0 * Pi);
			size_t K = 0;
			while (K + 2 < std::size(Way) && Way[K + 1].When <= T)
			{
				++K;
			}
			const double S_ = Smooth((T - Way[K].When) / (Way[K + 1].When - Way[K].When));
			const Vec3 Swept = Way[K].At.Lerp(Way[K + 1].At, S_);
			const double Turned = Math::Lerp(Way[K].Turned, Way[K + 1].Turned, S_);
			for (int S = 0; S < 2; ++S)
			{
				const double Out = S == L ? -1.0 : 1.0;
				const Vec3 V = Vec3{0.40 + 0.10 * Sculls, -0.26, -0.30}.Lerp(Swept, Go);
				const double Edge = Math::Lerp(0.35 * Sculls, Turned, Go);
				const Vec3 X = Vec3{0.75 * Edge * Out, -1.0, 0.55 * Edge * Go}.Normalized() * G.HandAcross[S].X;
				const Vec3 Y = Square(Vec3{(-0.25 + 0.75 * Edge * Go) * Out, -0.10, -1.0}, X, Ahead);
				const Place Water{Quat::Of(X, Y, Quat::Cross(X, Y)), Shoulders + Vec3{V.X * Out, V.Y, V.Z}};
				W.ReachArm(S, W.In[I(G.Hand[S])].Toward(Water, Smooth(Swims)), Vec3{0.85 * Out, -0.55, 0.35});
				for (int F = 1; F < 5; ++F)
				{
					W.Curl(S, F, 6 * Deg, 9 * Deg, 6 * Deg);
				}
			}
		}
		else if (Down > 0.0)
		{
			// Nothing in them: the forearms on the ground before him, one after the other when he crawls.
			for (int S = 0; S < 2; ++S)
			{
				const double Out = S == L ? -1.0 : 1.0;
				const double A = std::sin(Strides * 2.0 * Pi) * Out;
				const Vec3 X = Vec3{0.0, -1.0, 0.0} * G.HandAcross[S].X;
				const Vec3 Y = Vec3{-0.35 * Out, 0.0, -1.0}.Normalized();
				// (Dragging himself on one arm, that one reaches farther.)
				const double Far = Math::Lerp(0.13, 0.19, S == L ? Smooth(Hurts) : 0.0);
				const Place Ground{Quat::Of(X, Y, Quat::Cross(X, Y)), {Shoulders.X + (0.15 + 0.03 * A) * Out, 0.05 + 0.05 * Go * Smooth(-A), Shoulders.Z - 0.26 - Far * A * Go}};
				W.ReachArm(S, W.In[I(G.Hand[S])].Toward(Ground, Down), Vec3{0.75 * Out, -0.45, 0.45});
				for (int F = 1; F < 5; ++F)
				{
					W.Curl(S, F, 10 * Deg, 14 * Deg, 10 * Deg);
				}
			}
		}
		if (const double Presses = Smooth(Hurts) * (1.0 - Smooth(Swims)) * Lying; Presses > 0.0)
		{
			// The right hand pressed on the wound in his side.
			const Vec3 X = Chest.Turn({0.45, 0.10, 1.0}).Normalized() * G.HandAcross[R].X;
			const Vec3 Y = Square(Chest.Turn({-0.9, -0.55, 0.25}), X, Ahead);
			Vec3 P = OnChest({0.145, -0.315 + 0.006 * std::sin(Clock * 2.7), -0.150});
			P.Y = std::max(P.Y, 0.045);
			W.ReachArm(R, W.In[I(G.Hand[R])].Toward({Quat::Of(X, Y, Quat::Cross(X, Y)), P}, Presses), Vec3{0.95, 0.15, 0.35});
			for (int F = 1; F < 5; ++F)
			{
				W.Curl(R, F, 24 * Deg, 30 * Deg, 18 * Deg);
			}
		}
		for (int S = 0; S < 2; ++S)
		{
			Place At;
			double Shut = 0.0;
			if (const double Is = Doing(G, S, Shoulders, At, Shut); Is > 0.0)
			{
				W.ReachArm(S, W.In[I(G.Hand[S])].Toward(At, Is), {S == L ? -0.7 : 0.7, -0.8, 0.35});
				for (int F = 1; F < 5; ++F)
				{
					W.Curl(S, F, 78 * Deg * Shut * Is, 98 * Deg * Shut * Is, 60 * Deg * Shut * Is);
				}
			}
		}
		bMagazineShown = false;
		WeaponAt = W.In[I(G.Hand[R])];
		MagazineAt = WeaponAt;
		return;
	}

	if (Fitted != &GunOf(Now.Kind, Now.Key))
	{
		Fit(G);
	}

	// ---- The weapon
	const double Step = Strides * 2.0 * Pi;
	const double Sway = Go * (1.0 - 0.75 * Aimed);
	const Quat Swing = Yawed((0.020 * std::sin(Step) + 0.004 * std::sin(Clock * 0.9)) * (0.2 + Sway)) * Pitched((0.013 * std::sin(2.0 * Step + 0.6) + 0.004 * std::sin(Clock * 1.55)) * (0.3 + Sway));
	const Vec3 Pocket = W.P(G.Arm[R]) + Chest.Turn(PocketOff);
	const Vec3 Butt = Held_.Butt * Size;
	Place Gun_;
	if (Held_.bShouldered)
	{
		// Shouldered, looking over it.
		const Quat Q = Look * Swing * Pitched(-0.055) * Rolled(-0.04);
		Gun_ = {Q, Pocket + Top * 0.012 - Q.Turn(Butt)};
	}
	else
	{
		// A pistol in both hands before the chest, a little under the eye.
		const Quat Q = Look * Swing * Pitched(-0.05);
		Gun_ = {Q, OnChest({0.0, 0.0, 0.0}) + Look.Turn({0.035, 0.085, -0.50}) - Q.Turn(Held_.Sight * Size)};
	}
	if (Up < 1.0)
	{
		// At ease: the muzzle let down before him, the butt still by the shoulder.
		Quat Q;
		Place Low_;
		if (Held_.bShouldered)
		{
			Q = Chest.Part(0.5) * Yawed(26 * Deg) * Pitched(-46 * Deg) * Rolled(14 * Deg) * Swing;
			Low_ = {Q, Pocket + Chest.Turn({-0.015, -0.085, -0.02}) - Q.Turn(Butt)};
		}
		else
		{
			Q = Yawed(8 * Deg) * Pitched(-52 * Deg) * Swing;
			Low_ = {Q, OnChest({0.02, -0.30, -0.33}) - Q.Turn(Held_.Right.At * Size)};
		}
		Gun_ = Low_.Toward(Gun_, Smooth(Up));
	}
	if (Port > 0.0)
	{
		// At a run: across the chest, the muzzle down to his left, swinging with the shoulders.
		const double Beat = std::sin(Step + 0.5);
		const Quat Q = Yawed(std::atan2(-Chest.Turn(Ahead).X, -Chest.Turn(Ahead).Z) * 0.6) * Yawed((52.0 + 7.0 * Beat) * Deg) * Pitched((Held_.bShouldered ? -30.0 : -42.0) * Deg) * Rolled(-12 * Deg);
		const Vec3 Hand = Held_.bShouldered ? Vec3{0.115, -0.165 + 0.012 * std::cos(2.0 * Step), -0.205 - 0.015 * Beat} : Vec3{0.07, -0.19, -0.27};
		Gun_ = Gun_.Toward({Q, OnChest(Hand) - Q.Turn(Held_.Right.At * Size)}, Smooth(Port));
	}
	if (Lying > 0.0)
	{
		// Lying it rests on the elbows before the face; crawling it is carried across them.
		const Quat Q = Look * Pitched(-0.01);
		Place Down{Q, Pocket + Vec3{-0.02, 0.0, -0.01} - Q.Turn(Butt)};
		if (!Held_.bShouldered)
		{
			Down.P = OnChest({}) + Vec3{0.02, -0.02, -0.52} - Q.Turn(Held_.Sight * Size);
		}
		const double A = std::sin(Step);
		const Quat Across = Yawed((62.0 - 9.0 * A) * Deg) * Pitched(9 * Deg) * Rolled(35 * Deg);
		const Place Carried{Across, Vec3{0.10 + 0.02 * A, 0.155, Shoulders.Z - 0.21 + 0.02 * std::cos(2.0 * Step)} - Across.Turn(Held_.Right.At * Size)};
		Gun_ = Gun_.Toward(Down.Toward(Carried, Go), Lying);
	}
	if (HandDown > 0.0)
	{
		const Quat Q = Yawed(38 * Deg) * Pitched(12 * Deg) * Rolled(20 * Deg);
		const Place Off{Q, OnChest({0.16, -0.05, 0.0}) + Vec3{0.0, -0.27, -0.12} - Q.Turn(Held_.Right.At * Size)};
		Gun_ = Gun_.Toward(Off, HandDown * 0.9);
	}

	Place Doings[2];
	double Closed[2] = {0.0, 0.0};
	const double Busy[2] = {Doing(G, L, Shoulders, Doings[L], Closed[L]), Doing(G, R, Shoulders, Doings[R], Closed[R])};
	if (const double Freed = std::max(Busy[R], Busy[L]); Freed > 0.0)
	{
		// The weapon is left to the other hand, low across him; or, both hands busy, to its sling.
		const Quat Q = Yawed(74 * Deg) * Pitched(-20 * Deg) * Rolled(-12 * Deg), Q2 = Yawed(66 * Deg) * Pitched(-52 * Deg) * Rolled(-16 * Deg);
		const Place Kept{Q, Shoulders + Vec3{-0.20, -0.31, -0.33} - Q.Turn(Held_.Left.At * Size)};
		// (A pistol goes to its holster, at the right hip.)
		const Quat Belt = W.Turned(G.Hip), Q3 = Belt * Pitched(-84 * Deg);
		const Place Slung = Now.Kind == Hold::Pistol ? Place{Q3, W.P(G.Hip) + Belt.Turn({0.20, 0.03, 0.0}) - Q3.Turn(Held_.Right.At * Size)}
			: Place{Q2, Shoulders + Vec3{-0.02, -0.40, -0.25} - Q2.Turn((Butt + Held_.Muzzle * Size) * 0.5)};
		Gun_ = Gun_.Toward(Kept.Toward(Slung, Freed > 0.0 ? Busy[L] / Freed : 0.0), Freed);
	}

	if (Loaded > 0.0)
	{
		// Reloading: the muzzle up a little and the well turned to the left hand, the butt where it was.
		Quat Q = Gun_.Q;
		Vec3 P = Gun_.P;
		if (Held_.bShouldered)
		{
			const Vec3 Stock = Gun_.At(Butt);
			Q = Gun_.Q * Pitched(13 * Deg) * Rolled(24 * Deg);
			P = Stock + Chest.Turn({-0.01, -0.045, 0.0}) - Q.Turn(Butt);
		}
		else
		{
			Q = Gun_.Q * Pitched(24 * Deg) * Rolled(16 * Deg);
			P = OnChest({0.07, 0.0, -0.36}) - Q.Turn(Held_.Right.At * Size);
		}
		Gun_ = Gun_.Toward({Q, P}, Loaded * (1.0 - 0.5 * Lying));
	}

	// ---- Aimed: the sights to the eye, and the eye down to the sights
	const double Eyes = Smooth(Aimed) * (1.0 - Go * Lying) * (1.0 - Port) * (1.0 - Loaded);
	if (Eyes > 0.0)
	{
		const Quat Q = Look * Swing.Part(0.35) * Rolled(-0.02);
		const Quat Tilt = Held_.bShouldered ? Rolled(-0.0) : Quat{};
		const Vec3 Along = Q.Turn(Ahead);
		const Vec3 Line = Q.Turn(Held_.Sight * Size - Butt);
		// The line of sight as the shoulder would have it (the butt high in it, drawn in to the neck).
		const Vec3 High = Pocket + Look.Turn({-0.022, 0.050, 0.0}) + Line;
		const Quat Cheek = Look * Tilt * Rolled(Held_.bShouldered ? 0.20 : 0.05) * Yawed(Held_.bShouldered ? 0.03 : 0.0);
		HeadTo(Cheek, Eyes);
		const Vec3 Eye = W.In[I(G.Head)].At(G.HeadEye);
		Vec3 Seen = High + Along * (Eye - High).Dot(Along);
		if (!Held_.bShouldered)
		{
			Seen = Eye + Look.Turn({0.0, -0.012, 0.0});
		}
		// The neck brings the head to it, as far as a neck goes; the weapon comes the rest of the way.
		const Vec3 Root = W.P(G.Neck[0]);
		const Vec3 Was = Eye - Root, To = Seen - Root;
		const Quat Bend = Quat::Between(Was, Was.Lerp(To, 0.85));
		W.Turn(G.Neck[0], Bend.Part(Eyes));
		HeadTo(Cheek, 0.0);
		W.Put(G.Head, {W.Q(G.Head).Toward((Cheek * G.RestIn[I(G.Head)].Q).Normalized(), Eyes), W.P(G.Head)});
		const Vec3 At = W.In[I(G.Head)].At(G.HeadEye);
		// The eye keeps its distance behind the sight; else where the butt has it.
		Vec3 Spot = At - Q.Turn(Held_.Sight * Size);
		if (Held_.bShouldered)
		{
			const double Behind = (At - (Pocket + Line)).Dot(Along) * -1.0;  // the eye behind the sight
			const double Relief = std::max(Behind, Held_.Relief * Size);
			Spot = At + Along * Relief - Q.Turn(Held_.Sight * Size);
		}
		else
		{
			Spot += Along * Held_.Relief;
		}
		Gun_ = Gun_.Toward({Q, Spot}, Eyes);
	}

	if (!Held_.bShouldered)
	{
		// A pistol is as far off as the arms are long, less a little bend at the elbows.
		const Vec3 Along = Gun_.Q.Turn(Ahead);
		for (int Try = 0; Try < 2; ++Try)
		{
			for (int S = 0; S < 2; ++S)
			{
				if (Busy[S] > 0.5)
				{
					continue;
				}
				const double Long = (G.ArmLong[S] + G.ForeLong[S]) * 0.97;
				const Vec3 D = W.HandOn(S, Gun_, S == L ? Held_.Left : Held_.Right, Size).P - W.P(G.Arm[S]);
				const double On = D.Dot(Along);
				const double Room = Long * Long - (D.Dot(D) - On * On);
				Gun_.P += Along * std::min(0.0, std::sqrt(std::max(Room, 0.0)) - On);
			}
		}
	}

	// ---- A shot's kick
	const double K = Kick.At;
	Gun_.P += Gun_.Q.Turn({0.0, 0.004 * K, 0.021 * K * (Held_.bShouldered ? 1.0 : 1.4)});
	Gun_.Q = Gun_.Q * Pitched(0.020 * K * (Held_.bShouldered ? 1.0 : 3.0));

	// ---- A hit knocks it off its line, about the butt, and the muzzle drops
	if (const double Hurt = Jolt.At.Length(); Hurt > 0.001)
	{
		const Vec3 Stock = Gun_.At(Butt);
		Gun_.Q = Vector(Jolt.At * 0.75) * Gun_.Q * Pitched(-0.35 * Hurt) * Rolled(0.5 * Hurt);
		Gun_.P = Stock - Gun_.Q.Turn(Butt) + Vec3{0.0, -0.10 * Hurt, 0.0};
	}

	// ---- The shoulders go with what the hands hold, a little
	Place Hands[2] = {W.HandOn(L, Gun_, Held_.Left, Size), W.HandOn(R, Gun_, Held_.Right, Size)};
	double Open = 0.0;
	MagazineAt = Gun_;
	bMagazineShown = true;
	if (Loaded > 0.0)
	{
		// The pouches on the front of his belt, the hand let down into them from above.
		const Quat Hips = W.Turned(G.Hip);
		const Vec3 X = Hips.Turn(Vec3{0.35, 0.0, 0.94}) * G.HandAcross[L].X, Y = Square(Hips.Turn({0.25, -1.0, 0.0}), X, Ahead);
		const Place Belt{Quat::Of(X, Y, Quat::Cross(X, Y)), W.P(G.Hip) + Hips.Turn({-0.135, 0.265, -0.235})};
		Hands[L] = Hands[L].Toward(Loading(W, Held_, Gun_, Belt, Open), Loaded);
		Open *= Loaded;
	}
	if (HandDown > 0.0)
	{
		// One hand on the ground, its fingers spread ahead.
		const Vec3 X = Vec3{0.0, -1.0, 0.0} * G.HandAcross[L].X;
		const Vec3 Y = Vec3{0.25, 0.0, -1.0}.Normalized();
		// (Going over something it is on the top of that, which comes down to him as he goes.)
		const double High = OverNow <= 0.0 ? 0.0 : Smooth(OverNow) * (OverKind == 2 ? Math::Lerp(1.45, 0.05, Smooth(OverAt)) : OverKind == 4 ? 0.35 : 0.22);
		const Place Ground{Quat::Of(X, Y, Quat::Cross(X, Y)), {-0.20, 0.045 + High, Shoulders.Z - 0.10}};
		Hands[L] = Hands[L].Toward(Ground, HandDown);
	}
	for (int S = 0; S < 2; ++S)
	{
		Hands[S] = Hands[S].Toward(Doings[S], Busy[S]);
		const Vec3 From = W.P(G.Arm[S]);
		const Vec3 D = Hands[S].P - From;
		const double Long = G.ArmLong[S] + G.ForeLong[S];
		const double Far = Math::Clamp((D.Length() / Long - 0.80) / 0.35, 0.0, 1.0);
		const Vec3 Bone = (From - W.P(G.Clavicle[S])).Normalized();
		W.Turn(G.Clavicle[S], Quat::Between(Bone, Bone + D.Normalized() * (0.38 * Far + (S == R ? 0.06 * Eyes : 0.0))));
	}
	// The elbows: under the weapon, the right one a little out; lying, both on the ground.
	Vec3 Pole[2] = {Look.Part(0.5).Turn({-0.42, -1.0, 0.12}), Look.Part(0.5).Turn({0.62, -1.0, 0.25})};
	if (Port > 0.0)
	{
		Pole[L] = Pole[L].Lerp({-0.9, -0.7, 0.2}, Port);
		Pole[R] = Pole[R].Lerp({1.0, -0.35, 0.45}, Port);
	}
	if (Lying > 0.0)
	{
		const double A = std::sin(Step);
		Pole[L] = Pole[L].Lerp(Vec3{-0.55, -1.0, 0.1}.Lerp({-0.75, -0.75, 0.15 + 0.5 * A}, Go), Lying);
		Pole[R] = Pole[R].Lerp(Vec3{0.60, -1.0, 0.1}.Lerp({0.75, -0.75, 0.15 - 0.5 * A}, Go), Lying);
	}
	if (Cocked > 0.0 || ThrowFor >= 0.0)
	{
		// (The throwing elbow is out at the side and high.)
		Pole[R] = Pole[R].Lerp({1.0, -0.25, ThrowFor > 0.10 ? -0.10 : 0.30}, Busy[R]);
	}
	for (int S = 0; S < 2; ++S)
	{
		W.ReachArm(S, Hands[S], Pole[S]);
		const Grip& On = S == L ? Held_.Left : Held_.Right;
		for (int F = S == R ? 2 : 1; F < 5; ++F)
		{
			const double Shut = S == L ? 1.0 - 0.55 * Open : 1.0;
			W.Curl(S, F, Fingers[S][F][0] * Shut, Fingers[S][F][1] * Shut, Fingers[S][F][2] * Shut);
		}
		if (S == R)
		{
			// Off the trigger until he means to fire.
			const double T = std::max(Smooth(Aimed), Math::Clamp(Kick.At * 2.0, 0.0, 1.0));
			W.Curl(R, 1, Math::Lerp(Trigger[0][0], Trigger[1][0], T), Math::Lerp(Trigger[0][1], Trigger[1][1], T), Math::Lerp(Trigger[0][2], Trigger[1][2], T), Math::Lerp(Trigger[0][3], Trigger[1][3], T));
		}
		if (On.bThumbOver)
		{
			W.Thumb(S, {0.30, 0.55, 0.75}, {0.75, 0.62, 0.10}, {0.55, 0.80, -0.15});
		}
		else
		{
			W.Thumb(S, {0.35, 0.25, 0.90}, {0.72, 0.25, 0.65}, {0.85, 0.35, 0.40});
		}
	}
	for (int S = 0; S < 2; ++S)
	{
		for (int F = 1; F < 5 && Busy[S] > 0.5; ++F)
		{
			W.Curl(S, F, 78 * Deg * Closed[S], 98 * Deg * Closed[S], 60 * Deg * Closed[S]);
		}
	}
	if (HandDown > 0.5)
	{
		for (int F = 1; F < 5; ++F)
		{
			W.Curl(L, F, 6 * Deg, 8 * Deg, 6 * Deg, (F - 2.5) * -5 * Deg);
		}
		W.Thumb(L, {0.1, 0.6, 0.8}, {0.05, 0.8, 0.6}, {0.05, 0.9, 0.4});
	}
	WeaponAt = Gun_;
	WeaponSize = Size;
	W.Put(G.Weapon, WeaponAt);
	W.Put(G.Mag, MagazineAt);
}

Place Mover::Loading(const Work& W, const Gun& Of, const Place& At, const Place& Belt, double& Open)
{
	// Where the hand goes, one after another, each reached at its share of the reload.
	struct Stop
	{
		double When;
		Place Where;
		double Open;
	};
	const double T = Math::Clamp(LoadAt, 0.0, 1.0);
	const auto On = [&](const Vec3& P, const Vec3& Bar, const Vec3& Palm, double Thick)
	{
		Grip G_ = {P, Bar.Normalized(), Palm.Normalized(), 0.15, Thick, 0.03, 0.090};
		return W.HandOn(L, At, G_, Of.Size);
	};
	const Place Fore = W.HandOn(L, At, Of.Left, Of.Size);
	std::vector<Stop> Way;
	if (Of.Kind == Hold::Shotgun)
	{
		// Shell after shell from the belt up into the gun, then the pump worked.
		const Place Gate = On(Of.Magazine + Vec3{0.0, -0.035, 0.0}, {0.0, 0.1, -1.0}, {0.35, 1.0, 0.0}, 0.012);
		constexpr int Shells = 4;
		Way.push_back({0.0, Fore, 0.6});
		for (int K = 0; K < Shells; ++K)
		{
			const double A = 0.02 + 0.80 * K / Shells, B = 0.80 / Shells;
			Way.push_back({A + 0.40 * B, Belt, 0.35});
			Way.push_back({A + 0.50 * B, Belt, 0.1});
			Way.push_back({A + 0.85 * B, {Gate.Q, Gate.P + At.Q.Turn({0.0, -0.05, 0.03})}, 0.2});
			Way.push_back({A + B, Gate, 0.3});
		}
		const Place Back{Fore.Q, Fore.P + At.Q.Turn({0.0, 0.0, 0.085})};
		Way.push_back({0.88, Fore, 0.3});
		Way.push_back({0.90, Fore, 0.0});
		Way.push_back({0.94, Back, 0.0});
		Way.push_back({0.99, Fore, 0.0});
	}
	else
	{
		const bool bPistol = Of.Kind == Hold::Pistol;
		const Place Mag = bPistol ? On(Of.Magazine + Vec3{0.0, -0.045, 0.0}, {0.0, 1.0, -0.25}, {1.0, 0.25, 0.0}, 0.012) : On(Of.Magazine, {0.0, 1.0, 0.1}, {1.0, 0.15, -0.1}, 0.014);
		const Vec3 Down = At.Q.Turn(bPistol ? Vec3{0.0, -0.13, 0.03} : Vec3{-0.01, -0.17, 0.03});
		const Place Under{Mag.Q, Mag.P + Down};
		// The bolt's catch on its left side; a pistol's slide from above.
		const Place Bolt = bPistol ? On(Of.Sight + Vec3{0.0, -0.012, -0.01}, {0.0, 0.0, -1.0}, {0.25, -1.0, 0.0}, 0.012) : On(Of.Trigger + Vec3{-0.028, 0.045, -0.075}, {0.0, 0.5, -1.0}, {1.0, 0.0, 0.0}, 0.004);
		if (bPistol)
		{
			// (The empty one drops by itself.)
			Way = std::vector<Stop>{{0.0, Fore, 0.5}, {0.24, Belt, 0.4}, {0.36, Belt, 0.1}, {0.58, Under, 0.1}, {0.68, Mag, 0.1}, {0.72, Mag, 0.2}, {0.82, Bolt, 0.2}, {0.86, {Bolt.Q, Bolt.P + At.Q.Turn({0.0, 0.0, 0.035})}, 0.1}, {1.0, Fore, 0.3}};
		}
		else
		{
			Way = std::vector<Stop>{{0.0, Fore, 0.6}, {0.10, Mag, 0.3}, {0.13, Mag, 0.0}, {0.22, Under, 0.0}, {0.38, Belt, 0.1}, {0.46, Belt, 0.1}, {0.62, Under, 0.0}, {0.69, Mag, 0.0}, {0.74, Mag, 0.2}, {0.83, Bolt, 0.6}, {0.86, Bolt, 0.6}, {0.97, Fore, 0.4}, {1.0, Fore, 0.0}};
		}
		if (T > 0.13 && T < 0.69)
		{
			// The magazine goes with the hand: the empty one away, the full one back.
			bMagazineShown = bPistol ? T > 0.42 : T < 0.36 || T > 0.45;
		}
		if (T > (bPistol ? 0.40 : 0.13) && T < (bPistol ? 0.68 : 0.69))
		{
			MagazineAt = Mag.Inverse() * At;
		}
	}
	size_t K = 0;
	while (K + 1 < Way.size() && Way[K + 1].When <= T)
	{
		++K;
	}
	Place Hand = Way[K].Where;
	Open = Way[K].Open;
	if (K + 1 < Way.size())
	{
		const double S = Smooth((T - Way[K].When) / (Way[K + 1].When - Way[K].When));
		Hand = Hand.Toward(Way[K + 1].Where, S);
		// (Round, not through what lies between: out from the body a little on the long ways.)
		Hand.P += Vec3{-0.05, 0.0, -0.05} * (std::sin(S * Pi) * Math::Clamp((Way[K + 1].Where.P - Way[K].Where.P).Length() / 0.3, 0.0, 1.0));
		Open = Math::Lerp(Open, Way[K + 1].Open, S);
	}
	if (T > (Of.Kind == Hold::Pistol ? 0.40 : 0.13) && T < (Of.Kind == Hold::Pistol ? 0.68 : 0.69) && Of.Kind != Hold::Shotgun)
	{
		MagazineAt = Hand * MagazineAt;
	}
	return Hand;
}

} // namespace Wow::Body
