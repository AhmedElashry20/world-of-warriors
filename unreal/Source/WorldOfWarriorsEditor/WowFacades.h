// What each wall of a district is part of, worked out from the district's plan (data/maps/<city>.json):
// how far along its house a point is, where the house ends, where its windows stand, its roof's height, a
// number of its own. The walls' shader (Shaders/WowWalls.ush) reads it from the vertices' places, so
// that a sill's streak hangs under a sill and no two houses are alike.
#pragma once

#include "CoreMinimal.h"

class FJsonObject;

// One surface's corners, as WowCityLibrary.cpp keeps them (the rules' axes, metres).
struct FWowWallSection
{
	FVector3f Origin = FVector3f::ZeroVector;
	TArray<FVector3f>* V = nullptr;
	TArray<FVector3f>* N = nullptr;
	TArray<FVector2f>* Uv = nullptr;    // written: along the wall from its first corner, the wall's length
	TArray<FVector2f>* Uv2 = nullptr;   // written: the parapet's top, the building's code
	TArray<FVector2f>* Uv3 = nullptr;   // written: a floor's height, from window to window (0: none on this wall)
	TArray<FVector2f>* Uv4 = nullptr;   // written: along the wall, where this house of a long block begins and ends
	TArray<FColor>* C = nullptr;
	TArray<int32>* I = nullptr;
};

// A building's code: its own number, and what is true of the wall.
namespace WowFacadeCode
{
	constexpr int32 Seeds = 1024;       // 0..1023
	constexpr int32 FirstCorner = 1024; // the wall begins at a corner that stands out
	constexpr int32 LastCorner = 2048;  // and ends at one
	constexpr int32 Inner = 4096;       // it looks into the building or over its roof
	constexpr int32 Monument = 8192;    // a mosque, a church, a fort: no house's paint, shops or neglect
}

class FWowPlan
{
public:
	struct FBuilding
	{
		TArray<FVector2f> Poly;
		float Height = 7.f;
		int32 Levels = 2;
		bool bMonument = false;
		int32 Seed = 0;
		float Top = 0.f;                // (measured from its walls: Stamp)
	};
	struct FStreet
	{
		TArray<FVector2f> Pts;
		float Width = 4.f;
		float Rank = 0.4f;              // 1 a main road .. 0.15 a foot's way
	};

	bool Load(const FString& File);
	void Stamp(TArray<FWowWallSection>& Sections, const FString& Style);
	// The windows', doors' and shutters' own: Uv3 the building's code and the window's own number
	// (0..1023; 1024 more on what stands out of the wall, a bay or a balcony), Uv4
	// from the window's middle and up from its floor. Their own places (Uv, Uv2) are left alone. After Stamp.
	void StampOpenings(TArray<FWowWallSection>& Sections, const FString& Style) const;

	TArray<FBuilding> Buildings;
	TArray<FStreet> Streets;

private:
	struct FEdge
	{
		int32 Building;
		FVector2f A, Along;
		float Length;
		FVector2f Out;
		bool bFirst, bLast;             // its ends' corners stand out
	};
	int32 EdgeAt(const FVector2f& P, const FVector2f& N, float& OutAlong) const;
	int32 BuildingAt(const FVector2f& P) const;
	// The nearest wall's edge within `Reach`, whichever way it looks.
	int32 NearestEdge(const FVector2f& P, float Reach) const;
	static void Unshare(FWowWallSection& W, bool bPlaces);

	static constexpr float Cell = 16.f;
	TArray<FEdge> Edges;
	TMap<FIntPoint, TArray<int32>> EdgesIn;
	TMap<FIntPoint, TArray<int32>> BuildingsIn;
};
