#include "WowMedicRig.h"

#include <algorithm>
#include <cmath>

namespace Wow::Medic
{
	namespace
	{
		// What of `V` is square to the unit direction `N`; `Else` when nothing is.
		Vec3 Square(const Vec3& V, const Vec3& N, const Vec3& Else)
		{
			const Vec3 S = V - N * V.Dot(N);
			if (S.Length() > 1e-6)
			{
				return S.Normalized();
			}
			const Vec3 E = Else - N * Else.Dot(N);
			return E.Length() > 1e-6 ? E.Normalized() : Vec3{1.0, 0.0, 0.0};
		}

		// A bone's part and side by its name, in either rig's way of naming.
		struct Known
		{
			int Side = -1;
			enum Part { None, Upper, Fore, TwistRoot, Twist, Hand, Finger } What = None;
			int Digit = -1;   // little, ring, middle, first, thumb
			int Joint = -1;
		};
		bool Starts(const std::string& S, const char* With) { return S.rfind(With, 0) == 0; }
		Known Name(const std::string& N)
		{
			Known K;
			if (Starts(N, "CC_Base_L_") || Starts(N, "CC_Base_R_"))
			{
				K.Side = N[8] == 'L' ? 0 : 1;
				const std::string R = N.substr(10);
				K.What = R == "Upperarm" ? Known::Upper : R == "Forearm" ? Known::Fore : R == "ForearmTwist01" ? Known::TwistRoot : R == "ForearmTwist02" ? Known::Twist : R == "Hand" ? Known::Hand : Known::None;
				const char* const Digits[] = {"Pinky", "Ring", "Mid", "Index", "Thumb"};
				for (int D = 0; D < 5; ++D)
				{
					const std::string Of = Digits[D];
					if (Starts(R, Digits[D]) && R.size() == Of.size() + 1 && R.back() >= '1' && R.back() <= '3')
					{
						K = {K.Side, Known::Finger, D, R.back() - '1'};
					}
				}
				return K;
			}
			// (The player's own arms: arm_L_01, elbow_L_02, forearm_L_03, hand_L_04, point1_L_015 ...)
			const size_t At = N.find("_L_") != std::string::npos ? N.find("_L_") : N.find("_R_");
			if (At == std::string::npos || N.find("end") != std::string::npos)
			{
				return K;
			}
			K.Side = N[At + 1] == 'L' ? 0 : 1;
			const std::string R = N.substr(0, At);
			K.What = R == "arm" ? Known::Upper : R == "elbow" ? Known::Fore : R == "forearm" ? Known::Twist : R == "hand" ? Known::Hand : Known::None;
			const char* const Digits[] = {"pink", "ring", "middle", "point", "thumb"};
			for (int D = 0; D < 5; ++D)
			{
				const std::string Of = Digits[D];
				if (Starts(R, Digits[D]) && R.size() == Of.size() + 1 && R.back() >= '1' && R.back() <= '3')
				{
					K = {K.Side, Known::Finger, D, R.back() - '1'};
				}
			}
			return K;
		}
	}

	Turn Turn::About(const Vec3& Axis, double Radians)
	{
		const Vec3 A = Axis.Normalized();
		const double S = std::sin(Radians * 0.5);
		return {A.X * S, A.Y * S, A.Z * S, std::cos(Radians * 0.5)};
	}

	Turn Turn::Between(const Vec3& From, const Vec3& To)
	{
		const Vec3 A = From.Normalized(), B = To.Normalized();
		const double D = A.Dot(B);
		if (D < -0.999999)
		{
			return About(Square({0.0, 1.0, 0.0}, A, {1.0, 0.0, 0.0}), Math::Pi);
		}
		const Vec3 C = Cross(A, B);
		const double W = 1.0 + D, L = std::sqrt(C.Dot(C) + W * W);
		return {C.X / L, C.Y / L, C.Z / L, W / L};
	}

