#include "WowFronts.h"

#include "AssetRegistry/AssetRegistryModule.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "DistanceFieldAtlas.h"
#include "Dom/JsonObject.h"
#include "Editor.h"
#include "Engine/StaticMesh.h"
#include "Engine/Texture2D.h"
#include "Engine/Texture2DArray.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "FileHelpers.h"
#include "HAL/FileManager.h"
#include "Misc/FileHelper.h"
#include "PhysicsEngine/BodySetup.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "StaticMeshAttributes.h"
#include "StaticMeshCompiler.h"
#include "WowSections.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowFronts, Log, All);

namespace
{
	// What the pieces' places are called in the level (their actors' folder is under the city's own).
	const FName FrontsTag(TEXT("WowFronts"));
	// The numbers an instance carries after its place: the house's colour, a number of its own, its paint, its trim.
	constexpr int32 PlaceFloats = 12, OwnFloats = 10, Stride = PlaceFloats + OwnFloats;

	FVector3f InUnreal(const FVector3f& P) { return FVector3f(-P.Z, P.X, P.Y); }

	TSharedPtr<FJsonObject> ReadJson(const FString& Path)
	{
		FString Text;
		TSharedPtr<FJsonObject> Out;
		if (FFileHelper::LoadFileToString(Text, *Path))
		{
			FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Out);
		}
		return Out;
	}

	template <typename T>
	bool Take(FArchive& Ar, int64& At, int64 Count, TArray<T>& Out)
	{
		const int64 Size = Count * static_cast<int64>(sizeof(T));
		if (Count < 0 || At < 0 || At + Size > Ar.TotalSize())
		{
			return false;
		}
		Out.SetNumUninitialized(Count);
		Ar.Seek(At);
		Ar.Serialize(Out.GetData(), Size);
		At += Size;
		return true;
	}

	bool ReadCorners(FArchive& Ar, int64 At, int64 Corners, int64 Indices, FWowCorners& Out)
	{
		TArray<uint8> Rgba;
		if (!Take(Ar, At, Corners, Out.V) || !Take(Ar, At, Corners, Out.N) || !Take(Ar, At, Corners, Out.Uv) || !Take(Ar, At, Corners, Out.Uv2)
			|| !Take(Ar, At, Corners * 4, Rgba) || !Take(Ar, At, Indices, Out.I))
		{
			return false;
		}
		Out.C.SetNumUninitialized(Corners);
		for (int32 K = 0; K < Out.C.Num(); ++K)
		{
			Out.C[K] = FColor(Rgba[K * 4], Rgba[K * 4 + 1], Rgba[K * 4 + 2], Rgba[K * 4 + 3]);
		}
		return true;
	}

	TArray<float> ReadFloats(FArchive& Ar, const FJsonObject& O, int32 Each)
	{
		TArray<float> Out;
		int64 At = static_cast<int64>(O.GetNumberField(TEXT("at")));
		Take(Ar, At, static_cast<int64>(O.GetNumberField(TEXT("count"))) * Each, Out);
		return Out;
	}

	// A wall's polygon while it is being cut: along the wall and up, and how much of each of its triangle's corners is in it.
	struct FPoint
	{
		FVector2f P;
		FVector3f Of;
	};
	using FShape = TArray<FPoint, TInlineAllocator<12>>;

	// The part of `S` on the side of the line (P[Axis] = At) that `Sign` says.
	FShape Half(const FShape& S, int32 Axis, float At, float Sign)
	{
		FShape Out;
		for (int32 K = 0; K < S.Num(); ++K)
		{
			const FPoint& A = S[K];
			const FPoint& B = S[(K + 1) % S.Num()];
			const float Da = (A.P[Axis] - At) * Sign, Db = (B.P[Axis] - At) * Sign;
			if (Da >= 0.f)
			{
				Out.Add(A);
			}
			if ((Da > 0.f && Db < 0.f) || (Da < 0.f && Db > 0.f))
			{
				const float T = Da / (Da - Db);
				FPoint M{FMath::Lerp(A.P, B.P, T), FMath::Lerp(A.Of, B.Of, T)};
				M.P[Axis] = At;
				Out.Add(M);
			}
		}
		return Out;
	}

	bool IsNothing(const FShape& S)
	{
		double Area = 0.0;
		for (int32 K = 1; K + 1 < S.Num(); ++K)
		{
			Area += FMath::Abs(static_cast<double>(FVector2f::CrossProduct(S[K].P - S[0].P, S[K + 1].P - S[0].P)));
		}
		return Area < 1e-7;
	}

	// Splits `S` by a rectangle: the pieces round it go to `Outside`, what is in it is returned.
	FShape Split(FShape S, float U0, float U1, float Y0, float Y1, TArray<FShape>& Outside)
	{
		const auto Part = [&S, &Outside](int32 Axis, float At, float KeepSign)
		{
			FShape Away = Half(S, Axis, At, -KeepSign);
			if (!IsNothing(Away))
			{
				Outside.Add(MoveTemp(Away));
			}
			S = Half(S, Axis, At, KeepSign);
			return !IsNothing(S);
		};
		if (!Part(0, U0, 1.f) || !Part(0, U1, -1.f) || !Part(1, Y0, 1.f) || !Part(1, Y1, -1.f))
		{
			S.Reset();
		}
		return S;
	}
}

