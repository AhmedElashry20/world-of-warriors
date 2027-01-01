#include "WowMedic.h"

#include "WowCombat.h"

#include <algorithm>
#include <cmath>

namespace Wow::Medic
{
	namespace
	{
		Vec3 Square(const Vec3& V, const Vec3& N) { return (V - N * V.Dot(N)).Normalized(); }
		// 0 at `A` or before, 1 at `B` or after, easing at both ends.
		double Ease(double A, double B, double T)
		{
			const double S = Math::Clamp((T - A) / (B - A), 0.0, 1.0);
			return S * S * (3.0 - 2.0 * S);
		}
		// Up from `A` to `B`, down again from `C` to `D`.
		double Hump(double A, double B, double C, double D, double T) { return Ease(A, B, T) * (1.0 - Ease(C, D, T)); }

		// ---- How hands close ----
		const Grip Loose{{{{22, 26, 16, -4}, {20, 24, 15, -1}, {18, 22, 14, 1}, {14, 18, 12, 5}}}, {{{0.62, 0.70, 0.34}, {0.42, 0.86, 0.28}, {0.34, 0.90, 0.26}}}};
		const Grip Fist{{{{72, 88, 52, -2}, {70, 88, 52, 0}, {68, 86, 50, 1}, {62, 82, 48, 3}}}, {{{0.55, 0.62, 0.56}, {-0.05, 0.72, 0.70}, {-0.55, 0.60, 0.58}}}};
		const Grip Half{{{{46, 54, 32, -3}, {42, 50, 30, -1}, {38, 46, 28, 1}, {32, 40, 24, 4}}}, {{{0.60, 0.62, 0.50}, {0.25, 0.80, 0.54}, {0.02, 0.86, 0.50}}}};
		// Round a roll of gauze, a syringe's barrel, a bottle.
		const Grip OnRoll{{{{46, 58, 38, -3}, {44, 56, 38, -1}, {42, 54, 36, 1}, {36, 50, 34, 5}}}, {{{0.60, 0.48, 0.64}, {0.22, 0.62, 0.76}, {-0.02, 0.70, 0.72}}}};
		const Grip OnBarrel{{{{74, 86, 52, -2}, {72, 86, 52, 0}, {68, 84, 50, 1}, {62, 80, 48, 3}}}, {{{0.50, 0.66, 0.56}, {-0.02, 0.76, 0.66}, {-0.45, 0.72, 0.52}}}};
		// The same with the thumb over its end.
		const Grip Pushing{{{{74, 86, 52, -2}, {72, 86, 52, 0}, {68, 84, 50, 1}, {62, 80, 48, 3}}}, {{{0.72, 0.62, 0.32}, {0.46, 0.80, 0.38}, {-0.30, 0.84, 0.46}}}};
		const Grip OnBottle{{{{42, 50, 34, -4}, {40, 48, 34, -1}, {38, 46, 32, 2}, {34, 42, 30, 6}}}, {{{0.55, 0.45, 0.70}, {0.18, 0.60, 0.78}, {-0.02, 0.70, 0.72}}}};
		// Finger and thumb.
		const Grip Pinch{{{{58, 62, 36, -5}, {52, 58, 34, -2}, {40, 48, 26, 0}, {38, 40, 18, 4}}}, {{{0.55, 0.52, 0.66}, {0.18, 0.80, 0.58}, {0.02, 0.92, 0.38}}}};
		const Grip Flat{{{{8, 8, 5, -8}, {6, 7, 5, -3}, {5, 7, 5, 2}, {6, 8, 5, 8}}}, {{{0.78, 0.58, 0.20}, {0.62, 0.76, 0.16}, {0.52, 0.84, 0.14}}}};
		const Grip Cup{{{{30, 24, 14, 5}, {28, 22, 14, 2}, {26, 22, 13, -1}, {26, 22, 13, -4}}}, {{{0.50, 0.68, 0.52}, {0.26, 0.86, 0.44}, {0.14, 0.92, 0.36}}}};

		// ---- Between moments ----
		struct Key
		{
			double T;
			Hand H;
		};
		// A hand's way through its moments: no stop at one it only passes, none past one it rests at.
		Hand Through(const std::vector<Key>& Keys, double T)
		{
			if (T <= Keys.front().T)
			{
				return Keys.front().H;
			}
			if (T >= Keys.back().T)
			{
				return Keys.back().H;
			}
			size_t I = 0;
			while (I + 2 < Keys.size() && Keys[I + 1].T <= T)
			{
				++I;
			}
			const Key& A = Keys[I];
			const Key& B = Keys[I + 1];
			const double Long = std::max(B.T - A.T, 1e-6), S = (T - A.T) / Long, E = S * S * (3.0 - 2.0 * S);
			const auto Speed = [&Keys](size_t K) -> Vec3
			{
				if (K == 0 || K + 1 >= Keys.size())
				{
					return {};
				}
				const Vec3 In = Keys[K].H.At - Keys[K - 1].H.At, Out = Keys[K + 1].H.At - Keys[K].H.At;
				if (In.Length() < 0.004 || Out.Length() < 0.004)
				{
					return {};
				}
				return (Keys[K + 1].H.At - Keys[K - 1].H.At) * (0.8 / std::max(Keys[K + 1].T - Keys[K - 1].T, 1e-6));
			};
			const Vec3 VA = Speed(I) * Long, VB = Speed(I + 1) * Long;
			const double S2 = S * S, S3 = S2 * S;
			Hand H;
			H.At = A.H.At * (2.0 * S3 - 3.0 * S2 + 1.0) + VA * (S3 - 2.0 * S2 + S) + B.H.At * (3.0 * S2 - 2.0 * S3) + VB * (S3 - S2);
			const Turn By = Turn::Facing(A.H.Fingers, A.H.Palm).Toward(Turn::Facing(B.H.Fingers, B.H.Palm), E);
			H.Fingers = By * Vec3{0.0, 1.0, 0.0};
			H.Palm = By * Vec3{0.0, 0.0, 1.0};
			H.Elbow = A.H.Elbow.Lerp(B.H.Elbow, E);
			H.Close = A.H.Close.Toward(B.H.Close, E);
			return H;
		}

