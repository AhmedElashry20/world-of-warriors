#include "WowArms.h"
#include "WowDoor.h"

#include <algorithm>
#include <cmath>

namespace Wow::Arms
{

namespace
{
using Math::Clamp;
using Math::Lerp;
using Math::Pi;
using Math::Tau;

// ---- The numbers of the Godot view model (scenes/components/viewmodel.gd, recoil_feel.gd, weapon_bob.gd) ----
const Vec3 SprintAt{0.020, 0.062, -0.02};
const Vec3 SprintTurn{-0.10, 0.80, 0.40};
const Vec3 TacticalAt{0.0, -0.01, -0.03};
const Vec3 TacticalTurn{0.98, 0.10, -0.10};
const Vec3 PistolSprintAt{-0.03, 0.03, 0.05};
const Vec3 PistolSprintTurn{0.75, 0.25, 0.1};
const Vec3 WallAt{0.050, -0.110, 0.030};
const Vec3 WallTurn{0.78, 0.06, 0.24};
const Vec3 LowAt{0.03, -0.28, 0.08};
const Vec3 LowTurn{-0.95, 0.2, 0.4};
const Vec3 CrouchAt{-0.012, 0.012, 0.012};
const Vec3 CrouchTurn{0.0, 0.0, 0.07};
const Vec3 ProneAt{-0.02, 0.02, 0.02};
const Vec3 ProneTurn{0.03, 0.05, 0.13};
constexpr double WallMargin = 0.05;
constexpr double WallSpan = 0.3;
constexpr double MoveLag = 0.006;
constexpr double StrafeRoll = 0.028;
constexpr double SwayLag = 0.03;
constexpr double SwayMost = 0.12;
constexpr double Breath = 0.007;      // radians
constexpr double BreathRate = 0.25;   // a second
constexpr double RunSpeed = 4.6;
constexpr double BobSide = 0.018;
constexpr double BobDip = 0.014;
constexpr double BobRoll = 0.035;
constexpr double BobPitch = 0.012;
constexpr double BobYaw = 0.01;
constexpr double SprintGain = 1.15;
constexpr double SprintPump = 0.05;
constexpr double AimKeep = 0.12;
constexpr double CrawlStride = 0.7;
constexpr double HeatFull = 5.0;      // shots to a gun that climbs as it will
constexpr double HeatGain = 0.6;
constexpr double PumpTravel = 0.085;

// ---- Where the shoulders are (the eye's space), and the way an elbow falls of itself. ----
const Vec3 ShoulderAt[2] = {{-0.165, -0.235, 0.05}, {0.17, -0.235, 0.07}};
const Vec3 ElbowFalls[2] = {{-0.5, -0.8, 0.1}, {0.55, -0.75, 0.2}};
constexpr double ElbowMost = -0.235;    // no higher than this
constexpr double ShoulderGives = 0.12;  // metres it moves so the wrist need not break

// ---- What a hand is doing (a change of it is a move of its own). ----
enum Doing
{
	Holding = 1,
	Working,
	Throwing,
	Mending,
	Bare,
	Pushing,
};

double Smooth(double X)
{
	X = Clamp(X, 0.0, 1.0);
	return X * X * X * (X * (X * 6.0 - 15.0) + 10.0);
}
double Part01(double T, double From, double To) { return Clamp((T - From) / std::max(To - From, 1e-6), 0.0, 1.0); }
double Toward(double From, double To, double Rate, double Dt) { return From + (To - From) * (1.0 - std::exp(-Rate * Dt)); }

Xf TurnedAt(const Xf& G, const Vec3& PivotEye, const Vec3& Euler)
{
	const Quat Q = Quat::Euler(Euler);
	return {(Q * G.R).Unit(), PivotEye + Q * (G.P - PivotEye)};
}

Fingers Mix(const Fingers& A, const Fingers& B, double T)
{
	Fingers Out;
	for (size_t I = 0; I < A.size(); ++I)
	{
		Out[I] = A[I].Slerp(B[I], T);
	}
	return Out;
}

Vec3 ReadVec(const Json::Value& V)
{
	return {V.At(0).Num(), V.At(1).Num(), V.At(2).Num()};
}
Quat ReadQuat(const Json::Value& V)
{
	return Quat{V.At(0).Num(), V.At(1).Num(), V.At(2).Num(), V.At(3).Num(1.0)}.Unit();
}

// A thing done to the weapon over time, as keys.
struct GunKey
{
	double T;
	Vec3 At;
	Vec3 Turn;
};
void Along(const GunKey* K, int N, double T, Vec3& At, Vec3& Turn)
{
	int I = 0;
	while (I + 1 < N && T > K[I + 1].T)
	{
		++I;
	}
	if (I + 1 >= N)
	{
		At = K[N - 1].At;
		Turn = K[N - 1].Turn;
		return;
	}
	const double S = Smooth(Part01(T, K[I].T, K[I + 1].T));
	At = K[I].At.Lerp(K[I + 1].At, S);
	Turn = K[I].Turn.Lerp(K[I + 1].Turn, S);
}

Motion::HandAt Along(const std::vector<Motion::HandKey>& K, double T, const Fingers& Open)
{
	size_t I = 0;
	while (I + 1 < K.size() && T > K[I + 1].T)
	{
		++I;
	}
	if (I + 1 >= K.size())
	{
		return K.back().At;
	}
	const Motion::HandKey& A = K[I];
	const Motion::HandKey& B = K[I + 1];
	const double Way = Part01(T, A.T, B.T);
	const double S = Smooth(Way);
	const double Middle = std::sin(Pi * Way);
	Motion::HandAt Out;
	Out.At = A.At.At.Lerp(B.At.At, S);
	Out.At.P += B.Bulge * Middle;
	Out.Bend = Mix(A.At.Bend, B.At.Bend, S);
	// A hand lets go before it goes and closes as it comes.
	if ((B.At.At.P - A.At.At.P).Length() > 0.08 || B.Bulge.Length() > 0.0)
	{
		Out.Bend = Mix(Out.Bend, Open, 0.75 * Middle);
	}
	return Out;
}

// ---- Each weapon's hold. ----
const Style Styles[] = {
	// key         right wrist at the hip      turned there            eye   shoulder            bolt        way    handle    way    magazine: way, tip         one hand  heavy
	{"carbine",    {0.152, -0.170, -0.285},    {0.030, 0.045, 0.050},   0.150, {0.0, 0.02, 0.38},  "",         0.0,   "handle", 0.062, {0.0, -0.985, -0.17}, 0.0,  false, 1.0},
	{"ak47",       {0.152, -0.191, -0.290},    {0.030, 0.045, 0.050},   0.165, {0.0, 0.02, 0.28},  "bolt",     0.075, "bolt",   0.075, {0.0, -0.88, -0.47},  0.55, false, 1.05},
	{"m14",        {0.146, -0.150, -0.270},    {0.030, 0.045, 0.040},    0.165, {0.0, -0.05, 0.30}, "bolt",     0.070, "bolt",   0.070, {0.0, -1.0, -0.05},   0.35, false, 1.15},
	{"m14_scope",  {0.146, -0.155, -0.270},    {0.030, 0.045, 0.040},    0.105, {0.0, -0.05, 0.30}, "bolt",     0.070, "bolt",   0.070, {0.0, -1.0, -0.05},   0.35, false, 1.25},
	{"m700_scope", {0.146, -0.150, -0.265},    {0.030, 0.045, 0.040},    0.105, {0.0, -0.07, 0.32}, "",         0.0,   "bolt",   0.078, {0.0, -1.0, 0.0},     0.0,  false, 1.35},
	{"mp5",        {0.146, -0.187, -0.300},    {0.030, 0.050, 0.050},    0.165, {0.0, 0.05, 0.25},  "bolt",     0.040, "handle", 0.065, {0.0, -0.90, -0.44},  0.0,  false, 0.85},
	{"mac10",      {0.132, -0.174, -0.345},    {0.040, 0.060, 0.060},    0.200, {0.0, 0.05, 0.20},  "bolt",     0.045, "bolt",   0.050, {0.0, -1.0, 0.0},     0.0,  false, 0.75},
	{"tec9",       {0.128, -0.150, -0.350},    {0.040, 0.060, 0.060},    0.300, {0.0, 0.05, 0.16},  "bolt",     0.050, "bolt",   0.050, {0.0, -1.0, 0.0},     0.0,  true,  0.8},
	{"lmg",        {0.160, -0.203, -0.265},    {0.025, 0.040, 0.040},     0.165, {0.0, 0.0, 0.36},   "",         0.0,   "",       0.0,   {-0.35, -0.94, 0.0},  0.0,  false, 1.5},
	{"shotgun",    {0.146, -0.155, -0.275},    {0.030, 0.045, 0.040},    0.200, {0.0, -0.05, 0.40}, "",         0.0,   "",       0.0,   {0.0, -1.0, 0.0},     0.0,  false, 1.1},
	{"m1911",      {0.136, -0.158, -0.350},    {0.060, 0.100, 0.050},     0.370, {0.0, -0.02, 0.10}, "slide",    0.033, "slide",  0.033, {0.0, -0.945, 0.33},  0.0,  true,  0.7},
};

const char* PropOf(int Grenade)
{
	return Grenade == 3 ? "flash" : (Grenade == 2 ? "smoke" : "frag");
}

} // namespace

const Style& StyleOf(const std::string& Key)
{
	for (const Style& S : Styles)
	{
		if (Key == S.Key)
		{
			return S;
		}
	}
	return Styles[0];
}

std::string KeyOf(const std::string& Model, const std::string& Category, bool bScope)
{
	static const std::map<std::string, std::string> Models = {{"carbine", "carbine"}, {"AK47", "ak47"}, {"M14", "m14"}, {"M700", "m700_scope"},
		{"MP5", "mp5"}, {"Mac10", "mac10"}, {"Tec9", "tec9"}, {"1911", "m1911"}, {"LMG", "lmg"}, {"Shotgun", "shotgun"}};
	const auto It = Models.find(Model);
	if (It != Models.end())
	{
		return It->second == "m14" && bScope ? "m14_scope" : It->second;
	}
	// The four built in name no model: their kind's own.
	return Category == "pistol" ? "m1911" : Category == "shotgun" ? "shotgun" : Category == "sniper" ? "m700_scope"
		: Category == "dmr" ? "m14_scope" : Category == "smg" ? "mp5" : Category == "lmg" ? "lmg" : "carbine";
}

// ---- What the import says ---------------------------------------------------------------

bool Rig::IsWhole() const
{
	for (const Arm& A : Arms)
	{
		if (A.Upper < 0 || A.Elbow < 0 || A.Hand < 0 || A.UpperLength <= 0.0 || A.ForeLength <= 0.0)
		{
			return false;
		}
	}
	return !Bones.empty();
}

const Thing* Book::Find(const std::string& Key) const
{
	const auto It = Things.find(Key);
	return It == Things.end() ? nullptr : &It->second;
}

const Grip* Book::GripOf(const std::string& Name) const
{
	const auto It = Grips.find(Name);
	return It == Grips.end() ? nullptr : &It->second;
}

bool Book::Read(const Json::Value& From, std::string* Error)
{
	const auto Fail = [Error](const std::string& Why)
	{
		if (Error)
		{
			*Error = Why;
		}
		return false;
	};
	Skeleton = Rig();
	Things.clear();
	Grips.clear();
	const Json::Value& Bones = From["arms"]["bones"];
	for (const Json::Value& B : Bones.L)
	{
		Bone New;
		New.Name = B["name"].Str();
		New.Parent = B["parent"].Int(-1);
		New.Rest = {Quat::Axes(ReadVec(B["x"]), ReadVec(B["y"]), ReadVec(B["z"])), ReadVec(B["at"])};
		if (New.Parent >= static_cast<int>(Skeleton.Bones.size()))
		{
			return Fail("a bone before its parent: " + New.Name);
		}
		New.Local = New.Parent >= 0 ? Skeleton.Bones[static_cast<size_t>(New.Parent)].Rest.Back() * New.Rest : New.Rest;
		Skeleton.Bones.push_back(New);
	}
	static const char* const FingerNames[Joints] = {"point1", "point2", "point3", "middle1", "middle2", "middle3", "ring1", "ring2", "ring3", "pink1", "pink2", "pink3", "thumb1", "thumb2", "thumb3"};
	for (int Side = 0; Side < 2; ++Side)
	{
		Rig::Arm& A = Skeleton.Arms[static_cast<size_t>(Side)];
		const auto Named = [this, Side](const char* What)
		{
			const std::string Begins = std::string(What) + (Side == Left ? "_L_" : "_R_");
			for (size_t I = 0; I < Skeleton.Bones.size(); ++I)
			{
				if (Skeleton.Bones[I].Name.rfind(Begins, 0) == 0)
				{
					return static_cast<int>(I);
				}
			}
			return -1;
		};
		A.Upper = Named("arm");
		A.Elbow = Named("elbow");
		A.Fore = Named("forearm");
		A.Hand = Named("hand");
		if (A.Upper < 0 || A.Elbow < 0 || A.Fore < 0 || A.Hand < 0)
		{
			return Fail("the arms have no such bones");
		}
		for (int J = 0; J < Joints; ++J)
		{
			A.Finger[static_cast<size_t>(J)] = Named(FingerNames[J]);
			if (A.Finger[static_cast<size_t>(J)] < 0)
			{
				return Fail(std::string("the arms have no finger ") + FingerNames[J]);
			}
		}
		const Xf& U = Skeleton.Bones[static_cast<size_t>(A.Upper)].Rest;
		const Xf& E = Skeleton.Bones[static_cast<size_t>(A.Elbow)].Rest;
		const Xf& H = Skeleton.Bones[static_cast<size_t>(A.Hand)].Rest;
		A.UpperLength = (E.P - U.P).Length();
		A.ForeLength = (H.P - E.P).Length();
		A.Back = (H.Back() * E.P).Normalized();
	}
	for (const auto& [Key, G] : From["guns"].O)
	{
		Thing& T = Things[Key];
		T.Key = Key;
		T.Muzzle = ReadVec(G["muzzle"]);
		T.Mag = ReadVec(G["mag"]);
		T.Eject = ReadVec(G["eject"]);
		T.Trigger = ReadVec(G["trigger"]);
		T.bSight = G.Has("sight");
		T.Sight = ReadVec(G["sight"]);
		for (const Json::Value& P : G["parts"].L)
		{
			T.Parts.push_back(P.Str());
			const Json::Value& Box = G[P.Str() + "_box"];
			const Vec3 Size = ReadVec(Box.At(1));
			T.Middle[P.Str()] = ReadVec(Box.At(0)) + Size * 0.5;
			T.Size[P.Str()] = Size;
		}
	}
	for (const auto& [Name, G] : From["grips"].O)
	{
		Grip& New = Grips[Name];
		New.Side = G["side"].Str() == "L" ? Left : Right;
		New.Hand = {ReadQuat(G["turn"]), ReadVec(G["at"])};
		for (int J = 0; J < Joints; ++J)
		{
			New.Bend[static_cast<size_t>(J)] = ReadQuat(G["fingers"].At(static_cast<size_t>(J)));
		}
	}
	for (const char* Needed : {"ease.l", "ease.r", "fist.l", "fist.r"})
	{
		if (!GripOf(Needed))
		{
			return Fail(std::string("no hand shape ") + Needed);
		}
	}
	return Skeleton.IsWhole() || Fail("the arms are not whole");
}

// ---- Springs ---------------------------------------------------------------------------

void Spring::Step(double Dt, double Stiff, double Damp, const Vec3& To)
{
	const int N = std::max(1, static_cast<int>(std::ceil(Dt * 240.0)));
	const double H = Dt / N;
	for (int I = 0; I < N; ++I)
	{
		Speed += ((To - At) * Stiff - Speed * Damp) * H;
		At += Speed * H;
	}
}

// ---- The motion ------------------------------------------------------------------------

void Motion::Reset()
{
	*this = Motion(*The);
}

Xf Motion::HipOf(const std::string& Key) const
{
	const Style& S = StyleOf(Key);
	const Grip* G = The->GripOf(Key + ".grip");
	const Quat R = Quat::Euler(S.HipTurn);
	return {R, S.Hip - R * (G ? G->Hand.P : Vec3())};
}

Xf Motion::AimOf(const std::string& Key) const
{
	const Thing* T = The->Find(Key);
	const Vec3 At = T ? (T->bSight ? T->Sight : Vec3{0.0, T->Muzzle.Y + 0.0235, 0.0}) : Vec3();
	// (A bare barrel is looked along from a little over it, its bead in the middle.)
	const Quat R = Quat::About({1.0, 0.0, 0.0}, Key == "shotgun" ? 0.028 : 0.0);
	return {R, Vec3{0.0, 0.0, -StyleOf(Key).Relief} - R * At};
}

Motion::HandAt Motion::On(const std::string& GripName, const Xf& Of) const
{
	const Grip* G = The->GripOf(GripName);
	return G ? HandAt{Of * G->Hand, G->Bend} : HandAt{Of, {}};
}

Motion::HandAt Motion::Loose(int Side, const Vec3& At, const Vec3& AlongWay, const Vec3& Palm, const char* Shape) const
{
	// (The bare shapes were made with the palm at x 0.5, the fingers ahead, the palm turned inward.)
	const Grip* G = The->GripOf(std::string(Shape) + (Side == Left ? ".l" : ".r"));
	const Vec3 Middle{0.5, 0.0, 0.0};
	const Quat Q = Quat::Facing(AlongWay, Palm) * Quat::Facing({0.0, 0.0, -1.0}, {Side == Left ? 1.0 : -1.0, 0.0, 0.0}).Back();
	return {{(Q * G->Hand.R).Unit(), At + Q * (G->Hand.P - Middle)}, G->Bend};
}

PartAt& Motion::Part(const std::string& Name)
{
	for (PartAt& P : Frame.Parts)
	{
		if (P.Name == Name)
		{
			return P;
		}
	}
	Frame.Parts.push_back({Name, Frame.GunAt, true});
	return Frame.Parts.back();
}

void Motion::Set(int Side, int What, const HandAt& To, double Over)
{
	Reach& R = Hand[Side];
	if (R.Doing != What)
	{
		R.Doing = What;
		R.Since = bStarted ? 0.0 : 10.0;
	}
	R.Since += LastDt;
	HandAt Now = To;
	const double Way = R.Since / std::max(Over, 1e-3);
	if (Way < 1.0)
	{
		const double S = Smooth(Way);
		const HandAt From{Frame.GunAt * R.Was.At, R.Was.Bend};
		Now.At = From.At.Lerp(To.At, S);
		Now.Bend = Mix(From.Bend, To.Bend, S);
	}
	else
	{
		R.Since = 10.0;
	}
	Arm(Side, Now);
	// What it is at now, kept in the weapon's space: the way out of it begins here.
	if (R.Since >= 10.0 || Way >= 1.0)
	{
		R.Was = {Frame.GunAt.Back() * Now.At, Now.Bend};
	}
}

// Both bones of one arm, bent to bring the hand to its place.
void Motion::Arm(int Side, const HandAt& To)
{
	const Rig& K = The->Skeleton;
	const Rig::Arm& A = K.Arms[static_cast<size_t>(Side)];
	const auto RestOf = [&K](int I) -> const Xf& { return K.Bones[static_cast<size_t>(I)].Rest; };
	const Vec3 W = To.At.P;
	const Vec3 Ideal = To.At.R * A.Back;  // the way back along the forearm, were the wrist straight
	Vec3 S = ShoulderAt[Side];
	const Vec3 Falls = ElbowFalls[Side].Normalized();
	const double Whole = (A.UpperLength + A.ForeLength) * 0.992;
	Vec3 E;
	Vec3 Pole;
	for (int Try = 0; Try < 3; ++Try)
	{
		Vec3 D = W - S;
		double L = D.Length();
		if (L > Whole)
		{
			S = S + D * ((L - Whole) / L);
			D = W - S;
			L = Whole;
		}
		L = std::max(L, 0.05);
		const Vec3 Axis = D * (1.0 / L);
		const double X = Clamp((A.UpperLength * A.UpperLength - A.ForeLength * A.ForeLength + L * L) / (2.0 * L), -A.UpperLength, A.UpperLength);
		const double R = std::sqrt(std::max(0.0, A.UpperLength * A.UpperLength - X * X));
		const Vec3 C = S + Axis * X;
		const auto Square = [&Axis](const Vec3& V) { return (V - Axis * V.Dot(Axis)); };
		const Vec3 ToIdeal = Square(W + Ideal * A.ForeLength - C);
		// As straight a wrist as can be, as long as the elbow stays low, out of the way of the eye.
		for (double Keep = 0.65; Keep > -0.05; Keep -= 0.13)
		{
			Pole = (ToIdeal.Normalized() * Keep + Square(Falls).Normalized() * (1.0 - Keep)).Normalized();
			E = C + Pole * R;
			if (E.Y < ElbowMost)
			{
				break;
			}
		}
		// The shoulder gives a little toward a straighter wrist.
		const Vec3 Gives = (W + Ideal * A.ForeLength - E) * 0.5;
		const double G = Gives.Length();
		const Vec3 Want = S + Gives * (G > ShoulderGives ? ShoulderGives / G : 1.0);
		if (Try < 2)
		{
			const Vec3 Off = Want - ShoulderAt[Side];
			const double O = Off.Length();
			S = ShoulderAt[Side] + Off * (O > ShoulderGives * 1.6 ? ShoulderGives * 1.6 / O : 1.0);
		}
	}
	const Vec3 RestPole{Side == Left ? 0.35 : -0.35, -0.9, 0.0};
	const Xf& U0 = RestOf(A.Upper);
	const Xf& E0 = RestOf(A.Elbow);
	const Xf& H0 = RestOf(A.Hand);
	const Vec3 Along0 = (H0.P - E0.P).Normalized();
	const Quat Upper = Quat::Facing(E - S, Pole) * Quat::Facing(E0.P - U0.P, RestPole).Back();
	const Quat Fore = Quat::Facing(W - E, Pole) * Quat::Facing(Along0, RestPole).Back();
	// The hand's turn about the forearm is shared along it, as the two bones of a real one share it.
	const Quat HandTurn = To.At.R * H0.R.Back();
	const double Twist = (Fore.Back() * HandTurn).Unit().TwistAbout(Along0);
	std::vector<Xf>& B = Frame.Bones;
	const auto Put = [&B](int I, const Xf& At) { B[static_cast<size_t>(I)] = At; };
	Put(A.Upper, {(Upper * U0.R).Unit(), S});
	Put(A.Elbow, {(Fore * Quat::About(Along0, Twist * 0.3) * E0.R).Unit(), E});
	const Quat Half = Fore * Quat::About(Along0, Twist * 0.72);
	Put(A.Fore, {(Half * RestOf(A.Fore).R).Unit(), E + Fore * (RestOf(A.Fore).P - E0.P)});
	Put(A.Hand, To.At);
	for (size_t I = static_cast<size_t>(A.Hand) + 1; I < K.Bones.size(); ++I)
	{
		// (All below the hand, parents first.)
		int Up = K.Bones[I].Parent;
		while (Up > A.Hand)
		{
			Up = K.Bones[static_cast<size_t>(Up)].Parent;
		}
		if (Up != A.Hand)
		{
			continue;
		}
		Xf Local = K.Bones[I].Local;
		for (int J = 0; J < Joints; ++J)
		{
			if (A.Finger[static_cast<size_t>(J)] == static_cast<int>(I))
			{
				Local.R = To.Bend[static_cast<size_t>(J)];
			}
		}
		B[I] = B[static_cast<size_t>(K.Bones[I].Parent)] * Local;
	}
	Frame.Hands[Side] = To.At;
}

// The springs: what a shot, a turn of the look, a landing and a start or a stop do to the weapon.
void Motion::Feel(const In& I)
{
	const double Dt = I.Dt;
	Clock += Dt;
	SinceShot += Dt;
	const double Speed = std::hypot(I.Velocity.X, I.Velocity.Z);
	const double Heavy = How ? How->Heavy : 1.0;

	for (unsigned N = SeenShots; N != I.Shots; ++N)
	{
		Math::Random Rng(Math::Mix(N * 7919ull + 17ull));
		const double Steady = Lerp(1.0, 0.45, Aim);
		Kick.Speed.Z += I.KickBack * Rng.Range(50.0, 62.0) * Steady;
		KickTurn.Speed += Vec3{Math::Radians(I.KickRot) * Rng.Range(48.0, 62.0), Rng.Range(-0.6, 0.6), Rng.Range(-2.2, 2.2)} * Steady;
		// A gun kept firing climbs more and wanders.
		const double Hot = 1.0 + HeatGain * Clamp(Heat / HeatFull, 0.0, 1.0);
		Climb.Speed += Vec3{Math::Radians(I.KickRot) * 6.0, Rng.Range(-0.12, 0.12), Rng.Range(-0.25, 0.25)} * (Steady * Hot);
		Heat = std::min(Heat + 1.0, HeatFull);
		SinceShot = 0.0;
	}
	SeenShots = I.Shots;
	Heat = std::max(0.0, Heat - Dt / 0.3 * (SinceShot > 0.15 ? 1.0 : 0.0));
	Kick.Step(Dt, 480.0, 34.0);
	KickTurn.Step(Dt, 480.0, 34.0);
	Climb.Step(Dt, 140.0, 15.0);

	// The weapon comes a moment after the look.
	const double Rate = Dt > 0.0 ? 1.0 / Dt : 0.0;
	const auto Lag = [Rate](double Turn) { return Clamp(-Turn * Rate * SwayLag, -SwayMost, SwayMost); };
	Sway.Step(Dt, 110.0 / Heavy, 15.0 / std::sqrt(Heavy), {Lag(I.TurnPitch), Lag(I.TurnYaw), Lag(I.TurnYaw) * 0.6});

	// And after the body: it hangs back at a start, runs on at a stop.
	const Vec3 Pulled{Clamp(-I.Velocity.X * MoveLag, -0.03, 0.03), Clamp(-I.Velocity.Y * 0.004, -0.03, 0.03), Clamp(-I.Velocity.Z * MoveLag, -0.035, 0.035)};
	Drag.Step(Dt, 90.0, 13.0, Pulled);
	if (I.bGrounded && !bWasGrounded)
	{
		Land.Speed.Y -= 0.36 * Clamp(Fell, 0.8, 9.0);
		Land.Speed.X -= 0.9 * Clamp(Fell, 0.8, 9.0) * 0.3;
	}
	Fell = I.bGrounded ? 0.0 : std::max(Fell * 0.9, -I.Velocity.Y);
	bWasGrounded = I.bGrounded;
	Land.Step(Dt, 260.0, 24.0);

	// The steps.
	const double Stride = I.bProne ? CrawlStride : 0.7 + 0.08 * Speed;
	const double To = I.bGrounded ? Clamp(Speed / RunSpeed, 0.0, 1.35) : 0.0;
	Pace = Toward(Pace, To, 9.0, Dt);
	if (Speed > 0.2 && I.bGrounded)
	{
		Steps += Speed / Stride * Dt;
	}
	Steps = std::fmod(Steps, 2.0);
	Work.Step(Dt, 330.0 / Heavy, 27.0 / std::sqrt(Heavy), WorkTo);
	WorkTurn.Step(Dt, 330.0 / Heavy, 27.0 / std::sqrt(Heavy), WorkTurnTo);
}

Vec3 Motion::Bob(const In& I, Vec3& Turn)
{
	const double Foot = Steps - std::floor(Steps);
	const double Across = std::sin(Steps * Pi);
	// A foot comes down quickly and the body rises slowly off it.
	const double Dip = Foot < 0.22 ? Smooth(Foot / 0.22) : 1.0 - Smooth((Foot - 0.22) / 0.78);
	const double Uneven = Steps < 1.0 ? 1.12 : 0.9;
	const double Keep = Lerp(1.0, AimKeep, Aim) * Lerp(1.0, SprintGain, Sprint) * Pace * (I.bCrouched ? 0.7 : 1.0);
	if (I.bProne)
	{
		// Crawling on the elbows: one side drags, then the other.
		Turn = Vec3{0.05 * Dip, 0.05 * Across, 0.16 * Across} * Math::Clamp(Pace * 3.0, 0.0, 1.0);
		return Vec3{0.03 * Across, -0.028 * Dip, 0.035 * std::sin(Steps * Tau)} * Math::Clamp(Pace * 3.0, 0.0, 1.0);
	}
	Turn = Vec3{-BobPitch * Dip * Uneven, BobYaw * Across + Sprint * 0.035 * Across, BobRoll * Across * 0.6} * Keep;
	return Vec3{BobSide * Across, -BobDip * Dip * Uneven * 1.5, Sprint * SprintPump * 0.35 * std::sin(Steps * Pi + 0.6)} * Keep;
}

// Where the weapon is, before the hands.
void Motion::Place(const In& I)
{
	const double Dt = I.Dt;
	const bool bGun = Gun != nullptr;
	const double Speed = std::hypot(I.Velocity.X, I.Velocity.Z);
	const bool bBusyHands = I.bReloading || I.Grenade > 0 || ThrowFor >= 0.0 || !I.Heal.empty() || StrikeFor >= 0.0;
	Aim = Smooth(I.Ads);
	const bool bFast = I.bSprinting && Speed > 2.5 && I.bGrounded && SinceShot > 0.25;
	SprintFor = bFast ? SprintFor + Dt : 0.0;
	Sprint = Toward(Sprint, bFast ? (bBusyHands ? 0.25 : 1.0) : 0.0, bFast ? 8.0 : 13.0, Dt);
	const bool bLight = How && How->Heavy < 1.3;
	Tactical = Toward(Tactical, bFast && bLight && !bBusyHands && SprintFor > 1.6 ? 1.0 : 0.0, bFast ? 5.0 : 13.0, Dt);
	Crouch = Toward(Crouch, I.bCrouched && !I.bProne ? 1.0 : 0.0, 9.0, Dt);
	Prone = Toward(Prone, I.bProne ? 1.0 : 0.0, 6.0, Dt);
	Lean = Toward(Lean, I.Lean, 10.0, Dt);
	const bool bOnTrigger = I.bTrigger || SinceShot < 0.5 || (I.Ads > 0.3 && !I.bReloading);
	Trigger = Toward(Trigger, bOnTrigger ? 1.0 : 0.0, bOnTrigger ? 26.0 : 9.0, Dt);
	if (!bGun)
	{
		Frame.GunAt = {Quat(), Vec3{0.12, -0.6, -0.25}};
		return;
	}

	const Vec3 WristIn = The->GripOf(Shown + ".grip") ? The->GripOf(Shown + ".grip")->Hand.P : Vec3();
	const auto About = [&WristIn](const Xf& G, const Vec3& At, const Vec3& Turn, double By)
	{
		Xf N = TurnedAt(G, G * WristIn, Turn * By);
		N.P += At * By;
		return N;
	};
	const auto Eased = [](double X) { return Smooth(X); };
	Xf G = HipOf(Shown);
	G = About(G, CrouchAt, CrouchTurn, Crouch);
	G = About(G, ProneAt, ProneTurn, Prone);
	// A look far up or down draws the weapon in, as the arms would.
	const double Steep = I.Pitch / 1.4;
	G.P += Vec3{0.0, 0.015 * Steep, 0.03 * std::fabs(Steep)};
	const double Run = Sprint * (1.0 - Aim);
	if (How->bPistol || How->Heavy < 0.8)
	{
		G = About(G, PistolSprintAt, PistolSprintTurn, Run);
	}
	else
	{
		G = About(G, SprintAt, SprintTurn, Run * (1.0 - Tactical));
		G = About(G, TacticalAt, TacticalTurn, Run * Tactical);
	}
	// A wall close ahead: the weapon is drawn in against the chest with its muzzle up, both hands on it.
	const double Need = -(G * Gun->Muzzle).Z + WallMargin;
	const double Close = I.Free < Need ? Clamp((Need - I.Free) / WallSpan, 0.0, 1.0) : 0.0;
	Wall = Toward(Wall, Close * (1.0 - 0.75 * Aim), 14.0, Dt);
	G = About(G, WallAt, WallTurn, Wall * (1.0 - Run) * (How->bPistol ? 0.55 : 1.0));

	// To the eye: along a slight arc, the weapon canting a touch as it is brought up.
	const Xf Eye = AimOf(Shown);
	const double Arc = std::sin(Pi * Aim);
	Vec3 BobTurn;
	const Vec3 BobAt = Bob(I, BobTurn);
	G = G.Lerp(Eye, Aim);
	G = TurnedAt(G, G * Gun->Trigger, Vec3{-0.03, 0.0, -0.09} * Arc);
	G.P += Vec3{0.0, -0.008, 0.012} * Arc;

	// The small life of it.
	const double Calm = Lerp(1.0, 0.3, Aim) * (I.bBreathHeld ? 0.1 : 1.0) * (1.0 + 1.6 * I.Tired) * (I.bProne ? 0.5 : 1.0);
	const double In1 = std::sin(Clock * Tau * BreathRate);
	const double In2 = std::sin(Clock * Tau * BreathRate * 0.5 + 1.1);
	const double Shake = std::sin(Clock * 11.3) * 0.5 + std::sin(Clock * 17.9 + 0.7) * 0.5;
	const Vec3 Alive{Breath * In1 * Calm + 0.0007 * Shake * Calm, Breath * 0.5 * In2 * Calm, 0.004 * In2 * Calm};
	const double SwayKeep = Lerp(1.0, 0.3, Aim);
	const Vec3 Shoulder = G * How->Shoulder;
	G = TurnedAt(G, Shoulder, Alive + Vec3{Sway.At.X, Sway.At.Y, Sway.At.Z} * SwayKeep);
	G.P += Vec3{-Sway.At.Y * 0.10, Sway.At.X * 0.08, 0.0} * SwayKeep + Vec3{0.0, 0.0022 * In1, 0.0} * Calm;
	G = TurnedAt(G, G * WristIn, BobTurn + Vec3{0.0, 0.0, StrafeRoll * -Clamp(I.Velocity.X / 3.0, -1.0, 1.0) * Lerp(1.0, 0.35, Aim)});
	G.P += BobAt + Drag.At * Lerp(1.0, 0.25, Aim) + Vec3{0.0, Land.At.Y * Lerp(1.0, 0.5, Aim), 0.0};
	G = TurnedAt(G, Shoulder, {Land.At.X * Lerp(1.0, 0.4, Aim), 0.0, 0.0});
	// Leaning round a corner the weapon keeps nearer upright than the head.
	G = TurnedAt(G, G * WristIn, {0.0, 0.0, 0.06 * Lean * (1.0 - Aim)});

	// What the hands do to it (a reload's cant, a blow, being looked over).
	G = TurnedAt(G, G * WristIn, WorkTurn.At);
	G.P += Work.At;

	// Down out of sight: put away, or let down for the hands' other work.
	// (It gathers speed going down, and comes up quickly and settles.)
	const double Gone = 1.0 - Drawn;
	const double Low = std::max({bLeaving ? Gone * Gone : Eased(Gone), Eased(Lowered), Eased(AwayBy)});
	G = About(G, LowAt, LowTurn, Low);

	// The kick, about the shoulder.
	const Vec3 Push = Kick.At;
	G = TurnedAt(G, G * How->Shoulder, {KickTurn.At.X * 0.55 + Climb.At.X * 0.6, KickTurn.At.Y + Climb.At.Y, KickTurn.At.Z * 0.5 + Climb.At.Z});
	G.P += Push;
	Frame.GunAt = G;
}

const Out& Motion::Step(const In& Given)
{
	In I = Given;
	I.Dt = Clamp(I.Dt, 0.0, 0.1);
	LastDt = I.Dt;
	const double Dt = I.Dt;
	if (Frame.Bones.size() != The->Skeleton.Bones.size())
	{
		Frame.Bones.clear();
		for (const Bone& B : The->Skeleton.Bones)
		{
			Frame.Bones.push_back({B.Rest.R, Vec3{0.0, -3.0, 1.0}});  // (out of sight: only the arms are seen)
		}
	}
	// ---- Which weapon is up: the old one goes down before the new one comes. ----
	const bool bWants = !I.bAway && !I.bBusy && The->Find(I.Gun) != nullptr;
	if (!bStarted)
	{
		SeenPull = I.Pull;
		SeenShots = I.Shots;
		SeenThrows = I.Throws;
		SeenStrikes = I.Strikes;
		SeenLooks = I.Looks;
		Shown = I.Gun;
		Drawn = 0.0;
		LastVelocity = I.Velocity;
	}
	const bool bChange = I.Pull != SeenPull || I.Gun != Shown;
	const double Equip = std::max(I.EquipTime, 0.2);
	if (bWants && !bChange)
	{
		bLeaving = false;
		const double Was = Drawn;
		Drawn = std::min(1.0, Drawn + Dt / (Equip * 0.58));
		if (Was < 0.8 && Drawn >= 0.8 && bStarted)
		{
			// It arrives with weight.
			Work.Speed += Vec3{0.0, 0.16, 0.10};
			WorkTurn.Speed += Vec3{0.9, 0.0, -0.7};
		}
	}
	else
	{
		bLeaving = true;
		Drawn = std::max(0.0, Drawn - Dt / (Equip * 0.42));
	}
	if (bChange && Drawn <= 0.0)
	{
		Shown = I.Gun;
		SeenPull = I.Pull;
		ReloadWas = -1.0;
		DropFor = -1.0;
	}
	Gun = The->Find(Shown);
	How = Gun ? &StyleOf(Shown) : nullptr;

	// ---- What begins now. ----
	if (I.Grenade > 0)
	{
		GrenadeFor = GrenadeFor < 0.0 ? 0.0 : GrenadeFor + Dt;
		GrenadeKind = I.Grenade;
	}
	else if (ThrowFor < 0.0 && I.Throws == SeenThrows)
	{
		GrenadeFor = -1.0;
	}
	if (I.Throws != SeenThrows)
	{
		SeenThrows = I.Throws;
		ThrowFor = 0.0;
		GrenadeFor = std::max(GrenadeFor, 0.0);
	}
	else if (ThrowFor >= 0.0)
	{
		ThrowFor += Dt;
		if (ThrowFor > 0.64)
		{
			ThrowFor = -1.0;
			GrenadeFor = -1.0;
		}
	}
	if (I.Strikes != SeenStrikes)
	{
		SeenStrikes = I.Strikes;
		StrikeFor = 0.0;
		StrikeHand = StrikeHand == Right ? Left : Right;
	}
	else if (StrikeFor >= 0.0)
	{
		StrikeFor += Dt;
		if (StrikeFor > 0.55)
		{
			StrikeFor = -1.0;
		}
	}
	if (I.Pushes != SeenPushes)
	{
		SeenPushes = I.Pushes;
		PushFor = 0.0;
	}
	else if (PushFor >= 0.0)
	{
		PushFor = PushFor > Door::PushTime ? -1.0 : PushFor + Dt;
	}
	const bool bOther = I.bReloading || GrenadeFor >= 0.0 || !I.Heal.empty() || StrikeFor >= 0.0 || PushFor >= 0.0 || I.Ads > 0.05 || I.bSprinting || I.bAway || SinceShot < 0.2 || bChange;
	if (I.Looks != SeenLooks)
	{
		SeenLooks = I.Looks;
		LookFor = bOther ? -1.0 : 0.0;
	}
	else if (LookFor >= 0.0)
	{
		LookFor = bOther || LookFor > 3.4 ? -1.0 : LookFor + Dt;
	}
	if (!I.Heal.empty())
	{
		MendWith = I.Heal;
	}
	MendIn = Toward(MendIn, I.Heal.empty() ? 0.0 : 1.0, 11.0, Dt);
	AwayBy = Clamp(AwayBy + (I.bAway || I.bBusy ? Dt : -Dt) / 0.28, 0.0, 1.0);
	// The weapon goes down for a throw or a bandage, and comes back as the hands are done.
	const bool bThrowing = GrenadeFor >= 0.0 && (ThrowFor < 0.0 || ThrowFor < 0.2);
	Lowered = Clamp(Lowered + (bThrowing || !I.Heal.empty() ? Dt / 0.22 : -Dt / 0.27), 0.0, 1.0);

	WorkTo = WorkTurnTo = Vec3();
	Head = Vec3();
	Frame.Prop.clear();
	Frame.PropParts.clear();
	Frame.Parts.clear();
	Act(I);
	Feel(I);
	Place(I);

	Frame.Gun = Gun ? Shown : std::string();
	Frame.Aim = Aim;
	Frame.bArms = !I.bBusy;
	if (Gun)
	{
		for (const std::string& P : Gun->Parts)
		{
			Frame.Parts.push_back({P, Frame.GunAt, P != "shell"});
		}
	}
	Hold(I);
	Frame.Camera = Head;
	LastVelocity = I.Velocity;
	bStarted = true;
	return Frame;
}

// What the hands' work does to the weapon itself: keys the springs follow.
void Motion::Act(const In& I)
{
	const double T = I.ReloadShare;
	if (I.bReloading && Gun && !I.bPerRound && GrenadeFor < 0.0)
	{
		const double Was = ReloadWas < 0.0 || T < ReloadWas ? 0.0 : ReloadWas;
		const auto Passed = [Was, T](double At) { return At > Was && At <= T; };
		static const GunKey LongKept[] = {{0.0, {}, {}}, {0.13, {-0.055, 0.070, 0.02}, {0.22, 0.10, -0.58}}, {0.34, {-0.065, 0.075, 0.03}, {0.28, 0.12, -0.72}},
			{0.50, {-0.050, 0.045, 0.03}, {0.16, 0.10, -0.52}}, {0.66, {-0.070, 0.080, 0.02}, {0.30, 0.12, -0.74}}, {0.80, {-0.055, 0.060, 0.02}, {0.22, 0.10, -0.52}}, {1.0, {}, {}}};
		static const GunKey LongEmpty[] = {{0.0, {}, {}}, {0.10, {-0.035, 0.055, 0.02}, {0.28, 0.06, 0.28}}, {0.22, {-0.050, 0.060, 0.03}, {0.22, 0.10, -0.44}},
			{0.42, {-0.070, 0.080, 0.02}, {0.30, 0.12, -0.74}}, {0.60, {-0.055, 0.060, 0.02}, {0.22, 0.10, -0.52}}, {0.72, {-0.025, 0.035, 0.0}, {0.06, 0.12, 0.10}},
			{0.86, {-0.025, 0.030, 0.0}, {0.05, 0.09, 0.08}}, {1.0, {}, {}}};
		static const GunKey HandKept[] = {{0.0, {}, {}}, {0.14, {-0.06, 0.055, 0.045}, {0.42, 0.18, -0.36}}, {0.50, {-0.06, 0.06, 0.05}, {0.46, 0.20, -0.42}},
			{0.76, {-0.055, 0.05, 0.05}, {0.38, 0.16, -0.32}}, {1.0, {}, {}}};
		static const GunKey HandEmpty[] = {{0.0, {}, {}}, {0.12, {-0.06, 0.055, 0.045}, {0.42, 0.18, -0.36}}, {0.42, {-0.06, 0.06, 0.05}, {0.46, 0.20, -0.42}},
			{0.60, {-0.055, 0.05, 0.05}, {0.38, 0.16, -0.32}}, {0.72, {-0.05, 0.04, 0.05}, {0.10, 0.22, -0.30}}, {0.86, {-0.045, 0.035, 0.04}, {0.08, 0.20, -0.26}}, {1.0, {}, {}}};
		const double Heavy = How->Heavy > 1.3 ? 0.75 : 1.0;
		if (How->bPistol)
		{
			I.bEmptied ? Along(HandEmpty, 7, T, WorkTo, WorkTurnTo) : Along(HandKept, 5, T, WorkTo, WorkTurnTo);
		}
		else
		{
			I.bEmptied ? Along(LongEmpty, 8, T, WorkTo, WorkTurnTo) : Along(LongKept, 7, T, WorkTo, WorkTurnTo);
		}
		WorkTo = WorkTo * Heavy;
		WorkTurnTo = WorkTurnTo * Heavy;
		// Its jolts: the magazine freed, driven home, the handle let go.
		const double Out = I.bEmptied ? 0.14 : 0.20;
		const double In = I.bEmptied ? 0.57 : 0.72;
		if (Passed(Out))
		{
			WorkTurn.Speed += Vec3{I.bEmptied ? 0.8 : -0.8, 0.0, I.bEmptied ? 1.6 : -0.5};
		}
		if (Passed(In))
		{
			Work.Speed += Vec3{0.0, 0.42, 0.05};
			WorkTurn.Speed += Vec3{1.1, 0.0, 0.7};
		}
		if (I.bEmptied && Passed(0.82))
		{
			Work.Speed += Vec3{0.0, 0.0, -0.45};
			WorkTurn.Speed += Vec3{-1.4, 0.2, 0.4};
		}
		if (I.bEmptied && Passed(0.72))
		{
			Work.Speed += Vec3{0.0, 0.0, 0.25};
		}
	}
	else if (I.bReloading && Gun && I.bPerRound)
	{
		// The tube is turned up to the hand that feeds it, and each shell pushed in nods it.
		WorkTo = {-0.05, 0.075, 0.02};
		WorkTurnTo = {0.22, 0.14, -0.80};
		if (ReloadWas >= 0.0 && T < ReloadWas - 0.5)
		{
			Work.Speed += Vec3{0.0, 0.10, -0.28};
			WorkTurn.Speed += Vec3{0.7, 0.0, 0.3};
		}
	}
	ReloadWas = I.bReloading ? T : -1.0;

	if (StrikeFor >= 0.0 && Gun && !I.bAway)
	{
		// A blow with the weapon in the hands: drawn back, driven out, brought home.
		static const GunKey Blow[] = {{0.0, {}, {}}, {0.09, {0.03, 0.02, 0.10}, {0.15, -0.30, 0.35}}, {0.19, {-0.13, 0.07, -0.24}, {0.10, 1.15, 0.80}}, {0.27, {-0.13, 0.06, -0.23}, {0.05, 1.20, 0.82}}, {0.52, {}, {}}};
		Along(Blow, 5, StrikeFor, WorkTo, WorkTurnTo);
		Head.X = -2.2 * std::sin(Pi * Part01(StrikeFor, 0.06, 0.4));
		Head.Y = 1.6 * std::sin(Pi * Part01(StrikeFor, 0.06, 0.4));
	}
	if (LookFor >= 0.0 && Gun)
	{
		// Turned over in the hands: one side, the other, and back.
		static const GunKey Over[] = {{0.0, {}, {}}, {0.65, {-0.085, 0.055, 0.05}, {0.30, 0.80, 0.42}}, {1.35, {-0.085, 0.06, 0.05}, {0.36, 0.86, 0.48}},
			{2.05, {-0.075, 0.055, 0.0}, {0.30, -0.12, -0.78}}, {2.75, {-0.075, 0.060, 0.0}, {0.34, -0.15, -0.84}}, {3.35, {}, {}}};
		static const GunKey OverHand[] = {{0.0, {}, {}}, {0.6, {-0.06, 0.05, 0.05}, {0.25, 1.05, 0.35}}, {1.3, {-0.06, 0.055, 0.05}, {0.30, 1.10, 0.40}},
			{2.0, {-0.05, 0.05, 0.05}, {0.30, -0.60, -0.85}}, {2.7, {-0.05, 0.055, 0.05}, {0.34, -0.64, -0.90}}, {3.35, {}, {}}};
		Along(How->bPistol ? OverHand : Over, 6, LookFor, WorkTo, WorkTurnTo);
	}
	if (How && Shown == "shotgun" && SinceShot < I.Interval && I.Interval > 0.3 && !I.bReloading)
	{
		const double K = SinceShot / std::max(I.Interval, 0.5);
		const double Back = Part01(K, 0.24, 0.42) - Part01(K, 0.5, 0.68);
		WorkTo += Vec3{0.0, -0.006, 0.022} * Back * Lerp(1.0, 0.4, Aim);
		WorkTurnTo += Vec3{0.09, 0.02, -0.17} * Back * Lerp(1.0, 0.4, Aim);
	}
}

// Each hand, and what it moves.
void Motion::Hold(const In& I)
{
	const Fingers& OpenRight = The->GripOf("ease.r")->Bend;
	// ---- The weapon's own parts. ----
	double Bolt = 0.0;
	if (Gun)
	{
		if (How->Bolt[0])
		{
			// Thrown back by the shot and run home; a pistol out of rounds stays open.
			const double Out = std::min(0.024, I.Interval * 0.3);
			const double Home = std::min(0.05, I.Interval * 0.6);
			Bolt = SinceShot < Out ? SinceShot / Out : 1.0 - Part01(SinceShot, Out, Out + Home);
			if (How->bPistol && Shown == "m1911" && I.Ammo <= 0 && !(I.bReloading && I.ReloadShare > 0.82))
			{
				Bolt = std::max(Bolt, 0.86);
			}
			Part(How->Bolt).At = Frame.GunAt * Xf{Quat(), {0.0, 0.0, How->BoltTravel * Bolt}};
		}
		if (Gun->Size.count("trigger"))
		{
			const double Pulled = I.bTrigger && !I.bReloading ? 1.0 : 1.0 - Part01(SinceShot, 0.0, 0.08);
			const Vec3 Pin = Gun->Middle.at("trigger") + Vec3{0.0, Gun->Size.at("trigger").Y * 0.5, 0.0};
			Part("trigger").At = Frame.GunAt * Xf{Quat(), Pin} * Xf{Quat::About({1.0, 0.0, 0.0}, -0.22 * Pulled), {}} * Xf{Quat(), -Pin};
		}
		if (Gun->Size.count("hammer"))
		{
			// (Cocked as it is modelled; it falls with the shot and the slide brings it back.)
			const Vec3 Pin = Gun->Middle.at("hammer") + Vec3{0.0, -Gun->Size.at("hammer").Y * 0.4, -Gun->Size.at("hammer").Z * 0.3};
			const double Down = SinceShot < 0.012 ? 1.0 : 0.0;
			Part("hammer").At = Frame.GunAt * Xf{Quat(), Pin} * Xf{Quat::About({1.0, 0.0, 0.0}, -0.6 * Down), {}} * Xf{Quat(), -Pin};
		}
	}

	// ---- The right hand's hold: the finger beside the trigger until it is wanted. ----
	HandAt RightHold;
	HandAt LeftHold;
	Xf Pump;
	if (Gun)
	{
		RightHold = On(Shown + ".grip", Frame.GunAt);
		if (const Grip* Off = The->GripOf(Shown + ".grip_off"))
		{
			RightHold.Bend = Mix(Off->Bend, RightHold.Bend, Trigger);
		}
		const double Press = (I.bTrigger ? 0.16 : 0.0) + 0.1 * (1.0 - Part01(SinceShot, 0.0, 0.1));
		RightHold.Bend[1] = RightHold.Bend[1] * Quat::About({0.0, 0.0, 1.0}, -Press * Trigger);
		if (Shown == "shotgun")
		{
			const double K = SinceShot / std::max(I.Interval, 0.5);
			const double Back = I.bReloading ? 0.0 : Smooth(Part01(K, 0.22, 0.42)) - Smooth(Part01(K, 0.48, 0.68));
			Pump.P.Z = PumpTravel * Back;
			Part("pump").At = Frame.GunAt * Pump;
		}
		LeftHold = On(Shown + ".fore", Frame.GunAt * Pump);
	}

	if (I.bAway || !Gun)
	{
		Empty();
		return;
	}
	if (GrenadeFor >= 0.0)
	{
		Throw();
		return;
	}
	if (!I.Heal.empty() || MendIn > 0.35)
	{
		Mend(I);
		return;
	}
	if (I.bReloading)
	{
		I.bPerRound ? Shells(I) : Reload(I);
		return;
	}
	DropFor = DropFor >= 0.0 ? DropFor + I.Dt : DropFor;

	// ---- A bolt worked by hand after each shot. ----
	if (Shown == "m700_scope" && SinceShot < I.Interval && I.Ammo > 0 && I.Interval > 0.6)
	{
		const double K = SinceShot / I.Interval;
		const double Up = Smooth(Part01(K, 0.30, 0.38)) - Smooth(Part01(K, 0.70, 0.78));
		const double Back = Smooth(Part01(K, 0.40, 0.50)) - Smooth(Part01(K, 0.56, 0.68));
		// (About the barrel's own line: the knob comes up and over.)
		const Vec3 Line{0.0, Gun->Muzzle.Y, 0.0};
		const Xf Moved = Xf{Quat(), Line + Vec3{0.0, 0.0, How->HandleTravel * Back}} * Xf{Quat::About({0.0, 0.0, 1.0}, 0.95 * Up), {}} * Xf{Quat(), -Line};
		Part("bolt").At = Frame.GunAt * Moved;
		HandAt Knob = On(Shown + ".handle", Frame.GunAt);
		Knob.At = Frame.GunAt * Moved * (Frame.GunAt.Back() * Knob.At);
		const std::vector<HandKey> Keys = {{0.12, RightHold, {}}, {0.29, Knob, {0.03, 0.0, 0.02}}, {0.79, Knob, {}}, {0.97, RightHold, {0.02, -0.02, 0.02}}};
		Set(Right, Working, Along(Keys, K, OpenRight), 0.05);
		Set(Left, Holding, LeftHold);
		return;
	}
	Set(Right, Holding, RightHold);
	if (PushFor >= 0.0 && PushFor < Door::PushTime * 0.6)
	{
		// A door: the left hand flat out to it, palm ahead, fingers up; then back to the weapon.
		Set(Left, Pushing, Loose(Left, {-0.17, -0.10, -0.47}, {0.10, 1.0, -0.15}, {0.0, 0.10, -1.0}, "ease"), 0.14);
		WorkTo.Y -= 0.012 * Door::Pushed(PushFor);
		WorkTurnTo.Z += 0.05 * Door::Pushed(PushFor);
		return;
	}
	if (LookFor > 1.55 && LookFor < 2.95)
	{
		// The left hand out of the way while the weapon's near side is looked at.
		Set(Left, Working, Loose(Left, {-0.24, -0.42, -0.24}, {0.2, -0.3, -0.9}, {0.8, -0.3, 0.0}, "ease"), 0.35);
		return;
	}
	if (Tactical > 0.35)
	{
		// Flat out: the weapon up in one hand, the other arm driving.
		Set(Left, Bare, Swung(Left), 0.3);
		return;
	}
	Set(Left, Holding, LeftHold);
}

// An arm swung in a run, its hand closed.
Motion::HandAt Motion::Swung(int Side) const
{
	const double Out = Side == Left ? -1.0 : 1.0;
	const double W = std::sin(Steps * Pi + (Side == Left ? 0.0 : Pi));
	const double Ahead = std::max(W, 0.0);
	const double Behind = std::max(-W, 0.0);
	return Loose(Side, {(0.15 - 0.05 * Ahead) * Out, -0.20 + 0.13 * Ahead - 0.10 * Behind, -0.33 - 0.11 * W}, {-0.35 * Out, 0.65 + 0.25 * W, -0.75}, {-0.95 * Out, -0.15, 0.0}, "fist");
}

// A magazine changed: out, away, a full one in, and the bolt after an empty one (in time with
// Wow::Reload and its sounds).
void Motion::Reload(const In& I)
{
	const double T = I.ReloadShare;
	const Fingers& Open = The->GripOf("ease.l")->Bend;
	const Xf& G = Frame.GunAt;
	const std::string Mag = Shown + ".mag";
	const bool bSeat = The->GripOf(Shown + ".seat") != nullptr;
	const bool bHandle = I.bEmptied || Shown == "lmg";
	const Vec3 Top = Gun->Middle.count("mag") ? Gun->Middle.at("mag") + Vec3{0.0, Gun->Size.at("mag").Y * 0.4, 0.0} : Gun->Mag;
	const auto Off = [this, &Top](double Down)
	{
		const double Tip = -How->MagRock * Smooth(Down / 0.06);
		return Xf{Quat(), How->MagWay * Down + Top} * Xf{Quat::About({1.0, 0.0, 0.0}, Tip), {}} * Xf{Quat(), -Top};
	};
	const HandAt Fore = On(Shown + ".fore", G);
	const HandAt Pouch = Loose(Left, {-0.20, -0.50, -0.10}, {0.1, -0.9, -0.35}, {0.9, 0.0, 0.2}, "ease");
	const auto OnMag = [this, &G, &Off, &Mag](double Down) { return On(Mag, G * Off(Down)); };
	const Grip* Cocking = The->GripOf(Shown + ".handle");
	const bool bRightCocks = bHandle && Cocking && Cocking->Side == Right;
	const auto OnHandle = [this, &G](double Pulled) { return On(Shown + ".handle", G * Xf{Quat(), {0.0, 0.0, (How->Handle[0] ? How->HandleTravel : 0.05) * Pulled}}); };
	std::vector<HandKey> Keys;
	double Leaves, Gone, Comes, Home;  // the magazine in the hand: from, out of sight, back with a full one, home
	double Pull = 0.0;
	if (!bHandle)
	{
		Leaves = 0.19;
		Gone = 0.46;
		Comes = 0.48;
		Home = 0.72;
		Keys = {{0.0, Fore, {}}, {0.14, OnMag(0.0), {-0.02, -0.03, 0.0}}, {0.19, OnMag(0.0), {}}, {0.30, OnMag(0.11), {}}, {0.47, Pouch, {-0.03, 0.0, 0.0}}, {0.62, OnMag(0.10), {-0.05, -0.02, 0.0}}, {0.72, OnMag(0.0), {}}, {0.79, OnMag(0.0), {}}, {1.0, Fore, {-0.02, -0.03, 0.0}}};
	}
	else
	{
		// Run dry: the spent one falls of itself while the hand goes for the next.
		const bool bBox = Shown == "lmg";
		Leaves = bBox ? 0.12 : 2.0;
		Gone = bBox ? 0.30 : 2.0;
		Comes = 0.31;
		Home = 0.57;
		Keys = {{0.0, Fore, {}}};
		if (bBox)
		{
			Keys.insert(Keys.end(), {{0.09, OnMag(0.0), {}}, {0.12, OnMag(0.0), {}}, {0.19, OnMag(0.12), {}}});
		}
		Keys.insert(Keys.end(), {{0.30, Pouch, {-0.03, 0.0, 0.0}}, {0.46, OnMag(0.10), {-0.05, -0.02, 0.0}}, {0.57, OnMag(0.0), {}}});
		if (bSeat)
		{
			Keys.push_back({0.63, On(Shown + ".seat", G * Xf{Quat(), How->MagWay * 0.03}), {-0.02, -0.03, 0.0}});
			Keys.push_back({0.655, On(Shown + ".seat", G), {}});
		}
		if (bRightCocks)
		{
			Keys.push_back({0.61, OnMag(0.0), {}});
			Keys.push_back({0.72, Fore, {-0.02, -0.03, 0.0}});
		}
		else
		{
			Keys.insert(Keys.end(), {{0.72, OnHandle(0.0), {-0.03, 0.02, 0.02}}, {0.79, OnHandle(1.0), {}}, {0.83, OnHandle(1.12), {}}, {1.0, Fore, {-0.03, 0.02, 0.0}}});
		}
		Pull = T < 0.815 ? Smooth(Part01(T, 0.72, 0.79)) : 1.0 - Part01(T, 0.815, 0.835);
	}
	if (!bHandle && bSeat)
	{
		Keys[7] = {0.755, On(Shown + ".seat", G * Xf{Quat(), How->MagWay * 0.035}), {-0.02, -0.02, 0.0}};
		Keys.insert(Keys.begin() + 8, {0.80, On(Shown + ".seat", G), {}});
	}
	const HandAt At = Along(Keys, T, Open);
	Set(Left, Working, At, 0.12);
	HandAt Hold_ = On(Shown + ".grip", G);
	if (const Grip* Beside = The->GripOf(Shown + ".grip_off"))
	{
		Hold_.Bend = Beside->Bend;
	}
	// The thumb on the catch as the magazine is let go.
	const double Press = std::sin(Pi * Part01(T, I.bEmptied ? 0.08 : 0.12, I.bEmptied ? 0.2 : 0.26));
	Hold_.Bend[13] = Hold_.Bend[13] * Quat::About({1.0, 0.0, 0.0}, 0.35 * Press);
	if (bRightCocks && T > 0.6)
	{
		Hold_ = Along({{0.61, Hold_, {}}, {0.71, OnHandle(0.0), {0.03, 0.0, 0.02}}, {0.72, OnHandle(0.0), {}}, {0.79, OnHandle(1.0), {}}, {0.83, OnHandle(1.12), {}}, {0.97, Hold_, {0.03, 0.0, 0.02}}}, T, The->GripOf("ease.r")->Bend);
	}
	Set(Right, Holding, Hold_);

	PartAt& M = Part("mag");
	const Grip* Held = The->GripOf(Mag);
	const auto WithHand = [this, Held] { return Frame.Hands[Left] * Held->Hand.Back(); };
	if (Leaves > 1.0)
	{
		// The spent one: free fall out of the well, turning as it goes.
		constexpr double Freed = 0.13;
		if (T < Freed)
		{
			DropFor = -1.0;
		}
		else if (DropFor < 0.0)
		{
			DropFor = 0.0;
			DropFrom = G;
			DropSpeed = G.R * How->MagWay * 0.9;
		}
		else
		{
			DropFor += I.Dt;
		}
	}
	if (Held && T >= Leaves && T < Gone)
	{
		M.At = WithHand();
	}
	else if (Held && T >= Comes && T < Home)
	{
		M.At = WithHand();
	}
	else if (T >= std::min(Gone, Comes) && T < Comes)
	{
		M.bShown = false;
	}
	else if (DropFor >= 0.0 && T < Comes)
	{
		const double S = DropFor;
		const Vec3 Middle = Gun->Middle.count("mag") ? Gun->Middle.at("mag") : Gun->Mag;
		M.At = DropFrom;
		M.At = TurnedAt(M.At, M.At * Middle, {-1.6 * S, 0.4 * S, 0.9 * S});
		M.At.P += DropSpeed * S + Vec3{0.0, -4.9 * S * S, 0.0};
		M.bShown = S < 0.6;
	}
	if (Pull > 0.0 && How->Handle[0])
	{
		const bool bOpen = Shown == "m1911" && T < 0.815;
		const double Travel = How->HandleTravel * (bOpen ? std::max(Pull, 0.86) : Pull);
		Part(How->Handle).At = G * Xf{Quat(), {0.0, 0.0, Travel}};
	}
}

// A shell at a time: fetched, brought to the port, pushed in with the thumb.
void Motion::Shells(const In& I)
{
	const double T = I.ReloadShare;
	const Xf& G = Frame.GunAt;
	const Fingers& Open = The->GripOf("ease.l")->Bend;
	const auto AtPort = [this, &G](double In, double Down) { return On("shotgun.shell", G * Xf{Quat(), {0.0, -Down, -In}}); };
	const HandAt Pouch = Loose(Left, {-0.13, -0.36, -0.20}, {0.25, -0.7, -0.5}, {0.8, 0.3, 0.2}, "ease");
	const HandAt Pushed = AtPort(0.05, -0.006);
	const std::vector<HandKey> Keys = {{0.0, Pushed, {}}, {0.08, AtPort(0.03, 0.03), {}}, {0.42, Pouch, {-0.03, 0.0, 0.0}}, {0.78, AtPort(0.0, 0.012), {-0.02, -0.01, 0.0}}, {0.86, AtPort(0.0, 0.0), {}}, {1.0, Pushed, {}}};
	Set(Left, Working, Along(Keys, T, Open), 0.14);
	HandAt Hold = On("shotgun.grip", G);
	if (const Grip* Beside = The->GripOf("shotgun.grip_off"))
	{
		Hold.Bend = Beside->Bend;
	}
	Set(Right, Holding, Hold);
	PartAt& Shell = Part("shell");
	const Grip* Held = The->GripOf("shotgun.shell");
	Shell.bShown = T > 0.42 && T < 0.985;
	if (Held && Shell.bShown)
	{
		Shell.At = Frame.Hands[Left] * Held->Hand.Back();
	}
}

// A grenade: brought up in the left hand, its pin drawn by the right, held while it cooks, thrown.
void Motion::Throw()
{
	const double T = GrenadeFor;  // (stands still from the moment it is let go)
	const Fingers& Open = The->GripOf("ease.l")->Bend;
	const std::string Key = PropOf(GrenadeKind);
	const Grip* Held = The->GripOf(Key + ".hold");
	if (!Held)
	{
		return;
	}
	constexpr double PullFrom = 0.42;
	constexpr double PullTo = 0.54;
	// (The thing upright a hand's length ahead, turned so its ring faces the other hand.)
	const auto Raised = [Held](const Vec3& At, const Vec3& Turn) { return HandAt{Xf{Quat::Euler(Turn), At} * Held->Hand, Held->Bend}; };
	const double Wave = 0.004 * std::sin(Clock * 2.6);
	const HandAt Up = Raised({-0.045, -0.055 + Wave, -0.36}, {0.12, -0.35, -0.10});
	const HandAt Low = Raised({-0.22, -0.46, -0.14}, {-0.5, 0.0, 0.4});
	const HandAt Cocked = Raised({-0.17, 0.015 + Wave, -0.27}, {0.35, 0.25, 0.25});
	HandAt L;
	bool bShown = T > 0.12;
	if (ThrowFor >= 0.0)
	{
		const HandAt Back = Raised({-0.25, 0.06, -0.13}, {0.75, 0.35, 0.45});
		const HandAt Gone = Raised({-0.055, 0.045, -0.58}, {-0.55, -0.15, -0.1});
		HandAt After = Loose(Left, {0.03, -0.20, -0.46}, {0.25, -0.55, -0.8}, {0.4, -0.8, 0.0}, "ease");
		HandAt Let = Gone;
		Let.Bend = Mix(Gone.Bend, Open, 0.9);
		const HandAt Fore = On(Shown + ".fore", Frame.GunAt);
		// From wherever the hand has got to; let go in a hurry there is no time to draw it far back.
		if (ThrowFor <= 0.0)
		{
			ThrowFrom = {Frame.Hands[Left], T > 0.12 ? Held->Bend : Open};
		}
		HandAt Drawn_ = Back;
		if (T < 0.34)
		{
			Drawn_.At = ThrowFrom.At.Lerp(Up.At, 0.75);
		}
		// (A hand already drawn back has only to go: what is thrown is seen flying from the moment it lets go.)
		const double Go = T > PullTo + 0.2 ? 0.04 : 0.06;
		const std::vector<HandKey> Keys = {{0.0, ThrowFrom, {}}, {Go, Drawn_, {}}, {LetsGo, Gone, {0.0, 0.03, 0.0}}, {LetsGo + 0.025, Let, {}}, {0.27, After, {}}, {0.60, Fore, {-0.04, 0.0, 0.0}}};
		L = Along(Keys, ThrowFor, Open);
		bShown = bShown && ThrowFor < LetsGo;
		const double Swing = std::sin(Pi * Part01(ThrowFor, 0.05, 0.42));
		Head = Vec3{-1.8 * Swing, -1.4 * Swing, 1.2 * Swing};
	}
	else
	{
		const HandAt Fore = On(Shown + ".fore", Frame.GunAt);
		const std::vector<HandKey> Keys = {{0.0, Fore, {}}, {0.13, Low, {-0.02, 0.0, 0.0}}, {0.34, Up, {-0.03, 0.0, 0.0}}, {PullTo, Up, {}}, {PullTo + 0.24, Cocked, {}}};
		L = Along(Keys, T, Open);
	}
	Set(Left, Throwing, L, ThrowFor >= 0.0 ? 0.0 : 0.12);
	const Xf Prop = Frame.Hands[Left] * Held->Hand.Back();
	const Thing* Grenade = The->Find(Key);

	// The right hand leaves the weapon hanging, takes the ring and draws the pin.
	const Vec3 Ring = Grenade && Grenade->Middle.count("pin") ? Grenade->Middle.at("pin") + Vec3{0.012, 0.0, 0.0} : Vec3{0.02, 0.03, 0.0};
	const Vec3 RingAt = Prop * Ring;
	const auto Pinching = [this](const Vec3& At)
	{
		HandAt H = Loose(Right, At, {-0.80, 0.18, -0.40}, {-0.25, -0.75, -0.55}, "ease");
		H.Bend = Mix(H.Bend, The->GripOf("fist.r")->Bend, 0.45);
		return H;
	};
	const Vec3 ToRing{0.062, 0.034, 0.028};  // from the finger ends to the palm
	const HandAt OnRing = Pinching(RingAt + ToRing);
	const HandAt Drawn_ = Pinching(RingAt + ToRing + Vec3{0.14, 0.02, 0.05});
	const HandAt AwayDown = Loose(Right, {0.27, -0.46, -0.16}, {-0.2, 0.1, -1.0}, {-0.8, -0.5, 0.0}, "ease");
	const HandAt Grip_ = On(Shown + ".grip", Frame.GunAt);
	// (Let go before the pin was reached, this hand never left the weapon.)
	const double Rt = ThrowFor >= 0.0 && T > 0.16 ? T + ThrowFor * (T < PullTo ? 1.6 : 1.0) : T;
	const double Return = ThrowFor >= 0.0 ? Smooth(Part01(ThrowFor, 0.12, 0.50)) : 0.0;
	const std::vector<HandKey> Keys = {{0.0, Grip_, {}}, {0.16, Grip_, {}}, {PullFrom - 0.04, OnRing, {0.02, -0.02, 0.03}}, {PullFrom, OnRing, {}}, {PullTo, Drawn_, {}}, {PullTo + 0.26, AwayDown, {0.02, 0.0, 0.0}}};
	HandAt R = Along(Keys, Rt, The->GripOf("ease.r")->Bend);
	R.At = R.At.Lerp(Grip_.At, Return);
	R.Bend = Mix(R.Bend, Grip_.Bend, Return);
	Set(Right, Throwing, R, 0.12);
	if (!Grenade || !bShown)
	{
		return;
	}
	Frame.Prop = Key;
	for (const std::string& P : Grenade->Parts)
	{
		PartAt At{P, Prop, true};
		if (P == "pin" && Rt > PullFrom)
		{
			// Between the fingers that drew it.
			At.At.P = Prop.P + (Frame.Hands[Right].P - OnRing.At.P);
			At.At = TurnedAt(At.At, At.At * Ring, {0.0, 0.0, 0.8 * Part01(Rt, PullFrom, PullTo)});
			At.bShown = Rt < PullTo + 0.24;
		}
		Frame.PropParts.push_back(At);
	}
}

// Healing: a bandage wound round the forearm, a needle pressed into it, pills shaken into the palm.
void Motion::Mend(const In& I)
{
	const Fingers& OpenL = The->GripOf("ease.l")->Bend;
	const Fingers& OpenR = The->GripOf("ease.r")->Bend;
	const double Whole = std::max(I.HealTime, 0.5);
	double T = I.Heal.empty() ? 1.0 : Clamp(I.HealShare, 0.0, 1.0);
	std::string With = MendWith;
	if (With == "kit")
	{
		// The needle first, then the bandage.
		const bool bFirst = T < 0.42;
		T = bFirst ? T / 0.42 : (T - 0.42) / 0.58;
		With = bFirst ? "syringe" : "bandage";
	}
	const double Seconds = T * Whole;
	const HandAt LowL = Loose(Left, {-0.22, -0.48, -0.12}, {0.1, -0.5, -0.8}, {0.8, 0.0, 0.0}, "ease");
	const HandAt LowR = Loose(Right, {0.25, -0.48, -0.14}, {-0.1, -0.5, -0.8}, {-0.8, 0.0, 0.0}, "ease");
	// The hurt arm across the view, its back up.
	const Vec3 AlongArm = Vec3{0.80, 0.24, -0.42}.Normalized();
	const double Wince = 0.004 * std::sin(Clock * 5.1);
	const HandAt Bared = Loose(Left, {0.035, -0.075 + Wince, -0.40}, AlongArm, {-0.10, -0.55, 0.80}, "fist");
	const Vec3 Hurt = Bared.At.P - AlongArm * 0.10;
	const double Raise = 0.35 / Whole;
	if (With == "bandage")
	{
		const Grip* Roll = The->GripOf("bandage.hold");
		if (!Roll)
		{
			return;
		}
		constexpr double Turns = 3.0;
		const double Winding = Part01(T, Raise * 1.6, 0.86);
		const double Angle = 0.9 - Turns * Tau * (Winding - 0.045 * std::sin(Winding * Turns * Tau * 2.0));
		// (A circle square to the arm.)
		const Vec3 Side = Cross(AlongArm, {0.0, 1.0, 0.0}).Normalized();
		const Vec3 High = Cross(Side, AlongArm).Normalized();
		const Vec3 Out = Side * std::cos(Angle) + High * std::sin(Angle);
		const Vec3 Centre = Hurt + AlongArm * (0.028 - 0.056 * Winding);
		const Quat Lay = Quat::Facing(AlongArm, Out);  // the roll's own axis along the arm
		const double Reaches = 0.078;
		const Vec3 RollAt = Centre + Out * Reaches;
		// The hand keeps its own way up and only rocks with the turn.
		const Quat Rock = Quat::Facing(AlongArm, {-0.35 + 0.25 * std::cos(Angle), -0.4 + 0.3 * std::sin(Angle), -0.8});
		const HandAt Round{Xf{Rock, RollAt} * Roll->Hand, Roll->Bend};
		const std::vector<HandKey> R = {{0.0, LowR, {}}, {Raise, Round, {}}, {0.88, Round, {}}, {1.0, LowR, {}}};
		const std::vector<HandKey> L = {{0.0, LowL, {}}, {Raise, Bared, {}}, {0.92, Bared, {}}, {1.0, LowL, {}}};
		Set(Left, Mending, Along(L, T, OpenL), 0.2);
		Set(Right, Mending, Along(R, T, OpenR), 0.2);
		if (Seconds > 0.12 && T < 0.99)
		{
			Frame.Prop = "bandage";
			const Xf RollXf = Frame.Hands[Right] * Roll->Hand.Back();
			Frame.PropParts.push_back({"body", {(RollXf.R * Quat::About({0.0, 1.0, 0.0}, Angle * 2.0)).Unit(), RollXf.P}, T < 0.95});
			// The end between the roll and the arm, drawn tight (it is modelled going ahead from the roll).
			const Vec3 Pulled = Centre + Lay * Vec3{0.0, 0.0, -0.05} - RollXf.P;
			Frame.PropParts.push_back({"tail", {Quat::Facing(AlongArm, Cross(Pulled, AlongArm)), RollXf.P}, Winding > 0.01 && T < 0.9});
			Frame.PropParts.push_back({"wound", Frame.Hands[Left] * Bared.At.Back() * Xf{Lay, Hurt}, Winding > 0.12});
		}
		return;
	}
	if (With == "syringe")
	{
		const Grip* Pen = The->GripOf("injector.hold");
		if (!Pen)
		{
			return;
		}
		// The thumb's own hand takes the cap off, then the arm is given.
		const Xf Ready{Quat::Euler({0.5, 0.35, 0.9}), {0.055, -0.06, -0.34}};
		const Vec3 In = Vec3{-0.35, -0.70, -0.62}.Normalized();
		const Quat Down = Quat::Facing(-In, {0.6, 0.0, -0.4});
		const double Pressed = Smooth(Part01(T, 0.50, 0.56)) - Smooth(Part01(T, 0.86, 0.92));
		const Xf Over{Down, Hurt - In * (0.150 - 0.036 * Pressed)};
		const HandAt R1{Ready * Pen->Hand, Pen->Bend};
		const HandAt R2{Over * Pen->Hand, Pen->Bend};
		const Vec3 Cap = Ready * Vec3{0.0, -0.066, 0.0};
		const Vec3 CapWay = Ready.R * Vec3{0.0, -1.0, 0.0};
		const auto Pinch = [this](const Vec3& At)
		{
			HandAt H = Loose(Left, At, {0.72, 0.25, -0.55}, {0.35, -0.6, 0.55}, "ease");
			H.Bend = Mix(H.Bend, The->GripOf("fist.l")->Bend, 0.5);
			return H;
		};
		const Vec3 ToCap{-0.066, -0.020, 0.030};
		const HandAt L1 = Pinch(Cap + ToCap);
		const HandAt L2 = Pinch(Cap + ToCap + CapWay * 0.11);
		Set(Left, Mending, Along({{0.0, LowL, {}}, {0.16, L1, {}}, {0.20, L1, {}}, {0.27, L2, {}}, {0.44, Bared, {0.0, -0.05, 0.0}}, {0.92, Bared, {}}, {1.0, LowL, {}}}, T, OpenL), 0.2);
		Set(Right, Mending, Along({{0.0, LowR, {}}, {0.12, R1, {}}, {0.28, R1, {}}, {0.48, R2, {}}, {0.92, R2, {}}, {1.0, LowR, {}}}, T, OpenR), 0.2);
		Frame.Prop = "injector";
		const Xf At = Frame.Hands[Right] * Pen->Hand.Back();
		const double Given = Part01(T, 0.56, 0.84);
		Frame.PropParts.push_back({"body", At, T > 0.02});
		Frame.PropParts.push_back({"stopper", At * Xf{Quat(), {0.0, -0.040 * Given, 0.0}}, T > 0.02});
		Frame.PropParts.push_back({"fluid", At * Xf{Quat(), {0.0, 0.0, 0.0}}, T > 0.02 && Given < 0.98});
		PartAt CapAt{"cap", At, T > 0.02 && T < 0.40};
		if (T > 0.20)
		{
			CapAt.At.P = At.P + (Frame.Hands[Left].P - L1.At.P);
		}
		Frame.PropParts.push_back(CapAt);
		Head = Vec3{-1.2, 0.8, 0.0} * std::sin(Pi * Part01(T, 0.5, 0.62));
		return;
	}
	// Pills: tipped into the palm, and the palm to the mouth.
	const Grip* Bottle = The->GripOf("bottle.hold");
	if (!Bottle)
	{
		return;
	}
	const double Tip = Smooth(Part01(T, 0.24, 0.34)) - Smooth(Part01(T, 0.54, 0.64));
	const double Shake = Tip > 0.9 ? 0.012 * std::sin(Clock * 34.0) : 0.0;
	const Xf Bottle_{Quat::Euler({0.25, 0.3, 0.2 + 1.30 * Tip}), {0.055 - 0.005 * Tip, -0.055 + 0.020 * Tip + Shake, -0.36}};
	const HandAt R1{Bottle_ * Bottle->Hand, Bottle->Bend};
	const HandAt Palm = Loose(Left, {-0.055, -0.125, -0.36}, {0.62, 0.12, -0.75}, {0.05, 0.98, 0.15}, "ease");
	const HandAt Mouth = Loose(Left, {-0.02, -0.095, -0.13}, {0.55, 0.62, 0.55}, {0.15, 0.55, 0.80}, "ease");
	Set(Left, Mending, Along({{0.0, LowL, {}}, {0.22, Palm, {}}, {0.58, Palm, {}}, {0.72, Mouth, {0.0, -0.03, 0.0}}, {0.82, Mouth, {}}, {1.0, LowL, {}}}, T, OpenL), 0.2);
	Set(Right, Mending, Along({{0.0, LowR, {}}, {0.18, R1, {}}, {0.66, R1, {}}, {0.88, LowR, {}}, {1.0, LowR, {}}}, T, OpenR), 0.2);
	Frame.Prop = "bottle";
	const Xf At = Frame.Hands[Right] * Bottle->Hand.Back();
	Frame.PropParts.push_back({"body", At, T > 0.02 && T < 0.9});
	Frame.PropParts.push_back({"cap", At, T > 0.02 && T < 0.2});
	Head.X = 7.0 * std::sin(Pi * Part01(T, 0.66, 0.90));
}

// Nothing in the hands: fists up, swung in a run, thrown at what is near.
void Motion::Empty()
{
	const double Breathes = 0.004 * std::sin(Clock * Tau * 0.3);
	const double Run = Sprint;
	const double Ways[2] = {std::sin(Steps * Pi), std::sin(Steps * Pi + Pi)};
	for (int Side = 0; Side < 2; ++Side)
	{
		const double Out = Side == Left ? -1.0 : 1.0;
		const Vec3 Guard = Side == Left ? Vec3{-0.125, -0.105 + Breathes, -0.42} : Vec3{0.130, -0.125 + Breathes, -0.35};
		HandAt At = Loose(Side, Guard, {-0.28 * Out, 0.42, -0.86}, {-0.85 * Out, -0.40, 0.10}, "fist");
		// The steps: a little sway walking, whole arms swung in a run.
		At.At.P += Vec3{0.010 * Ways[0], -0.012 * std::fabs(Ways[0]), 0.018 * Ways[Side]} * Pace + Vec3{Drag.At.X, Drag.At.Y + Land.At.Y, Drag.At.Z};
		At.At.P += Vec3{-Sway.At.Y * 0.2, Sway.At.X * 0.2, 0.0};
		if (Run > 0.01)
		{
			At.At = At.At.Lerp(Swung(Side).At, Run);
		}
		if (StrikeFor >= 0.0 && StrikeHand == Side)
		{
			const HandAt Hit = Loose(Side, {0.025 * Out, -0.055, -0.60}, {-0.08 * Out, 0.10, -1.0}, {-0.25 * Out, -0.95, 0.0}, "fist");
			const double Goes = Smooth(Part01(StrikeFor, 0.0, 0.10)) - Smooth(Part01(StrikeFor, 0.15, 0.42));
			At.At = At.At.Lerp(Hit.At, Goes);
			Head = Vec3{-1.6, 1.4 * Out, -1.0 * Out} * Goes;
		}
		const double Away = Gun ? 1.0 - Smooth(AwayBy) : 0.0;
		At.At.P.Y -= 0.4 * Away;
		Set(Side, Bare, At, 0.25);
	}
}

} // namespace Wow::Arms
