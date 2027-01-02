// What fire does to the street's own things (Tools/import_streets.py set them out): a parked car goes up with
// the tenth shot (Wow::CarHarm) and stands burnt out where it stood; a grenade among the stalls sends their
// fruit over the ground, and what the shops set out before their doors (Tools/import_sold.py) is thrown about: crates
// empty themselves, sacks fall and run out, pots, basins and cartons tumble. The cars are the server's to say: it counts
// what strikes each one, does the blast's harm and the fire's, and tells every machine (AWowGameState::BurntCars). The fruit and the
// goods are each machine's own and only seen: nothing of them can be stood on or bumped into, and what lies in a walker's
// way rolls from his feet.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DeveloperSettings.h"
#include "Rules/WowCombat.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowStreetHarm.generated.h"

class AWowCharacter;
class AController;
class UAudioComponent;
class UInstancedStaticMeshComponent;
class UMaterialInstanceDynamic;
class UMaterialInterface;
class UPointLightComponent;
class UStaticMesh;
struct FHitResult;

// What lies loose once a stall is hit: a round or a long thing, how large, in which colours.
USTRUCT()
struct FWowLooseKind
{
	GENERATED_BODY()

	UPROPERTY(Config, EditAnywhere, Category = "Street")
	FName Name;
	// loose_round, loose_long or loose_leaf (Tools/streets/loose.py): a thing one metre across.
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	FName Shape = "loose_round";
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	float Wide = 7.f;   // cm
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	FColor Colour = FColor::White;
};

// What is thrown about whole, by its weight: it turns over, rolls and comes to rest.
USTRUCT()
struct FWowTossed
{
	GENERATED_BODY()

	UPROPERTY(Config, EditAnywhere, Category = "Street")
	FName Name;
	// A shape of Tools/streets/loose.py; none: the thing itself, as it stood there.
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	FName Shape;
	// Round about its own upright: it rolls. Else it has corners.
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	bool bRound = false;
	// How much of its breadth is body (the rest a spout or a handle that does not carry it).
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	float Body = 1.f;
	// Against an empty crate's: how little a blow moves it.
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	float Weight = 1.f;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	float Springs = 0.25f;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	FString Sound;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	int32 Takes = 1;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	float Loud = 0.f;
};

// Which stalls spill what: by how the shape's name begins, the first that fits.
USTRUCT()
struct FWowGoods
{
	GENERATED_BODY()

	UPROPERTY(Config, EditAnywhere, Category = "Street")
	FString Shape;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	TArray<FName> Kinds;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	int32 Pieces = 40;
	// Ground spices and flour go up in a cloud of their own colours besides.
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	bool bPowder = false;
	// It goes itself (a shop's goods; a stall is only emptied): as so many of each of these (FWowTossed).
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	TArray<FName> Toss;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	int32 Tosses = 1;
	// In these colours: any of them, or (bNumbered) the one its shape's name ends with the number of.
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	TArray<FColor> Colours;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	bool bNumbered = false;
	// What is in it runs out in a heap once it lies on its side (cm across; 0: nothing does).
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	float Heap = 0.f;
	// So many bullets knock it over; each before that knocks a few pieces out of it.
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	int32 Shots = 1;

	bool Goes() const { return Toss.Num() > 0; }
};

UCLASS(Config = Game, DefaultConfig, meta = (DisplayName = "World of Warriors Streets under fire"))
class WORLDOFWARRIORS_API UWowStreetHarmSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	// The shapes that are cars, by how their names begin.
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	TArray<FString> Cars;
	// Seconds a car burns, and how long after that it only smokes.
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	float BurnsFor = 55.f;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	float SmokesFor = 60.f;
	// The most pieces lying about at once (the oldest go first).
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	int32 MostLoose = 420;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	int32 MostTossed = 140;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	TArray<FWowLooseKind> Loose;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	TArray<FWowTossed> Tossed;
	UPROPERTY(Config, EditAnywhere, Category = "Street")
	TArray<FWowGoods> Goods;
};

