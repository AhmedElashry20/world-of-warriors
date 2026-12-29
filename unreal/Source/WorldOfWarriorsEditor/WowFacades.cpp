#include "WowFacades.h"

#include "Dom/JsonObject.h"
#include "Misc/FileHelper.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"

namespace
{
	constexpr float Parapet = 0.7f;     // (city_map.gd PARAPET)

	// From window to window along a wall, by the style's name (city_map.gd WINDOWS).
	float BayOf(const FString& Style)
	{
		static const TMap<FString, float> Bays = {{TEXT("najdi"), 3.6f}, {TEXT("gulf"), 3.2f}, {TEXT("cairene"), 3.f}, {TEXT("damascene"), 3.2f},
			{TEXT("gulf_modern"), 3.f}, {TEXT("hijazi"), 3.f}, {TEXT("baghdadi"), 3.2f}, {TEXT("maghrebi"), 3.4f}};
		const float* B = Bays.Find(Style);
		return B ? *B : 3.2f;
	}

	FVector2f Flat(const FVector3f& P) { return FVector2f(P.X, P.Z); }

	TArray<FVector2f> Points(const TArray<TSharedPtr<FJsonValue>>& From)
	{
		TArray<FVector2f> Out;
		for (const TSharedPtr<FJsonValue>& V : From)
		{
			const TArray<TSharedPtr<FJsonValue>>& P = V->AsArray();
			if (P.Num() >= 2)
			{
				Out.Add(FVector2f(static_cast<float>(P[0]->AsNumber()), static_cast<float>(P[1]->AsNumber())));
			}
		}
		return Out;
	}

	bool Inside(const TArray<FVector2f>& Poly, const FVector2f& P)
	{
		bool bIn = false;
		for (int32 I = 0, J = Poly.Num() - 1; I < Poly.Num(); J = I++)
		{
			const FVector2f& A = Poly[I];
			const FVector2f& B = Poly[J];
			if ((A.Y > P.Y) != (B.Y > P.Y) && P.X < (B.X - A.X) * (P.Y - A.Y) / (B.Y - A.Y) + A.X)
			{
				bIn = !bIn;
			}
		}
		return bIn;
	}

	// The wall shader's own "across" for a face of this normal (WowCity.ush, WowFrame).
	FVector2f Across(const FVector3f& N)
	{
		return FMath::Abs(N.X) >= FMath::Abs(N.Z) ? FVector2f(0.f, N.X > 0.f ? -1.f : 1.f) : FVector2f(N.Z > 0.f ? 1.f : -1.f, 0.f);
	}
}

