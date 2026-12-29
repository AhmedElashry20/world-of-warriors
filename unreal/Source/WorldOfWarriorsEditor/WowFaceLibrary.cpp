#include "WowFaceLibrary.h"

#include "AnimationRuntime.h"
#include "Async/ParallelFor.h"
#include "DNA.h"
#include "DNAReader.h"
#include "Engine/SkeletalMesh.h"
#include "MeshDescription.h"
#include "Misc/FileHelper.h"
#include "Serialization/MemoryReader.h"
#include "Serialization/MemoryWriter.h"
#include "SkeletalMeshAttributes.h"
#include "WowFaceMath.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowFace, Log, All);

namespace
{
	// A smooth move of space that takes each of some points as far as it is told (r is its own kernel in
	// three dimensions; the straight part is left out: the points are already laid on each other).
	struct FWarp
	{
		TArray<FVector3f> Of;
		TArray<FVector3f> By;

		FWarp(const TArray<FVector3f>& At, const TArray<FVector3f>& Move) : Of(At)
		{
			const int32 N = At.Num();
			TArray<double> A;
			A.SetNumZeroed(N * (N + 3));
			const auto Cell = [&A, N](int32 R, int32 C) -> double& { return A[R * (N + 3) + C]; };
			for (int32 R = 0; R < N; ++R)
			{
				for (int32 C = 0; C < N; ++C)
				{
					Cell(R, C) = FVector3f::Dist(At[R], At[C]);
				}
				for (int32 I = 0; I < 3; ++I)
				{
					Cell(R, N + I) = Move[R][I];
				}
			}
			for (int32 C = 0; C < N; ++C)
			{
				int32 Top = C;
				for (int32 R = C + 1; R < N; ++R)
				{
					Top = FMath::Abs(Cell(R, C)) > FMath::Abs(Cell(Top, C)) ? R : Top;
				}
				for (int32 K = 0; K < N + 3; ++K)
				{
					Swap(Cell(C, K), Cell(Top, K));
				}
				for (int32 R = 0; R < N; ++R)
				{
					if (R != C)
					{
						const double By_ = Cell(R, C) / Cell(C, C);
						for (int32 K = C; K < N + 3; ++K)
						{
							Cell(R, K) -= By_ * Cell(C, K);
						}
					}
				}
			}
			for (int32 R = 0; R < N; ++R)
			{
				By.Add(FVector3f(FVector(Cell(R, N) / Cell(R, R), Cell(R, N + 1) / Cell(R, R), Cell(R, N + 2) / Cell(R, R))));
			}
		}

		FVector3f At(const FVector3f& P) const
		{
			FVector3f Out = FVector3f::ZeroVector;
			for (int32 K = 0; K < Of.Num(); ++K)
			{
				Out += By[K] * FVector3f::Dist(P, Of[K]);
			}
			return Out;
		}
	};
}

using namespace WowFace;

TArray<FString> UWowFaceLibrary::Describe(USkeletalMesh* Mesh)
{
	TArray<FString> Out;
	const FMeshDescription* D = Mesh ? Mesh->GetMeshDescription(0) : nullptr;
	if (!D)
	{
		return Out;
	}
	FSkeletalMeshConstAttributes A(*D);
	const auto At = A.GetVertexPositions();
	const auto UV = A.GetVertexInstanceUVs();
	for (const FPolygonGroupID G : D->PolygonGroups().GetElementIDs())
	{
		FBox3f Box(ForceInit);
		FBox2f Map(ForceInit);
		TSet<int32> Used;
		for (const FTriangleID T : D->GetPolygonGroupTriangles(G))
		{
			for (const FVertexInstanceID C : D->GetTriangleVertexInstances(T))
			{
				Box += At[D->GetVertexInstanceVertex(C)];
				Map += UV.Get(C, 0);
				Used.Add(D->GetVertexInstanceVertex(C).GetValue());
			}
		}
		Out.Add(FString::Printf(TEXT("%s: %d vertices (first %d), %d faces, %s to %s, map %s to %s"), *A.GetPolygonGroupMaterialSlotNames()[G].ToString(), Used.Num(),
			Used.Num() ? FMath::Min(Used.Array()) : -1, D->GetPolygonGroupTriangles(G).Num(), *Box.Min.ToCompactString(), *Box.Max.ToCompactString(), *Map.Min.ToString(), *Map.Max.ToString()));
	}
	const FReferenceSkeleton& Bones = Mesh->GetRefSkeleton();
	FString Line = FString::Printf(TEXT("%d bones:"), Bones.GetNum());
	for (int32 K = 0; K < Bones.GetNum(); ++K)
	{
		const FString Name = Bones.GetBoneName(K).ToString();
		if (Name.Contains(TEXT("Head")) || Name.Contains(TEXT("Neck")) || Name.Contains(TEXT("Eye")) || Name.Contains(TEXT("Spine")))
		{
			const FTransform T = FAnimationRuntime::GetComponentSpaceTransformRefPose(Bones, K);
			Line += FString::Printf(TEXT(" %s (%s)"), *Name, *T.GetLocation().ToCompactString());
		}
	}
	Out.Add(Line.Left(1500));
	return Out;
}

