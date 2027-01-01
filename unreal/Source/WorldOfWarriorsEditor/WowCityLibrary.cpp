#include "WowCityLibrary.h"

#include "AssetRegistry/AssetRegistryModule.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "DistanceFieldAtlas.h"
#include "Dom/JsonObject.h"
#include "Editor.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "Engine/CollisionProfile.h"
#include "EngineUtils.h"
#include "FileHelpers.h"
#include "HAL/FileManager.h"
#include "Materials/Material.h"
#include "Misc/FileHelper.h"
#include "Misc/PackageName.h"
#include "Misc/Paths.h"
#include "NavLinkComponent.h"
#include "NavMesh/RecastNavMesh.h"
#include "NavigationSystem.h"
#include "Physics/Experimental/PhysScene_Chaos.h"
#include "PhysicalMaterials/PhysicalMaterial.h"
#include "PhysicsEngine/BodySetup.h"
#include "World/WowDoors.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "StaticMeshAttributes.h"
#include "StaticMeshCompiler.h"
#include "WowFacades.h"
#include "WowFronts.h"
#include "WowRelief.h"
#include "WowSections.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowCity, Log, All);

namespace
{
	// A place and a direction from the rules' axes (Core/WowConvert.h, in floats).
	FVector3f Place(const FVector3f& P) { return FVector3f(-P.Z, P.X, P.Y) * 100.f; }
	FVector3f Turn(const FVector3f& D) { return FVector3f(-D.Z, D.X, D.Y); }

	// The map a district was built from, with what Godot added to nine of them (Tools/city_map.py leaves it
	// beside the export), or the first map alone.
	FString PlanOf(const FString& Folder)
	{
		const FString Joined = Folder / TEXT("map.json");
		return FPaths::FileExists(Joined) ? Joined : Folder / TEXT("../../../../data/maps") / FPaths::GetCleanFilename(Folder) + TEXT(".json");
	}

	// The arrays of city.bin, read where city.json points.
	class FBin
	{
	public:
		bool Open(const FString& Path)
		{
			Ar.Reset(IFileManager::Get().CreateFileReader(*Path));
			return Ar.IsValid();
		}
		template <typename T>
		TArray<T> Read(int64 At, int64 Count)
		{
			TArray<T> Out;
			if (Count > 0 && At >= 0 && At + Count * static_cast<int64>(sizeof(T)) <= Ar->TotalSize())
			{
				Out.SetNumUninitialized(Count);
				Ar->Seek(At);
				Ar->Serialize(Out.GetData(), Count * sizeof(T));
			}
			return Out;
		}

	private:
		TUniquePtr<FArchive> Ar;
	};

	struct FSection
	{
		int32 Material = 0;
		TArray<FVector3f> V, N;
		TArray<FVector2f> Uv, Uv2;
		TArray<FVector2f> Uv3, Uv4;    // (walls only: what WowFacades writes)
		TArray<FColor> C;
		TArray<int32> I;
		TArray<float> Lift;           // how far up the slope each corner stands (none: the district lies flat)
	};

	// Where the shaders find a corner's Lift (Tools/city_materials.py LIFT_UV). Nanite keeps four channels, and the
	// walls and their openings need all four for what WowFacades writes: theirs is in a number they have (StandUp).
	constexpr int32 LiftUv = 2;
	constexpr float LiftMark = -4096.f;   // (no texture's own place)

	// The walls are told what they are part of (WowFacades.h) as they stand on the flat district; then they go up again.
	void LayFlat(FSection& S)
	{
		if (S.Lift.IsEmpty())
		{
			return;
		}
		// (Stamping gives each face corners of its own.)
		TArray<float> Lift;
		Lift.Reserve(S.I.Num());
		for (const int32 J : S.I)
		{
			Lift.Add(S.Lift[J]);
		}
		for (int32 K = 0; K < S.V.Num(); ++K)
		{
			S.V[K].Y -= S.Lift[K];
		}
		S.Lift = MoveTemp(Lift);
	}

	// Below zero, where no wall's or window's own number is, the lift is kept too (Shaders/WowRelief.ush WowWallLift,
	// WowOpeningLift): a wall gives the far end of its house for it, a window most of its own number.
	void StandUp(FSection& S, bool bOpenings)
	{
		if (S.Lift.Num() != S.V.Num() || S.Uv4.Num() != S.V.Num())
		{
			return;
		}
		for (int32 K = 0; K < S.V.Num(); ++K)
		{
			S.V[K].Y += S.Lift[K];
			if (!bOpenings)
			{
				S.Uv4[K].Y = -1.f - S.Lift[K];
				continue;
			}
			const int32 Own = FMath::RoundToInt32(S.Uv3[K].Y);
			S.Uv3[K].X += Own >= 1024 ? 2048.f : 0.f;
			S.Uv3[K].Y = -1.f - static_cast<float>(FMath::RoundToInt32(S.Lift[K] * 8.f) * 16 + (Own & 15));
		}
	}

	FSection ReadSection(FBin& Bin, const FJsonObject& J)
	{
		FSection S;
		S.Material = J.GetIntegerField(TEXT("material"));
		int64 At = static_cast<int64>(J.GetNumberField(TEXT("at")));
		const int64 Nv = static_cast<int64>(J.GetNumberField(TEXT("vertices")));
		const int64 Ni = static_cast<int64>(J.GetNumberField(TEXT("indices")));
		S.V = Bin.Read<FVector3f>(At, Nv);
		At += Nv * 12;
		S.N = Bin.Read<FVector3f>(At, Nv);
		At += Nv * 12;
		S.Uv = Bin.Read<FVector2f>(At, Nv);
		At += Nv * 8;
		S.Uv2 = Bin.Read<FVector2f>(At, Nv);
		At += Nv * 8;
		const TArray<uint8> Rgba = Bin.Read<uint8>(At, Nv * 4);
		At += Nv * 4;
		S.C.SetNumUninitialized(Rgba.Num() / 4);
		for (int32 K = 0; K < S.C.Num(); ++K)
		{
			S.C[K] = FColor(Rgba[K * 4], Rgba[K * 4 + 1], Rgba[K * 4 + 2], Rgba[K * 4 + 3]);
		}
		S.I = Bin.Read<int32>(At, Ni);
		return S;
	}

	FSection SectionOf(int32 Material, FWowCorners&& C)
	{
		FSection S;
		S.Material = Material;
		S.V = MoveTemp(C.V);
		S.N = MoveTemp(C.N);
		S.Uv = MoveTemp(C.Uv);
		S.Uv2 = MoveTemp(C.Uv2);
		S.C = MoveTemp(C.C);
		S.I = MoveTemp(C.I);
		return S;
	}

	UStaticMesh* NewMesh(const FString& Package, const FString& Name)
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

	// The scale of a mesh's distance field that makes its cells this many metres wide.
	float FieldScale(float Metres)
	{
		static const auto* Density = IConsoleManager::Get().FindTConsoleVariableDataFloat(TEXT("r.DistanceFields.DefaultVoxelDensity"));
		return 1.f / (Metres * 100.f * (Density ? Density->GetValueOnAnyThread() : 0.2f));
	}

