// A small smoke and fire simulation, to draw the effects' sheets from (Tools/make_fx.py builds and
// runs it): air in a box of cells, moved by its own flow, by heat and by what bursts into it; the
// smoke lit from six sides and looked at from the front. Plain C++17, no engine.
//     smoke_sim <what: blast | puff | wisp | fire> <seed> <cells across> <pixels a frame> <out.raw>
// Writes 64 frames, each pixels x pixels x 6 bytes, the top row first:
//     light from the right less the left, from above less below (128: even), how light it is
//     (its own shade), how thick; how hot, how much of it is soot.
// `fire`, one that stands and burns, glows by itself, and its six bytes are others: how bright, how hot, how much
// smoke is before it, 0, 0, 0.
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <functional>
#include <random>
#include <string>
#include <thread>
#include <vector>

namespace
{

using Field = std::vector<float>;

int N = 128;
int Threads = 8;

inline size_t At(int X, int Y, int Z) { return (static_cast<size_t>(Z) * N + Y) * N + X; }

// Runs `Do` for each layer of the box, a share of them on each thread.
void Layers(const std::function<void(int)>& Do)
{
	std::atomic<int> Next{0};
	std::vector<std::thread> Pool;
	for (int T = 0; T < Threads; ++T)
	{
		Pool.emplace_back([&] {
			for (int Z = Next++; Z < N; Z = Next++)
			{
				Do(Z);
			}
		});
	}
	for (std::thread& T : Pool)
	{
		T.join();
	}
}

float Sample(const Field& F, float X, float Y, float Z)
{
	const float Top = static_cast<float>(N) - 1.001f;
	X = std::min(std::max(X, 0.f), Top);
	Y = std::min(std::max(Y, 0.f), Top);
	Z = std::min(std::max(Z, 0.f), Top);
	const int I = static_cast<int>(X), J = static_cast<int>(Y), K = static_cast<int>(Z);
	const float A = X - I, B = Y - J, C = Z - K;
	const float* P = &F[At(I, J, K)];
	const size_t Up = N, In = static_cast<size_t>(N) * N;
	const float L0 = (P[0] * (1 - A) + P[1] * A) * (1 - B) + (P[Up] * (1 - A) + P[Up + 1] * A) * B;
	P += In;
	const float L1 = (P[0] * (1 - A) + P[1] * A) * (1 - B) + (P[Up] * (1 - A) + P[Up + 1] * A) * B;
	return L0 * (1 - C) + L1 * C;
}

// Smooth noise, about -1 to 1, its lattice from a hash.
struct Noise
{
	uint32_t Seed;
	float Corner(int X, int Y, int Z) const
	{
		uint32_t H = Seed ^ (static_cast<uint32_t>(X) * 374761393u) ^ (static_cast<uint32_t>(Y) * 668265263u) ^ (static_cast<uint32_t>(Z) * 2147483647u);
		H = (H ^ (H >> 13)) * 1274126177u;
		H ^= H >> 16;
		return static_cast<float>(H & 0xffff) / 32767.5f - 1.f;
	}
	float operator()(float X, float Y, float Z) const
	{
		const int I = static_cast<int>(std::floor(X)), J = static_cast<int>(std::floor(Y)), K = static_cast<int>(std::floor(Z));
		auto S = [](float T) { return T * T * T * (T * (T * 6 - 15) + 10); };
		const float A = S(X - I), B = S(Y - J), C = S(Z - K);
		float Out = 0.f;
		for (int D = 0; D < 8; ++D)
		{
			const int U = D & 1, V = (D >> 1) & 1, W = D >> 2;
			Out += Corner(I + U, J + V, K + W) * (U ? A : 1 - A) * (V ? B : 1 - B) * (W ? C : 1 - C);
		}
		return Out;
	}
	float Sum(float X, float Y, float Z, int Octaves) const
	{
		float Total = 0.f, High = 0.5f;
		for (int O = 0; O < Octaves; ++O)
		{
			Total += (*this)(X, Y, Z) * High;
			X = X * 2.03f + 11.7f, Y = Y * 2.03f - 5.1f, Z = Z * 2.03f + 3.3f, High *= 0.5f;
		}
		return Total;
	}
};

struct Box
{
	Field U, V, W, Soot, Dust, Heat, Press, Swell, A, B, C, D;
	bool bFloor = false;
	explicit Box(bool bInFloor) : bFloor(bInFloor)
	{
		for (Field* F : {&U, &V, &W, &Soot, &Dust, &Heat, &Press, &Swell, &A, &B, &C, &D})
		{
			F->assign(static_cast<size_t>(N) * N * N, 0.f);
		}
	}

