#include "WowLookLibrary.h"

#include "AssetRegistry/AssetRegistryModule.h"
#include "Async/ParallelFor.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Editor.h"
#include "Engine/StaticMesh.h"
#include "Engine/Texture2D.h"
#include "Engine/World.h"
#include "FileHelpers.h"
#include "WowCityLibrary.h"
#include "WowFacades.h"

DEFINE_LOG_CATEGORY_STATIC(LogWowLook, Log, All);

namespace
{
	// The square of the distance to the nearest marked point along one line of `N` (Felzenszwalb and
	// Huttenlocher's lower envelope of parabolas).
	void Nearest(const float* F, float* D, int32 N, TArray<int32>& V, TArray<float>& Z)
	{
		V.SetNumUninitialized(N);
		Z.SetNumUninitialized(N + 1);
		int32 K = 0;
		V[0] = 0;
		Z[0] = -MAX_flt;
		Z[1] = MAX_flt;
		for (int32 Q = 1; Q < N; ++Q)
		{
			const auto Cross = [F, Q](int32 P) { return ((F[Q] + static_cast<float>(Q) * Q) - (F[P] + static_cast<float>(P) * P)) / (2.f * static_cast<float>(Q - P)); };
			float S = Cross(V[K]);
			while (S <= Z[K])
			{
				--K;
				S = Cross(V[K]);
			}
			++K;
			V[K] = Q;
			Z[K] = S;
			Z[K + 1] = MAX_flt;
		}
		K = 0;
		for (int32 Q = 0; Q < N; ++Q)
		{
			while (Z[K + 1] < static_cast<float>(Q))
			{
				++K;
			}
			D[Q] = FMath::Square(static_cast<float>(Q - V[K])) + F[V[K]];
		}
	}

	// From 0 on the marked cells and a great number elsewhere, to each cell's distance (in cells).
	void Distances(TArray<float>& G, int32 N)
	{
		ParallelFor(N, [&G, N](int32 X)
		{
			TArray<float> F, D, Z;
			TArray<int32> V;
			F.SetNumUninitialized(N);
			D.SetNumUninitialized(N);
			for (int32 Y = 0; Y < N; ++Y)
			{
				F[Y] = G[Y * N + X];
			}
			Nearest(F.GetData(), D.GetData(), N, V, Z);
			for (int32 Y = 0; Y < N; ++Y)
			{
				G[Y * N + X] = D[Y];
			}
		});
		ParallelFor(N, [&G, N](int32 Y)
		{
			TArray<float> D, Z;
			TArray<int32> V;
			D.SetNumUninitialized(N);
			Nearest(&G[Y * N], D.GetData(), N, V, Z);
			for (int32 X = 0; X < N; ++X)
			{
				G[Y * N + X] = FMath::Sqrt(D[X]);
			}
		});
	}

	// A running mean over a square of 2R + 1 cells, both ways.
	void Blur(TArray<float>& G, int32 N, int32 R)
	{
		for (int32 Pass = 0; Pass < 2; ++Pass)
		{
			const int32 Along = Pass ? N : 1, Over = Pass ? 1 : N;
			ParallelFor(N, [&G, N, R, Along, Over](int32 L)
			{
				TArray<float> Line;
				Line.SetNumUninitialized(N);
				float Sum = 0.f;
				for (int32 K = -R; K <= R; ++K)
				{
					Sum += G[L * Over + FMath::Clamp(K, 0, N - 1) * Along];
				}
				for (int32 K = 0; K < N; ++K)
				{
					Line[K] = Sum / static_cast<float>(2 * R + 1);
					Sum += G[L * Over + FMath::Min(K + R + 1, N - 1) * Along] - G[L * Over + FMath::Max(K - R, 0) * Along];
				}
				for (int32 K = 0; K < N; ++K)
				{
					G[L * Over + K * Along] = Line[K];
				}
			});
		}
	}
}

