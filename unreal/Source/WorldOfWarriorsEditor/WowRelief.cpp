#include "WowRelief.h"

#include "Components/InstancedStaticMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Dom/JsonObject.h"
#include "Editor.h"
#include "Engine/StaticMesh.h"
#include "EngineUtils.h"
#include "HAL/FileManager.h"
#include "Misc/FileHelper.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowRelief, Log, All);

namespace
{
	constexpr float Near = 1.75f;        // what hangs on a wall stands out no further than this (metres)
	constexpr float Buried = 0.7f;       // a wall's foot goes this far into the ground
	constexpr float ShopTop = 3.75f;     // over the pavement: the top of a shop's signs and awning
	constexpr float PlainTop = 2.9f;     // and of a ground floor without shops
	constexpr double SeaSize = 300.0;    // water wider than this is the sea
	const FName OnTheHill(TEXT("OnTheHill"));

	FVector2f Flat(const FVector3f& P) { return FVector2f(P.X, P.Z); }

	template <typename T>
	TArray<T> Read(FArchive& Ar, const FJsonObject& J, const TCHAR* AtName, int64 Count)
	{
		TArray<T> Out;
		const int64 At = static_cast<int64>(J.GetNumberField(AtName));
		if (Count > 0 && At >= 0 && At + Count * static_cast<int64>(sizeof(T)) <= Ar.TotalSize())
		{
			Out.SetNumUninitialized(Count);
			Ar.Seek(At);
			Ar.Serialize(Out.GetData(), Count * sizeof(T));
		}
		return Out;
	}

	// Which corners belong together: those in one place, and those of one triangle.
	class FPieces
	{
	public:
		FPieces(const TArray<FVector3f>& V, const TArray<int32>& I)
		{
			Head.SetNumUninitialized(V.Num());
			for (int32 K = 0; K < V.Num(); ++K)
			{
				Head[K] = K;
			}
			TMap<FIntVector, int32> At;
			At.Reserve(I.Num() / 3);
			for (const int32 K : I)
			{
				const FIntVector Key(FMath::RoundToInt32(V[K].X * 500.f), FMath::RoundToInt32(V[K].Y * 500.f), FMath::RoundToInt32(V[K].Z * 500.f));
				Join(K, At.FindOrAdd(Key, K));
			}
			for (int32 K = 0; K + 2 < I.Num(); K += 3)
			{
				Join(I[K], I[K + 1]);
				Join(I[K], I[K + 2]);
			}
		}
		int32 Of(int32 K)
		{
			while (Head[K] != K)
			{
				Head[K] = Head[Head[K]];
				K = Head[K];
			}
			return K;
		}

	private:
		void Join(int32 A, int32 B)
		{
			A = Of(A);
			B = Of(B);
			if (A != B)
			{
				Head[A] = B;
			}
		}
		TArray<int32> Head;
	};
}

bool FWowRelief::Load(const FString& Folder)
{
	FString Text;
	TSharedPtr<FJsonObject> J;
	const TUniquePtr<FArchive> Ar(IFileManager::Get().CreateFileReader(*(Folder / TEXT("relief.bin")), FILEREAD_Silent));
	if (!Ar || !FFileHelper::LoadFileToString(Text, *(Folder / TEXT("relief.json"))) || !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), J) || !J)
	{
		return false;
	}
	for (const TSharedPtr<FJsonValue>& One : J->GetArrayField(TEXT("grids")))
	{
		const FJsonObject& G = *One->AsObject();
		FGrid& To = Grids.AddDefaulted_GetRef();
		To.X0 = G.GetNumberField(TEXT("x0"));
		To.Z0 = G.GetNumberField(TEXT("z0"));
		To.Cell = G.GetNumberField(TEXT("cell"));
		To.Nx = G.GetIntegerField(TEXT("nx"));
		To.Nz = G.GetIntegerField(TEXT("nz"));
		const int64 Count = static_cast<int64>(To.Nx + 1) * (To.Nz + 1);
		To.H = Read<float>(*Ar, G, TEXT("at"), Count);
		To.Wild = Read<float>(*Ar, G, TEXT("wild"), Count);
	}
	J->TryGetStringArrayField(TEXT("lies"), LiesOf);
	const FJsonObject& H = *J->GetObjectField(TEXT("houses"));
	const int32 Many = H.GetIntegerField(TEXT("count"));
	const TArray<float> Hs = Read<float>(*Ar, H, TEXT("at"), Many * 8);
	const FJsonObject& E = *J->GetObjectField(TEXT("edges"));
	const TArray<float> Es = Read<float>(*Ar, E, TEXT("at"), E.GetIntegerField(TEXT("count")) * 13);
	const FJsonObject& Sh = *J->GetObjectField(TEXT("shifts"));
	Shifts = Read<float>(*Ar, Sh, TEXT("at"), Sh.GetIntegerField(TEXT("count")));
	for (int32 K = 0; K + 13 <= Es.Num(); K += 13)
	{
		FEdge& To = Edges.AddDefaulted_GetRef();
		To.A = FVector2f(Es[K], Es[K + 1]);
		To.Along = FVector2f(Es[K + 2], Es[K + 3]);
		To.Out = FVector2f(Es[K + 4], Es[K + 5]);
		To.Long = Es[K + 6];
		To.House = FMath::RoundToInt32(Es[K + 7]);
		To.Shops = FMath::RoundToInt32(Es[K + 8]);
		To.FirstShop = FMath::RoundToInt32(Es[K + 9]);
		To.Windows = FMath::RoundToInt32(Es[K + 10]);
		To.FirstWindow = To.FirstShop + To.Shops;
		To.Door = Es[K + 11];
		To.bShops = Es[K + 12] > 0.5f;
	}
	int32 First = 0;
	for (int32 K = 0; K + 8 <= Hs.Num(); K += 8)
	{
		FHouse& To = Houses.AddDefaulted_GetRef();
		To.Floor = Hs[K];
		To.Low = Hs[K + 1];
		To.Storey = Hs[K + 2];
		To.Height = Hs[K + 3];
		To.bOpen = Hs[K + 4] > 0.5f;
		To.bGone = Hs[K + 5] > 0.5f;
		To.bRoof = Hs[K + 6] > 0.5f;
		To.Count = FMath::RoundToInt32(Hs[K + 7]);
		To.First = First;
		First += To.Count;
		To.Lo = FVector2f(1e9f, 1e9f);
		To.Hi = FVector2f(-1e9f, -1e9f);
		const int32 Me = Houses.Num() - 1;
		for (int32 Q = To.First; Q < First; ++Q)
		{
			const FEdge& W = Edges[Q];
			To.Lo = FVector2f(FMath::Min(To.Lo.X, W.A.X), FMath::Min(To.Lo.Y, W.A.Y));
			To.Hi = FVector2f(FMath::Max(To.Hi.X, W.A.X), FMath::Max(To.Hi.Y, W.A.Y));
			const FVector2f B = W.A + W.Along * W.Long;
			for (int32 X = FMath::FloorToInt32((FMath::Min(W.A.X, B.X) - Near) / 4.f); X <= FMath::FloorToInt32((FMath::Max(W.A.X, B.X) + Near) / 4.f); ++X)
			{
				for (int32 Z = FMath::FloorToInt32((FMath::Min(W.A.Y, B.Y) - Near) / 4.f); Z <= FMath::FloorToInt32((FMath::Max(W.A.Y, B.Y) + Near) / 4.f); ++Z)
				{
					EdgesIn.FindOrAdd(FIntPoint(X, Z)).Add(Q);
				}
			}
		}
		for (int32 X = FMath::FloorToInt32(To.Lo.X / 16.f); X <= FMath::FloorToInt32(To.Hi.X / 16.f); ++X)
		{
			for (int32 Z = FMath::FloorToInt32(To.Lo.Y / 16.f); Z <= FMath::FloorToInt32(To.Hi.Y / 16.f); ++Z)
			{
				HousesIn.FindOrAdd(FIntPoint(X, Z)).Add(Me);
			}
		}
	}
	for (const TSharedPtr<FJsonValue>& One : J->GetArrayField(TEXT("built")))
	{
		const FJsonObject& B = *One->AsObject();
		const int64 Nv = B.GetIntegerField(TEXT("vertices")), Ni = B.GetIntegerField(TEXT("indices"));
		FBuilt& To = Built.AddDefaulted_GetRef();
		To.Material = B.GetStringField(TEXT("material"));
		To.V = Read<FVector3f>(*Ar, B, TEXT("v"), Nv);
		To.N = Read<FVector3f>(*Ar, B, TEXT("n"), Nv);
		To.Uv = Read<FVector2f>(*Ar, B, TEXT("uv"), Nv);
		To.Uv2.SetNumZeroed(Nv);
		const TArray<uint8> Rgba = Read<uint8>(*Ar, B, TEXT("c"), Nv * 4);
		for (int32 K = 0; K + 4 <= Rgba.Num(); K += 4)
		{
			To.C.Add(FColor(Rgba[K], Rgba[K + 1], Rgba[K + 2], Rgba[K + 3]));
		}
		To.I = Read<int32>(*Ar, B, TEXT("i"), Ni);
	}
	const FJsonObject& Solid = *J->GetObjectField(TEXT("solid"));
	BuiltFaces = Read<FVector3f>(*Ar, Solid, TEXT("at"), static_cast<int64>(Solid.GetIntegerField(TEXT("tris"))) * 3);
	UE_LOG(LogWowRelief, Display, TEXT("%s: %d houses, %d walls, %d things built for the slope"), *Folder, Houses.Num(), Edges.Num(), Built.Num());
	return Grids.Num() > 0 && Grids.Last().H.Num() > 0;
}