	// Carries a quantity along the flow; `bSharp`: there and back again, and the loss put right.
	void Carry(Field& F, float Dt, bool bSharp)
	{
		Field& To = A;
		const auto Trace = [&](const Field& From, Field& Out, float Step) {
			Layers([&](int Z) {
				for (int Y = 0; Y < N; ++Y)
				{
					for (int X = 0; X < N; ++X)
					{
						const size_t I = At(X, Y, Z);
						// (Halfway first: the flow turns within a step.)
						const float Mx = X - 0.5f * Step * U[I], My = Y - 0.5f * Step * V[I], Mz = Z - 0.5f * Step * W[I];
						Out[I] = Sample(From, X - Step * Sample(U, Mx, My, Mz), Y - Step * Sample(V, Mx, My, Mz), Z - Step * Sample(W, Mx, My, Mz));
					}
				}
			});
		};
		Trace(F, To, Dt);
		if (bSharp)
		{
			Trace(To, B, -Dt);
			Layers([&](int Z) {
				for (int Y = 0; Y < N; ++Y)
				{
					for (int X = 0; X < N; ++X)
					{
						const size_t I = At(X, Y, Z);
						const float Px = X - Dt * U[I], Py = Y - Dt * V[I], Pz = Z - Dt * W[I];
						const int Ix = std::min(std::max(static_cast<int>(Px), 0), N - 2), Iy = std::min(std::max(static_cast<int>(Py), 0), N - 2), Iz = std::min(std::max(static_cast<int>(Pz), 0), N - 2);
						float Lo = 1e9f, Hi = -1e9f;
						for (int K = 0; K < 8; ++K)
						{
							const float Q = F[At(Ix + (K & 1), Iy + ((K >> 1) & 1), Iz + (K >> 2))];
							Lo = std::min(Lo, Q);
							Hi = std::max(Hi, Q);
						}
						C[I] = std::min(std::max(To[I] + 0.5f * (F[I] - B[I]), Lo), Hi);
					}
				}
			});
			F.swap(C);
			return;
		}
		F.swap(To);
	}

	// The flow without what would press it together (all but where it swells).
	void Settle(int Rounds)
	{
		Layers([&](int Z) {
			for (int Y = 0; Y < N; ++Y)
			{
				for (int X = 0; X < N; ++X)
				{
					const auto G = [&](const Field& F, int Dx, int Dy, int Dz) {
						const int I = X + Dx, J = Y + Dy, K = Z + Dz;
						if (J < 0 && bFloor)
						{
							return Dy != 0 ? 0.f : F[At(X, 0, Z)];
						}
						return I < 0 || J < 0 || K < 0 || I >= N || J >= N || K >= N ? F[At(X, Y, Z)] : F[At(I, J, K)];
					};
					D[At(X, Y, Z)] = 0.5f * (G(U, 1, 0, 0) - G(U, -1, 0, 0) + G(V, 0, 1, 0) - G(V, 0, -1, 0) + G(W, 0, 0, 1) - G(W, 0, 0, -1)) - Swell[At(X, Y, Z)];
				}
			}
		});
		for (int R = 0; R < Rounds; ++R)
		{
			for (int Colour = 0; Colour < 2; ++Colour)
			{
				Layers([&](int Z) {
					for (int Y = 0; Y < N; ++Y)
					{
						for (int X = (Y + Z + Colour) & 1; X < N; X += 2)
						{
							// (Open sides: nothing presses there. A floor: as much as beside it.)
							const size_t I = At(X, Y, Z);
							const float L = X > 0 ? Press[I - 1] : 0.f, Q = X < N - 1 ? Press[I + 1] : 0.f;
							const float Dn = Y > 0 ? Press[I - N] : (bFloor ? Press[I] : 0.f), Up = Y < N - 1 ? Press[I + N] : 0.f;
							const float Bk = Z > 0 ? Press[I - static_cast<size_t>(N) * N] : 0.f, Fr = Z < N - 1 ? Press[I + static_cast<size_t>(N) * N] : 0.f;
							const float New = (L + Q + Dn + Up + Bk + Fr - D[I]) / 6.f;
							Press[I] += 1.7f * (New - Press[I]);
						}
					}
				});
			}
		}
		Layers([&](int Z) {
			for (int Y = 0; Y < N; ++Y)
			{
				for (int X = 0; X < N; ++X)
				{
					const size_t I = At(X, Y, Z);
					const size_t In = static_cast<size_t>(N) * N;
					U[I] -= 0.5f * ((X < N - 1 ? Press[I + 1] : 0.f) - (X > 0 ? Press[I - 1] : 0.f));
					V[I] -= 0.5f * ((Y < N - 1 ? Press[I + N] : 0.f) - (Y > 0 ? Press[I - N] : (bFloor ? Press[I] : 0.f)));
					W[I] -= 0.5f * ((Z < N - 1 ? Press[I + In] : 0.f) - (Z > 0 ? Press[I - In] : 0.f));
					if (bFloor && Y == 0)
					{
						V[I] = std::max(V[I], 0.f);
					}
				}
			}
		});
	}