UTexture2D* UWowLookLibrary::DrawPlan(const FString& PlanFile, const FString& Package, const FString& Name, float X, float Z, float Half, int32 Side)
{
	FWowPlan Plan;
	if (Side < 64 || Half <= 0.f || !Plan.Load(PlanFile))
	{
		UE_LOG(LogWowLook, Error, TEXT("No plan in %s"), *PlanFile);
		return nullptr;
	}
	const int32 N = Side;
	const float Metre = static_cast<float>(N) / (2.f * Half);
	const FVector2f Corner(X - Half, Z - Half);
	const auto Cell = [&Corner, Metre](const FVector2f& P) { return (P - Corner) * Metre - 0.5f; };

	// The houses filled in, row by row.
	TArray<uint8> Built;
	Built.SetNumZeroed(N * N);
	for (const FWowPlan::FBuilding& B : Plan.Buildings)
	{
		TArray<FVector2f> P;
		float Low = MAX_flt, High = -MAX_flt;
		for (const FVector2f& Q : B.Poly)
		{
			P.Add(Cell(Q));
			Low = FMath::Min(Low, P.Last().Y);
			High = FMath::Max(High, P.Last().Y);
		}
		TArray<float> Cuts;
		for (int32 Y = FMath::Max(0, FMath::CeilToInt32(Low)); Y <= FMath::Min(N - 1, FMath::FloorToInt32(High)); ++Y)
		{
			Cuts.Reset();
			for (int32 I = 0, J = P.Num() - 1; I < P.Num(); J = I++)
			{
				if ((P[I].Y > Y) != (P[J].Y > Y))
				{
					Cuts.Add((P[J].X - P[I].X) * (Y - P[I].Y) / (P[J].Y - P[I].Y) + P[I].X);
				}
			}
			Cuts.Sort();
			for (int32 K = 0; K + 1 < Cuts.Num(); K += 2)
			{
				for (int32 C = FMath::Max(0, FMath::CeilToInt32(Cuts[K])); C <= FMath::Min(N - 1, FMath::FloorToInt32(Cuts[K + 1])); ++C)
				{
					Built[Y * N + C] = 1;
				}
			}
		}
	}
	TArray<float> Out, In, Close;
	Out.SetNumUninitialized(N * N);
	In.SetNumUninitialized(N * N);
	Close.SetNumUninitialized(N * N);
	for (int32 K = 0; K < N * N; ++K)
	{
		Out[K] = Built[K] ? 0.f : 1e9f;
		In[K] = Built[K] ? 1e9f : 0.f;
		Close[K] = Built[K];
	}
	Distances(Out, N);
	Distances(In, N);
	for (int32 Pass = 0; Pass < 2; ++Pass)
	{
		Blur(Close, N, FMath::RoundToInt32(4.f * Metre));
	}

	// The streets: how far across one a cell is, and how much it is used; the busier of two keeps it.
	TArray<float> Over, Used;
	Over.Init(1.f, N * N);
	Used.Init(0.f, N * N);
	for (const FWowPlan::FStreet& S : Plan.Streets)
	{
		const float Reach = FMath::Max(S.Width * 0.5f, 1.2f) * Metre;
		for (int32 I = 0; I + 1 < S.Pts.Num(); ++I)
		{
			const FVector2f A = Cell(S.Pts[I]), B = Cell(S.Pts[I + 1]), D = B - A;
			const float Long = FMath::Max(D.SizeSquared(), 1e-4f);
			for (int32 Y = FMath::Max(0, FMath::FloorToInt32(FMath::Min(A.Y, B.Y) - Reach)); Y <= FMath::Min(N - 1, FMath::CeilToInt32(FMath::Max(A.Y, B.Y) + Reach)); ++Y)
			{
				for (int32 C = FMath::Max(0, FMath::FloorToInt32(FMath::Min(A.X, B.X) - Reach)); C <= FMath::Min(N - 1, FMath::CeilToInt32(FMath::Max(A.X, B.X) + Reach)); ++C)
				{
					const FVector2f P(static_cast<float>(C), static_cast<float>(Y));
					const float T = FMath::Clamp(FVector2f::DotProduct(P - A, D) / Long, 0.f, 1.f);
					const float Off = (P - (A + D * T)).Size() / Reach;
					if (Off < 1.f)
					{
						const int32 K = Y * N + C;
						if (S.Rank > Used[K] + 0.01f || Off < Over[K])
						{
							Over[K] = Used[K] > S.Rank + 0.01f ? Over[K] : Off;
							Used[K] = FMath::Max(Used[K], S.Rank);
						}
					}
				}
			}
		}
	}
	Blur(Used, N, FMath::RoundToInt32(0.8f * Metre));

	UPackage* P = CreatePackage(*(Package / Name));
	P->FullyLoad();
	UTexture2D* T = FindObject<UTexture2D>(P, *Name);
	if (!T)
	{
		T = NewObject<UTexture2D>(P, *Name, RF_Public | RF_Standalone);
		FAssetRegistryModule::AssetCreated(T);
	}
	T->PreEditChange(nullptr);
	T->Source.Init(N, N, 1, 1, TSF_BGRA8);
	uint8* To = T->Source.LockMip(0);
	const auto Byte = [](float V) { return static_cast<uint8>(FMath::Clamp(FMath::RoundToInt32(V * 255.f), 0, 255)); };
	for (int32 K = 0; K < N * N; ++K)
	{
		const float Off = (Built[K] ? 0.5f - In[K] : Out[K] - 0.5f) / Metre;
		To[K * 4 + 2] = Byte(0.5f + Off / 16.f);
		To[K * 4 + 1] = Byte(Over[K]);
		To[K * 4] = Byte(Used[K]);
		To[K * 4 + 3] = Byte(Close[K]);
	}
	T->Source.UnlockMip(0);
	T->SRGB = false;
	T->CompressionSettings = TC_BC7;
	T->AddressX = T->AddressY = TA_Clamp;
	T->VirtualTextureStreaming = false;
	T->PostEditChange();
	T->MarkPackageDirty();
	UEditorLoadingAndSavingUtils::SavePackages({P}, true);
	return T;
}

