#include "WowFaceMath.h"

#include "Async/ParallelFor.h"
#include "DNA.h"
#include "DNAReader.h"
#include "Engine/SkeletalMesh.h"
#include "MeshDescription.h"
#include "Misc/FileHelper.h"
#include "Serialization/MemoryReader.h"
#include "SkeletalMeshAttributes.h"

namespace WowFace
{
	TSharedPtr<IDNAReader> Archetype()
	{
		UDNA* Dna = LoadObject<UDNA>(nullptr, TEXT("/MetaHumanCharacter/Face/SKM_Face_DNA.SKM_Face_DNA"));
		return Dna ? Dna->GetDNAReader() : nullptr;
	}

	static FVector2f UVOf(const IDNAReader& Dna, int32 Mesh, int32 Index)
	{
		const FTextureCoordinate T = Dna.GetVertexTextureCoordinate(Mesh, Index);
		return FVector2f(T.U, 1.f - T.V);
	}

	FSkin ReadDna(const IDNAReader& Dna, int32 Mesh)
	{
		FSkin S;
		for (uint32 K = 0; K < Dna.GetVertexPositionCount(Mesh); ++K)
		{
			S.At.Add(FVector3f(Dna.GetVertexPosition(Mesh, K)));
		}
		for (uint32 F = 0; F < Dna.GetFaceCount(Mesh); ++F)
		{
			const TArrayView<const uint32> L = Dna.GetFaceVertexLayoutIndices(Mesh, F);
			for (int32 K = 1; K + 1 < L.Num(); ++K)
			{
				FIntVector3 T;
				const uint32 C[3] = {L[0], L[K], L[K + 1]};
				for (int32 I = 0; I < 3; ++I)
				{
					const FVertexLayout V = Dna.GetVertexLayout(Mesh, C[I]);
					T[I] = V.Position;
					S.UV.Add(UVOf(Dna, Mesh, V.TextureCoordinate));
				}
				S.Faces.Add(T);
			}
		}
		return S;
	}

	FSkin ReadSlot(const USkeletalMesh& Mesh, FName Slot, FVector4 Within)
	{
		FSkin S;
		const FMeshDescription* D = Mesh.GetMeshDescription(0);
		if (!D)
		{
			return S;
		}
		FSkeletalMeshConstAttributes A(*D);
		const auto At = A.GetVertexPositions();
		const auto UV = A.GetVertexInstanceUVs();
		const auto Names = A.GetPolygonGroupMaterialSlotNames();
		TMap<int32, int32> New;
		for (const FTriangleID T : D->Triangles().GetElementIDs())
		{
			if (Slot != NAME_None && !Names[D->GetTrianglePolygonGroup(T)].ToString().Contains(Slot.ToString()))
			{
				continue;
			}
			const TArrayView<const FVertexInstanceID> C = D->GetTriangleVertexInstances(T);
			FVector2f U[3];
			bool bIn = true;
			for (int32 I = 0; I < 3; ++I)
			{
				U[I] = UV.Get(C[I], 0);
				bIn &= U[I].X >= Within.X && U[I].Y >= Within.Y && U[I].X <= Within.Z && U[I].Y <= Within.W;
			}
			if (!bIn)
			{
				continue;
			}
			FIntVector3 F;
			for (int32 I = 0; I < 3; ++I)
			{
				const FVertexID V = D->GetVertexInstanceVertex(C[I]);
				int32* Have = New.Find(V.GetValue());
				if (!Have)
				{
					Have = &New.Add(V.GetValue(), S.At.Add(At[V]));
				}
				F[I] = *Have;
				S.UV.Add(U[I]);
			}
			S.Faces.Add(F);
		}
		return S;
	}

	FVector3f AtUV(const FSkin& S, FVector2f P, int32* Face, FVector3f* Share)
	{
		float Best = FLT_MAX;
		FVector3f Out = FVector3f::ZeroVector;
		for (int32 F = 0; F < S.Faces.Num(); ++F)
		{
			const FVector3f A(S.UV[F * 3], 0.f), B(S.UV[F * 3 + 1], 0.f), C(S.UV[F * 3 + 2], 0.f);
			const FVector3f Q = FVector3f(FMath::ClosestPointOnTriangleToPoint(FVector(P.X, P.Y, 0.0), FVector(A), FVector(B), FVector(C)));
			const float D = FVector3f::DistSquared(Q, FVector3f(P, 0.f));
			if (D < Best)
			{
				Best = D;
				const FVector3f W = FVector3f(FMath::GetBaryCentric2D(FVector(Q), FVector(A), FVector(B), FVector(C)));
				Out = S.At[S.Faces[F].X] * W.X + S.At[S.Faces[F].Y] * W.Y + S.At[S.Faces[F].Z] * W.Z;
				if (Face)
				{
					*Face = F;
				}
				if (Share)
				{
					*Share = W;
				}
			}
		}
		return Out;
	}