bool FWowFronts::Load(const FString& Folder)
{
	const TSharedPtr<FJsonObject> Plan = ReadJson(Folder / TEXT("kit/plan.json"));
	const TUniquePtr<FArchive> Bin(IFileManager::Get().CreateFileReader(*(Folder / TEXT("kit/plan.bin"))));
	if (!Plan || !Bin)
	{
		return false;
	}
	TMap<FVector4f, int32> Known;
	const auto Edge = [this, &Known](const float* F)
	{
		const FVector4f Key(F[0], F[1], F[2], F[3]);
		if (const int32* Has = Known.Find(Key))
		{
			return *Has;
		}
		const int32 Index = Edges.Add({FVector2f(F[0], F[1]), FVector2f(F[2], F[3]), F[4], {}, {}});
		Known.Add(Key, Index);
		for (float T = 0.f; T < F[4] + Cell * 0.5f; T += Cell * 0.5f)
		{
			const FVector2f P = Edges[Index].A + Edges[Index].Along * FMath::Min(T, F[4]);
			In.FindOrAdd(FIntPoint(FMath::FloorToInt32(P.X / Cell), FMath::FloorToInt32(P.Y / Cell))).AddUnique(Index);
		}
		return Index;
	};
	const TArray<float> Cuts = ReadFloats(*Bin, *Plan->GetObjectField(TEXT("cuts")), 9);
	for (int32 K = 0; K + 9 <= Cuts.Num(); K += 9)
	{
		Edges[Edge(&Cuts[K])].Holes.Add({Cuts[K + 5], Cuts[K + 6], Cuts[K + 7], Cuts[K + 8]});
	}
	const TArray<float> Finish = ReadFloats(*Bin, *Plan->GetObjectField(TEXT("finish")), 10);
	for (int32 K = 0; K + 10 <= Finish.Num(); K += 10)
	{
		Edges[Edge(&Finish[K])].Finish.Emplace(FRect{Finish[K + 5], Finish[K + 6], Finish[K + 7], Finish[K + 8]}, FMath::RoundToInt32(Finish[K + 9]));
	}
	for (const TSharedPtr<FJsonValue>& V : Plan->GetArrayField(TEXT("walls")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		FWowCorners C;
		if (ReadCorners(*Bin, static_cast<int64>(O->GetNumberField(TEXT("at"))), O->GetIntegerField(TEXT("vertices")), O->GetIntegerField(TEXT("indices")), C))
		{
			Walls.Emplace(O->GetIntegerField(TEXT("material")), MoveTemp(C));
		}
	}
	return Edges.Num() > 0;
}

int32 FWowFronts::EdgeAt(const FVector2f& P, const FVector2f& Out) const
{
	int32 Best = INDEX_NONE;
	float Near = 0.03f;         // (metres off the wall's plane)
	const FIntPoint At(FMath::FloorToInt32(P.X / Cell), FMath::FloorToInt32(P.Y / Cell));
	for (int32 I = -1; I <= 1; ++I)
	{
		for (int32 J = -1; J <= 1; ++J)
		{
			const TArray<int32>* Here = In.Find(At + FIntPoint(I, J));
			if (!Here)
			{
				continue;
			}
			for (const int32 K : *Here)
			{
				const FEdge& E = Edges[K];
				const FVector2f Face(E.Along.Y, -E.Along.X), D = P - E.A;
				const float Off = FMath::Abs(FVector2f::DotProduct(D, Face)), T = FVector2f::DotProduct(D, E.Along);
				if (Off < Near && T > -0.02f && T < E.Length + 0.02f && FVector2f::DotProduct(Face, Out) > 0.999f)
				{
					Near = Off;
					Best = K;
				}
			}
		}
	}
	return Best;
}

TMap<int32, FWowCorners> FWowFronts::Cut(const FWowCorners& Wall, const FVector3f& Origin, int32 Own) const
{
	TMap<int32, FWowCorners> Out;
	TMap<int32, int32> Same;       // (a corner of `Wall` nothing was done to, in Out[Own])
	const auto Copy = [&Wall](FWowCorners& To, int32 K)
	{
		To.N.Add(Wall.N[K]);
		To.Uv.Add(Wall.Uv[K]);
		To.Uv2.Add(Wall.Uv2[K]);
		To.C.Add(Wall.C[K]);
		return To.V.Add(Wall.V[K]);
	};
	Out.Add(Own);
	for (int32 K = 0; K + 2 < Wall.I.Num(); K += 3)
	{
		const int32 T[3] = {Wall.I[K], Wall.I[K + 1], Wall.I[K + 2]};
		if (!Wall.V.IsValidIndex(T[0]) || !Wall.V.IsValidIndex(T[1]) || !Wall.V.IsValidIndex(T[2]))
		{
			continue;
		}
		const FVector3f N = Wall.N[T[0]];
		const FVector3f Mid = (Wall.V[T[0]] + Wall.V[T[1]] + Wall.V[T[2]]) / 3.f + Origin;
		const int32 At = FMath::Abs(N.Y) < 0.05f ? EdgeAt(FVector2f(Mid.X, Mid.Z), FVector2f(N.X, N.Z).GetSafeNormal()) : INDEX_NONE;
		if (At == INDEX_NONE)
		{
			FWowCorners& To = Out[Own];
			for (const int32 J : T)
			{
				int32& There = Same.FindOrAdd(J, INDEX_NONE);
				if (There == INDEX_NONE)
				{
					There = Copy(To, J);
				}
				To.I.Add(There);
			}
			continue;
		}
		const FEdge& E = Edges[At];
		FShape Whole;
		FBox2f Box(ForceInit);
		for (int32 J = 0; J < 3; ++J)
		{
			const FVector3f P = Wall.V[T[J]] + Origin;
			FVector3f Of = FVector3f::ZeroVector;
			Of[J] = 1.f;
			Whole.Add({FVector2f(FVector2f::DotProduct(FVector2f(P.X, P.Z) - E.A, E.Along), P.Y), Of});
			Box += Whole.Last().P;
		}
		// What it is finished with first, then the holes out of each part.
		TArray<TPair<FShape, int32>> Parts;
		TArray<FShape> Rest = {Whole};
		for (const TPair<FRect, int32>& F : E.Finish)
		{
			TArray<FShape> Next;
			for (const FShape& S : Rest)
			{
				FShape Inside = Split(S, F.Key.U0, F.Key.U1, F.Key.Y0, F.Key.Y1, Next);
				if (Inside.Num())
				{
					Parts.Emplace(MoveTemp(Inside), F.Value);
				}
			}
			Rest = MoveTemp(Next);
		}
		for (FShape& S : Rest)
		{
			Parts.Emplace(MoveTemp(S), Own);
		}
		for (const TPair<FShape, int32>& Part : Parts)
		{
			TArray<FShape> Left = {Part.Key};
			for (const FRect& H : E.Holes)
			{
				if (H.U1 <= Box.Min.X || H.U0 >= Box.Max.X || H.Y1 <= Box.Min.Y || H.Y0 >= Box.Max.Y)
				{
					continue;
				}
				TArray<FShape> Next;
				for (const FShape& S : Left)
				{
					Split(S, H.U0, H.U1, H.Y0, H.Y1, Next);
				}
				Left = MoveTemp(Next);
			}
			FWowCorners& To = Out.FindOrAdd(Part.Value);
			for (const FShape& S : Left)
			{
				const int32 First = To.V.Num();
				for (const FPoint& P : S)
				{
					const auto Mix = [&P, &T](const auto& From) { return From[T[0]] * P.Of.X + From[T[1]] * P.Of.Y + From[T[2]] * P.Of.Z; };
					To.V.Add(Mix(Wall.V));
					To.N.Add(Wall.N[T[0]]);
					To.Uv.Add(Mix(Wall.Uv));
					To.Uv2.Add(Mix(Wall.Uv2));
					To.C.Add(Wall.C[T[0]]);
				}
				for (int32 J = 1; J + 1 < S.Num(); ++J)
				{
					To.I.Append({First, First + J, First + J + 1});
				}
			}
		}
	}
	return Out;
}

namespace
{
	UStaticMesh* MeshAsset(const FString& Package, const FString& Name)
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

	// The mesh from its slots' corners. Pieces are thin and many: Nanite keeps their area when it thins them out,
	// and they are left out of the distance fields (the walls behind them are in).
	bool FillPiece(UStaticMesh* M, const TArray<TTuple<FName, UMaterialInterface*, FWowCorners>>& Slots)
	{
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
		for (const auto& [Name, Material, S] : Slots)
		{
			const FPolygonGroupID Group = D.CreatePolygonGroup();
			Slot[Group] = Name;
			M->GetStaticMaterials().Add(FStaticMaterial(Material, Name, Name));
			TArray<FVertexInstanceID> Corner;
			Corner.Reserve(S.V.Num());
			for (int32 K = 0; K < S.V.Num(); ++K)
			{
				const FVertexID V = D.CreateVertex();
				Pos[V] = InUnreal(S.V[K]) * 100.f;
				const FVertexInstanceID C = D.CreateVertexInstance(V);
				Nor[C] = InUnreal(S.N[K]).GetSafeNormal();
				Uvs.Set(C, 0, S.Uv[K]);
				Uvs.Set(C, 1, S.Uv2[K]);
				// (The build writes them as sRGB: undone here, so the shader reads the bytes as they were.)
				Col[C] = FVector4f(FLinearColor(S.C[K]));
				Corner.Add(C);
			}
			for (int32 K = 0; K + 2 < S.I.Num(); K += 3)
			{
				int32 T[3] = {S.I[K], S.I[K + 1], S.I[K + 2]};
				const FVector3f P0 = InUnreal(S.V[T[0]]), P1 = InUnreal(S.V[T[1]]), P2 = InUnreal(S.V[T[2]]);
				const FVector3f Face = FVector3f::CrossProduct(P2 - P0, P1 - P0);
				if (Face.SizeSquared() < 1e-14f)
				{
					continue;
				}
				if (FVector3f::DotProduct(Face, InUnreal(S.N[T[0]] + S.N[T[1]] + S.N[T[2]])) < 0.f)
				{
					Swap(T[1], T[2]);
				}
				D.CreateTriangle(Group, {Corner[T[0]], Corner[T[1]], Corner[T[2]]});
				++Triangles;
			}
		}
		if (Triangles == 0)
		{
			return false;
		}
		FStaticMeshSourceModel& Source = M->AddSourceModel();
		Source.BuildSettings.bRecomputeNormals = false;
		Source.BuildSettings.bRecomputeTangents = true;
		Source.BuildSettings.bUseMikkTSpace = false;
		Source.BuildSettings.bRemoveDegenerates = false;
		Source.BuildSettings.bGenerateLightmapUVs = false;
		Source.BuildSettings.DistanceFieldResolutionScale = 0.f;
		*M->CreateMeshDescription(0) = MoveTemp(D);
		M->CommitMeshDescription(0);
		WowTellSections(M);
		FMeshNaniteSettings Nanite = M->GetNaniteSettings();
		Nanite.bEnabled = true;
		Nanite.ShapePreservation = ENaniteShapePreservation::PreserveArea;
		// (What draws where Nanite does not: a small part of it is enough.)
		Nanite.FallbackTarget = ENaniteFallbackTarget::PercentTriangles;
		Nanite.FallbackPercentTriangles = Triangles > 4000 ? 0.05f : 0.25f;
		M->SetNaniteSettings(Nanite);
		M->SetLightingGuid();
		M->CreateBodySetup();
		M->GetBodySetup()->CollisionTraceFlag = CTF_UseSimpleAsComplex;
		M->GetBodySetup()->DefaultInstance.SetCollisionProfileName(TEXT("NoCollision"));
		M->bSupportRayTracing = false;
		M->MarkPackageDirty();
		return true;
	}

	AActor* FrontsActor(UWorld* World, const FString& Label, const FString& Folder)
	{
		AActor* A = World->SpawnActor<AActor>();
		USceneComponent* Root = NewObject<USceneComponent>(A, TEXT("Root"), RF_Transactional);
		A->SetRootComponent(Root);
		A->AddInstanceComponent(Root);
		Root->SetMobility(EComponentMobility::Static);
		Root->RegisterComponent();
		A->SetActorLabel(Label);
		A->SetFolderPath(FName(*Folder));
		A->Tags.Add(FrontsTag);
		return A;
	}

	void Plain(UStaticMeshComponent& C)
	{
		C.SetMobility(EComponentMobility::Static);
		C.SetCollisionEnabled(ECollisionEnabled::NoCollision);
		C.SetCanEverAffectNavigation(false);
		C.bAffectDistanceFieldLighting = false;
		C.bAffectDynamicIndirectLighting = false;
		C.ShadowCacheInvalidationBehavior = EShadowCacheInvalidationBehavior::Static;
	}

	// A basis (three columns) and a place in the rules' axes, as Unreal's.
	FTransform PlaceOf(const float* F)
	{
		const FVector3f X(F[0], F[1], F[2]), Y(F[3], F[4], F[5]), Z(F[6], F[7], F[8]);
		return FTransform(FMatrix(FVector(-InUnreal(Z)), FVector(InUnreal(X)), FVector(InUnreal(Y)), FVector(InUnreal(FVector3f(F[9], F[10], F[11])) * 100.f)));
	}
}

FString UWowFrontsLibrary::Build(const FString& Folder, const FString& Package, const TArray<UMaterialInterface*>& Walls, UMaterialInterface* Solid, UMaterialInterface* Glass)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	const TSharedPtr<FJsonObject> Plan = ReadJson(Folder / TEXT("kit/plan.json"));
	const TUniquePtr<FArchive> Bin(IFileManager::Get().CreateFileReader(*(Folder / TEXT("kit/plan.bin"))));
	const TUniquePtr<FArchive> Shapes(IFileManager::Get().CreateFileReader(*(Folder / TEXT("kit/pieces.bin"))));
	TArray<FString> Lines;
	if (!World || !Plan || !Bin || !Shapes || !FFileHelper::LoadFileToStringArray(Lines, *(Folder / TEXT("kit/pieces.txt"))))
	{
		UE_LOG(LogWowFronts, Error, TEXT("No fronts laid out in %s/kit (Tools/kit/build.py does it)"), *Folder);
		return FString();
	}
	for (TActorIterator<AActor> It(World); It; ++It)
	{
		if (It->Tags.Contains(FrontsTag))
		{
			World->EditorDestroyActor(*It, false);
		}
	}
	const FString Outliner = FString::Printf(TEXT("Cities/%s/Fronts"), *FPaths::GetBaseFilename(FPaths::GetPath(Package)));
	const FName SlotNames[] = {TEXT("wall"), TEXT("solid"), TEXT("glass")};
	UMaterialInterface* const Looks[] = {Solid, Solid, Glass};

	// The pieces' meshes: a line for each, a line for each of its slots (Tools/kit/store.py).
	TMap<FString, UStaticMesh*> Pieces;
	TArray<UStaticMesh*> Built;
	FString Name;
	TArray<TTuple<FName, UMaterialInterface*, FWowCorners>> Slots;
	int64 Triangles = 0;
	const auto Finish = [&]()
	{
		if (!Name.IsEmpty() && Slots.Num())
		{
			UStaticMesh* M = MeshAsset(Package, TEXT("SM_") + Name.Replace(TEXT("-"), TEXT("_")));
			if (FillPiece(M, Slots))
			{
				Pieces.Add(Name, M);
				Built.Add(M);
			}
		}
		Slots.Reset();
	};
	for (const FString& Line : Lines)
	{
		TArray<FString> W;
		Line.ParseIntoArrayWS(W);
		if (W.Num() == 2 && W[0] == TEXT("piece"))
		{
			Finish();
			Name = W[1];
		}
		else if (W.Num() == 5 && W[0] == TEXT("section"))
		{
			const int32 Slot = FMath::Clamp(FCString::Atoi(*W[1]), 0, 2);
			FWowCorners C;
			if (ReadCorners(*Shapes, FCString::Atoi64(*W[2]), FCString::Atoi64(*W[3]), FCString::Atoi64(*W[4]), C))
			{
				Triangles += C.I.Num() / 3;
				Slots.Emplace(SlotNames[Slot], Looks[Slot], MoveTemp(C));
			}
		}
	}
	Finish();

	// The courses, a mesh for each square of the city.
	TArray<TPair<UStaticMesh*, FVector>> Courses;
	for (const TSharedPtr<FJsonValue>& V : Plan->GetArrayField(TEXT("courses")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		const TArray<TSharedPtr<FJsonValue>>& Cell = O->GetArrayField(TEXT("cell"));
		const TArray<TSharedPtr<FJsonValue>>& At = O->GetArrayField(TEXT("origin"));
		TTuple<FName, UMaterialInterface*, FWowCorners> One(SlotNames[1], Solid, FWowCorners());
		if (!ReadCorners(*Bin, static_cast<int64>(O->GetNumberField(TEXT("at"))), O->GetIntegerField(TEXT("vertices")), O->GetIntegerField(TEXT("indices")), One.Get<2>()))
		{
			continue;
		}
		UStaticMesh* M = MeshAsset(Package, FString::Printf(TEXT("SM_course_%d_%d"), FMath::RoundToInt32(Cell[0]->AsNumber()), FMath::RoundToInt32(Cell[1]->AsNumber())).Replace(TEXT("-"), TEXT("m")));
		if (FillPiece(M, {One}))
		{
			Built.Add(M);
			Courses.Emplace(M, FVector(InUnreal(FVector3f(At[0]->AsNumber(), At[1]->AsNumber(), At[2]->AsNumber())) * 100.f));
		}
	}
	UStaticMesh::BatchBuild(Built, true);

	AActor* Round = FrontsActor(World, TEXT("FrontCourses"), Outliner);
	for (const TPair<UStaticMesh*, FVector>& C : Courses)
	{
		UStaticMeshComponent* S = NewObject<UStaticMeshComponent>(Round, NAME_None, RF_Transactional);
		Plain(*S);
		S->SetStaticMesh(C.Key);
		S->SetupAttachment(Round->GetRootComponent());
		S->SetRelativeLocation(C.Value);
		Round->AddInstanceComponent(S);
		S->RegisterComponent();
	}
	TMap<FIntPoint, AActor*> Squares;
	int32 Placed = 0, Components = 0;
	for (const TSharedPtr<FJsonValue>& V : Plan->GetArrayField(TEXT("places")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		UStaticMesh* const* Mesh = Pieces.Find(O->GetStringField(TEXT("piece")));
		const TArray<float> F = ReadFloats(*Bin, *O, Stride);
		if (!Mesh || F.IsEmpty())
		{
			continue;
		}
		const FIntPoint At(O->GetArrayField(TEXT("cell"))[0]->AsNumber(), O->GetArrayField(TEXT("cell"))[1]->AsNumber());
		AActor*& Square = Squares.FindOrAdd(At);
		if (!Square)
		{
			Square = FrontsActor(World, FString::Printf(TEXT("Fronts_%d_%d"), At.X, At.Y), Outliner);
		}
		UInstancedStaticMeshComponent* I = NewObject<UInstancedStaticMeshComponent>(Square, NAME_None, RF_Transactional);
		Plain(*I);
		I->SetStaticMesh(*Mesh);
		const int32 Wall = O->GetIntegerField(TEXT("wall"));
		const int32 Slot = (*Mesh)->GetMaterialIndex(SlotNames[0]);
		if (Slot != INDEX_NONE && Walls.IsValidIndex(Wall) && Walls[Wall])
		{
			I->SetMaterial(Slot, Walls[Wall]);
		}
		I->SetupAttachment(Square->GetRootComponent());
		Square->AddInstanceComponent(I);
		I->SetNumCustomDataFloats(OwnFloats);
		TArray<FTransform> T;
		for (int32 K = 0; K + Stride <= F.Num(); K += Stride)
		{
			T.Add(PlaceOf(&F[K]));
		}
		I->AddInstances(T, false, true);
		for (int32 K = 0; K < T.Num(); ++K)
		{
			I->SetCustomData(K, MakeArrayView(&F[K * Stride + PlaceFloats], OwnFloats));
		}
		// (What is small is not drawn from far away.)
		const float Size = (*Mesh)->GetBounds().SphereRadius;
		if (Size < 60.f)
		{
			I->SetCullDistances(0, Size < 25.f ? 9000 : 18000);
		}
		I->RegisterComponent();
		Placed += T.Num();
		++Components;
	}
	TArray<UPackage*> Packages;
	for (const UStaticMesh* M : Built)
	{
		Packages.Add(M->GetPackage());
	}
	const bool bSaved = UEditorLoadingAndSavingUtils::SavePackages(Packages, true);
	const FString Said = FString::Printf(TEXT("fronts: %d pieces (%lld triangles) in %d places by %d components, %d squares of courses, saved: %s"),
		Pieces.Num(), Triangles, Placed, Components, Courses.Num(), bSaved ? TEXT("yes") : TEXT("NO"));
	UE_LOG(LogWowFronts, Display, TEXT("%s"), *Said);
	return Said;
}

UTexture2DArray* UWowFrontsLibrary::Stack(const TArray<UTexture2D*>& Pictures, const FString& Package, const FString& Name)
{
	if (Pictures.IsEmpty() || Pictures.Contains(nullptr))
	{
		return nullptr;
	}
	UPackage* P = CreatePackage(*(Package / Name));
	P->FullyLoad();
	UTexture2DArray* T = FindObject<UTexture2DArray>(P, *Name);
	if (!T)
	{
		T = NewObject<UTexture2DArray>(P, *Name, RF_Public | RF_Standalone);
		FAssetRegistryModule::AssetCreated(T);
	}
	T->PreEditChange(nullptr);
	T->SourceTextures.Reset();
	for (UTexture2D* S : Pictures)
	{
		T->SourceTextures.Add(S);
	}
	T->SRGB = Pictures[0]->SRGB;
	T->CompressionSettings = Pictures[0]->CompressionSettings;
	T->AddressX = T->AddressY = TA_Wrap;
	T->UpdateSourceFromSourceTextures(true);
	T->PostEditChange();
	P->MarkPackageDirty();
	UEditorLoadingAndSavingUtils::SavePackages({P}, true);
	return T;
}