TArray<UStaticMesh*> UWowLookLibrary::MakeMeshes(const FString& File, const FString& Package, const TArray<UMaterialInterface*>& Materials, bool bKeepThin)
{
	return UWowCityLibrary::MeshesFrom(File, Package, Materials, bKeepThin);
}

void UWowLookLibrary::Strew(UStaticMesh* Mesh, const TArray<FTransform>& At, const TArray<float>& Numbers, const FString& Label, const FString& Folder, float CullMetres, bool bShadow)
{
	UWorld* World = GEditor ? GEditor->GetEditorWorldContext().World() : nullptr;
	if (!World || !Mesh || At.Num() == 0)
	{
		return;
	}
	AActor* A = World->SpawnActor<AActor>();
	USceneComponent* Root = NewObject<USceneComponent>(A, TEXT("Root"), RF_Transactional);
	A->SetRootComponent(Root);
	A->AddInstanceComponent(Root);
	Root->SetMobility(EComponentMobility::Static);
	Root->RegisterComponent();
	A->SetActorLabel(Label);
	A->SetFolderPath(FName(*Folder));
	UInstancedStaticMeshComponent* C = NewObject<UInstancedStaticMeshComponent>(A, NAME_None, RF_Transactional);
	C->SetMobility(EComponentMobility::Static);
	C->SetStaticMesh(Mesh);
	C->SetupAttachment(Root);
	A->AddInstanceComponent(C);
	C->RegisterComponent();
	C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	C->SetCanEverAffectNavigation(false);
	C->SetCastShadow(bShadow);
	C->SetCullDistances(0, FMath::RoundToInt32(CullMetres * 100.f));
	const bool bNumbers = Numbers.Num() == At.Num() * 4;
	if (bNumbers)
	{
		C->SetNumCustomDataFloats(4);
	}
	C->AddInstances(At, false, true);
	for (int32 K = 0; bNumbers && K < At.Num(); ++K)
	{
		C->SetCustomData(K, MakeArrayView(&Numbers[K * 4], 4));
	}
}