		// ---- One performance ----
		class Work
		{
		public:
			Work(double InT, double InWhole, const Stage& InOn) : T(InT), Whole(InWhole), On(InOn), Rigs(*InOn.Body), Palm(InOn.Body->HandLength() / 0.128)
			{
				// (Never quite still; less so when hurt.)
				const double Shake = 0.0011 + 0.0030 * On.Hurt;
				Sway = Vec3{std::sin(T * 2.1) + 0.5 * std::sin(T * 11.3 + 1.0), std::sin(T * 1.7 + 2.0) + 0.6 * std::sin(T * 12.7), std::sin(T * 1.3 + 4.0)} * Shake;
				// The rules may give it another length: its beginning and end keep their own pace.
				Out.WeaponDown = std::min(Ease(0.0, 0.32, T), Ease(0.0, 0.32, Whole - T));
			}

			Scene Bandage();
			Scene Kit();
			Scene Syringe();
			Scene Pills();
			Scene Revive();
			Scene Take();

		private:
			// Before the eye -> the rig's own space.
			Vec3 At(const Vec3& P) const { return On.Eye * (P * On.Size); }
			Vec3 Way(const Vec3& V) const { return On.Eye.By * V; }
			Hand Rigged(const Vec3& P, const Vec3& Fingers, const Vec3& PalmTo, const Vec3& Elbow, const Grip& G) const
			{
				return {At(P), Way(Fingers), Way(PalmTo), Way(Elbow), G};
			}
			Hand Below(int Side) const
			{
				const double S = Side == Rig::Left ? -1.0 : 1.0;
				return Rigged({S * 0.17, -0.47, -0.16}, {S * -0.25, 0.25, -0.94}, {S * -0.8, -0.55, 0.0}, {S * 0.7, -1.0, 0.2}, Loose);
			}
			// The left forearm held up across the chest, the back of it to the eye.
			Hand Offered(double Up = 0.0) const
			{
				Hand H = Rigged(Vec3{0.080, -0.052 + Up, -0.405} + Sway, {0.88, 0.24, -0.41}, {0.12, -0.80, -0.58}, {-0.85, -0.55, 0.25}, Half);
				return H;
			}
			void Left(const Hand& H) { Out.Arms[Rig::Left] = Rigs.Reach(Rig::Left, On.Shoulder[0], H); }
			void Right(const Hand& H) { Out.Arms[Rig::Right] = Rigs.Reach(Rig::Right, On.Shoulder[1], H); }
			void Hold(double L, double R)
			{
				const double Edge = std::min(Ease(0.0, 0.28, T), Ease(0.0, 0.28, Whole - T));
				Out.Held = {L * Edge, R * Edge};
			}

			// On the forearm: a point `U` along it (of its length) and `Angle` round it, `Off` from its skin.
			Vec3 Outward(double Angle) const { return Fore().By * Vec3{std::cos(Angle), 0.0, std::sin(Angle)}; }
			Vec3 OnArm(double U, double Angle, double Off) const
			{
				return Fore() * Vec3{0.0, U * Out.Arms[Rig::Left].ForearmLength, 0.0} + Outward(Angle) * (On.Thick * (1.0 + 0.55 * (WoundAlong - U)) + Off);
			}
			// The side of it that is to the eye, near the back of the hand.
			static constexpr double Face = -0.35;
			Vec3 Axis() const { return Fore().By * Vec3{0.0, 1.0, 0.0}; }
			const Place& Fore() const { return Out.Arms[Rig::Left].Forearm; }

			// The right hand holding the roll as it goes round, and the roll and the band between.
			Hand Winding(double U, double Slack = 0.0);
			// The right hand flat on the dressing.
			Hand Pressing(double Hard) const;
			// Where the roll is in a right hand that carries it.
			Vec3 InFingers(const Hand& H) const { return H.At + (H.Fingers * 0.104 + H.Palm * 0.043 + Cross(H.Fingers, H.Palm) * 0.020) * Palm; }

			double T;
			double Whole;
			const Stage& On;
			const Rig& Rigs;
			double Palm;
			Vec3 Sway;
			Scene Out;
		};

