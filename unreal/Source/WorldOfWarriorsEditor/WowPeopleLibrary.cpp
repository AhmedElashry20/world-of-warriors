#include "WowPeopleLibrary.h"

#include "AssetRegistry/AssetRegistryModule.h"
#include "Engine/StaticMesh.h"
#include "Engine/Texture2D.h"
#include "HAL/FileManager.h"
#include "Materials/MaterialInterface.h"
#include "Misc/PackageName.h"
#include "PhysicsEngine/BodySetup.h"
#include "StaticMeshAttributes.h"
#include "UObject/Package.h"
#include "UObject/SavePackage.h"
#include "World/WowPeopleSet.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowPeople, Log, All);

namespace
{
	// As Tools/people/tailor.cpp writes it.
	class FTailored
	{
	public:
		explicit FTailored(const FString& Path) : Ar(IFileManager::Get().CreateFileReader(*Path)) {}
		bool Good() const { return Ar.IsValid() && !Ar->IsError(); }
		int32 Int()
		{
			int32 V = 0;
			*Ar << V;
			return V;
		}
		float Float()
		{
			float V = 0.f;
			*Ar << V;
			return V;
		}
		FString Text()
		{
			TArray<ANSICHAR> C;
			C.SetNumZeroed(FMath::Clamp(Int(), 0, 256) + 1);
			Ar->Serialize(C.GetData(), C.Num() - 1);
			return FString(ANSI_TO_TCHAR(C.GetData()));
		}

	private:
		TUniquePtr<FArchive> Ar;
	};

	constexpr int32 MotionWidth = 2048;
	constexpr int32 FrameTexels = 256;      // (room for 128 bones, two texels each)
	enum { SlotHead, SlotBody, SlotHair, SlotCloth, SlotThing, SlotStrand, Slots };
	const TCHAR* const SlotNames[] = {TEXT("head"), TEXT("body"), TEXT("hair"), TEXT("cloth"), TEXT("thing"), TEXT("strand")};

	template <typename T>
	T* Fresh(const FString& Package, const FString& Name)
	{
		const FString Path = Package / Name;
		if (T* Old = LoadObject<T>(nullptr, *(Path + TEXT(".") + Name), nullptr, LOAD_NoWarn | LOAD_Quiet))
		{
			return Old;
		}
		UPackage* P = CreatePackage(*Path);
		P->FullyLoad();
		T* Out = NewObject<T>(P, *Name, RF_Public | RF_Standalone);
		FAssetRegistryModule::AssetCreated(Out);
		return Out;
	}

	bool Save(UObject* Asset)
	{
		UPackage* P = Asset->GetPackage();
		P->MarkPackageDirty();
		FSavePackageArgs Args;
		Args.TopLevelFlags = RF_Public | RF_Standalone;
		return UPackage::SavePackage(P, Asset, *FPackageName::LongPackageNameToFilename(P->GetName(), FPackageName::GetAssetPackageExtension()), Args);
	}

	bool ReadClips(FTailored& In, TArray<FWowPeopleClip>& Clips, int32& Bones, int32& Frames)
	{
		if (!In.Good() || In.Text() != TEXT("WOWP1"))
		{
			UE_LOG(LogWowPeople, Error, TEXT("people.bin is not there, or not the tailor's"));
			return false;
		}
		const int32 N = In.Int();
		for (int32 I = 0; I < N; ++I)
		{
			FWowPeopleClip& C = Clips.AddDefaulted_GetRef();
			C.Name = FName(*In.Text());
			C.bFemale = In.Int() != 0;
			C.First = In.Int();
			C.Count = In.Int();
			C.Seconds = In.Float();
			C.Pace = In.Float() * 100.f;
		}
		Bones = In.Int();
		Frames = In.Int();
		return Bones > 0 && Bones * 2 <= FrameTexels && Frames > 0;
	}
}

