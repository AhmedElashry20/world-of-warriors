// The men's heads (UWowFaceLibrary::MakeHead): a fitted face as a skeletal mesh on the soldier's neck.
#include "WowFaceLibrary.h"

#include "AnimationRuntime.h"
#include "Animation/Skeleton.h"
#include "AssetRegistry/AssetRegistryModule.h"
#include "Async/ParallelFor.h"
#include "BoneWeights.h"
#include "DNAReader.h"
#include "Engine/SkeletalMesh.h"
#include "ImageCore.h"
#include "ImageUtils.h"
#include "Materials/MaterialInterface.h"
#include "MeshDescription.h"
#include "RigInstance.h"
#include "RigLogic.h"
#include "SkeletalMeshAttributes.h"
#include "StaticToSkeletalMeshConverter.h"
#include "WowFaceMath.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowHead, Log, All);

using namespace WowFace;

namespace
{
	// The head's bones, by the soldier's own names (parents first), and the two eyes.
	const TCHAR* const Bones[] = {TEXT("CC_Base_Spine02"), TEXT("CC_Base_NeckTwist01"), TEXT("CC_Base_NeckTwist02"), TEXT("CC_Base_Head"), TEXT("CC_Base_L_Eye"), TEXT("CC_Base_R_Eye")};
	enum EBone : int32 { Spine, NeckLow, NeckHigh, Skull, EyeL, EyeR, BoneCount };

	// The rig's level of detail that each of ours is made of, and how large on the screen a head must be for it.
	const int32 RigLod[] = {1, 2, 3, 5};
	const float LodSize[] = {1.f, 0.16f, 0.07f, 0.03f};
	// How much of the hair's cards each has, and how much wider they are for it.
	const float HairShare[] = {1.f, 0.4f, 0.14f, 0.f};

	const FName Slots[] = {TEXT("Skin"), TEXT("Eye"), TEXT("Shade"), TEXT("Teeth"), TEXT("Lash"), TEXT("Hair"), TEXT("Beard")};
	enum ESlot : int32 { Skin, Eye, Shade, Teeth, Lash, Hair, Beard, SlotCount };

	// A point on the first level's head: a face of it and the corners' shares.
	struct FOn
	{
		int32 Mesh = INDEX_NONE;
		FIntVector3 Face = FIntVector3(0, 0, 0);
		FVector3f Share = FVector3f(1.f, 0.f, 0.f);
	};

	struct FCard
	{
		FOn Root;
		FVector3f At, Up, Way;      // where it grows, the skin's normal, and which way it lies
		float Length = 1.f;
		float Wide = 0.3f;
		float Lift = 0.5f;          // how steeply it leaves the skin
		float Bend = 0.f;           // sideways, in turns
		int32 Column = 0;
		float Chance = 0.f;
		int32 Slot = 0;
	};

	// One level of detail as it is put together.
	struct FBuild
	{
		TArray<FVector3f> At;
		TArray<TArray<FVector3f>> Moves;     // by morph target, each as At
		TArray<TStaticArray<float, BoneCount>> Weights;
		TArray<FIntVector3> Faces;
		TArray<FVector2f> UV;                // three to a face
		TArray<int32> Slot;                  // by face
		TArray<FVector3f> Facing;            // by vertex; zero: from the faces
		TArray<FVector4f> Colour;            // by vertex
	};

	// The rig's sums are in its own axes (Y up, the other hand's), its meshes in Unreal's.
	FVector Flip(const FVector& P)
	{
		return FVector(P.X, P.Z, P.Y);
	}

	// The rig's joints where a pose puts them, in the rig's axes.
	TArray<FTransform> Posed(const IDNAReader& Dna, FRigLogic& Rig, const FString& Pose)
	{
		FRigInstance One(&Rig);
		One.SetLOD(0);
		TArray<FString> Words;
		Pose.ParseIntoArrayWS(Words);
		for (const FString& W : Words)
		{
			FString Name, Value;
			W.Split(TEXT("="), &Name, &Value);
			bool bFound = false;
			for (int32 K = 0; K < Dna.GetRawControlCount(); ++K)
			{
				if (Dna.GetRawControlName(K) == TEXT("CTRL_expressions.") + Name)
				{
					One.SetRawControl(K, FCString::Atof(*Value));
					bFound = true;
				}
			}
			UE_CLOG(!bFound, LogWowHead, Error, TEXT("The rig has no control %s"), *Name);
		}
		Rig.Calculate(&One);
		const TArrayView<const float> N = Rig.GetNeutralJointValues(), D = One.GetJointOutputs();
		const int32 Step = N.Num() / Dna.GetJointCount();
		TArray<FTransform> Out;
		for (int32 J = 0; J < Dna.GetJointCount(); ++J)
		{
			const float* A = N.GetData() + J * Step;
			const float* B = D.GetData() + J * Step;
			FTransform T(FQuat(A[3], A[4], A[5], A[6]) * FQuat(B[3], B[4], B[5], B[6]), FVector(A[0] + B[0], A[1] + B[1], A[2] + B[2]), FVector(A[7] + B[7], A[8] + B[8], A[9] + B[9]));
			T.NormalizeRotation();
			const int32 Parent = Dna.GetJointParentIndex(J);
			Out.Add(Parent == J ? T : T * Out[Parent]);
		}
		return Out;
	}

	// Which of our bones a joint of the rig goes with.
	int32 BoneOf(const IDNAReader& Dna, int32 Joint)
	{
		for (int32 J = Joint;; J = Dna.GetJointParentIndex(J))
		{
			const FString Name = Dna.GetJointName(J);
			if (Name == TEXT("head"))
			{
				return Skull;
			}
			if (Name == TEXT("neck_02"))
			{
				return NeckHigh;
			}
			if (Name == TEXT("neck_01"))
			{
				return NeckLow;
			}
			if (Dna.GetJointParentIndex(J) == J)
			{
				return Spine;
			}
		}
	}

