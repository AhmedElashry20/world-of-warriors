#include "WowStreetLibrary.h"

#include "AssetRegistry/AssetRegistryModule.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "DistanceFieldAtlas.h"
#include "Dom/JsonObject.h"
#include "Editor.h"
#include "Engine/CollisionProfile.h"
#include "Engine/StaticMesh.h"
#include "Engine/Texture2DArray.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "FileHelpers.h"
#include "HAL/FileManager.h"
#include "ImageCore.h"
#include "ImageUtils.h"
#include "Materials/MaterialInterface.h"
#include "Misc/FileHelper.h"
#include "Misc/PackageName.h"
#include "PhysicalMaterials/PhysicalMaterial.h"
#include "PhysicsEngine/BodySetup.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "StaticMeshAttributes.h"
#include "StaticMeshCompiler.h"
#include "Physics/Experimental/PhysScene_Chaos.h"
#include "WowSections.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowStreets, Log, All);

namespace
{
	// A place and a direction from the rules' axes (Core/WowConvert.h, in floats).
	FVector3f StreetPlace(const FVector3f& P) { return FVector3f(-P.Z, P.X, P.Y) * 100.f; }
	FVector3f StreetTurn(const FVector3f& D) { return FVector3f(-D.Z, D.X, D.Y); }

	template <typename T>
	TArray<T> ReadFrom(FArchive& Ar, int64& At, int64 Count)
	{
		TArray<T> Out;
		const int64 Bytes = Count * static_cast<int64>(sizeof(T));
		if (Count > 0 && At >= 0 && At + Bytes <= Ar.TotalSize())
		{
			Out.SetNumUninitialized(Count);
			Ar.Seek(At);
			Ar.Serialize(Out.GetData(), Bytes);
		}
		At += Bytes;
		return Out;
	}

	UStaticMesh* StreetMesh(const FString& Package, const FString& Name)
	{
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
		return M;
	}
}