	// The mesh from its sections. `bSolid`: collided with by its own triangles, and never drawn. `Field`: how fine its distance
	// field is, in metres (0: none; below that: as the engine would have it).
	bool Fill(UStaticMesh* M, const TArray<FSection>& Sections, const TArray<UMaterialInterface*>& Materials, bool bSolid, float Field = -1.f)
	{
		FMeshDescription D;
		FStaticMeshAttributes A(D);
		A.Register();
		TVertexAttributesRef<FVector3f> Pos = A.GetVertexPositions();
		TVertexInstanceAttributesRef<FVector3f> Nor = A.GetVertexInstanceNormals();
		TVertexInstanceAttributesRef<FVector2f> Uvs = A.GetVertexInstanceUVs();
		TVertexInstanceAttributesRef<FVector4f> Col = A.GetVertexInstanceColors();
		TPolygonGroupAttributesRef<FName> Slot = A.GetPolygonGroupMaterialSlotNames();
		const bool bLifted = Sections.ContainsByPredicate([](const FSection& S) { return S.Lift.Num() > 0; });
		const bool bWalls = Sections.ContainsByPredicate([](const FSection& S) { return S.Uv4.Num() > 0; });
		Uvs.SetNumChannels(bWalls ? 4 : bLifted ? LiftUv + 1 : 2);
		int32 Triangles = 0;
		bool bTranslucent = false;
		for (const FSection& S : Sections)
		{
			UMaterialInterface* Mat = Materials.IsValidIndex(S.Material) ? Materials[S.Material] : nullptr;
			if ((!Mat && !bSolid) || S.V.IsEmpty() || S.N.Num() != S.V.Num() || S.C.Num() != S.V.Num())
			{
				continue;
			}
			const FName SlotName(*FString::Printf(TEXT("M%d"), S.Material));
			const FPolygonGroupID Group = D.CreatePolygonGroup();
			Slot[Group] = SlotName;
			M->GetStaticMaterials().Add(FStaticMaterial(Mat, SlotName, SlotName));
			// (Nanite draws neither glass nor water.)
			bTranslucent |= Mat && (IsTranslucentBlendMode(*Mat) || Mat->GetShadingModels().HasShadingModel(MSM_SingleLayerWater));
			TArray<FVertexInstanceID> Corner;
			Corner.Reserve(S.V.Num());
			for (int32 K = 0; K < S.V.Num(); ++K)
			{
				const FVertexID V = D.CreateVertex();
				Pos[V] = Place(S.V[K]);
				const FVertexInstanceID C = D.CreateVertexInstance(V);
				Nor[C] = Turn(S.N[K]).GetSafeNormal();
				Uvs.Set(C, 0, S.Uv[K]);
				Uvs.Set(C, 1, S.Uv2[K]);
				if (S.Uv4.Num() == S.V.Num())
				{
					Uvs.Set(C, 2, S.Uv3[K]);
					Uvs.Set(C, 3, S.Uv4[K]);
				}
				else if (bLifted)
				{
					Uvs.Set(C, LiftUv, FVector2f(S.Lift.IsValidIndex(K) ? S.Lift[K] : 0.f, LiftMark));
				}
				// (The build writes them as sRGB: undone here, so the shader reads the bytes as they were.)
				Col[C] = FVector4f(FLinearColor(S.C[K]));
				Corner.Add(C);
			}
			for (int32 K = 0; K + 2 < S.I.Num(); K += 3)
			{
				int32 T[3] = {S.I[K], S.I[K + 1], S.I[K + 2]};
				if (!S.V.IsValidIndex(T[0]) || !S.V.IsValidIndex(T[1]) || !S.V.IsValidIndex(T[2]))
				{
					continue;
				}
				const FVector3f P0 = Place(S.V[T[0]]), P1 = Place(S.V[T[1]]), P2 = Place(S.V[T[2]]);
				const FVector3f Face = FVector3f::CrossProduct(P2 - P0, P1 - P0);
				if (Face.SizeSquared() < 1e-4f)
				{
					continue;
				}
				// Faces look the way their normals do (the test bed draws some walls from either side).
				if (FVector3f::DotProduct(Face, Turn(S.N[T[0]] + S.N[T[1]] + S.N[T[2]])) < 0.f)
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
		Source.BuildSettings.bRemoveDegenerates = true;
		Source.BuildSettings.bUseFullPrecisionUVs = true;
		Source.BuildSettings.bGenerateLightmapUVs = false;
		Source.BuildSettings.DistanceFieldResolutionScale = WowPlated(M) || Field == 0.f ? 0.f : Field < 0.f ? 1.f : FieldScale(Field);
		*M->CreateMeshDescription(0) = MoveTemp(D);
		M->CommitMeshDescription(0);
		WowTellSections(M);
		FMeshNaniteSettings Nanite = M->GetNaniteSettings();
		Nanite.bEnabled = !bSolid && !bTranslucent;
		M->SetNaniteSettings(Nanite);
		M->SetLightingGuid();
		M->CreateBodySetup();
		M->GetBodySetup()->CollisionTraceFlag = bSolid ? CTF_UseComplexAsSimple : CTF_UseDefault;
		M->bSupportRayTracing = !bSolid;
		M->MarkPackageDirty();
		return true;
	}

	AActor* NewActor(UWorld* World, const FString& Label, const FName& Folder)
	{
		AActor* A = World->SpawnActor<AActor>();
		USceneComponent* Root = NewObject<USceneComponent>(A, TEXT("Root"), RF_Transactional);
		A->SetRootComponent(Root);
		A->AddInstanceComponent(Root);
		Root->SetMobility(EComponentMobility::Static);
		Root->RegisterComponent();
		A->SetActorLabel(Label);
		A->SetFolderPath(Folder);
		return A;
	}

	UInstancedStaticMeshComponent* NewInstances(AActor* A, UStaticMesh* Mesh)
	{
		UInstancedStaticMeshComponent* C = NewObject<UInstancedStaticMeshComponent>(A, NAME_None, RF_Transactional);
		C->SetMobility(EComponentMobility::Static);
		C->SetStaticMesh(Mesh);
		C->SetupAttachment(A->GetRootComponent());
		A->AddInstanceComponent(C);
		C->RegisterComponent();
		return C;
	}

	// The streets' own surfaces, cut into squares: the export's pieces run on for hundreds of metres (a
	// whole road, a row of houses), so each triangle goes to the square its middle is in.
	class FSquares
	{
	public:
		static constexpr float Side = 48.f;

		template <typename TNear>
		void Add(const FSection& S, const FVector3f& Origin, const TNear& Touches)
		{
			TMap<TPair<FIntPoint, int32>, int32> Seen;   // [square, vertex of S] -> vertex there
			for (int32 K = 0; K + 2 < S.I.Num(); K += 3)
			{
				const int32 T[3] = {S.I[K], S.I[K + 1], S.I[K + 2]};
				if (!S.V.IsValidIndex(T[0]) || !S.V.IsValidIndex(T[1]) || !S.V.IsValidIndex(T[2]) || !Touches(S.V[T[0]] + Origin, S.V[T[1]] + Origin, S.V[T[2]] + Origin))
				{
					continue;
				}
				const FVector3f Mid = (S.V[T[0]] + S.V[T[1]] + S.V[T[2]]) / 3.f + Origin;
				const FIntPoint At(FMath::FloorToInt32(Mid.X / Side), FMath::FloorToInt32(Mid.Z / Side));
				FSection& To = Made.FindOrAdd({At, S.Material});
				To.Material = S.Material;
				const FVector3f Shift = Origin - Middle(At);
				for (const int32 J : T)
				{
					int32& There = Seen.FindOrAdd({At, J}, INDEX_NONE);
					if (There == INDEX_NONE)
					{
						There = To.V.Add(S.V[J] + Shift);
						To.N.Add(S.N[J]);
						To.Uv.Add(S.Uv[J]);
						To.Uv2.Add(S.Uv2[J]);
						To.C.Add(S.C[J]);
						if (S.Lift.Num())
						{
							To.Lift.Add(S.Lift[J]);
						}
					}
					To.I.Add(There);
				}
			}
		}

		static FVector3f Middle(const FIntPoint& At) { return FVector3f((At.X + 0.5f) * Side, 0.f, (At.Y + 0.5f) * Side); }

		TMap<TPair<FIntPoint, int32>, FSection> Made;   // [square, material]
	};

	// Only the faces whose middle is outside the circle, drawn in a little: where a real wall crosses the
	// circle it stands in front of its stand-in.
	void LeaveOutside(FSection& S, const FVector3f& Origin, const FVector2f& Centre, float Radius)
	{
		TArray<int32> Kept;
		for (int32 K = 0; K + 2 < S.I.Num(); K += 3)
		{
			if (!S.V.IsValidIndex(S.I[K]) || !S.V.IsValidIndex(S.I[K + 1]) || !S.V.IsValidIndex(S.I[K + 2]))
			{
				continue;
			}
			const FVector3f Mid = (S.V[S.I[K]] + S.V[S.I[K + 1]] + S.V[S.I[K + 2]]) / 3.f + Origin;
			if ((FVector2f(Mid.X, Mid.Z) - Centre).Size() > Radius)
			{
				Kept.Append(&S.I[K], 3);
			}
		}
		S.I = MoveTemp(Kept);
		for (int32 K = 0; K < S.V.Num(); ++K)
		{
			S.V[K] -= S.N[K] * 0.12f;
		}
	}

	// A basis (three columns) and a place in the rules' axes, as Unreal's. The mesh was turned into
	// Unreal's axes already, so the basis is turned on both sides.
	FTransform PlacedAt(const float* F)
	{
		const FVector3f X(F[0], F[1], F[2]), Y(F[3], F[4], F[5]), Z(F[6], F[7], F[8]);
		const FMatrix M(FVector(-Turn(Z)), FVector(Turn(X)), FVector(Turn(Y)), FVector(Place(FVector3f(F[9], F[10], F[11]))));
		return FTransform(M);
	}
}

FString UWowCityLibrary::ImportCity(const FString& Folder, const FString& Package, const TArray<UMaterialInterface*>& Materials,
	const TArray<int32>& Everywhere, const TArray<int32>& Beyond, float X, float Z, float Radius)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	FString Text;
	TSharedPtr<FJsonObject> City;
	FBin Bin;
	if (!World || !FFileHelper::LoadFileToString(Text, *(Folder / TEXT("city.json"))) || !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), City)
		|| !City || !Bin.Open(Folder / TEXT("city.bin")))
	{
		UE_LOG(LogWowCity, Error, TEXT("No district in %s (Tools/godot/export_city_raw.gd writes it)"), *Folder);
		return FString();
	}
	const auto Near = [X, Z, Radius](double Px, double Pz) { return FMath::Square(Px - X) + FMath::Square(Pz - Z) <= FMath::Square(static_cast<double>(Radius)); };

	// (Whatever of it is within: a long wall's middle may well be outside.)
	const auto Touches = [X, Z, Radius](const FVector3f& A, const FVector3f& B, const FVector3f& C)
	{
		const FVector2f Mid((A.X + B.X + C.X) / 3.f, (A.Z + B.Z + C.Z) / 3.f);
		const float Reach = FMath::Sqrt(FMath::Max3((FVector2f(A.X, A.Z) - Mid).SizeSquared(), (FVector2f(B.X, B.Z) - Mid).SizeSquared(), (FVector2f(C.X, C.Z) - Mid).SizeSquared()));
		return (Mid - FVector2f(X, Z)).Size() - Reach <= Radius;
	};

	// The slope the district stands on (WowRelief.h), if it has one.
	FWowRelief Relief;
	const bool bRelief = Relief.Load(Folder);
	TArray<EWowLies> Lies;
	for (const FString& How : Relief.LiesOf)
	{
		Lies.Add(How == TEXT("ground") ? EWowLies::Ground : How == TEXT("walls") ? EWowLies::Walls : How == TEXT("water") ? EWowLies::Water : How == TEXT("far") ? EWowLies::Far : EWowLies::Fronts);
	}
	const auto Raised = [&](FSection& S, const FVector3f& Origin, FWowRelief::FTouches Where)
	{
		if (bRelief && Lies.IsValidIndex(S.Material))
		{
			Relief.Raise({S.V, S.N, {&S.Uv, &S.Uv2}, S.C, S.I, S.Lift}, Origin, Lies[S.Material], Where);
		}
	};
	const auto Whole = [](const FVector3f&, const FVector3f&, const FVector3f&) { return true; };

	// The props' places first: a prop nobody sees here needs no mesh.
	TMap<FString, FBox3f> Sizes;
	for (const TSharedPtr<FJsonValue>& V : City->GetArrayField(TEXT("meshes")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		if (bRelief && !O->HasField(TEXT("origin")))
		{
			FBox3f& B = Sizes.Add(O->GetStringField(TEXT("name")), FBox3f(ForceInit));
			for (const TSharedPtr<FJsonValue>& S : O->GetArrayField(TEXT("sections")))
			{
				for (const FVector3f& P : Bin.Read<FVector3f>(static_cast<int64>(S->AsObject()->GetNumberField(TEXT("at"))), static_cast<int64>(S->AsObject()->GetNumberField(TEXT("vertices")))))
				{
					B += P;
				}
			}
		}
	}
	TMap<FString, TArray<float>> Places;
	for (const TSharedPtr<FJsonValue>& V : City->GetArrayField(TEXT("instances")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		const TArray<float> All = Bin.Read<float>(static_cast<int64>(O->GetNumberField(TEXT("at"))), static_cast<int64>(O->GetNumberField(TEXT("count"))) * 20);
		TArray<float> Kept;
		for (int32 K = 0; K + 20 <= All.Num(); K += 20)
		{
			if (Near(All[K + 9], All[K + 11]))
			{
				Kept.Append(&All[K], 20);
				const FBox3f* B = Sizes.Find(O->GetStringField(TEXT("mesh")));
				if (B && !Relief.RaisePlace(&Kept[Kept.Num() - 20], B->Min, B->Max))
				{
					Kept.SetNum(Kept.Num() - 20);
				}
			}
		}
		if (Kept.Num())
		{
			Places.Add(O->GetStringField(TEXT("mesh")), MoveTemp(Kept));
		}
	}

	TArray<UStaticMesh*> Built;
	TArray<TPair<UStaticMesh*, FVector>> Cells;
	TArray<TPair<UStaticMesh*, FString>> Props;
	FSquares Squares;
	// Where the kit has made the houses new fronts (WowFronts.h), the old ones stay out and the walls are cut.
	FWowFronts Fronts;
	const bool bFronts = Fronts.Load(Folder);
	const TArray<TSharedPtr<FJsonValue>>& Kinds = City->GetArrayField(TEXT("materials"));
	for (const TSharedPtr<FJsonValue>& V : City->GetArrayField(TEXT("meshes")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		bool bOldFront = false;
		if (bFronts && O->TryGetBoolField(TEXT("front"), bOldFront) && bOldFront)
		{
			continue;
		}
		const FString Name = O->GetStringField(TEXT("name"));
		const TArray<TSharedPtr<FJsonValue>>* Origin = nullptr;
		const bool bCell = O->TryGetArrayField(TEXT("origin"), Origin);
		FVector3f At = FVector3f::ZeroVector;
		if (bCell)
		{
			At = FVector3f((*Origin)[0]->AsNumber(), (*Origin)[1]->AsNumber(), (*Origin)[2]->AsNumber());
			const int32 Mat = O->GetArrayField(TEXT("sections"))[0]->AsObject()->GetIntegerField(TEXT("material"));
			if (!Everywhere.Contains(Mat) && !Beyond.Contains(Mat))
			{
				if (Materials.IsValidIndex(Mat) && Materials[Mat])
				{
					FSection Read = ReadSection(Bin, *O->GetArrayField(TEXT("sections"))[0]->AsObject());
					if (bFronts && Kinds.IsValidIndex(Mat) && Kinds[Mat]->AsObject()->GetStringField(TEXT("kind")) == TEXT("building"))
					{
						for (TPair<int32, FWowCorners>& Part : Fronts.Cut({MoveTemp(Read.V), MoveTemp(Read.N), MoveTemp(Read.Uv), MoveTemp(Read.Uv2), MoveTemp(Read.C), MoveTemp(Read.I)}, At, Mat))
						{
							FSection Left = SectionOf(Part.Key, MoveTemp(Part.Value));
							Raised(Left, At, Touches);
							Squares.Add(Left, At, Touches);
						}
					}
					else
					{
						Raised(Read, At, Touches);
						Squares.Add(Read, At, Touches);
					}
				}
				continue;
			}
			if (bRelief && Lies.IsValidIndex(Mat) && Lies[Mat] == EWowLies::Ground && Materials.IsValidIndex(Mat) && Materials[Mat])
			{
				// The ground in many small pieces near by, in one beyond.
				FSection Read = ReadSection(Bin, *O->GetArrayField(TEXT("sections"))[0]->AsObject());
				Raised(Read, At, Whole);
				const auto Close = [&](const FVector3f& A, const FVector3f& B, const FVector3f& C) { return FVector2f((A.X + B.X + C.X) / 3.f - X, (A.Z + B.Z + C.Z) / 3.f - Z).Size() <= Radius + 60.f; };
				Squares.Add(Read, At, Close);
				TArray<int32> Outer;
				for (int32 K = 0; K + 2 < Read.I.Num(); K += 3)
				{
					if (!Close(Read.V[Read.I[K]] + At, Read.V[Read.I[K + 1]] + At, Read.V[Read.I[K + 2]] + At))
					{
						Outer.Append(&Read.I[K], 3);
					}
				}
				Read.I = MoveTemp(Outer);
				UStaticMesh* M = Read.I.Num() ? NewMesh(Package, Name.Replace(TEXT("-"), TEXT("m")) + TEXT("_far")) : nullptr;
				if (M && Fill(M, {Read}, Materials, false))
				{
					Built.Add(M);
					Cells.Emplace(M, FVector(Place(At)));
				}
				continue;
			}
		}
		else if (!Places.Contains(Name))
		{
			continue;
		}
		TArray<FSection> Sections;
		for (const TSharedPtr<FJsonValue>& S : O->GetArrayField(TEXT("sections")))
		{
			FSection& Read = Sections.Add_GetRef(ReadSection(Bin, *S->AsObject()));
			if (Beyond.Contains(Read.Material))
			{
				LeaveOutside(Read, At, FVector2f(X, Z), Radius);
			}
			if (bCell)
			{
				Raised(Read, At, Whole);
			}
		}
		UStaticMesh* M = NewMesh(Package, Name.Replace(TEXT("-"), TEXT("m")));
		double Field = -1.0;
		O->TryGetNumberField(TEXT("field"), Field);
		if (!Fill(M, Sections, Materials, false, static_cast<float>(Field)))
		{
			continue;
		}
		Built.Add(M);
		if (bCell)
		{
			Cells.Emplace(M, FVector(Place(At)));
		}
		else
		{
			Props.Emplace(M, Name);
		}
	}

	for (TPair<int32, FWowCorners>& W : Fronts.Walls)
	{
		FSection Wall = SectionOf(W.Key, MoveTemp(W.Value));
		Raised(Wall, FVector3f::ZeroVector, Touches);
		Squares.Add(Wall, FVector3f::ZeroVector, Touches);
	}

	// (Each wall told what it is part of, for its shader: WowFacades.h.)
	FWowPlan Plan;
	if (Plan.Load(PlanOf(Folder)))
	{
		TArray<FWowWallSection> Walls, Openings;
		for (auto& One : Squares.Made)
		{
			const FString Kind = Kinds.IsValidIndex(One.Key.Value) ? Kinds[One.Key.Value]->AsObject()->GetStringField(TEXT("kind")) : FString();
			if (Kind == TEXT("building") || Kind == TEXT("openings"))
			{
				FSection& S = One.Value;
				LayFlat(S);
				(Kind == TEXT("building") ? Walls : Openings).Add({FSquares::Middle(One.Key.Key), &S.V, &S.N, &S.Uv, &S.Uv2, &S.Uv3, &S.Uv4, &S.C, &S.I});
			}
		}
		Plan.Stamp(Walls, City->GetStringField(TEXT("style")));
		Plan.StampOpenings(Openings, City->GetStringField(TEXT("style")));
		for (auto& One : Squares.Made)
		{
			const FString Kind = Kinds.IsValidIndex(One.Key.Value) ? Kinds[One.Key.Value]->AsObject()->GetStringField(TEXT("kind")) : FString();
			if (Kind == TEXT("building") || Kind == TEXT("openings"))
			{
				StandUp(One.Value, Kind == TEXT("openings"));
			}
		}
		FString Tops;
		for (const FWowPlan::FBuilding& B : Plan.Buildings)
		{
			Tops += FString::Printf(TEXT("%s%.2f"), Tops.IsEmpty() ? TEXT("[") : TEXT(","), B.Top);
		}
		// (How high each building's walls came out, in the plan's order: what stands on the roofs needs it.)
		FFileHelper::SaveStringToFile(Tops + TEXT("]"), *(Folder / TEXT("tops.json")));
	}

	// What the slope needed built, in materials that come after the district's own (Tools/relief.py).
	for (FWowRelief::FBuilt& B : Relief.Built)
	{
		FSection S;
		S.Material = Materials.IndexOfByPredicate([&B](const UMaterialInterface* M) { return M && M->GetName() == B.Material; });
		if (S.Material == INDEX_NONE)
		{
			UE_LOG(LogWowCity, Warning, TEXT("No material %s for what was built on the slope"), *B.Material);
			continue;
		}
		S.V = MoveTemp(B.V);
		S.N = MoveTemp(B.N);
		S.Uv = MoveTemp(B.Uv);
		S.Uv2 = MoveTemp(B.Uv2);
		S.C = MoveTemp(B.C);
		S.I = MoveTemp(B.I);
		S.Lift.SetNumZeroed(S.V.Num());
		Squares.Add(S, FVector3f::ZeroVector, Whole);
	}

	for (const auto& One : Squares.Made)
	{
		const FIntPoint At = One.Key.Key;
		UStaticMesh* M = NewMesh(Package, FString::Printf(TEXT("Cell_%d_%d_%d"), At.X, At.Y, One.Key.Value).Replace(TEXT("-"), TEXT("m")));
		if (Fill(M, {One.Value}, Materials, false))
		{
			Built.Add(M);
			Cells.Emplace(M, FVector(Place(FSquares::Middle(At))));
		}
	}

	// What stops bodies and bullets: the test bed's own boxes (one unseen cube, many places) and faces.
	const TSharedPtr<FJsonObject> Hard = City->GetObjectField(TEXT("colliders"));
	TArray<float> Boxes = Bin.Read<float>(static_cast<int64>(Hard->GetNumberField(TEXT("boxes_at"))), static_cast<int64>(Hard->GetNumberField(TEXT("boxes"))) * 12);
	TArray<FVector3f> Faces = Bin.Read<FVector3f>(static_cast<int64>(Hard->GetNumberField(TEXT("tris_at"))), static_cast<int64>(Hard->GetNumberField(TEXT("tris"))) * 3);
	if (bRelief)
	{
		TArray<FVector3f> Here;
		for (int32 K = 0; K + 2 < Faces.Num(); K += 3)
		{
			if (Touches(Faces[K], Faces[K + 1], Faces[K + 2]))
			{
				Here.Append(&Faces[K], 3);
			}
		}
		Faces = MoveTemp(Here);
		Relief.RaiseFaces(Faces);
		Relief.GroundFaces(X, Z, Radius, Faces);
		Faces.Append(Relief.BuiltFaces);
		TArray<float> Stand;
		for (int32 K = 0; K + 12 <= Boxes.Num(); K += 12)
		{
			if (Near(Boxes[K + 9], Boxes[K + 11]) || FMath::Max(FMath::Abs(Boxes[K]), FMath::Abs(Boxes[K + 8])) > 100.f)
			{
				Stand.Append(&Boxes[K], 12);
				if (!Relief.RaiseBox(&Stand[Stand.Num() - 12]))
				{
					Stand.SetNum(Stand.Num() - 12);
				}
			}
		}
		Boxes = MoveTemp(Stand);
	}
	FSection Solid;
	for (int32 K = 0; K + 2 < Faces.Num(); K += 3)
	{
		if (!Touches(Faces[K], Faces[K + 1], Faces[K + 2]))
		{
			continue;
		}
		// (Godot's faces are wound clockwise.)
		const FVector3f N = FVector3f::CrossProduct(Faces[K + 2] - Faces[K], Faces[K + 1] - Faces[K]).GetSafeNormal();
		for (int32 J = 0; J < 3; ++J)
		{
			Solid.I.Add(Solid.V.Add(Faces[K + J]));
			Solid.N.Add(N);
			Solid.Uv.Add(FVector2f::ZeroVector);
			Solid.Uv2.Add(FVector2f::ZeroVector);
			Solid.C.Add(FColor::White);
		}
	}
	UStaticMesh* SolidMesh = nullptr;
	if (Solid.V.Num())
	{
		SolidMesh = NewMesh(Package, TEXT("Solid"));
		if (Fill(SolidMesh, {Solid}, {UMaterial::GetDefaultMaterial(MD_Surface)}, true))
		{
			Built.Add(SolidMesh);
		}
		else
		{
			SolidMesh = nullptr;
		}
	}
	UStaticMesh::BatchBuild(Built, true);

	const FName Outliner(*FString::Printf(TEXT("Cities/%s"), *FPaths::GetBaseFilename(Package)));
	for (const TPair<UStaticMesh*, FVector>& C : Cells)
	{
		AStaticMeshActor* A = World->SpawnActor<AStaticMeshActor>(C.Value, FRotator::ZeroRotator);
		A->GetStaticMeshComponent()->SetStaticMesh(C.Key);
		A->GetStaticMeshComponent()->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		A->GetStaticMeshComponent()->SetCanEverAffectNavigation(false);
		A->SetActorLabel(C.Key->GetName());
		A->SetFolderPath(Outliner);
	}
	int32 Placed = 0;
	AActor* PropActor = NewActor(World, TEXT("CityProps"), Outliner);
	for (const TPair<UStaticMesh*, FString>& P : Props)
	{
		const TArray<float>& At = Places[P.Value];
		UInstancedStaticMeshComponent* I = NewInstances(PropActor, P.Key);
		I->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		I->SetCanEverAffectNavigation(false);
		I->SetNumCustomDataFloats(4);
		// (Plants sway only close by, and their shadows stay as they are: moving ones are drawn anew each frame.)
		I->SetWorldPositionOffsetDisableDistance(4000);
		I->ShadowCacheInvalidationBehavior = EShadowCacheInvalidationBehavior::Static;
		TArray<FTransform> T;
		for (int32 K = 0; K < At.Num(); K += 20)
		{
			T.Add(PlacedAt(&At[K]));
		}
		I->AddInstances(T, false, true);
		for (int32 K = 0; K < T.Num(); ++K)
		{
			I->SetCustomData(K, MakeArrayView(&At[K * 20 + 12], 4));
		}
		Placed += T.Num();
	}
	AActor* Wall = NewActor(World, TEXT("CitySolid"), Outliner);
	UInstancedStaticMeshComponent* Cubes = NewInstances(Wall, LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube")));
	Cubes->SetCollisionProfileName(TEXT("BlockAll"));
	Cubes->SetHiddenInGame(true);
	Cubes->SetVisibility(false);
	Cubes->SetCastShadow(false);
	TArray<FTransform> Bodies;
	for (int32 K = 0; K + 12 <= Boxes.Num(); K += 12)
	{
		// (From its middle to its corner, seen from above; the ground is one box.)
		const FVector3f Half = FVector3f(FMath::Abs(Boxes[K]) + FMath::Abs(Boxes[K + 3]) + FMath::Abs(Boxes[K + 6]), 0.f, FMath::Abs(Boxes[K + 2]) + FMath::Abs(Boxes[K + 5]) + FMath::Abs(Boxes[K + 8])) * 0.5f;
		if (FVector2D(Boxes[K + 9] - X, Boxes[K + 11] - Z).Size() - Half.Size() <= Radius)
		{
			Bodies.Add(PlacedAt(&Boxes[K]));
		}
	}
	Cubes->AddInstances(Bodies, false, true);
	if (SolidMesh)
	{
		UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(Wall, TEXT("Faces"), RF_Transactional);
		C->SetMobility(EComponentMobility::Static);
		C->SetStaticMesh(SolidMesh);
		C->SetCollisionProfileName(TEXT("BlockAll"));
		C->SetHiddenInGame(true);
		C->SetVisibility(false);
		C->SetCastShadow(false);
		C->SetupAttachment(Wall->GetRootComponent());
		Wall->AddInstanceComponent(C);
		C->RegisterComponent();
	}
	TArray<UPackage*> Packages;
	for (const UStaticMesh* M : Built)
	{
		Packages.Add(M->GetPackage());
	}
	const bool bSaved = UEditorLoadingAndSavingUtils::SavePackages(Packages, true);
	const FString Said = FString::Printf(TEXT("%d meshes (%d of them props in %d places), %d boxes and %d faces to collide with, saved: %s"),
		Built.Num(), Props.Num(), Placed, Bodies.Num(), Solid.V.Num() / 3, bSaved ? TEXT("yes") : TEXT("NO"));
	UE_LOG(LogWowCity, Display, TEXT("%s"), *Said);
	return Said;
}

int32 UWowCityLibrary::Settle()
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	UNavigationSystemV1* Nav = World ? FNavigationSystem::GetCurrent<UNavigationSystemV1>(World) : nullptr;
	FStaticMeshCompilingManager::Get().FinishAllCompilation();
	if (!Nav)
	{
		UE_LOG(LogWowCity, Error, TEXT("no navigation system in the level"));
		return 0;
	}
	World->UpdateWorldComponents(true, false);
	World->SendAllEndOfFrameUpdates();
	if (FPhysScene* Scene = World->GetPhysicsScene())
	{
		Scene->Flush();
	}
	// (held since the level was loaded, until a tick that does not come inside a script)
	Nav->RemoveNavigationBuildLock(ENavigationBuildLock::AsyncLoadLock | ENavigationBuildLock::InitialLock, UNavigationSystemV1::ELockRemovalRebuildAction::NoRebuild);
	Nav->Build();
	int32 Tiles = 0;
	for (TActorIterator<ARecastNavMesh> It(World); It; ++It)
	{
		for (int32 K = 0; K < It->GetNavMeshTilesCount(); ++K)
		{
			TArray<FNavPoly> Polys;
			Tiles += It->GetPolysInTile(K, Polys) && Polys.Num() > 0 ? 1 : 0;
		}
	}
	return Tiles;
}

TArray<FTransform> UWowCityLibrary::BoxesOf(FVector Size, bool bTake)
{
	TArray<FTransform> Out;
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	const UStaticMesh* Cube = LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube"));
	for (TActorIterator<AActor> It(World); World && It; ++It)
	{
		TArray<UInstancedStaticMeshComponent*> All;
		if (!It->IsA<AWowDoors>())   // (those are hung already)
		{
			It->GetComponents(All);
		}
		for (UInstancedStaticMeshComponent* C : All)
		{
			if (C->GetStaticMesh() != Cube)
			{
				continue;
			}
			TArray<int32> Mine;
			for (int32 K = 0; K < C->GetInstanceCount(); ++K)
			{
				FTransform T;
				C->GetInstanceTransform(K, T, true);
				if ((T.GetScale3D().GetAbs() * 100.0).Equals(Size, 0.1))
				{
					Out.Add(T);
					Mine.Add(K);
				}
			}
			if (bTake && Mine.Num())
			{
				C->Modify();
				C->RemoveInstances(Mine);
			}
		}
	}
	return Out;
}

FString UWowCityLibrary::HangDoors(AWowDoors* Doors, FVector Leaf, double OpenYaw, bool bOpenAtFirst)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	if (!World || !Doors)
	{
		return FString();
	}
	Doors->Modify();
	const TArray<FTransform> Boxes = BoxesOf(Leaf, true);
	Doors->Leaf = Leaf;
	Doors->OpenYaw = OpenYaw;
	Doors->bOpenAtFirst = bOpenAtFirst;
	Doors->Hinges.Reset();
	Doors->Pieces.Reset();
	Doors->Solid->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube")));
	Doors->Solid->SetPhysMaterialOverride(LoadObject<UPhysicalMaterial>(nullptr, TEXT("/Game/Streets/Surfaces/PM_wood.PM_wood")));
	Doors->Solid->ClearInstances();
	TMap<FIntPoint, TArray<int32>> Near;
	const auto CellOf = [](const FVector& P) { return FIntPoint(FMath::FloorToInt32(P.X / 400.0), FMath::FloorToInt32(P.Y / 400.0)); };
	for (int32 I = 0; I < Boxes.Num(); ++I)
	{
		// (A box is drawn standing as its door does at first; the hinge is kept as it is shut.)
		const FTransform Mid(Boxes[I].GetRotation(), Boxes[I].GetLocation());
		const FVector Hinge = Mid.TransformPositionNoScale(FVector(0.0, -Leaf.Y * 0.5, -Leaf.Z * 0.5 - 2.0));
		Doors->Hinges.Add(FTransform(FRotator(0.0, Mid.Rotator().Yaw - (bOpenAtFirst ? OpenYaw : 0.0), 0.0), Hinge));
		Near.FindOrAdd(CellOf(Boxes[I].GetLocation())).Add(I);
	}
	Doors->Solid->AddInstances(Boxes, false, true);

	// What is drawn within a leaf hangs on it: its wood, the ring it is pulled by.
	FString Said;
	TArray<UInstancedStaticMeshComponent*> Drawn;
	for (TActorIterator<AActor> It(World); It; ++It)
	{
		if (*It != Doors && !It->GetFolderPath().ToString().StartsWith(TEXT("People")))
		{
			TInlineComponentArray<UInstancedStaticMeshComponent*> All(*It);
			Drawn.Append(All.FilterByPredicate([](const UInstancedStaticMeshComponent* C) { return C->GetStaticMesh() && C->IsVisible(); }));
		}
	}
	const FVector Room = Leaf * 0.5 + FVector(9.0, 6.0, 8.0);
	for (UInstancedStaticMeshComponent* C : Drawn)
	{
		const FBox Shape = C->GetStaticMesh()->GetBoundingBox();
		TArray<int32> Taken, OnDoor;
		TArray<FTransform> At;
		for (int32 K = 0; K < C->GetInstanceCount(); ++K)
		{
			FTransform T;
			C->GetInstanceTransform(K, T, true);
			const FBox There = Shape.TransformBy(T);
			const FIntPoint Cell = CellOf(There.GetCenter());
			for (int32 N = 0; N < 9; ++N)
			{
				const TArray<int32>* Some = Near.Find(Cell + FIntPoint(N % 3 - 1, N / 3 - 1));
				const int32* Mine = Some ? Some->FindByPredicate([&](int32 I)
				{
					const FTransform Mid(Boxes[I].GetRotation(), Boxes[I].GetLocation());
					const FBox Own = Shape.TransformBy(T.GetRelativeTransform(Mid));
					return FBox(-Room, Room).IsInsideOrOn(Own.Min) && FBox(-Room, Room).IsInsideOrOn(Own.Max);
				}) : nullptr;
				if (Mine)
				{
					Taken.Add(K);
					OnDoor.Add(*Mine);
					At.Add(T);
					break;
				}
			}
		}
		if (Taken.IsEmpty())
		{
			continue;
		}
		const int32 Floats = C->NumCustomDataFloats;
		UInstancedStaticMeshComponent* New = NewObject<UInstancedStaticMeshComponent>(Doors, NAME_None, RF_Transactional);
		New->SetMobility(EComponentMobility::Movable);
		New->SetStaticMesh(C->GetStaticMesh());
		for (int32 M = 0; M < C->GetNumOverrideMaterials(); ++M)
		{
			New->SetMaterial(M, C->OverrideMaterials[M]);
		}
		New->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		New->SetCanEverAffectNavigation(false);
		New->SetGenerateOverlapEvents(false);
		New->SetNumCustomDataFloats(Floats);
		New->SetupAttachment(Doors->GetRootComponent());
		Doors->AddInstanceComponent(New);
		New->RegisterComponent();
		New->AddInstances(At, false, true);
		for (int32 K = 0; K < Taken.Num(); ++K)
		{
			if (Floats > 0)
			{
				New->SetCustomData(K, MakeArrayView(&C->PerInstanceSMCustomData[Taken[K] * Floats], Floats));
			}
			FWowDoorPiece& P = Doors->Pieces.AddDefaulted_GetRef();
			P.Shape = Doors->Shapes.Num();
			P.Copy = K;
			P.Door = OnDoor[K];
			P.From = At[K].GetRelativeTransform(FTransform(FRotator(0.0, bOpenAtFirst ? OpenYaw : 0.0, 0.0)) * Doors->Hinges[OnDoor[K]]);
		}
		Doors->Shapes.Add(New);
		Said += FString::Printf(TEXT(", %d of %s"), Taken.Num(), *C->GetStaticMesh()->GetName());
		C->Modify();
		C->RemoveInstances(Taken);
	}
	Doors->Hang(true);
	Said = FString::Printf(TEXT("%d doors hung%s"), Doors->Num(), *Said);
	UE_LOG(LogWowCity, Display, TEXT("%s"), *Said);
	return Said;
}

namespace
{
	// A corner of a face, with all that is told of it.
	struct FCorner
	{
		FVector3f P, N;
		FVector4f C;
		TArray<FVector2f, TInlineAllocator<4>> Uv;

		static FCorner Between(const FCorner& A, const FCorner& B, float T)
		{
			FCorner Out{FMath::Lerp(A.P, B.P, T), FMath::Lerp(A.N, B.N, T).GetSafeNormal(), FMath::Lerp(A.C, B.C, T), {}};
			for (int32 K = 0; K < A.Uv.Num(); ++K)
			{
				Out.Uv.Add(FMath::Lerp(A.Uv[K], B.Uv[K], T));
			}
			return Out;
		}
	};
	using FFace = TArray<FCorner, TInlineAllocator<8>>;

	// In square cm; none for what is left of a face along its own edge.
	bool IsFace(const FFace& F)
	{
		FVector3f Sum = FVector3f::ZeroVector;
		for (int32 K = 1; K + 1 < F.Num(); ++K)
		{
			Sum += FVector3f::CrossProduct(F[K].P - F[0].P, F[K + 1].P - F[0].P) * 0.5f;
		}
		return Sum.Size() > 0.5f;
	}

	// The part of a face on the side of a line where `Side` is not below nought.
	template <typename TSide>
	FFace Part(const FFace& Of, const TSide& Side)
	{
		FFace Out;
		for (int32 K = 0; K < Of.Num(); ++K)
		{
			const FCorner &A = Of[K], &B = Of[(K + 1) % Of.Num()];
			const float Da = Side(A.P), Db = Side(B.P);
			if (Da >= 0.f)
			{
				Out.Add(A);
			}
			if ((Da > 0.f && Db < 0.f) || (Da < 0.f && Db > 0.f))
			{
				Out.Add(FCorner::Between(A, B, Da / (Da - Db)));
			}
		}
		return Out;
	}
}

namespace
{
	// `Gone` taken out of a mesh and `Left` put in, each in the part it is named with.
	void Rework(UStaticMesh* M, FMeshDescription* D, const TArray<FTriangleID>& Gone, TArray<TPair<FPolygonGroupID, FFace>>& Left)
	{
		const TSet<FTriangleID> Taken(Gone);
		FStaticMeshAttributes A(*D);
		TVertexAttributesRef<FVector3f> Pos = A.GetVertexPositions();
		TVertexInstanceAttributesRef<FVector3f> Nor = A.GetVertexInstanceNormals();
		TVertexInstanceAttributesRef<FVector2f> Uvs = A.GetVertexInstanceUVs();
		TVertexInstanceAttributesRef<FVector4f> Col = A.GetVertexInstanceColors();
		M->Modify();
		// (A part of a mesh with nothing left in it stops the engine's builder: a grain of it stays, two millimetres wide.)
		for (const FPolygonGroupID Group : D->PolygonGroups().GetElementIDs())
		{
			const TArrayView<const FTriangleID> Its = D->GetPolygonGroupTriangles(Group);
			const bool bStays = Left.ContainsByPredicate([Group](const TPair<FPolygonGroupID, FFace>& F) { return F.Key == Group; });
			if (bStays || Its.IsEmpty() || Its.ContainsByPredicate([&Taken](const FTriangleID& Tri) { return !Taken.Contains(Tri); }))
			{
				continue;
			}
			FFace Grain;
			for (const FVertexInstanceID V : D->GetTriangleVertexInstances(Its[0]))
			{
				FCorner& C = Grain.Emplace_GetRef(FCorner{Pos[D->GetVertexInstanceVertex(V)], Nor[V], Col[V], {}});
				for (int32 K = 0; K < Uvs.GetNumChannels(); ++K)
				{
					C.Uv.Add(Uvs.Get(V, K));
				}
			}
			const FVector3f First = Grain[0].P;
			for (FCorner& C : Grain)
			{
				C.P = First + (C.P - First).GetSafeNormal() * 0.2f;
			}
			Left.Emplace(Group, MoveTemp(Grain));
		}
		for (const TPair<FPolygonGroupID, FFace>& F : Left)
		{
			TArray<FVertexInstanceID> At;
			for (const FCorner& C : F.Value)
			{
				const FVertexID V = D->CreateVertex();
				Pos[V] = C.P;
				const FVertexInstanceID I = D->CreateVertexInstance(V);
				Nor[I] = C.N;
				Col[I] = C.C;
				for (int32 K = 0; K < C.Uv.Num(); ++K)
				{
					Uvs.Set(I, K, C.Uv[K]);
				}
				At.Add(I);
			}
			for (int32 K = 1; K + 1 < At.Num(); ++K)
			{
				D->CreateTriangle(F.Key, {At[0], At[K], At[K + 1]});
			}
		}
		// (Last: a part whose last triangle goes is taken away with it, and what is left of it would belong to nothing.)
		D->DeleteTriangles(Gone);
		M->CommitMeshDescription(0);
		M->SetLightingGuid();
		M->MarkPackageDirty();
	}

	void SaveMeshes(const TArray<UStaticMesh*>& Changed, const TCHAR* What)
	{
		if (Changed.IsEmpty())
		{
			return;
		}
		UStaticMesh::BatchBuild(Changed, true);
		FStaticMeshCompilingManager::Get().FinishAllCompilation();
		TArray<UPackage*> Packages;
		for (const UStaticMesh* M : Changed)
		{
			Packages.Add(M->GetPackage());
		}
		const bool bSaved = UEditorLoadingAndSavingUtils::SavePackages(Packages, true);
		UE_LOG(LogWowCity, Display, TEXT("%s: %d meshes, saved: %s"), What, Changed.Num(), bSaved ? TEXT("yes") : TEXT("NO"));
	}
}

namespace
{
	// Cuts the `Holes` out of whatever stands in the level, is made of what `Gives` says and lies flat along a hole's own
	// wall, and saves the meshes it changed. A hole: its foot's middle, X through the wall, Y along it; its scale how far to
	// either side of the wall it reaches, how wide and how high it is (cm).
	int32 CutHoles(UWorld* World, const TArray<FTransform>& Holes, TFunctionRef<bool(UMaterialInterface*)> Gives, const TCHAR* What)
	{
		int32 Cut = 0;
		TArray<UStaticMesh*> Changed;
		for (TActorIterator<AStaticMeshActor> It(World); It; ++It)
		{
			UStaticMesh* M = It->GetStaticMeshComponent()->GetStaticMesh();
			if (!M || Changed.Contains(M) || !M->GetNumSourceModels() || !M->GetStaticMaterials().ContainsByPredicate([&](const FStaticMaterial& S) { return S.MaterialInterface && Gives(S.MaterialInterface); }))
			{
				continue;
			}
			const FTransform Stands = It->GetActorTransform();
			const FBox Room = M->GetBoundingBox().TransformBy(Stands).ExpandBy(100.0);
			// Each hole in the mesh's own space, with the room it takes there.
			struct FWay
			{
				FTransform At;
				FVector Size;
				FBox Room;
			};
			TArray<FWay> Ways;
			for (const FTransform& H : Holes)
			{
				if (Room.IsInsideOrOn(H.GetLocation() + FVector(0.0, 0.0, FMath::Min(100.0, H.GetScale3D().Z * 0.5))))
				{
					FWay& W = Ways.Add_GetRef({FTransform(H.GetRotation(), H.GetLocation()).GetRelativeTransform(Stands), H.GetScale3D(), FBox(ForceInit)});
					W.Room = FBox(FVector(-W.Size.X, -W.Size.Y * 0.5, 0.0), FVector(W.Size.X, W.Size.Y * 0.5, W.Size.Z)).TransformBy(W.At);
				}
			}
			FMeshDescription* D = Ways.Num() ? M->GetMeshDescription(0) : nullptr;
			if (!D)
			{
				continue;
			}
			FStaticMeshAttributes A(*D);
			TPolygonGroupAttributesRef<FName> Slot = A.GetPolygonGroupMaterialSlotNames();
			TVertexAttributesRef<FVector3f> Pos = A.GetVertexPositions();
			TVertexInstanceAttributesRef<FVector3f> Nor = A.GetVertexInstanceNormals();
			TVertexInstanceAttributesRef<FVector2f> Uvs = A.GetVertexInstanceUVs();
			TVertexInstanceAttributesRef<FVector4f> Col = A.GetVertexInstanceColors();
			TArray<FTriangleID> Gone;
			TArray<TPair<FPolygonGroupID, FFace>> Left;
			for (const FPolygonGroupID Group : D->PolygonGroups().GetElementIDs())
			{
				const FStaticMaterial* Of = M->GetStaticMaterials().FindByPredicate([&](const FStaticMaterial& S) { return S.ImportedMaterialSlotName == Slot[Group]; });
				if (!Of || !Of->MaterialInterface || !Gives(Of->MaterialInterface))
				{
					continue;
				}
				for (const FTriangleID Tri : D->GetPolygonGroupTriangles(Group))
				{
					FFace Whole;
					FBox Its(ForceInit);
					for (const FVertexInstanceID V : D->GetTriangleVertexInstances(Tri))
					{
						FCorner& C = Whole.Emplace_GetRef(FCorner{Pos[D->GetVertexInstanceVertex(V)], Nor[V], Col[V], {}});
						for (int32 K = 0; K < Uvs.GetNumChannels(); ++K)
						{
							C.Uv.Add(Uvs.Get(V, K));
						}
						Its += FVector(C.P);
					}
					TArray<FFace> Parts = {Whole};
					bool bTouched = false;
					for (const FWay& Way : Ways)
					{
						if (!Way.Room.Intersect(Its))
						{
							continue;
						}
						const auto In = [&Way](const FVector3f& P) { return Way.At.InverseTransformPositionNoScale(FVector(P)); };
						// (Flat along the hole's wall, and in it: not what is round the corner.)
						if (FMath::Abs(Way.At.InverseTransformVectorNoScale(FVector(Whole[0].N)).X) < 0.9 || FMath::Abs(In(Whole[0].P).X) > Way.Size.X)
						{
							continue;
						}
						const auto West = [&](const FVector3f& P) { return static_cast<float>(-Way.Size.Y * 0.5 - In(P).Y); };
						const auto East = [&](const FVector3f& P) { return static_cast<float>(In(P).Y - Way.Size.Y * 0.5); };
						const auto Over = [&](const FVector3f& P) { return static_cast<float>(In(P).Z - Way.Size.Z); };
						const auto Under = [&](const FVector3f& P) { return static_cast<float>(-In(P).Z); };
						const auto Not = [](const auto& Side) { return [&Side](const FVector3f& P) { return -Side(P); }; };
						TArray<FFace> Next;
						for (const FFace& F : Parts)
						{
							const FFace Mid = Part(Part(F, Not(West)), Not(East));
							const FFace High = Part(Mid, Not(Under));
							if (!IsFace(Mid) || !IsFace(High) || !IsFace(Part(High, Not(Over))))
							{
								Next.Add(F);
								continue;
							}
							bTouched = true;
							for (const FFace& Rest : {Part(F, West), Part(F, East), Part(Mid, Under), Part(High, Over)})
							{
								if (IsFace(Rest))
								{
									Next.Add(Rest);
								}
							}
						}
						Parts = MoveTemp(Next);
					}
					if (bTouched)
					{
						Gone.Add(Tri);
						for (FFace& F : Parts)
						{
							Left.Emplace(Group, MoveTemp(F));
						}
					}
				}
			}
			if (Gone.IsEmpty())
			{
				continue;
			}
			Cut += Gone.Num();
			Rework(M, D, Gone, Left);
			if (WowPlated(M))
			{
				M->GetSourceModel(0).BuildSettings.DistanceFieldResolutionScale = 0.f;
			}
			Changed.Add(M);
		}
		SaveMeshes(Changed, What);
		return Cut;
	}
}

int32 UWowCityLibrary::CutDoorways(AWowDoors* Doors, const TArray<UMaterialInterface*>& Glass, double Wide, double High)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	if (!World || !Doors)
	{
		return 0;
	}
	// (From well under the hinge's foot: no strip of glass is left on the sill.)
	constexpr double Below = 300.0;
	TArray<FTransform> Holes;
	for (const FTransform& H : Doors->Hinges)
	{
		Holes.Emplace(H.GetRotation(), H.TransformPositionNoScale(FVector(0.0, Doors->Leaf.Y * 0.5, -Below)), FVector(25.0, Wide, High + Below));
	}
	return CutHoles(World, Holes, [&Glass](UMaterialInterface* Of)
	{
		return Glass.ContainsByPredicate([Of](UMaterialInterface* G) { return G && G->GetBaseMaterial() == Of->GetBaseMaterial(); });
	}, TEXT("doorways cut out of the glass"));
}