	Turn Turn::Facing(const Vec3& InY, const Vec3& InZ)
	{
		const Vec3 AY = InY.Normalized(), AZ = Square(InZ, AY, {0.0, 0.0, 1.0}), AX = Cross(AY, AZ);
		const double T = AX.X + AY.Y + AZ.Z;
		Turn Q;
		if (T > 0.0)
		{
			const double S = std::sqrt(T + 1.0) * 2.0;
			Q = {(AY.Z - AZ.Y) / S, (AZ.X - AX.Z) / S, (AX.Y - AY.X) / S, 0.25 * S};
		}
		else if (AX.X > AY.Y && AX.X > AZ.Z)
		{
			const double S = std::sqrt(1.0 + AX.X - AY.Y - AZ.Z) * 2.0;
			Q = {0.25 * S, (AY.X + AX.Y) / S, (AZ.X + AX.Z) / S, (AY.Z - AZ.Y) / S};
		}
		else if (AY.Y > AZ.Z)
		{
			const double S = std::sqrt(1.0 + AY.Y - AX.X - AZ.Z) * 2.0;
			Q = {(AY.X + AX.Y) / S, 0.25 * S, (AZ.Y + AY.Z) / S, (AZ.X - AX.Z) / S};
		}
		else
		{
			const double S = std::sqrt(1.0 + AZ.Z - AX.X - AY.Y) * 2.0;
			Q = {(AZ.X + AX.Z) / S, (AZ.Y + AY.Z) / S, 0.25 * S, (AX.Y - AY.X) / S};
		}
		return Q;
	}

	Turn Turn::operator*(const Turn& O) const
	{
		return {W * O.X + X * O.W + Y * O.Z - Z * O.Y, W * O.Y - X * O.Z + Y * O.W + Z * O.X, W * O.Z + X * O.Y - Y * O.X + Z * O.W, W * O.W - X * O.X - Y * O.Y - Z * O.Z};
	}

	Vec3 Turn::operator*(const Vec3& V) const
	{
		const Vec3 Q{X, Y, Z};
		const Vec3 T = Cross(Q, V) * 2.0;
		return V + T * W + Cross(Q, T);
	}

	double Turn::TwistAbout(const Vec3& Axis) const
	{
		const double Along = Vec3{X, Y, Z}.Dot(Axis.Normalized());
		return Math::Wrap(2.0 * std::atan2(Along, W), -Math::Pi, Math::Pi);
	}

	Turn Turn::Toward(const Turn& To, double Share) const
	{
		const double D = X * To.X + Y * To.Y + Z * To.Z + W * To.W, S = D < 0.0 ? -1.0 : 1.0;
		// (Near enough to the even turn for what a hand does between two moments.)
		Turn Q{Math::Lerp(X, To.X * S, Share), Math::Lerp(Y, To.Y * S, Share), Math::Lerp(Z, To.Z * S, Share), Math::Lerp(W, To.W * S, Share)};
		const double L = std::sqrt(Q.X * Q.X + Q.Y * Q.Y + Q.Z * Q.Z + Q.W * Q.W);
		return L > 1e-9 ? Turn{Q.X / L, Q.Y / L, Q.Z / L, Q.W / L} : *this;
	}

	Grip Grip::Toward(const Grip& To, double Share) const
	{
		Grip G = *this;
		for (size_t F = 0; F < 4; ++F)
		{
			for (size_t K = 0; K < 4; ++K)
			{
				G.Fingers[F][K] = Math::Lerp(Fingers[F][K], To.Fingers[F][K], Share);
			}
		}
		for (size_t K = 0; K < 3; ++K)
		{
			G.Thumb[K] = Thumb[K].Lerp(To.Thumb[K], Share);
		}
		return G;
	}

