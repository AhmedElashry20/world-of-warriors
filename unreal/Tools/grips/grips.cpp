// Where the player's fingers go on what he holds: presses a palm of the first-person arms against a
// weapon's mesh and closes each finger until its glove touches it, so that no hand floats beside a
// grip or sinks into it. Run by Tools/solve_grips.py, which says which grips there are; standard C++
// and the game's own Rules/WowSpace.h only.
//   grips <unreal/Import/Weapons> <asked.txt> <found.txt>
#include "WowSpace.h"

#include <algorithm>
#include <array>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iostream>
#include <map>
#include <memory>
#include <random>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

using namespace Wow;

namespace
{
constexpr double Cell = 0.0022;   // metres of the distance grid
constexpr double Band = 0.014;    // how far from a surface distances are measured
constexpr double Press = 0.0015;  // how far a glove gives where it is pressed

struct Tri
{
	Vec3 A, B, C;
};

double Dist2(const Vec3& P, const Tri& T)
{
	// The nearest point of a triangle (Ericson, Real-Time Collision Detection 5.1.5).
	const Vec3 Ab = T.B - T.A, Ac = T.C - T.A, Ap = P - T.A;
	const double D1 = Ab.Dot(Ap), D2 = Ac.Dot(Ap);
	const auto To = [&P](const Vec3& Q) { const Vec3 D = P - Q; return D.Dot(D); };
	if (D1 <= 0 && D2 <= 0) return To(T.A);
	const Vec3 Bp = P - T.B;
	const double D3 = Ab.Dot(Bp), D4 = Ac.Dot(Bp);
	if (D3 >= 0 && D4 <= D3) return To(T.B);
	const double Vc = D1 * D4 - D3 * D2;
	if (Vc <= 0 && D1 >= 0 && D3 <= 0) return To(T.A + Ab * (D1 / (D1 - D3)));
	const Vec3 Cp = P - T.C;
	const double D5 = Ab.Dot(Cp), D6 = Ac.Dot(Cp);
	if (D6 >= 0 && D5 <= D6) return To(T.C);
	const double Vb = D5 * D2 - D1 * D6;
	if (Vb <= 0 && D2 >= 0 && D6 <= 0) return To(T.A + Ac * (D2 / (D2 - D6)));
	const double Va = D3 * D6 - D5 * D4;
	if (Va <= 0 && D4 - D3 >= 0 && D5 - D6 >= 0) return To(T.B + (T.C - T.B) * ((D4 - D3) / ((D4 - D3) + (D5 - D6))));
	const double Den = Va + Vb + Vc;
	if (std::fabs(Den) < 1e-30) return To(T.A);
	return To(T.A + Ab * (Vb / Den) + Ac * (Vc / Den));
}

double Solid(const Vec3& P, const Tri& T)
{
	const Vec3 A = T.A - P, B = T.B - P, C = T.C - P;
	const double La = A.Length(), Lb = B.Length(), Lc = C.Length();
	return 2.0 * std::atan2(A.Dot(Cross(B, C)), La * Lb * Lc + A.Dot(B) * Lc + B.Dot(C) * La + C.Dot(A) * Lb);
}

template <class F>
void Share(int N, F Do)
{
	const int Hands = std::max(1u, std::thread::hardware_concurrency());
	std::vector<std::thread> All;
	for (int H = 0; H < Hands; ++H)
	{
		All.emplace_back([=] { for (int I = H; I < N; I += Hands) Do(I); });
	}
	for (std::thread& T : All) T.join();
}

// Signed distance to a set of triangles in a box (inside: under 0).
struct Field
{
	Vec3 At;
	int Nx = 0, Ny = 0, Nz = 0;
	std::vector<float> D;