UTexture2D* UWowPeopleLibrary::ImportMotion(const FString& File, const FString& Package)
{
	FTailored In(File);
	TArray<FWowPeopleClip> Clips;
	int32 Bones = 0, Frames = 0;
	if (!ReadClips(In, Clips, Bones, Frames))
	{
		return nullptr;
	}
	const int32 PerRow = MotionWidth / FrameTexels, High = FMath::RoundUpToPowerOfTwo(FMath::DivideAndRoundUp(Frames, PerRow));
	TArray<FVector4f> Texels;
	Texels.SetNumZeroed(MotionWidth * High);
	for (int32 F = 0; F < Frames; ++F)
	{
		for (int32 B = 0; B < Bones; ++B)
		{
			FVector4f* At = &Texels[F * FrameTexels + B * 2];
			for (int32 K = 0; K < 7; ++K)
			{
				At[K / 4][K % 4] = In.Float();
			}
		}
	}
	UTexture2D* T = Fresh<UTexture2D>(Package, TEXT("T_PeopleMotion"));
	T->PreEditChange(nullptr);
	T->Source.Init(MotionWidth, High, 1, 1, TSF_RGBA32F, reinterpret_cast<const uint8*>(Texels.GetData()));
	T->SRGB = false;
	T->CompressionSettings = TC_HDR_F32;
	T->CompressionNone = true;
	T->MipGenSettings = TMGS_NoMipmaps;
	T->Filter = TF_Nearest;
	T->AddressX = T->AddressY = TA_Clamp;
	T->NeverStream = true;
	T->LODGroup = TEXTUREGROUP_16BitData;
	T->PostEditChange();
	Save(T);
	UE_LOG(LogWowPeople, Display, TEXT("%d clips, %d frames of %d bones: %d x %d"), Clips.Num(), Frames, Bones, MotionWidth, High);
	return T;
}