		Hand Work::Winding(double U, double Slack)
		{
			const double Full = 0.0212, Small = 0.0135;
			const double R = Math::Lerp(Full, Small, U), Round = Wrap::Round(U), Along = Wrap::Along(U);
			const double Lift = 0.0014 + 0.0011 * Wrap::Turns * U;
			const Vec3 Skin = OnArm(Along, Round, Lift), O = Outward(Round), Ahead = Outward(Round + Math::Pi * 0.5);
			const double Free = 0.050 + 0.012 * std::sin(Round * 2.0) + Slack;
			const Vec3 Middle = Skin + Ahead * Free + O * (R + 0.004);
			Out.Roll = {true, {Middle, Turn::About(Axis(), -Free / R - U * 60.0) * Turn::Facing(Axis(), O)}, R / Full};
			const Vec3 End = Middle - O * R, Band = End - Skin;
			Out.Strip = {true, {Skin, Turn::Facing(Band, Axis())}, 1.0};
			Out.StripLength = Band.Length();

			// How far over the top of the arm it has come toward the eye: the hand leans with it, and under
			// the arm it reaches through instead of turning over.
			const Vec3 Up = Way({0.0, 1.0, 0.0}), Back = Way({0.0, 0.0, 1.0}), A = Axis();
			const Vec3 Top = Square(Up, A), Near = Square(Back, A);
			const Vec3 From = (Middle - Fore() * Vec3{0.0, Along * Out.Arms[Rig::Left].ForearmLength, 0.0});
			const double Around = std::atan2(From.Dot(Near), From.Dot(Top));
			const double Lean = Math::Radians(78.0) * std::sin(Around) + Math::Radians(8.0);
			Hand H;
			H.Fingers = (Near * -std::cos(Lean) + Top * std::sin(Lean) - A * 0.22).Normalized();
			H.Palm = Square(Top * -std::cos(Lean) - Near * std::sin(Lean), H.Fingers);
			// (Out at the fingers' ends, and past the hand's edge: it has to turn as it is let out.)
			H.At = Middle - H.Fingers * (0.104 * Palm) - H.Palm * ((0.022 + R) * Palm) + A * (0.020 * Palm);
			H.Elbow = Way({0.75, -0.8, 0.35});
			H.Close = OnRoll.Toward(Fist, 0.35 * U);
			return H;
		}

		Hand Work::Pressing(double Hard) const
		{
			const double Round = Face;
			const Vec3 O = Outward(Round), Skin = OnArm(WoundAlong, Round, 0.017 - 0.006 * Hard);
			Hand H;
			H.Palm = -O;
			H.Fingers = Square(Way({-0.72, 0.05, -0.62}), O);
			H.At = Skin - H.Fingers * (0.095 * Palm) + O * 0.012;
			H.Elbow = Way({0.8, -0.7, 0.3});
			H.Close = Flat.Toward(Cup, 0.5);
			return H;
		}

		Scene Work::Bandage()
		{
			constexpr double Up = 0.52, First = 0.72, Last = 3.12, Tug = 3.28, Press = 3.46, Off = 3.66;
			const double U = Math::Clamp((T - First) / (Last - First), 0.0, 1.0);
			// (The arm gives a little with every turn.)
			const double Pull = Hump(First, First + 0.2, Last - 0.1, Last + 0.1, T);
			const double Beat = std::sin(Wrap::Round(U));
			Hand Arm = Offered(0.004 * Beat * Pull);
			const Hand Raised = Through({{0.06, Below(Rig::Left)}, {Up, Arm}, {Off - 0.02, Arm}, {Whole - 0.02, Below(Rig::Left)}}, T);
			Left(Raised);

			Out.Stain = 1.0;
			const bool bRoll = T < Tug + 0.05;
			const Hand Begin = Winding(0.0), End = Winding(1.0), Torn = Winding(1.0, 0.055);
			if (T < First)
			{
				Hand Low = Below(Rig::Right);
				Low.Close = OnRoll;
				const Hand H = Through({{0.10, Low}, {First - 0.06, Begin}, {First, Begin}}, T);
				Right(H);
				// (The roll is in the hand; its end is not on the arm yet.)
				const Vec3 F = H.Fingers, P = H.Palm;
				Out.Roll.At.At = InFingers(H);
				Out.Roll.At.By = Turn::Facing(Cross(P, F), P);
				Out.Roll.Size = 1.0;
				Out.Strip.bSeen = T > First - 0.14;
				const Vec3 Skin = OnArm(Wrap::Along(0.0), Wrap::Round(0.0), 0.0014), Band = Out.Roll.At.At - Skin;
				Out.Strip.At = {Skin, Turn::Facing(Band, Axis())};
				Out.StripLength = std::max(0.01, Band.Length() - 0.018);
			}
			else if (T < Last)
			{
				Right(Winding(U));
			}
			else
			{
				Hand Low = Below(Rig::Right);
				const Hand Pat = Pressing(0.5 + 0.5 * std::sin((T - Press) * 26.0));
				Right(Through({{Last, End}, {Tug, Torn}, {Press, Pat}, {Off, Pat}, {Whole - 0.02, Low}}, T));
				const double Slack = 0.055 * Ease(Last, Tug, T);
				Winding(1.0, Slack);
				Out.Strip.bSeen = Out.Roll.bSeen = bRoll;
			}
			Out.Wrapped = U;
			Hold(1.0, 1.0);
			Out.Nod = {-2.2 * Hump(0.2, 0.7, Off, Whole, T) + 0.35 * Beat * Pull, 0.5 * Pull, 0.8 * Hump(0.3, 0.9, Off, Whole, T)};
			return Out;
		}