FString UWowStreetLibrary::MakeMeshes(const FString& File, const FString& Package, const TMap<FString, UMaterialInterface*>& Materials,
	const TMap<FString, UPhysicalMaterial*>& Surfaces, const TArray<FString>& Only)
{
	FString Text;
	TSharedPtr<FJsonObject> Kit;
	const TUniquePtr<FArchive> Bin(IFileManager::Get().CreateFileReader(*(File + TEXT(".bin"))));
	if (!Bin || !FFileHelper::LoadFileToString(Text, *(File + TEXT(".json"))) || !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Kit) || !Kit)
	{
		UE_LOG(LogWowStreets, Error, TEXT("No shapes in %s (Tools/make_streets.py writes them)"), *File);
		return FString();
	}
	TArray<UStaticMesh*> Built;
	int64 AllTriangles = 0;
	for (const TSharedPtr<FJsonValue>& V : Kit->GetArrayField(TEXT("meshes")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		const FString Name = O->GetStringField(TEXT("name"));
		if (Only.Num() && !Only.Contains(Name))
		{
			continue;
		}
		UStaticMesh* M = StreetMesh(Package, Name);
		FMeshDescription D;
		FStaticMeshAttributes A(D);
		A.Register();
		TVertexAttributesRef<FVector3f> Pos = A.GetVertexPositions();
		TVertexInstanceAttributesRef<FVector3f> Nor = A.GetVertexInstanceNormals();
		TVertexInstanceAttributesRef<FVector2f> Uvs = A.GetVertexInstanceUVs();
		TVertexInstanceAttributesRef<FVector4f> Col = A.GetVertexInstanceColors();
		TPolygonGroupAttributesRef<FName> Slot = A.GetPolygonGroupMaterialSlotNames();
		Uvs.SetNumChannels(2);
		int32 Triangles = 0;
		for (const TSharedPtr<FJsonValue>& SV : O->GetArrayField(TEXT("sections")))
		{
			const TSharedPtr<FJsonObject> S = SV->AsObject();
			const FString Look = S->GetStringField(TEXT("material"));
			UMaterialInterface* const* Mat = Materials.Find(Look);
			if (!Mat || !*Mat)
			{
				UE_LOG(LogWowStreets, Error, TEXT("%s: no material %s"), *Name, *Look);
				continue;
			}
			int64 At = static_cast<int64>(S->GetNumberField(TEXT("at")));
			const int64 Nv = static_cast<int64>(S->GetNumberField(TEXT("vertices")));
			const TArray<FVector3f> P = ReadFrom<FVector3f>(*Bin, At, Nv);
			const TArray<FVector3f> N = ReadFrom<FVector3f>(*Bin, At, Nv);
			const TArray<FVector2f> Uv = ReadFrom<FVector2f>(*Bin, At, Nv);
			const TArray<FVector2f> Uv2 = ReadFrom<FVector2f>(*Bin, At, Nv);
			const TArray<uint8> C = ReadFrom<uint8>(*Bin, At, Nv * 4);
			const TArray<int32> I = ReadFrom<int32>(*Bin, At, static_cast<int64>(S->GetNumberField(TEXT("indices"))));
			if (C.Num() != Nv * 4)
			{
				UE_LOG(LogWowStreets, Error, TEXT("%s: the file ends too soon"), *Name);
				continue;
			}
			const FPolygonGroupID Group = D.CreatePolygonGroup();
			Slot[Group] = FName(*Look);
			M->GetStaticMaterials().Add(FStaticMaterial(*Mat, FName(*Look), FName(*Look)));
			TArray<FVertexInstanceID> Corner;
			Corner.Reserve(Nv);
			for (int32 K = 0; K < Nv; ++K)
			{
				const FVertexID Vert = D.CreateVertex();
				Pos[Vert] = StreetPlace(P[K]);
				const FVertexInstanceID Inst = D.CreateVertexInstance(Vert);
				Nor[Inst] = StreetTurn(N[K]).GetSafeNormal();
				Uvs.Set(Inst, 0, Uv[K]);
				Uvs.Set(Inst, 1, Uv2[K]);
				// (The build writes them as sRGB: undone here, so the shader reads the bytes as they were.)
				Col[Inst] = FVector4f(FLinearColor(FColor(C[K * 4], C[K * 4 + 1], C[K * 4 + 2], C[K * 4 + 3])));
				Corner.Add(Inst);
			}
			for (int32 K = 0; K + 2 < I.Num(); K += 3)
			{
				int32 T[3] = {I[K], I[K + 1], I[K + 2]};
				const FVector3f P0 = StreetPlace(P[T[0]]), P1 = StreetPlace(P[T[1]]), P2 = StreetPlace(P[T[2]]);
				const FVector3f Face = FVector3f::CrossProduct(P2 - P0, P1 - P0);
				if (Face.SizeSquared() < 1e-6f)
				{
					continue;
				}
				if (FVector3f::DotProduct(Face, StreetTurn(N[T[0]] + N[T[1]] + N[T[2]])) < 0.f)
				{
					Swap(T[1], T[2]);
				}
				D.CreateTriangle(Group, {Corner[T[0]], Corner[T[1]], Corner[T[2]]});
				++Triangles;
			}
		}
		if (Triangles == 0)
		{
			UE_LOG(LogWowStreets, Error, TEXT("%s: nothing in it"), *Name);
			continue;
		}
		AllTriangles += Triangles;
		FStaticMeshSourceModel& Source = M->AddSourceModel();
		Source.BuildSettings.bRecomputeNormals = false;
		Source.BuildSettings.bRecomputeTangents = true;
		Source.BuildSettings.bUseMikkTSpace = false;
		Source.BuildSettings.bRemoveDegenerates = true;
		Source.BuildSettings.bUseFullPrecisionUVs = true;
		Source.BuildSettings.bGenerateLightmapUVs = false;
		*M->CreateMeshDescription(0) = MoveTemp(D);
		M->CommitMeshDescription(0);
		WowTellSections(M);
		FMeshNaniteSettings Nanite = M->GetNaniteSettings();
		Nanite.bEnabled = O->GetBoolField(TEXT("nanite"));
		M->SetNaniteSettings(Nanite);
		M->SetLightingGuid();
		M->bSupportRayTracing = false;

		// What stops bodies and bullets: the shape's own boxes, for either kind of trace.
		M->CreateBodySetup();
		UBodySetup* Body = M->GetBodySetup();
		Body->Modify();
		Body->RemoveSimpleCollision();
		Body->CollisionTraceFlag = CTF_UseSimpleAsComplex;
		const TArray<TSharedPtr<FJsonValue>>& Solid = O->GetArrayField(TEXT("solid"));
		for (const TSharedPtr<FJsonValue>& BV : Solid)
		{
			const TArray<TSharedPtr<FJsonValue>>& B = BV->AsArray();
			const auto Num = [&B](int32 K) { return static_cast<float>(B[K]->AsNumber()); };
			FKBoxElem Box(Num(5) * 100.f, Num(3) * 100.f, Num(4) * 100.f);   // (sizes along Unreal's X, Y, Z)
			Box.Center = FVector(StreetPlace(FVector3f(Num(0), Num(1), Num(2))));
			Box.Rotation = FRotator(0.0, B.Num() > 6 ? -Num(6) : 0.0, 0.0);
			Body->AggGeom.BoxElems.Add(Box);
		}
		UPhysicalMaterial* const* Stuff = Surfaces.Find(O->GetStringField(TEXT("surface")));
		Body->PhysMaterial = Stuff ? *Stuff : nullptr;
		Body->DefaultInstance.SetCollisionProfileName(Solid.Num() ? UCollisionProfile::BlockAll_ProfileName : UCollisionProfile::NoCollision_ProfileName);
		Body->InvalidatePhysicsData();
		Body->CreatePhysicsMeshes();
		M->MarkPackageDirty();
		Built.Add(M);
	}
	UStaticMesh::BatchBuild(Built, true);
	TArray<UPackage*> Packages;
	for (const UStaticMesh* M : Built)
	{
		Packages.Add(M->GetPackage());
	}
	const bool bSaved = UEditorLoadingAndSavingUtils::SavePackages(Packages, true);
	const FString Said = FString::Printf(TEXT("%d shapes, %lld triangles, saved: %s"), Built.Num(), AllTriangles, bSaved ? TEXT("yes") : TEXT("NO"));
	UE_LOG(LogWowStreets, Display, TEXT("%s"), *Said);
	return Said;
}

