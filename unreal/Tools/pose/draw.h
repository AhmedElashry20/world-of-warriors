// The bench's drawing: a small software renderer (no engine, no graphics card), so that a change to
// the way the soldier is posed is seen in a second or two. Reads the models Tools/export_soldier.sh
// writes (glTF .glb) and the clips Tools/import_epic.py dumps.
#pragma once

#include "Rules/WowJson.h"
#include "Rules/WowPose.h"

#include <zlib.h>

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <map>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

namespace Bench
{

using Wow::Place;
using Wow::Quat;
using Wow::Vec3;

inline std::string Read(const std::string& Path)
{
	std::ifstream F(Path, std::ios::binary);
	std::stringstream S;
	S << F.rdbuf();
	return S.str();
}

struct Vertex
{
	Vec3 P, N;
	int Bone[4] = {0, 0, 0, 0};
	double Weight[4] = {0, 0, 0, 0};
};

struct Part
{
	std::vector<Vertex> V;
	std::vector<uint32_t> I;
	Vec3 Colour{0.5, 0.5, 0.5};
	std::string Name;
};

struct Model
{
	std::vector<Part> Parts;
	std::vector<std::string> Bones;
	std::vector<int> Parent;
	std::vector<Place> Rest;      // in the parent
	std::vector<Place> Unbind;    // from the body to the bone, at the bind
	std::map<std::string, std::vector<std::vector<Place>>> Clips;  // frames of bones in their parents
	std::map<std::string, double> Seconds;
};

// A clip as numbers: frames of every bone in its parent, by the skeleton's bones.
struct Clip
{
	double Seconds = 0.0;
	std::vector<std::vector<Place>> Frames;
	bool Loops = true;
};

class Glb
{
public:
	Wow::Json::Value J;
	std::string Bin;

	explicit Glb(const std::string& Path)
	{
		const std::string F = Read(Path);
		uint32_t N = 0;
		std::memcpy(&N, F.data() + 12, 4);
		Wow::Json::Parse(F.substr(20, N), J);
		Bin = F.substr(20 + N + 8);
	}