	FTransform3f Laid(const TArray<FVector3f>& From, const TArray<FVector3f>& To)
	{
		FVector3f A = FVector3f::ZeroVector, B = FVector3f::ZeroVector;
		for (int32 K = 0; K < From.Num(); ++K)
		{
			A += From[K] / From.Num();
			B += To[K] / To.Num();
		}
		double S[3][3] = {};
		double Big = 0.0, Small = 0.0;
		for (int32 K = 0; K < From.Num(); ++K)
		{
			const FVector3f P = From[K] - A, Q = To[K] - B;
			for (int32 I = 0; I < 3; ++I)
			{
				for (int32 J = 0; J < 3; ++J)
				{
					S[I][J] += P[I] * Q[J];
				}
			}
			Small += P.SizeSquared();
			Big += Q.SizeSquared();
		}
		const double N[4][4] = {
			{S[0][0] + S[1][1] + S[2][2], S[1][2] - S[2][1], S[2][0] - S[0][2], S[0][1] - S[1][0]},
			{S[1][2] - S[2][1], S[0][0] - S[1][1] - S[2][2], S[0][1] + S[1][0], S[2][0] + S[0][2]},
			{S[2][0] - S[0][2], S[0][1] + S[1][0], S[1][1] - S[0][0] - S[2][2], S[1][2] + S[2][1]},
			{S[0][1] - S[1][0], S[2][0] + S[0][2], S[1][2] + S[2][1], S[2][2] - S[0][0] - S[1][1]}};
		double V[4] = {1.0, 0.2, 0.3, 0.4};
		const double Lift = Small + Big;     // (every eigenvalue positive: the largest wins)
		for (int32 Turn = 0; Turn < 400; ++Turn)
		{
			double W[4];
			double L = 0.0;
			for (int32 I = 0; I < 4; ++I)
			{
				W[I] = Lift * V[I];
				for (int32 J = 0; J < 4; ++J)
				{
					W[I] += N[I][J] * V[J];
				}
				L += W[I] * W[I];
			}
			for (int32 I = 0; I < 4; ++I)
			{
				V[I] = W[I] / FMath::Sqrt(L);
			}
		}
		const FQuat4f Q(static_cast<float>(V[1]), static_cast<float>(V[2]), static_cast<float>(V[3]), static_cast<float>(V[0]));
		const float Scale = static_cast<float>(FMath::Sqrt(Big / FMath::Max(Small, 1e-9)));
		return FTransform3f(Q, B - Q.RotateVector(A * Scale), FVector3f(Scale));
	}

	TArray<FVector3f> NormalsOf(TConstArrayView<FVector3f> At, const TArray<FIntVector3>& Faces)
	{
		TArray<FVector3f> N;
		N.SetNumZeroed(At.Num());
		for (const FIntVector3& F : Faces)
		{
			const FVector3f Way = FVector3f::CrossProduct(At[F.Z] - At[F.X], At[F.Y] - At[F.X]);
			N[F.X] += Way;
			N[F.Y] += Way;
			N[F.Z] += Way;
		}
		for (FVector3f& V : N)
		{
			V.Normalize();
		}
		return N;
	}

	bool FFitted::Read(const IDNAReader& Dna, const FString& File)
	{
		TArray<uint8> Bytes;
		if (!FFileHelper::LoadFileToArray(Bytes, *File))
		{
			return false;
		}
		FMemoryReader Ar(Bytes);
		Ar << At;
		First = {0};
		for (const uint16 M : Dna.GetMeshIndicesForLOD(0))
		{
			First.Add(First.Last() + Dna.GetVertexPositionCount(M));
		}
		return First.Last() == At.Num();
	}

	TArray<TArray<int32>> Neighbours(int32 Vertices, const TArray<FIntVector3>& Faces)
	{
		TArray<TArray<int32>> Near;
		Near.SetNum(Vertices);
		for (const FIntVector3& F : Faces)
		{
			for (int32 I = 0; I < 3; ++I)
			{
				Near[F[I]].AddUnique(F[(I + 1) % 3]);
				Near[F[I]].AddUnique(F[(I + 2) % 3]);
			}
		}
		return Near;
	}

	void Smooth(TArray<FVector3f>& Values, const TArray<TArray<int32>>& Near, int32 Passes)
	{
		TArray<FVector3f> Next = Values;
		for (int32 Pass = 0; Pass < Passes; ++Pass)
		{
			ParallelFor(Values.Num(), [&](int32 K)
			{
				FVector3f All = Values[K];
				for (const int32 N : Near[K])
				{
					All += Values[N];
				}
				Next[K] = All / (Near[K].Num() + 1);
			});
			Swap(Values, Next);
		}
	}