		Scene Work::Kit()
		{
			constexpr double Laid = 0.55, Snap = 0.80, Open = 1.02, InBag = 1.20, Wrist = 1.50, Slid = 1.92, Rod = 2.10, Wound = 2.86, Locked = 2.98;
			constexpr double Again = 3.22, First = 3.56, Last = 5.16, Press = 5.36, Off = 5.58;
			constexpr double Round = 0.75;   // (three turns of the four)
			const double U = Math::Clamp((T - First) / (Last - First), 0.0, 1.0) * Round;
			const double Pull = Hump(First, First + 0.2, Last - 0.1, Last + 0.1, T), Beat = std::sin(Wrap::Round(U));
			const double Turned = Math::Clamp((T - Rod) / (Wound - Rod), 0.0, 1.0);
			const double Tight = Hump(Rod, Wound, Off, Whole, T);
			const Hand Arm = Offered(0.022 + 0.004 * Beat * Pull - 0.004 * Tight);
			Hand Clenched = Arm;
			Clenched.Close = Half.Toward(Fist, Tight);
			Left(Through({{0.12, Below(Rig::Left)}, {0.62, Arm}, {Rod, Arm}, {Wound, Clenched}, {Off, Clenched}, {Whole - 0.02, Below(Rig::Left)}}, T));

			// The pouch is laid on the lap, its flap toward the eye.
			const Vec3 Lap{0.200, -0.190, -0.400};
			const double Sunk = 0.26 * (1.0 - Ease(0.12, Laid, T)) + 0.26 * Ease(Off, Whole - 0.05, T);
			const Turn Lies = Turn::Facing({0.10, 0.60, -0.79}, {-0.16, 0.79, 0.58});
			Out.Pouch = {true, {At(Lap - Vec3{0.0, Sunk, 0.0}), On.Eye.By * Lies}, 1.0};
			Out.Flap = Math::Radians(158.0) * Ease(Snap, Open, T);
			const auto InPouch = [&](const Vec3& P) { return Out.Pouch.At * P; };
			const auto Bag = [&](const Vec3& P, const Vec3& F, const Vec3& To, const Grip& G)
			{
				Hand H;
				H.At = InPouch(P);
				H.Fingers = Out.Pouch.At.By * F;
				H.Palm = Out.Pouch.At.By * To;
				H.Elbow = Way({0.8, -0.7, 0.4});
				H.Close = G;
				return H;
			};
			const Hand Carry = Bag({0.110, -0.050, 0.020}, {-0.35, 0.80, -0.25}, {-0.85, -0.35, 0.10}, OnBottle);
			const Hand AtSnap = Bag({0.070, -0.060, 0.090}, {-0.62, 0.70, -0.36}, {-0.35, -0.10, -0.92}, Pinch);
			const Hand Lifted = Bag({0.085, 0.060, 0.110}, {-0.55, 0.80, -0.10}, {-0.30, -0.10, -0.92}, Pinch);
			const Hand Inside = Bag({0.055, 0.170, 0.050}, {-0.40, -0.88, -0.20}, {-0.75, 0.30, -0.55}, Pinch);

			// The strap goes over the hand, up the forearm and is turned tight.
			const double Length = Out.Arms[Rig::Left].ForearmLength;
			const double Now_ = Math::Lerp(1.42, StrapAlong, Ease(Wrist, Slid, T));
			Out.bStrap = T > Wrist - 0.05;
			// (Past the wrist it goes along the hand.)
			const Rig::Arm& L = Out.Arms[Rig::Left];
			Out.StrapOff = Axis() * ((std::min(Now_, 1.0) - StrapAlong) * Length) + L.Hand.By * Vec3{0.0, 1.0, 0.0} * (std::max(0.0, Now_ - 1.0) * Length);
			const auto OnStrap = [&](double AlongIt)
			{
				Hand H;
				const Vec3 O = Outward(Face);
				H.Fingers = Square(Way({-0.50, 0.10, -0.85}), O);
				H.Palm = Square(-O + H.Fingers * 0.2, H.Fingers);
				H.At = OnArm(AlongIt, Face, 0.020) - H.Fingers * (0.122 * Palm) - H.Palm * 0.026;
				H.Elbow = Way({0.85, -0.6, 0.35});
				H.Close = Pinch;
				return H;
			};
			// Round and round with the rod between finger and thumb, regripped at each half.
			Out.RodTurn = Turned * Math::Tau * 2.0;
			const auto OnRod = [&]()
			{
				Hand H = OnStrap(StrapAlong);
				const Vec3 O = Outward(Face), A = Axis(), S = Cross(O, A);
				const double Swing = Out.RodTurn + 0.4;
				H.At = H.At + (S * std::cos(Swing) + A * std::sin(Swing)) * 0.030 + O * (0.012 + 0.010 * std::max(0.0, std::sin(Swing * 2.0)));
				H.Fingers = (H.Fingers + S * (0.35 * std::cos(Swing)) + A * (0.35 * std::sin(Swing))).Normalized();
				H.Palm = Square(H.Palm, H.Fingers);
				return H;
			};
			Out.Stain = 1.0;
			const Hand AtWrist = OnStrap(1.10), AtPlace = OnStrap(StrapAlong);
			Hand Low = Below(Rig::Right);
			if (T < Rod)
			{
				const Hand Sliding = OnStrap(std::min(Now_, 1.10));
				Hand H = Through({{0.0, Carry}, {Laid, Carry}, {Snap, AtSnap}, {Open, Lifted}, {InBag, Inside}, {Wrist, AtWrist}, {Slid, AtPlace}, {Rod, OnRod()}}, T);
				if (T > Wrist && T < Slid)
				{
					H = Sliding;
				}
				Right(H);
			}
			else if (T < Wound)
			{
				Right(OnRod());
			}
			else
			{
				Hand Take = Inside;
				Take.Close = OnRoll;
				const Hand Begin = Winding(0.0), End = Winding(Round), Torn = Winding(Round, 0.05);
				const Hand Now = Winding(U, 0.05 * Ease(Last, Last + 0.12, T));
				if (T < First)
				{
					const Hand H = Through({{Wound, OnRod()}, {Locked, AtPlace}, {Again, Take}, {First - 0.04, Begin}, {First, Begin}}, T);
					Right(H);
					Out.Roll.bSeen = T > Again;
					Out.Roll.At.At = InFingers(H);
					Out.Roll.At.By = Turn::Facing(Cross(H.Palm, H.Fingers), H.Palm);
					Out.Roll.Size = 1.0;
					Out.Strip.bSeen = false;
				}
				else if (T < Last)
				{
					Right(Now);
				}
				else
				{
					const Hand Pat = Pressing(0.5 + 0.5 * std::sin((T - Press) * 24.0));
					Right(Through({{Last, End}, {Last + 0.12, Torn}, {Press, Pat}, {Off, Pat}, {Whole - 0.02, Low}}, T));
					Out.Roll.bSeen = Out.Strip.bSeen = T < Last + 0.15;
				}
				Out.bPad = T > First - 0.10;
			}
			Out.Wrapped = U;
			Hold(1.0, 1.0);
			const double Look = Hump(0.2, 0.6, 1.2, 1.6, T) + Hump(2.95, 3.15, 3.3, 3.6, T);
			Out.Nod = {-2.0 * Hump(0.2, 0.7, Off, Whole, T) - 1.6 * Look - 0.8 * Tight + 0.35 * Beat * Pull, 1.4 * Look, 0.9 * Hump(0.4, 1.0, Off, Whole, T)};
			return Out;
		}