	// Small eddies the cells are too coarse to keep, given back their turn.
	void Curl(float Strength, float Dt)
	{
		const auto Turn = [&](int X, int Y, int Z, float& Ox, float& Oy, float& Oz) {
			const size_t I = At(X, Y, Z), In = static_cast<size_t>(N) * N;
			Ox = 0.5f * ((W[I + N] - W[I - N]) - (V[I + In] - V[I - In]));
			Oy = 0.5f * ((U[I + In] - U[I - In]) - (W[I + 1] - W[I - 1]));
			Oz = 0.5f * ((V[I + 1] - V[I - 1]) - (U[I + N] - U[I - N]));
		};
		Layers([&](int Z) {
			for (int Y = 0; Y < N; ++Y)
			{
				for (int X = 0; X < N; ++X)
				{
					float Ox = 0, Oy = 0, Oz = 0;
					if (X > 0 && Y > 0 && Z > 0 && X < N - 1 && Y < N - 1 && Z < N - 1)
					{
						Turn(X, Y, Z, Ox, Oy, Oz);
					}
					D[At(X, Y, Z)] = std::sqrt(Ox * Ox + Oy * Oy + Oz * Oz);
				}
			}
		});
		Layers([&](int Z) {
			if (Z < 2 || Z >= N - 2)
			{
				return;
			}
			for (int Y = 2; Y < N - 2; ++Y)
			{
				for (int X = 2; X < N - 2; ++X)
				{
					const size_t I = At(X, Y, Z), In = static_cast<size_t>(N) * N;
					float Gx = D[I + 1] - D[I - 1], Gy = D[I + N] - D[I - N], Gz = D[I + In] - D[I - In];
					const float Len = std::sqrt(Gx * Gx + Gy * Gy + Gz * Gz) + 1e-5f;
					Gx /= Len, Gy /= Len, Gz /= Len;
					float Ox, Oy, Oz;
					Turn(X, Y, Z, Ox, Oy, Oz);
					A[I] = Strength * Dt * (Gy * Oz - Gz * Oy);
					B[I] = Strength * Dt * (Gz * Ox - Gx * Oz);
					C[I] = Strength * Dt * (Gx * Oy - Gy * Ox);
				}
			}
		});
		Layers([&](int Z) {
			for (int Y = 2; Y < N - 2 && Z >= 2 && Z < N - 2; ++Y)
			{
				for (int X = 2; X < N - 2; ++X)
				{
					const size_t I = At(X, Y, Z);
					U[I] += A[I], V[I] += B[I], W[I] += C[I];
				}
			}
		});
	}
};

// One frame seen from the front (+z), lit from six sides.
void Draw(const Box& Air, int Pixels, float Thick, std::vector<uint8_t>& Out)
{
	const size_t All = static_cast<size_t>(N) * N * N;
	Field Rho(All);
	Layers([&](int Z) {
		for (int Y = 0; Y < N; ++Y)
		{
			for (int X = 0; X < N; ++X)
			{
				const size_t I = At(X, Y, Z);
				// (Faded before the box's sides, so that no sheet is cut off straight.)
				const float E = 0.07f * N;
				const float Edge = std::min({X / E, (N - 1 - X) / E, (N - 1 - Y) / E, Air.bFloor ? 1.f : Y / E, 1.f});
				Rho[I] = std::max(0.f, Air.Soot[I] + Air.Dust[I]) * std::max(0.f, Edge) * Thick * 128.f / N;
			}
		}
	});
	// How much light reaches each cell from each side: straight, and what is passed on by the smoke.
	Field Light[6];
	const auto Passed = [](float T) { return 0.62f * std::exp(-T) + 0.38f * std::exp(-0.22f * T); };
	for (int S = 0; S < 6; ++S)
	{
		Light[S].resize(All);
		Layers([&](int P) {
			for (int Q = 0; Q < N; ++Q)
			{
				float Sum = 0.f;
				for (int R = 0; R < N; ++R)
				{
					const int K = (S & 1) ? R : N - 1 - R;
					const size_t I = S < 2 ? At(K, Q, P) : (S < 4 ? At(Q, K, P) : At(Q, P, K));
					Light[S][I] = Passed(Sum * 0.55f);
					Sum += Rho[I];
				}
			}
		});
	}
	const size_t Start = Out.size();
	Out.resize(Start + static_cast<size_t>(Pixels) * Pixels * 6);
	std::vector<float> Row(static_cast<size_t>(N) * N * 9, 0.f);
	Layers([&](int Y) {
		for (int X = 0; X < N; ++X)
		{
			float Through = 1.f;
			float* O = &Row[(static_cast<size_t>(Y) * N + X) * 9];
			for (int Z = N - 1; Z >= 0 && Through > 0.004f; --Z)
			{
				const size_t I = At(X, Y, Z);
				const float Heat = Air.Heat[I];
				const float Fire = std::min(1.f, Heat * 1.2f);
				const float Own = 1.f - std::exp(-(Rho[I] + Fire * 0.12f * 128.f / N));
				if (Own < 1e-5f)
				{
					continue;
				}
				const float Wt = Through * Own;
				for (int S = 0; S < 6; ++S)
				{
					O[S] += Wt * Light[S][I];
				}
				O[6] += Wt * std::min(1.5f, Heat);
				O[7] += Wt * Air.Soot[I] / (Air.Soot[I] + Air.Dust[I] + 1e-4f);
				Through *= 1.f - Own;
			}
			O[8] = 1.f - Through;
		}
	});
	for (int Py = 0; Py < Pixels; ++Py)
	{
		for (int Px = 0; Px < Pixels; ++Px)
		{
			// (The cells under the pixel, averaged where they are finer than it, blended where coarser.)
			const float Scale = static_cast<float>(N) / Pixels;
			float Sum[9] = {};
			const int Taps = 3;
			for (int J = 0; J < Taps; ++J)
			{
				for (int I = 0; I < Taps; ++I)
				{
					const float X = std::min(std::max((Px + (I + 0.5f) / Taps) * Scale - 0.5f, 0.f), N - 1.001f);
					const float Y = std::min(std::max((Pixels - 1 - Py + (J + 0.5f) / Taps) * Scale - 0.5f, 0.f), N - 1.001f);
					const int Ix = static_cast<int>(X), Iy = static_cast<int>(Y);
					const float A = X - Ix, B = Y - Iy;
					for (int K = 0; K < 9; ++K)
					{
						const auto G = [&](int U, int V) { return Row[(static_cast<size_t>(V) * N + U) * 9 + K]; };
						Sum[K] += (G(Ix, Iy) * (1 - A) + G(Ix + 1, Iy) * A) * (1 - B) + (G(Ix, Iy + 1) * (1 - A) + G(Ix + 1, Iy + 1) * A) * B;
					}
				}
			}
			const float Alpha = Sum[8] / (Taps * Taps), Un = 1.f / std::max(Sum[8], 1e-4f);
			const float Rl = (Sum[0] - Sum[1]) * Un, Tb = (Sum[2] - Sum[3]) * Un;
			const float Mean = (Sum[0] + Sum[1] + Sum[2] + Sum[3] + Sum[4] * 1.6f + Sum[5] * 0.4f) * Un / 6.f;
			const auto Byte = [](float V) { return static_cast<uint8_t>(std::min(std::max(V, 0.f), 1.f) * 255.f + 0.5f); };
			uint8_t* O = &Out[Start + (static_cast<size_t>(Py) * Pixels + Px) * 6];
			O[0] = Byte(0.5f + 0.5f * Rl);
			O[1] = Byte(0.5f + 0.5f * Tb);
			O[2] = Byte(Mean);
			O[3] = Byte(Alpha);
			O[4] = Byte(Sum[6] * Un / 1.5f);
			O[5] = Byte(Sum[7] * Un);
		}
	}
}

// What glows, seen from the front: the light of all of it along each line of sight, less what the soot before it takes.
// `Heat` is how much of the burning is still to come, 1 new .. 0 burnt out.
void Burn(const Box& Air, int Pixels, float Bright, float Sooty, float Raw, std::vector<uint8_t>& Out)
{
	const size_t Start = Out.size();
	Out.resize(Start + static_cast<size_t>(Pixels) * Pixels * 6);
	std::vector<float> Row(static_cast<size_t>(N) * N * 3, 0.f);
	const float Cell = 128.f / N;
	Layers([&](int Y) {
		for (int X = 0; X < N; ++X)
		{
			float Through = 1.f, Light = 0.f, Hot = 0.f;
			for (int Z = N - 1; Z >= 0; --Z)
			{
				const size_t I = At(X, Y, Z);
				const float E = 0.06f * N;
				const float Edge = std::max(0.f, std::min({X / E, (N - 1 - X) / E, (N - 1 - Y) / E, Air.bFloor ? 1.f : Y / E, 1.f}));
				const float H = Air.Heat[I];
				// (Gas that is only warm does not glow; a flame has an edge.)
				const float On = std::min(1.f, std::max(0.f, (H - 0.03f) / 0.16f));
				// (Nor does fuel that has not met the air yet.)
				const float Glow = On * On * (3.f - 2.f * On) * (0.30f + 0.70f * H * H) * (1.f - Raw * std::min(1.f, std::max(0.f, (H - 0.86f) / 0.10f))) * Edge * Cell;
				Light += Through * Glow;
				Hot += Through * Glow * H;
				Through *= std::exp(-Air.Soot[I] * (1.f - On) * Edge * Sooty * Cell);
			}
			float* O = &Row[(static_cast<size_t>(Y) * N + X) * 3];
			O[0] = 1.f - std::exp(-Light * Bright);
			O[1] = Light > 1e-5f ? Hot / Light : 0.f;
			O[2] = 1.f - Through;
		}
	});
	for (int Py = 0; Py < Pixels; ++Py)
	{
		for (int Px = 0; Px < Pixels; ++Px)
		{
			const float Scale = static_cast<float>(N) / Pixels;
			float Sum[3] = {}, Heavy = 0.f;
			const int Taps = 3;
			for (int J = 0; J < Taps; ++J)
			{
				for (int I = 0; I < Taps; ++I)
				{
					const float X = std::min(std::max((Px + (I + 0.5f) / Taps) * Scale - 0.5f, 0.f), N - 1.001f);
					const float Y = std::min(std::max((Pixels - 1 - Py + (J + 0.5f) / Taps) * Scale - 0.5f, 0.f), N - 1.001f);
					const int Ix = static_cast<int>(X), Iy = static_cast<int>(Y);
					const float A = X - Ix, B = Y - Iy;
					const auto G = [&](int K) {
						const auto At2 = [&](int U, int V) { return Row[(static_cast<size_t>(V) * N + U) * 3 + K]; };
						return (At2(Ix, Iy) * (1 - A) + At2(Ix + 1, Iy) * A) * (1 - B) + (At2(Ix, Iy + 1) * (1 - A) + At2(Ix + 1, Iy + 1) * A) * B;
					};
					const float L = G(0);
					Sum[0] += L;
					Sum[1] += G(1) * (L + 1e-4f);
					Sum[2] += G(2);
					Heavy += L + 1e-4f;
				}
			}
			const auto Byte = [](float V) { return static_cast<uint8_t>(std::min(std::max(V, 0.f), 1.f) * 255.f + 0.5f); };
			uint8_t* O = &Out[Start + (static_cast<size_t>(Py) * Pixels + Px) * 6];
			O[0] = Byte(Sum[0] / (Taps * Taps));
			O[1] = Byte(Sum[1] / Heavy);
			O[2] = Byte(Sum[2] / (Taps * Taps));
			O[3] = O[4] = O[5] = 0;
		}
	}
}

// A fire that stands: fuel comes off a bed at its foot, burns while it rises, and draws the air in under it.
void Fire(uint32_t Seed, int Pixels, std::vector<uint8_t>& Out)
{
	const Noise Rough{Seed * 7919u + 13u};
	Box Air(true);
	const float S = N / 128.f;
	const int Steps = 2, Warm = 70;
	float Time = 0.f;
	for (int Step = 0; Step < Warm + 64 * Steps; ++Step, Time += 1.f)
	{
		std::fill(Air.Swell.begin(), Air.Swell.end(), 0.f);
		// The bed: patches that flare and sink, none of them for long.
		const float R = 0.27f * N;
		Layers([&](int Z) {
			for (int Y = 0; Y < static_cast<int>(3.f * S); ++Y)
			{
				for (int X = 0; X < N; ++X)
				{
					const float Dx = X - 0.5f * N, Dz = Z - 0.5f * N, Far = std::sqrt(Dx * Dx + Dz * Dz);
					if (Far > R)
					{
						continue;
					}
					const float Lump = Rough.Sum(X / (17.f * S), Time * 0.045f, Z / (17.f * S), 3) + 0.35f * Rough(X / (40.f * S) + 9.f, Time * 0.03f, Z / (40.f * S));
					const float In = std::min(1.f, (1.f - Far / R) * 3.f) * std::min(1.f, std::max(0.f, 0.45f + 2.6f * Lump));
					if (In > 0.f)
					{
						const size_t I = At(X, Y, Z);
						Air.Heat[I] = std::max(Air.Heat[I], In);
						Air.Soot[I] = std::max(Air.Soot[I], 0.5f * In);
						Air.V[I] = std::max(Air.V[I], 0.8f * S * In);
						Air.Swell[I] += 0.06f * In;
					}
				}
			}
		});
		Layers([&](int Z) {
			for (int Y = 0; Y < N; ++Y)
			{
				for (int X = 0; X < N; ++X)
				{
					const size_t I = At(X, Y, Z);
					const float H = Air.Heat[I], Warmth = std::min(1.2f, H * 1.6f) + 0.22f * Air.Soot[I];
					Air.V[I] += 0.165f * S * Warmth;
					const float K = 0.035f * S * std::min(1.f, Warmth), L = 1.f / (19.f * S);
					if (K > 0.0005f)
					{
						Air.U[I] += K * Rough.Sum(X * L, Y * L - Time * 0.06f, Z * L + Time * 0.05f, 2);
						Air.W[I] += K * Rough.Sum(X * L, Y * L - Time * 0.06f + 57.f, Z * L + Time * 0.05f, 2);
					}
					Air.U[I] *= 0.988f, Air.V[I] *= 0.984f, Air.W[I] *= 0.988f;
					// (It burns out at its own rate, wherever it has come to: the tips are torn off, not faded.)
					Air.Heat[I] = std::max(0.f, H - 0.0165f - 0.006f * H);
					Air.Soot[I] *= 0.985f;
				}
			}
		});
		Air.Curl(0.30f, 1.f);
		Air.Settle(30);
		Field U = Air.U, V = Air.V, W = Air.W;
		Air.Carry(U, 1.f, false);
		Air.Carry(V, 1.f, false);
		Air.Carry(W, 1.f, false);
		Air.Carry(Air.Soot, 1.f, true);
		Air.Carry(Air.Heat, 1.f, true);
		Air.U.swap(U);
		Air.V.swap(V);
		Air.W.swap(W);
		if (Step >= Warm && (Step - Warm) % Steps == Steps - 1)
		{
			Burn(Air, Pixels, 0.075f, 0.030f, 0.94f, Out);
			std::fprintf(stderr, ".");
		}
	}
}

}  // namespace