bool UWowStreetLibrary::MakeArray(const TArray<FString>& Files, const FString& Asset, bool bNormals)
{
	TArray64<uint8> All;
	int32 Wide = 0, High = 0;
	for (const FString& File : Files)
	{
		FImage Picture;
		if (!FImageUtils::LoadImage(*File, Picture))
		{
			UE_LOG(LogWowStreets, Error, TEXT("No picture %s"), *File);
			return false;
		}
		// (The pictures hold plain numbers, a grain about one half, a normal's axes: a file says sRGB of itself, and
		// changing it to linear from there made every stuff darker than half its colour and leaned every relief.)
		Picture.GammaSpace = EGammaSpace::Linear;
		Picture.ChangeFormat(ERawImageFormat::BGRA8, EGammaSpace::Linear);
		if (Wide == 0)
		{
			Wide = Picture.SizeX;
			High = Picture.SizeY;
		}
		if (Picture.SizeX != Wide || Picture.SizeY != High)
		{
			UE_LOG(LogWowStreets, Error, TEXT("%s: %d x %d among pictures of %d x %d"), *File, Picture.SizeX, Picture.SizeY, Wide, High);
			return false;
		}
		All.Append(Picture.RawData);
	}
	if (All.IsEmpty())
	{
		return false;
	}
	UPackage* Package = CreatePackage(*Asset);
	Package->FullyLoad();
	const FName Name(*FPackageName::GetShortName(Asset));
	UTexture2DArray* T = FindObject<UTexture2DArray>(Package, *Name.ToString());
	if (!T)
	{
		T = NewObject<UTexture2DArray>(Package, Name, RF_Public | RF_Standalone);
		FAssetRegistryModule::AssetCreated(T);
	}
	T->PreEditChange(nullptr);
	T->Source.Init(Wide, High, Files.Num(), 1, TSF_BGRA8, All.GetData());
	T->SRGB = false;
	T->CompressionSettings = bNormals ? TC_Normalmap : TC_BC7;
	T->LODGroup = bNormals ? TEXTUREGROUP_WorldNormalMap : TEXTUREGROUP_World;
	T->AddressX = TA_Wrap;
	T->AddressY = TA_Wrap;
	T->PostEditChange();
	T->MarkPackageDirty();
	return UEditorLoadingAndSavingUtils::SavePackages({Package}, true);
}

