#include "WowLightLibrary.h"

#include "Algo/Count.h"
#include "AssetRegistry/AssetRegistryModule.h"
#include "Editor.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "EngineUtils.h"
#include "FileHelpers.h"
#include "Materials/MaterialInterface.h"
#include "Misc/PackageName.h"
#include "PhysicsEngine/BodySetup.h"
#include "StaticMeshAttributes.h"
#include "StaticMeshCompiler.h"
#include "World/WowLightPlates.h"
#include "WowSections.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowLight, Log, All);

namespace
{
	// Where a plate's face lies before the wall's own (cm): the wall's own shadow does not fall on it, and what is seen of the
	// wall is no further behind it than the light's own allowance.
	constexpr double Proud = 1.5;
	// How thick a plate is where nothing is behind it, and at the least (cm). Thinner than a step of the light's own grid
	// near the eye, it would be missed.
	constexpr double Thick = 45.0, Thin = 7.0;
	// How finely a wall with openings, and a roof or a lane, is cut up (cm); into how many at the most either way; how many
	// plates one flat piece gets at the most; and the smallest a roof or a lane gets besides its first (square cm).
	constexpr double FineWall = 50.0, FineFloor = 100.0, SmallFloor = 5e4;
	constexpr int32 MostCuts = 128, MostOfOne = 24;
	// How far the engine's bounced light reaches (cm): beyond it from where anybody can stand nothing is laid.
	constexpr double Reach = 20000.0;
	// How many a district gets at the most: the smallest go. (Cairo's carved fronts alone come to a hundred thousand.)
	constexpr int32 MostOfAll = 70000;
	// How far apart the plates of uneven ground lie (cm).
	constexpr double Spot = 800.0;
	// The longest a plate may be (cm).
	constexpr double Widest = 6000.0;

	struct FTri
	{
		FVector P[3];
		FVector N;
		double Area;
		int32 V[3];
		int32 Of;
	};

	struct FPlate
	{
		FVector At, N, Along, Up;
		double Wide, High;      // half of each
		FLinearColor Colour;
	};

	// Which triangles are one flat piece.
	class FJoined
	{
	public:
		explicit FJoined(int32 N)
		{
			To.SetNumUninitialized(N);
			for (int32 K = 0; K < N; ++K)
			{
				To[K] = K;
			}
		}
		int32 Root(int32 K)
		{
			while (To[K] != K)
			{
				To[K] = To[To[K]];
				K = To[K];
			}
			return K;
		}
		void Join(int32 A, int32 B) { To[Root(A)] = Root(B); }

	private:
		TArray<int32> To;
	};

	// Every triangle of the level's meshes that is made of one of `Of`, in the world.
	TArray<FTri> Gather(UWorld* World, const TArray<UMaterialInterface*>& Of)
	{
		TArray<FTri> Out;
		TMap<FIntVector, int32> Known;
		for (TActorIterator<AStaticMeshActor> It(World); It; ++It)
		{
			UStaticMesh* M = It->GetStaticMeshComponent()->GetStaticMesh();
			if (!M || !M->GetNumSourceModels() || !M->GetStaticMaterials().ContainsByPredicate([&Of](const FStaticMaterial& S) { return Of.Contains(S.MaterialInterface); }))
			{
				continue;
			}
			FMeshDescription* D = M->GetMeshDescription(0);
			if (!D)
			{
				continue;
			}
			FStaticMeshAttributes A(*D);
			TPolygonGroupAttributesRef<FName> Slot = A.GetPolygonGroupMaterialSlotNames();
			TVertexAttributesRef<FVector3f> Pos = A.GetVertexPositions();
			TVertexInstanceAttributesRef<FVector3f> Nor = A.GetVertexInstanceNormals();
			const FTransform Stands = It->GetActorTransform();
			for (const FPolygonGroupID Group : D->PolygonGroups().GetElementIDs())
			{
				const FStaticMaterial* S = M->GetStaticMaterials().FindByPredicate([&](const FStaticMaterial& X) { return X.ImportedMaterialSlotName == Slot[Group]; });
				const int32 Which = S ? Of.IndexOfByKey(S->MaterialInterface) : INDEX_NONE;
				if (Which == INDEX_NONE)
				{
					continue;
				}
				for (const FTriangleID Tri : D->GetPolygonGroupTriangles(Group))
				{
					FTri T;
					T.Of = Which;
					FVector Looks = FVector::ZeroVector;
					const TArrayView<const FVertexInstanceID> Vs = D->GetTriangleVertexInstances(Tri);
					for (int32 K = 0; K < 3; ++K)
					{
						T.P[K] = Stands.TransformPosition(FVector(Pos[D->GetVertexInstanceVertex(Vs[K])]));
						Looks += Stands.TransformVectorNoScale(FVector(Nor[Vs[K]]));
						const FIntVector At(FMath::RoundToInt32(T.P[K].X), FMath::RoundToInt32(T.P[K].Y), FMath::RoundToInt32(T.P[K].Z));
						T.V[K] = Known.FindOrAdd(At, Known.Num());
					}
					const FVector Face = FVector::CrossProduct(T.P[1] - T.P[0], T.P[2] - T.P[0]);
					T.Area = Face.Size() * 0.5;
					if (T.Area < 1.0)
					{
						continue;
					}
					// (The side it is seen from is the one its corners look to, whichever way round they are.)
					T.N = Face.GetSafeNormal() * (FVector::DotProduct(Face, Looks) < 0.0 ? -1.0 : 1.0);
					Out.Add(T);
				}
			}
		}
		return Out;
	}