UCLASS()
class WORLDOFWARRIORS_API UWowStreetHarm : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool DoesSupportWorldType(const EWorldType::Type Type) const override { return Type == EWorldType::Game || Type == EWorldType::PIE; }
	virtual void Deinitialize() override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

	// ---- The server
	// A bullet (one of `Pellets` of its shot) stopped at `Hit`: counted if that is a parked car.
	void Shot(const FHitResult& Hit, int32 Pellets, AController* By);
	// A blast there: the cars round it take their share, and may go up themselves.
	void Blasted(const FVector& Where, AController* By);
	// Whether who has his feet there stands in a fire, and where that one's middle is.
	bool InFire(const FVector& Feet, FVector* Middle = nullptr) const;
	// How far this soldier's clothes burn on this machine's screen (0..1).
	float Burning(const AWowCharacter* Who) const;

	// ---- Every machine, told by the server
	// The car standing there is burnt out; `bNow`: it goes up this moment, seen and heard.
	void Burnt(const FVector& Where, bool bNow);
	void Hurt(const FVector& Where, int32 Stage);
	// A blast among the stalls (seen only).
	void Spill(const FVector& Where);
	// A bullet went from `From` to `End` (seen only): what it met of the shops' goods on its way.
	void Grazed(const FVector& From, const FVector& End);

	// ---- For the tests and the pictures
	int32 CarsStanding();
	// The nearest car not burnt yet: where it stands (its middle, on the ground).
	bool NearestCar(const FVector& To, FVector& Out);
	// The nearest stall with something on it.
	bool NearestStall(const FVector& To, FVector& Out);
	int32 NumStalls() const { return Stalls.Num(); }
	// The nearest of the shops' goods whose shape's name begins so.
	bool NearestGoods(const FVector& To, const FString& Begins, FVector& Out);
	int32 LooseLying() const { return Pieces.Num(); }
	// What was thrown about whole: how many, how many of them lie still, how many heaps have run out.
	void TossedNow(int32& Out, int32& Still, int32& Heaped) const;
	TArray<FVector> TossedAt() const;
	float NearestPiece(const FVector& To) const;   // cm
	TArray<FVector> PiecesAt() const;
	int32 CarsBurnt() const;
	// The fuel burning on the road nearest to there.
	bool NearestFire(const FVector& To, FVector& Out) const;