FString UWowFaceLibrary::Fit(USkeletalMesh* Man, FName Slot, FVector4 Within, const TArray<FVector2D>& ManAt, const TArray<int32>& HeadVertices,
	const TArray<int32>& Lids, const TArray<int32>& Lips, const FString& File)
{
	const TSharedPtr<IDNAReader> Dna = Archetype();
	if (!Man || !Dna || ManAt.Num() != HeadVertices.Num() || ManAt.Num() < 6)
	{
		UE_LOG(LogWowFace, Error, TEXT("Fit: no man, no archetype, or landmarks that do not match"));
		return FString();
	}
	FSkin His = ReadSlot(*Man, Slot, Within);
	// (Not his hair, nor his ears: shells round what the archetype has in full.)
	for (int32 F = His.Faces.Num() - 1; F >= 0; --F)
	{
		const FVector2f C = (His.UV[F * 3] + His.UV[F * 3 + 1] + His.UV[F * 3 + 2]) / 3.f;
		const float Aside = FMath::Abs(C.X - 0.5f);
		if (Aside > FMath::GetMappedRangeValueClamped(FVector2f(0.16f, 0.32f), FVector2f(0.115f, 0.2f), C.Y) && C.Y < 0.43f)
		{
			His.Faces.RemoveAt(F);
			His.UV.RemoveAt(F * 3, 3);
		}
	}
	if (His.Faces.IsEmpty())
	{
		UE_LOG(LogWowFace, Error, TEXT("Fit: %s has no faces of %s there"), *Man->GetName(), *Slot.ToString());
		return FString();
	}
	const FSkin Head = ReadDna(*Dna, 0);
	TArray<FVector3f> From, To;
	for (int32 K = 0; K < ManAt.Num(); ++K)
	{
		From.Add(AtUV(His, FVector2f(ManAt[K])));
		To.Add(Head.At[HeadVertices[K]]);
	}
	const FTransform3f Move = Laid(From, To);
	for (FVector3f& V : His.At)
	{
		V = Move.TransformPosition(V);
	}
	// First his landmarks alone, smoothly between them.
	TArray<FVector3f> Want;
	float Off = 0.f;
	for (int32 K = 0; K < From.Num(); ++K)
	{
		Want.Add(Move.TransformPosition(From[K]) - To[K]);
		Off += Want.Last().Size() / From.Num();
	}
	const FWarp Warp(To, Want);
	// How far the face goes on each vertex: his to the ears and under the chin, the archetype's behind.
	const TArray<FVector3f> Normals = NormalsOf(Head.At, Head.Faces);
	const TArray<TArray<int32>> Near = Neighbours(Head.At.Num(), Head.Faces);
	const FVector3f Middle = (Head.At[Lids[0]] + Head.At[Lids.Last()]) * 0.5f;
	TArray<float> Face, Eye;
	TArray<FVector3f> Moved;
	for (const FVector3f& V : Head.At)
	{
		const float Front = FMath::SmoothStep(-1.f, 4.f, V.Y);
		const float Low = FMath::SmoothStep(Middle.Z - 16.f, Middle.Z - 11.5f, V.Z);
		const float High = 1.f - FMath::SmoothStep(Middle.Z + 5.5f, Middle.Z + 8.f, V.Z);
		Face.Add(Front * Low * High);
		float Round = FLT_MAX;
		for (const int32 L : Lids)
		{
			Round = FMath::Min(Round, FVector3f::Dist(V, Head.At[L]));
		}
		Eye.Add(1.f - FMath::SmoothStep(0.5f, 1.3f, Round));
		// (And no nearest skin for the lips' insides: the marks close them.)
		float Mouth = FLT_MAX;
		for (const int32 L : Lips)
		{
			Mouth = FMath::Min(Mouth, FVector3f::Dist(V, Head.At[L]));
		}
		Face.Last() *= FMath::SmoothStep(0.45f, 1.1f, Mouth);
		const float Fade = FMath::SmoothStep(-6.f, 3.f, V.Y) * FMath::SmoothStep(Middle.Z - 21.f, Middle.Z - 13.f, V.Z) * (1.f - FMath::SmoothStep(Middle.Z + 6.f, Middle.Z + 11.f, V.Z));
		Moved.Add(Warp.At(V) * Fade);
	}
	// Then toward the nearest of his skin, the whole less and less stiff. What moves is smooth, so the
	// archetype's lids, nostrils and lips keep their own shapes.
	const TArray<FVector3f> HisNormals = NormalsOf(His.At, His.Faces);
	const int32 Rounds = 14;
	float Miss = 0.f;
	for (int32 Round = 0; Round < Rounds; ++Round)
	{
		const float Share = static_cast<float>(Round) / (Rounds - 1);
		const float Reach = FMath::Lerp(2.5f, 0.8f, Share);
		const float Stiff = FMath::Lerp(60.f, 4.f, FMath::Sqrt(Share));
		TArray<FVector3f> Now;
		Now.SetNum(Head.At.Num());
		for (int32 K = 0; K < Now.Num(); ++K)
		{
			Now[K] = Head.At[K] + Moved[K];
		}
		const TArray<FVector3f> Facing = NormalsOf(Now, Head.Faces);
		TArray<FVector3f> Aim = Moved;
		TArray<float> Trust;
		Trust.SetNumZeroed(Now.Num());
		ParallelFor(Now.Num(), [&](int32 K)
		{
			const float Mine = Face[K] * (1.f - Eye[K]);
			if (Mine <= 0.01f)
			{
				return;
			}
			float Best = Reach * Reach;
			for (int32 F = 0; F < His.Faces.Num(); ++F)
			{
				const FIntVector3& T = His.Faces[F];
				const FVector3f& A = His.At[T.X];
				if (FVector3f::DistSquared(A, Now[K]) > 64.f)
				{
					continue;
				}
				const FVector3f Q(FMath::ClosestPointOnTriangleToPoint(FVector(Now[K]), FVector(A), FVector(His.At[T.Y]), FVector(His.At[T.Z])));
				const float D = FVector3f::DistSquared(Q, Now[K]);
				if (D < Best && FVector3f::DotProduct(HisNormals[T.X] + HisNormals[T.Y] + HisNormals[T.Z], Facing[K]) > 1.5f)
				{
					Best = D;
					Aim[K] = Q - Head.At[K];
					Trust[K] = Mine;
				}
			}
		});
		for (int32 K = 0; K < HeadVertices.Num(); ++K)
		{
			Aim[HeadVertices[K]] = Want[K];
			Trust[HeadVertices[K]] = FMath::Lerp(30.f, 6.f, Share);
		}
		Miss = 0.f;
		float Sum = 0.f;
		for (int32 K = 0; K < Now.Num(); ++K)
		{
			Miss += Trust[K] * FVector3f::Dist(Aim[K], Moved[K]);
			Sum += Trust[K];
		}
		Miss /= FMath::Max(Sum, 1.f);
		for (int32 Pass = 0; Pass < 160; ++Pass)
		{
			TArray<FVector3f> Next = Moved;
			ParallelFor(Now.Num(), [&](int32 K)
			{
				if (Near[K].IsEmpty())
				{
					return;   // (a vertex no face uses)
				}
				FVector3f All = FVector3f::ZeroVector;
				for (const int32 N : Near[K])
				{
					All += Moved[N];
				}
				// (Where the face is not his, it stays by the landmarks' warp.)
				const float Hold = Trust[K] > 0.f ? 0.f : 0.02f * (1.f - Face[K]);
				Next[K] = (All / Near[K].Num() * Stiff + Aim[K] * Trust[K] + Moved[K] * Hold) / (Stiff + Trust[K] + Hold);
			});
			Moved = MoveTemp(Next);
		}
	}
	TArray<FVector3f> At;
	for (int32 K = 0; K < Head.At.Num(); ++K)
	{
		At.Add(Head.At[K] + Moved[K]);
	}
	// The eyes go with their lids, whole; and the lids stay outside them.
	const int32 Half = Lids.Num() / 2;
	FVector3f Shift[2] = {FVector3f::ZeroVector, FVector3f::ZeroVector};
	for (int32 K = 0; K < Lids.Num(); ++K)
	{
		Shift[K / Half] += Moved[Lids[K]] / Half;
	}
	for (int32 M = 1; M < 9; ++M)
	{
		const FSkin Part = ReadDna(*Dna, M);
		if (M == 3 || M == 4)
		{
			FVector3f Ball = FVector3f::ZeroVector;
			for (const FVector3f& V : Part.At)
			{
				Ball += V / Part.At.Num();
			}
			float Wide = 0.f;
			for (const FVector3f& V : Part.At)
			{
				Wide = FMath::Max(Wide, FMath::Abs(V.X - Ball.X));
			}
			FVector3f By = Shift[M - 3];
			// How far a vertex of the lids is inside where the archetype's stands off the ball.
			const auto Short = [&](int32 K)
			{
				const FVector3f Out = At[K] - (Ball + By);
				return Out.GetSafeNormal() * FMath::Max(0.f, FVector3f::Dist(Head.At[K], Ball) - Out.Size());
			};
			// The ball gives way first, for the lids to keep his own shape.
			for (int32 Turn = 0; Turn < 60; ++Turn)
			{
				FVector3f Push = FVector3f::ZeroVector;
				for (int32 K = (M - 3) * Half; K < (M - 2) * Half; ++K)
				{
					Push += Short(Lids[K]) / Half;
				}
				By -= Push * 0.5f;
			}
			// Then what is still inside comes out, with the skin round it.
			for (int32 Turn = 0; Turn < 12; ++Turn)
			{
				TArray<FVector3f> Push;
				Push.SetNumZeroed(Head.At.Num());
				for (int32 K = 0; K < Push.Num(); ++K)
				{
					if (Eye[K] > 0.f && FVector3f::Dist(Head.At[K], Ball) < Wide + 0.45f)
					{
						Push[K] = Short(K) * FMath::SmoothStep(0.f, 0.8f, Eye[K]);
					}
				}
				Smooth(Push, Near, 24 - Turn * 2);
				for (int32 K = 0; K < Push.Num(); ++K)
				{
					At[K] += Push[K];
				}
			}
			for (const FVector3f& V : Part.At)
			{
				At.Add(V + By);
			}
			continue;
		}
		for (const FVector3f& V : Part.At)
		{
			// The teeth by the lips, the lashes and the wet of the eye by the skin they are on.
			FVector3f All = FVector3f::ZeroVector;
			float Sum = 0.f;
			const float Wide = M <= 2 ? 3.f : 0.35f;
			for (int32 K = 0; K < Head.At.Num(); ++K)
			{
				const float D = FVector3f::DistSquared(V, Head.At[K]);
				if (D < Wide * Wide * 9.f)
				{
					const float W = FMath::Exp(-D / (Wide * Wide * 0.5f)) + 1e-9f;
					All += (At[K] - Head.At[K]) * W;
					Sum += W;
				}
			}
			At.Add(V + (Sum > 0.f ? All / Sum : FVector3f::ZeroVector));
		}
	}
	TArray<uint8> Bytes;
	FMemoryWriter Ar(Bytes);
	Ar << At;
	const FString Said = FString::Printf(TEXT("%s: %d faces, scale %.3f, landmarks %.2f cm off before, skin %.2f mm off after"), *Man->GetName(), His.Faces.Num(),
		Move.GetScale3D().X, Off, Miss * 10.f);
	return FFileHelper::SaveArrayToFile(Bytes, *File) ? Said : FString();
}