int32 UWowCityLibrary::CutWalls(const TArray<UMaterialInterface*>& Walls, const TArray<FTransform>& Holes)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	return World ? CutHoles(World, Holes, [&Walls](UMaterialInterface* Of) { return Walls.Contains(Of); }, TEXT("openings cut in the walls")) : 0;
}

namespace
{
	// Every mesh that stands in the open level, with one of the components that draw it.
	TMap<UStaticMesh*, UStaticMeshComponent*> MeshesStanding()
	{
		TMap<UStaticMesh*, UStaticMeshComponent*> Out;
		UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
		if (!World)
		{
			return Out;
		}
		FStaticMeshCompilingManager::Get().FinishAllCompilation();
		if (GDistanceFieldAsyncQueue)
		{
			GDistanceFieldAsyncQueue->BlockUntilAllBuildsComplete();
		}
		for (TActorIterator<AActor> It(World); It; ++It)
		{
			for (UStaticMeshComponent* C : TInlineComponentArray<UStaticMeshComponent*>(*It))
			{
				UStaticMesh* M = C->GetStaticMesh();
				if (M && M->GetRenderData() && M->GetRenderData()->LODResources.Num())
				{
					Out.FindOrAdd(M, C);
				}
			}
		}
		return Out;
	}

	int32 BricksOf(const UStaticMesh* M)
	{
		const FDistanceFieldVolumeData* D = M->GetRenderData()->LODResources[0].DistanceFieldData;
		return D ? static_cast<int32>(D->Mips[0].NumDistanceFieldBricks) : -1;
	}
}