	bool Rig::Learn(const std::vector<RigBone>& Bones)
	{
		bReady = false;
		Sides = {};
		for (size_t I = 0; I < Bones.size(); ++I)
		{
			const Known K = Name(Bones[I].Name);
			if (K.Side < 0 || K.What == Known::None)
			{
				continue;
			}
			Side_& S = Sides[static_cast<size_t>(K.Side)];
			const int N = static_cast<int>(I);
			switch (K.What)
			{
			case Known::Upper: S.UpperBone = N; S.RestUpper = Bones[I].Rest; break;
			case Known::Fore: S.ForeBone = N; S.RestFore = Bones[I].Rest; break;
			case Known::Twist: S.TwistBone = N; S.RestTwist = Bones[I].Rest; break;
			case Known::TwistRoot: S.TwistRoot = N; S.RestTwistRoot = Bones[I].Rest; break;
			case Known::Hand: S.HandBone = N; S.RestHand = Bones[I].Rest; break;
			case Known::Finger:
				S.Fingers[static_cast<size_t>(K.Digit)].Bone[static_cast<size_t>(K.Joint)] = N;
				S.Fingers[static_cast<size_t>(K.Digit)].Rest[static_cast<size_t>(K.Joint)] = Bones[I].Rest;
				break;
			default: break;
			}
		}
		for (Side_& S : Sides)
		{
			if (S.UpperBone < 0 || S.ForeBone < 0 || S.HandBone < 0)
			{
				return false;
			}
			for (Finger& F : S.Fingers)
			{
				if (F.Bone[0] < 0 || F.Bone[1] < 0 || F.Bone[2] < 0)
				{
					return false;
				}
				F.Along[0] = (F.Rest[1].At - F.Rest[0].At).Normalized();
				F.Along[1] = (F.Rest[2].At - F.Rest[1].At).Normalized();
				// (Nothing to point at past the last joint: it goes on along whichever of its own axes is
				// nearest the way the one before it goes.)
				double Near = -1.0;
				for (const Vec3& Axis : {Vec3{1.0, 0.0, 0.0}, Vec3{0.0, 1.0, 0.0}, Vec3{0.0, 0.0, 1.0}})
				{
					const Vec3 Own = F.Rest[2].By * Axis;
					const double Along = Own.Dot(F.Along[1]);
					if (std::fabs(Along) > Near)
					{
						Near = std::fabs(Along);
						F.Along[2] = Own * (Along < 0.0 ? -1.0 : 1.0);
					}
				}
			}
			if (S.TwistBone < 0)
			{
				S.TwistBone = S.ForeBone;
				S.RestTwist = S.RestFore;
			}
			// What hangs from the hand between it and the fingers goes with the hand.
			for (size_t I = 0; I < Bones.size(); ++I)
			{
				if (Bones[I].Parent == S.HandBone && Name(Bones[I].Name).What != Known::Finger)
				{
					S.Carried.push_back(static_cast<int>(I));
					S.RestCarried.push_back(Bones[I].Rest);
				}
			}
			S.RestShoulder = S.RestUpper.At;
			S.Upper = (S.RestFore.At - S.RestUpper.At).Length();
			S.Fore = (S.RestHand.At - S.RestFore.At).Length();
			S.UpperDir = (S.RestFore.At - S.RestUpper.At).Normalized();
			S.ForeDir = (S.RestHand.At - S.RestFore.At).Normalized();
			const Vec3 Knuckle = S.Fingers[2].Rest[0].At - S.RestHand.At;
			S.Palm = Knuckle.Length();
			const Vec3 Fingers = Knuckle.Normalized();
			const Vec3 ThumbSide = Square(S.Fingers[3].Rest[0].At - S.Fingers[0].Rest[0].At, Fingers, {0.0, 1.0, 0.0});
			const Vec3 PalmDir = &S == &Sides[Left] ? Cross(Fingers, ThumbSide) : Cross(ThumbSide, Fingers);
			S.HandFrame = Turn::Facing(Fingers, PalmDir);
			// An elbow bends toward the thumb when the forearm is turned neither way.
			S.Flex = Square(S.Fingers[3].Rest[0].At - S.Fingers[0].Rest[0].At, S.UpperDir, {0.0, 1.0, 0.0});
			if (S.Upper < 0.05 || S.Fore < 0.05 || S.Palm < 0.02)
			{
				return false;
			}
		}
		bReady = true;
		return true;
	}

