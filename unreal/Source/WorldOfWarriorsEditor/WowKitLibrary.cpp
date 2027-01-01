#include "WowKitLibrary.h"

#include "AssetRegistry/AssetRegistryModule.h"
#include "DistanceFieldAtlas.h"
#include "Engine/StaticMesh.h"
#include "Misc/FileHelper.h"
#include "PhysicsEngine/BodySetup.h"
#include "StaticMeshAttributes.h"
#include "StaticMeshCompiler.h"
#include "WowSections.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowKit, Log, All);

namespace
{
	// A corner as forge.h writes it.
	struct FCorner
	{
		FVector3f At, Normal, Colour;
		float Shade;
		FVector2f Uv;
		float Rough, Metal, Weave, Edge;
	};
	static_assert(sizeof(FCorner) == 64, "the .kit file's corner");

	// The maker's metres, Y up, in Unreal's: the thing itself the same, not its mirror image.
	FVector3f Turned(const FVector3f& V) { return FVector3f(V.X, V.Z, V.Y); }
}

UStaticMesh* UWowKitLibrary::MakeMesh(const FString& File, const FString& Package, const FString& Name, UMaterialInterface* Material, bool bNanite)
{
	TArray<uint8> Bytes;
	int32 Head[3] = {0, 0, 0};
	if (!FFileHelper::LoadFileToArray(Bytes, *File) || Bytes.Num() < 12)
	{
		return nullptr;
	}
	FMemory::Memcpy(Head, Bytes.GetData(), 12);
	const int64 Corners = Head[1], Faces = Head[2];
	if (Head[0] != 0x54494B57 || Corners <= 0 || Faces <= 0 || Bytes.Num() != 12 + Corners * 64 + Faces * 12)
	{
		UE_LOG(LogWowKit, Error, TEXT("%s is not a whole .kit file"), *File);
		return nullptr;
	}
	const FCorner* C = reinterpret_cast<const FCorner*>(Bytes.GetData() + 12);
	const int32* T = reinterpret_cast<const int32*>(Bytes.GetData() + 12 + Corners * 64);

	UPackage* P = CreatePackage(*(Package / Name));
	P->FullyLoad();
	UStaticMesh* M = FindObject<UStaticMesh>(P, *Name);
	if (!M)
	{
		M = NewObject<UStaticMesh>(P, *Name, RF_Public | RF_Standalone);
		FAssetRegistryModule::AssetCreated(M);
	}
	else
	{
		// Made before: what still works on the old one, on other threads, ends first.
		FStaticMeshCompilingManager::Get().FinishCompilation({M});
		if (GDistanceFieldAsyncQueue)
		{
			GDistanceFieldAsyncQueue->BlockUntilBuildComplete(M, false);
		}
	}
	M->SetNumSourceModels(0);
	M->GetStaticMaterials().Reset();
	M->GetStaticMaterials().Add(FStaticMaterial(Material, TEXT("Kit"), TEXT("Kit")));

	FMeshDescription D;
	FStaticMeshAttributes A(D);
	A.Register();
	TVertexAttributesRef<FVector3f> Pos = A.GetVertexPositions();
	TVertexInstanceAttributesRef<FVector3f> Nor = A.GetVertexInstanceNormals();
	TVertexInstanceAttributesRef<FVector2f> Uvs = A.GetVertexInstanceUVs();
	TVertexInstanceAttributesRef<FVector4f> Col = A.GetVertexInstanceColors();
	Uvs.SetNumChannels(3);
	const FPolygonGroupID Group = D.CreatePolygonGroup();
	A.GetPolygonGroupMaterialSlotNames()[Group] = TEXT("Kit");
	TArray<FVertexInstanceID> Ids;
	Ids.Reserve(Corners);
	for (int64 K = 0; K < Corners; ++K)
	{
		const FVertexID V = D.CreateVertex();
		Pos[V] = Turned(C[K].At) * 100.f;
		const FVertexInstanceID I = D.CreateVertexInstance(V);
		Nor[I] = Turned(C[K].Normal).GetSafeNormal();
		Uvs.Set(I, 0, C[K].Uv);
		Uvs.Set(I, 1, FVector2f(C[K].Rough, C[K].Metal));
		Uvs.Set(I, 2, FVector2f(C[K].Weave, C[K].Edge));
		// (The build keeps it as sRGB, which spares the dark ones: the material turns it back.)
		Col[I] = FVector4f(C[K].Colour.X, C[K].Colour.Y, C[K].Colour.Z, C[K].Shade);
		Ids.Add(I);
	}
	for (int64 K = 0; K < Faces; ++K)
	{
		int32 F[3] = {T[K * 3], T[K * 3 + 1], T[K * 3 + 2]};
		if (!Ids.IsValidIndex(F[0]) || !Ids.IsValidIndex(F[1]) || !Ids.IsValidIndex(F[2]))
		{
			continue;
		}
		const FVector3f P0 = Pos[D.GetVertexInstanceVertex(Ids[F[0]])], P1 = Pos[D.GetVertexInstanceVertex(Ids[F[1]])], P2 = Pos[D.GetVertexInstanceVertex(Ids[F[2]])];
		const FVector3f Face = FVector3f::CrossProduct(P2 - P0, P1 - P0);
		if (Face.SizeSquared() < 1e-14f)
		{
			continue;
		}
		if (FVector3f::DotProduct(Face, Nor[Ids[F[0]]] + Nor[Ids[F[1]]] + Nor[Ids[F[2]]]) < 0.f)
		{
			Swap(F[1], F[2]);
		}
		D.CreateTriangle(Group, {Ids[F[0]], Ids[F[1]], Ids[F[2]]});
	}

	FStaticMeshSourceModel& Source = M->AddSourceModel();
	Source.BuildSettings.bRecomputeNormals = false;
	Source.BuildSettings.bRecomputeTangents = true;
	Source.BuildSettings.bUseMikkTSpace = false;
	// (Its smallest faces are a tenth of a millimetre: none of them is nothing.)
	Source.BuildSettings.bRemoveDegenerates = false;
	Source.BuildSettings.bUseFullPrecisionUVs = false;
	Source.BuildSettings.bGenerateLightmapUVs = false;
	*M->CreateMeshDescription(0) = MoveTemp(D);
	M->CommitMeshDescription(0);
	WowTellSections(M);
	FMeshNaniteSettings Nanite = M->GetNaniteSettings();
	Nanite.bEnabled = bNanite;
	// (Threads and stitches: to a tenth of a millimetre.)
	Nanite.PositionPrecision = 7;
	M->SetNaniteSettings(Nanite);
	M->SetLightingGuid();
	M->CreateBodySetup();
	M->GetBodySetup()->CollisionTraceFlag = CTF_UseDefault;
	M->GetBodySetup()->AggGeom.EmptyElements();
	M->bSupportRayTracing = false;
	M->bGenerateMeshDistanceField = false;
	M->PostEditChange();
	M->MarkPackageDirty();
	return M;
}