TArray<FVector3f> UWowFaceLibrary::Where(const TArray<int32>& HeadVertices)
{
	TArray<FVector3f> Out;
	if (const TSharedPtr<IDNAReader> Dna = Archetype())
	{
		for (const int32 V : HeadVertices)
		{
			Out.Add(FVector3f(Dna->GetVertexPosition(0, V)));
		}
	}
	return Out;
}

TArray<int32> UWowFaceLibrary::VerticesAt(const TArray<FVector2D>& UVs)
{
	TArray<int32> Out;
	const TSharedPtr<IDNAReader> Dna = Archetype();
	if (!Dna)
	{
		return Out;
	}
	const FSkin S = ReadDna(*Dna, 0);
	for (const FVector2D& P : UVs)
	{
		float Best = FLT_MAX;
		int32 At = INDEX_NONE;
		for (int32 K = 0; K < S.UV.Num(); ++K)
		{
			const float D = FVector2f::DistSquared(S.UV[K], FVector2f(P));
			if (D < Best)
			{
				Best = D;
				At = S.Faces[K / 3][K % 3];
			}
		}
		Out.Add(At);
	}
	return Out;
}

bool UWowFaceLibrary::WriteObj(const FString& File, const FString& Obj)
{
	TArray<uint8> Bytes;
	TArray<FVector3f> At;
	const TSharedPtr<IDNAReader> Dna = Archetype();
	if (!Dna || !FFileHelper::LoadFileToArray(Bytes, *File))
	{
		return false;
	}
	FMemoryReader Ar(Bytes);
	Ar << At;
	FString Out;
	int32 First = 0;
	int32 Corner = 1;
	for (const FVector3f& V : At)
	{
		Out += FString::Printf(TEXT("v %f %f %f\n"), V.X, V.Z, V.Y);
	}
	for (int32 M : {0, 1, 3, 4})
	{
		First = 0;
		for (int32 K = 0; K < M; ++K)
		{
			First += Dna->GetVertexPositionCount(K);
		}
		const FSkin S = ReadDna(*Dna, M);
		Out += FString::Printf(TEXT("g %s\nusemtl m%d\n"), *Dna->GetMeshName(M), M);
		for (int32 F = 0; F < S.Faces.Num(); ++F)
		{
			for (int32 I = 0; I < 3; ++I)
			{
				Out += FString::Printf(TEXT("vt %f %f\n"), S.UV[F * 3 + I].X, 1.f - S.UV[F * 3 + I].Y);
			}
			Out += FString::Printf(TEXT("f %d/%d %d/%d %d/%d\n"), First + S.Faces[F].X + 1, Corner, First + S.Faces[F].Y + 1, Corner + 1, First + S.Faces[F].Z + 1, Corner + 2);
			Corner += 3;
		}
	}
	return FFileHelper::SaveStringToFile(Out, *Obj);
}