TArray<FString> UWowCityLibrary::FieldsOf()
{
	TArray<FString> Out;
	for (const TPair<UStaticMesh*, UStaticMeshComponent*>& It : MeshesStanding())
	{
		const UMaterialInterface* Mat = It.Value->GetMaterial(0);
		const FVector At = It.Value->Bounds.Origin;
		Out.Add(FString::Printf(TEXT("%s,%s,%d,%d,%d,%.0f,%.0f"), *It.Key->GetPathName(), Mat ? *Mat->GetName() : TEXT("-"), It.Key->GetNumTriangles(0),
			BricksOf(It.Key), It.Value->bAffectDistanceFieldLighting ? 1 : 0, At.X, At.Y));
	}
	return Out;
}

int32 UWowCityLibrary::TakePieces(UMaterialInterface* Of, const TArray<FTransform>& Where)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	if (!World || !Of)
	{
		return 0;
	}
	int32 Taken = 0;
	TArray<UStaticMesh*> Changed;
	for (TActorIterator<AStaticMeshActor> It(World); It; ++It)
	{
		UStaticMesh* M = It->GetStaticMeshComponent()->GetStaticMesh();
		const int32 Its = M ? M->GetStaticMaterials().IndexOfByPredicate([Of](const FStaticMaterial& S) { return S.MaterialInterface == Of; }) : INDEX_NONE;
		FMeshDescription* D = Its != INDEX_NONE && M->GetNumSourceModels() ? M->GetMeshDescription(0) : nullptr;
		if (!D || Changed.Contains(M))
		{
			continue;
		}
		const FTransform Stands = It->GetActorTransform();
		const FBox Room = M->GetBoundingBox().TransformBy(Stands).ExpandBy(50.0);
		TArray<FTransform> Boxes;
		for (const FTransform& B : Where)
		{
			if (Room.IsInsideOrOn(B.GetLocation()))
			{
				Boxes.Add(B);
			}
		}
		FStaticMeshAttributes A(*D);
		TPolygonGroupAttributesRef<FName> Slot = A.GetPolygonGroupMaterialSlotNames();
		TVertexAttributesRef<FVector3f> Pos = A.GetVertexPositions();
		TArray<FTriangleID> Gone;
		for (const FPolygonGroupID Group : D->PolygonGroups().GetElementIDs())
		{
			if (Boxes.IsEmpty() || Slot[Group] != M->GetStaticMaterials()[Its].ImportedMaterialSlotName)
			{
				continue;
			}
			for (const FTriangleID Tri : D->GetPolygonGroupTriangles(Group))
			{
				FVector P[3];
				int32 K = 0;
				for (const FVertexInstanceID V : D->GetTriangleVertexInstances(Tri))
				{
					P[K++] = Stands.TransformPosition(FVector(Pos[D->GetVertexInstanceVertex(V)]));
				}
				if (Boxes.ContainsByPredicate([&P](const FTransform& B)
				{
					for (const FVector& At : P)
					{
						const FVector In = B.InverseTransformPositionNoScale(At);
						const FVector Half = B.GetScale3D() * 0.5 + 0.2;
						if (FMath::Abs(In.X) > Half.X || FMath::Abs(In.Y) > Half.Y || FMath::Abs(In.Z) > Half.Z)
						{
							return false;
						}
					}
					return true;
				}))
				{
					Gone.Add(Tri);
				}
			}
		}
		if (Gone.Num())
		{
			Taken += Gone.Num();
			TArray<TPair<FPolygonGroupID, FFace>> Left;
			Rework(M, D, Gone, Left);
			Changed.Add(M);
		}
	}
	SaveMeshes(Changed, TEXT("pieces taken out"));
	return Taken;
}

