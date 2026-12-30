// The shemagh (UWowFaceLibrary::MakeShemagh, DrawShemagh). The cloth is not drawn by hand: a sheet with more
// stuff in it than there is room for is laid round the neck and let fall on the soldier until it lies, so the
// folds are where a real one's would be. Particles on a grid, held at their distances, pushed off the body and
// off each other. The grid makes the coarser levels of detail too: every second thread, every fourth.
#include "WowFaceLibrary.h"

#include "AnimationRuntime.h"
#include "Async/ParallelFor.h"
#include "BoneWeights.h"
#include "Engine/SkeletalMesh.h"
#include "ImageCore.h"
#include "ImageUtils.h"
#include "MeshDescription.h"
#include "SkeletalMeshAttributes.h"
#include "WowFaceMath.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowCloth, Log, All);

using namespace WowFace;

namespace
{
	// The weave's tile, in cm: one thread a millimetre.
	constexpr float Tile = 6.4f;
	constexpr int32 Threads = 64;
	// How far round the cloth's own measure goes (cm): seven tiles on the slant, so that it meets itself.
	const float Round = 7.f * Tile * UE_SQRT_2;

	const FName ClothSlots[] = {TEXT("Cloth"), TEXT("Fringe")};
	const float ClothSize[] = {0.6f, 0.2f, 0.08f, 0.03f};

	// Something the cloth lies on.
	struct FSolid
	{
		FSkin Of;
		TArray<FVector3f> Facing;
		TUniquePtr<FNearest> Near;

		explicit FSolid(FSkin&& In) : Of(MoveTemp(In)), Facing(NormalsOf(Of.At, Of.Faces)), Near(MakeUnique<FNearest>(Of.At, Of.Faces, 1.f)) {}

		// How far outside a point is (less than none: inside), and the way out; false when it is nowhere near.
		bool Out(const FVector3f& P, float Reach, float& Far, FVector3f& Way) const
		{
			int32 F;
			FVector3f Share;
			if (!Near->Find(P, Reach, F, Share))
			{
				return false;
			}
			const FIntVector3& T = Of.Faces[F];
			Way = Blend<FVector3f>(Facing, T, Share).GetSafeNormal();
			Far = FVector3f::DotProduct(P - Blend<FVector3f>(Of.At, T, Share), Way);
			return true;
		}
	};

	// A sheet closed round the neck: columns round (0 at the front, on toward his left), rows from its inner edge out.
	struct FSheet
	{
		int32 Wide = 0;
		int32 High = 0;
		TArray<FVector3f> At;
		TArray<float> Free;                  // 0: held where it is
		TArray<float> Across;                // how much more cloth than room there is round, by row
		TArray<float> Along;                 // the same down the sheet, by row
		int32 Fringe = 0;                    // the last rows are threads, not cloth
		bool bBorder = false;                // the border's bands run along its outer edge
		float Thick = 0.22f;

		int32 On(int32 C, int32 R) const { return (C % Wide + Wide) % Wide + R * Wide; }
	};