FString UWowPeopleLibrary::ImportPieces(const FString& File, const FString& Package, const TMap<FName, UMaterialInterface*>& Materials)
{
	FTailored In(File);
	UWowPeopleSet* Set = Fresh<UWowPeopleSet>(Package, TEXT("WowPeopleSet"));
	Set->Clips.Reset();
	Set->Pieces.Reset();
	int32 Bones = 0, Frames = 0;
	if (!ReadClips(In, Set->Clips, Bones, Frames))
	{
		return FString();
	}
	for (int32 I = 0; I < Bones * Frames * 7; ++I)
	{
		In.Float();
	}
	const int32 Pieces = In.Int();
	int64 Triangles = 0;
	for (int32 Piece = 0; Piece < Pieces && In.Good(); ++Piece)
	{
		const FString Name = In.Text(), Avatar = In.Text();
		In.Text();      // (the clip a thing is carried in: the game's rules know it)
		const bool bFemale = In.Int() != 0;
		const FString Full = (bFemale ? TEXT("f_") : TEXT("m_")) + Name;
		UStaticMesh* M = Fresh<UStaticMesh>(Package / TEXT("Pieces"), TEXT("SM_") + Full);
		M->PreEditChange(nullptr);
		M->SetNumSourceModels(0);
		M->GetStaticMaterials().Reset();
		int32 SlotAt[Slots];
		for (int32& S : SlotAt)
		{
			S = INDEX_NONE;
		}
		const int32 Levels = In.Int();
		for (int32 L = 0; L < Levels; ++L)
		{
			FMeshDescription D;
			FStaticMeshAttributes A(D);
			A.Register();
			TVertexAttributesRef<FVector3f> Position = A.GetVertexPositions();
			TVertexInstanceAttributesRef<FVector3f> Normal = A.GetVertexInstanceNormals();
			TVertexInstanceAttributesRef<FVector2f> Uv = A.GetVertexInstanceUVs();
			TVertexInstanceAttributesRef<FVector4f> Colour = A.GetVertexInstanceColors();
			TPolygonGroupAttributesRef<FName> SlotName = A.GetPolygonGroupMaterialSlotNames();
			Uv.SetNumChannels(6);
			const int32 Vertices = In.Int();
			TArray<FVertexInstanceID> Corner;
			for (int32 V = 0; V < Vertices; ++V)
			{
				const FVertexID Id = D.CreateVertex();
				const FVertexInstanceID C = D.CreateVertexInstance(Id);
				Corner.Add(C);
				float Q[10];
				for (float& X : Q)
				{
					X = In.Float();
				}
				Position[Id] = FVector3f(Q[0], Q[1], Q[2]);
				Normal[C] = FVector3f(Q[3], Q[4], Q[5]);
				Uv.Set(C, 0, FVector2f(Q[6], Q[7]));
				Uv.Set(C, 1, FVector2f(Q[8], Q[9]));
				const float B0 = static_cast<float>(In.Int()), B1 = static_cast<float>(In.Int()), B2 = static_cast<float>(In.Int()), B3 = static_cast<float>(In.Int());
				const float W0 = In.Float(), W1 = In.Float(), W2 = In.Float(), W3 = In.Float();
				Uv.Set(C, 2, FVector2f(B0, B1));
				Uv.Set(C, 3, FVector2f(B2, B3));
				Uv.Set(C, 4, FVector2f(W0, W1));
				Uv.Set(C, 5, FVector2f(W2, W3));
				// (The mesh builder will bend these as colours are bent: bent the other way first, the
				// material reads the plain numbers.)
				FVector4f Rgba;
				for (int32 K = 0; K < 4; ++K)
				{
					const float X = FMath::Clamp(In.Float(), 0.f, 1.f);
					Rgba[K] = K < 3 ? FLinearColor(FColor(static_cast<uint8>(FMath::RoundToInt32(X * 255.f)), 0, 0)).R : X;
				}
				Colour[C] = Rgba;
			}
			TMap<int32, FPolygonGroupID> Groups;
			const int32 Faces = In.Int();
			for (int32 T = 0; T < Faces; ++T)
			{
				const int32 I0 = In.Int(), I1 = In.Int(), I2 = In.Int(), Slot = FMath::Clamp(In.Int(), 0, Slots - 1);
				if (!Groups.Contains(Slot))
				{
					const FPolygonGroupID G = D.CreatePolygonGroup();
					SlotName[G] = SlotNames[Slot];
					Groups.Add(Slot, G);
					if (SlotAt[Slot] == INDEX_NONE)
					{
						const FName Key = Slot >= SlotCloth ? FName(SlotNames[Slot]) : FName(*FString::Printf(TEXT("%s_%s"), SlotNames[Slot], *Avatar));
						UMaterialInterface* const* Mine = Materials.Find(Key);
						if (!Mine)
						{
							UE_LOG(LogWowPeople, Error, TEXT("%s: no material %s"), *Full, *Key.ToString());
						}
						SlotAt[Slot] = M->GetStaticMaterials().Add(FStaticMaterial(Mine ? *Mine : nullptr, SlotNames[Slot], SlotNames[Slot]));
					}
				}
				// (The tailor turns his triangles the other way round from the engine.)
				D.CreateTriangle(Groups[Slot], {Corner[I0], Corner[I2], Corner[I1]});
			}
			Triangles += L == 0 ? Faces : 0;
			FStaticMeshSourceModel& Source = M->AddSourceModel();
			Source.BuildSettings.bRecomputeNormals = false;
			Source.BuildSettings.bRecomputeTangents = true;
			Source.BuildSettings.bUseMikkTSpace = false;
			Source.BuildSettings.bRemoveDegenerates = false;
			Source.BuildSettings.bUseFullPrecisionUVs = false;
			Source.BuildSettings.bGenerateLightmapUVs = false;
			Source.BuildSettings.DistanceFieldResolutionScale = 0.f;
			// (By how far off: 6, 14 and 34 metres at the game's usual angle, a man's own size.)
			static const float Size[] = {1.f, 0.35f, 0.150f, 0.062f};
			Source.ScreenSize.Default = Size[FMath::Min(L, 3)];
			*M->CreateMeshDescription(L) = MoveTemp(D);
			M->CommitMeshDescription(L);
			FMeshSectionInfoMap& Info = M->GetSectionInfoMap();
			int32 Section = 0;
			for (const TPair<int32, FPolygonGroupID>& G : Groups)
			{
				Info.Set(L, Section++, FMeshSectionInfo(SlotAt[G.Key]));
			}
		}
		M->bAutoComputeLODScreenSize = false;
		FMeshNaniteSettings Nanite = M->GetNaniteSettings();
		Nanite.bEnabled = false;
		M->SetNaniteSettings(Nanite);
		M->bGenerateMeshDistanceField = false;
		M->CreateBodySetup();
		M->GetBodySetup()->DefaultInstance.SetCollisionEnabled(ECollisionEnabled::NoCollision);
		M->GetBodySetup()->CollisionTraceFlag = CTF_UseSimpleAsComplex;
		M->SetPositiveBoundsExtension(FVector::ZeroVector);
		M->SetNegativeBoundsExtension(FVector::ZeroVector);
		M->Build(true);
		// Every piece takes the room of the whole man, whatever he does: they are seen, hidden and made
		// plainer together.
		const FBox Man(FVector(-75.0, -75.0, -5.0), FVector(75.0, 75.0, 205.0)), Own = M->GetBoundingBox();
		M->SetPositiveBoundsExtension((Man.Max - Own.Max).ComponentMax(FVector::ZeroVector));
		M->SetNegativeBoundsExtension((Own.Min - Man.Min).ComponentMax(FVector::ZeroVector));
		M->CalculateExtendedBounds();
		M->PostEditChange();
		Save(M);
		Set->Pieces.Add(FName(*Full), M);
	}
	Set->Motion = LoadObject<UTexture2D>(nullptr, *(Package / TEXT("T_PeopleMotion.T_PeopleMotion")));
	if (!In.Good() || Set->Pieces.Num() != Pieces)
	{
		return FString();
	}
	Save(Set);
	return FString::Printf(TEXT("%d pieces, %lld triangles, %d clips"), Set->Pieces.Num(), Triangles, Set->Clips.Num());
}