		Scene Work::Syringe()
		{
			// (The cap goes, the needle goes in and the plunger down when they are heard to.)
			constexpr double Up = 0.40, Uncap = 0.52, Gone = 0.72, Offer = 1.05, Over = 1.22, In = 1.42, Push = 1.62, Empty = 4.00, OutAt = 4.12, Clear = 4.36;
			// Where the barrel's middle is held, over the end the needle comes out of.
			constexpr double Held = 0.040, Nose = 0.0585;
			const Vec3 Before{0.045, -0.040, -0.400};

			// The left hand draws the cap down and away, then the forearm is offered.
			const Vec3 CapAt = Before + Vec3{0.0, -Held - 0.068, 0.0};
			Hand OnCap = Rigged(CapAt + Vec3{-0.082, -0.052, 0.036}, {0.80, 0.42, -0.42}, {0.40, -0.10, -0.90}, {-0.8, -0.7, 0.2}, Pinch);
			Hand Away = Rigged(CapAt + Vec3{-0.150, -0.150, 0.040}, {0.72, 0.30, -0.62}, {0.40, -0.45, -0.80}, {-0.8, -0.7, 0.2}, Pinch);
			const Hand Arm = Offered(-0.034 - 0.006 * Hump(In - 0.02, In + 0.06, In + 0.08, In + 0.30, T));
			Hand Tight = Arm;
			Tight.Close = Fist;
			Left(Through({{0.08, Below(Rig::Left)}, {Up, OnCap}, {Uncap, OnCap}, {Gone, Away}, {Offer, Arm}, {In, Tight}, {Empty, Tight}, {OutAt, Arm}, {Clear + 0.06, Arm}, {Whole - 0.04, Below(Rig::Left)}}, T));

			const auto Holding = [&](const Vec3& Barrel, const Vec3& UpWay, const Vec3& Ahead, const Grip& G)
			{
				// (`UpWay`: from the needle to the thumb.)
				Hand H;
				H.Fingers = Square(Ahead, UpWay);
				H.Palm = Cross(UpWay, H.Fingers);
				H.At = Barrel - H.Fingers * (0.082 * Palm) - H.Palm * (0.0300 * Palm);
				H.Elbow = Way({0.85, -0.65, 0.3});
				H.Close = G;
				return H;
			};
			const Vec3 O = Outward(Face), Skin = OnArm(WoundAlong - 0.07, Face, 0.0);
			const Vec3 AheadIn = Way({-0.62, 0.20, -0.75});
			const Hand Shown = Holding(At(Before), Way({0.02, 0.99, 0.10}), Way({-0.57, 0.05, -0.82}), OnBarrel);
			const Hand Ready = Holding(Skin + O * (Nose + Held + 0.040), O, AheadIn, Pushing);
			const double Pressed = 0.0010 * std::sin(T * 37.0) * Hump(Push, Push + 0.3, Empty - 0.2, Empty, T);
			Hand Into = Holding(Skin + O * (Nose + Held + 0.001 + Pressed), O, AheadIn, Pushing);
			Hand Low = Below(Rig::Right);
			Low.Close = OnBarrel;
			const Hand H = Through({{0.06, Low}, {Up, Shown}, {Gone, Shown}, {Over, Ready}, {In - 0.09, Ready}, {In, Into}, {OutAt, Into}, {Clear, Ready}, {Whole - 0.04, Low}}, T);
			Right(H);
			const Vec3 UpNow = Cross(H.Fingers, H.Palm);
			const Vec3 Barrel = H.At + H.Fingers * (0.082 * Palm) + H.Palm * (0.0300 * Palm);
			Out.Injector = {true, {Barrel - UpNow * Held, Turn::Facing(UpNow, H.Palm)}, 1.0};
			Out.Pushed = Ease(Push, Empty, T) * 0.85 + 0.15 * Math::Clamp((T - Push) / (Empty - Push), 0.0, 1.0);

			// The cap: on it, in the other hand, let fall.
			const double Dropped = Gone + 0.10;
			if (T < Uncap)
			{
				Out.Cap = {true, Out.Injector.At, 1.0};
			}
			else if (T < Dropped + 0.5)
			{
				const Hand WasOn = OnCap;
				const Place InHand = Place{WasOn.At, Turn::Facing(WasOn.Fingers, WasOn.Palm)}.Inverse() * Place{At(Before) - Way({0.02, 0.99, 0.10}) * Held, Turn::Facing(Way({0.02, 0.99, 0.10}), Shown.Palm)};
				const double Fell = std::max(0.0, T - Dropped);
				Place P = Out.Arms[Rig::Left].Hand * InHand;
				if (Fell > 0.0)
				{
					P.At = P.At + Vec3{0.0, -4.9 * Fell * Fell, 0.0};
				}
				Out.Cap = {true, P, 1.0};
			}
			Out.Stain = 1.0;
			Hold(1.0, 1.0);
			const double Sting = Hump(In - 0.02, In + 0.05, In + 0.08, In + 0.45, T);
			Out.Nod = {-1.8 * Hump(0.2, 0.7, Clear, Whole, T) - 1.6 * Sting, 0.0, 0.8 * Hump(0.9, 1.3, Clear, Whole, T) + 1.2 * Sting};
			return Out;
		}