	void Fall(FSheet& S, const TArray<const FSolid*>& Solids, int32 Steps)
	{
		struct FHold
		{
			int32 A, B;
			float Rest, More, Stiff;
		};
		TArray<FHold> Holds;
		const auto Hold = [&](int32 A, int32 B, float More, float Stiff)
		{
			Holds.Add({A, B, FVector3f::Dist(S.At[A], S.At[B]), More, Stiff});
		};
		for (int32 R = 0; R < S.High; ++R)
		{
			for (int32 C = 0; C < S.Wide; ++C)
			{
				const int32 A = S.On(C, R);
				Hold(A, S.On(C + 1, R), S.Across[R], 0.9f);
				Hold(A, S.On(C + 2, R), S.Across[R], 0.07f);
				if (R + 1 < S.High)
				{
					const float Slant = FMath::Sqrt((FMath::Square(S.Across[R]) + FMath::Square(S.Along[R])) * 0.5f);
					Hold(A, S.On(C, R + 1), S.Along[R], 0.9f);
					Hold(A, S.On(C + 1, R + 1), Slant, 0.12f);
					Hold(A, S.On(C - 1, R + 1), Slant, 0.12f);
				}
				if (R + 2 < S.High)
				{
					Hold(A, S.On(C, R + 2), S.Along[R], 0.07f);
				}
			}
		}
		TArray<FVector3f> Was = S.At;
		constexpr float Apart = 0.3f;
		for (int32 Step = 0; Step < Steps; ++Step)
		{
			const float Grown = FMath::SmoothStep(0.f, 0.5f, static_cast<float>(Step) / Steps);
			for (int32 K = 0; K < S.At.Num(); ++K)
			{
				if (S.Free[K] > 0.f)
				{
					const FVector3f Go = (S.At[K] - Was[K]) * 0.94f;
					Was[K] = S.At[K];
					S.At[K] += Go.GetClampedToMaxSize(0.3f) + FVector3f(0.f, 0.f, -0.035f);
				}
			}
			for (int32 Turn = 0; Turn < 10; ++Turn)
			{
				for (const FHold& H : Holds)
				{
					FVector3f D = S.At[H.B] - S.At[H.A];
					const float Is = D.Size(), W = S.Free[H.A] + S.Free[H.B];
					if (Is < 1e-5f || W <= 0.f)
					{
						continue;
					}
					D *= (Is - H.Rest * FMath::Lerp(1.f, H.More, Grown)) / Is * H.Stiff / W;
					S.At[H.A] += D * S.Free[H.A];
					S.At[H.B] -= D * S.Free[H.B];
				}
			}
			// Off itself.
			TMap<FIntVector, TArray<int32, TInlineAllocator<6>>> Cells;
			const auto CellOf = [](const FVector3f& P) { return FIntVector(FMath::FloorToInt32(P.X / Apart), FMath::FloorToInt32(P.Y / Apart), FMath::FloorToInt32(P.Z / Apart)); };
			for (int32 K = 0; K < S.At.Num(); ++K)
			{
				Cells.FindOrAdd(CellOf(S.At[K])).Add(K);
			}
			for (int32 K = 0; K < S.At.Num(); ++K)
			{
				const FIntVector Here = CellOf(S.At[K]);
				for (int32 I = 0; I < 27; ++I)
				{
					const auto* In = Cells.Find(Here + FIntVector(I % 3 - 1, I / 3 % 3 - 1, I / 9 - 1));
					for (int32 J = 0; In && J < In->Num(); ++J)
					{
						const int32 L = (*In)[J];
						const int32 Side = FMath::Abs(K % S.Wide - L % S.Wide);
						if (L <= K || FMath::Min(Side, S.Wide - Side) + FMath::Abs(K / S.Wide - L / S.Wide) < 3)
						{
							continue;
						}
						const FVector3f D = S.At[L] - S.At[K];
						const float Is = D.Size(), W = S.Free[K] + S.Free[L];
						if (Is < Apart && Is > 1e-4f && W > 0.f)
						{
							const FVector3f Off = D / Is * (Apart - Is) * 0.6f / W;
							S.At[K] -= Off * S.Free[K];
							S.At[L] += Off * S.Free[L];
						}
					}
				}
			}
			// Off what it lies on, and it does not slide there.
			ParallelFor(S.At.Num(), [&](int32 K)
			{
				if (S.Free[K] <= 0.f)
				{
					return;
				}
				for (const FSolid* O : Solids)
				{
					float Far;
					FVector3f Way;
					if (O->Out(S.At[K], 1.6f, Far, Way) && Far < S.Thick)
					{
						S.At[K] += Way * FMath::Min(S.Thick - Far, 0.5f);
						const FVector3f Go = S.At[K] - Was[K];
						Was[K] += (Go - Way * FVector3f::DotProduct(Go, Way)) * 0.6f;
					}
				}
			});
		}
	}

