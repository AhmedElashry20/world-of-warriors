// Townspeople in a level (the rules' Wow::Town::Townsfolk):
//   AWowTownSpot        a place in town set by hand: a street spot (to walk to and look round), a stall
//                       (to shop at, facing the way the spot faces) or a bench (to sit on)
//   AWowTownsfolk       the town's people: run by the server ten times a second on the level's
//                       navigation, sent to clients as a small array, drawn there by UWowCrowd (each
//                       machine dresses them itself: Wow::People, the same everywhere), interpolated
//                       between updates. Tools/import_people.py places one in every city, with the
//                       places it found there.
// Gunfire nearby (AWowTownsfolk::HeardShot, from the guns and the grenades) sends them running into the
// houses; they stop neither bullets nor soldiers, and nobody gains anything by them.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowPeople.h"
#include "Rules/WowTown.h"
#include "Templates/UniquePtr.h"

#include "WowTownsfolk.generated.h"

class UWowCrowd;

UENUM(BlueprintType)
enum class EWowTownSpot : uint8
{
	Street,
	Stall,
	Bench,
};

UCLASS()
class WORLDOFWARRIORS_API AWowTownSpot : public AActor
{
	GENERATED_BODY()

public:
	AWowTownSpot();

	UPROPERTY(EditAnywhere, Category = "Wow")
	EWowTownSpot Kind = EWowTownSpot::Street;
};

// Somebody's own place: what he does there all day (Wow::Town::Doing) and what he is (Wow::People::Work).
USTRUCT(BlueprintType)
struct FWowTownPost
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FTransform At;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	uint8 Doing = 0;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	uint8 Work = 0;
};

// One person as clients get it: a dozen bytes, and none while he stands.
USTRUCT()
struct FWowTownsperson
{
	GENERATED_BODY()

	UPROPERTY()
	FVector_NetQuantize Pos = FVector::ZeroVector;

	UPROPERTY()
	uint8 Yaw = 0;    // 256 to a turn

	UPROPERTY()
	uint8 Speed = 0;  // 2 cm/s each

	UPROPERTY()
	uint8 Doing = 0;  // Wow::Town::Doing
};

// One update: the server's time it was made at, and everyone.
USTRUCT()
struct FWowTownUpdate
{
	GENERATED_BODY()

	UPROPERTY()
	float Time = 0.f;

	UPROPERTY()
	TArray<FWowTownsperson> People;
};

UCLASS()
class WORLDOFWARRIORS_API AWowTownsfolk : public AActor
{
	GENERATED_BODY()

public:
	AWowTownsfolk();

	UPROPERTY(EditAnywhere, Category = "Wow", meta = (ClampMin = "0", ClampMax = "80"))
	int32 Count = 14;

	// Whose people they are ("cairo", "jeddah_hamra"); empty: by the level's name.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	FString City;

	// The places found in the city (on the ground, facing as one faces there): where people walk to and
	// look round, where they shop, where they sit, whose place is whose, and where they
	// stand in the houses they run into.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Streets;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FTransform> Stalls;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FTransform> Benches;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FWowTownPost> Posts;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FTransform> Doors;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TObjectPtr<UWowCrowd> Crowd;

	// How many are out in the street now (for tests).
	int32 Outside() const;
	// Where these stand, on the ground (for tests).
	TArray<FVector> Seen() const;
	// Server: what those still out within `Within` cm of `At` are about (for tests).
	FString About(const FVector& At, double Within) const;

	virtual void BeginPlay() override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Server: a shot (or a blast) at `From`: the people near it run.
	static void HeardShot(UWorld* World, const FVector& From);

protected:
	UPROPERTY(ReplicatedUsing = OnRep_People)
	FWowTownUpdate Update;

	UFUNCTION()
	void OnRep_People();

private:
	std::vector<Wow::People::Work> Works() const;
	// How far under (or over) the way he is given the ground lies that he is seen to walk on (cm).
	double FeelGround(int32 Man, const FVector& At, Wow::Town::Doing Doing, float DeltaSeconds);
	struct FFeet
	{
		float Now = 0.f, To = 0.f, Left = 0.f;
	};
	TArray<FFeet> Feet;
	uint64 Seed() const;
	void Publish();
	void Draw(float DeltaSeconds);
	TUniquePtr<Wow::Town::Townsfolk> Town;
	double SendLeft = 0.0;
	static constexpr double SendEvery = 0.1;
	static constexpr int32 StepsMost = 6;   // in one frame
	// Client: the last few updates (by the server's time), the time drawn (Behind them).
	TArray<FWowTownUpdate> Samples;
	double Render = 0.0;
	static constexpr double Behind = 0.15;
	bool bDressed = false;
};
