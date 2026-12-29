#include "Fx/WowFxEye.h"

#include "Camera/CameraTypes.h"
#include "Engine/World.h"
#include "HAL/IConsoleManager.h"
#include "Player/WowCharacter.h"

static TAutoConsoleVariable<int32> CVarWowDeathFall(TEXT("wow.DeathFall"), 1, TEXT("1: a dying man's own eye falls with him. 0: it stays where it was."));

void UWowFxEye::Fall(const AWowCharacter* Who)
{
	if (Fallen.Get() != Who)
	{
		Fallen = Who;
		FallFor = 0.0;
		bFloor = false;
	}
}

bool UWowFxEye::ModifyCamera(float DeltaTime, FMinimalViewInfo& InOutPOV)
{
	if (Shake > 0.002f)
	{
		Clock += DeltaTime;
		Shake *= FMath::Exp(-DeltaTime * 4.2f);
		const auto Wave = [this](double Pitch, double Seed) { return FMath::PerlinNoise1D(static_cast<float>(Clock * Pitch + Seed)); };
		const float S = Shake * Shake;
		InOutPOV.Rotation += FRotator(Wave(17.0, 3.0) * 3.4f * S, Wave(15.0, 41.0) * 2.6f * S, Wave(12.0, 77.0) * 4.2f * S);
		InOutPOV.Location += FVector(Wave(16.0, 5.0), Wave(16.0, 23.0), Wave(19.0, 61.0)) * (5.0 * S);
	}
	const AWowCharacter* Who = Fallen.Get();
	if (!Who || CVarWowDeathFall.GetValueOnGameThread() == 0)
	{
		return false;
	}
	if (!bFloor)
	{
		bFloor = true;
		FHitResult Hit;
		FCollisionQueryParams Params(SCENE_QUERY_STAT(WowDeathFloor), false, Who);
		FloorZ = Who->GetWorld()->LineTraceSingleByObjectType(Hit, InOutPOV.Location, InOutPOV.Location - FVector(0.0, 0.0, 400.0),
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params) ? Hit.ImpactPoint.Z : InOutPOV.Location.Z - 162.0;
	}
	FallFor += DeltaTime;
	// The knees go first, then all of him; the head knocks once and lies.
	const double Down = 0.95, T = FMath::Clamp(FallFor / Down, 0.0, 1.0);
	const double Way = T < 1.0 ? FMath::Pow(T, 2.1) : 1.0 - 0.05 * FMath::Exp(-(FallFor - Down) * 7.0) * FMath::Abs(FMath::Sin((FallFor - Down) * 13.0));
	const double Lies = FMath::Min(InOutPOV.Location.Z, FloorZ + 17.0);
	InOutPOV.Location.Z = FMath::Lerp(InOutPOV.Location.Z, Lies, Way);
	const FRotator Was = InOutPOV.Rotation;
	const double Turn = FMath::SmoothStep(0.15, 1.0, T);
	InOutPOV.Rotation = FRotator(FMath::Lerp(FRotator::NormalizeAxis(Was.Pitch), 7.0, Turn), Was.Yaw + 9.0 * Turn, FMath::Lerp(FRotator::NormalizeAxis(Was.Roll), 66.0, Turn));
	return false;
}