TArray<float> UWowCityLibrary::LiftsOf(UMaterialInterface* Of, const TArray<FVector>& Corners)
{
	constexpr float None = 1.e9f;
	TArray<float> Out;
	Out.Init(None, Corners.Num());
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	if (!World || !Of)
	{
		return Out;
	}
	// (By the square centimetre: a corner is looked for in its own and those round it.)
	TMultiMap<FIntPoint, int32> Near;
	for (int32 K = 0; K < Corners.Num(); ++K)
	{
		Near.Add(FIntPoint(FMath::FloorToInt32(Corners[K].X), FMath::FloorToInt32(Corners[K].Y)), K);
	}
	TSet<const UStaticMesh*> Seen;
	for (TActorIterator<AStaticMeshActor> It(World); It; ++It)
	{
		UStaticMesh* M = It->GetStaticMeshComponent()->GetStaticMesh();
		const int32 Its = M ? M->GetStaticMaterials().IndexOfByPredicate([Of](const FStaticMaterial& S) { return S.MaterialInterface == Of; }) : INDEX_NONE;
		const FMeshDescription* D = Its != INDEX_NONE && M->GetNumSourceModels() ? M->GetMeshDescription(0) : nullptr;
		if (!D || Seen.Contains(M))
		{
			continue;
		}
		Seen.Add(M);
		const FTransform Stands = It->GetActorTransform();
		FStaticMeshConstAttributes A(*D);
		TPolygonGroupAttributesConstRef<FName> Slot = A.GetPolygonGroupMaterialSlotNames();
		TVertexAttributesConstRef<FVector3f> Pos = A.GetVertexPositions();
		for (const FPolygonGroupID Group : D->PolygonGroups().GetElementIDs())
		{
			if (Slot[Group] != M->GetStaticMaterials()[Its].ImportedMaterialSlotName)
			{
				continue;
			}
			for (const FTriangleID Tri : D->GetPolygonGroupTriangles(Group))
			{
				for (const FVertexInstanceID V : D->GetTriangleVertexInstances(Tri))
				{
					const FVector P = Stands.TransformPosition(FVector(Pos[D->GetVertexInstanceVertex(V)]));
					const FIntPoint Cell(FMath::FloorToInt32(P.X), FMath::FloorToInt32(P.Y));
					for (int32 K = 0; K < 9; ++K)
					{
						for (auto Hit = Near.CreateConstKeyIterator(Cell + FIntPoint(K % 3 - 1, K / 3 - 1)); Hit; ++Hit)
						{
							if (FVector::DistSquaredXY(Corners[Hit.Value()], P) < 0.25)
							{
								Out[Hit.Value()] = FMath::Min(Out[Hit.Value()], static_cast<float>(P.Z - Corners[Hit.Value()].Z));
							}
						}
					}
				}
			}
		}
	}
	return Out;
}