private:
	// One thing of the streets', taken from its level's instances.
	struct FThing
	{
		TWeakObjectPtr<UInstancedStaticMeshComponent> Of;
		int32 Index = INDEX_NONE;
		FVector At = FVector::ZeroVector;
		int32 Goods = INDEX_NONE;     // (a stall: which row of the settings)
		float Reach = 0.f;            // cm: the farthest of it from its foot
		int32 Struck = 0;             // (goods: bullets)
		bool bGone = false;
		Wow::CarHarm Harm;
	};
	struct FFire
	{
		FVector At = FVector::ZeroVector;
		FVector Half = FVector::OneVector;   // how far the car reaches along and across (cm), its height
		FQuat Turn = FQuat::Identity;
		double Since = 0.0;
		int32 Stage = 0;
		double PuffDue = 0.0;
		// Where it burns: a place on the car or on the road by it, how large, and when its next flame is due.
		struct FBed
		{
			FVector Off = FVector::ZeroVector;
			float Wide = 200.f;
			float Tall = 1.f;
			bool bSpilt = false;      // (fuel on the road: out long before the car is)
			double Due = 0.0;
			float Left = 0.f;         // (how hard it burns now, as it is drawn)
		};
		using FBeds = TArray<FBed, TInlineAllocator<8>>;
		FBeds Beds;
		TWeakObjectPtr<UInstancedStaticMeshComponent> Husk;
	};
	// A fire as the server has it, seen or not: what it burns.
	struct FHeat
	{
		FVector At = FVector::ZeroVector;
		double Wide = 2.0;            // metres
		double Until = 0.0;
		bool bSpilt = false;
		TWeakObjectPtr<AController> By;
	};
	struct FPiece
	{
		FVector At = FVector::ZeroVector;
		FVector Velocity = FVector::ZeroVector;
		FQuat Turn = FQuat::Identity;
		float Half = 3.5f;
		int32 Shape = 0;
		int32 Slot = 0;
		int32 Bounces = 0;
		bool bRests = false;
		FVector Under = FVector::UpVector;
	};
	// One thing thrown about whole. Its place is its middle; turning is in radians a second, the world's way.
	struct FBody
	{
		TWeakObjectPtr<UInstancedStaticMeshComponent> Of;
		int32 Slot = 0;
		int32 Row = 0;                // of the settings' Tossed
		FVector At = FVector::ZeroVector;
		FVector Velocity = FVector::ZeroVector;
		FVector Spin = FVector::ZeroVector;
		FQuat Turn = FQuat::Identity;
		FVector Half = FVector::OneVector;
		FVector Middle = FVector::ZeroVector;     // (of its shape, from the shape's own foot)
		float Heap = 0.f;
		FColor Paint = FColor::White;
		double Quiet = 0.0;
		double Heard = -10.0;
		bool bRests = false;
	};
	struct FHeap
	{
		int32 Slot = 0;
		FTransform At;
		double Since = 0.0;
	};
	struct FDue
	{
		int32 Car = INDEX_NONE;
		double At = 0.0;
		TWeakObjectPtr<AController> By;
	};

	void Look();
	int32 CarAt(const FVector& Where) const;
	void Take(int32 Car, Wow::CarHarm::Stage Was, AController* By, double Delay);
	void BlowUp(int32 Car, AController* By);
	// The same thing again by itself, in `Instead` where a part is called one of its names; what stood there is gone.
	UInstancedStaticMeshComponent* Alone(FThing& T, const TMap<FName, UMaterialInterface*>& Instead, UMaterialInterface* All, const FVector& Moved, bool bSolid);
	// The places a car burns at, the same on every machine: they go by where it stands.
	static FFire::FBeds BedsOf(const FVector& At, const FVector& Half);
	void StepHeat();
	void StepFires(float DeltaTime);
	// Whoever stands in the flames drawn here: his clothes burn, and are black after.
	void StepBurning(float DeltaTime);
	void StepPieces(float DeltaTime);
	void StepBodies(float DeltaTime);
	void Throw(const FWowLooseKind& Kind, const FVector& From, const FVector& Velocity);
	// The goods there are knocked down, moving so; what stood on them comes down with them. `Share`: of its fruit.
	void Knock(int32 Thing, const FVector& Velocity, float Share);
	void Toss(int32 Row, UStaticMesh* Mesh, const FTransform& Foot, const FVector& Velocity, const FVector& Spin, const FColor& Paint, float Heap);
	void RunOut(const FBody& B);
	TArray<const FWowLooseKind*> KindsOf(const FWowGoods& Goods) const;
	// The row's colour for the thing (its number, or any), as it is or a little off.
	FColor PaintOf(const FWowGoods& Goods, const FString& Shape);
	void Clear(FThing& T);
	bool Seen() const;
	bool Eye(FVector& Out) const;
	AActor* Holder();

	bool bLooked = false;
	TArray<FThing> Cars;
	TArray<FThing> Stalls;
	TArray<FFire> Fires;
	TArray<FHeat> Heats;
	struct FAlight
	{
		float Burns = 0.f;
		float Black = 0.f;
		double FlameDue = 0.0;
		double SmokeDue = 0.0;
		double EyeDue = 0.0;
	};
	TMap<TWeakObjectPtr<AWowCharacter>, FAlight> Alight;
	double BiteAt = 0.0;
	TArray<FPiece> Pieces;
	int32 PieceNext = 0;
	TArray<FBody> Bodies;
	TArray<FHeap> Heaps;
	int32 HeapNext = 0;
	TMap<TWeakObjectPtr<UInstancedStaticMeshComponent>, TArray<int32>> Free;   // (the places nothing stands at any more)
	TArray<FDue> Due;
	FRandomStream Dice{20261230};

	UPROPERTY(Transient)
	AActor* Host = nullptr;
	UPROPERTY(Transient)
	TArray<UInstancedStaticMeshComponent*> LooseBodies;   // one for each of the loose shapes
	UPROPERTY(Transient)
	TMap<UStaticMesh*, UInstancedStaticMeshComponent*> TossBodies;
	UPROPERTY(Transient)
	UInstancedStaticMeshComponent* HeapBody = nullptr;
	UPROPERTY(Transient)
	TArray<UPointLightComponent*> Lamps;
	UPROPERTY(Transient)
	UMaterialInterface* Bare = nullptr;
	UPROPERTY(Transient)
	UMaterialInterface* Char = nullptr;
};