const FWowRelief::FGrid& FWowRelief::GridAt(double X, double Z) const
{
	for (const FGrid& G : Grids)
	{
		if (G.Holds(X, Z))
		{
			return G;
		}
	}
	return Grids.Last();
}

namespace
{
	// A value at the corners of squares, each cut from its north-west corner to its south-east one.
	template <typename TGrid>
	double On(const TGrid& G, const TArray<float>& H, double X, double Z)
	{
		double U = (X - G.X0) / G.Cell, V = (Z - G.Z0) / G.Cell;
		const int32 I = FMath::Clamp(static_cast<int32>(FMath::FloorToDouble(U)), 0, G.Nx - 1), J = FMath::Clamp(static_cast<int32>(FMath::FloorToDouble(V)), 0, G.Nz - 1);
		U = FMath::Clamp(U - I, 0.0, 1.0);
		V = FMath::Clamp(V - J, 0.0, 1.0);
		const int32 K = J * (G.Nx + 1) + I;
		const double A = H[K], D = H[K + G.Nx + 2];
		if (U >= V)
		{
			const double B = H[K + 1];
			return A + (B - A) * U + (D - B) * V;
		}
		const double B = H[K + G.Nx + 1];
		return A + (D - B) * U + (B - A) * V;
	}
}

double FWowRelief::GroundAt(double X, double Z) const
{
	const FGrid& G = GridAt(X, Z);
	return On(G, G.H, X, Z);
}

double FWowRelief::WildAt(double X, double Z) const
{
	const FGrid& G = GridAt(X, Z);
	return G.Wild.Num() ? On(G, G.Wild, X, Z) : 1.0;
}

bool FWowRelief::IsLitter(const FBox2& B) const
{
	const FVector3f M = B.Middle();
	if (B.Hi.Y - B.Lo.Y > 2.2f || B.Lo.Y > 1.f || WildAt(M.X, M.Z) < 0.5)
	{
		return false;
	}
	const uint32 Square = HashCombineFast(GetTypeHash(FMath::FloorToInt32(M.X / 12.f)), GetTypeHash(FMath::FloorToInt32(M.Z / 12.f)));
	return FMath::Frac(FMath::Sin(static_cast<float>(Square % 9973u)) * 437.5453f) < 0.8f;
}

FVector3f FWowRelief::NormalAt(double X, double Z, double Reach) const
{
	const double R = FMath::Max(Reach, GridAt(X, Z).Cell * 0.5);
	const double Dx = (GroundAt(X + R, Z) - GroundAt(X - R, Z)) / (2 * R), Dz = (GroundAt(X, Z + R) - GroundAt(X, Z - R)) / (2 * R);
	return FVector3f(-Dx, 1.f, -Dz).GetSafeNormal();
}