	// Our material for a mesh of the rig, by its name; none for what is not worth drawing.
	int32 SlotOf(const FString& Mesh)
	{
		return Mesh.StartsWith(TEXT("head")) ? Skin : Mesh.StartsWith(TEXT("eyeLeft")) || Mesh.StartsWith(TEXT("eyeRight")) ? Eye : Mesh.StartsWith(TEXT("eyeshell")) ? Shade
			: Mesh.StartsWith(TEXT("teeth")) || Mesh.StartsWith(TEXT("cartilage")) ? Teeth : Mesh.StartsWith(TEXT("eyelashes")) ? Lash : INDEX_NONE;
	}

	FMeshDescription Written(const FBuild& B, const TArray<FName>& Moves)
	{
		FMeshDescription D;
		FSkeletalMeshAttributes A(D);
		A.Register();
		TArray<TVertexAttributesRef<FVector3f>> Deltas;
		TArray<TVertexInstanceAttributesRef<FVector3f>> Turns;
		for (const FName& M : Moves)
		{
			A.RegisterMorphTargetAttribute(M, true);
		}
		for (const FName& M : Moves)
		{
			Deltas.Add(A.GetVertexMorphPositionDelta(M));
			Turns.Add(A.GetVertexInstanceMorphNormalDelta(M));
		}
		auto At = A.GetVertexPositions();
		auto Weights = A.GetVertexSkinWeights();
		auto Normals = A.GetVertexInstanceNormals();
		auto UV = A.GetVertexInstanceUVs();
		auto Colours = A.GetVertexInstanceColors();
		auto Names = A.GetPolygonGroupMaterialSlotNames();
		// The normals, over the seams of the map (vertices are by place), and of every move.
		TArray<FVector3f> Facing = NormalsOf(B.At, B.Faces);
		TArray<TArray<FVector3f>> Turned;
		Turned.SetNum(Moves.Num());
		ParallelFor(Moves.Num(), [&](int32 M)
		{
			TArray<FVector3f> Moved = B.At;
			for (int32 K = 0; K < Moved.Num(); ++K)
			{
				Moved[K] += B.Moves[M][K];
			}
			Turned[M] = NormalsOf(Moved, B.Faces);
			for (int32 K = 0; K < Moved.Num(); ++K)
			{
				// (A hair card is lit as the skin it grows on, however it moves.)
				Turned[M][K] = B.Moves[M][K].IsNearlyZero(1e-4f) || !B.Facing[K].IsZero() ? FVector3f::ZeroVector : Turned[M][K] - Facing[K];
			}
		});
		for (int32 K = 0; K < B.At.Num(); ++K)
		{
			const FVertexID V = D.CreateVertex();
			At[V] = B.At[K];
			TArray<UE::AnimationCore::FBoneWeight> W;
			for (int32 I = 0; I < BoneCount; ++I)
			{
				if (B.Weights[K][I] > 0.004f)
				{
					W.Add(UE::AnimationCore::FBoneWeight(static_cast<FBoneIndexType>(I), B.Weights[K][I]));
				}
			}
			Weights.Set(V, UE::AnimationCore::FBoneWeights::Create(W));
			for (int32 M = 0; M < Moves.Num(); ++M)
			{
				Deltas[M][V] = B.Moves[M][K];
			}
			if (!B.Facing[K].IsZero())
			{
				Facing[K] = B.Facing[K];
			}
		}
		FPolygonGroupID Groups[SlotCount];
		for (int32 S = 0; S < SlotCount; ++S)
		{
			if (B.Slot.Contains(S))
			{
				Groups[S] = D.CreatePolygonGroup();
				Names[Groups[S]] = Slots[S];
			}
		}
		for (int32 F = 0; F < B.Faces.Num(); ++F)
		{
			FVertexInstanceID C[3];
			for (int32 I = 0; I < 3; ++I)
			{
				const int32 K = B.Faces[F][I];
				C[I] = D.CreateVertexInstance(FVertexID(K));
				Normals[C[I]] = Facing[K];
				UV.Set(C[I], 0, B.UV[F * 3 + I]);
				Colours[C[I]] = B.Colour[K];
				for (int32 M = 0; M < Moves.Num(); ++M)
				{
					Turns[M][C[I]] = Turned[M][K];
				}
			}
			D.CreateTriangle(Groups[B.Slot[F]], C);
		}
		return D;
	}

	// Lays a card on: three lengths of it, bending from the skin's normal to the way it lies.
	void Lay(FBuild& B, const FCard& C, float Wider, int32 Pieces, TFunctionRef<FVector3f(int32)> Move, int32 Moves)
	{
		const int32 First = B.At.Num();
		const FVector3f Side = FVector3f::CrossProduct(C.Up, C.Way).GetSafeNormal();
		// (Turned about its own way by chance: no two catch the light alike.)
		const float Roll = (C.Chance - 0.5f) * 1.5f;
		FVector3f P = C.At - C.Up * 0.06f;
		for (int32 K = 0; K <= Pieces; ++K)
		{
			const float T = static_cast<float>(K) / Pieces;
			const FVector3f Dir = (C.Up * FMath::Lerp(C.Lift, C.Lift * 0.25f, T) + C.Way + Side * C.Bend * T).GetSafeNormal();
			const FVector3f Across = (Side * FMath::Cos(Roll) + FVector3f::CrossProduct(Dir, Side) * FMath::Sin(Roll)).GetSafeNormal();
			const float Half = C.Wide * Wider * 0.5f * FMath::Lerp(0.9f, 1.05f, T);
			for (const float S : {-1.f, 1.f})
			{
				B.At.Add(P + Across * S * Half);
				B.Facing.Add((C.Up + Across * S * 0.35f + Dir * 0.15f).GetSafeNormal());
				B.Colour.Add(FVector4f(T, C.Chance, 1.f, 1.f));
				B.Weights.AddZeroed();
				B.Weights.Last()[Skull] = 1.f;
				for (int32 M = 0; M < Moves; ++M)
				{
					B.Moves[M].Add(Move(M));
				}
			}
			P += Dir * C.Length / Pieces;
		}
		for (int32 K = 0; K < Pieces; ++K)
		{
			const int32 I = First + K * 2;
			const float U0 = (C.Column + 0.02f) / 8.f, U1 = (C.Column + 0.98f) / 8.f;
			const float V0 = static_cast<float>(K) / Pieces, V1 = static_cast<float>(K + 1) / Pieces;
			B.Faces.Add(FIntVector3(I, I + 1, I + 2));
			B.UV.Append({FVector2f(U0, V0), FVector2f(U1, V0), FVector2f(U0, V1)});
			B.Faces.Add(FIntVector3(I + 1, I + 3, I + 2));
			B.UV.Append({FVector2f(U1, V0), FVector2f(U1, V1), FVector2f(U0, V1)});
			B.Slot.Append({C.Slot, C.Slot});
		}
	}
}