bool FWowPlan::Load(const FString& File)
{
	FString Text;
	TSharedPtr<FJsonObject> Plan;
	if (!FFileHelper::LoadFileToString(Text, *File) || !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Plan) || !Plan)
	{
		return false;
	}
	for (const TSharedPtr<FJsonValue>& V : Plan->GetArrayField(TEXT("buildings")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		FBuilding B;
		B.Poly = Points(O->GetArrayField(TEXT("poly")));
		if (B.Poly.Num() < 3)
		{
			continue;
		}
		B.Height = static_cast<float>(O->GetNumberField(TEXT("height")));
		B.Levels = FMath::Clamp(O->GetIntegerField(TEXT("levels")), 1, 60);
		const FString Kind = O->GetStringField(TEXT("kind"));
		B.bMonument = Kind != TEXT("house") && Kind != TEXT("commercial") && Kind != TEXT("public");
		FVector2f Mid = FVector2f::ZeroVector;
		for (const FVector2f& P : B.Poly)
		{
			Mid += P / static_cast<float>(B.Poly.Num());
		}
		B.Seed = static_cast<int32>(HashCombineFast(GetTypeHash(FMath::RoundToInt32(Mid.X * 3.f)), GetTypeHash(FMath::RoundToInt32(Mid.Y * 3.f)) * 2654435761u) % WowFacadeCode::Seeds);
		Buildings.Add(MoveTemp(B));
	}
	for (const TSharedPtr<FJsonValue>& V : Plan->GetArrayField(TEXT("streets")))
	{
		const TSharedPtr<FJsonObject> O = V->AsObject();
		FStreet S;
		S.Pts = Points(O->GetArrayField(TEXT("pts")));
		S.Width = static_cast<float>(O->GetNumberField(TEXT("width")));
		const FString Kind = O->GetStringField(TEXT("kind"));
		S.Rank = Kind.StartsWith(TEXT("motorway")) || Kind.StartsWith(TEXT("trunk")) || Kind.StartsWith(TEXT("primary")) ? 1.f
			: Kind.StartsWith(TEXT("secondary")) || Kind.StartsWith(TEXT("tertiary")) ? 0.8f
			: Kind == TEXT("residential") || Kind == TEXT("unclassified") || Kind == TEXT("living_street") ? 0.55f
			: Kind == TEXT("service") || Kind == TEXT("pedestrian") ? 0.4f : 0.2f;
		if (S.Pts.Num() >= 2)
		{
			Streets.Add(MoveTemp(S));
		}
	}

	for (int32 B = 0; B < Buildings.Num(); ++B)
	{
		const TArray<FVector2f>& Poly = Buildings[B].Poly;
		float Area = 0.f;
		FBox2f Box(ForceInit);
		for (int32 I = 0; I < Poly.Num(); ++I)
		{
			Area += FVector2f::CrossProduct(Poly[I], Poly[(I + 1) % Poly.Num()]);
			Box += Poly[I];
		}
		for (int32 X = FMath::FloorToInt32(Box.Min.X / Cell); X <= FMath::FloorToInt32(Box.Max.X / Cell); ++X)
		{
			for (int32 Z = FMath::FloorToInt32(Box.Min.Y / Cell); Z <= FMath::FloorToInt32(Box.Max.Y / Cell); ++Z)
			{
				BuildingsIn.FindOrAdd(FIntPoint(X, Z)).Add(B);
			}
		}
		const float Way = Area > 0.f ? 1.f : -1.f;
		// Whether the outline turns outwards at a point (a corner that stands out into the street).
		const auto Stands = [&Poly, Way](int32 At)
		{
			const int32 N = Poly.Num();
			const FVector2f In = (Poly[At % N] - Poly[(At + N - 1) % N]).GetSafeNormal(), On = (Poly[(At + 1) % N] - Poly[At % N]).GetSafeNormal();
			return FVector2f::CrossProduct(In, On) * Way > 0.35f;
		};
		for (int32 I = 0; I < Poly.Num(); ++I)
		{
			const FVector2f A = Poly[I], Q = Poly[(I + 1) % Poly.Num()];
			FEdge E;
			E.Building = B;
			E.A = A;
			E.Length = (Q - A).Size();
			if (E.Length < 0.2f)
			{
				continue;
			}
			E.Along = (Q - A) / E.Length;
			E.Out = FVector2f(E.Along.Y, -E.Along.X) * Way;
			E.bFirst = Stands(I);
			E.bLast = Stands(I + 1);
			const int32 K = Edges.Add(E);
			const int32 Steps = FMath::CeilToInt32(E.Length / (Cell * 0.5f));
			for (int32 S = 0; S <= Steps; ++S)
			{
				const FVector2f P = FMath::Lerp(A, Q, static_cast<float>(S) / Steps);
				EdgesIn.FindOrAdd(FIntPoint(FMath::FloorToInt32(P.X / Cell), FMath::FloorToInt32(P.Y / Cell))).AddUnique(K);
			}
		}
	}
	return Buildings.Num() > 0;
}

int32 FWowPlan::EdgeAt(const FVector2f& P, const FVector2f& N, float& OutAlong) const
{
	const FIntPoint At(FMath::FloorToInt32(P.X / Cell), FMath::FloorToInt32(P.Y / Cell));
	int32 Found = INDEX_NONE;
	float Nearest = 0.95f;              // (Tripoli's upper floors stand that far out over the lane)
	for (int32 X = -1; X <= 1; ++X)
	{
		for (int32 Z = -1; Z <= 1; ++Z)
		{
			const TArray<int32>* In = EdgesIn.Find(At + FIntPoint(X, Z));
			for (const int32 K : In ? *In : TArray<int32>())
			{
				const FEdge& E = Edges[K];
				const float Turned = FVector2f::DotProduct(E.Out, N);
				if (FMath::Abs(Turned) < 0.97f)
				{
					continue;
				}
				const float U = FVector2f::DotProduct(P - E.A, E.Along);
				if (U < -0.1f || U > E.Length + 0.1f)
				{
					continue;
				}
				// (A wall between two houses is each one's own: the one that looks this way first.)
				const float Off = FMath::Abs(FVector2f::DotProduct(P - E.A, E.Out)) + (Turned < 0.f ? 0.12f : 0.f);
				if (Off < Nearest)
				{
					Nearest = Off;
					Found = K;
					OutAlong = U;
				}
			}
		}
	}
	return Found;
}

int32 FWowPlan::BuildingAt(const FVector2f& P) const
{
	const TArray<int32>* In = BuildingsIn.Find(FIntPoint(FMath::FloorToInt32(P.X / Cell), FMath::FloorToInt32(P.Y / Cell)));
	for (const int32 B : In ? *In : TArray<int32>())
	{
		if (Inside(Buildings[B].Poly, P))
		{
			return B;
		}
	}
	return INDEX_NONE;
}