int32 FWowRelief::HouseAt(double X, double Z) const
{
	const TArray<int32>* In = HousesIn.Find(FIntPoint(FMath::FloorToInt32(X / 16.0), FMath::FloorToInt32(Z / 16.0)));
	for (const int32 K : In ? *In : TArray<int32>())
	{
		const FHouse& H = Houses[K];
		if (H.bRoof || X < H.Lo.X || X > H.Hi.X || Z < H.Lo.Y || Z > H.Hi.Y)
		{
			continue;
		}
		bool bIn = false;
		for (int32 Q = H.First; Q < H.First + H.Count; ++Q)
		{
			const FVector2f& A = Edges[Q].A;
			const FVector2f& B = Edges[Q + 1 < H.First + H.Count ? Q + 1 : H.First].A;
			if ((A.Y > Z) != (B.Y > Z) && X < (B.X - A.X) * (Z - A.Y) / (B.Y - A.Y) + A.X)
			{
				bIn = !bIn;
			}
		}
		if (bIn)
		{
			return K;
		}
	}
	return INDEX_NONE;
}

int32 FWowRelief::EdgeNear(const FVector2f& P, float Reach, float& Along, float& Off) const
{
	int32 Best = INDEX_NONE;
	float Least = Reach;
	const TArray<int32>* In = EdgesIn.Find(FIntPoint(FMath::FloorToInt32(P.X / 4.f), FMath::FloorToInt32(P.Y / 4.f)));
	for (const int32 Q : In ? *In : TArray<int32>())
	{
		const FEdge& E = Edges[Q];
		const FVector2f D = P - E.A;
		const float T = FMath::Clamp(FVector2f::DotProduct(D, E.Along), 0.f, E.Long);
		const float O = (D - E.Along * T).Size();
		// (Two houses' walls in one place: the one whose outer side this is.)
		const float Side = FVector2f::DotProduct(D, E.Out) < -0.02f ? 0.05f : 0.f;
		if (O + Side < Least)
		{
			Least = O + Side;
			Best = Q;
			Along = T;
			Off = FVector2f::DotProduct(D, E.Out);
		}
	}
	return Best;
}

float FWowRelief::ShiftAt(const FEdge& E, float Along, bool bShop) const
{
	const int32 N = bShop ? E.Shops : E.Windows, First = bShop ? E.FirstShop : E.FirstWindow;
	if (!bShop && FMath::Abs(Along - E.Long * 0.5f) < 1.2f)
	{
		return E.Door;       // (no window there: a house's door has the middle of its wall)
	}
	return Shifts[First + FMath::Clamp(FMath::FloorToInt32(Along / E.Long * N), 0, N - 1)];
}

FWowRelief::FFate FWowRelief::Decide(const FBox2& B, bool bFront) const
{
	FFate Out;
	const FVector3f M = B.Middle();
	const float Wide = FMath::Max(B.Hi.X - B.Lo.X, B.Hi.Z - B.Lo.Z);
	float Along = 0.f, Off = 0.f;
	const int32 Edge = EdgeNear(Flat(M), Near, Along, Off);
	int32 In = HouseAt(M.X, M.Z);
	if (In != INDEX_NONE && Houses[In].bGone)
	{
		Out.bGone = true;
		return Out;
	}
	if (In != INDEX_NONE && (Edge == INDEX_NONE || Off < -0.6f || Edges[Edge].House != In))
	{
		Out.By = Houses[In].Floor;           // (in a room, on a roof)
		return Out;
	}
	if (Edge == INDEX_NONE)
	{
		if (B.Lo.Y < 2.5f && (Wide > 5.f && B.Hi.Y - B.Lo.Y < 5.f))
		{
			Out.bFollow = true;
			return Out;
		}
		const float G = GroundAt(M.X, M.Z);
		float Least = G;
		if (Wide > 1.f)
		{
			for (int32 K = 0; K < 4; ++K)
			{
				Least = FMath::Min(Least, static_cast<float>(GroundAt(K & 1 ? B.Lo.X : B.Hi.X, K & 2 ? B.Lo.Z : B.Hi.Z)));
			}
		}
		Out.By = FMath::Lerp(G, Least, 0.35f);
		Out.Foot = G - Least + 0.4f;
		Out.bStands = true;
		return Out;
	}
	const FEdge& E = Edges[Edge];
	const FHouse& H = Houses[E.House];
	if (H.bGone)
	{
		Out.bGone = true;
		return Out;
	}
	const bool bLow = B.Lo.Y < H.Storey * 0.9f && B.Hi.Y < H.Storey + 0.8f;
	if (bLow && B.Lo.Y < 0.3f && Off > 0.45f)
	{
		Out.By = GroundAt(M.X, M.Z);         // (set out before the shop)
		Out.bStands = true;
		return Out;
	}
	const float Shift = ShiftAt(E, Along, E.bShops), Top = Shift + (E.bShops ? ShopTop : PlainTop);
	Out.By = H.Floor;
	if (bLow)
	{
		Out.By += Shift;
		return Out;
	}
	if (B.Lo.Y < 0.1f)
	{
		Out.Foot = FMath::Max(-Shift, 0.f) + 0.2f;      // (a pipe, all down the wall)
		return Out;
	}
	if (bFront && Shift > 0.25f && B.Lo.Y < (E.bShops ? Top : Shift + 0.3f) - 0.15f)
	{
		Out.bGone = true;                    // (the street has risen past it)
		return Out;
	}
	if (bFront && !H.bOpen && B.Lo.Y > H.Storey * 0.9f && B.Lo.Y < H.Storey * 1.9f && B.Hi.Y < H.Storey * 2.3f)
	{
		// The wall under the first floor, tall where the street falls away: its windows go on down.
		for (int32 K = 1; K < 6 && B.Lo.Y - H.Storey * K > Top + 0.15f; ++K)
		{
			Out.Again.Add(H.Floor - H.Storey * K);
		}
	}
	return Out;
}

