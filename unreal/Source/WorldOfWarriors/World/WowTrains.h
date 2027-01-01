// The trains on a city's raised lines (Tools/import_modern.py puts one of these in each level that has any):
// the metro on its viaduct, the train that rides one beam. Seen and heard on a player's machine only, but by
// the server's clock, so that everybody sees each train at the same place. The rules know nothing of them:
// they run over the heads of the match, and nothing there can be stood on, shot or counted on.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"

#include "WowTrains.generated.h"

class UAudioComponent;
class UInstancedStaticMeshComponent;
class USoundBase;
class UStaticMesh;

// One line, one way: where it runs, where its trains stop, and what runs on it.
USTRUCT(BlueprintType)
struct FWowTrainLine
{
	GENERATED_BODY()

	// The top of its rail from end to end (Unreal cm). A ring's last point is its first.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Line;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	bool bRing = false;

	// Where the middle of a train stands when it stops, along the line from its start (cm).
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<float> Stops;

	// cm/s between stops.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	float Speed = 1600.f;

	// Seconds from one train to the next, about.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	float Every = 75.f;

	// Its first and last carriage (their nose along the mesh's +Y) and those between, all as long as this (cm, coupling included).
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	UStaticMesh* End = nullptr;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	UStaticMesh* Middle = nullptr;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	int32 Carriages = 5;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	float CarriageLong = 1750.f;
};

UCLASS()
class WORLDOFWARRIORS_API AWowTrains : public AActor
{
	GENERATED_BODY()

public:
	AWowTrains();
	virtual void BeginPlay() override;
	virtual void Tick(float DeltaTime) override;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FWowTrainLine> Lines;

	// A train passing, going round and round.
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	USoundBase* Rolling = nullptr;

	// Where the middle of a line's train is at a time (cm along it; below nought or past its end: not on it), and how fast it goes.
	double WhereAt(int32 Line, int32 Train, double Now, double* OutSpeed = nullptr) const;
	int32 TrainsOn(int32 Line) const { return Tables.IsValidIndex(Line) ? Tables[Line].Trains : 0; }

private:
	// From one stop (or end) to the next.
	struct FLeg
	{
		double From = 0.0, Far = 0.0;      // cm
		double Start = 0.0, Long = 0.0;    // s
		double Speed = 0.0;                // cm/s at its fastest
		bool bFromRest = false, bToRest = false;
	};
	struct FTable
	{
		TArray<double> Run;                // the line's length to each of its points
		TArray<FLeg> Legs;
		double Whole = 0.0, Period = 0.0;
		int32 Trains = 0;
		int32 FirstEnd = 0, FirstMiddle = 0;
		UInstancedStaticMeshComponent* Ends = nullptr;
		UInstancedStaticMeshComponent* Middles = nullptr;
	};
	void MakeTable(const FWowTrainLine& Line);
	FVector PointAt(int32 Line, double Along) const;
	UInstancedStaticMeshComponent* MakeRow(UStaticMesh* Mesh);

	TArray<FTable> Tables;

	UPROPERTY(Transient)
	TArray<UInstancedStaticMeshComponent*> Rows;

	UPROPERTY(Transient)
	UAudioComponent* Sound = nullptr;
};
