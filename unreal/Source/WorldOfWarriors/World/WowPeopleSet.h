// What the people of the cities are drawn with, as Tools/import_people.py made it: every piece of clothing,
// every head and every thing carried as a mesh of its own, and one picture holding every bone in every
// frame of every clip. The meshes move by their material alone (World/WowCrowd.h).
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"

#include "WowPeopleSet.generated.h"

class UStaticMesh;
class UTexture2D;

USTRUCT()
struct FWowPeopleClip
{
	GENERATED_BODY()

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	FName Name;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	bool bFemale = false;

	// Its first frame among all, how many it has (one more follows: its first again), how long it lasts.
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	int32 First = 0;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	int32 Count = 1;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	float Seconds = 1.f;

	// How fast its feet go over the ground, cm/s (0: they stand).
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	float Pace = 0.f;
};

UCLASS()
class WORLDOFWARRIORS_API UWowPeopleSet : public UDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TArray<FWowPeopleClip> Clips;

	// By name, a woman's with "f_" before it, a man's with "m_".
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TMap<FName, TObjectPtr<UStaticMesh>> Pieces;

	UPROPERTY(VisibleAnywhere, Category = "Wow")
	TObjectPtr<UTexture2D> Motion;

	int32 ClipOf(FName Name, bool bFemale) const;
};