void UWowCityLibrary::LinkDoorways(AWowDoors* Doors)
{
	if (UNavigationSystemV1* Nav = Doors ? FNavigationSystem::GetCurrent<UNavigationSystemV1>(Doors->GetWorld()) : nullptr)
	{
		Doors->Modify();
		Doors->LinkWays();
		Nav->UpdateComponentInNavOctree(*Doors->Thresholds);
	}
}

TArray<FTransform> UWowCityLibrary::InstancesOf(UStaticMesh* Mesh, bool bTake)
{
	TArray<FTransform> Out;
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	if (!World || !Mesh)
	{
		return Out;
	}
	for (TActorIterator<AActor> It(World); It; ++It)
	{
		TArray<UInstancedStaticMeshComponent*> All;
		It->GetComponents(All);
		for (UInstancedStaticMeshComponent* C : All)
		{
			if (C->GetStaticMesh() != Mesh)
			{
				continue;
			}
			for (int32 K = 0; K < C->GetInstanceCount(); ++K)
			{
				C->GetInstanceTransform(K, Out.AddDefaulted_GetRef(), true);
			}
			if (bTake)
			{
				It->Modify();
				It->RemoveInstanceComponent(C);
				C->DestroyComponent();
			}
		}
	}
	return Out;
}

void UWowCityLibrary::SetSolid(UStaticMesh* Mesh, bool bSolid)
{
	if (!Mesh)
	{
		return;
	}
	Mesh->CreateBodySetup();
	UBodySetup* Body = Mesh->GetBodySetup();
	Body->Modify();
	Body->RemoveSimpleCollision();
	Body->CollisionTraceFlag = bSolid ? CTF_UseComplexAsSimple : CTF_UseSimpleAsComplex;
	Body->DefaultInstance.SetCollisionProfileName(bSolid ? UCollisionProfile::BlockAll_ProfileName : UCollisionProfile::NoCollision_ProfileName);
	Body->InvalidatePhysicsData();
	Body->CreatePhysicsMeshes();
	Mesh->MarkPackageDirty();
}

