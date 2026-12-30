// What fire does to the street's own things (Tools/import_streets.py set them out): a parked car goes up with
// the tenth shot (Wow::CarHarm) and stands burnt out where it stood; a grenade among the stalls sends their
// fruit over the ground. The cars are the server's to say: it counts what strikes each one, does the blast's
// harm, and tells every machine (AWowGameState::BurntCars). The fruit is each machine's own and only seen:
// nothing of it can be stood on or bumped into, and what lies in a walker's way rolls from his feet.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DeveloperSettings.h"
#include "Rules/WowCombat.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowStreetHarm.generated.h"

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
	TArray<FWowLooseKind> Loose;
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

	// ---- Every machine, told by the server
	// The car standing there is burnt out; `bNow`: it goes up this moment, seen and heard.
	void Burnt(const FVector& Where, bool bNow);
	void Hurt(const FVector& Where, int32 Stage);
	// A blast among the stalls (seen only).
	void Spill(const FVector& Where);

	// ---- For the tests and the pictures
	int32 CarsStanding();
	// The nearest car not burnt yet: where it stands (its middle, on the ground).
	bool NearestCar(const FVector& To, FVector& Out);
	// The nearest stall with something on it.
	bool NearestStall(const FVector& To, FVector& Out);
	int32 LooseLying() const { return Pieces.Num(); }
	float NearestPiece(const FVector& To) const;   // cm
	TArray<FVector> PiecesAt() const;
	int32 CarsBurnt() const;

private:
	// One thing of the streets', taken from its level's instances.
	struct FThing
	{
		TWeakObjectPtr<UInstancedStaticMeshComponent> Of;
		int32 Index = INDEX_NONE;
		FVector At = FVector::ZeroVector;
		int32 Goods = INDEX_NONE;     // (a stall: which row of the settings)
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
		TWeakObjectPtr<UInstancedStaticMeshComponent> Flames;
		TWeakObjectPtr<UInstancedStaticMeshComponent> Husk;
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
	void StepFires(float DeltaTime);
	void StepPieces(float DeltaTime);
	void Throw(const FWowLooseKind& Kind, const FVector& From, const FVector& Velocity);
	bool Seen() const;
	bool Eye(FVector& Out) const;
	AActor* Holder();

	bool bLooked = false;
	TArray<FThing> Cars;
	TArray<FThing> Stalls;
	TArray<FFire> Fires;
	TArray<FPiece> Pieces;
	int32 PieceNext = 0;
	TArray<FDue> Due;
	FRandomStream Dice{20261230};

	UPROPERTY(Transient)
	AActor* Host = nullptr;
	UPROPERTY(Transient)
	TArray<UInstancedStaticMeshComponent*> LooseBodies;   // one for each of the loose shapes
	UPROPERTY(Transient)
	TArray<UPointLightComponent*> Lamps;
	UPROPERTY(Transient)
	UMaterialInterface* Bare = nullptr;
	UPROPERTY(Transient)
	UMaterialInterface* Char = nullptr;
	UPROPERTY(Transient)
	UStaticMesh* FlameShape = nullptr;
};