		Scene Work::Pills()
		{
			constexpr double Up = 0.26, Twist = 0.42, Lifted = 0.60, Under = 0.76, Tip = 0.90, Mouth = 1.20, Gone = 1.42;
			constexpr double BottleLow = 0.017;   // (held by its foot: the cap stands clear of the hand)
			const double Rattle = Hump(0.02, 0.08, 0.34, 0.42, T);
			const Vec3 Show = Vec3{0.050, -0.045, -0.395} + Vec3{0.006 * std::sin(T * 52.0), 0.010 * std::sin(T * 47.0), 0.0} * Rattle;
			const auto Holding = [&](const Vec3& Middle, const Vec3& UpWay, const Vec3& Ahead)
			{
				Hand H;
				H.Fingers = Square(Way(Ahead), Way(UpWay));
				H.Palm = Cross(Way(UpWay), H.Fingers);
				H.At = At(Middle) - Way(UpWay) * BottleLow - H.Fingers * (0.084 * Palm) - H.Palm * (0.0415 * Palm);
				H.Elbow = Way({0.85, -0.7, 0.3});
				H.Close = OnBottle;
				return H;
			};
			const Hand Shown = Holding(Show, {0.02, 0.99, 0.12}, {-0.50, 0.05, -0.86});
			const Hand Over = Holding({0.030, -0.040, -0.385}, {-0.84, -0.38, 0.38}, {-0.40, 0.10, -0.90});
			Hand Low = Below(Rig::Right);
			Low.Close = OnBottle;
			const Hand R = Through({{0.0, Low}, {Up, Shown}, {Lifted, Shown}, {Under, Over}, {Tip + 0.06, Over}, {1.34, Low}, {Whole, Low}}, T);
			Right(R);
			const Vec3 UpNow = Cross(R.Fingers, R.Palm);
			Out.Bottle = {true, {R.At + UpNow * BottleLow + R.Fingers * (0.084 * Palm) + R.Palm * (0.0415 * Palm), Turn::Facing(UpNow, R.Palm)}, 1.0};

			// The other hand unscrews the cap, is held under for the tablets, and takes them to the mouth.
			const double Unscrewed = 1.9 * Ease(Twist - 0.06, Lifted - 0.06, T);
			const Vec3 LidAt = Vec3{0.050, -0.045, -0.395} + Vec3{0.002, 0.043, 0.005};
			const auto OnLid = [&](double Rise, double Turned)
			{
				const Vec3 F = Vec3{0.80, -0.20 - 0.10 * Turned, -0.56 + 0.30 * Turned}.Normalized(), P = Square({0.10, -0.72, -0.62}, F);
				return Rigged(LidAt + Vec3{0.0, Rise, 0.0} - F * 0.100 - P * 0.052, F, P, {-0.75, -0.9, 0.2}, Pinch);
			};
			const Hand Hollow = Rigged(Vec3{-0.078, -0.122, -0.345} + Sway, {0.80, 0.16, -0.58}, {0.10, 0.96, 0.26}, {-0.8, -0.7, 0.2}, Cup);
			Hand ToMouth = Rigged({-0.085, -0.165, -0.115}, {0.78, 0.60, -0.10}, {0.10, 0.10, 0.98}, {-0.9, -0.8, 0.1}, Cup);
			Left(Through({{0.0, Below(Rig::Left)}, {Twist - 0.06, OnLid(0.0, 0.0)}, {Lifted - 0.06, OnLid(0.006, 1.0)}, {Lifted + 0.02, OnLid(0.030, 1.0)}, {Under, Hollow}, {Tip + 0.10, Hollow}, {Mouth, ToMouth}, {Gone, ToMouth}, {Whole - 0.12, Below(Rig::Left)}}, T));
			const Place Neck = Out.Bottle.At;
			if (T < Lifted - 0.06)
			{
				Out.Lid = {true, Neck * Place{{0.0, 0.006 * Unscrewed / 1.9, 0.0}, Turn::About({0.0, 1.0, 0.0}, Unscrewed)}, 1.0};
			}
			else if (T < Under + 0.02)
			{
				// (Kept in the fold of the hand that takes it.)
				const Hand Was = OnLid(0.006, 1.0);
				const Place Before{At(LidAt + Vec3{-0.002, -0.037, -0.005}), Turn::Facing(Way({0.02, 0.99, 0.12}), Shown.Palm)};
				Out.Lid = {true, Out.Arms[Rig::Left].Hand * (Place{Was.At, Turn::Facing(Was.Fingers, Was.Palm)}.Inverse() * Before), 1.0};
			}
			// Two capsules roll out into the palm.
			for (size_t K = 0; K < 2; ++K)
			{
				const double From = Tip - 0.08 + 0.07 * static_cast<double>(K), Fall = 0.11;
				if (T < From || T > Mouth + 0.02)
				{
					continue;
				}
				const Place InPalm{Vec3{0.010 - 0.019 * static_cast<double>(K), 0.078 + 0.008 * static_cast<double>(K), 0.0215}, Turn::About({0.0, 0.0, 1.0}, 0.6 + 1.3 * static_cast<double>(K))};
				const Place Rest = Out.Arms[Rig::Left].Hand * InPalm;
				const double S = Math::Clamp((T - From) / Fall, 0.0, 1.0);
				const Vec3 Mouth_ = Neck * Vec3{0.0, 0.040, 0.0};
				Place P;
				P.At = Mouth_.Lerp(Rest.At, S) + Way({0.0, 0.020 * S * (1.0 - S), 0.0});
				P.By = (Turn::About(Way({1.0, 0.3, 0.0}), (1.0 - S) * 5.0) * Rest.By);
				Out.Pill[K] = {true, P, 1.0};
			}
			Hold(1.0, 1.0);
			Out.Nod = {-1.4 * Hump(0.1, 0.5, 0.95, 1.15, T) + 6.0 * Hump(Mouth - 0.05, Mouth + 0.16, Gone, Whole - 0.05, T), 0.0, 0.0};
			return Out;
		}