UStaticMesh* UWowPeopleLibrary::MakePigeon(const FString& Package, UMaterialInterface* Material)
{
	UStaticMesh* M = Fresh<UStaticMesh>(Package, TEXT("SM_Pigeon"));
	M->PreEditChange(nullptr);
	M->SetNumSourceModels(0);
	M->GetStaticMaterials().Reset();
	FMeshDescription D;
	FStaticMeshAttributes A(D);
	A.Register();
	TVertexAttributesRef<FVector3f> Position = A.GetVertexPositions();
	TVertexInstanceAttributesRef<FVector3f> Normal = A.GetVertexInstanceNormals();
	TVertexInstanceAttributesRef<FVector2f> Uv = A.GetVertexInstanceUVs();
	Uv.SetNumChannels(2);
	const FPolygonGroupID Group = D.CreatePolygonGroup();
	A.GetPolygonGroupMaterialSlotNames()[Group] = TEXT("bird");
	// (Written as the test bed has it: metres, y up, looking along -z.)
	const auto Corner = [&](const FVector3f& P, const FVector3f& N, const FVector2f& Part, const FVector2f& Shade) {
		const FVertexID V = D.CreateVertex();
		Position[V] = FVector3f(-P.Z, P.X, P.Y) * 100.f;
		const FVertexInstanceID C = D.CreateVertexInstance(V);
		Normal[C] = FVector3f(-N.Z, N.X, N.Y);
		Uv.Set(C, 0, Part);
		Uv.Set(C, 1, Shade);
		return C;
	};
	constexpr float Body = 0.f, Head = 0.25f, Feet = 0.5f, Wing = 0.75f;
	// Rings from the beak's root to the tail: z, y, half width, half height, part, forward, shade.
	static const float Rings[][7] = {
		{-0.170f, 0.196f, 0.006f, 0.006f, Head, 1.f, 0.15f}, {-0.140f, 0.202f, 0.021f, 0.023f, Head, 0.9f, 0.3f}, {-0.112f, 0.196f, 0.022f, 0.025f, Head, 0.7f, 0.3f},
		{-0.092f, 0.168f, 0.030f, 0.030f, Head, 0.35f, 0.42f}, {-0.060f, 0.134f, 0.050f, 0.045f, Body, 0.f, 0.5f}, {0.f, 0.116f, 0.058f, 0.052f, Body, 0.f, 0.62f},
		{0.060f, 0.104f, 0.042f, 0.038f, Body, 0.f, 0.7f}, {0.105f, 0.098f, 0.024f, 0.014f, Body, 0.f, 0.62f}, {0.180f, 0.090f, 0.046f, 0.004f, Body, 0.f, 0.25f}};
	constexpr int32 Round = 8;
	for (int32 I = 0; I + 1 < static_cast<int32>(UE_ARRAY_COUNT(Rings)); ++I)
	{
		for (int32 K = 0; K < Round; ++K)
		{
			FVertexInstanceID C[4];
			const int32 At[4][2] = {{I, K}, {I, K + 1}, {I + 1, K + 1}, {I + 1, K}};
			for (int32 Q = 0; Q < 4; ++Q)
			{
				const float* R = Rings[At[Q][0]];
				const float Turn = UE_TWO_PI * static_cast<float>(At[Q][1]) / Round, X = FMath::Cos(Turn), Y = FMath::Sin(Turn);
				C[Q] = Corner(FVector3f(X * R[2], R[1] + Y * R[3], R[0]), FVector3f(X, Y, 0.f), FVector2f(R[4], R[5]), FVector2f(R[6], 0.5f));
			}
			D.CreateTriangle(Group, {C[0], C[1], C[2]});
			D.CreateTriangle(Group, {C[0], C[2], C[3]});
		}
	}
	for (const float Side : {-1.f, 1.f})
	{
		// The wing: shoulder, wrist, tip, and the feathers behind; how far out, and the shade.
		const FVector3f W[] = {{0.035f * Side, 0.142f, -0.050f}, {0.150f * Side, 0.146f, -0.085f}, {0.330f * Side, 0.142f, -0.010f}, {0.185f * Side, 0.140f, 0.055f}, {0.035f * Side, 0.134f, 0.070f}};
		static const float Out[] = {0.f, 0.45f, 1.f, 0.55f, 0.f}, Dark[] = {0.55f, 0.6f, 0.2f, 0.35f, 0.45f};
		static const int32 Faces[][3] = {{0, 1, 4}, {1, 3, 4}, {1, 2, 3}};
		for (const int32 (&F)[3] : Faces)
		{
			FVertexInstanceID C[3];
			for (int32 K = 0; K < 3; ++K)
			{
				C[K] = Corner(W[F[K]], FVector3f(0.f, 1.f, 0.f), FVector2f(Wing, Out[F[K]]), FVector2f(Dark[F[K]], Side < 0.f ? 0.f : 1.f));
			}
			D.CreateTriangle(Group, {C[0], C[1], C[2]});
		}
		const FVector3f Leg[] = {{0.018f * Side - 0.004f, 0.07f, 0.f}, {0.018f * Side + 0.004f, 0.07f, 0.f}, {0.020f * Side, 0.f, -0.012f}};
		FVertexInstanceID C[3];
		for (int32 K = 0; K < 3; ++K)
		{
			C[K] = Corner(Leg[K], FVector3f(0.f, 0.f, -1.f), FVector2f(Feet, 0.f), FVector2f(0.f, 0.5f));
		}
		D.CreateTriangle(Group, {C[0], C[1], C[2]});
	}
	const int32 Slot = M->GetStaticMaterials().Add(FStaticMaterial(Material, TEXT("bird"), TEXT("bird")));
	FStaticMeshSourceModel& Source = M->AddSourceModel();
	Source.BuildSettings.bRecomputeNormals = false;
	Source.BuildSettings.bRecomputeTangents = true;
	Source.BuildSettings.bUseMikkTSpace = false;
	Source.BuildSettings.bGenerateLightmapUVs = false;
	Source.BuildSettings.DistanceFieldResolutionScale = 0.f;
	*M->CreateMeshDescription(0) = MoveTemp(D);
	M->CommitMeshDescription(0);
	M->GetSectionInfoMap().Set(0, 0, FMeshSectionInfo(Slot));
	FMeshNaniteSettings Nanite = M->GetNaniteSettings();
	Nanite.bEnabled = false;
	M->SetNaniteSettings(Nanite);
	M->bGenerateMeshDistanceField = false;
	M->CreateBodySetup();
	M->GetBodySetup()->DefaultInstance.SetCollisionEnabled(ECollisionEnabled::NoCollision);
	M->GetBodySetup()->CollisionTraceFlag = CTF_UseSimpleAsComplex;
	// (All the room its flight takes: up over the roofs, and round.)
	M->SetPositiveBoundsExtension(FVector(1500.0, 1500.0, 2900.0));
	M->SetNegativeBoundsExtension(FVector(1500.0, 1500.0, 10.0));
	M->Build(true);
	M->CalculateExtendedBounds();
	M->PostEditChange();
	Save(M);
	return M;
}