	void Make(const std::vector<Tri>& All, const Vec3& Lo, const Vec3& Hi)
	{
		At = Lo;
		Nx = static_cast<int>((Hi.X - Lo.X) / Cell) + 1;
		Ny = static_cast<int>((Hi.Y - Lo.Y) / Cell) + 1;
		Nz = static_cast<int>((Hi.Z - Lo.Z) / Cell) + 1;
		D.assign(static_cast<size_t>(Nx) * Ny * Nz, static_cast<float>(Band * Band));
		// Distances: each slab of the box for itself.
		Share(Nz, [&](int K) {
			const double Z = At.Z + K * Cell;
			for (const Tri& T : All)
			{
				if (std::min({T.A.Z, T.B.Z, T.C.Z}) > Z + Band || std::max({T.A.Z, T.B.Z, T.C.Z}) < Z - Band) continue;
				const int I0 = std::max(0, static_cast<int>((std::min({T.A.X, T.B.X, T.C.X}) - Band - At.X) / Cell));
				const int I1 = std::min(Nx - 1, static_cast<int>((std::max({T.A.X, T.B.X, T.C.X}) + Band - At.X) / Cell));
				const int J0 = std::max(0, static_cast<int>((std::min({T.A.Y, T.B.Y, T.C.Y}) - Band - At.Y) / Cell));
				const int J1 = std::min(Ny - 1, static_cast<int>((std::max({T.A.Y, T.B.Y, T.C.Y}) + Band - At.Y) / Cell));
				for (int J = J0; J <= J1; ++J)
					for (int I = I0; I <= I1; ++I)
					{
						float& Now = D[Index(I, J, K)];
						const double Q = Dist2({At.X + I * Cell, At.Y + J * Cell, Z}, T);
						if (Q < Now) Now = static_cast<float>(Q);
					}
			}
		});
		// Inside or outside: how much of the sky the triangles fill, seen from there (the winding
		// number: right also where the weapon's parts stand in one another). Far groups as one.
		struct Group { Vec3 Mid; Vec3 Push; double R = 0.0; std::vector<int> In; };
		std::map<std::array<int, 3>, Group> By;
		constexpr double Block = 0.03;
		for (size_t I = 0; I < All.size(); ++I)
		{
			const Vec3 M = (All[I].A + All[I].B + All[I].C) * (1.0 / 3.0);
			By[{static_cast<int>(std::floor(M.X / Block)), static_cast<int>(std::floor(M.Y / Block)), static_cast<int>(std::floor(M.Z / Block))}].In.push_back(static_cast<int>(I));
		}
		std::vector<Group> Groups;
		for (auto& [Key, G] : By)
		{
			for (const int I : G.In)
			{
				G.Mid += (All[I].A + All[I].B + All[I].C) * (1.0 / 3.0 / static_cast<double>(G.In.size()));
				G.Push += Cross(All[I].B - All[I].A, All[I].C - All[I].A) * 0.5;
			}
			for (const int I : G.In)
				for (const Vec3& V : {All[I].A, All[I].B, All[I].C}) G.R = std::max(G.R, (V - G.Mid).Length());
			Groups.push_back(G);
		}
		std::vector<signed char> Sign(D.size(), 0);
		Share(Nz, [&](int K) {
			for (int J = 0; J < Ny; ++J)
				for (int I = 0; I < Nx; ++I)
				{
					const size_t X = Index(I, J, K);
					if (D[X] >= static_cast<float>(Band * Band)) continue;
					const Vec3 P{At.X + I * Cell, At.Y + J * Cell, At.Z + K * Cell};
					double W = 0.0;
					for (const Group& G : Groups)
					{
						const Vec3 R = G.Mid - P;
						const double L = R.Length();
						if (L > 3.0 * G.R + 0.002) W += R.Dot(G.Push) / (L * L * L);
						else for (const int T : G.In) W += Solid(P, All[T]);
					}
					Sign[X] = std::fabs(W) > 0.5 * 4.0 * Math::Pi ? -1 : 1;
				}
		});
		// What is out of reach of every surface is as its neighbour that is not.
		for (int Pass = 0; Pass < 2; ++Pass)
			for (int K = 0; K < Nz; ++K)
				for (int J = 0; J < Ny; ++J)
					for (int Step = 0; Step < Nx; ++Step)
					{
						const int I = Pass ? Nx - 1 - Step : Step;
						const size_t X = Index(I, J, K);
						const int From = Pass ? I + 1 : I - 1;
						if (Sign[X] == 0 && From >= 0 && From < Nx) Sign[X] = Sign[Index(From, J, K)];
					}
		for (size_t I = 0; I < D.size(); ++I) D[I] = std::sqrt(D[I]) * (Sign[I] < 0 ? -1.f : 1.f);
	}
	size_t Index(int I, int J, int K) const { return static_cast<size_t>(K) * Ny * Nx + static_cast<size_t>(J) * Nx + I; }
	double Of(const Vec3& P) const
	{
		const double X = (P.X - At.X) / Cell, Y = (P.Y - At.Y) / Cell, Z = (P.Z - At.Z) / Cell;
		const int I = static_cast<int>(X), J = static_cast<int>(Y), K = static_cast<int>(Z);
		if (X < 0 || Y < 0 || Z < 0 || I + 1 >= Nx || J + 1 >= Ny || K + 1 >= Nz) return Band;
		const double U = X - I, V = Y - J, W = Z - K;
		double Out = 0.0;
		for (int C = 0; C < 8; ++C)
			Out += (C & 1 ? U : 1 - U) * (C & 2 ? V : 1 - V) * (C & 4 ? W : 1 - W) * D[Index(I + (C & 1), J + (C >> 1 & 1), K + (C >> 2 & 1))];
		return Out;
	}
};

struct Bone
{
	std::string Name;
	int Parent = -1;
	Xf Rest;    // in the arms' own space
	Xf Local;   // under its parent
	Vec3 End;
};

struct Skin
{
	Vec3 P, N;
	int B[4];
	double W[4];
	int Main = 0;
};

std::vector<Bone> Bones;
std::vector<Skin> Skins;
std::vector<int> Faces;

int Find(const std::string& Part, char Side)
{
	const std::string Want = Part + "_" + Side;
	for (size_t I = 0; I < Bones.size(); ++I)
		if (Bones[I].Name.compare(0, Want.size(), Want) == 0) return static_cast<int>(I);
	return -1;
}

const char* Fingers[4] = {"point", "middle", "ring", "pink"};

struct Hand
{
	char Side = 'R';
	int Root = -1;
	int Palm = -1;
	int Joint[5][3];              // point, middle, ring, pink, thumb
	double Straight[4][3];        // the turn that takes a joint from its rest to straight (radians)
	std::vector<int> Of;          // the bones of this hand
	std::vector<int> Verts;
	std::vector<std::vector<int>> OnJoint;  // [finger*3+joint] the vertices it carries