	// The sheets as one mesh, every `Skip`th thread of them.
	FMeshDescription Woven(const TArray<FSheet>& Sheets, int32 Skip, int32 BoneCount, TFunctionRef<void(const FSheet&, const FVector3f&, TArray<float>&)> WeightsOf)
	{
		FMeshDescription D;
		FSkeletalMeshAttributes A(D);
		A.Register();
		auto At = A.GetVertexPositions();
		auto Weights = A.GetVertexSkinWeights();
		auto Normals = A.GetVertexInstanceNormals();
		auto UV = A.GetVertexInstanceUVs();
		UV.SetNumChannels(2);
		auto Colours = A.GetVertexInstanceColors();
		auto Names = A.GetPolygonGroupMaterialSlotNames();
		FPolygonGroupID Groups[2];
		for (int32 G = 0; G < 2; ++G)
		{
			Groups[G] = D.CreatePolygonGroup();
			Names[Groups[G]] = ClothSlots[G];
		}
		for (const FSheet& S : Sheets)
		{
			// Every level's faces and hollows are the whole sheet's: a coarse one is lit as the fine one is.
			TArray<FIntVector3> Faces;
			for (int32 R = 0; R + 1 < S.High; ++R)
			{
				for (int32 C = 0; C < S.Wide; ++C)
				{
					Faces.Add(FIntVector3(S.On(C, R), S.On(C, R + 1), S.On(C + 1, R)));
					Faces.Add(FIntVector3(S.On(C + 1, R), S.On(C, R + 1), S.On(C + 1, R + 1)));
				}
			}
			const TArray<FVector3f> Facing = NormalsOf(S.At, Faces);
			const TArray<TArray<int32>> Near = Neighbours(S.At.Num(), Faces);
			TArray<FVector3f> Close = S.At, Wide = S.At;
			Smooth(Close, Near, 3);
			Smooth(Wide, Near, 14);
			TArray<FVertexID> New;
			New.Init(FVertexID(INDEX_NONE), S.At.Num());
			TArray<int32> Rows;
			for (int32 R = 0; R < S.High - S.Fringe - 1; R += Skip)
			{
				Rows.Add(R);
			}
			Rows.Add(S.High - S.Fringe - 1);
			const int32 Edge = Rows.Last();
			if (S.Fringe > 0 && Skip < 4)
			{
				Rows.Add(S.High - 1);
			}
			TArray<float> Down;              // cloth from the inner edge
			Down.SetNumZeroed(S.At.Num());
			for (int32 K = S.Wide; K < S.At.Num(); ++K)
			{
				Down[K] = Down[K - S.Wide] + FVector3f::Dist(S.At[K], S.At[K - S.Wide]);
			}
			for (const int32 R : Rows)
			{
				for (int32 C = 0; C < S.Wide; C += Skip)
				{
					const FVertexID V = D.CreateVertex();
					New[S.On(C, R)] = V;
					At[V] = S.At[S.On(C, R)];
					TArray<float> W;
					W.SetNumZeroed(BoneCount);
					WeightsOf(S, At[V], W);
					TArray<UE::AnimationCore::FBoneWeight> B;
					for (int32 K = 0; K < BoneCount; ++K)
					{
						if (W[K] > 0.01f)
						{
							B.Add(UE::AnimationCore::FBoneWeight(static_cast<FBoneIndexType>(K), W[K]));
						}
					}
					Weights.Set(V, UE::AnimationCore::FBoneWeights::Create(B));
				}
			}
			const auto Corner = [&](int32 C, int32 R)
			{
				const int32 K = S.On(C, R);
				const FVertexInstanceID I = D.CreateVertexInstance(New[K]);
				const float U = Round * C / S.Wide, V = Down[K];
				Normals[I] = Facing[K];
				const float Hollow = FMath::Clamp(0.5f + FVector3f::DotProduct(S.At[K] - Close[K], Facing[K]) * 3.2f, 0.f, 1.f) * 0.55f
					+ FMath::Clamp(0.5f + FVector3f::DotProduct(S.At[K] - Wide[K], Facing[K]) * 1.1f, 0.f, 1.f) * 0.45f;
				Colours[I] = FVector4f(FMath::Clamp(Hollow * 1.45f, 0.f, 1.f), S.bBorder ? 1.f : 0.f, 1.f, 1.f);
				if (R > Edge)
				{
					UV.Set(I, 0, FVector2f(U / 3.2f, 1.f));
					UV.Set(I, 1, FVector2f(U / Tile, 0.f));
				}
				else
				{
					// (On the slant: a square cloth is folded corner to corner.)
					UV.Set(I, 0, FVector2f(U + V, V - U) * (UE_INV_SQRT_2 / Tile));
					UV.Set(I, 1, FVector2f(U / Tile, (Down[S.On(C, Edge)] - V) / Tile));
				}
				return I;
			};
			for (int32 Q = 0; Q + 1 < Rows.Num(); ++Q)
			{
				const int32 R0 = Rows[Q], R1 = Rows[Q + 1];
				const bool bFringe = R1 > Edge;
				for (int32 C = 0; C < S.Wide; C += Skip)
				{
					FVertexInstanceID I[4] = {Corner(C, R0), Corner(C + Skip, R0), Corner(C, R1), Corner(C + Skip, R1)};
					if (bFringe)
					{
						UV.Set(I[0], 0, FVector2f(Round * C / S.Wide / 3.2f, 0.f));
						UV.Set(I[1], 0, FVector2f(Round * (C + Skip) / S.Wide / 3.2f, 0.f));
					}
					D.CreateTriangle(Groups[bFringe ? 1 : 0], {I[0], I[2], I[1]});
					D.CreateTriangle(Groups[bFringe ? 1 : 0], {I[1], I[2], I[3]});
				}
			}
		}
		return D;
	}
}