	void JoinFlat(const TArray<FTri>& All, FJoined& Joined)
	{
		TArray<TPair<uint64, int32>> Edges;
		Edges.Reserve(All.Num() * 3);
		for (int32 K = 0; K < All.Num(); ++K)
		{
			for (int32 E = 0; E < 3; ++E)
			{
				const uint32 A = All[K].V[E], B = All[K].V[(E + 1) % 3];
				Edges.Emplace(static_cast<uint64>(FMath::Min(A, B)) << 32 | FMath::Max(A, B), K);
			}
		}
		Edges.Sort([](const TPair<uint64, int32>& A, const TPair<uint64, int32>& B) { return A.Key < B.Key; });
		for (int32 From = 0; From < Edges.Num();)
		{
			int32 To = From + 1;
			while (To < Edges.Num() && Edges[To].Key == Edges[From].Key)
			{
				++To;
			}
			for (int32 A = From; A < FMath::Min(To, From + 8); ++A)
			{
				for (int32 B = A + 1; B < FMath::Min(To, From + 8); ++B)
				{
					const FTri &Ta = All[Edges[A].Value], &Tb = All[Edges[B].Value];
					if (Ta.Of == Tb.Of && FVector::DotProduct(Ta.N, Tb.N) > 0.9998)
					{
						Joined.Join(Edges[A].Value, Edges[B].Value);
					}
				}
			}
			From = To;
		}
	}

	// The largest rectangle of full cells there is, by how high each column stands over each row: [x0, x1) by [y0, y1).
	FIntRect Largest(const TArray<bool>& Full, int32 W, int32 H, const FVector2D& Cell)
	{
		FIntRect Best;
		double Most = 0.0;
		TArray<int32> High, Open;
		High.Init(0, W + 1);
		for (int32 Y = 0; Y < H; ++Y)
		{
			Open.Reset();
			for (int32 X = 0; X <= W; ++X)
			{
				High[X] = X < W && Full[Y * W + X] ? High[X] + 1 : 0;
				while (Open.Num() && High[Open.Last()] >= High[X])
				{
					const int32 Its = High[Open.Pop(EAllowShrinking::No)], From = Open.Num() ? Open.Last() + 1 : 0;
					const double Area = Its * Cell.Y * (X - From) * Cell.X;
					if (Area > Most)
					{
						Most = Area;
						Best = FIntRect(From, Y + 1 - Its, X, Y + 1);
					}
				}
				Open.Add(X);
			}
		}
		return Best;
	}