void UWowCityLibrary::Scatter(UStaticMesh* Mesh, const TArray<FTransform>& At, const FString& Label, const FString& Folder, float CullMetres, bool bSolid)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	if (!World || !Mesh || At.Num() == 0)
	{
		return;
	}
	UInstancedStaticMeshComponent* C = NewInstances(NewActor(World, Label, FName(*Folder)), Mesh);
	C->SetCollisionEnabled(bSolid ? ECollisionEnabled::QueryAndPhysics : ECollisionEnabled::NoCollision);
	C->SetCanEverAffectNavigation(bSolid);
	C->SetCullDistances(0, FMath::RoundToInt32(CullMetres * 100.f));
	C->AddInstances(At, false, true);
}

TArray<UStaticMesh*> UWowCityLibrary::MeshesFrom(const FString& File, const FString& Package, const TArray<UMaterialInterface*>& Materials, bool bKeepThin)
{
	TArray<UStaticMesh*> Out;
	FString Text;
	TSharedPtr<FJsonObject> Said;
	FBin Bin;
	if (!FFileHelper::LoadFileToString(Text, *(File + TEXT(".json"))) || !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Said) || !Said || !Bin.Open(File + TEXT(".bin")))
	{
		UE_LOG(LogWowCity, Error, TEXT("No shapes in %s"), *File);
		return Out;
	}
	TArray<UStaticMesh*> Built;
	for (const TSharedPtr<FJsonValue>& V : Said->GetArrayField(TEXT("meshes")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		TArray<FSection> Sections;
		for (const TSharedPtr<FJsonValue>& S : O->GetArrayField(TEXT("sections")))
		{
			Sections.Add(ReadSection(Bin, *S->AsObject()));
		}
		UStaticMesh* M = NewMesh(Package, O->GetStringField(TEXT("name")));
		if (!Fill(M, Sections, Materials, false))
		{
			UE_LOG(LogWowCity, Error, TEXT("Nothing in the shape %s"), *O->GetStringField(TEXT("name")));
			Out.Add(nullptr);
			continue;
		}
		// (Nothing stops at it, and a hull round it would.)
		M->GetBodySetup()->DefaultInstance.SetCollisionProfileName(UCollisionProfile::NoCollision_ProfileName);
		if (bKeepThin)
		{
			FMeshNaniteSettings Nanite = M->GetNaniteSettings();
			Nanite.ShapePreservation = ENaniteShapePreservation::PreserveArea;
			M->SetNaniteSettings(Nanite);
		}
		Built.Add(M);
		Out.Add(M);
	}
	UStaticMesh::BatchBuild(Built, true);
	TArray<UPackage*> Packages;
	for (const UStaticMesh* M : Built)
	{
		Packages.Add(M->GetPackage());
	}
	UEditorLoadingAndSavingUtils::SavePackages(Packages, true);
	return Out;
}
