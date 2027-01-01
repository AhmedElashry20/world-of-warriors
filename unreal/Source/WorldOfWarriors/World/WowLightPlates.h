// What the bounced light goes by in a district: plain plates, never seen, just before each of its walls, roofs and grounds.
// They are laid in the editor (Tools/lay_light.py), kept beside the map and not in it, so that a map does not change with them,
// and set out when a map begins, on machines that bounce light at all.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowLightPlates.generated.h"

class UStaticMesh;

// One map's plates: /Game/Data/Light/<the map's name>.
UCLASS()
class WORLDOFWARRIORS_API UWowLightPlates : public UDataAsset
{
	GENERATED_BODY()

public:
	// A cube a metre wide.
	UPROPERTY(VisibleAnywhere, Category = "Light")
	TObjectPtr<UStaticMesh> Plate;
	// Each one's middle (cm), turn, size (metres) and the light it sends back.
	UPROPERTY()
	TArray<FVector3f> At;
	UPROPERTY()
	TArray<FQuat4f> Turn;
	UPROPERTY()
	TArray<FVector3f> Size;
	UPROPERTY()
	TArray<FColor> Colour;

	static FString PathFor(const FString& Map);
	bool IsWhole() const { return Plate && At.Num() > 0 && Turn.Num() == At.Num() && Size.Num() == At.Num() && Colour.Num() == At.Num(); }
};

UCLASS()
class WORLDOFWARRIORS_API UWowLightPlatesSubsystem : public UWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void OnWorldBeginPlay(UWorld& World) override;

	int32 GetSetOut() const { return SetOut; }

protected:
	virtual bool DoesSupportWorldType(const EWorldType::Type Type) const override { return Type == EWorldType::Game || Type == EWorldType::PIE; }

private:
	int32 SetOut = 0;
};