	// The plates of one flat piece: one if it is a rectangle, else the largest that lie in it, one after another. Its openings
	// stay open.
	void Cover(const TArray<FTri>& All, const TArray<int32>& Mine, const FLinearColor& Colour, double Least, TFunctionRef<bool(const FVector&, double)> Stands, TArray<FPlate>& Out)
	{
		FVector N = FVector::ZeroVector, Mid = FVector::ZeroVector, Longest = FVector::ZeroVector;
		double Area = 0.0;
		for (const int32 K : Mine)
		{
			const FTri& T = All[K];
			N += T.N * T.Area;
			Mid += (T.P[0] + T.P[1] + T.P[2]) / 3.0 * T.Area;
			Area += T.Area;
			for (int32 E = 0; E < 3; ++E)
			{
				const FVector L = T.P[(E + 1) % 3] - T.P[E];
				Longest = L.SizeSquared() > Longest.SizeSquared() ? L : Longest;
			}
		}
		if (Area < Least || !N.Normalize())
		{
			return;
		}
		Mid /= Area;
		const bool bWall = FMath::Abs(N.Z) < 0.7;
		// (A wall by the level; what lies flat by its own longest side.)
		const FVector Along = (bWall ? FVector::CrossProduct(FVector::UpVector, N) : Longest - N * FVector::DotProduct(Longest, N)).GetSafeNormal();
		const FVector Up = FVector::CrossProduct(N, Along);
		FBox2D Room(ForceInit);
		double Off = 0.0;
		TArray<FVector2D> Flat;
		Flat.Reserve(Mine.Num() * 3);
		for (const int32 K : Mine)
		{
			for (const FVector& P : All[K].P)
			{
				const FVector D = P - Mid;
				Room += Flat.Add_GetRef(FVector2D(FVector::DotProduct(D, Along), FVector::DotProduct(D, Up)));
				Off = FMath::Max(Off, FVector::DotProduct(D, N));
			}
		}
		const FVector2D Size = Room.GetSize();
		if (Size.GetMin() < 20.0)
		{
			return;
		}
		const double Step = bWall ? FineWall : FineFloor;
		const int32 W = FMath::Clamp(FMath::CeilToInt32(Size.X / Step), 1, MostCuts), H = FMath::Clamp(FMath::CeilToInt32(Size.Y / Step), 1, MostCuts);
		const FVector2D Cell(Size.X / W, Size.Y / H);
		TArray<bool> Full;
		Full.Init(false, W * H);
		for (int32 K = 0; K < Flat.Num(); K += 3)
		{
			const FVector2D &A = Flat[K], &B = Flat[K + 1], &C = Flat[K + 2];
			const double Whole = FVector2D::CrossProduct(B - A, C - A);
			if (FMath::Abs(Whole) < 1.0)
			{
				continue;
			}
			const FVector2D Lo = (FVector2D::Min(A, FVector2D::Min(B, C)) - Room.Min) / Cell, Hi = (FVector2D::Max(A, FVector2D::Max(B, C)) - Room.Min) / Cell;
			for (int32 Y = FMath::Max(0, FMath::FloorToInt32(Lo.Y)); Y <= FMath::Min(H - 1, FMath::FloorToInt32(Hi.Y)); ++Y)
			{
				for (int32 X = FMath::Max(0, FMath::FloorToInt32(Lo.X)); X <= FMath::Min(W - 1, FMath::FloorToInt32(Hi.X)); ++X)
				{
					const FVector2D P = Room.Min + FVector2D(X + 0.5, Y + 0.5) * Cell;
					const double U = FVector2D::CrossProduct(B - A, P - A) / Whole, V = FVector2D::CrossProduct(P - A, C - A) / Whole;
					Full[Y * W + X] |= U >= -1e-4 && V >= -1e-4 && U + V <= 1.0001;
				}
			}
		}
		for (int32 Many = 0; Many < MostOfOne; ++Many)
		{
			const FIntRect R = Largest(Full, W, H, Cell);
			const FBox2D B(Room.Min + FVector2D(R.Min) * Cell, Room.Min + FVector2D(R.Max) * Cell);
			if (R.Area() <= 0 || B.GetArea() < (Many ? FMath::Max(Least, bWall ? 0.0 : SmallFloor) : Least * 0.7) || B.GetSize().GetMin() < (bWall ? 25.0 : 60.0))
			{
				return;
			}
			// (Open ground is one face for kilometres: in pieces the light can tell apart.)
			const FVector2D Whole = B.GetSize();
			const int32 Nx = FMath::CeilToInt32(Whole.X / Widest), Ny = FMath::CeilToInt32(Whole.Y / Widest);
			for (int32 K = 0; K < Nx * Ny; ++K)
			{
				const FVector2D One(Whole.X / Nx, Whole.Y / Ny), C = B.Min + One * FVector2D(K % Nx + 0.5, K / Nx + 0.5);
				const FVector At = Mid + Along * C.X + Up * C.Y + N * Off;
				if (Stands(At, One.Size() * 0.5))
				{
					Out.Add({At, N, Along, Up, One.X * 0.5, One.Y * 0.5, Colour});
				}
			}
			for (int32 Y = R.Min.Y; Y < R.Max.Y; ++Y)
			{
				for (int32 X = R.Min.X; X < R.Max.X; ++X)
				{
					Full[Y * W + X] = false;
				}
			}
		}
	}

