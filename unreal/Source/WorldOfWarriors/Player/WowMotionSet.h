// The motion the soldier's body is driven by, each clip by its name ("rifle_walk_f", "die_b_1" ...)
// with how it steps. Filled by Tools/import_epic.py on each machine from the engine's own content
// (it is not in the repository). With no such set the game plays the look set's clips.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"

#include "WowMotionSet.generated.h"

class UAnimSequence;

USTRUCT(BlueprintType)
struct FWowMotion
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	UAnimSequence* Clip = nullptr;
	// The speed (m/s) its feet go at; 0: it does not step.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	float Pace = 0.f;
	// Whole cycles of two steps in it, and where in the first the left foot comes down (0 .. 1).
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	float Cycles = 1.f;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	float At = 0.f;
};

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowMotionSet : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	TMap<FName, FWowMotion> Clips;
	// They look the other way than the body does, and their root goes along with the steps.
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Wow")
	bool bTurned = true;
};
