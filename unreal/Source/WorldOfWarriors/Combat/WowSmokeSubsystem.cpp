#include "Combat/WowSmokeSubsystem.h"

#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Rules/WowCombat.h"

void UWowSmokeSubsystem::AddCloud(const FVector& Where)
{
	Clouds.Add({Where, GetWorld()->GetTimeSeconds()});
}

bool UWowSmokeSubsystem::Blocks(const FVector& A, const FVector& B)
{
	const double Now = GetWorld()->GetTimeSeconds();
	Clouds.RemoveAll([Now](const FCloud& C) { return Now - C.Born > Wow::Throwables::SmokeTime; });
	const Wow::Vec3 Ra = WowConvert::ToRules(A);
	const Wow::Vec3 Rb = WowConvert::ToRules(B);
	for (const FCloud& C : Clouds)
	{
		if (Wow::Throwables::SmokeBlocks(WowConvert::ToRules(C.At), Now - C.Born, Ra, Rb))
		{
			return true;
		}
	}
	return false;
}