USkeletalMesh* UWowFaceLibrary::MakeShemagh(USkeletalMesh* Body, const TArray<USkeletalMesh*>& Heads, bool bVeil, const FString& Path, const TMap<FName, UMaterialInterface*>& Materials)
{
	if (!Body || Heads.IsEmpty() || !Heads[0])
	{
		return nullptr;
	}
	const double Began = FPlatformTime::Seconds();
	const FReferenceSkeleton& Bone = Heads[0]->GetRefSkeleton();
	const auto BoneAt = [&](const TCHAR* Name) { return FVector3f(FAnimationRuntime::GetComponentSpaceTransformRefPose(Bone, Bone.FindBoneIndex(Name)).GetLocation()); };
	const FVector3f NeckAt = BoneAt(TEXT("CC_Base_NeckTwist01")), Eyes = (BoneAt(TEXT("CC_Base_L_Eye")) + BoneAt(TEXT("CC_Base_R_Eye"))) * 0.5f;

	TArray<TUniquePtr<FSolid>> Faces;
	for (const USkeletalMesh* H : Heads)
	{
		if (H)
		{
			Faces.Add(MakeUnique<FSolid>(ReadSlot(*H, TEXT("Skin"))));
		}
	}
	const FSolid Jacket(ReadSlot(*Body, TEXT("Kitel"))), Plate(ReadSlot(*Body, TEXT("Plate"))), Pouches(ReadSlot(*Body, TEXT("Pouches")));
	TArray<const FSolid*> Him, All;
	for (const TUniquePtr<FSolid>& F : Faces)
	{
		Him.Add(F.Get());
	}
	All = Him;
	All.Append({&Jacket, &Plate, &Pouches});

	FRandomStream Chance(bVeil ? 5 : 3);
	const auto Ways = [](float Turn) { return FVector3f(FMath::Sin(Turn), FMath::Cos(Turn), 0.f); };
	const auto Begin = [](int32 Wide, int32 High)
	{
		FSheet S;
		S.Wide = Wide;
		S.High = High;
		S.At.SetNumZeroed(Wide * High);
		S.Free.Init(1.f, Wide * High);
		S.Across.Init(1.f, High);
		S.Along.Init(1.f, High);
		return S;
	};
	TArray<FSheet> Sheets;
	TArray<TUniquePtr<FSolid>> Under;        // the sheets that have fallen: the next lies on them
	const auto Lay = [&](FSheet&& S, TArray<const FSolid*> On, int32 Steps, const TFunction<void(FSheet&)>& After = nullptr)
	{
		// (Nothing buckles that lies perfectly even.)
		for (int32 K = 0; K < S.At.Num(); ++K)
		{
			const FVector3f P = S.At[K] * 0.33f;
			S.At[K] += FVector3f(Noise(P + FVector3f(3.f, 0.f, 0.f)), Noise(P + FVector3f(0.f, 9.f, 0.f)), Noise(P + FVector3f(0.f, 0.f, 17.f))) * 0.22f * S.Free[K];
		}
		for (const TUniquePtr<FSolid>& U : Under)
		{
			On.Add(U.Get());
		}
		Fall(S, On, Steps);
		if (After)
		{
			After(S);
		}
		FSkin As;
		As.At = S.At;
		for (int32 R = 0; R + 1 < S.High; ++R)
		{
			for (int32 C = 0; C < S.Wide; ++C)
			{
				As.Faces.Add(FIntVector3(S.On(C, R), S.On(C, R + 1), S.On(C + 1, R)));
				As.Faces.Add(FIntVector3(S.On(C + 1, R), S.On(C, R + 1), S.On(C + 1, R + 1)));
			}
		}
		Under.Add(MakeUnique<FSolid>(MoveTemp(As)));
		Sheets.Add(MoveTemp(S));
	};

	if (bVeil)
	{
		// Over the nose and the mouth: drawn tight from ear to ear, loose under the chin.
		FSheet S = Begin(128, 48);
		TArray<float> Far;
		Far.SetNumZeroed(S.At.Num());
		const auto Axis = [&](int32 R)
		{
			const float T = static_cast<float>(R) / (S.High - 1);
			return FVector3f(0.f, FMath::Lerp(2.5f, 0.5f, T), 0.f);
		};
		const auto High = [&](int32 C, int32 R)
		{
			const float Turn = UE_TWO_PI * C / S.Wide, Aside = FMath::Abs(FMath::Sin(Turn));
			// (Over the root of the nose, down under the eyes, up to the ears, low behind.)
			const float Top = Eyes.Z - 1.5f - 1.35f * FMath::Exp(-FMath::Square((FMath::Abs(FMath::FindDeltaAngleRadians(0.f, Turn)) - 0.52f) / 0.26f)) - 0.6f * Aside - (FMath::Cos(Turn) < 0.f ? 3.f * -FMath::Cos(Turn) : 0.f);
			return FMath::Lerp(Top, NeckAt.Z + 1.5f, static_cast<float>(FMath::Max(R - 1, 0)) / (S.High - 2));
		};
		ParallelFor(S.At.Num(), [&](int32 K)
		{
			const int32 C = K % S.Wide, R = K / S.Wide;
			FVector3f From = Axis(R);
			From.Z = High(C, R);
			float Hit = 7.f;
			for (const FSolid* H : Him)
			{
				Hit = FMath::Max(Hit, Meets(H->Of, From, Ways(UE_TWO_PI * C / S.Wide), true));
			}
			Far[K] = FMath::Min(Hit, 14.f);
		});
		// (Straight from height to height, as a drawn cloth goes.)
		for (int32 Pass = 0; Pass < 40; ++Pass)
		{
			TArray<float> Next = Far;
			for (int32 R = 0; R < S.High; ++R)
			{
				for (int32 C = 0; C < S.Wide; ++C)
				{
					float Mean = (Far[S.On(C - 1, R)] + Far[S.On(C + 1, R)]) * 0.5f;
					if (R > 0 && R + 1 < S.High)
					{
						Mean = FMath::Max(Mean, (Far[S.On(C, R - 1)] + Far[S.On(C, R + 1)]) * 0.5f);
					}
					Next[S.On(C, R)] = FMath::Max(Far[S.On(C, R)], Mean);
				}
			}
			Far = MoveTemp(Next);
		}
		for (int32 K = 0; K < S.At.Num(); ++K)
		{
			const int32 C = K % S.Wide, R = K / S.Wide;
			FVector3f P = Axis(R);
			P.Z = High(C, R) - (R == 0 ? 0.5f : 0.f);
			S.At[K] = P + Ways(UE_TWO_PI * C / S.Wide) * (Far[K] + (R == 0 ? 0.05f : R == 1 ? 0.28f : 0.5f));
			// (The edge is turned in, and held; the foot is under the roll round the neck.)
			S.Free[K] = R < 2 || R == S.High - 1 ? 0.f : 1.f;
		}
		for (int32 R = 0; R < S.High; ++R)
		{
			const float T = static_cast<float>(R) / (S.High - 1);
			S.Across[R] = FMath::Lerp(0.97f, 1.14f, FMath::SmoothStep(0.25f, 0.8f, T));
			S.Along[R] = R < 2 ? 1.f : FMath::Lerp(1.12f, 1.38f, FMath::SmoothStep(0.2f, 0.7f, T));
		}
		Lay(MoveTemp(S), All, 260, [&](FSheet& Fallen)
		{
			// (A mouth and a nostril are hollows with an outside of their own, and the cloth sank into them and let the lips
			// through. A drawn cloth spans them from the nose's tip to the chin, clear of lips that move.)
			for (int32 Pass = 0; Pass < 8; ++Pass)
			{
				TArray<float> Lack;
				Lack.SetNumZeroed(Fallen.At.Num());
				ParallelFor(Fallen.At.Num(), [&](int32 K)
				{
					const int32 R = K / Fallen.Wide;
					const FVector3f P = Fallen.At[K];
					FVector3f From = Axis(R);
					From.Z = P.Z;
					const float Is = FVector3f::Dist(P, From);
					const float Turn = FMath::Abs(FMath::FindDeltaAngleRadians(0.f, UE_TWO_PI * (K % Fallen.Wide) / Fallen.Wide));
					if (R < 2 || Turn > 1.2f || Is < 0.5f)
					{
						return;
					}
					float Hit = 0.f;
					for (const FSolid* H : Him)
					{
						Hit = FMath::Max(Hit, Meets(H->Of, From, (P - From) / Is, true));
					}
					const float Spans = 1.f - FMath::SmoothStep(0.45f, 1.1f, Turn);
					const float Least = FMath::Max(FMath::Min(Hit, 14.f) + 0.25f, FMath::Lerp(0.f, FMath::Lerp(Hit, Far[K], 0.75f) + 0.3f, Spans));
					Lack[K] = FMath::Max(0.f, Least - Is);
				});
				// (What is pushed takes the cloth about it along.)
				for (int32 K = 0; K < Fallen.At.Num(); ++K)
				{
					const int32 C = K % Fallen.Wide, R = K / Fallen.Wide;
					if (R < 2 || R + 1 >= Fallen.High)
					{
						continue;
					}
					const float About = (Lack[Fallen.On(C - 1, R)] + Lack[Fallen.On(C + 1, R)] + Lack[Fallen.On(C, R - 1)] + Lack[Fallen.On(C, R + 1)]) * 0.25f;
					FVector3f From = Axis(R);
					From.Z = Fallen.At[K].Z;
					Fallen.At[K] += (Fallen.At[K] - From).GetSafeNormal() * FMath::Max(Lack[K], About * 0.7f);
				}
				if (Pass == 0)
				{
					float Most = 0.f;
					int32 Many = 0;
					for (const float L : Lack)
					{
						Most = FMath::Max(Most, L);
						Many += L > 0.02f;
					}
					UE_LOG(LogWowCloth, Display, TEXT("veil: %d places too near the face, by %.2f cm at most"), Many, Most);
				}
			}
		});
	}
	{
		// The cloth itself, folded to a triangle: its point on his chest, its border round it.
		FSheet S = Begin(160, 48);
		S.Fringe = 4;
		S.bBorder = true;
		const FVector3f From(0.f, NeckAt.Y + 2.5f, NeckAt.Z + 4.f);
		const auto Reach = [](float Turn)
		{
			const float Off = FMath::Abs(FMath::FindDeltaAngleRadians(0.f, Turn));
			// (The two straight edges that meet at the point; behind, a hand's breadth on the shoulders.)
			const float Point = 15.5f / FMath::Max(0.05f, FMath::Cos(FMath::Max(0.f, 0.86f - Off)));
			return FMath::Lerp(Point, 12.5f, FMath::SmoothStep(1.0f, 1.75f, Off));
		};
		for (int32 K = 0; K < S.At.Num(); ++K)
		{
			const int32 C = K % S.Wide, R = K / S.Wide;
			const float Turn = UE_TWO_PI * C / S.Wide, T = static_cast<float>(R) / (S.High - 1);
			const float Is = FMath::Lerp(6.8f, Reach(Turn), T);
			S.At[K] = From + Ways(Turn) * Is + FVector3f(0.f, 0.f, 1.5f - (Is - 6.8f) * 0.42f + (1.f - FMath::Cos(Turn)) * 1.4f);
			S.Free[K] = R == 0 ? 0.f : 1.f;
		}
		for (int32 R = 0; R < S.High; ++R)
		{
			const float T = static_cast<float>(R) / (S.High - 1);
			S.Across[R] = FMath::Lerp(1.45f, 1.12f, T);
			S.Along[R] = R >= S.High - S.Fringe - 1 ? 1.f : 1.22f;
		}
		Lay(MoveTemp(S), All, 420);
	}
	{
		// The rest of it, wound once round and bunched under the chin.
		FSheet S = Begin(144, 48);
		for (int32 K = 0; K < S.At.Num(); ++K)
		{
			const int32 C = K % S.Wide, R = K / S.Wide;
			const float Turn = UE_TWO_PI * C / S.Wide, T = static_cast<float>(R) / (S.High - 1), Back = (1.f - FMath::Cos(Turn)) * 0.5f;
			// (Up beside the neck, over, and down outside: higher behind than under the chin.)
			const float Bend = FMath::Lerp(-0.15f, UE_PI * 1.15f, T);
			const float Mid = 9.6f + 0.6f * (1.f - Back) + (bVeil ? 0.7f : 0.f);
			S.At[K] = FVector3f(0.f, NeckAt.Y + 3.f + 1.2f * (1.f - Back), NeckAt.Z + FMath::Lerp(2.4f, 4.6f, Back)) + Ways(Turn) * (Mid - 2.5f * FMath::Cos(Bend))
				+ FVector3f(0.f, 0.f, FMath::Sin(Bend) * FMath::Lerp(3.1f, 3.8f, Back));
			S.Free[K] = R == 0 || R == S.High - 1 ? 0.f : 1.f;
		}
		for (int32 R = 0; R < S.High; ++R)
		{
			S.Across[R] = 1.1f;
			S.Along[R] = 1.75f;
		}
		Lay(MoveTemp(S), All, 420);
	}

	const int32 Many = Bone.GetNum();
	const int32 Spine = Bone.FindBoneIndex(TEXT("CC_Base_Spine02")), Low = Bone.FindBoneIndex(TEXT("CC_Base_NeckTwist01")), Up = Bone.FindBoneIndex(TEXT("CC_Base_NeckTwist02")), Skull = Bone.FindBoneIndex(TEXT("CC_Base_Head"));
	const FSheet* const Veil = bVeil ? &Sheets[0] : nullptr;
	const auto WeightsOf = [&](const FSheet& S, const FVector3f& P, TArray<float>& W)
	{
		if (&S == Veil)
		{
			// (With the head down to the jaw's edge, with the neck below it.)
			const float Jaw = FMath::SmoothStep(NeckAt.Z + 2.f, NeckAt.Z + 6.5f, P.Z);
			W[Skull] = Jaw;
			W[Up] = (1.f - Jaw) * 0.5f;
			W[Low] = (1.f - Jaw) * 0.5f;
			return;
		}
		const float T = FMath::SmoothStep(NeckAt.Z - 1.f, NeckAt.Z + 9.f, P.Z);
		W[Spine] = FMath::Clamp(1.f - T * 1.7f, 0.f, 1.f);
		W[Skull] = 0.35f * FMath::SmoothStep(0.6f, 1.f, T);
		const float Rest = FMath::Max(0.f, 1.f - W[Spine] - W[Skull]);
		W[Low] = Rest * (1.f - 0.5f * T);
		W[Up] = Rest * 0.5f * T;
	};
	TArray<FMeshDescription> Levels;
	for (const int32 Skip : {1, 2, 4, 8})
	{
		Levels.Add(Woven(Sheets, Skip, Many, WeightsOf));
		UE_LOG(LogWowCloth, Display, TEXT("%s: %d vertices, %d faces"), *Path, Levels.Last().Vertices().Num(), Levels.Last().Triangles().Num());
	}
	TArray<FSkeletalMaterial> Looks;
	for (const FName& N : ClothSlots)
	{
		UMaterialInterface* const* M = Materials.Find(N);
		Looks.Add(FSkeletalMaterial(M ? *M : nullptr, N, N));
	}
	FBox3f Box(ForceInit);
	for (const FSheet& S : Sheets)
	{
		for (const FVector3f& P : S.At)
		{
			Box += P;
		}
	}
	UE_LOG(LogWowCloth, Display, TEXT("%s: from %s to %s, in %.0f s"), *Path, *Box.Min.ToString(), *Box.Max.ToString(), FPlatformTime::Seconds() - Began);
	return Made(Path, Levels, Bone, Looks, Heads[0]->GetSkeleton()->GetPathName(), ClothSize);
}