		Scene Work::Revive()
		{
			// Both hands on the mate's wound: pressing, then drawing the bandage tight over it, and again.
			const double In = Ease(0.0, 0.45, T), OutBy = Ease(0.0, 0.30, Whole - T);
			const double Phase = std::fmod(T, 1.6) / 1.6;
			const double Weigh = 0.5 + 0.5 * std::sin(T * Math::Tau * 1.6);
			const double Draw = Hump(0.45, 0.62, 0.80, 0.98, Phase);
			const Vec3 To = On.Thing.Normalized() * std::min(On.Thing.Length(), On.Reach);
			const Vec3 Side = Square({1.0, 0.0, 0.0}, To.Normalized());
			const auto On_ = [&](double S, const Vec3& Off, const Grip& G)
			{
				Hand H = Rigged(To + Off + Sway * 2.0, (To.Normalized() * 0.55 + Side * (-0.50 * S) + Vec3{0.0, 0.15, -0.45}).Normalized(), {0.0, -0.92, -0.38}, {S * 0.45, -1.0, 0.30}, G);
				return H;
			};
			const Hand L = On_(-1.0, Side * -0.055 + Vec3{0.0, 0.105 - 0.018 * Weigh * (1.0 - Draw), 0.055}, Flat.Toward(Cup, 0.4));
			const Hand Press = On_(1.0, Side * 0.045 + Vec3{0.0, 0.125 - 0.020 * Weigh, 0.050}, Flat.Toward(Cup, 0.5));
			const Hand Pull = On_(1.0, Side * 0.150 + Vec3{0.0, 0.205, 0.110}, OnRoll);
			Hand R = Press;
			R.At = Press.At.Lerp(Pull.At, Draw);
			R.Close = Press.Close.Toward(Pull.Close, Ease(0.0, 0.3, Draw));
			R.Close = R.Close.Toward(OnRoll, 0.6);
			Left(Through({{0.0, Below(Rig::Left)}, {0.45, L}, {Whole - 0.30, L}, {Whole, Below(Rig::Left)}}, T));
			const Hand Holds = Through({{0.0, Below(Rig::Right)}, {0.50, R}, {Whole - 0.30, R}, {Whole, Below(Rig::Right)}}, T);
			Right(Holds);
			// The roll in the right hand, and the band drawn off it from under the left.
			if (T > 0.30 && Whole - T > 0.20)
			{
				Out.Roll = {true, {InFingers(Holds), Turn::Facing(Cross(Holds.Palm, Holds.Fingers), Holds.Palm)}, 1.0};
				const Vec3 Under = At(To + Vec3{0.0, 0.050, 0.030}), Band = Out.Roll.At.At - Under;
				Out.Strip.bSeen = T > 0.55;
				Out.Strip.At = {Under, Turn::Facing(Band, Way(Side))};
				Out.StripLength = std::max(0.01, Band.Length() - 0.018);
			}
			Out.Held = {In * OutBy, In * OutBy};
			Out.Nod = {-1.2 * Weigh * In * OutBy, 0.0, 0.6 * std::sin(T * 1.9) * In * OutBy};
			return Out;
		}

		Scene Work::Take()
		{
			constexpr double There = 0.21, Got = 0.27;
			const double Far = std::min(On.Thing.Length(), 0.66);
			const Vec3 To = On.Thing.Normalized() * Far;
			const Vec3 Ahead = (To.Normalized() * 0.8 + Vec3{0.10, 0.10, -0.35}).Normalized();
			Hand Open = Rigged(To - Ahead * 0.09 + Vec3{-0.02, 0.05, 0.0}, Ahead, {0.25, -0.90, -0.30}, {-0.8, -0.5, 0.2}, Loose);
			Hand Shut = Open;
			Shut.Close = Half;
			Left(Through({{0.0, Below(Rig::Left)}, {There, Open}, {Got, Shut}, {Whole, Below(Rig::Left)}}, T));
			Right(Below(Rig::Right));
			// (Out of the way only as far as a hand needs.)
			Out.WeaponDown = Hump(0.0, 0.14, Whole - 0.18, Whole, T);
			Hold(1.0, 0.0);
			Out.Nod = {-1.5 * Hump(0.0, There, Got, Whole, T), 0.0, -0.8 * Hump(0.0, There, Got, Whole, T)};
			return Out;
		}
	}