int32 UWowStreetLibrary::TakeBoxes(const TArray<FVector>& At, float Reach, float Longest)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	int32 Taken = 0;
	for (TActorIterator<AActor> It(World); World && At.Num() && It; ++It)
	{
		if (It->GetActorLabel() != TEXT("CitySolid"))
		{
			continue;
		}
		TArray<UInstancedStaticMeshComponent*> All;
		It->GetComponents(All);
		for (UInstancedStaticMeshComponent* C : All)
		{
			TArray<int32> Out;
			for (int32 K = 0; K < C->GetInstanceCount(); ++K)
			{
				FTransform Box;
				C->GetInstanceTransform(K, Box, true);
				// (Cubes of one metre: their scale is their size.)
				if (Box.GetScale3D().GetAbsMax() * 100.0 > Longest)
				{
					continue;
				}
				for (const FVector& P : At)
				{
					if (FVector::DistSquared2D(P, Box.GetLocation()) < Reach * Reach && FMath::Abs(P.Z - Box.GetLocation().Z) < 300.0)
					{
						Out.Add(K);
						break;
					}
				}
			}
			if (Out.Num())
			{
				C->Modify();
				C->RemoveInstances(Out);
				Taken += Out.Num();
			}
		}
	}
	return Taken;
}

int32 UWowStreetLibrary::TakeProps(const TArray<FVector>& Round)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	int32 Taken = 0;
	for (TActorIterator<AActor> It(World); World && Round.Num() && It; ++It)
	{
		if (It->GetActorLabel() != TEXT("CityProps"))
		{
			continue;
		}
		TArray<UInstancedStaticMeshComponent*> All;
		It->GetComponents(All);
		for (UInstancedStaticMeshComponent* C : All)
		{
			TArray<int32> Out;
			for (int32 K = 0; K < C->GetInstanceCount(); ++K)
			{
				FTransform Prop;
				C->GetInstanceTransform(K, Prop, true);
				for (const FVector& P : Round)
				{
					if (FVector2D(Prop.GetLocation() - P).SizeSquared() < P.Z * P.Z)
					{
						Out.Add(K);
						break;
					}
				}
			}
			if (Out.Num())
			{
				C->Modify();
				C->RemoveInstances(Out);
				Taken += Out.Num();
			}
		}
	}
	return Taken;
}

TArray<float> UWowStreetLibrary::RoofsOver(const TArray<FVector>& At, float Up)
{
	TArray<float> Out;
	Out.Init(0.f, At.Num());
	const UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	for (int32 K = 0; World && K < At.Num(); ++K)
	{
		FHitResult Hit;
		if (World->LineTraceSingleByChannel(Hit, At[K] + FVector(0, 0, Up), At[K] - FVector(0, 0, 100), ECC_Visibility))
		{
			Out[K] = static_cast<float>(Hit.ImpactPoint.Z - At[K].Z);
		}
	}
	return Out;
}