	FNearest::FNearest(TConstArrayView<FVector3f> InAt, const TArray<FIntVector3>& InFaces, float InCell) : At(InAt), Faces(InFaces), Cell(InCell)
	{
		for (int32 F = 0; F < Faces.Num(); ++F)
		{
			FBox3f Box(ForceInit);
			Box += At[Faces[F].X];
			Box += At[Faces[F].Y];
			Box += At[Faces[F].Z];
			const FIntVector A = CellOf(Box.Min), B = CellOf(Box.Max);
			for (int32 X = A.X; X <= B.X; ++X)
			{
				for (int32 Y = A.Y; Y <= B.Y; ++Y)
				{
					for (int32 Z = A.Z; Z <= B.Z; ++Z)
					{
						Cells.FindOrAdd(FIntVector(X, Y, Z)).Add(F);
					}
				}
			}
		}
	}

	bool FNearest::Find(const FVector3f& P, float Reach, int32& Face, FVector3f& Share) const
	{
		float Best = Reach * Reach;
		FVector3f Where = FVector3f::ZeroVector;
		Face = INDEX_NONE;
		const FIntVector C = CellOf(P);
		const int32 Far = FMath::CeilToInt32(Reach / Cell);
		for (int32 R = 0; R <= Far; ++R)
		{
			// (Cells of ring R are at least R - 1 cells away.)
			if (Face != INDEX_NONE && FMath::Square((R - 1) * Cell) > Best && R > 0)
			{
				break;
			}
			for (int32 X = -R; X <= R; ++X)
			{
				for (int32 Y = -R; Y <= R; ++Y)
				{
					for (int32 Z = -R; Z <= R; ++Z)
					{
						if (FMath::Max3(FMath::Abs(X), FMath::Abs(Y), FMath::Abs(Z)) != R)
						{
							continue;
						}
						const TArray<int32>* In = Cells.Find(C + FIntVector(X, Y, Z));
						if (!In)
						{
							continue;
						}
						for (const int32 F : *In)
						{
							const FVector3f Q(FMath::ClosestPointOnTriangleToPoint(FVector(P), FVector(At[Faces[F].X]), FVector(At[Faces[F].Y]), FVector(At[Faces[F].Z])));
							const float D = FVector3f::DistSquared(P, Q);
							if (D < Best)
							{
								Best = D;
								Face = F;
								Where = Q;
							}
						}
					}
				}
			}
		}
		if (Face == INDEX_NONE)
		{
			return false;
		}
		const FVector3f& A = At[Faces[Face].X];
		const FVector3f& B = At[Faces[Face].Y];
		const FVector3f& D = At[Faces[Face].Z];
		if (FVector3f::CrossProduct(B - A, D - A).SizeSquared() < 1e-14f)
		{
			Share = FVector3f(1.f, 0.f, 0.f);
			return true;
		}
		Share = FVector3f(FMath::ComputeBaryCentric2D(FVector(Where), FVector(A), FVector(B), FVector(D)));
		return true;
	}

	float Meets(const FSkin& S, const FVector3f& From, const FVector3f& Way, bool bLast)
	{
		float Best = -1.f;
		for (const FIntVector3& F : S.Faces)
		{
			const FVector3f A = S.At[F.X], E = S.At[F.Y] - A, G = S.At[F.Z] - A;
			const FVector3f P = FVector3f::CrossProduct(Way, G);
			const float Det = FVector3f::DotProduct(E, P);
			if (FMath::Abs(Det) < 1e-9f)
			{
				continue;
			}
			const FVector3f T = From - A;
			const float U = FVector3f::DotProduct(T, P) / Det;
			const FVector3f Q = FVector3f::CrossProduct(T, E);
			const float V = FVector3f::DotProduct(Way, Q) / Det;
			const float D = FVector3f::DotProduct(G, Q) / Det;
			if (U >= 0.f && V >= 0.f && U + V <= 1.f && D > 0.f && (Best < 0.f || (bLast ? D > Best : D < Best)))
			{
				Best = D;
			}
		}
		return Best;
	}

	float Noise(FVector3f P)
	{
		return FMath::PerlinNoise3D(FVector(P));
	}

	float Noise(FVector2f P, int32 Seed)
	{
		return FMath::PerlinNoise3D(FVector(P.X, P.Y, Seed * 17.31 + 0.5));
	}