void UWowFaceLibrary::Peek()
{
	const TSharedPtr<IDNAReader> Dna = Archetype();
	FString L;
	for (int32 K = 0; K < Dna->GetRawControlCount(); ++K) { L += Dna->GetRawControlName(K).Replace(TEXT("CTRL_expressions."), TEXT("")) + TEXT(" "); }
	for (int32 At = 0; At < L.Len(); At += 500) { UE_LOG(LogWowFace, Warning, TEXT("[face] ctl %s"), *L.Mid(At, 500)); }
	L.Reset();
	for (int32 K = 0; K < Dna->GetJointCount(); ++K) { const FString N = Dna->GetJointName(K); if (!N.StartsWith(TEXT("FACIAL")) || N.Contains(TEXT("Eye")) && N.Len() < 14) { L += FString::Printf(TEXT("%d %s<%d %s | "), K, *N, Dna->GetJointParentIndex(K), *Dna->GetNeutralJointTranslation(K).ToCompactString()); } }
	UE_LOG(LogWowFace, Warning, TEXT("[face] joints %d: %s"), Dna->GetJointCount(), *L);
	for (int32 G = 0; G < Dna->GetLODCount(); ++G) { L.Reset(); for (const uint16 M : Dna->GetMeshIndicesForLOD(G)) { L += FString::Printf(TEXT("%d %s %d v %d f, "), M, *Dna->GetMeshName(M), Dna->GetVertexPositionCount(M), Dna->GetFaceCount(M)); } UE_LOG(LogWowFace, Warning, TEXT("[face] lod %d: %s"), G, *L); }
	UE_LOG(LogWowFace, Warning, TEXT("[face] shapes %d, on head %d, on lashes %d"), Dna->GetBlendShapeChannelCount(), Dna->GetBlendShapeTargetCount(0), Dna->GetBlendShapeTargetCount(6));
}