bool UWowFaceLibrary::DrawShemagh(const FString& Out, int32 Size)
{
	const int32 One = Size / Threads;
	// Which thread is on top where two cross: over two, under two.
	const auto Up = [](int32 I, int32 J) { return ((I + J) & 3) < 2; };
	// The field's small hooks: four threads coloured, four plain, both ways.
	const auto Field = [&](int32 I, int32 J) { return ((Up(I, J) ? I : J) & 7) < 4; };
	// The border, from the edge in: bands and a row of teeth between them.
	const auto Border = [&](int32 I, int32 J)
	{
		if (J < 4 || (J >= 9 && J < 12) || (J >= 28 && J < 31) || (J >= 36 && J < 39) || (J >= 41 && J < 44))
		{
			return false;
		}
		if (J < 9 || (J >= 31 && J < 36) || (J >= 39 && J < 41))
		{
			return true;
		}
		return J < 28 ? ((FMath::Abs((I & 15) - 8) + J) & 7) < 4 : Field(I, J);
	};
	TArray<float> High;
	High.SetNumZeroed(Size * Size);
	TArray<FColor> W, N, F;
	W.SetNumUninitialized(Size * Size);
	N.SetNumUninitialized(Size * Size);
	F.Init(FColor(0, 128, 0, 255), Size * Size);
	ParallelFor(Size, [&](int32 Y)
	{
		for (int32 X = 0; X < Size; ++X)
		{
			const int32 I = X / One, J = Y / One;
			const float A = (X % One + 0.5f) / One, B = (Y % One + 0.5f) / One;
			const bool bUp = Up(I, J);
			const float Over = bUp ? A : B, On = bUp ? B : A;
			// (Highest in the middle of a pass over two threads.)
			const bool bFirst = bUp ? !Up(I, J - 1 + Threads) : !(!Up(I - 1 + Threads, J));
			const float Run = (On + (bFirst ? 0.f : 1.f)) * 0.5f;
			const float Hairs = 0.10f * FMath::Sin(Over * 19.f + On * 5.f * (bUp ? 1.f : -1.f) + (I * 7 + J * 13) * 1.7f);
			High[Y * Size + X] = FMath::Sqrt(FMath::Max(0.f, 1.f - FMath::Square(Over * 2.f - 1.f) * 0.92f)) * (0.62f + 0.38f * FMath::Sin(UE_PI * Run)) * (0.92f + Hairs);
			W[Y * Size + X] = FColor(Field(I, J) ? 255 : 0, Border(I, J) ? 255 : 0, static_cast<uint8>(FMath::Clamp(High[Y * Size + X], 0.f, 1.f) * 255.f));
		}
	});
	ParallelFor(Size, [&](int32 Y)
	{
		for (int32 X = 0; X < Size; ++X)
		{
			const auto At = [&](int32 I, int32 J) { return High[(J + Size) % Size * Size + (I + Size) % Size]; };
			const FVector3f Way = FVector3f((At(X - 1, Y) - At(X + 1, Y)) * 1.6f, (At(X, Y - 1) - At(X, Y + 1)) * 1.6f, 1.f).GetSafeNormal();
			N[Y * Size + X] = FColor(static_cast<uint8>((Way.X * 0.5f + 0.5f) * 255.f), static_cast<uint8>((Way.Y * 0.5f + 0.5f) * 255.f), static_cast<uint8>((Way.Z * 0.5f + 0.5f) * 255.f));
		}
	});
	// The fringe: cords twisted of the cloth's own threads, knotted near the top, loose at the end.
	FRandomStream Chance(11);
	constexpr int32 Cords = 9;
	for (int32 C = 0; C < Cords; ++C)
	{
		const float Middle = (C + 0.5f + Chance.FRandRange(-0.12f, 0.12f)) / Cords, Length = Chance.FRandRange(0.8f, 0.97f), Lean = Chance.FRandRange(-0.025f, 0.025f), Turn = Chance.FRandRange(0.f, 6.f);
		for (int32 Y = 0; Y < Size; ++Y)
		{
			const float T = (Y + 0.5f) / Size;
			if (T > Length)
			{
				break;
			}
			const float Knot = FMath::Exp(-FMath::Square((T - 0.16f) / 0.035f));
			const float Loose = FMath::SmoothStep(0.62f, 1.f, T / Length);
			const float Half = 0.021f + 0.016f * Knot + 0.018f * Loose + 0.03f * FMath::Max(0.f, 1.f - T / 0.1f);
			for (int32 X = 0; X < Size; ++X)
			{
				float Off = (X + 0.5f) / Size - Middle - Lean * T * T - 0.004f * FMath::Sin(T * 9.f + Turn);
				Off -= FMath::RoundToFloat(Off);
				const float In = Off / Half;
				if (FMath::Abs(In) >= 1.f)
				{
					continue;
				}
				// (Its end comes apart in threads.)
				const float Thread = FMath::Sin(In * 13.f + Turn + T * 6.f);
				if (Loose > 0.f && Thread < Loose * 1.5f - 1.f)
				{
					continue;
				}
				const float Twist = 0.5f + 0.5f * FMath::Sin((T * 62.f + In * 2.2f) * (1.f - 0.5f * Loose) + Turn);
				F[Y * Size + X] = FColor(255, static_cast<uint8>(255.f * FMath::Sqrt(1.f - In * In) * (0.55f + 0.45f * Twist)), static_cast<uint8>(255.f * Twist), 255);
			}
		}
	}
	const auto Write = [Size](const TArray<FColor>& Of, const FString& File) { return FImageUtils::SaveImageByExtension(*File, FImageView(Of.GetData(), Size, Size, EGammaSpace::sRGB)); };
	return Write(W, Out + TEXT("_W.png")) && Write(N, Out + TEXT("_N.png")) && Write(F, Out + TEXT("_F.png"));
}