void FWowRelief::Split(const FPoly& In, double A, double B, double C, FPoly& Under, FPoly& Over)
{
	Under.Reset();
	Over.Reset();
	const int32 N = In.Num();
	for (int32 K = 0; K < N; ++K)
	{
		const FPoint& P = In[K];
		const FPoint& Q = In[(K + 1) % N];
		const double Dp = A * P.P.X + B * P.P.Z - C, Dq = A * Q.P.X + B * Q.P.Z - C;
		if (Dp <= 1e-6)
		{
			Under.Add(P);
		}
		if (Dp >= -1e-6)
		{
			Over.Add(P);
		}
		if ((Dp < -1e-6 && Dq > 1e-6) || (Dp > 1e-6 && Dq < -1e-6))
		{
			const double T = Dp / (Dp - Dq);
			const FPoint R{P.P + (Q.P - P.P) * T, P.W + (Q.W - P.W) * T};
			Under.Add(R);
			Over.Add(R);
		}
	}
	// (Nothing but an edge on the line itself: no piece.)
	const auto Real = [A, B, C](const FPoly& X)
	{
		double Most = 0.0;
		for (const FPoint& P : X)
		{
			Most = FMath::Max(Most, FMath::Abs(A * P.P.X + B * P.P.Z - C));
		}
		return X.Num() >= 3 && Most > 1e-5;
	};
	const bool bUnder = Real(Under), bOver = Real(Over);
	if (!bUnder && !bOver)
	{
		Under = In;             // (it stands along the line: a kerb's face)
		Over.Reset();
		return;
	}
	if (!bUnder)
	{
		Under.Reset();
	}
	if (!bOver)
	{
		Over.Reset();
	}
}

void FWowRelief::Cut(const FVector3d (&T)[3], bool bHouses, TFunctionRef<void(const FPoly&, int32 House)> Each) const
{
	// One piece within one of the ground's triangles: apart along the walls of the houses that touch it.
	const auto ByHouses = [&](const FPoly& Piece)
	{
		if (Piece.Num() < 3)
		{
			return;
		}
		FBox2d B(ForceInit);
		for (const FPoint& P : Piece)
		{
			B += FVector2d(P.P.X, P.P.Z);
		}
		TArray<FPoly, TInlineAllocator<8>> Parts{Piece};
		TArray<int32, TInlineAllocator<16>> Seen;
		if (bHouses)
		{
			for (int32 X = FMath::FloorToInt32(B.Min.X / 4.0); X <= FMath::FloorToInt32(B.Max.X / 4.0); ++X)
			{
				for (int32 Z = FMath::FloorToInt32(B.Min.Y / 4.0); Z <= FMath::FloorToInt32(B.Max.Y / 4.0); ++Z)
				{
					const TArray<int32>* In = EdgesIn.Find(FIntPoint(X, Z));
					for (const int32 Q : In ? *In : TArray<int32>())
					{
						const FEdge& E = Edges[Q];
						const FVector2f End = E.A + E.Along * E.Long;
						if (Seen.Contains(Q) || FMath::Min(E.A.X, End.X) > B.Max.X || FMath::Max(E.A.X, End.X) < B.Min.X || FMath::Min(E.A.Y, End.Y) > B.Max.Y || FMath::Max(E.A.Y, End.Y) < B.Min.Y)
						{
							continue;
						}
						Seen.Add(Q);
						if (Parts.Num() > 48)
						{
							continue;
						}
						TArray<FPoly, TInlineAllocator<8>> Next;
						for (const FPoly& P : Parts)
						{
							FPoly Under, Over;
							Split(P, E.Out.X, E.Out.Y, E.Out.X * E.A.X + E.Out.Y * E.A.Y, Under, Over);
							if (Under.Num())
							{
								Next.Add(Under);
							}
							if (Over.Num())
							{
								Next.Add(Over);
							}
						}
						Parts = MoveTemp(Next);
					}
				}
			}
		}
		for (const FPoly& P : Parts)
		{
			FVector3d M = FVector3d::ZeroVector;
			for (const FPoint& Q : P)
			{
				M += Q.P / P.Num();
			}
			Each(P, bHouses ? HouseAt(M.X, M.Z) : INDEX_NONE);
		}
	};
	FPoly Left{{T[0], {1, 0, 0}}, {T[1], {0, 1, 0}}, {T[2], {0, 0, 1}}};
	// From the finest squares out: what lies in a grid is cut by it, the rest goes on to the next.
	TArray<FPoly> Rest{Left};
	for (int32 K = 0; K < Grids.Num() && Rest.Num(); ++K)
	{
		const FGrid& G = Grids[K];
		const bool bLast = K == Grids.Num() - 1;
		TArray<FPoly> Next;
		for (const FPoly& P : Rest)
		{
			FPoly Inside = P, A, B;
			const double Sides[4][3] = {{-1, 0, -G.X0}, {1, 0, G.X0 + G.Nx * G.Cell}, {0, -1, -G.Z0}, {0, 1, G.Z0 + G.Nz * G.Cell}};
			if (!bLast)
			{
				for (const double (&S)[3] : Sides)
				{
					if (Inside.Num() == 0)
					{
						break;
					}
					Split(Inside, S[0], S[1], S[2], A, B);
					if (B.Num())
					{
						Next.Add(B);
					}
					Inside = A;
				}
			}
			if (Inside.Num() < 3)
			{
				continue;
			}
			FBox2d Box(ForceInit);
			for (const FPoint& Q : Inside)
			{
				Box += FVector2d(Q.P.X, Q.P.Z);
			}
			const int32 J0 = FMath::Clamp(FMath::FloorToInt32((Box.Min.Y - G.Z0) / G.Cell + 1e-6), 0, G.Nz - 1), J1 = FMath::Clamp(FMath::FloorToInt32((Box.Max.Y - G.Z0) / G.Cell - 1e-6), J0, G.Nz - 1);
			for (int32 J = J0; J <= J1; ++J)
			{
				FPoly Row = Inside;
				if (J > J0)
				{
					Split(Row, 0, -1, -(G.Z0 + J * G.Cell), A, B);
					Row = A;
				}
				if (J < J1 && Row.Num())
				{
					Split(Row, 0, 1, G.Z0 + (J + 1) * G.Cell, A, B);
					Row = A;
				}
				if (Row.Num() < 3)
				{
					continue;
				}
				double X0 = 1e12, X1 = -1e12;
				for (const FPoint& Q : Row)
				{
					X0 = FMath::Min(X0, Q.P.X);
					X1 = FMath::Max(X1, Q.P.X);
				}
				const int32 I0 = FMath::Clamp(FMath::FloorToInt32((X0 - G.X0) / G.Cell + 1e-6), 0, G.Nx - 1), I1 = FMath::Clamp(FMath::FloorToInt32((X1 - G.X0) / G.Cell - 1e-6), I0, G.Nx - 1);
				for (int32 I = I0; I <= I1; ++I)
				{
					FPoly One = Row;
					if (I < I1)
					{
						Split(Row, 1, 0, G.X0 + (I + 1) * G.Cell, One, B);
						Row = B;
					}
					if (One.Num() < 3)
					{
						continue;
					}
					// The square's own diagonal: x - z = const.
					Split(One, 1, -1, G.X0 + I * G.Cell - G.Z0 - J * G.Cell, A, B);
					ByHouses(A);
					ByHouses(B);
				}
			}
		}
		Rest = MoveTemp(Next);
	}
}

