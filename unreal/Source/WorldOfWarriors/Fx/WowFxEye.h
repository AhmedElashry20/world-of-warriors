// What the effects do to the player's own camera: the ground's jolt from a blast near him, and his fall
// when he dies (the eye sinks to the ground and lies there on its side).
#pragma once

#include "Camera/CameraModifier.h"
#include "CoreMinimal.h"

#include "WowFxEye.generated.h"

class AWowCharacter;

UCLASS()
class WORLDOFWARRIORS_API UWowFxEye : public UCameraModifier
{
	GENERATED_BODY()

public:
	// A jolt, 0 .. 1 (Wow::Fx::BlastShake).
	void Jolt(float Power) { Shake = FMath::Clamp(FMath::Max(Shake, Power), 0.f, 1.f); }
	// The dead man whose eye this is; null: alive.
	void Fall(const AWowCharacter* Who);

	virtual bool ModifyCamera(float DeltaTime, FMinimalViewInfo& InOutPOV) override;

private:
	float Shake = 0.f;
	double Clock = 0.0;
	TWeakObjectPtr<const AWowCharacter> Fallen;
	double FallFor = 0.0;
	double FloorZ = 0.0;
	bool bFloor = false;
};