	std::vector<double> Numbers(int Accessor, int& Wide) const
	{
		const auto& A = J["accessors"].At(static_cast<size_t>(Accessor));
		const auto& B = J["bufferViews"].At(static_cast<size_t>(A["bufferView"].N));
		const std::string T = A["type"].S;
		Wide = T == "SCALAR" ? 1 : T == "VEC2" ? 2 : T == "VEC3" ? 3 : T == "VEC4" ? 4 : 16;
		const int Kind = static_cast<int>(A["componentType"].N);
		const int Size = Kind == 5126 || Kind == 5125 ? 4 : Kind == 5123 || Kind == 5122 ? 2 : 1;
		const size_t Count = static_cast<size_t>(A["count"].N);
		const size_t Step = B["byteStride"].N > 0 ? static_cast<size_t>(B["byteStride"].N) : static_cast<size_t>(Size * Wide);
		const size_t From = static_cast<size_t>(B["byteOffset"].N + A["byteOffset"].N);
		const bool bShare = A["normalized"].B;
		std::vector<double> Out;
		Out.reserve(Count * static_cast<size_t>(Wide));
		for (size_t K = 0; K < Count; ++K)
		{
			for (int C = 0; C < Wide; ++C)
			{
				const char* At = Bin.data() + From + K * Step + static_cast<size_t>(C * Size);
				double V = 0.0;
				if (Kind == 5126) { float X; std::memcpy(&X, At, 4); V = static_cast<double>(X); }
				else if (Kind == 5125) { uint32_t X; std::memcpy(&X, At, 4); V = X; }
				else if (Kind == 5123) { uint16_t X; std::memcpy(&X, At, 2); V = bShare ? X / 65535.0 : X; }
				else { const uint8_t X = static_cast<uint8_t>(*At); V = bShare ? X / 255.0 : X; }
				Out.push_back(V);
			}
		}
		return Out;
	}
};

inline Vec3 ColourOf(const std::string& Name)
{
	static const std::vector<std::pair<std::string, Vec3>> Known = {
		{"Head", {0.62, 0.42, 0.32}}, {"Helmet", {0.23, 0.27, 0.18}}, {"Plate", {0.27, 0.30, 0.22}}, {"Gloves", {0.75, 0.45, 0.15}}, {"Pouches", {0.20, 0.23, 0.17}},
		{"Boots", {0.26, 0.18, 0.12}}, {"Kitel", {0.62, 0.56, 0.42}}, {"Pants", {0.50, 0.46, 0.34}}, {"SunGlusses", {0.05, 0.05, 0.08}}, {"Eye", {0.9, 0.9, 0.9}}};
	for (const auto& K : Known)
	{
		if (Name.find(K.first) != std::string::npos)
		{
			return K.second;
		}
	}
	return {0.12, 0.13, 0.15};
}

inline Model Load(const std::string& Path)
{
	Model M;
	const Glb G(Path);
	const auto& Nodes = G.J["nodes"];
	const auto& Skin = G.J["skins"].At(0);
	std::map<int, int> BoneOf;
	const auto PlaceOf = [](const Wow::Json::Value& N)
	{
		Place P;
		if (N["translation"].Size() == 3) P.P = {N["translation"].At(0).N, N["translation"].At(1).N, N["translation"].At(2).N};
		if (N["rotation"].Size() == 4) P.Q = Quat{N["rotation"].At(0).N, N["rotation"].At(1).N, N["rotation"].At(2).N, N["rotation"].At(3).N}.Normalized();
		return P;
	};
	if (Skin["joints"].Size() > 0)
	{
		std::vector<int> ParentNode(Nodes.Size(), -1);
		for (size_t I = 0; I < Nodes.Size(); ++I)
		{
			for (size_t C = 0; C < Nodes.At(I)["children"].Size(); ++C)
			{
				ParentNode[static_cast<size_t>(Nodes.At(I)["children"].At(C).N)] = static_cast<int>(I);
			}
		}
		int Wide = 0;
		const std::vector<double> Binds = G.Numbers(static_cast<int>(Skin["inverseBindMatrices"].N), Wide);
		for (size_t I = 0; I < Skin["joints"].Size(); ++I)
		{
			BoneOf[static_cast<int>(Skin["joints"].At(I).N)] = static_cast<int>(I);
		}
		for (size_t I = 0; I < Skin["joints"].Size(); ++I)
		{
			const int Node = static_cast<int>(Skin["joints"].At(I).N);
			M.Bones.push_back(Nodes.At(static_cast<size_t>(Node))["name"].S);
			const auto It = BoneOf.find(ParentNode[static_cast<size_t>(Node)]);
			M.Parent.push_back(It == BoneOf.end() ? -1 : It->second);
			M.Rest.push_back(PlaceOf(Nodes.At(static_cast<size_t>(Node))));
			const double* B = &Binds[I * 16];
			M.Unbind.push_back({Quat::Of({B[0], B[1], B[2]}, {B[4], B[5], B[6]}, {B[8], B[9], B[10]}), {B[12], B[13], B[14]}});
		}
		for (size_t A = 0; A < G.J["animations"].Size(); ++A)
		{
			const auto& An = G.J["animations"].At(A);
			auto& Frames = M.Clips[An["name"].S];
			for (size_t C = 0; C < An["channels"].Size(); ++C)
			{
				const auto& Ch = An["channels"].At(C);
				const auto Bone = BoneOf.find(static_cast<int>(Ch["target"]["node"].N));
				if (Bone == BoneOf.end())
				{
					continue;
				}
				const auto& Sampler = An["samplers"].At(static_cast<size_t>(Ch["sampler"].N));
				const std::vector<double> T = G.Numbers(static_cast<int>(Sampler["input"].N), Wide);
				const std::vector<double> V = G.Numbers(static_cast<int>(Sampler["output"].N), Wide);
				M.Seconds[An["name"].S] = std::max(M.Seconds[An["name"].S], T.back());
				if (Frames.size() < T.size())
				{
					Frames.resize(T.size(), Frames.empty() ? M.Rest : Frames.back());
				}
				for (size_t K = 0; K < Frames.size(); ++K)
				{
					const size_t At = std::min(K, T.size() - 1) * static_cast<size_t>(Wide);
					Place& P = Frames[K][static_cast<size_t>(Bone->second)];
					if (Ch["target"]["path"].S == "translation") P.P = {V[At], V[At + 1], V[At + 2]};
					else if (Ch["target"]["path"].S == "rotation") P.Q = Quat{V[At], V[At + 1], V[At + 2], V[At + 3]}.Normalized();
				}
			}
		}
	}
	for (size_t Me = 0; Me < G.J["meshes"].Size(); ++Me)
	{
		const auto& Prims = G.J["meshes"].At(Me)["primitives"];
		for (size_t Pr = 0; Pr < Prims.Size(); ++Pr)
		{
			const auto& A = Prims.At(Pr)["attributes"];
			Part P;
			P.Name = G.J["materials"].At(static_cast<size_t>(Prims.At(Pr)["material"].N))["name"].S;
			P.Colour = ColourOf(P.Name);
			int Wide = 0;
			const std::vector<double> Pos = G.Numbers(static_cast<int>(A["POSITION"].N), Wide);
			const std::vector<double> Nor = G.Numbers(static_cast<int>(A["NORMAL"].N), Wide);
			P.V.resize(Pos.size() / 3);
			for (size_t I = 0; I < P.V.size(); ++I)
			{
				P.V[I].P = {Pos[I * 3], Pos[I * 3 + 1], Pos[I * 3 + 2]};
				P.V[I].N = {Nor[I * 3], Nor[I * 3 + 1], Nor[I * 3 + 2]};
			}
			if (A["JOINTS_0"].K == Wow::Json::Value::Kind::Number)
			{
				const std::vector<double> Jo = G.Numbers(static_cast<int>(A["JOINTS_0"].N), Wide);
				const std::vector<double> We = G.Numbers(static_cast<int>(A["WEIGHTS_0"].N), Wide);
				for (size_t I = 0; I < P.V.size(); ++I)
				{
					for (size_t K = 0; K < 4; ++K)
					{
						P.V[I].Bone[K] = static_cast<int>(Jo[I * 4 + K]);
						P.V[I].Weight[K] = We[I * 4 + K];
					}
				}
			}
			for (const double D : G.Numbers(static_cast<int>(Prims.At(Pr)["indices"].N), Wide))
			{
				P.I.push_back(static_cast<uint32_t>(D));
			}
			M.Parts.push_back(std::move(P));
		}
	}
	return M;
}

// Tools/import_epic.py's dump, in the engine's axes (X, Z up, cm): read into the rules'.
inline Clip LoadClip(const std::string& Path, const std::vector<std::string>& Bones, const std::vector<Place>& Rest, std::vector<std::string>* Own = nullptr)
{
	Clip C;
	const std::string F = Read(Path);
	if (F.empty())
	{
		std::fprintf(stderr, "no clip %s\n", Path.c_str());
		return C;
	}
	const size_t L1 = F.find('\n'), L2 = F.find('\n', L1 + 1);
	int NB = 0, NF = 0;
	std::sscanf(F.c_str(), "%d %d %lf", &NB, &NF, &C.Seconds);
	std::vector<std::string> Names;
	std::stringstream S(F.substr(L1 + 1, L2 - L1 - 1));
	for (std::string N; S >> N;)
	{
		Names.push_back(N);
	}
	if (Own)
	{
		*Own = Names;
	}
	const std::vector<std::string>& Into = Own ? Names : Bones;
	const float* D = reinterpret_cast<const float*>(F.data() + L2 + 1);
	std::vector<float> Raw((F.size() - L2 - 1) / 4);
	std::memcpy(Raw.data(), D, Raw.size() * 4);
	for (int K = 0; K < NF; ++K)
	{
		std::vector<Place> Frame = Own ? std::vector<Place>(Names.size()) : Rest;
		for (int B = 0; B < NB; ++B)
		{
			const auto It = std::find(Into.begin(), Into.end(), Names[static_cast<size_t>(B)]);
			if (It != Into.end())
			{
				const float* X = &Raw[static_cast<size_t>((K * NB + B) * 7)];
				Frame[static_cast<size_t>(It - Into.begin())] = {Quat{-double(X[3]), -double(X[5]), -double(X[4]), double(X[6])}.Normalized(), {double(X[0]) / 100.0, double(X[2]) / 100.0, double(X[1]) / 100.0}};
			}
		}
		C.Frames.push_back(std::move(Frame));
	}
	return C;
}

inline std::vector<Place> At(const Clip& C, double Time)
{
	const double Last = static_cast<double>(C.Frames.size() - 1);
	double F = C.Seconds > 0.0 ? Time / C.Seconds * Last : 0.0;
	F = C.Loops && Last > 0.0 ? Wow::Math::Wrap(F, 0.0, Last) : Wow::Math::Clamp(F, 0.0, Last);
	const size_t A = static_cast<size_t>(F), B = std::min(A + 1, C.Frames.size() - 1);
	std::vector<Place> Out = C.Frames[A];
	for (size_t I = 0; I < Out.size(); ++I)
	{
		Out[I] = Out[I].Toward(C.Frames[B][I], F - static_cast<double>(A));
	}
	return Out;
}

// ---- The picture ---------------------------------------------------------------------------
struct View
{
	double Yaw = 0.0;    // degrees: 0 from his front, 90 from his right, 180 from behind
	double Pitch = 8.0;  // from above
	double Wide = 2.2;   // metres across the panel
	Vec3 Middle{0.0, 0.9, 0.0};
	double Ground = 0.0;
};

struct Panel
{
	int W = 0, H = 0;
	std::vector<double> Z;
	std::vector<uint8_t> C;