	// The plates of ground that is not flat: one to every few metres of it, lying as the ground does there.
	void Drape(const TArray<FTri>& All, const TArray<FLinearColor>& Tops, const TArray<bool>& Uneven, TArray<FPlate>& Out)
	{
		struct FSpot
		{
			FVector N = FVector::ZeroVector, P = FVector::ZeroVector;
			FLinearColor C = FLinearColor(0.f, 0.f, 0.f, 0.f);
			double Area = 0.0;
		};
		TMap<FIntVector, FSpot> Spots;
		for (const FTri& T : All)
		{
			if (Uneven[T.Of] && T.N.Z > 0.5)
			{
				const FVector Mid = (T.P[0] + T.P[1] + T.P[2]) / 3.0;
				FSpot& S = Spots.FindOrAdd(FIntVector(FMath::FloorToInt32(Mid.X / Spot), FMath::FloorToInt32(Mid.Y / Spot), FMath::FloorToInt32(Mid.Z / Spot)));
				S.N += T.N * T.Area;
				S.P += Mid * T.Area;
				S.C += Tops[T.Of] * static_cast<float>(T.Area);
				S.Area += T.Area;
			}
		}
		for (const TPair<FIntVector, FSpot>& It : Spots)
		{
			const FSpot& S = It.Value;
			const FVector N = S.N.GetSafeNormal();
			const double Half = 0.5 * FMath::Min(Spot * 1.06, FMath::Sqrt(S.Area));
			if (Half > 120.0 && N.Z > 0.5)
			{
				const FVector Up = FVector::CrossProduct(N, FVector::CrossProduct(FVector::YAxisVector, N).GetSafeNormal());
				Out.Add({S.P / S.Area + N * 3.0, N, FVector::CrossProduct(Up, N), Up, Half, Half, S.C * static_cast<float>(1.0 / S.Area)});
			}
		}
	}

	// How far behind each plate's face the other face of the same wall is (or a floor's ceiling below): no plate comes out there.
	TArray<double> Depths(const TArray<FPlate>& All)
	{
		const auto Key = [](const FVector& N)
		{
			return FMath::Abs(N.Z) > 0.7 ? FIntPoint(N.Z > 0.0 ? 1000 : -1000, 0) : FIntPoint(FMath::RoundToInt32(FMath::RadiansToDegrees(FMath::Atan2(N.Y, N.X)) / 3.0 + 120.0) % 120, 1);
		};
		TMap<FIntPoint, TArray<int32>> Looking;
		for (int32 K = 0; K < All.Num(); ++K)
		{
			Looking.FindOrAdd(Key(All[K].N)).Add(K);
		}
		TArray<double> Out;
		Out.Init(Thick, All.Num());
		for (int32 K = 0; K < All.Num(); ++K)
		{
			const FPlate& P = All[K];
			const FIntPoint To = Key(-P.N);
			for (int32 Near = -1; Near <= 1; ++Near)
			{
				const TArray<int32>* Others = To.Y ? Looking.Find(FIntPoint((To.X + Near + 120) % 120, 1)) : Near == 0 ? Looking.Find(To) : nullptr;
				for (const int32 J : Others ? *Others : TArray<int32>())
				{
					const FPlate& Q = All[J];
					const FVector D = P.At - Q.At;
					const double Gap = FVector::DotProduct(D, P.N);
					if (Gap < 2.0 || Gap > Thick * 2.0 || FVector::DotProduct(P.N, Q.N) > -0.99)
					{
						continue;
					}
					const double A = FMath::Abs(FVector::DotProduct(Q.Along, P.Along)), B = FMath::Abs(FVector::DotProduct(Q.Up, P.Along));
					if (FMath::Abs(FVector::DotProduct(D, P.Along)) < P.Wide + Q.Wide * A + Q.High * B - 5.0
						&& FMath::Abs(FVector::DotProduct(D, P.Up)) < P.High + Q.High * A + Q.Wide * B - 5.0)
					{
						Out[K] = FMath::Min(Out[K], FMath::Max(Thin, Gap * 0.5 + Proud));
					}
				}
			}
		}
		return Out;
	}
}