void FWowRelief::Raise(const FWowSurfaceArrays& S, const FVector3f& Origin, EWowLies Lies, FTouches Touches)
{
	TArray<FVector3f> V, N;
	TArray<TArray<FVector2f>> Uvs;
	Uvs.SetNum(S.Uvs.Num());
	TArray<FColor> C;
	TArray<int32> I;
	TArray<float> Lift;
	TArray<int32> Kept;           // the triangles brought in
	Kept.Reserve(S.I.Num());
	for (int32 K = 0; K + 2 < S.I.Num(); K += 3)
	{
		if (S.V.IsValidIndex(S.I[K]) && S.V.IsValidIndex(S.I[K + 1]) && S.V.IsValidIndex(S.I[K + 2]) && Touches(S.V[S.I[K]] + Origin, S.V[S.I[K + 1]] + Origin, S.V[S.I[K + 2]] + Origin))
		{
			Kept.Append(&S.I[K], 3);
		}
	}
	const auto Same = [&](int32 From, float By, float Down)
	{
		V.Add(S.V[From] + FVector3f(0.f, By - Down, 0.f));
		N.Add(S.N[From]);
		for (int32 U = 0; U < Uvs.Num(); ++U)
		{
			Uvs[U].Add((*S.Uvs[U])[From]);
		}
		C.Add(S.C[From]);
		Lift.Add(By);
		return V.Num() - 1;
	};
	// A triangle laid along the ground, in pieces.
	const auto Laid = [&](const int32* Q, bool bHouses, bool bPaint)
	{
		const FVector3d T[3] = {FVector3d(S.V[Q[0]] + Origin), FVector3d(S.V[Q[1]] + Origin), FVector3d(S.V[Q[2]] + Origin)};
		const FVector3f Face = FVector3f::CrossProduct(S.V[Q[1]] - S.V[Q[0]], S.V[Q[2]] - S.V[Q[0]]);
		Cut(T, bHouses, [&](const FPoly& P, int32 House)
		{
			if (House != INDEX_NONE && !Houses[House].bOpen && !Houses[House].bGone)
			{
				return;               // (under a house nobody goes into)
			}
			const int32 First = V.Num();
			for (const FPoint& One : P)
			{
				const bool bRoom = House != INDEX_NONE && !Houses[House].bGone;
				const float By = bRoom ? Houses[House].Floor : static_cast<float>(GroundAt(One.P.X, One.P.Z));
				V.Add(FVector3f(One.P) - Origin + FVector3f(0.f, By, 0.f));
				FVector3f Dir = S.N[Q[0]] * One.W.X + S.N[Q[1]] * One.W.Y + S.N[Q[2]] * One.W.Z;
				if (!bRoom && Dir.Y > 0.7f)
				{
					Dir = NormalAt(One.P.X, One.P.Z);
				}
				N.Add(Dir);
				for (int32 U = 0; U < Uvs.Num(); ++U)
				{
					const TArray<FVector2f>& From = *S.Uvs[U];
					Uvs[U].Add(From[Q[0]] * One.W.X + From[Q[1]] * One.W.Y + From[Q[2]] * One.W.Z);
				}
				FColor Hue = S.C[Q[0]];
				if (bPaint)
				{
					// How wild the ground is here, for the ground's own shader (WowWild): paving, or earth and rock.
					Hue = FColor(255, 255, 255, bRoom ? 0 : static_cast<uint8>(FMath::Clamp(WildAt(One.P.X, One.P.Z), 0.0, 1.0) * 255.0));
				}
				else if (S.C[Q[0]] != S.C[Q[1]] || S.C[Q[0]] != S.C[Q[2]])
				{
					const FVector4f A(S.C[Q[0]].R, S.C[Q[0]].G, S.C[Q[0]].B, S.C[Q[0]].A), B(S.C[Q[1]].R, S.C[Q[1]].G, S.C[Q[1]].B, S.C[Q[1]].A), D(S.C[Q[2]].R, S.C[Q[2]].G, S.C[Q[2]].B, S.C[Q[2]].A);
					const FVector4f M = A * One.W.X + B * One.W.Y + D * One.W.Z;
					Hue = FColor(static_cast<uint8>(M.X), static_cast<uint8>(M.Y), static_cast<uint8>(M.Z), static_cast<uint8>(M.W));
				}
				C.Add(Hue);
				Lift.Add(By);
			}
			for (int32 K = 1; K + 1 < P.Num(); ++K)
			{
				const FVector3f Turn = FVector3f::CrossProduct(FVector3f(P[K].P - P[0].P), FVector3f(P[K + 1].P - P[0].P));
				if (Turn.SizeSquared() < 1e-10f)
				{
					continue;
				}
				const bool bSame = FVector3f::DotProduct(Turn, Face) >= 0.f;
				I.Append({First, First + (bSame ? K : K + 1), First + (bSame ? K + 1 : K)});
			}
		});
	};

	if (Lies == EWowLies::Ground)
	{
		for (int32 K = 0; K < Kept.Num(); K += 3)
		{
			Laid(&Kept[K], true, true);
		}
	}
	else
	{
		TArray<int32> Loose;          // of walls: what belongs to no house
		if (Lies == EWowLies::Walls)
		{
			for (int32 K = 0; K < Kept.Num(); K += 3)
			{
				const int32* Q = &Kept[K];
				const FVector3f A = S.V[Q[0]] + Origin, B = S.V[Q[1]] + Origin, D = S.V[Q[2]] + Origin, M = (A + B + D) / 3.f;
				const FVector3f Dir = S.N[Q[0]];
				int32 House = INDEX_NONE;
				if (FMath::Abs(Dir.Y) < 0.5f)
				{
					const int32 In = HouseAt(M.X - Dir.X * 0.12f, M.Z - Dir.Z * 0.12f), Before = HouseAt(M.X + Dir.X * 0.12f, M.Z + Dir.Z * 0.12f);
					const bool bIndoors = S.C[Q[0]].A < 128;
					House = bIndoors ? (Before != INDEX_NONE ? Before : In) : (In != INDEX_NONE ? In : Before);
				}
				else
				{
					House = HouseAt(M.X, M.Z);
				}
				if (House == INDEX_NONE)
				{
					float Along = 0.f, Off = 0.f;
					const int32 E = EdgeNear(Flat(M), Near, Along, Off);
					House = E == INDEX_NONE ? INDEX_NONE : Edges[E].House;
				}
				if (House == INDEX_NONE)
				{
					Loose.Append(Q, 3);
					continue;
				}
				const FHouse& H = Houses[House];
				if (H.bGone)
				{
					continue;
				}
				for (int32 J = 0; J < 3; ++J)
				{
					const bool bFoot = FMath::Abs(Dir.Y) < 0.5f && S.V[Q[J]].Y + Origin.Y < 0.03f;
					I.Add(Same(Q[J], H.Floor, bFoot ? FMath::Max(H.Floor - H.Low, 0.f) + Buried : 0.f));
				}
			}
			Kept = MoveTemp(Loose);
		}
		if (Kept.Num())
		{
			FPieces Pieces(S.V, Kept);
			TMap<int32, FBox2> Boxes;
			for (const int32 K : Kept)
			{
				Boxes.FindOrAdd(Pieces.Of(K)).Add(S.V[K] + Origin);
			}
			TMap<int32, FFate> Fates;
			for (const TPair<int32, FBox2>& B : Boxes)
			{
				FFate F;
				const float Wide = FMath::Max(B.Value.Hi.X - B.Value.Lo.X, B.Value.Hi.Z - B.Value.Lo.Z);
				const FVector3f M = B.Value.Middle();
				if (Lies == EWowLies::Water)
				{
					F.By = Wide > SeaSize ? 0.f : static_cast<float>(GroundAt(M.X, M.Z));
				}
				else if (Lies == EWowLies::Far)
				{
					const int32 In = Wide < 200.f ? HouseAt(M.X, M.Z) : INDEX_NONE;
					F.bGone = In != INDEX_NONE && Houses[In].bGone;
					if (Wide > 200.f)
					{
						F.bFollow = true;
					}
					else
					{
						double Least = 1e9, Most = -1e9;
						for (int32 K = 0; K < 5; ++K)
						{
							const double G = K == 4 ? GroundAt(M.X, M.Z) : GroundAt(K & 1 ? B.Value.Lo.X : B.Value.Hi.X, K & 2 ? B.Value.Lo.Z : B.Value.Hi.Z);
							Least = FMath::Min(Least, G);
							Most = FMath::Max(Most, G);
						}
						F.By = In != INDEX_NONE ? Houses[In].Floor : static_cast<float>(FMath::Lerp(Least, Most, 0.6));
						F.Foot = F.By - static_cast<float>(Least) + 1.f;
					}
				}
				else
				{
					F = Decide(B.Value, Lies == EWowLies::Fronts);
				}
				Fates.Add(B.Key, MoveTemp(F));
			}
			TMap<TPair<int32, int32>, int32> There;        // [old corner, which copy] -> new
			for (int32 K = 0; K < Kept.Num(); K += 3)
			{
				const FFate& F = Fates[Pieces.Of(Kept[K])];
				if (F.bGone)
				{
					continue;
				}
				if (F.bFollow)
				{
					if (Lies == EWowLies::Far)
					{
						for (int32 J = 0; J < 3; ++J)
						{
							const FVector3f P = S.V[Kept[K + J]] + Origin;
							I.Add(Same(Kept[K + J], GroundAt(P.X, P.Z), P.Y < 0.05f ? 2.f : 0.f));
						}
					}
					else
					{
						Laid(&Kept[K], false, false);
					}
					continue;
				}
				for (int32 Copy = -1; Copy < F.Again.Num(); ++Copy)
				{
					for (int32 J = 0; J < 3; ++J)
					{
						const int32 From = Kept[K + J];
						int32& To = There.FindOrAdd({From, Copy}, INDEX_NONE);
						if (To == INDEX_NONE)
						{
							const bool bFoot = S.V[From].Y + Origin.Y < 0.05f;
							To = Same(From, Copy < 0 ? F.By : F.Again[Copy], bFoot ? F.Foot : 0.f);
						}
						I.Add(To);
					}
				}
			}
		}
	}
	S.V = MoveTemp(V);
	S.N = MoveTemp(N);
	for (int32 U = 0; U < Uvs.Num(); ++U)
	{
		*S.Uvs[U] = MoveTemp(Uvs[U]);
	}
	S.C = MoveTemp(C);
	S.I = MoveTemp(I);
	S.Lift = MoveTemp(Lift);
}