	Panel(int InW, int InH) : W(InW), H(InH), Z(static_cast<size_t>(InW * InH), 1e9), C(static_cast<size_t>(InW * InH * 3), 0) {}
};

struct Tri
{
	Vec3 P[3], N[3];
	Vec3 Colour;
};

class Camera
{
public:
	Vec3 Right, Up, Ahead, Eye;
	double Scale = 1.0;
	int W, H;

	Camera(const View& V, int InW, int InH) : W(InW), H(InH)
	{
		const double Y = V.Yaw * Wow::Math::Pi / 180.0, P = V.Pitch * Wow::Math::Pi / 180.0;
		// From his front (-Z), round by his right (+X).
		const Vec3 From{std::sin(Y) * std::cos(P), std::sin(P), -std::cos(Y) * std::cos(P)};
		constexpr double Far = 6.0;
		Eye = V.Middle + From * Far;
		Ahead = -From;
		Right = Quat::Cross(Ahead, {0.0, 1.0, 0.0}).Normalized();
		Up = Quat::Cross(Right, Ahead);
		Scale = W / V.Wide * Far;
	}
	Vec3 See(const Vec3& P) const
	{
		const Vec3 D = P - Eye;
		const double Z = D.Dot(Ahead);
		return {W * 0.5 + D.Dot(Right) / Z * Scale, H * 0.5 - D.Dot(Up) / Z * Scale, Z};
	}
};

inline void Fill(Panel& O, const Camera& Cam, const Tri& T, bool bShade)
{
	Vec3 S[3];
	for (int K = 0; K < 3; ++K)
	{
		S[K] = Cam.See(T.P[K]);
		if (S[K].Z < 0.1) return;
	}
	const double Area = (S[1].X - S[0].X) * (S[2].Y - S[0].Y) - (S[2].X - S[0].X) * (S[1].Y - S[0].Y);
	if (std::fabs(Area) < 1e-9) return;
	const int X0 = std::max(0, static_cast<int>(std::floor(std::min({S[0].X, S[1].X, S[2].X})))), X1 = std::min(O.W - 1, static_cast<int>(std::ceil(std::max({S[0].X, S[1].X, S[2].X}))));
	const int Y0 = std::max(0, static_cast<int>(std::floor(std::min({S[0].Y, S[1].Y, S[2].Y})))), Y1 = std::min(O.H - 1, static_cast<int>(std::ceil(std::max({S[0].Y, S[1].Y, S[2].Y}))));
	static const Vec3 Key = Vec3{-0.45, 0.8, -0.5}.Normalized();
	for (int Y = Y0; Y <= Y1; ++Y)
	{
		for (int X = X0; X <= X1; ++X)
		{
			const double PX = X + 0.5, PY = Y + 0.5;
			const double A = ((S[1].X - PX) * (S[2].Y - PY) - (S[2].X - PX) * (S[1].Y - PY)) / Area;
			const double B = ((S[2].X - PX) * (S[0].Y - PY) - (S[0].X - PX) * (S[2].Y - PY)) / Area;
			const double C = 1.0 - A - B;
			if (A < 0.0 || B < 0.0 || C < 0.0) continue;
			const double Z = 1.0 / (A / S[0].Z + B / S[1].Z + C / S[2].Z);
			const size_t At = static_cast<size_t>(Y * O.W + X);
			if (Z >= O.Z[At]) continue;
			O.Z[At] = Z;
			Vec3 Col = T.Colour;
			if (bShade)
			{
				Vec3 N = (T.N[0] * A + T.N[1] * B + T.N[2] * C).Normalized();
				if (N.Dot(Cam.Ahead) > 0.0) N = -N;
				const double L = 0.75 * std::max(0.0, N.Dot(Key)) + 0.32 + 0.16 * N.Y + 0.22 * std::pow(1.0 - std::fabs(N.Dot(Cam.Ahead)), 3.0);
				Col = Col * (L * 1.25);
			}
			for (size_t K = 0; K < 3; ++K)
			{
				const double V = K == 0 ? Col.X : K == 1 ? Col.Y : Col.Z;
				O.C[At * 3 + K] = static_cast<uint8_t>(Wow::Math::Clamp(std::pow(std::max(V, 0.0), 1.0 / 1.6), 0.0, 1.0) * 255.0);
			}
		}
	}
}

inline Panel Draw(const std::vector<Tri>& All, const View& V, int W, int H)
{
	Panel O(W, H);
	const double Ground = V.Ground;
	const Camera Cam(V, W, H);
	for (int Y = 0; Y < H; ++Y)
	{
		for (int X = 0; X < W; ++X)
		{
			const size_t At = static_cast<size_t>(Y * W + X);
			// The ground, a square every 0.25 m, a stronger line every metre.
			const Vec3 D = Cam.Ahead * Cam.Scale + Cam.Right * (X + 0.5 - W * 0.5) - Cam.Up * (Y + 0.5 - H * 0.5);
			double Grey = 0.72;
			if (D.Y < -1e-6)
			{
				const double T = (Ground - Cam.Eye.Y) / D.Y;
				const Vec3 P = Cam.Eye + D * T;
				const auto Line = [](double A, double Step) { const double R = std::fabs(A / Step - std::round(A / Step)) * Step; return R < 0.006; };
				Grey = Line(P.X, 1.0) || Line(P.Z, 1.0) ? 0.30 : Line(P.X, 0.25) || Line(P.Z, 0.25) ? 0.48 : 0.56;
				O.Z[At] = T * Cam.Scale + 0.004;
			}
			O.C[At * 3] = O.C[At * 3 + 1] = O.C[At * 3 + 2] = static_cast<uint8_t>(Grey * 255.0);
		}
	}
	// The shadow straight-ish down on the ground, then the body.
	for (const Tri& T : All)
	{
		Tri S = T;
		for (int K = 0; K < 3; ++K)
		{
			const double Up = std::max(0.0, T.P[K].Y - Ground);
			S.P[K] = {T.P[K].X + Up * 0.25, Ground + 0.0035, T.P[K].Z + Up * 0.2};
		}
		S.Colour = {0.10, 0.10, 0.10};
		Fill(O, Cam, S, false);
	}
	for (const Tri& T : All)
	{
		Fill(O, Cam, T, true);
	}
	return O;
}

inline void Skin(const Model& M, const std::vector<Place>& InBody, std::vector<Tri>& Out)
{
	std::vector<Place> By(InBody.size());
	for (size_t I = 0; I < By.size(); ++I)
	{
		By[I] = InBody[I] * M.Unbind[I];
	}
	for (const Part& P : M.Parts)
	{
		std::vector<Vec3> Pos(P.V.size()), Nor(P.V.size());
		for (size_t I = 0; I < P.V.size(); ++I)
		{
			Vec3 A, N;
			double Sum = 0.0;
			for (int K = 0; K < 4; ++K)
			{
				if (P.V[I].Weight[K] > 0.0)
				{
					const Place& B = By[static_cast<size_t>(P.V[I].Bone[K])];
					A += B.At(P.V[I].P) * P.V[I].Weight[K];
					N += B.Q.Turn(P.V[I].N) * P.V[I].Weight[K];
					Sum += P.V[I].Weight[K];
				}
			}
			Pos[I] = A * (1.0 / std::max(Sum, 1e-6));
			Nor[I] = N;
		}
		for (size_t I = 0; I + 2 < P.I.size(); I += 3)
		{
			Tri T;
			T.Colour = P.Colour;
			for (size_t K = 0; K < 3; ++K)
			{
				T.P[K] = Pos[P.I[I + K]];
				T.N[K] = Nor[P.I[I + K]];
			}
			Out.push_back(T);
		}
	}
}

inline void Stand(const Model& M, const Place& At, std::vector<Tri>& Out)
{
	for (const Part& P : M.Parts)
	{
		for (size_t I = 0; I + 2 < P.I.size(); I += 3)
		{
			Tri T;
			T.Colour = P.Colour;
			for (size_t K = 0; K < 3; ++K)
			{
				T.P[K] = At.At(P.V[P.I[I + K]].P);
				T.N[K] = At.Q.Turn(P.V[P.I[I + K]].N);
			}
			Out.push_back(T);
		}
	}
}

// A small dot, to mark a point.
inline void Dot(const Vec3& P, double R, const Vec3& Colour, std::vector<Tri>& Out)
{
	const Vec3 D[6] = {{R, 0, 0}, {-R, 0, 0}, {0, R, 0}, {0, -R, 0}, {0, 0, R}, {0, 0, -R}};
	const int F[8][3] = {{0, 2, 4}, {2, 1, 4}, {1, 3, 4}, {3, 0, 4}, {2, 0, 5}, {1, 2, 5}, {3, 1, 5}, {0, 3, 5}};
	for (const auto& K : F)
	{
		Tri T;
		T.Colour = Colour;
		for (int I = 0; I < 3; ++I)
		{
			T.P[I] = P + D[K[I]];
			T.N[I] = D[K[I]].Normalized();
		}
		Out.push_back(T);
	}
}

inline void Save(const std::string& Path, int W, int H, const std::vector<uint8_t>& C)
{
	std::string Raw;
	for (int Y = 0; Y < H; ++Y)
	{
		Raw.push_back(0);
		Raw.append(reinterpret_cast<const char*>(&C[static_cast<size_t>(Y * W * 3)]), static_cast<size_t>(W * 3));
	}
	uLongf N = compressBound(static_cast<uLong>(Raw.size()));
	std::string Z(N, '\0');
	compress2(reinterpret_cast<Bytef*>(&Z[0]), &N, reinterpret_cast<const Bytef*>(Raw.data()), static_cast<uLong>(Raw.size()), 4);
	Z.resize(N);
	std::ofstream F(Path, std::ios::binary);
	const auto Big = [](uint32_t V) { std::string S(4, '\0'); for (int K = 0; K < 4; ++K) S[static_cast<size_t>(K)] = static_cast<char>((V >> (24 - 8 * K)) & 255); return S; };
	const auto Chunk = [&](const std::string& Kind, const std::string& Data)
	{
		const std::string All = Kind + Data;
		F << Big(static_cast<uint32_t>(Data.size())) << All << Big(static_cast<uint32_t>(crc32(0, reinterpret_cast<const Bytef*>(All.data()), static_cast<uInt>(All.size()))));
	};
	F << "\x89PNG\r\n\x1a\n";
	Chunk("IHDR", Big(static_cast<uint32_t>(W)) + Big(static_cast<uint32_t>(H)) + std::string("\x08\x02\x00\x00\x00", 5));
	Chunk("IDAT", Z);
	Chunk("IEND", "");
}

// Panels side by side, `Cols` in a row.
struct Sheet
{
	int W, H, Cols;
	std::vector<std::pair<std::vector<Tri>, View>> Wanted;

	void Add(std::vector<Tri> T, const View& V) { Wanted.push_back({std::move(T), V}); }
	void Write(const std::string& Path) const
	{
		const int Rows = (static_cast<int>(Wanted.size()) + Cols - 1) / Cols;
		std::vector<uint8_t> All(static_cast<size_t>(W * Cols * H * Rows * 3), 255);
		std::vector<std::thread> Work;
		for (size_t T = 0; T < 8; ++T)
		{
			Work.emplace_back([&, T]
			{
				for (size_t K = T; K < Wanted.size(); K += 8)
				{
					const Panel P = Draw(Wanted[K].first, Wanted[K].second, W - 2, H - 2);
					const int CX = static_cast<int>(K) % Cols * W, CY = static_cast<int>(K) / Cols * H;
					for (int Y = 0; Y < P.H; ++Y)
					{
						std::memcpy(&All[static_cast<size_t>(((CY + Y) * W * Cols + CX) * 3)], &P.C[static_cast<size_t>(Y * P.W * 3)], static_cast<size_t>(P.W * 3));
					}
				}
			});
		}
		for (std::thread& T : Work)
		{
			T.join();
		}
		Save(Path, W * Cols, H * Rows, All);
	}
};

} // namespace Bench