	double In() const { return Side == 'R' ? -1.0 : 1.0; }  // which way about Z a finger closes
	double Face() const { return Side == 'R' ? 1.0 : -1.0; }  // the palm looks along +X on the right hand

	void Make(char S)
	{
		Side = S;
		Root = Find("hand", S);
		Palm = Find("palm", S);
		for (int F = 0; F < 4; ++F)
			for (int J = 0; J < 3; ++J) Joint[F][J] = Find(std::string(Fingers[F]) + char('1' + J), S);
		for (int J = 0; J < 3; ++J) Joint[4][J] = Find(std::string("thumb") + char('1' + J), S);
		for (size_t I = 0; I < Bones.size(); ++I)
		{
			int At = static_cast<int>(I);
			while (At >= 0 && At != Root) At = Bones[static_cast<size_t>(At)].Parent;
			if (At == Root) Of.push_back(static_cast<int>(I));
		}
		OnJoint.resize(15);
		for (size_t V = 0; V < Skins.size(); ++V)
		{
			if (std::find(Of.begin(), Of.end(), Skins[V].Main) == Of.end()) continue;
			Verts.push_back(static_cast<int>(V));
			for (int F = 0; F < 5; ++F)
				for (int J = 0; J < 3; ++J)
					if (Joint[F][J] == Skins[V].Main) OnJoint[static_cast<size_t>(F * 3 + J)].push_back(static_cast<int>(V));
		}
		// How far each joint is bent at rest: the angle between one bone and the next about the
		// joint's own Z.
		for (int F = 0; F < 4; ++F)
		{
			Vec3 Before = Bones[static_cast<size_t>(Root)].Rest.R * Vec3{0, 1, 0};
			for (int J = 0; J < 3; ++J)
			{
				const Bone& B = Bones[static_cast<size_t>(Joint[F][J])];
				const Vec3 Along = (B.End - B.Rest.P).Normalized();
				const Vec3 Z = B.Rest.R * Vec3{0, 0, 1};
				const Vec3 A = (Before - Z * Before.Dot(Z)).Normalized();
				const Vec3 C = (Along - Z * Along.Dot(Z)).Normalized();
				const double Bent = std::atan2(Cross(A, C).Dot(Z), A.Dot(C)) * In();
				Straight[F][J] = -Bent;
				Before = Along;
			}
		}
	}
};

// A hand's shape: how far each finger joint is bent (radians from straight), its spread, and the
// thumb's own turns.
struct Shape
{
	double Bend[4][3] = {};
	double Spread[4] = {};
	double Thumb[5] = {};  // its root about X, Z and Y, its two joints about X (from rest)
};

struct Posed
{
	std::vector<Xf> Local;  // by bone (only this hand's are set)
	std::vector<Xf> At;     // in the weapon's space
};

void Pose(const Hand& H, const Xf& Root, const Shape& S, Posed& Out)
{
	if (Out.Local.size() != Bones.size())
	{
		Out.Local.resize(Bones.size());
		Out.At.resize(Bones.size());
		for (size_t I = 0; I < Bones.size(); ++I) Out.Local[I] = Bones[I].Local;
	}
	const double In = H.In();
	for (int F = 0; F < 4; ++F)
		for (int J = 0; J < 3; ++J)
		{
			const size_t B = static_cast<size_t>(H.Joint[F][J]);
			Quat Q = Quat::About({0, 0, 1}, In * (H.Straight[F][J] + S.Bend[F][J]));
			if (J == 0) Q = Quat::About({1, 0, 0}, S.Spread[F] * H.Face()) * Q;
			Out.Local[B].R = Bones[B].Local.R * Q;
		}
	const size_t T1 = static_cast<size_t>(H.Joint[4][0]), T2 = static_cast<size_t>(H.Joint[4][1]), T3 = static_cast<size_t>(H.Joint[4][2]);
	Out.Local[T1].R = Bones[T1].Local.R * Quat::About({1, 0, 0}, S.Thumb[0]) * Quat::About({0, 0, 1}, S.Thumb[1] * H.Face()) * Quat::About({0, 1, 0}, S.Thumb[2] * H.Face());
	Out.Local[T2].R = Bones[T2].Local.R * Quat::About({1, 0, 0}, S.Thumb[3]);
	Out.Local[T3].R = Bones[T3].Local.R * Quat::About({1, 0, 0}, S.Thumb[4]);
	for (const int B : H.Of)
		Out.At[static_cast<size_t>(B)] = B == H.Root ? Root : Out.At[static_cast<size_t>(Bones[static_cast<size_t>(B)].Parent)] * Out.Local[static_cast<size_t>(B)];
}

Vec3 Where(const Hand& H, const Posed& P, int V, Vec3* Normal = nullptr)
{
	const Skin& S = Skins[static_cast<size_t>(V)];
	Vec3 Out;
	double Sum = 0.0;
	for (int K = 0; K < 4; ++K)
	{
		if (S.W[K] <= 0.0) continue;
		const int B = S.B[K];
		// (The forearm goes on as the hand does: a grip is solved without its arm.)
		const bool bMine = std::find(H.Of.begin(), H.Of.end(), B) != H.Of.end();
		const int Use = bMine ? B : H.Root;
		Out += (P.At[static_cast<size_t>(Use)] * (Bones[static_cast<size_t>(Use)].Rest.Back() * S.P)) * S.W[K];
		Sum += S.W[K];
	}
	if (Normal) *Normal = P.At[static_cast<size_t>(S.Main)].R * (Bones[static_cast<size_t>(S.Main)].Rest.R.Back() * S.N);
	return Out * (1.0 / Sum);
}

struct Asked
{
	std::string Name, Gun, With;
	char Side = 'R';
	Vec3 Palm, Along, Face;
	double Loose = 1.0;        // how far the palm may stray from where it was asked to be
	double Open[3] = {0, 10, 5};
	double Most[3] = {85, 100, 65};
	double Ratio[3] = {1.0, 1.15, 0.75};
	double SpreadBy = 0.0;
	std::string Thumb = "wrap";
	Vec3 ThumbTo;
	Vec3 Trigger;
	bool bTrigger = false;
	Vec3 Idle;
	bool bHeld = false;  // the fingers stay as opened: nothing to close on
	double Set[5] = {0, 0, 0, 0, 0};  // the thumb's own turns to begin from
	std::vector<std::string> But;
	double Curl[4] = {0, 0, 0, 0};   // a finger held short of its close (its share of the way), 0 none
};

struct Found
{
	Xf Root;
	Shape S;
	Shape Pointing;  // with the finger off the trigger, along the weapon
	double Gap = 0.0, Deep = 0.0;
};

std::map<std::string, std::vector<std::pair<std::string, std::vector<Tri>>>> Guns;

void ReadGun(const std::string& Dir, const std::string& Key)
{
	if (Guns.count(Key)) return;
	std::ifstream F(Dir + "/shape_" + Key + ".bin", std::ios::binary);
	auto Int = [&F] { int32_t V = 0; F.read(reinterpret_cast<char*>(&V), 4); return V; };
	auto& G = Guns[Key];
	const int N = Int();
	for (int P = 0; P < N && F; ++P)
	{
		std::string Name(static_cast<size_t>(Int()), ' ');
		F.read(Name.data(), static_cast<std::streamsize>(Name.size()));
		const int T = Int();
		std::vector<float> V(static_cast<size_t>(T) * 9);
		F.read(reinterpret_cast<char*>(V.data()), static_cast<std::streamsize>(V.size() * 4));
		std::vector<Tri> Tris;
		for (int I = 0; I < T; ++I)
		{
			const float* Q = &V[static_cast<size_t>(I) * 9];
			Tris.push_back({{Q[0], Q[1], Q[2]}, {Q[3], Q[4], Q[5]}, {Q[6], Q[7], Q[8]}});
		}
		G.push_back({Name, Tris});
	}
	if (G.empty()) { std::cerr << "no shape " << Key << "\n"; exit(1); }
}

double Sq(double X) { return X * X; }

double Pull(double D, double Far) { return D > 0 ? Sq(std::min(D, Far)) : 5.0 * D * D; }

Found Solve(const Hand& H, const Asked& A, const Field& F, uint64_t Seed)
{
	Found Out;
	const Quat Q = Quat::Facing(A.Along, A.Face * H.Face());
	const double Size = (Bones[static_cast<size_t>(H.Joint[1][0])].Rest.P - Bones[static_cast<size_t>(H.Root)].Rest.P).Length();
	// The palm's middle, in the hand's own space: 0.62 of the way to the knuckles, on its face.
	std::vector<int> PalmSkin, BackSkin;
	const Xf RootBack = Bones[static_cast<size_t>(H.Root)].Rest.Back();
	Vec3 Mid;
	double N = 0.0;
	for (const int V : H.Verts)
	{
		const Vec3 P = RootBack * Skins[static_cast<size_t>(V)].P;
		const Vec3 Nv = RootBack.R * Skins[static_cast<size_t>(V)].N;
		const int M = Skins[static_cast<size_t>(V)].Main;
		if (M != H.Root && M != H.Palm) { if (M == H.Joint[4][0]) BackSkin.push_back(V); continue; }
		if (Nv.X * H.Face() > 0.45 && P.Y > 0.32 * Size && P.Y < 1.05 * Size)
		{
			PalmSkin.push_back(V);
			if (P.Y > 0.5 * Size && P.Y < 0.75 * Size) { Mid += P; N += 1.0; }
		}
		else BackSkin.push_back(V);
	}
	Mid = Mid * (1.0 / N);
	const Vec3 Knuckle = RootBack * Bones[static_cast<size_t>(H.Joint[1][0])].Rest.P;
	Mid.Z = Knuckle.Z;
	const Xf Start{Q, A.Palm - Q * Mid};
	std::mt19937_64 Rng(Seed);
	std::normal_distribution<double> G(0.0, 1.0);
	Shape Opened;
	for (int I = 0; I < 4; ++I)
	{
		for (int J = 0; J < 3; ++J) Opened.Bend[I][J] = Math::Radians(A.Open[J]);
		Opened.Spread[I] = Math::Radians(A.SpreadBy) * (1.5 - I);
	}
	for (int I = 0; I < 5; ++I) Opened.Thumb[I] = A.Set[I];
	Posed P;
	Pose(H, Start, Opened, P);
	const auto PalmCost = [&](const Xf& At, const Quat& Turn, const Vec3& Shift) {
		// (Palm and thumb root move as one with the hand: their places once, moved.)
		double E = 0.0;
		const Xf D = At * Bones[static_cast<size_t>(H.Root)].Rest.Back();
		for (const int V : PalmSkin) E += Pull(F.Of(D * Skins[static_cast<size_t>(V)].P) + Press * 0.6, 0.011) / static_cast<double>(PalmSkin.size());
		double Bad = 0.0;
		for (const int V : BackSkin) { const double X = F.Of(D * Skins[static_cast<size_t>(V)].P) + Press; if (X < 0) Bad += X * X; }
		E += 12.0 * Bad / static_cast<double>(BackSkin.size());
		const double Loose = std::max(A.Loose, 0.01);
		E += 2.2e-6 * (Sq(Shift.Length() / (0.012 * Loose)) + Sq(2.0 * std::acos(std::min(1.0, std::fabs(Turn.W))) / (0.16 * Loose)));
		return E;
	};
	Vec3 Shift;
	Quat Turn;
	Xf Best = Start;
	double Least = PalmCost(Start, Turn, Shift);
	if (A.Loose > 0.0)
	{
		double Big = 1.0;
		for (int I = 0; I < 7000; ++I)
		{
			Big = I < 2500 ? 1.0 : I < 5000 ? 0.3 : 0.08;
			const Vec3 S2 = Shift + Vec3{G(Rng), G(Rng), G(Rng)} * (0.006 * Big);
			const Quat T2 = (Turn * Quat::About({G(Rng), G(Rng), G(Rng)}, G(Rng) * 0.09 * Big)).Unit();
			const Xf At{Q * T2, A.Palm + S2 - Q * T2 * Mid};
			const double E = PalmCost(At, T2, S2);
			if (E < Least) { Least = E; Best = At; Shift = S2; Turn = T2; }
		}
	}
	Out.Root = Best;
	Out.S = Opened;
	// The fingers: all their joints together, each stopped as its bone, or one beyond it, touches.
	if (!A.bHeld)
	{
		const double Step = Math::Radians(1.0);
		for (int Fi = 0; Fi < 4; ++Fi)
		{
			bool bStopped[3] = {false, false, false};
			const auto Depth = [&](int J) {
				double D = 1.0;
				for (const int V : H.OnJoint[static_cast<size_t>(Fi * 3 + J)]) D = std::min(D, F.Of(Where(H, P, V)));
				return D;
			};
			Pose(H, Best, Out.S, P);
			double Was[3] = {Depth(0), Depth(1), Depth(2)};
			for (int I = 0; I < 160; ++I)
			{
				bool bMoved = false;
				for (int J = 0; J < 3; ++J)
				{
					if (bStopped[J]) continue;
					const double Keep = Out.S.Bend[Fi][J];
					const double Limit = Math::Radians(A.Most[J] * (A.Curl[Fi] > 0.0 ? A.Curl[Fi] : 1.0));
					const double Next = std::min(Limit, Keep + Step * A.Ratio[J]);
					if (Next <= Keep) { bStopped[J] = true; continue; }
					Out.S.Bend[Fi][J] = Next;
					Pose(H, Best, Out.S, P);
					double Now[3] = {1, 1, 1};
					int Hit = -1;
					for (int K = J; K < 3; ++K)
					{
						Now[K] = Depth(K);
						if (Now[K] < -Press && Now[K] < Was[K] - 1e-6) { Hit = K; break; }
					}
					if (Hit >= 0)
					{
						Out.S.Bend[Fi][J] = Keep;
						Pose(H, Best, Out.S, P);
						for (int K = 0; K <= std::min(Hit, J); ++K) bStopped[K] = true;
						continue;
					}
					for (int K = J; K < 3; ++K) Was[K] = Now[K];
					bMoved = true;
				}
				if (!bMoved) break;
			}
		}
	}
	const auto Search = [&](int Rounds, auto Try, auto Cost, Shape& S) {
		double Low = Cost(S);
		for (int I = 0; I < Rounds; ++I)
		{
			const double Wide = I < Rounds / 3 ? 1.0 : I < 2 * Rounds / 3 ? 0.35 : 0.1;
			Shape One = S;
			Try(One, Wide);
			const double E = Cost(One);
			if (E < Low) { Low = E; S = One; }
		}
		return Low;
	};
	const auto Into = [&](int Fi, double Give) {
		double E = 0.0;
		for (int J = 0; J < 3; ++J)
			for (const int V : H.OnJoint[static_cast<size_t>(Fi * 3 + J)])
			{
				const double D = F.Of(Where(H, P, V)) + Give;
				if (D < 0) E += D * D;
			}
		return E;
	};
	// The pad of a finger's end: the middle of its last bone's skin on the closing side.
	const auto Pad = [&](int Fi) {
		Vec3 Sum;
		double K = 0.0;
		const Xf& Last = P.At[static_cast<size_t>(H.Joint[Fi][2])];
		for (const int V : H.OnJoint[static_cast<size_t>(Fi * 3 + 2)])
		{
			Vec3 Nv;
			const Vec3 W = Where(H, P, V, &Nv);
			const Vec3 L = Last.R.Back() * Nv;
			if ((Fi < 4 ? L.X * H.Face() : L.Z * -1.0) > 0.5) { Sum += W; K += 1.0; }
		}
		return K > 0 ? Sum * (1.0 / K) : Last.P;
	};
	if (A.Thumb != "rest")
	{
		static const double Free[5] = {0.5, 0.5, 0.4, 0.6, 0.6};
		const bool bWrap = A.Thumb == "wrap";
		const auto Cost = [&](const Shape& S) {
			Pose(H, Best, S, P);
			double E = 6000.0 * Into(4, Press);
			for (int I = 0; I < 5; ++I) E += 0.004 * Sq(S.Thumb[I] / Free[I]);
			double Near = 0.0;
			for (int J = 1; J < 3; ++J)
			{
				double D = Band;
				for (const int V : H.OnJoint[static_cast<size_t>(12 + J)]) D = std::min(D, F.Of(Where(H, P, V)));
				Near += Sq(std::max(D, 0.0) / 0.01);
			}
			E += (bWrap ? 0.03 : 0.05) * Near;
			if (A.Thumb == "over")
			{
				// Across the closed fingers, as a fist is made.
				const auto At = [&](int Fi, int J) { return P.At[static_cast<size_t>(H.Joint[Fi][J])].P; };
				const Vec3 Knuckles = (At(0, 1) + At(0, 2) + At(1, 1) + At(1, 2)) * 0.25 + A.Face.Normalized() * 0.013;
				const Vec3 First = P.At[static_cast<size_t>(H.Joint[4][2])].P;
				const Vec3 Tip = First + P.At[static_cast<size_t>(H.Joint[4][2])].R * Vec3{0, 0.022, 0};
				E += 0.5 * Sq((Tip - Knuckles).Length() / 0.02);
				const Vec3 Side = (At(0, 1) + At(0, 0)) * 0.5 + A.Face.Normalized() * 0.012;
				E += 0.15 * Sq((First - Side).Length() / 0.02);
			}
			if (A.ThumbTo.Length() > 0.0)
			{
				const Vec3 Tip = P.At[static_cast<size_t>(H.Joint[4][2])].P + P.At[static_cast<size_t>(H.Joint[4][2])].R * Vec3{0, 0.02, 0} - P.At[static_cast<size_t>(H.Joint[4][0])].P;
				E += 0.05 * (1.0 - Tip.Normalized().Dot(A.ThumbTo.Normalized()));
			}
			return E;
		};
		Search(2600, [&](Shape& S, double Wide) {
			for (int I = 0; I < 5; ++I)
			{
				S.Thumb[I] = Math::Clamp(S.Thumb[I] + G(Rng) * 0.35 * Wide, -Free[I] * (A.Thumb == "over" ? 2.6 : 1.7), Free[I] * (A.Thumb == "over" ? 2.6 : 1.7));
			}
			S.Thumb[3] = Math::Clamp(S.Thumb[3], -0.35, 1.1);
			S.Thumb[4] = Math::Clamp(S.Thumb[4], -0.35, 1.1);
		}, Cost, Out.S);
	}
	Out.Pointing = Out.S;
	if (A.bTrigger)
	{
		const auto Finger = [&](const Vec3& To, double Give, bool bAlong) {
			return [&, To, Give, bAlong](const Shape& S) {
				Pose(H, Best, S, P);
				double E = Sq((Pad(0) - To).Length() / 0.004) * 0.02 + 5000.0 * Into(0, Give);
				E += 0.02 * Sq(S.Spread[0] / 0.35) + (bAlong ? 0.15 * (Sq(S.Bend[0][1]) + Sq(S.Bend[0][2])) : 0.02 * Sq(S.Bend[0][2] - 0.55 * S.Bend[0][1]));
				return E;
			};
		};
		const auto Try = [&](Shape& S, double Wide) {
			S.Bend[0][0] = Math::Clamp(S.Bend[0][0] + G(Rng) * 0.4 * Wide, -0.35, 1.4);
			S.Bend[0][1] = Math::Clamp(S.Bend[0][1] + G(Rng) * 0.4 * Wide, 0.0, 1.75);
			S.Bend[0][2] = Math::Clamp(S.Bend[0][2] + G(Rng) * 0.3 * Wide, 0.0, 1.1);
			S.Spread[0] = Math::Clamp(S.Spread[0] + G(Rng) * 0.15 * Wide, -0.4, 0.4);
		};
		Shape On = Out.S;
		On.Bend[0][0] = 0.3; On.Bend[0][1] = 0.6; On.Bend[0][2] = 0.3;
		Search(4000, Try, Finger(A.Trigger, 0.002, false), On);
		Out.S = On;
		Shape Off = On;
		Off.Bend[0][0] = 0.1; Off.Bend[0][1] = 0.15; Off.Bend[0][2] = 0.1;
		Search(4000, Try, Finger(A.Idle, 0.001, true), Off);
		Out.Pointing = Off;
	}
	// How well it holds: the palm's middling distance, and the deepest any glove goes in.
	Pose(H, Best, Out.S, P);
	double Sum = 0.0;
	for (const int V : PalmSkin) Sum += std::max(0.0, F.Of(Where(H, P, V)));
	Out.Gap = Sum / static_cast<double>(PalmSkin.size());
	for (const int V : H.Verts) Out.Deep = std::min(Out.Deep, F.Of(Where(H, P, V)));
	return Out;
}

} // namespace