namespace
{
	// Turns a basis (three columns) so that up is `Up`, and its way round stays its own.
	void Tilt(float* M, const FVector3f& Up)
	{
		const FQuat4f Turn = FQuat4f::FindBetweenNormals(FVector3f(0.f, 1.f, 0.f), Up);
		for (int32 K = 0; K < 9; K += 3)
		{
			const FVector3f D = Turn.RotateVector(FVector3f(M[K], M[K + 1], M[K + 2]));
			M[K] = D.X;
			M[K + 1] = D.Y;
			M[K + 2] = D.Z;
		}
	}
}

bool FWowRelief::RaisePlace(float* P, const FVector3f& Lo, const FVector3f& Hi) const
{
	FBox2 B;
	for (int32 K = 0; K < 8; ++K)
	{
		const FVector3f C(K & 1 ? Lo.X : Hi.X, K & 2 ? Lo.Y : Hi.Y, K & 4 ? Lo.Z : Hi.Z);
		B.Add(FVector3f(P[0], P[1], P[2]) * C.X + FVector3f(P[3], P[4], P[5]) * C.Y + FVector3f(P[6], P[7], P[8]) * C.Z + FVector3f(P[9], P[10], P[11]));
	}
	const FVector3f Size = B.Hi - B.Lo;
	const FFate F = Decide(B, false);
	if (F.bGone || (F.bStands && IsLitter(B)))
	{
		return false;
	}
	if (F.bFollow || F.bStands)
	{
		// Low and broad: it lies on the slope. Tall or thin: upright, its foot in the ground.
		const float X = P[9], Z = P[11], Broad = FMath::Min(Size.X, Size.Z);
		const FVector3f Up = NormalAt(X, Z, FMath::Clamp(Broad * 0.5f, 0.4f, 2.f));
		if (Size.Y < 2.2f && FMath::Max(Size.X, Size.Z) > 0.3f && Up.Y > 0.75f)
		{
			Tilt(P, Up);
			P[10] += GroundAt(X, Z);
		}
		else
		{
			const float Slope = FMath::Sqrt(FMath::Max(1.f - Up.Y * Up.Y, 0.f)) / FMath::Max(Up.Y, 0.3f);
			P[10] += GroundAt(X, Z) - FMath::Min(Slope * 0.25f, 0.2f);
		}
		return true;
	}
	P[10] += F.By;
	return true;
}