	// How far inside an outline a point is (negative outside), in the texture's own measure.
	static float Inside(FVector2f P, TConstArrayView<FVector2f> Line)
	{
		float Best = FLT_MAX;
		bool bIn = false;
		for (int32 K = 0, L = Line.Num() - 1; K < Line.Num(); L = K++)
		{
			const FVector2f A = Line[L], B = Line[K];
			const FVector2f E = B - A;
			const float T = FMath::Clamp(FVector2f::DotProduct(P - A, E) / FMath::Max(E.SizeSquared(), 1e-12f), 0.f, 1.f);
			Best = FMath::Min(Best, FVector2f::DistSquared(P, A + E * T));
			if ((A.Y > P.Y) != (B.Y > P.Y) && P.X < (B.X - A.X) * (P.Y - A.Y) / (B.Y - A.Y) + A.X)
			{
				bIn = !bIn;
			}
		}
		return FMath::Sqrt(Best) * (bIn ? 1.f : -1.f);
	}

	// (The outlines are of the right half, u above 0.5; the left is its mirror.)
	static FVector2f Half(FVector2f UV)
	{
		return FVector2f(0.5f + FMath::Abs(UV.X - 0.5f), UV.Y);
	}

	float BeardAt(FVector2f UV)
	{
		static const FVector2f Cheek[] = {{0.79f, 0.36f}, {0.783f, 0.44f}, {0.765f, 0.505f}, {0.72f, 0.565f}, {0.67f, 0.625f}, {0.64f, 0.65f}, {0.615f, 0.63f}, {0.60f, 0.64f},
			{0.565f, 0.668f}, {0.53f, 0.672f}, {0.49f, 0.665f}, {0.49f, 0.80f}, {0.60f, 0.80f}, {0.68f, 0.775f}, {0.76f, 0.74f}, {0.825f, 0.66f}, {0.855f, 0.57f}, {0.855f, 0.50f},
			{0.84f, 0.45f}, {0.838f, 0.36f}};
		static const FVector2f Patch[] = {{0.49f, 0.632f}, {0.518f, 0.634f}, {0.53f, 0.65f}, {0.525f, 0.675f}, {0.49f, 0.68f}};
		const FVector2f P = Half(UV);
		const float Ragged = 0.006f * Noise(UV * 60.f, 3) + 0.004f * Noise(UV * 160.f, 4);
		return FMath::Max(FMath::SmoothStep(-0.004f, 0.022f, Inside(P, Cheek) + Ragged), 0.8f * FMath::SmoothStep(-0.004f, 0.008f, Inside(P, Patch) + Ragged * 0.5f));
	}

	float MoustacheAt(FVector2f UV)
	{
		static const FVector2f Line[] = {{0.495f, 0.541f}, {0.503f, 0.528f}, {0.54f, 0.522f}, {0.575f, 0.533f}, {0.605f, 0.558f}, {0.63f, 0.60f}, {0.638f, 0.65f}, {0.608f, 0.645f},
			{0.603f, 0.60f}, {0.588f, 0.571f}, {0.555f, 0.551f}, {0.52f, 0.542f}};
		return FMath::SmoothStep(-0.003f, 0.007f, Inside(Half(UV), Line) + 0.002f * Noise(UV * 120.f, 5));
	}

	float BrowAt(FVector2f UV)
	{
		static const FVector2f Line[] = {{0.537f, 0.312f}, {0.56f, 0.307f}, {0.61f, 0.311f}, {0.655f, 0.320f}, {0.70f, 0.340f}, {0.732f, 0.360f}, {0.728f, 0.363f}, {0.69f, 0.351f},
			{0.65f, 0.335f}, {0.60f, 0.330f}, {0.555f, 0.332f}, {0.537f, 0.329f}};
		return FMath::SmoothStep(-0.002f, 0.006f, Inside(Half(UV), Line) + 0.0015f * Noise(UV * 150.f, 6));
	}

	float LipsAt(FVector2f UV)
	{
		static const FVector2f Line[] = {{0.49f, 0.549f}, {0.52f, 0.545f}, {0.55f, 0.555f}, {0.58f, 0.575f}, {0.592f, 0.585f}, {0.575f, 0.602f}, {0.55f, 0.620f}, {0.49f, 0.629f}};
		return FMath::SmoothStep(-0.004f, 0.006f, Inside(Half(UV), Line));
	}

	float ScalpAt(FVector2f UV)
	{
		static const FVector2f Line[] = {{0.44f, 0.203f}, {0.58f, 0.206f}, {0.66f, 0.218f}, {0.715f, 0.245f}, {0.765f, 0.30f}, {0.785f, 0.37f}, {0.838f, 0.37f}, {0.865f, 0.33f}, {0.93f, 0.33f},
			{0.935f, 0.55f}, {1.05f, 0.60f}, {1.05f, -0.05f}, {0.44f, -0.05f}};
		return FMath::SmoothStep(-0.01f, 0.03f, Inside(Half(UV), Line) + 0.008f * Noise(UV * 70.f, 8));
	}
}