bool UWowFaceLibrary::DrawHair(const FString& File, int32 Size)
{
	TArray<FColor> Of;
	Of.Init(FColor(0, 128, 0, 255), Size * Size);
	FRandomStream Chance(7);
	const int32 Column = Size / 8;
	for (int32 C = 0; C < 8; ++C)
	{
		const bool bBrow = C >= 6;
		const int32 Strands = bBrow ? 9 : 26;
		for (int32 S = 0; S < Strands; ++S)
		{
			// Each strand waves on its own way and thins to its tip; the later lie over the earlier.
			const float From = Chance.FRandRange(0.12f, 0.88f), To = FMath::Clamp(From + Chance.FRandRange(-0.16f, 0.16f), 0.05f, 0.95f);
			const float Length = Chance.FRandRange(bBrow ? 0.6f : 0.5f, 1.f), Wave = Chance.FRandRange(0.f, bBrow ? 0.02f : 0.055f), Turns = Chance.FRandRange(1.f, 2.6f), Phase = Chance.FRandRange(0.f, 6.28f);
			const float Thick = Chance.FRandRange(bBrow ? 0.024f : 0.011f, bBrow ? 0.036f : 0.019f) * Column;
			const uint8 Shade = static_cast<uint8>(Chance.RandRange(70, 220));
			const uint8 Depth = static_cast<uint8>(255 * (S + 1) / Strands);
			for (int32 Y = 0; Y < static_cast<int32>(Length * Size); ++Y)
			{
				const float T = Y / (Length * Size);
				const float X = (C + FMath::Clamp(FMath::Lerp(From, To, T * T) + Wave * FMath::Sin(Phase + Turns * 6.28f * T) * T, 0.03f, 0.97f)) * Column;
				const float Half = Thick * 0.5f * FMath::Pow(1.f - T, 0.45f) + 0.35f;
				for (int32 I = FMath::FloorToInt32(X - Half - 1.f); I <= FMath::CeilToInt32(X + Half + 1.f); ++I)
				{
					const float In = FMath::Clamp(Half + 0.5f - FMath::Abs(I + 0.5f - X), 0.f, 1.f);
					if (I < C * Column || I >= (C + 1) * Column || In <= 0.f)
					{
						continue;
					}
					FColor& P = Of[Y * Size + I];
					P.R = FMath::Max(P.R, static_cast<uint8>(In * 255.f));
					P.G = static_cast<uint8>(FMath::Lerp(static_cast<float>(P.G), static_cast<float>(Shade), In));
					P.B = static_cast<uint8>(FMath::Lerp(static_cast<float>(P.B), static_cast<float>(Depth), In));
				}
			}
		}
	}
	return FImageUtils::SaveImageByExtension(*File, FImageView(Of.GetData(), Size, Size, EGammaSpace::sRGB));
}