bool FWowRelief::RaiseBox(float* P) const
{
	const FVector3f X(P[0], P[1], P[2]), Y(P[3], P[4], P[5]), Z(P[6], P[7], P[8]), At(P[9], P[10], P[11]);
	const FVector3f Half(0.5f * (FMath::Abs(X.X) + FMath::Abs(Y.X) + FMath::Abs(Z.X)), 0.5f * (FMath::Abs(X.Y) + FMath::Abs(Y.Y) + FMath::Abs(Z.Y)), 0.5f * (FMath::Abs(X.Z) + FMath::Abs(Y.Z) + FMath::Abs(Z.Z)));
	if (FMath::Max(Half.X, Half.Z) > 150.f)
	{
		if (Half.Y < 5.f)
		{
			return false;            // (the flat ground: GroundFaces is there instead)
		}
		// The match's own edge, unseen: from under the lowest street to over the highest.
		P[4] = 260.f;
		P[10] = 90.f;
		return true;
	}
	FBox2 B;
	B.Add(At - Half);
	B.Add(At + Half);
	const FFate F = Decide(B, false);
	if (F.bGone || (F.bStands && IsLitter(B)))
	{
		return false;
	}
	if (F.bFollow || F.bStands)
	{
		const FVector3f Up = NormalAt(At.X, At.Z, FMath::Clamp(FMath::Min(Half.X, Half.Z), 0.4f, 2.f));
		const float G = GroundAt(At.X, At.Z);
		if (Half.Y * 2.f < 2.2f && Up.Y > 0.75f)
		{
			Tilt(P, Up);
			P[9] += Up.X * At.Y;
			P[10] = G + Up.Y * At.Y;
			P[11] += Up.Z * At.Y;
		}
		else
		{
			P[10] += G;
		}
		return true;
	}
	P[10] += F.By;
	return true;
}

void FWowRelief::RaiseFaces(TArray<FVector3f>& Faces) const
{
	// (As the walls: a face at a time where it is a house's, or else with the piece it is part of.)
	TArray<int32> All, Loose;
	All.SetNumUninitialized(Faces.Num());
	for (int32 K = 0; K < Faces.Num(); ++K)
	{
		All[K] = K;
	}
	TArray<FVector3f> Out;
	Out.Reserve(Faces.Num());
	for (int32 K = 0; K + 2 < Faces.Num(); K += 3)
	{
		const FVector3f A = Faces[K], B = Faces[K + 1], D = Faces[K + 2], M = (A + B + D) / 3.f;
		// (Godot's faces are wound clockwise.)
		const FVector3f Dir = FVector3f::CrossProduct(D - A, B - A).GetSafeNormal();
		const bool bWall = FMath::Abs(Dir.Y) < 0.5f;
		int32 House = bWall ? HouseAt(M.X - Dir.X * 0.12f, M.Z - Dir.Z * 0.12f) : HouseAt(M.X, M.Z);
		if (House == INDEX_NONE && bWall)
		{
			House = HouseAt(M.X + Dir.X * 0.12f, M.Z + Dir.Z * 0.12f);
		}
		if (House == INDEX_NONE)
		{
			Loose.Append({K, K + 1, K + 2});
			continue;
		}
		const FHouse& H = Houses[House];
		if (H.bGone)
		{
			continue;
		}
		for (int32 J = 0; J < 3; ++J)
		{
			const FVector3f& P = Faces[K + J];
			Out.Add(P + FVector3f(0.f, H.Floor - (bWall && P.Y < 0.03f ? FMath::Max(H.Floor - H.Low, 0.f) + Buried : 0.f), 0.f));
		}
	}
	if (Loose.Num())
	{
		FPieces Pieces(Faces, Loose);
		TMap<int32, FBox2> Boxes;
		for (const int32 K : Loose)
		{
			Boxes.FindOrAdd(Pieces.Of(K)).Add(Faces[K]);
		}
		TMap<int32, FFate> Fates;
		for (const TPair<int32, FBox2>& B : Boxes)
		{
			Fates.Add(B.Key, Decide(B.Value, false));
		}
		for (int32 K = 0; K < Loose.Num(); K += 3)
		{
			const FFate& F = Fates[Pieces.Of(Loose[K])];
			if (F.bGone)
			{
				continue;
			}
			if (F.bFollow)
			{
				const FVector3d T[3] = {FVector3d(Faces[Loose[K]]), FVector3d(Faces[Loose[K + 1]]), FVector3d(Faces[Loose[K + 2]])};
				const FVector3f Face = FVector3f::CrossProduct(FVector3f(T[1] - T[0]), FVector3f(T[2] - T[0]));
				Cut(T, false, [&](const FPoly& P, int32)
				{
					const auto Up = [&](const FPoint& Q) { return FVector3f(Q.P) + FVector3f(0.f, GroundAt(Q.P.X, Q.P.Z), 0.f); };
					for (int32 J = 1; J + 1 < P.Num(); ++J)
					{
						const FVector3f Turn = FVector3f::CrossProduct(FVector3f(P[J].P - P[0].P), FVector3f(P[J + 1].P - P[0].P));
						if (Turn.SizeSquared() > 1e-10f)
						{
							const bool bSame = FVector3f::DotProduct(Turn, Face) >= 0.f;
							Out.Append({Up(P[0]), Up(P[bSame ? J : J + 1]), Up(P[bSame ? J + 1 : J])});
						}
					}
				});
				continue;
			}
			for (int32 J = 0; J < 3; ++J)
			{
				const FVector3f& P = Faces[Loose[K + J]];
				Out.Add(P + FVector3f(0.f, F.By - (P.Y < 0.05f ? F.Foot : 0.f), 0.f));
			}
		}
	}
	Faces = MoveTemp(Out);
}