int main(int Count, char** Args)
{
	if (Count < 4) return 1;
	const std::string Dir = Args[1];
	{
		std::ifstream In(Dir + "/bones.txt");
		std::string Name;
		while (In >> Name)
		{
			Bone B;
			B.Name = Name;
			Vec3 X, Y, Z;
			In >> B.Parent >> B.Rest.P.X >> B.Rest.P.Y >> B.Rest.P.Z >> X.X >> X.Y >> X.Z >> Y.X >> Y.Y >> Y.Z >> Z.X >> Z.Y >> Z.Z >> B.End.X >> B.End.Y >> B.End.Z;
			B.Rest.R = Quat::Axes(X, Y, Z);
			B.Local = B.Parent >= 0 ? Bones[static_cast<size_t>(B.Parent)].Rest.Back() * B.Rest : B.Rest;
			Bones.push_back(B);
		}
		std::ifstream F(Dir + "/arms_skin.bin", std::ios::binary);
		int32_t N = 0;
		F.read(reinterpret_cast<char*>(&N), 4);
		for (int I = 0; I < N; ++I)
		{
			float V[6];
			F.read(reinterpret_cast<char*>(V), 24);
			Skin S;
			S.P = {V[0], V[1], V[2]};
			S.N = {V[3], V[4], V[5]};
			double Most = -1.0;
			for (int K = 0; K < 4; ++K)
			{
				int32_t B;
				float W;
				F.read(reinterpret_cast<char*>(&B), 4);
				F.read(reinterpret_cast<char*>(&W), 4);
				S.B[K] = B;
				S.W[K] = W;
				if (W > Most) { Most = W; S.Main = B; }
			}
			Skins.push_back(S);
		}
		F.read(reinterpret_cast<char*>(&N), 4);
		Faces.resize(static_cast<size_t>(N) * 3);
		F.read(reinterpret_cast<char*>(Faces.data()), static_cast<std::streamsize>(Faces.size() * 4));
	}
	Hand Right, Left;
	Right.Make('R');
	Left.Make('L');
	std::map<std::string, std::pair<Asked, Found>> Done;
	std::ifstream In(Args[2]);
	std::ofstream Out(Args[3]);
	std::string Line;
	while (std::getline(In, Line))
	{
		std::istringstream T(Line);
		Asked A;
		std::string Key;
		if (!(T >> Key) || Key != "grip") continue;
		T >> A.Name >> A.Gun >> A.Side;
		while (T >> Key)
		{
			const auto V3 = [&T](Vec3& V) { T >> V.X >> V.Y >> V.Z; };
			if (Key == "palm") V3(A.Palm);
			else if (Key == "along") V3(A.Along);
			else if (Key == "face") V3(A.Face);
			else if (Key == "loose") T >> A.Loose;
			else if (Key == "open") T >> A.Open[0] >> A.Open[1] >> A.Open[2];
			else if (Key == "most") T >> A.Most[0] >> A.Most[1] >> A.Most[2];
			else if (Key == "ratio") T >> A.Ratio[0] >> A.Ratio[1] >> A.Ratio[2];
			else if (Key == "curl") T >> A.Curl[0] >> A.Curl[1] >> A.Curl[2] >> A.Curl[3];
			else if (Key == "spread") T >> A.SpreadBy;
			else if (Key == "thumb") T >> A.Thumb;
			else if (Key == "thumbto") V3(A.ThumbTo);
			else if (Key == "trigger") { V3(A.Trigger); V3(A.Idle); A.bTrigger = true; }
			else if (Key == "held") A.bHeld = true;
			else if (Key == "set") T >> A.Set[0] >> A.Set[1] >> A.Set[2] >> A.Set[3] >> A.Set[4];
			else if (Key == "but") { std::string B; T >> B; A.But.push_back(B); }
			else if (Key == "with") T >> A.With;
			else { std::cerr << "unknown word " << Key << "\n"; return 1; }
		}
		ReadGun(Dir, A.Gun);
		std::vector<Tri> All;
		Vec3 Lo{1, 1, 1}, Hi{-1, -1, -1};
		const Vec3 Mid = A.Palm;
		for (const auto& [Name, Tris] : Guns[A.Gun])
		{
			if (std::find(A.But.begin(), A.But.end(), Name) != A.But.end()) continue;
			All.insert(All.end(), Tris.begin(), Tris.end());
		}
		// (A pistol's second hand closes on the first one as well.)
		if (!A.With.empty())
		{
			const auto& [Ask, Got] = Done.at(A.With);
			const Hand& Other = Ask.Side == 'R' ? Right : Left;
			Posed P;
			Pose(Other, Got.Root, Got.S, P);
			std::vector<Vec3> At(Skins.size());
			std::vector<char> Mine(Skins.size(), 0);
			for (const int V : Other.Verts) { At[static_cast<size_t>(V)] = Where(Other, P, V); Mine[static_cast<size_t>(V)] = 1; }
			for (size_t I = 0; I + 2 < Faces.size(); I += 3)
				if (Mine[static_cast<size_t>(Faces[I])] && Mine[static_cast<size_t>(Faces[I + 1])] && Mine[static_cast<size_t>(Faces[I + 2])])
					All.push_back({At[static_cast<size_t>(Faces[I])], At[static_cast<size_t>(Faces[I + 1])], At[static_cast<size_t>(Faces[I + 2])]});
		}
		Lo = Mid - Vec3{0.13, 0.14, 0.14};
		Hi = Mid + Vec3{0.13, 0.14, 0.14};
		std::vector<Tri> Near;
		Field F;
		F.Make(All, Lo, Hi);
		const Hand& H = A.Side == 'R' ? Right : Left;
		const Found Got = Solve(H, A, F, Math::HashString(A.Name));
		Done[A.Name] = {A, Got};
		std::printf("%-22s palm %.1f mm off, deepest %.1f mm in; bends", A.Name.c_str(), Got.Gap * 1000.0, Got.Deep * -1000.0);
		for (int Fi = 0; Fi < 4; ++Fi)
			std::printf(" %.0f/%.0f/%.0f", Got.S.Bend[Fi][0] * 57.3, Got.S.Bend[Fi][1] * 57.3, Got.S.Bend[Fi][2] * 57.3);
		std::printf(" thumb %.2f %.2f %.2f %.2f %.2f\n", Got.S.Thumb[0], Got.S.Thumb[1], Got.S.Thumb[2], Got.S.Thumb[3], Got.S.Thumb[4]);
		std::fflush(stdout);
		// The hand's own place in the weapon's space, then its fifteen finger bones' turns under their
		// parents; the same again with the finger off the trigger.
		for (int Way = 0; Way < (A.bTrigger ? 2 : 1); ++Way)
		{
			Posed P;
			Pose(H, Got.Root, Way ? Got.Pointing : Got.S, P);
			Out << (Way ? A.Name + "_off" : A.Name) << ' ' << A.Side << ' ' << Got.Root.P.X << ' ' << Got.Root.P.Y << ' ' << Got.Root.P.Z << ' '
				<< Got.Root.R.X << ' ' << Got.Root.R.Y << ' ' << Got.Root.R.Z << ' ' << Got.Root.R.W;
			for (int Fi = 0; Fi < 5; ++Fi)
				for (int J = 0; J < 3; ++J)
				{
					const Quat R = P.Local[static_cast<size_t>(H.Joint[Fi][J])].R;
					Out << ' ' << R.X << ' ' << R.Y << ' ' << R.Z << ' ' << R.W;
				}
			Out << '\n';
		}
	}
	return 0;
}