	double Wrap::Along(double U)
	{
		const double S = Math::Clamp((U - 0.10) / 0.85, 0.0, 1.0);
		return Math::Lerp(From, To, S * S * (3.0 - 2.0 * S) * 0.5 + U * 0.5);
	}

	Act ActOf(const std::string& Kind)
	{
		return Kind == "bandage" ? Act::Bandage : Kind == "kit" ? Act::Kit : Kind == "syringe" ? Act::Syringe : Kind == "pills" ? Act::Pills : Act::None;
	}

	double TimeOf(Act A)
	{
		switch (A)
		{
		case Act::Bandage: return Loadout::UseTime("bandage");
		case Act::Kit: return Loadout::UseTime("kit");
		case Act::Syringe: return Loadout::UseTime("syringe");
		case Act::Pills: return Loadout::UseTime("pills");
		case Act::Revive: return 5.0;
		case Act::Take: return 0.52;
		default: return 0.0;
		}
	}

	namespace
	{
		// The player's shoulders before the eye.
		const std::array<Vec3, 2> OwnShoulders{Vec3{-0.185, -0.215, 0.005}, Vec3{0.185, -0.215, 0.005}};
		// How much further forward they are while he bends over a mate.
		const Vec3 OverHim{0.0, -0.02, -0.22};
		const Turn FacesUs = Turn::About({0.0, 1.0, 0.0}, Math::Pi);
	}

	Stage OwnArms(const Rig& Body)
	{
		Stage S;
		S.Body = &Body;
		S.Eye = {{}, FacesUs};
		// (The moves are written for an arm of 58 cm.)
		S.Size = Body.ArmLength() / 0.581;
		for (size_t I = 0; I < 2; ++I)
		{
			S.Shoulder[I] = S.Eye * (OwnShoulders[I] * S.Size);
		}
		S.Thick = 0.048 * Body.ForearmLength() / 0.295;
		return S;
	}

	Stage OwnArmsOver(const Rig& Body)
	{
		Stage S = OwnArms(Body);
		for (size_t I = 0; I < 2; ++I)
		{
			S.Shoulder[I] = S.Eye * ((OwnShoulders[I] + OverHim) * S.Size);
		}
		S.Reach = 0.76;
		return S;
	}

	Stage Seen(const Rig& Body, const Vec3& LeftShoulder, const Vec3& RightShoulder)
	{
		Stage S;
		S.Body = &Body;
		S.Size = Body.ArmLength() / 0.581;
		S.Shoulder = {LeftShoulder, RightShoulder};
		const Vec3 Mid = (LeftShoulder + RightShoulder) * 0.5, Own = (OwnShoulders[0] + OwnShoulders[1]) * 0.5;
		// (Lower than before the eye: he looks down at it.)
		S.Eye = {Mid - FacesUs * ((Own + Vec3{0.0, 0.085, 0.0}) * S.Size), FacesUs};
		S.Thick = 0.053 * Body.ForearmLength() / 0.206;
		return S;
	}

	Scene Perform(Act A, double T, double Whole, const Stage& On)
	{
		if (!On.Body || !On.Body->IsReady() || A == Act::None)
		{
			return {};
		}
		// The moves are timed for the rules' own lengths: another one stretches them.
		const double Own = TimeOf(A);
		const double Now = Math::Clamp(Whole > 0.0 && A != Act::Revive ? T * Own / Whole : T, 0.0, A == Act::Revive ? Whole : Own);
		Work W(Now, A == Act::Revive ? Whole : Own, On);
		switch (A)
		{
		case Act::Bandage: return W.Bandage();
		case Act::Kit: return W.Kit();
		case Act::Syringe: return W.Syringe();
		case Act::Pills: return W.Pills();
		case Act::Revive: return W.Revive();
		case Act::Take: return W.Take();
		default: return {};
		}
	}

	const std::vector<Cue>& Cues(Act A)
	{
		static const std::vector<Cue> None;
		static const std::vector<Cue> Bandage{{0.12, "med_cloth"}, {0.70, "med_wrap_1"}, {1.30, "med_wrap_2"}, {1.90, "med_wrap_3"}, {2.50, "med_wrap_1"}, {3.18, "med_tear"}, {3.46, "med_press"}, {3.70, "med_cloth"}};
		static const std::vector<Cue> Kit{{0.10, "med_cloth"}, {0.48, "med_set_down"}, {0.80, "med_snap"}, {1.12, "med_rummage"}, {1.52, "med_strap"}, {2.12, "med_rod"}, {2.50, "med_rod"}, {2.92, "med_snap"},
			{3.16, "med_rummage"}, {3.54, "med_wrap_1"}, {4.08, "med_wrap_2"}, {4.62, "med_wrap_3"}, {5.20, "med_tear"}, {5.36, "med_press"}, {5.62, "med_cloth"}};
		static const std::vector<Cue> Syringe{{0.50, "syringe_cap"}, {1.42, "syringe_inject"}, {4.14, "med_cloth"}};
		static const std::vector<Cue> Pills{{0.05, "pills_shake"}, {1.22, "pills_swallow"}};
		static const std::vector<Cue> Revive{{0.10, "med_cloth"}, {0.55, "med_press"}, {1.15, "med_wrap_1"}, {2.15, "med_press"}, {2.75, "med_wrap_2"}, {3.75, "med_press"}, {4.35, "med_wrap_3"}};
		static const std::vector<Cue> Take{{0.16, "med_take"}};
		switch (A)
		{
		case Act::Bandage: return Bandage;
		case Act::Kit: return Kit;
		case Act::Syringe: return Syringe;
		case Act::Pills: return Pills;
		case Act::Revive: return Revive;
		case Act::Take: return Take;
		default: return None;
		}
	}
}