void UWowStreetLibrary::Place(UStaticMesh* Mesh, const TArray<FTransform>& At, const TArray<FLinearColor>& Tints, const TMap<FString, UMaterialInterface*>& Instead,
	const FString& Label, const FString& Folder, float CullMetres, bool bSolid, bool bFine)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	if (!World || !Mesh || At.Num() == 0)
	{
		return;
	}
	AActor* A = nullptr;
	for (TActorIterator<AActor> It(World); It && !A; ++It)
	{
		A = It->GetActorLabel() == Label ? *It : nullptr;
	}
	if (!A)
	{
		A = World->SpawnActor<AActor>();
		USceneComponent* Root = NewObject<USceneComponent>(A, TEXT("Root"), RF_Transactional);
		A->SetRootComponent(Root);
		A->AddInstanceComponent(Root);
		Root->SetMobility(EComponentMobility::Static);
		Root->RegisterComponent();
		A->SetActorLabel(Label);
		A->SetFolderPath(FName(*Folder));
	}
	UInstancedStaticMeshComponent* C = NewObject<UInstancedStaticMeshComponent>(A, NAME_None, RF_Transactional);
	C->SetMobility(EComponentMobility::Static);
	C->SetStaticMesh(Mesh);
	C->SetupAttachment(A->GetRootComponent());
	C->SetCollisionProfileName(bSolid ? UCollisionProfile::BlockAll_ProfileName : UCollisionProfile::NoCollision_ProfileName);
	C->SetCanEverAffectNavigation(bSolid);
	C->SetCullDistances(0, FMath::RoundToInt32(CullMetres * 100.f));
	// (What sways does so close by, and its shadow stays: a moving one is drawn anew each frame.)
	C->SetWorldPositionOffsetDisableDistance(3500);
	C->ShadowCacheInvalidationBehavior = EShadowCacheInvalidationBehavior::Static;
	C->bAffectDistanceFieldLighting = !bFine;
	C->bAffectDynamicIndirectLighting = !bFine;
	for (const TPair<FString, UMaterialInterface*>& Other : Instead)
	{
		const int32 I = Mesh->GetMaterialIndex(FName(*Other.Key));
		if (I != INDEX_NONE && Other.Value)
		{
			C->SetMaterial(I, Other.Value);
		}
	}
	A->AddInstanceComponent(C);
	C->RegisterComponent();
	C->SetNumCustomDataFloats(3);
	C->AddInstances(At, false, true);
	for (int32 K = 0; K < At.Num(); ++K)
	{
		const FLinearColor Tint = Tints.IsValidIndex(K) ? Tints[K] : FLinearColor::White;
		const float Paint[3] = {Tint.R, Tint.G, Tint.B};
		C->SetCustomData(K, MakeArrayView(Paint, 3));
	}
}

TArray<float> UWowStreetLibrary::FloorsAt(const TArray<FVector>& At, float Up, float Down)
{
	TArray<float> Out;
	Out.Init(-1.e9f, At.Num());
	const UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	for (int32 K = 0; World && K < At.Num(); ++K)
	{
		FHitResult Hit;
		if (World->LineTraceSingleByChannel(Hit, At[K] + FVector(0, 0, Up), At[K] - FVector(0, 0, Down), ECC_Visibility) && !Hit.bStartPenetrating)
		{
			Out[K] = static_cast<float>(Hit.ImpactPoint.Z);
		}
	}
	return Out;
}

void UWowStreetLibrary::MakeReady()
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	FStaticMeshCompilingManager::Get().FinishAllCompilation();
	if (!World)
	{
		return;
	}
	World->UpdateWorldComponents(true, false);
	World->SendAllEndOfFrameUpdates();
	if (FPhysScene* Scene = World->GetPhysicsScene())
	{
		Scene->Flush();
	}
}

TArray<float> UWowStreetLibrary::WaysClear(const TArray<FVector>& From, const TArray<FVector>& To)
{
	TArray<float> Out;
	Out.Init(1.f, From.Num());
	const UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	for (int32 K = 0; World && K < From.Num() && K < To.Num(); ++K)
	{
		FHitResult Hit;
		if (World->LineTraceSingleByChannel(Hit, From[K], To[K], ECC_Visibility))
		{
			Out[K] = Hit.Time;
		}
	}
	return Out;
}