int32 FWowPlan::NearestEdge(const FVector2f& P, float Reach) const
{
	const FIntPoint At(FMath::FloorToInt32(P.X / Cell), FMath::FloorToInt32(P.Y / Cell));
	int32 Found = INDEX_NONE;
	float Nearest = Reach;
	for (int32 X = -1; X <= 1; ++X)
	{
		for (int32 Z = -1; Z <= 1; ++Z)
		{
			const TArray<int32>* In = EdgesIn.Find(At + FIntPoint(X, Z));
			for (const int32 K : In ? *In : TArray<int32>())
			{
				const FEdge& E = Edges[K];
				const float U = FMath::Clamp(FVector2f::DotProduct(P - E.A, E.Along), 0.f, E.Length);
				const float Off = (P - E.A - E.Along * U).Size();
				if (Off < Nearest)
				{
					Nearest = Off;
					Found = K;
				}
			}
		}
	}
	return Found;
}

// (Each face its own corners: two walls of a building share one, and are different walls.)
void FWowPlan::Unshare(FWowWallSection& W, bool bPlaces)
{
	TArray<FVector3f> V, N;
	TArray<FVector2f> Uv, Uv2;
	TArray<FColor> C;
	V.Reserve(W.I->Num());
	N.Reserve(W.I->Num());
	C.Reserve(W.I->Num());
	for (const int32 J : *W.I)
	{
		V.Add((*W.V)[J]);
		N.Add((*W.N)[J]);
		C.Add((*W.C)[J]);
		if (bPlaces)
		{
			Uv.Add((*W.Uv)[J]);
			Uv2.Add((*W.Uv2)[J]);
		}
	}
	*W.V = MoveTemp(V);
	*W.N = MoveTemp(N);
	*W.C = MoveTemp(C);
	W.I->Reset();
	for (int32 K = 0; K < W.V->Num(); ++K)
	{
		W.I->Add(K);
	}
	if (bPlaces)
	{
		*W.Uv = MoveTemp(Uv);
		*W.Uv2 = MoveTemp(Uv2);
	}
	else
	{
		W.Uv->Init(FVector2f::ZeroVector, W.V->Num());
		W.Uv2->Init(FVector2f::ZeroVector, W.V->Num());
	}
	W.Uv3->Init(FVector2f::ZeroVector, W.V->Num());
	W.Uv4->Init(FVector2f::ZeroVector, W.V->Num());
}

void FWowPlan::StampOpenings(TArray<FWowWallSection>& Sections, const FString& Style) const
{
	const float Bay = BayOf(Style);
	for (FWowWallSection& W : Sections)
	{
		Unshare(W, true);
		for (int32 K = 0; K + 2 < W.V->Num(); K += 3)
		{
			const FVector3f Mid = ((*W.V)[K] + (*W.V)[K + 1] + (*W.V)[K + 2]) / 3.f + W.Origin;
			const int32 Of = NearestEdge(Flat(Mid), 1.7f);
			if (Of == INDEX_NONE)
			{
				continue;
			}
			const FEdge& E = Edges[Of];
			const FBuilding& B = Buildings[E.Building];
			const float Floor = FMath::Max((B.Top > 0.f ? B.Top : B.Height + Parapet) - Parapet, 2.f) / B.Levels;
			const int32 Bays = FMath::Max(1, FMath::FloorToInt32((E.Length - 1.f) / Bay));
			const float Pitch = E.Length / Bays;
			const int32 Column = FMath::Clamp(FMath::FloorToInt32(FVector2f::DotProduct(Flat(Mid) - E.A, E.Along) / Pitch), 0, Bays - 1);
			const int32 Level = FMath::Clamp(FMath::FloorToInt32(Mid.Y / Floor), 0, B.Levels);
			const uint32 Own = HashCombineFast(GetTypeHash(Of), GetTypeHash(Column * 131 + Level)) * 2654435761u >> 22;
			// (What stands well out of the wall, a wooden bay or a balcony, is told from a window's frame.)
			const int32 Stands = FVector2f::DotProduct(Flat(Mid) - E.A, E.Out) > 0.16f ? 1024 : 0;
			for (int32 J = 0; J < 3; ++J)
			{
				const FVector3f P = (*W.V)[K + J] + W.Origin;
				(*W.Uv3)[K + J] = FVector2f(static_cast<float>(B.Seed | (B.bMonument ? WowFacadeCode::Monument : 0)), static_cast<float>(Own + Stands));
				(*W.Uv4)[K + J] = FVector2f(FVector2f::DotProduct(Flat(P) - E.A, E.Along) - (Column + 0.5f) * Pitch, P.Y - Level * Floor);
			}
		}
	}
}

