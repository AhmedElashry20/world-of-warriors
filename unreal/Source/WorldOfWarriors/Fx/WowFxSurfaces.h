// What a city's walls and streets are made of, by place: its collision is plain boxes and faces, so a
// bullet's hit says where, not what. Made from the district's own export by Tools/make_surfaces.py and
// brought in by Tools/import_fx.py as /Game/Fx/Surfaces_<map>. A bullet asks it for the material (the
// rules' Wow::Fx::Surface) nearest to where it struck.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Rules/WowFx.h"

#include "WowFxSurfaces.generated.h"

UCLASS(BlueprintType)
class WORLDOFWARRIORS_API UWowFxSurfaces : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	// The squares of space that hold something (KeyOf), in rising order, and what: the material in the
	// low four bits, how light it is in the high four.
	UPROPERTY()
	TArray<int64> Keys;
	UPROPERTY()
	TArray<uint8> Kinds;

	static constexpr double Cell = 50.0;  // centimetres
	// A square of space, and which way the face there looks (0 up or down, 1 along X, 2 along Y).
	static int64 KeyOf(const FIntVector& At, int32 Side)
	{
		return (static_cast<int64>(At.X + 8192) << 34) | (static_cast<int64>(At.Y + 8192) << 20) | (static_cast<int64>(At.Z + 512) << 4) | Side;
	}
	// What stands at a hit; None where nothing is known. `Light` 0 .. 1.
	Wow::Fx::Surface At(const FVector& Where, const FVector& Normal, float& Light) const;

	// (For the import script: the two arrays from the file Tools/make_surfaces.py writes.)
	UFUNCTION(BlueprintCallable, Category = "Wow")
	bool Read(const FString& File);
};