UStaticMesh* UWowLightLibrary::MakePlate(const FString& Package, UMaterialInterface* Look)
{
	UPackage* P = CreatePackage(*Package);
	P->FullyLoad();
	const FString Name = FPackageName::GetShortName(Package);
	UStaticMesh* M = FindObject<UStaticMesh>(P, *Name);
	if (!M)
	{
		M = NewObject<UStaticMesh>(P, *Name, RF_Public | RF_Standalone);
		FAssetRegistryModule::AssetCreated(M);
	}
	M->SetNumSourceModels(0);
	M->GetStaticMaterials().Reset();
	M->GetStaticMaterials().Add(FStaticMaterial(Look, TEXT("Plate"), TEXT("Plate")));
	FMeshDescription D;
	FStaticMeshAttributes A(D);
	A.Register();
	const FPolygonGroupID Group = D.CreatePolygonGroup();
	A.GetPolygonGroupMaterialSlotNames()[Group] = TEXT("Plate");
	for (int32 Axis = 0; Axis < 3; ++Axis)
	{
		for (const float Side : {-50.f, 50.f})
		{
			FVertexInstanceID I[4];
			for (int32 K = 0; K < 4; ++K)
			{
				FVector3f At;
				At[Axis] = Side;
				At[(Axis + 1) % 3] = K == 1 || K == 2 ? 50.f : -50.f;
				At[(Axis + 2) % 3] = K >= 2 ? 50.f : -50.f;
				const FVertexID V = D.CreateVertex();
				A.GetVertexPositions()[V] = At;
				I[K] = D.CreateVertexInstance(V);
				FVector3f N = FVector3f::ZeroVector;
				N[Axis] = FMath::Sign(Side);
				A.GetVertexInstanceNormals()[I[K]] = N;
			}
			// (Seen from outside, clockwise.)
			const int32 B = Side > 0.f ? 2 : 1, C = Side > 0.f ? 1 : 2, E = Side > 0.f ? 3 : 2, F = Side > 0.f ? 2 : 3;
			D.CreateTriangle(Group, {I[0], I[B], I[C]});
			D.CreateTriangle(Group, {I[0], I[E], I[F]});
		}
	}
	FStaticMeshSourceModel& Source = M->AddSourceModel();
	Source.BuildSettings.bRecomputeNormals = false;
	Source.BuildSettings.bRecomputeTangents = true;
	Source.BuildSettings.bUseMikkTSpace = false;
	Source.BuildSettings.bGenerateLightmapUVs = false;
	*M->CreateMeshDescription(0) = MoveTemp(D);
	M->CommitMeshDescription(0);
	WowTellSections(M);
	FMeshNaniteSettings Nanite = M->GetNaniteSettings();
	Nanite.bEnabled = true;
	M->SetNaniteSettings(Nanite);
	M->SetLightingGuid();
	M->CreateBodySetup();
	M->GetBodySetup()->AggGeom.EmptyElements();
	M->bSupportRayTracing = false;
	M->bGenerateMeshDistanceField = true;
	M->PostEditChange();
	FStaticMeshCompilingManager::Get().FinishAllCompilation();
	M->MarkPackageDirty();
	UEditorLoadingAndSavingUtils::SavePackages({P}, false);
	return M;
}