int main(int Argc, char** Argv)
{
	if (Argc != 6)
	{
		std::fprintf(stderr, "smoke_sim <blast|puff|wisp|fire> <seed> <cells> <pixels> <out.raw>\n");
		return 2;
	}
	const std::string What = Argv[1];
	const uint32_t Seed = static_cast<uint32_t>(std::atoi(Argv[2]));
	N = std::max(32, std::atoi(Argv[3]));
	const int Pixels = std::atoi(Argv[4]);
	Threads = std::max(2u, std::thread::hardware_concurrency() / 2);
	const auto Kept = [&Argv](const std::vector<uint8_t>& Frames) {
		FILE* To = std::fopen(Argv[5], "wb");
		const bool bWell = To && std::fwrite(Frames.data(), 1, Frames.size(), To) == Frames.size();
		if (To)
		{
			std::fclose(To);
		}
		return bWell ? 0 : 1;
	};
	if (What == "fire")
	{
		std::vector<uint8_t> Frames;
		Fire(Seed, Pixels, Frames);
		std::fprintf(stderr, "\n");
		return Kept(Frames);
	}
	const Noise Rough{Seed * 7919u + 13u};
	std::mt19937 Rng(Seed);
	std::uniform_real_distribution<float> Unit(0.f, 1.f);

	const bool bBlast = What == "blast", bWisp = What == "wisp";
	Box Air(bBlast);
	const float S = N / 128.f;       // (cells for each of a box of 128)
	const int Steps = bBlast ? 5 : 3;  // a frame
	const float Dt = 1.f;
	// The jets a blast tears out in, each its own way and strength.
	struct Jet
	{
		float X, Y, Z, Hard;
	};
	std::vector<Jet> Jets;
	for (int I = 0; I < (bBlast ? 15 : 9); ++I)
	{
		// (A bullet's: a cone off the wall, its fingers uneven.)
		const float Turn = Unit(Rng) * 6.2832f, Up = bBlast ? 0.05f + 0.95f * Unit(Rng) : 2.f * Unit(Rng) - 1.f, Flat = std::sqrt(std::max(0.f, 1.f - Up * Up));
		Jets.push_back({std::cos(Turn) * Flat, Up, std::sin(Turn) * Flat, 0.35f + 0.9f * Unit(Rng)});
	}
	std::vector<uint8_t> Out;
	float Time = 0.f;
	for (int Frame = 0; Frame < 64; ++Frame)
	{
		for (int Sub = 0; Sub < Steps; ++Sub)
		{
			const float Done = (Frame * Steps + Sub) / (64.f * Steps);
			// (A burst is quick at first: its time slows down along the sheet.)
			const float Pace = bBlast ? 0.62f + 0.9f * std::exp(-Done * 7.f) : (bWisp ? 1.f : 0.8f + 0.8f * std::exp(-Done * 6.f));
			const float Step = Dt * Pace;
			Time += Step;
			std::fill(Air.Swell.begin(), Air.Swell.end(), 0.f);
			if (bBlast || (!bWisp && Frame < 3))
			{
				const float Cy = bBlast ? 0.06f * N : 0.5f * N, R = (bBlast ? 0.13f : 0.17f) * N;
				const float On = bBlast ? std::exp(-Time * 0.24f) : 1.f;
				if (On > 0.02f)
				{
					Layers([&](int Z) {
						for (int Y = 0; Y < N; ++Y)
						{
							for (int X = 0; X < N; ++X)
							{
								const float Dx = X - 0.5f * N, Dy = Y - Cy, Dz = Z - 0.5f * N;
								const float Far = std::sqrt(Dx * Dx + Dy * Dy + Dz * Dz);
								const float Lump = Rough.Sum(X / (9.f * S), Y / (9.f * S) + Time * 0.2f, Z / (9.f * S), 3);
								const float In = 1.f - Far / (R * (1.f + 0.75f * Lump));
								const size_t I = At(X, Y, Z);
								if (In > 0.f)
								{
									const float K = std::min(1.f, In * 2.5f);
									float Push = 0.f;
									const float Un = 1.f / (Far + 0.5f);
									for (const Jet& J : Jets)
									{
										const float Along = (Dx * J.X + Dy * J.Y + Dz * J.Z) * Un;
										Push = std::max(Push, J.Hard * std::pow(std::max(0.f, Along), 10.f));
									}
									if (bBlast)
									{
										Air.Swell[I] += 0.42f * On * K;
										const float Sp = 7.5f * S * On * (0.2f + Push) * K;
										Air.U[I] += Dx * Un * Sp;
										Air.V[I] += std::max(0.f, Dy * Un) * Sp;
										Air.W[I] += Dz * Un * Sp;
										Air.Heat[I] = std::max(Air.Heat[I], 1.5f * std::min(1.f, On * 2.f) * K);
										Air.Soot[I] = std::max(Air.Soot[I], 0.9f * std::min(1.f, On * 2.5f) * K);
									}
									else
									{
										Air.Swell[I] += 0.16f * K;
										const float Sp = 1.5f * S * (0.3f + Push) * K;
										Air.U[I] += Dx * Un * Sp;
										Air.V[I] += Dy * Un * Sp;
										Air.W[I] += Dz * Un * Sp;
										Air.Dust[I] = std::max(Air.Dust[I], K);
									}
								}
								// The ground's dust, swept out in a ring and up behind the front.
								if (bBlast && Y < 0.055f * N)
								{
									const float Ring = std::sqrt(Dx * Dx + Dz * Dz), Front = (0.1f + 0.36f * (1.f - std::exp(-Time * 0.05f))) * N;
									const float Near = std::max(0.f, 1.f - std::fabs(Ring - Front) / (0.07f * N)) * std::exp(-Time * 0.045f);
									if (Near > 0.f)
									{
										const float G = Near * (0.6f + 0.9f * Lump);
										Air.Dust[I] = std::max(Air.Dust[I], 0.8f * std::max(0.f, G - 0.15f));
										Air.U[I] += Dx / (Ring + 1.f) * 0.7f * S * Near;
										Air.W[I] += Dz / (Ring + 1.f) * 0.7f * S * Near;
										Air.V[I] += 0.95f * S * Near * std::max(0.f, 0.25f + 1.6f * Lump);
									}
								}
							}
						}
					});
				}
			}
			if (bWisp)
			{
				// A thread of smoke off something hot, swaying as it is fed.
				const float Fed = Done < 0.55f ? 1.f : std::max(0.f, 1.f - (Done - 0.55f) / 0.2f);
				const float Cx = 0.5f * N + 1.6f * S * std::sin(Time * 0.11f), Cz = 0.5f * N + 1.6f * S * std::cos(Time * 0.083f), R = 3.0f * S;
				for (int Z = 0; Z < N; ++Z)
				{
					for (int Y = static_cast<int>(3 * S); Y < static_cast<int>(8 * S); ++Y)
					{
						for (int X = 0; X < N; ++X)
						{
							const float In = 1.f - std::hypot(X - Cx, Z - Cz) / R;
							if (In > 0.f)
							{
								const size_t I = At(X, Y, Z);
								Air.Dust[I] = std::max(Air.Dust[I], Fed * std::min(1.f, 2.f * In));
								Air.Heat[I] = std::max(Air.Heat[I], Fed * std::min(1.f, 2.f * In));
								Air.V[I] = std::max(Air.V[I], 0.75f * S * Fed);
							}
						}
					}
				}
			}
			// Heat lifts, dust falls; the flow and what it carries slow and thin.
			const float Lift = (bBlast ? 0.15f : (bWisp ? 0.05f : 0.f)) * S, Fall = (bBlast ? 0.0035f : 0.f) * S;
			const float Cool = std::exp(-Step * (bBlast ? 0.045f : 0.02f)), Slow = std::exp(-Step * (bBlast ? 0.010f : (bWisp ? 0.004f : 0.02f)));
			const float ThinS = std::exp(-Step * (bBlast ? 0.0042f : 0.012f)), ThinD = std::exp(-Step * (bBlast ? 0.012f : (bWisp ? 0.011f : 0.012f)));
			const float Stir = (bBlast ? 0.05f : (bWisp ? 0.016f : 0.075f)) * S;
			Layers([&](int Z) {
				for (int Y = 0; Y < N; ++Y)
				{
					for (int X = 0; X < N; ++X)
					{
						const size_t I = At(X, Y, Z);
						const float Any = std::min(1.f, Air.Soot[I] + Air.Dust[I]);
						const float Heat = Air.Heat[I];
						Air.V[I] += Step * (Lift * Heat - Fall * Air.Dust[I]);
						if (Any > 0.02f)
						{
							const float K = Step * Stir * Any, L = 1.f / (11.f * S);
							Air.U[I] += K * Rough.Sum(X * L, Y * L, Z * L + Time * 0.05f, 2);
							Air.V[I] += K * Rough.Sum(X * L + 31.f, Y * L, Z * L + Time * 0.05f, 2);
							Air.W[I] += K * Rough.Sum(X * L, Y * L + 57.f, Z * L + Time * 0.05f, 2);
						}
						Air.U[I] *= Slow, Air.V[I] *= Slow, Air.W[I] *= Slow;
						// (Hot gas gives its heat away the faster the hotter it is.)
						Air.Heat[I] = std::max(0.f, Heat * Cool - Step * (bBlast ? 0.075f : 0.f) * Heat * Heat * Heat);
						Air.Soot[I] *= ThinS, Air.Dust[I] *= ThinD;
					}
				}
			});
			Air.Curl(bBlast ? 0.32f : (bWisp ? 0.05f : 0.3f), Step);
			Air.Settle(bBlast && Frame < 6 ? 60 : 34);
			// (Each part of the flow is carried by the whole of it as it was.)
			Field U = Air.U, V = Air.V, W = Air.W;
			Air.Carry(U, Step, false);
			Air.Carry(V, Step, false);
			Air.Carry(W, Step, false);
			Air.Carry(Air.Soot, Step, true);
			Air.Carry(Air.Dust, Step, true);
			Air.Carry(Air.Heat, Step, true);
			Air.U.swap(U);
			Air.V.swap(V);
			Air.W.swap(W);
		}
		Draw(Air, Pixels, bBlast ? 0.55f : (bWisp ? 0.30f : 0.16f), Out);
		std::fprintf(stderr, ".");
	}
	std::fprintf(stderr, "\n");
	FILE* F = std::fopen(Argv[5], "wb");
	if (!F || std::fwrite(Out.data(), 1, Out.size(), F) != Out.size())
	{
		std::fprintf(stderr, "could not write %s\n", Argv[5]);
		return 1;
	}
	std::fclose(F);
	return 0;
}
