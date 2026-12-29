// The pigeons of a city's lanes and squares (the rules' Wow::Flocks): the server says when a flock goes up
// (someone running into it, a shot, a blast), each machine draws them. Feeding, going up, wheeling over the
// roofs and coming down are all the material's (Tools/import_people.py), from the moment the flock rose: a
// bird costs the processor nothing. Tools/import_people.py puts one actor in each city, with the places it found.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowFlocks.h"
#include "Templates/UniquePtr.h"

#include "WowPigeons.generated.h"

class UInstancedStaticMeshComponent;

UCLASS()
class WORLDOFWARRIORS_API AWowPigeons : public AActor
{
	GENERATED_BODY()

public:
	AWowPigeons();

	// Where each flock feeds (on the ground), and how high over it the roofs let them wheel (cm).
	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<FVector> Places;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "Wow")
	TArray<float> Heights;

	virtual void BeginPlay() override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Server: something loud at `From`; the flocks within `Reach` metres go up.
	static void Startle(UWorld* World, const FVector& From, double Reach);
	// How many have gone up since the start (for tests).
	int32 Risen() const { return Rises; }

protected:
	// When each went up, by the server's clock (long ago: feeding).
	UPROPERTY(ReplicatedUsing = OnRep_Rose)
	TArray<float> Rose;

	UFUNCTION()
	void OnRep_Rose();

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TObjectPtr<UInstancedStaticMeshComponent> Birds;

private:
	bool AtRoost() const;      // by night and in the rain there are none
	void Rise(const std::vector<size_t>& Which);
	float ServerTime() const;

	static constexpr int32 Floats = 6;       // a bird's own four chances, when it rose, how high it goes
	static constexpr double LookEvery = 0.15;
	TUniquePtr<Wow::Flocks::Flight> Flight;
	TArray<float> Shown;                     // what the birds were last told
	double LookLeft = 0.0;
	double CooLeft = 3.0;
	int32 Rises = 0;
	bool bDrawn = false;
};
