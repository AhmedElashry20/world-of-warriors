// The skeleton as the body's code knows it, and what a hand finds on each weapon (WowBody.h).
#include "WowBody.h"

#include <algorithm>

namespace Wow::Body
{

namespace
{
	int Of(const std::vector<std::string>& Names, const std::string& Name)
	{
		const auto It = std::find(Names.begin(), Names.end(), Name);
		return It == Names.end() ? -1 : static_cast<int>(It - Names.begin());
	}
	size_t I(int Index) { return static_cast<size_t>(Index); }
	// `V` with none of it along `N` (unit), made unit.
	Vec3 Square(const Vec3& V, const Vec3& N) { return (V - N * V.Dot(N)).Normalized(); }
}

bool Rig::Learn(const std::vector<std::string>& Names, const std::vector<int>& Parents, const std::vector<Place>& InRest)
{
	*this = Rig();
	Parent = Parents;
	Rest = InRest;
	Root = Of(Names, "RL_BoneRoot");
	Hip = Of(Names, "CC_Base_Hip");
	Pelvis = Of(Names, "CC_Base_Pelvis");
	Spine[0] = Of(Names, "CC_Base_Waist");
	Spine[1] = Of(Names, "CC_Base_Spine01");
	Spine[2] = Of(Names, "CC_Base_Spine02");
	Neck[0] = Of(Names, "CC_Base_NeckTwist01");
	Neck[1] = Of(Names, "CC_Base_NeckTwist02");
	Weapon = Of(Names, "weapon");
	Mag = Of(Names, "mag");
	static const char* const Fingers[5] = {"Thumb", "Index", "Mid", "Ring", "Pinky"};
	bool bAll = Root >= 0 && Hip >= 0 && Spine[0] >= 0 && Spine[1] >= 0 && Spine[2] >= 0 && Neck[0] >= 0;
	for (int S = 0; S < 2; ++S)
	{
		const std::string B = S == L ? "CC_Base_L_" : "CC_Base_R_";
		Clavicle[S] = Of(Names, B + "Clavicle");
		Arm[S] = Of(Names, B + "Upperarm");
		Fore[S] = Of(Names, B + "Forearm");
		Hand[S] = Of(Names, B + "Hand");
		Thigh[S] = Of(Names, B + "Thigh");
		Calf[S] = Of(Names, B + "Calf");
		Foot[S] = Of(Names, B + "Foot");
		Toe[S] = Of(Names, B + "ToeBase");
		bAll = bAll && Clavicle[S] >= 0 && Arm[S] >= 0 && Fore[S] >= 0 && Hand[S] >= 0 && Thigh[S] >= 0 && Calf[S] >= 0 && Foot[S] >= 0 && Toe[S] >= 0;
		for (int K = 0; K < 2; ++K)
		{
			ArmTwist[S][K] = Of(Names, B + "UpperarmTwist0" + std::to_string(K + 1));
			ForeTwist[S][K] = Of(Names, B + "ForearmTwist0" + std::to_string(K + 1));
		}
		for (int F = 0; F < 5; ++F)
		{
			for (int K = 0; K < 3; ++K)
			{
				Finger[S][F][K] = Of(Names, B + Fingers[F] + std::to_string(K + 1));
			}
		}
	}
	const int HeadBone = Of(Names, "CC_Base_Head");
	if (!bAll || HeadBone < 0)
	{
		return false;
	}
	RestIn.resize(Rest.size());
	Under.assign(Rest.size(), {});
	for (size_t B = 0; B < Rest.size(); ++B)
	{
		RestIn[B] = Parent[B] < 0 ? Rest[B] : RestIn[I(Parent[B])] * Rest[B];
		for (int P = static_cast<int>(B); P >= 0; P = Parent[I(P)])
		{
			Under[I(P)].push_back(static_cast<int>(B));
		}
	}
	// However the model was laid, it is stood up here: its head up, its toes ahead (-Z).
	const auto At = [this](int B) { return RestIn[I(B)].P; };
	const Vec3 UpWas = (At(HeadBone) - At(Hip)).Normalized();
	const Vec3 AheadWas = Square((At(Toe[L]) - At(Foot[L])) + (At(Toe[R]) - At(Foot[R])), UpWas);
	const Quat Stand = Quat::Look(AheadWas, UpWas).Inverse();
	double Low = 1e9;
	for (Place& P : RestIn)
	{
		P = {(Stand * P.Q).Normalized(), Stand.Turn(P.P)};
	}
	for (int S = 0; S < 2; ++S)
	{
		Low = std::min(Low, At(Toe[S]).Y);
	}
	// (The soles are a little under the toes' bones.)
	const Vec3 Down{0.0, -(Low - 0.035), 0.0};
	for (Place& P : RestIn)
	{
		P.P += Down;
	}

	const auto In = [this](int B, const Vec3& V) { return RestIn[I(B)].Q.Inverse().Turn(V); };
	const Vec3 Ahead{0.0, 0.0, -1.0}, Top{0.0, 1.0, 0.0}, Right{1.0, 0.0, 0.0};
	for (int S = 0; S < 2; ++S)
	{
		const Vec3 A = At(Arm[S]), F = At(Fore[S]), H = At(Hand[S]);
		ArmLong[S] = (F - A).Length();
		ForeLong[S] = (H - F).Length();
		ArmAlong[S] = In(Arm[S], (F - A).Normalized());
		ForeAlong[S] = In(Fore[S], (H - F).Normalized());
		// An elbow bends its forearm ahead when the arm hangs: as the rest pose, a little bent, shows.
		const Vec3 Bend = Quat::Cross((F - A).Normalized(), (H - F).Normalized());
		const Vec3 Hinge = Bend.Length() > 0.05 ? Bend.Normalized() : Square(Top * (S == L ? -1.0 : 1.0), (F - A).Normalized());
		ElbowHinge[S] = In(Arm[S], Hinge);
		ForeHinge[S] = In(Fore[S], Square(Hinge, (H - F).Normalized()));
		const Vec3 T = At(Thigh[S]), C = At(Calf[S]), O = At(Foot[S]);
		ThighLong[S] = (C - T).Length();
		CalfLong[S] = (O - C).Length();
		ThighAlong[S] = In(Thigh[S], (C - T).Normalized());
		CalfAlong[S] = In(Calf[S], (O - C).Normalized());
		KneeHinge[S] = In(Thigh[S], Square(-Right, (C - T).Normalized()));
		CalfHinge[S] = In(Calf[S], Square(-Right, (O - C).Normalized()));
		// The foot flat and straight ahead: its rest turn, the toes' own outward turn taken off.
		const Vec3 Toes = At(Toe[S]) - O;
		const double Out = std::atan2(-Toes.X, -Toes.Z);
		FootFlat[S] = Quat::About(Top, -Out) * RestIn[I(Foot[S])].Q;
		ToeRest[S] = Rest[I(Toe[S])].Q;
		HandAcross[S] = Vec3{S == L ? 1.0 : -1.0, 0.0, 0.0};
	}
	AnkleHigh = 0.5 * (At(Foot[L]).Y + At(Foot[R]).Y);
	FootLong = (At(Toe[L]) - At(Foot[L])).Length();
	HeadAhead = In(HeadBone, Ahead);
	HeadUp = In(HeadBone, Top);
	const int Eyes[2] = {Of(Names, "CC_Base_L_Eye"), Of(Names, "CC_Base_R_Eye")};
	const Vec3 Guess = At(HeadBone) + Vec3{0.032, 0.075, -0.085};
	HeadEye = RestIn[I(HeadBone)].Inverse().At(Eyes[R] >= 0 ? At(Eyes[R]) : Guess);
	Head = HeadBone;
	return true;
}

Hold HoldOf(const std::string& Name)
{
	return Name == "marksman" ? Hold::Marksman : Name == "shotgun" ? Hold::Shotgun : Name == "pistol" ? Hold::Pistol : Name == "bare" ? Hold::Bare : Hold::Rifle;
}

// Read off the models (Tools/pose/bench.sh guns draws them on a ruler).
const Gun& GunOf(Hold Kind)
{
	// (A pistol grip lies in the web of the thumb: the palm on its right side and a little behind it.)
	static const Vec3 Heel = Vec3{-1.0, 0.0, -0.38}.Normalized();
	static const std::array<Gun, 5> All = []
	{
		std::array<Gun, 5> G;
		Gun& Rifle = G[static_cast<size_t>(Hold::Rifle)];
		Rifle.Kind = Hold::Rifle;
		Rifle.Butt = {0.0, 0.012, 0.4155};
		Rifle.Sight = {-0.001, 0.114, 0.0586};
		Rifle.Relief = 0.09;
		Rifle.Muzzle = {0.0, 0.061, -0.42};
		Rifle.Right = {{0.0, -0.040, 0.140}, Vec3{0.0, 0.082, -0.042}.Normalized(), Heel, 0.30, 0.016, 0.023};
		Rifle.Left = {{0.0, -0.034, -0.131}, {0.0, 1.0, 0.0}, Vec3{1.0, 0.0, -0.25}, 0.14, 0.015, 0.015, 0.092};
		Rifle.Trigger = {0.0, -0.008, 0.067};
		Rifle.Magazine = {0.0, -0.13, 0.02};

		Gun& Marksman = G[static_cast<size_t>(Hold::Marksman)];
		Marksman.Kind = Hold::Marksman;
		Marksman.Size = 1.18;
		Marksman.Butt = {0.0, -0.044, 0.199};
		Marksman.Sight = {0.0, 0.1045, -0.012};
		Marksman.Relief = 0.075;
		Marksman.Muzzle = {0.0, 0.043, -0.698};
		Marksman.Right = {{0.0, -0.014, 0.006}, Vec3{0.0, 0.05, -0.042}.Normalized(), Heel, 0.42, 0.018, 0.020};
		Marksman.Left = {{0.0, 0.030, -0.27}, {0.0, 0.0, -1.0}, {0.25, 1.0, 0.0}, 0.55, 0.023, 0.025, 0.078, false};
		Marksman.Trigger = {0.0, -0.014, -0.069};
		Marksman.Magazine = {0.0, -0.075, -0.17};

		Gun& Shotgun = G[static_cast<size_t>(Hold::Shotgun)];
		Shotgun.Kind = Hold::Shotgun;
		Shotgun.Butt = {0.0, -0.066, 0.462};
		Shotgun.Sight = {0.0, 0.040, 0.02};
		Shotgun.Relief = 0.12;
		Shotgun.Muzzle = {0.0, 0.012, -0.555};
		Shotgun.Right = {{0.0, -0.068, 0.161}, Vec3{0.0, 0.1, -0.04}.Normalized(), Heel, 0.30, 0.016, 0.021};
		Shotgun.Left = {{0.0, -0.018, -0.174}, {0.0, 0.0, -1.0}, {0.25, 1.0, 0.0}, 0.55, 0.021, 0.022, 0.078, false};
		Shotgun.Trigger = {0.0, -0.045, 0.089};
		Shotgun.Magazine = {0.0, -0.045, 0.02};

		Gun& Pistol = G[static_cast<size_t>(Hold::Pistol)];
		Pistol.Kind = Hold::Pistol;
		Pistol.bShouldered = false;
		Pistol.Sight = {0.0, 0.087, 0.012};
		Pistol.Relief = 0.5;
		Pistol.Muzzle = {0.0, 0.072, -0.181};
		Pistol.Right = {{0.0, -0.006, 0.0075}, Vec3{0.0, 0.105, -0.0265}.Normalized(), Heel, 0.26, 0.015, 0.024};
		// (The other hand is laid over the first: its palm on the grip's left side.)
		Pistol.Left = {{-0.004, -0.014, -0.010}, Vec3{0.0, 0.105, -0.0265}.Normalized(), Vec3{1.0, 0.0, 0.25}, 0.36, 0.026, 0.040, 0.086};
		Pistol.Trigger = {0.0, 0.025, -0.05};
		Pistol.Magazine = {0.0, -0.075, 0.02};

		G[static_cast<size_t>(Hold::Bare)].Kind = Hold::Bare;
		return G;
	}();
	return All[static_cast<size_t>(Kind)];
}

} // namespace Wow::Body
