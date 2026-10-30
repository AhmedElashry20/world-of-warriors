// Townspeople in a level (the rules' Wow::Town::Townsfolk):
//   AWowTownSpot        a place in town: a street spot (to walk to and look round), a stall (to
//                       shop at, facing the way the spot faces) or a bench (to sit on)
//   AWowTownsfolk       the town's people: run by the server ten times a second on the level's
//                       navigation, sent to clients as a small array, drawn there by
//                       AWowTownspersonView actors (a Blueprint child gives the look and reads
//                       Speed and Doing for its animation), interpolated between updates.
// Gunfire nearby (AWowTownsfolk::HeardShot, from the guns and the grenades) sends them running.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowTown.h"
#include "Templates/UniquePtr.h"

#include "WowTownsfolk.generated.h"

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

// One person as clients get it.
USTRUCT()
struct FWowTownsperson
{
	GENERATED_BODY()

	UPROPERTY()
	FVector_NetQuantize10 Pos = FVector::ZeroVector;

	UPROPERTY()
	float Yaw = 0.f;  // Unreal degrees

	UPROPERTY()
	float Speed = 0.f;  // cm/s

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
class WORLDOFWARRIORS_API AWowTownspersonView : public AActor
{
	GENERATED_BODY()

public:
	AWowTownspersonView();

	// For the animation: how fast it goes (cm/s) and what it does (Wow::Town::Doing: 0 walk,
	// 1 shop, 2 sit, 3 talk, 4 listen, 5 look, 6 wait, 7 idle).
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	float Speed = 0.f;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	uint8 Doing = 0;

	// Which of the town's people it is (the Blueprint may pick a look by it).
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Index = 0;
};

UCLASS()
class WORLDOFWARRIORS_API AWowTownsfolk : public AActor
{
	GENERATED_BODY()

public:
	AWowTownsfolk();

	UPROPERTY(EditAnywhere, Category = "Wow", meta = (ClampMin = "0", ClampMax = "40"))
	int32 Count = 14;

	// How each person is drawn (a Blueprint child of AWowTownspersonView with the look).
	UPROPERTY(EditAnywhere, Category = "Wow")
	TSubclassOf<AWowTownspersonView> ViewClass;

	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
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
	void Publish();
	void Draw(float DeltaSeconds);
	TUniquePtr<Wow::Town::Townsfolk> Town;
	double SendLeft = 0.0;
	static constexpr double SendEvery = 0.1;
	// Client: the last few updates (by the server's time), the time drawn (Behind them), the views.
	TArray<FWowTownUpdate> Samples;
	double Render = 0.0;
	static constexpr double Behind = 0.15;
	UPROPERTY(Transient)
	TArray<TObjectPtr<AWowTownspersonView>> Views;
};