USkeletalMesh* UWowFaceLibrary::MakeHead(const FString& File, USkeletalMesh* Body, const FString& Path, const FString& SkeletonPath, const TMap<FName, UMaterialInterface*>& Materials,
	const TMap<FName, FString>& Moves, const FWowHairWish& HairWish)
{
	const TSharedPtr<IDNAReader> Dna = Archetype();
	FFitted Face;
	if (!Body || !Dna || !Face.Read(*Dna, File))
	{
		UE_LOG(LogWowHead, Error, TEXT("MakeHead: no body, no archetype, or no fitted face %s"), *File);
		return nullptr;
	}
	TArray<FSkin> Rest;                  // the archetype's first level, by mesh
	for (const uint16 M : Dna->GetMeshIndicesForLOD(0))
	{
		Rest.Add(ReadDna(*Dna, M));
	}
	const FSkin& Head = Rest[0];

	// The rig's joints at rest and in each move.
	FRigLogicConfiguration Config;
	Config.RotationType = ERigLogicRotationType::Quaternions;
	Config.TranslationType = ERigLogicTranslationType::Vector;
	Config.ScaleType = ERigLogicScaleType::Vector;
	FRigLogic Rig(Dna.Get(), Config);
	const TArray<FTransform> Still = Posed(*Dna, Rig, FString());
	TArray<FName> MoveNames;
	TArray<TArray<FTransform>> Turned;
	for (const TPair<FName, FString>& M : Moves)
	{
		MoveNames.Add(M.Key);
		TArray<FTransform> Now = Posed(*Dna, Rig, M.Value);
		for (int32 J = 0; J < Now.Num(); ++J)
		{
			Now[J] = Still[J].Inverse() * Now[J];
		}
		Turned.Add(MoveTemp(Now));
	}
	TArray<int32> Goes;                  // the rig's joints to our bones
	int32 Joint[BoneCount] = {};         // and ours to the rig's
	for (int32 J = 0; J < Dna->GetJointCount(); ++J)
	{
		const FString Name = Dna->GetJointName(J);
		Goes.Add(BoneOf(*Dna, J));
		const TCHAR* Same[] = {TEXT("spine_05"), TEXT("neck_01"), TEXT("neck_02"), TEXT("head"), TEXT("FACIAL_L_Eye"), TEXT("FACIAL_R_Eye")};
		for (int32 B = 0; B < BoneCount; ++B)
		{
			Joint[B] = Name == Same[B] ? J : Joint[B];
		}
	}

	// Where the soldier's bones are, and our face among them: eyes to eyes.
	const FReferenceSkeleton& His = Body->GetRefSkeleton();
	FTransform Places[BoneCount];
	for (int32 B = 0; B < BoneCount; ++B)
	{
		const int32 I = His.FindBoneIndex(Bones[B]);
		if (I == INDEX_NONE)
		{
			UE_LOG(LogWowHead, Error, TEXT("MakeHead: %s has no bone %s"), *Body->GetName(), Bones[B]);
			return nullptr;
		}
		Places[B] = FAnimationRuntime::GetComponentSpaceTransformRefPose(His, I);
	}
	FVector3f Ball[2];
	for (int32 E = 0; E < 2; ++E)
	{
		Ball[E] = FVector3f(Flip(Still[Joint[EyeL + E]].GetLocation())) + Face.Of(3 + E)[0] - Rest[3 + E].At[0];
	}
	const float Scale = 0.97f;
	const FVector3f Eyes = (Ball[0] + Ball[1]) * 0.5f;
	const FVector3f HisEyes = FVector3f(Places[EyeL].GetLocation() + Places[EyeR].GetLocation()) * 0.5f;
	const auto Place = [&](const FVector3f& P) { return (P - Eyes) * Scale + HisEyes; };
	for (int32 E = 0; E < 2; ++E)
	{
		Places[EyeL + E] = FTransform(FQuat::Identity, FVector(Place(Ball[E])));
	}
	// (The neck is led over his: each of its joints to his bone, the head's stays.)
	FVector3f Lead[BoneCount] = {};
	for (const int32 B : {Spine, NeckLow, NeckHigh})
	{
		const FVector3f To(Places[B == Spine ? NeckLow : B].GetLocation());
		const FVector3f From = Place(FVector3f(Flip(Still[Joint[B == Spine ? NeckLow : B]].GetLocation())));
		Lead[B] = FVector3f(0.f, To.Y - From.Y, To.Z - From.Z) * (B == NeckHigh ? 0.6f : 1.f);
	}

	const auto WeightsOf = [&](int32 Mesh, int32 Vertex)
	{
		TStaticArray<float, BoneCount> W(InPlace, 0.f);
		const TArrayView<const float> V = Dna->GetSkinWeightsValues(Mesh, Vertex);
		const TArrayView<const uint16> J = Dna->GetSkinWeightsJointIndices(Mesh, Vertex);
		for (int32 K = 0; K < V.Num(); ++K)
		{
			W[Goes[J[K]]] += V[K];
		}
		return W;
	};

	// How far each vertex of the first level is from the archetype's own place, once all is set.
	TArray<TArray<FVector3f>> Off;
	TArray<TArray<TArray<FVector3f>>> Deltas;      // by mesh, by move
	const TArray<TArray<int32>> Near = Neighbours(Head.At.Num(), Head.Faces);
	for (int32 M = 0; M < Rest.Num(); ++M)
	{
		const TArrayView<const FVector3f> Fit = Face.Of(M);
		TArray<FVector3f>& Now = Off.AddDefaulted_GetRef();
		for (int32 K = 0; K < Fit.Num(); ++K)
		{
			FVector3f P = Place(Fit[K]);
			const TStaticArray<float, BoneCount> W = WeightsOf(M, K);
			for (int32 B = 0; B < Skull; ++B)
			{
				P += Lead[B] * W[B];
			}
			Now.Add(P);
		}
		// Each move: the rig's own on the archetype. Round the eyes it ends where his lids are, not the archetype's.
		TArray<TArray<FVector3f>>& Of = Deltas.AddDefaulted_GetRef();
		for (int32 V = 0; V < MoveNames.Num(); ++V)
		{
			TArray<FVector3f>& Delta = Of.AddDefaulted_GetRef();
			Delta.SetNumZeroed(Fit.Num());
			if (M == 3 || M == 4)
			{
				continue;   // (the eyes turn by their bones)
			}
			ParallelFor(Fit.Num(), [&](int32 K)
			{
				const FVector3f& P = Rest[M].At[K];
				const TArrayView<const float> W = Dna->GetSkinWeightsValues(M, K);
				const TArrayView<const uint16> J = Dna->GetSkinWeightsJointIndices(M, K);
				FVector To = FVector::ZeroVector;
				double Sum = 0.0;
				for (int32 I = 0; I < W.Num(); ++I)
				{
					To += Flip(Turned[V][J[I]].TransformPosition(Flip(FVector(P)))) * W[I];
					Sum += W[I];
				}
				FVector3f By = FVector3f(To / FMath::Max(Sum, 1e-6)) - P;
				if (By.SizeSquared() < 1e-6f)
				{
					return;
				}
				const int32 E = P.X > 0.f ? 0 : 1;
				const FVector3f Centre(Flip(Still[Joint[EyeL + E]].GetLocation()));
				const float Lid = 1.f - FMath::SmoothStep(1.9f, 2.9f, FVector3f::Dist(P, Centre));
				if (Lid > 0.f && By.SizeSquared() > 0.0004f)
				{
					// How his face is off the archetype's at a place, smoothly.
					const auto Field = [&](const FVector3f& Q)
					{
						FVector3f All = FVector3f::ZeroVector;
						float Share = 1e-9f;
						for (int32 I = 0; I < Head.At.Num(); ++I)
						{
							const float D = FVector3f::DistSquared(Head.At[I], Q);
							if (D < 1.f)
							{
								const float X = FMath::Exp(-D / (2.f * 0.2f * 0.2f)) + 1e-8f;
								All += (Face.At[I] - Head.At[I]) * X;
								Share += X;
							}
						}
						return All / Share;
					};
					FVector3f His_ = By + Field(P + By) - Field(P);
					// (And no nearer the ball than the archetype's comes.)
					const FVector3f Out = Fit[K] + His_ - Ball[E];
					const float Clear = FVector3f::Dist(P + By, Centre);
					if (Out.Size() < Clear)
					{
						His_ += Out.GetSafeNormal() * (Clear - Out.Size());
					}
					By = FMath::Lerp(By, His_, Lid);
				}
				Delta[K] = By * Scale;
			});
		}
	}
	// What the helmet and the collar hide is pressed under them.
	const FSkin Helmet = ReadSlot(*Body, FName("Helmet")), Collar = ReadSlot(*Body, FName("Kitel"));
	{
		TArray<FVector3f> Press;
		Press.SetNumZeroed(Off[0].Num());
		const FVector3f Middle = HisEyes + FVector3f(0.f, -8.f, 1.5f);
		const FVector3f Low(Places[NeckLow].GetLocation());
		ParallelFor(Press.Num(), [&](int32 K)
		{
			const FVector3f& P = Off[0][K];
			// The skull and all behind the ears; the face itself stays as it is.
			const float Hidden = FMath::Max(FMath::SmoothStep(HisEyes.Z + 3.5f, HisEyes.Z + 5.5f, P.Z), (1.f - FMath::SmoothStep(-1.f, 2.f, P.Y)) * FMath::SmoothStep(HisEyes.Z - 7.f, HisEyes.Z - 5.f, P.Z));
			if (Hidden > 0.f)
			{
				const FVector3f Way = P - Middle;
				const float Far = Way.Size(), Hit = Meets(Helmet, Middle, Way / Far);
				if (Hit > 4.f && Hit - 0.5f < Far)
				{
					Press[K] = Way / Far * (Hit - 0.5f - Far) * Hidden;
				}
			}
			if (P.Z < HisEyes.Z - 9.f)
			{
				const FVector3f From(0.f, Low.Y + FMath::Clamp((P.Z - Low.Z) * 0.35f, -1.f, 2.f), P.Z);
				const FVector3f Way = P - From;
				const float Far = Way.Size(), Hit = Meets(Collar, From, Way / FMath::Max(Far, 0.01f));
				if (Hit > 2.f && Hit - 0.5f < Far)
				{
					Press[K] = Way / Far * (Hit - 0.5f - Far);
				}
			}
		});
		TArray<FVector3f> Even = Press;
		Smooth(Even, Near, 6);
		int32 Pressed = 0;
		for (int32 K = 0; K < Press.Num(); ++K)
		{
			Pressed += Press[K].IsZero() ? 0 : 1;
			Off[0][K] += Even[K].SizeSquared() > Press[K].SizeSquared() ? Even[K] : Press[K];
		}
		UE_LOG(LogWowHead, Log, TEXT("%s: %d of %d vertices pressed under the helmet and the collar"), *Path, Pressed, Press.Num());
	}
	for (int32 M = 0; M < Rest.Num(); ++M)
	{
		for (int32 K = 0; K < Off[M].Num(); ++K)
		{
			Off[M][K] -= Place(Rest[M].At[K]);
		}
	}

	// The hair's cards, on the first level's skin.
	TArray<FCard> Cards;
	{
		FRandomStream Chance(HairWish.Seed);
		TArray<FVector3f> Now;
		for (int32 K = 0; K < Head.At.Num(); ++K)
		{
			Now.Add(Place(Head.At[K]) + Off[0][K]);
		}
		const TArray<FVector3f> Facing = NormalsOf(Now, Head.Faces);
		TMap<FIntVector, TArray<FVector3f>> Taken;
		// How close cards may grow, by kind: beard, moustache, brows, and the cropped hair that the helmet leaves in sight.
		const float Apart[] = {0.15f, 0.11f, 0.08f, 0.2f};
		for (int32 Kind = 0; Kind < 4; ++Kind)
		{
			Taken.Reset();
			const float Share = Kind == 0 ? HairWish.Beard : Kind == 1 ? HairWish.Moustache : Kind == 2 ? HairWish.Brows : HairWish.Crop;
			if (Share <= 0.f)
			{
				continue;
			}
			for (int32 F = 0; F < Head.Faces.Num(); ++F)
			{
				const FIntVector3& T = Head.Faces[F];
				const FVector2f UV[3] = {Head.UV[F * 3], Head.UV[F * 3 + 1], Head.UV[F * 3 + 2]};
				const auto There = [Kind, &HairWish](FVector2f P)
				{
					// (With no beard to run into, a moustache ends beside the mouth.)
					return Kind == 0 ? BeardAt(P) : Kind == 1 ? MoustacheAt(P) * (HairWish.Beard > 0.f ? 1.f : 1.f - FMath::SmoothStep(0.575f, 0.602f, P.Y)) : Kind == 2 ? BrowAt(P) : ScalpAt(P);
				};
				if (Kind == 3 ? Now[T.X].Z > HisEyes.Z + 5.f || (Now[T.X].Y > HisEyes.Y - 3.f && UV[0].Y < 0.2f) : UV[0].Y < 0.29f || UV[0].Y > 0.82f)
				{
					continue;
				}
				if ( FMath::Max(There((UV[0] + UV[1] + UV[2]) / 3.f), There(UV[0])) <= 0.f)
				{
					continue;
				}
				const FVector3f A = Now[T.X], E1 = Now[T.Y] - A, E2 = Now[T.Z] - A;
				const float Tries = FVector3f::CrossProduct(E1, E2).Size() * 0.5f / FMath::Square(Apart[Kind]) * 4.f;
				for (float Try = Chance.FRand(); Try < Tries; Try += 1.f)
				{
					float U = Chance.FRand(), V = Chance.FRand();
					if (U + V > 1.f)
					{
						U = 1.f - U;
						V = 1.f - V;
					}
					const FVector3f W(1.f - U - V, U, V);
					const FVector2f Q = UV[0] * W.X + UV[1] * W.Y + UV[2] * W.Z;
					const float Grows = There(Q) * Share;
					if (Chance.FRand() > Grows)
					{
						continue;
					}
					FCard C;
					C.At = A + E1 * U + E2 * V;
					const FIntVector Cell(FMath::FloorToInt32(C.At.X / Apart[Kind]), FMath::FloorToInt32(C.At.Y / Apart[Kind]), FMath::FloorToInt32(C.At.Z / Apart[Kind]));
					bool bFree = true;
					for (int32 I = 0; I < 27 && bFree; ++I)
					{
						if (const TArray<FVector3f>* In = Taken.Find(Cell + FIntVector(I % 3 - 1, I / 3 % 3 - 1, I / 9 - 1)))
						{
							for (const FVector3f& O : *In)
							{
								bFree &= FVector3f::DistSquared(O, C.At) > FMath::Square(Apart[Kind]);
							}
						}
					}
					if (!bFree)
					{
						continue;
					}
					Taken.FindOrAdd(Cell).Add(C.At);
					C.Root = {0, T, W};
					C.Up = Blend<FVector3f>(Facing, T, W).GetSafeNormal();
					C.Chance = Chance.FRand();
					// Which way it lies, on the map: a beard down and a little back, a moustache out and down, a brow along itself.
					const float Side = Q.X > 0.5f ? 1.f : -1.f, Aside = FMath::Abs(Q.X - 0.5f);
					FVector2f On;
					if (Kind == 0)
					{
						On = FVector2f(Side * (0.25f - Aside * 0.9f) + Chance.FRandRange(-0.35f, 0.35f), 1.f);
						C.Length = HairWish.BeardLength * Chance.FRandRange(0.7f, 1.25f) * FMath::Lerp(0.45f, 1.f, There(Q)) * FMath::GetMappedRangeValueClamped(FVector2f(0.45f, 0.72f), FVector2f(0.4f, 1.f), Q.Y);
						C.Wide = Chance.FRandRange(0.26f, 0.42f);
						C.Lift = Chance.FRandRange(0.35f, 0.75f);
						C.Column = Chance.RandRange(0, 5);
					}
					else if (Kind == 1)
					{
						On = FVector2f(Side * FMath::GetMappedRangeValueClamped(FVector2f(0.f, 0.10f), FVector2f(0.25f, 0.9f), Aside) + Chance.FRandRange(-0.2f, 0.2f), Aside > 0.1f ? 1.4f : 0.8f);
						C.Length = HairWish.MoustacheLength * Chance.FRandRange(0.75f, 1.15f);
						C.Wide = Chance.FRandRange(0.2f, 0.32f);
						C.Lift = Chance.FRandRange(0.3f, 0.5f);
						C.Column = Chance.RandRange(0, 5);
					}
					else if (Kind == 3)
					{
						C.Length = Chance.FRandRange(0.5f, 0.85f);
						C.Wide = Chance.FRandRange(0.34f, 0.5f);
						C.Lift = Chance.FRandRange(0.12f, 0.35f);
						C.Column = Chance.RandRange(0, 5);
					}
					else
					{
						// (Up at the nose's end, over along the arch, down at the tail.)
						const float Along = FMath::GetMappedRangeValueClamped(FVector2f(0.04f, 0.23f), FVector2f(0.f, 1.f), Aside);
						On = FVector2f(Side * FMath::Lerp(0.55f, 1.f, FMath::SmoothStep(0.f, 0.25f, Along)), FMath::Lerp(-0.95f, 0.5f, FMath::Pow(Along, 0.6f)) + Chance.FRandRange(-0.2f, 0.2f));
						C.Length = FMath::Lerp(0.75f, 0.5f, Along) * Chance.FRandRange(0.75f, 1.15f);
						C.Wide = Chance.FRandRange(0.13f, 0.2f);
						C.Lift = Chance.FRandRange(0.12f, 0.3f);
						C.Column = Chance.RandRange(6, 7);
					}
					C.Slot = Kind < 2 ? Beard : Hair;
					C.Bend = Chance.FRandRange(-0.25f, 0.25f);
					// The map's way on the face.
					const FVector2f D1 = UV[1] - UV[0], D2 = UV[2] - UV[0];
					const float Det = D1.X * D2.Y - D1.Y * D2.X;
					if (FMath::Abs(Det) < 1e-12f)
					{
						continue;
					}
					const FVector3f Du = (E1 * D2.Y - E2 * D1.Y) / Det, Dv = (E2 * D1.X - E1 * D2.X) / Det;
					// (Cropped hair lies down and back on the head itself, whatever way the map goes there.)
					C.Way = Kind == 3 ? FVector3f(Chance.FRandRange(-0.2f, 0.2f), -0.55f, -1.f) : Du.GetSafeNormal() * On.X + Dv.GetSafeNormal() * On.Y;
					C.Way = (C.Way - C.Up * FVector3f::DotProduct(C.Way, C.Up)).GetSafeNormal();
					Cards.Add(C);
				}
			}
		}
		// (By chance: a lower level of detail takes the first of them.)
		for (int32 K = Cards.Num() - 1; K > 0; --K)
		{
			Cards.Swap(K, Chance.RandRange(0, K));
		}
	}

	// How far back in the mouth a tooth is, as light: the front ones have it all.
	float Front = -FLT_MAX;
	for (int32 M = 1; M < Rest.Num(); ++M)
	{
		for (int32 K = 0; Dna->GetMeshName(M).StartsWith(TEXT("teeth")) && K < Rest[M].At.Num(); ++K)
		{
			Front = FMath::Max(Front, Rest[M].At[K].Y);
		}
	}

	// The levels of detail.
	TArray<TUniquePtr<FNearest>> Find;
	for (int32 M = 0; M < Rest.Num(); ++M)
	{
		Find.Add(MakeUnique<FNearest>(Rest[M].At, Rest[M].Faces));
	}
	TArray<FMeshDescription> Levels;
	for (int32 L = 0; L < UE_ARRAY_COUNT(RigLod); ++L)
	{
		FBuild B;
		B.Moves.SetNum(MoveNames.Num());
		for (const uint16 M : Dna->GetMeshIndicesForLOD(RigLod[L]))
		{
			const FString Name = Dna->GetMeshName(M);
			const int32 Slot = SlotOf(Name);
			// The mesh of the first level that this one is a coarser copy of.
			int32 Fine = INDEX_NONE;
			for (int32 K = 0; K < Rest.Num(); ++K)
			{
				Fine = Dna->GetMeshName(K).Left(6) == Name.Left(6) ? K : Fine;
			}
			// (The eye's shade is glass over it, for a near look alone; teeth and lashes are not seen from afar.)
			if (Slot == INDEX_NONE || Fine == INDEX_NONE || (Slot == Shade && L > 0) || ((Slot == Teeth || Slot == Lash) && L > 2))
			{
				continue;
			}
			const FSkin S = ReadDna(*Dna, M);
			const int32 First = B.At.Num();
			TArray<FOn> On;
			On.SetNum(S.At.Num());
			ParallelFor(S.At.Num(), [&](int32 K)
			{
				int32 F;
				if (Find[Fine]->Find(S.At[K], 4.f, F, On[K].Share))
				{
					On[K].Mesh = Fine;
					On[K].Face = Rest[Fine].Faces[F];
				}
			});
			for (int32 K = 0; K < S.At.Num(); ++K)
			{
				B.At.Add(Place(S.At[K]) + (On[K].Mesh == INDEX_NONE ? FVector3f::ZeroVector : Blend<FVector3f>(Off[Fine], On[K].Face, On[K].Share)));
				for (int32 V = 0; V < MoveNames.Num(); ++V)
				{
					B.Moves[V].Add(On[K].Mesh == INDEX_NONE ? FVector3f::ZeroVector : Blend<FVector3f>(Deltas[Fine][V], On[K].Face, On[K].Share));
				}
				TStaticArray<float, BoneCount> W = WeightsOf(M, K);
				if (Slot == Eye)
				{
					W = TStaticArray<float, BoneCount>(InPlace, 0.f);
					W[Name.StartsWith(TEXT("eyeLeft")) ? EyeL : EyeR] = 1.f;
				}
				B.Weights.Add(W);
				B.Facing.Add(FVector3f::ZeroVector);
				float Told = 1.f;
				if (Slot == Shade)
				{
					// The lids' shadow: deep where they meet the eye, and further down from the upper one.
					int32 F;
					FVector3f Share;
					const float Far = Find[0]->Find(S.At[K], 1.2f, F, Share) ? FVector3f::Dist(S.At[K], Blend<FVector3f>(Rest[0].At, Rest[0].Faces[F], Share)) : 1.2f;
					const bool bUpper = Far < 1.2f && Blend<FVector3f>(Rest[0].At, Rest[0].Faces[F], Share).Z > S.At[K].Z;
					Told = FMath::Pow(FMath::Clamp(1.f - Far / (bUpper ? 0.42f : 0.2f), 0.f, 1.f), 1.3f) * (bUpper ? 1.f : 0.75f);
				}
				else if (Slot == Teeth)
				{
					Told = FMath::SmoothStep(Front - 2.8f, Front - 0.4f, S.At[K].Y);
				}
				B.Colour.Add(FVector4f(Told, 1.f, 1.f, 1.f));
			}
			for (int32 F = 0; F < S.Faces.Num(); ++F)
			{
				const FIntVector3 T(S.Faces[F].X + First, S.Faces[F].Y + First, S.Faces[F].Z + First);
				// Nothing that is well inside the collar.
				const float Low = FMath::Max3(B.At[T.X].Z, B.At[T.Y].Z, B.At[T.Z].Z);
				if (Slot == Skin && Low < Places[NeckLow].GetLocation().Z - 1.5f)
				{
					continue;
				}
				B.Faces.Add(T);
				B.Slot.Add(Slot);
				for (int32 I = 0; I < 3; ++I)
				{
					// (The flesh in the eye's corner has the gums' colour.)
					B.UV.Add(Name.StartsWith(TEXT("cartilage")) ? FVector2f(0.45f, 0.36f) : S.UV[F * 3 + I]);
				}
			}
		}
		const int32 Many = FMath::RoundToInt32(Cards.Num() * HairShare[L]);
		for (int32 K = 0; K < Many; ++K)
		{
			const FCard& C = Cards[K];
			Lay(B, C, 1.f / FMath::Sqrt(HairShare[L]), L == 0 ? 3 : L == 1 ? 2 : 1, [&](int32 V) { return Blend<FVector3f>(Deltas[0][V], C.Root.Face, C.Root.Share); }, MoveNames.Num());
		}
		UE_LOG(LogWowHead, Display, TEXT("%s, level %d: %d vertices, %d faces, %d hair cards"), *Path, L, B.At.Num(), B.Faces.Num(), Many);
		Levels.Add(Written(B, MoveNames));
	}

	// The mesh itself, afresh, and the bones it shares with the soldier.
	FReferenceSkeleton Bone;
	{
		FReferenceSkeletonModifier Change(Bone, nullptr);
		for (int32 B = 0; B < BoneCount; ++B)
		{
			const int32 Parent = B == 0 ? INDEX_NONE : B >= EyeL ? static_cast<int32>(Skull) : B - 1;
			Change.Add(FMeshBoneInfo(Bones[B], Bones[B], Parent), Parent == INDEX_NONE ? Places[B] : Places[B].GetRelativeTransform(Places[Parent]));
		}
	}
	TArray<FSkeletalMaterial> Looks;
	for (const FName& S : Slots)
	{
		UMaterialInterface* const* M = Materials.Find(S);
		Looks.Add(FSkeletalMaterial(M ? *M : nullptr, S, S));
	}
	return Made(Path, Levels, Bone, Looks, SkeletonPath, LodSize);
}