FString UWowLightLibrary::LayPlates(UStaticMesh* Plate, const TArray<UMaterialInterface*>& Of, const TArray<FLinearColor>& Walls, const TArray<FLinearColor>& Tops,
	const TArray<bool>& Uneven, FVector Middle, FVector Half, double Least)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	if (!World || !Plate || Of.Num() != Walls.Num() || Of.Num() != Tops.Num() || Of.Num() != Uneven.Num())
	{
		return TEXT("nothing laid: no level, no plate, or not a colour for each");
	}
	const TArray<FTri> All = Gather(World, Of);
	FJoined Joined(All.Num());
	JoinFlat(All, Joined);
	TMap<int32, TArray<int32>> Pieces;
	for (int32 K = 0; K < All.Num(); ++K)
	{
		Pieces.FindOrAdd(Joined.Root(K)).Add(K);
	}
	TArray<FPlate> Laid;
	const auto Stands = [&](const FVector& At, double Round)
	{
		const FVector Away = (At - Middle).GetAbs() - Half;
		return FMath::Max(Away.X, Away.Y) < Reach + Round;
	};
	Drape(All, Tops, Uneven, Laid);
	Laid.RemoveAll([&Stands](const FPlate& P) { return !Stands(P.At, P.Wide); });
	for (const TPair<int32, TArray<int32>>& It : Pieces)
	{
		const FTri& First = All[It.Key];
		if (Uneven[First.Of] && First.N.Z > 0.5)
		{
			continue;
		}
		const FVector Off = (First.P[0] - Middle).GetAbs() - Half;
		const double Smallest = Least * 1e4 * (FMath::Max(Off.X, Off.Y) > 0.0 ? 10.0 : 1.0);
		Cover(All, It.Value, First.N.Z > 0.7 ? Tops[First.Of] : Walls[First.Of], Smallest, Stands, Laid);
	}
	if (Laid.Num() > MostOfAll)
	{
		// (Where nobody stands a wall has to be six times as large to count.)
		const auto Worth = [&](const FPlate& P)
		{
			const FVector Away = (P.At - Middle).GetAbs() - Half;
			return P.Wide * P.High * 4e-4 * (FMath::Max(Away.X, Away.Y) > 0.0 ? 1.0 / 6.0 : 1.0);
		};
		Laid.Sort([&Worth](const FPlate& A, const FPlate& B) { return Worth(A) > Worth(B); });
		UE_LOG(LogWowLight, Display, TEXT("%d plates come to more than %d: those under %.1f square metres left out"), Laid.Num(), MostOfAll, Worth(Laid[MostOfAll]));
		Laid.SetNum(MostOfAll);
	}
	const TArray<double> Deep = Depths(Laid);

	const FString Path = UWowLightPlates::PathFor(World->GetOutermost()->GetName()), Name = FPackageName::GetShortName(Path);
	UPackage* Package = CreatePackage(*Path);
	Package->FullyLoad();
	UWowLightPlates* Kept = FindObject<UWowLightPlates>(Package, *Name);
	if (!Kept)
	{
		Kept = NewObject<UWowLightPlates>(Package, *Name, RF_Public | RF_Standalone);
		FAssetRegistryModule::AssetCreated(Kept);
	}
	Kept->Plate = Plate;
	Kept->At.Reset(Laid.Num());
	Kept->Turn.Reset(Laid.Num());
	Kept->Size.Reset(Laid.Num());
	Kept->Colour.Reset(Laid.Num());
	double Square = 0.0;
	for (int32 K = 0; K < Laid.Num(); ++K)
	{
		const FPlate& P = Laid[K];
		Kept->At.Emplace(P.At + P.N * (Proud - Deep[K] * 0.5));
		Kept->Turn.Emplace(FMatrix(P.N, P.Along, P.Up, FVector::ZeroVector).ToQuat());
		Kept->Size.Emplace(FVector(Deep[K], P.Wide * 2.0, P.High * 2.0) / 100.0);
		Kept->Colour.Add(P.Colour.ToFColorSRGB());
		Square += P.Wide * P.High * 4e-4;
	}
	Package->MarkPackageDirty();
	const bool bSaved = UEditorLoadingAndSavingUtils::SavePackages({Package}, false);
	UE_LOG(LogWowLight, Display, TEXT("%d look up, %d down, %d are under two square metres"), static_cast<int32>(Algo::CountIf(Laid, [](const FPlate& P) { return P.N.Z > 0.7; })),
		static_cast<int32>(Algo::CountIf(Laid, [](const FPlate& P) { return P.N.Z < -0.7; })), static_cast<int32>(Algo::CountIf(Laid, [](const FPlate& P) { return P.Wide * P.High < 5000.0; })));
	const FString Said = FString::Printf(TEXT("%d triangles in %d flat pieces: %d plates over %.0f square metres, %d of them thin, saved: %s"),
		All.Num(), Pieces.Num(), Laid.Num(), Square, static_cast<int32>(Algo::CountIf(Deep, [](double D) { return D < Thick - 0.1; })), bSaved ? TEXT("yes") : TEXT("NO"));
	UE_LOG(LogWowLight, Display, TEXT("%s"), *Said);
	return Said;
}