	Rig::Arm Rig::Reach(int Side, const Vec3& Shoulder, const Hand& Want) const
	{
		Arm Out;
		const Side_& S = Sides[static_cast<size_t>(Side)];
		if (!bReady)
		{
			return Out;
		}
		// The wrist as near as the arm is long; the elbow where both bones meet, bent the way asked.
		const Vec3 Way = Want.At - Shoulder;
		const double Most = (S.Upper + S.Fore) * 0.9985, Least = std::fabs(S.Upper - S.Fore) + 0.04;
		const double L = Math::Clamp(Way.Length(), Least, Most);
		const Vec3 Dir = Way.Length() > 1e-6 ? Way.Normalized() : Vec3{0.0, 0.0, 1.0};
		const Vec3 Wrist = Shoulder + Dir * L;
		const double Along = (S.Upper * S.Upper + L * L - S.Fore * S.Fore) / (2.0 * L);
		const Vec3 Out_ = Square(Want.Elbow, Dir, {0.0, -1.0, 0.0});
		const Vec3 Elbow = Shoulder + Dir * Along + Out_ * std::sqrt(std::max(0.0, S.Upper * S.Upper - Along * Along));
		const Vec3 UpperDir = (Elbow - Shoulder).Normalized(), ForeDir = (Wrist - Elbow).Normalized();

		// The upper arm is turned so that the elbow's hinge is square to the bend, then the forearm bends on it.
		const Turn UpperBy = Turn::Facing(UpperDir, Square(ForeDir, UpperDir, -Out_)) * Turn::Facing(S.UpperDir, S.Flex).Inverse();
		const Turn ForeBy = Turn::Between(UpperBy * S.ForeDir, ForeDir) * UpperBy;
		const Turn HandNow = Turn::Facing(Want.Fingers, Want.Palm);
		const Turn HandBy = HandNow * S.HandFrame.Inverse();
		// How far the forearm is turned over, shared along it.
		const double Over = (HandBy * ForeBy.Inverse()).TwistAbout(ForeDir);
		const auto Turned = [&](double Share) { return Turn::About(ForeDir, Over * Share) * ForeBy; };

		Out.Bones.push_back({S.UpperBone, {Shoulder, UpperBy * S.RestUpper.By}});
		const bool bOwn = S.TwistBone != S.ForeBone;
		const double AtElbow = S.TwistRoot >= 0 ? 0.0 : (bOwn ? 0.2 : 0.5);
		Out.Bones.push_back({S.ForeBone, {Elbow, Turned(AtElbow) * S.RestFore.By}});
		if (S.TwistRoot >= 0)
		{
			Out.Bones.push_back({S.TwistRoot, {Elbow + ForeBy * (S.RestTwistRoot.At - S.RestFore.At), Turned(0.25) * S.RestTwistRoot.By}});
		}
		constexpr double Halfway = 0.62;
		if (bOwn)
		{
			Out.Bones.push_back({S.TwistBone, {Elbow + ForeBy * (S.RestTwist.At - S.RestFore.At), Turned(Halfway) * S.RestTwist.By}});
		}
		Out.Bones.push_back({S.HandBone, {Wrist, HandBy * S.RestHand.By}});
		for (size_t I = 0; I < S.Carried.size(); ++I)
		{
			Out.Bones.push_back({S.Carried[I], {Wrist + HandBy * (S.RestCarried[I].At - S.RestHand.At), HandBy * S.RestCarried[I].By}});
		}

		// The fingers: every bone pointed where the grip says, by the shortest turn from how it rests.
		const Vec3 F = HandNow * Vec3{0.0, 1.0, 0.0}, P = HandNow * Vec3{0.0, 0.0, 1.0};
		const Vec3 T = Side == Left ? Cross(P, F) : Cross(F, P);
		for (size_t D = 0; D < 5; ++D)
		{
			const Finger& One = S.Fingers[D];
			Vec3 At = Wrist + HandBy * (One.Rest[0].At - S.RestHand.At);
			Turn By = HandBy;
			double Bent = 0.0;
			for (size_t J = 0; J < 3; ++J)
			{
				Vec3 To;
				if (D < 4)
				{
					Bent += Math::Radians(Want.Close.Fingers[D][J]);
					const double Lean = Math::Radians(Want.Close.Fingers[D][3]) * std::cos(std::min(Bent, Math::Pi * 0.5));
					To = (F * std::cos(Bent) + P * std::sin(Bent)) * std::cos(Lean) + T * std::sin(Lean);
				}
				else
				{
					const Vec3& W = Want.Close.Thumb[J];
					To = (T * W.X + F * W.Y + P * W.Z).Normalized();
				}
				By = Turn::Between(By * One.Along[J], To) * By;
				Out.Bones.push_back({One.Bone[J], {At, By * One.Rest[J].By}});
				if (J < 2)
				{
					At = At + By * (One.Rest[J + 1].At - One.Rest[J].At);
				}
			}
		}

		// The forearm's own frame, as the bandage is made for it.
		const Vec3 Thumb0 = Square(S.Fingers[3].Rest[0].At - S.Fingers[0].Rest[0].At, S.ForeDir, {0.0, 1.0, 0.0});
		Out.Forearm = {Elbow, Turned(Halfway) * Turn::Facing(S.ForeDir, Side == Left ? -Thumb0 : Thumb0)};
		Out.ForearmLength = S.Fore;
		Out.Hand = {Wrist, HandNow};
		return Out;
	}
}