USkeletalMesh* WowFace::Made(const FString& Path, const TArray<FMeshDescription>& Levels, const FReferenceSkeleton& Bone, const TArray<FSkeletalMaterial>& Looks,
	const FString& SkeletonPath, TConstArrayView<float> Sizes)
{
	UPackage* Package = CreatePackage(*Path);
	// (The one made before is let in first: saving would bring it back over the new.)
	Package->FullyLoad();
	const FString Name = FPackageName::GetLongPackageAssetName(Path);
	if (UObject* Old = StaticFindObject(UObject::StaticClass(), Package, *Name))
	{
		Old->Rename(nullptr, GetTransientPackage(), REN_DontCreateRedirectors);
	}
	USkeletalMesh* Mesh = NewObject<USkeletalMesh>(Package, *Name, RF_Public | RF_Standalone);
	TArray<const FMeshDescription*> All;
	for (const FMeshDescription& D : Levels)
	{
		All.Add(&D);
	}
	Mesh->SetHasVertexColors(true);
	FStaticToSkeletalMeshConverter::FInitializationParams Params;
	Params.Materials = Looks;
	if (!FStaticToSkeletalMeshConverter::InitializeSkeletalMeshFromMeshDescriptions(Mesh, All, Bone, Params))
	{
		return nullptr;
	}
	USkeleton* Skeleton = LoadObject<USkeleton>(nullptr, *SkeletonPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	if (!Skeleton)
	{
		UPackage* In = CreatePackage(*SkeletonPath);
		Skeleton = NewObject<USkeleton>(In, *FPackageName::GetLongPackageAssetName(SkeletonPath), RF_Public | RF_Standalone);
		FAssetRegistryModule::AssetCreated(Skeleton);
	}
	Skeleton->MergeAllBonesToBoneTree(Mesh);
	Skeleton->MarkPackageDirty();
	Mesh->SetSkeleton(Skeleton);
	for (int32 L = 0; L < Mesh->GetLODNum() && L < Sizes.Num(); ++L)
	{
		Mesh->GetLODInfo(L)->ScreenSize = Sizes[L];
	}
	Mesh->SetHasVertexColors(true);
	Mesh->PostEditChange();
	FAssetRegistryModule::AssetCreated(Mesh);
	Mesh->MarkPackageDirty();
	UE_LOG(LogWowHead, Display, TEXT("%s: %d morph targets, %d levels, colours %d"), *Path, Mesh->GetMorphTargets().Num(), Mesh->GetLODNum(), Mesh->GetHasVertexColors() ? 1 : 0);
	return Mesh;
}

USkeletalMesh* UWowFaceLibrary::MakeBare(USkeletalMesh* Body, const FString& Path, FName HeadSlot)
{
	if (!Body)
	{
		return nullptr;
	}
	UPackage* Package = CreatePackage(*Path);
	Package->FullyLoad();
	const FString Name = FPackageName::GetLongPackageAssetName(Path);
	if (UObject* Old = StaticFindObject(UObject::StaticClass(), Package, *Name))
	{
		Old->Rename(nullptr, GetTransientPackage(), REN_DontCreateRedirectors);
	}
	USkeletalMesh* Mesh = DuplicateObject<USkeletalMesh>(Body, Package, *Name);
	Mesh->SetFlags(RF_Public | RF_Standalone);
	for (int32 L = 0; L < Mesh->GetLODNum(); ++L)
	{
		FMeshDescription* D = Mesh->HasMeshDescription(L) ? Mesh->GetMeshDescription(L) : nullptr;
		if (!D)
		{
			continue;   // (made from the first one)
		}
		Mesh->ModifyMeshDescription(L);
		FSkeletalMeshAttributes A(*D);
		const auto At = A.GetVertexPositions();
		const auto Names = A.GetPolygonGroupMaterialSlotNames();
		// Loose pieces: what hangs together by its corners' places (a seam of the map parts vertices, not the piece).
		TMap<FIntVector, int32> Spot;
		TArray<int32> Root;
		const auto Top = [&Root](int32 K)
		{
			while (Root[K] != K)
			{
				K = Root[K] = Root[Root[K]];
			}
			return K;
		};
		TMap<int32, int32> Of;
		for (const FVertexID V : D->Vertices().GetElementIDs())
		{
			const FVector3f P = At[V] * 50.f;
			int32& K = Spot.FindOrAdd(FIntVector(FMath::RoundToInt32(P.X), FMath::RoundToInt32(P.Y), FMath::RoundToInt32(P.Z)), INDEX_NONE);
			if (K == INDEX_NONE)
			{
				K = Root.Add(Root.Num());
			}
			Of.Add(V.GetValue(), K);
		}
		for (const FTriangleID T : D->Triangles().GetElementIDs())
		{
			const TArrayView<const FVertexID> C = D->GetTriangleVertices(T);
			Root[Top(Of[C[0].GetValue()])] = Top(Of[C[1].GetValue()]);
			Root[Top(Of[C[1].GetValue()])] = Top(Of[C[2].GetValue()]);
		}
		TMap<int32, FBox3f> Boxes;
		TMap<int32, int32> Count;
		for (const FTriangleID T : D->Triangles().GetElementIDs())
		{
			for (const FVertexID V : D->GetTriangleVertices(T))
			{
				Boxes.FindOrAdd(Top(Of[V.GetValue()]), FBox3f(ForceInit)) += At[V];
			}
			++Count.FindOrAdd(Top(Of[D->GetTriangleVertices(T)[0].GetValue()]));
		}
		// The glasses: before the eyes, as wide as the face, and thin.
		TSet<int32> Glasses;
		for (const TPair<int32, FBox3f>& B : Boxes)
		{
			const FVector3f Is = B.Value.GetSize();
			const bool bWorn = B.Value.Max.Y > 10.f && Is.X > 11.f && B.Value.Min.Z > 158.f && B.Value.Max.Z < 176.f;
			if (bWorn)
			{
				Glasses.Add(B.Key);
			}
			if (L == 0 && (bWorn || (B.Value.Max.Y > 4.f && B.Value.Max.Z > 150.f && Count[B.Key] > 8)))
			{
				UE_LOG(LogWowHead, Display, TEXT("piece: %d faces, %s to %s%s"), Count[B.Key], *B.Value.Min.ToString(), *B.Value.Max.ToString(), bWorn ? TEXT(" (glasses: off)") : TEXT(""));
			}
		}
		TArray<FTriangleID> Off;
		for (const FTriangleID T : D->Triangles().GetElementIDs())
		{
			if (Names[D->GetTrianglePolygonGroup(T)] == HeadSlot || Glasses.Contains(Top(Of[D->GetTriangleVertices(T)[0].GetValue()])))
			{
				Off.Add(T);
			}
		}
		D->DeleteTriangles(Off);
		FElementIDRemappings Moved;
		D->Compact(Moved);
		Mesh->CommitMeshDescription(L);
		UE_LOG(LogWowHead, Display, TEXT("%s, level %d: %d faces taken off, %d left"), *Path, L, Off.Num(), D->Triangles().Num());
	}
	Mesh->PostEditChange();
	FAssetRegistryModule::AssetCreated(Mesh);
	Mesh->MarkPackageDirty();
	return Mesh;
}