void FWowPlan::Stamp(TArray<FWowWallSection>& Sections, const FString& Style)
{
	const float Bay = BayOf(Style);
	struct FHouse
	{
		float From = MAX_flt, To = -MAX_flt;
	};
	TMap<TPair<int32, uint32>, FHouse> Houses;    // [edge, colour]: the part of a long block painted as one
	struct FFace
	{
		int32 Section, First, Edge, Building;
	};
	TArray<FFace> Faces;
	for (int32 S = 0; S < Sections.Num(); ++S)
	{
		FWowWallSection& W = Sections[S];
		Unshare(W, false);
		for (int32 K = 0; K + 2 < W.V->Num(); K += 3)
		{
			const FVector3f A = (*W.V)[K] + W.Origin, B = (*W.V)[K + 1] + W.Origin, D = (*W.V)[K + 2] + W.Origin, Up = (*W.N)[K];
			const FVector2f Mid = Flat((A + B + D) / 3.f);
			float Along = 0.f;
			const int32 E = FMath::Abs(Up.Y) > 0.1f ? INDEX_NONE : EdgeAt(Mid, Flat(Up).GetSafeNormal(), Along);
			if (E == INDEX_NONE)
			{
				// A roof, a floor, a coping, a stair's head: no wall of the plan, but of the house all the same.
				int32 Of = BuildingAt(Mid);
				if (Of == INDEX_NONE)
				{
					const int32 By = NearestEdge(Mid, 1.7f);
					Of = By == INDEX_NONE ? INDEX_NONE : Edges[By].Building;
				}
				if (Of != INDEX_NONE)
				{
					Faces.Add({S, K, INDEX_NONE, Of});
				}
				continue;
			}
			FHouse& H = Houses.FindOrAdd({E, (*W.C)[K].DWColor() & 0x00FFFFFFu});
			for (const FVector3f& P : {A, B, D})
			{
				const float U = FVector2f::DotProduct(Flat(P) - Edges[E].A, Edges[E].Along);
				H.From = FMath::Min(H.From, U);
				H.To = FMath::Max(H.To, U);
				FBuilding& Of = Buildings[Edges[E].Building];
				// (What a style sets on the roof, a wind tower or a merlon, is not the wall's own top.)
				if (P.Y > Of.Top && P.Y < Of.Height + 1.6f)
				{
					Of.Top = P.Y;
				}
			}
			Faces.Add({S, K, E, Edges[E].Building});
		}
	}
	for (const FFace& F : Faces)
	{
		FWowWallSection& W = Sections[F.Section];
		const FBuilding& B = Buildings[F.Building];
		const float Top = B.Top > 0.f ? B.Top : B.Height + Parapet;
		const float Floor = FMath::Max(Top - Parapet, 2.f) / B.Levels;
		int32 Code = B.Seed | (B.bMonument ? WowFacadeCode::Monument : 0);
		if (F.Edge == INDEX_NONE)
		{
			for (int32 J = 0; J < 3; ++J)
			{
				(*W.Uv2)[F.First + J] = FVector2f(Top, static_cast<float>(Code));
				(*W.Uv3)[F.First + J] = FVector2f(Floor, 0.f);
			}
			continue;
		}
		const FEdge& E = Edges[F.Edge];
		const FVector3f& N = (*W.N)[F.First];
		// Along the wall the way the shader's own "across" goes.
		const bool bTurned = FVector2f::DotProduct(E.Along, Across(N)) < 0.f;
		const bool bInner = FVector2f::DotProduct(E.Out, Flat(N)) < 0.f;
		const int32 Bays = FMath::FloorToInt32((E.Length - 1.f) / Bay);
		const float Pitch = Bays > 0 && !bInner && !B.bMonument && E.Length >= 2.2f ? E.Length / Bays : 0.f;
		const bool bA = bTurned ? E.bLast : E.bFirst, bB = bTurned ? E.bFirst : E.bLast;
		Code |= (bA ? WowFacadeCode::FirstCorner : 0) | (bB ? WowFacadeCode::LastCorner : 0) | (bInner ? WowFacadeCode::Inner : 0);
		const FHouse& H = Houses[{F.Edge, (*W.C)[F.First].DWColor() & 0x00FFFFFFu}];
		const FVector2f House = bTurned ? FVector2f(E.Length - H.To, E.Length - H.From) : FVector2f(H.From, H.To);
		for (int32 J = 0; J < 3; ++J)
		{
			const float U = FVector2f::DotProduct(Flat((*W.V)[F.First + J] + W.Origin) - E.A, E.Along);
			(*W.Uv)[F.First + J] = FVector2f(bTurned ? E.Length - U : U, E.Length);
			(*W.Uv2)[F.First + J] = FVector2f(Top, static_cast<float>(Code));
			(*W.Uv3)[F.First + J] = FVector2f(Floor, Pitch);
			(*W.Uv4)[F.First + J] = House;
		}
	}
}
