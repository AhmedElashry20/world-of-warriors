// The lie of the land under a district (Tools/relief.py wrote it: Import/Cities/<name>/relief.json, relief.bin).
// The district itself stays flat in its files, as the Godot builder made it and as every other step reads it;
// what is drawn and collided with is lifted here, at the last moment before it becomes a mesh.
//
// A house goes up as a whole, level, and its walls go down into the ground under it. The bays of its ground
// floor, shops and doors, each stand on the pavement before them. What lies on the ground is cut along the
// ground's own squares and follows it; what stands on it stands upright, or tilts with it if it is a car.
#pragma once

#include "CoreMinimal.h"
#include "Kismet/BlueprintFunctionLibrary.h"

#include "WowRelief.generated.h"

// A surface's arrays (the rules' axes, metres), changed in place. `Uvs`: all of its texture places.
struct FWowSurfaceArrays
{
	TArray<FVector3f>& V;
	TArray<FVector3f>& N;
	TArray<TArray<FVector2f>*> Uvs;
	TArray<FColor>& C;
	TArray<int32>& I;
	TArray<float>& Lift;          // written: how far each corner went up (the shaders take it off again: WowFlat)
};

enum class EWowLies : uint8
{
	Ground,      // paving, asphalt, kerbs, paint, patches: cut and laid on the ground
	Walls,       // the houses' own walls and roofs
	Fronts,      // windows, shops, balconies, wares, cables: what hangs on a wall or stands before it
	Water,
	Far          // the blocks of the town beyond
};

class FWowRelief
{
public:
	// False: this district lies flat.
	bool Load(const FString& Folder);

	double GroundAt(double X, double Z) const;
	FVector3f NormalAt(double X, double Z, double Reach = 1.2) const;
	// The house whose outline holds the place (-1: none).
	int32 HouseAt(double X, double Z) const;
	double FloorOf(int32 House) const { return Houses[House].Floor; }

	using FTouches = TFunctionRef<bool(const FVector3f&, const FVector3f&, const FVector3f&)>;
	void Raise(const FWowSurfaceArrays& S, const FVector3f& Origin, EWowLies Lies, FTouches Touches);

	// An instance's place: twenty numbers, the first twelve its basis and place (city.bin). `Lo`, `Hi`: its mesh's
	// own box. False: it stood where the ground is now, or in a house that is no more.
	bool RaisePlace(float* Place, const FVector3f& Lo, const FVector3f& Hi) const;
	bool RaiseBox(float* Box) const;
	void RaiseFaces(TArray<FVector3f>& Faces) const;
	// What boots and bullets meet: the ground itself, out to `Radius`.
	void GroundFaces(double X, double Z, double Radius, TArray<FVector3f>& Out) const;

	// What the slope needed built: steps, retaining walls, ruins. [its material's name, its arrays (Lift empty)]
	struct FBuilt
	{
		FString Material;
		TArray<FVector3f> V, N;
		TArray<FVector2f> Uv, Uv2;
		TArray<FColor> C;
		TArray<int32> I;
	};
	TArray<FBuilt> Built;
	TArray<FVector3f> BuiltFaces;
	TArray<FString> LiesOf;         // how each of the district's materials lies: ground, walls, fronts, water, far

private:
	struct FGrid
	{
		double X0, Z0, Cell;
		int32 Nx, Nz;
		TArray<float> H, Wild;
		bool Holds(double X, double Z) const { return X >= X0 && Z >= Z0 && X < X0 + Nx * Cell && Z < Z0 + Nz * Cell; }
	};
	struct FHouse
	{
		float Floor, Low, Storey, Height;
		bool bOpen, bGone, bRoof;
		int32 First, Count;
		FVector2f Lo, Hi;
	};
	struct FEdge
	{
		FVector2f A, Along, Out;
		float Long;
		int32 House, Shops, FirstShop, Windows, FirstWindow;
		float Door;
		bool bShops = false;
	};
	struct FBox2
	{
		FVector3f Lo = FVector3f(1e9f), Hi = FVector3f(-1e9f);
		void Add(const FVector3f& P) { Lo = Lo.ComponentMin(P); Hi = Hi.ComponentMax(P); }
		FVector3f Middle() const { return (Lo + Hi) * 0.5f; }
	};
	// What becomes of one thing: up by `By`; its foot, if it reached the ground, down to `Foot` more; copies under it.
	struct FFate
	{
		float By = 0.f;
		float Foot = 0.f;
		bool bGone = false;
		bool bFollow = false;     // laid along the ground, corner by corner
		bool bStands = false;     // on the ground by itself
		TArray<float, TInlineAllocator<4>> Again;
	};
	FFate Decide(const FBox2& B, bool bFront) const;

	const FGrid& GridAt(double X, double Z) const;
	double WildAt(double X, double Z) const;
	// The flat district strews barriers, drums and stalls over open ground as over streets. On a hill nobody paved,
	// most of it goes, by squares, so that a thing and what stops you at it go together.
	bool IsLitter(const FBox2& B) const;
	int32 EdgeNear(const FVector2f& P, float Reach, float& Along, float& Off) const;
	float ShiftAt(const FEdge& E, float Along, bool bShop) const;

	struct FPoint
	{
		FVector3d P;
		FVector3d W;             // what each of the old triangle's corners weighs in it
	};
	using FPoly = TArray<FPoint, TInlineAllocator<12>>;
	static void Split(const FPoly& In, double A, double B, double C, FPoly& Under, FPoly& Over);
	// The triangle in pieces, each within one of the ground's triangles and wholly in or out of any house.
	void Cut(const FVector3d (&T)[3], bool bHouses, TFunctionRef<void(const FPoly&, int32 House)> Each) const;

	TArray<FGrid> Grids;
	TArray<FHouse> Houses;
	TArray<FEdge> Edges;
	TArray<float> Shifts;
	TMap<FIntPoint, TArray<int32>> HousesIn, EdgesIn;     // by squares of 16 m and of 4 m
};

UCLASS()
class UWowReliefLibrary : public UBlueprintFunctionLibrary
{
	GENERATED_BODY()

public:
	// The ground's height at each of `At` (Unreal's places and centimetres; `Folder`: Import/Cities/<name>).
	UFUNCTION(BlueprintCallable, Category = "Wow|Relief")
	static TArray<FVector> OnGround(const FString& Folder, const TArray<FVector>& At);

	// Lifts what other steps set down on the flat district: every instance and mesh of the open level's actors in
	// the outliner's `Folders`, once (they are marked). Returns how many places were moved.
	UFUNCTION(BlueprintCallable, Category = "Wow|Relief")
	static int32 RaiseLevel(const FString& Folder, const TArray<FString>& Folders);
};
