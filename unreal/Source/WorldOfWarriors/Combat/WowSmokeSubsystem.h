// The smoke clouds standing in the world now (the rules' Wow::Throwables), for whoever needs to
// know whether a line passes through one: the bots' sight, and the effects that draw them.
#pragma once

#include "CoreMinimal.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowSmokeSubsystem.generated.h"

UCLASS()
class WORLDOFWARRIORS_API UWowSmokeSubsystem : public UWorldSubsystem
{
	GENERATED_BODY()

public:
	void AddCloud(const FVector& Where);
	// Whether a cloud stands between A and B now (cleared clouds are let go here).
	bool Blocks(const FVector& A, const FVector& B);
	int32 Count() const { return Clouds.Num(); }

private:
	struct FCloud
	{
		FVector At;
		double Born = 0.0;
	};
	TArray<FCloud> Clouds;
};