void FWowRelief::GroundFaces(double X, double Z, double Radius, TArray<FVector3f>& Out) const
{
	const double R = Radius + 40.0;
	const FVector3d A(X - R, 0, Z - R), B(X + R, 0, Z - R), C(X + R, 0, Z + R), D(X - R, 0, Z + R);
	const FVector3d Two[2][3] = {{A, B, C}, {A, C, D}};
	for (const FVector3d (&T)[3] : Two)
	{
		Cut(T, true, [&](const FPoly& P, int32 House)
		{
			if (House != INDEX_NONE && !Houses[House].bOpen && !Houses[House].bGone)
			{
				return;
			}
			const auto Up = [&](const FPoint& Q) { return FVector3f(Q.P.X, House != INDEX_NONE && !Houses[House].bGone ? Houses[House].Floor : GroundAt(Q.P.X, Q.P.Z), Q.P.Z); };
			for (int32 K = 1; K + 1 < P.Num(); ++K)
			{
				// (Clockwise from above, as Godot's are.)
				const FVector3f P0 = Up(P[0]), P1 = Up(P[K]), P2 = Up(P[K + 1]);
				const float Turn = FVector3f::CrossProduct(P2 - P0, P1 - P0).Y;
				if (FMath::Abs(Turn) > 1e-6f)
				{
					Out.Append({P0, Turn > 0.f ? P1 : P2, Turn > 0.f ? P2 : P1});
				}
			}
		});
	}
}

// ---- For the other steps

namespace
{
	const FWowRelief* Opened(const FString& Folder)
	{
		static FString Which;
		static TUniquePtr<FWowRelief> Kept;
		static FDateTime When;
		const FDateTime Now = IFileManager::Get().GetTimeStamp(*(Folder / TEXT("relief.bin")));
		if (!Kept || Which != Folder || When != Now)
		{
			Which = Folder;
			When = Now;
			Kept = MakeUnique<FWowRelief>();
			if (!Kept->Load(Folder))
			{
				Kept.Reset();
			}
		}
		return Kept.Get();
	}

	// Unreal's place and turn as the twelve numbers of the rules' axes, and back (Core/WowConvert.h).
	void ToRules(const FTransform& T, float* P)
	{
		const FMatrix M = T.ToMatrixWithScale();
		const FVector X = M.GetScaledAxis(EAxis::X), Y = M.GetScaledAxis(EAxis::Y), Z = M.GetScaledAxis(EAxis::Z), O = M.GetOrigin();
		const auto Turn = [](const FVector& D) { return FVector3f(D.Y, D.Z, -D.X); };
		const FVector3f Rx = Turn(Y), Ry = Turn(Z), Rz = -Turn(X), Ro = Turn(O) * 0.01f;
		const FVector3f All[4] = {Rx, Ry, Rz, Ro};
		for (int32 K = 0; K < 4; ++K)
		{
			P[K * 3] = All[K].X;
			P[K * 3 + 1] = All[K].Y;
			P[K * 3 + 2] = All[K].Z;
		}
	}
	FTransform FromRules(const float* P)
	{
		const auto Turn = [](float X, float Y, float Z) { return FVector(-Z, X, Y); };
		return FTransform(FMatrix(-Turn(P[6], P[7], P[8]), Turn(P[0], P[1], P[2]), Turn(P[3], P[4], P[5]), Turn(P[9], P[10], P[11]) * 100.0));
	}
}

TArray<FVector> UWowReliefLibrary::OnGround(const FString& Folder, const TArray<FVector>& At)
{
	TArray<FVector> Out = At;
	if (const FWowRelief* R = Opened(Folder))
	{
		for (FVector& P : Out)
		{
			P.Z += R->GroundAt(P.Y * 0.01, -P.X * 0.01) * 100.0;
		}
	}
	return Out;
}

int32 UWowReliefLibrary::RaiseLevel(const FString& Folder, const TArray<FString>& Folders)
{
	const FWowRelief* R = Opened(Folder);
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	int32 Moved = 0;
	if (!R || !World)
	{
		return 0;
	}
	for (TActorIterator<AActor> It(World); It; ++It)
	{
		FString Path = It->GetFolderPath().ToString(), Head;
		if (Path.Split(TEXT("/"), &Head, nullptr))
		{
			Path = Head;
		}
		if (!Folders.Contains(Path) || It->Tags.Contains(OnTheHill))
		{
			continue;
		}
		TArray<UStaticMeshComponent*> All;
		It->GetComponents(All);
		for (UStaticMeshComponent* C : All)
		{
			if (!C->GetStaticMesh())
			{
				continue;
			}
			const FBox Box = C->GetStaticMesh()->GetBoundingBox();
			// (Its corners in the rules' axes and metres.)
			const FVector3f Lo(Box.Min.Y * 0.01, Box.Min.Z * 0.01, -Box.Max.X * 0.01), Hi(Box.Max.Y * 0.01, Box.Max.Z * 0.01, -Box.Min.X * 0.01);
			float P[12];
			if (UInstancedStaticMeshComponent* Many = Cast<UInstancedStaticMeshComponent>(C))
			{
				TArray<int32> Gone;
				for (int32 K = 0; K < Many->GetInstanceCount(); ++K)
				{
					FTransform T;
					Many->GetInstanceTransform(K, T, true);
					ToRules(T, P);
					if (R->RaisePlace(P, Lo, Hi))
					{
						Many->UpdateInstanceTransform(K, FromRules(P), true, false, true);
						++Moved;
					}
					else
					{
						Gone.Add(K);
					}
				}
				Many->RemoveInstances(Gone);
				Many->MarkRenderStateDirty();
			}
			else
			{
				ToRules(C->GetComponentTransform(), P);
				if (R->RaisePlace(P, Lo, Hi))
				{
					C->SetWorldTransform(FromRules(P));
					++Moved;
				}
			}
		}
		It->Tags.Add(OnTheHill);
		It->MarkPackageDirty();
	}
	return Moved;
}
