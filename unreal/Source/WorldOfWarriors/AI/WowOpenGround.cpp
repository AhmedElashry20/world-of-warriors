#include "AI/WowOpenGround.h"

#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerStart.h"
#include "NavigationSystem.h"

namespace
{
	// Half the breadth of the ground two sides fight over (cm), as the bots' rounds have it.
	constexpr double HalfWidth = 3800.0;
}

bool WowGround::Open(UWorld* World, const FVector& Near, double Reach, double Radius, FVector& Out, bool bSky)
{
	UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
	const ANavigationData* Ground = Nav ? Nav->GetDefaultNavDataInstance() : nullptr;
	const TActorIterator<APlayerStart> Start(World);
	FNavLocation From;
	if (!Ground || !Start || !Nav->ProjectPointToNavigation(Start->GetActorLocation(), From, FVector(300.0, 300.0, 400.0), Ground))
	{
		return false;
	}
	double Best = -1.0e9;
	for (double R = 0.0; R <= Reach; R += FMath::Max(300.0, Reach / 6.0))
	{
		const int32 Ways = R > 0.0 ? 10 : 1;
		for (int32 K = 0; K < Ways; ++K)
		{
			const FVector Want = Near + FRotator(0.0, 360.0 * K / Ways + R * 0.1, 0.0).Vector() * R;
			FNavLocation On;
			// (Low: a roof is not what is asked for.)
			if (!Nav->ProjectPointToNavigation(Want, On, FVector(150.0, 150.0, 250.0), Ground))
			{
				continue;
			}
			// How far it is open round it.
			double Room = 0.0;
			for (int32 Side = 0; Side < 8; ++Side)
			{
				FVector Hit;
				const FVector Edge = On.Location + FRotator(0.0, 45.0 * Side, 0.0).Vector() * Radius;
				const bool bShort = UNavigationSystemV1::NavigationRaycast(World, On.Location, Edge, Hit);
				Room += (bShort ? FVector::Dist2D(On.Location, Hit) : Radius) / (Radius * 8.0);
			}
			const double Worth = Room - 0.5 * R / FMath::Max(Reach, 1.0);
			if (Worth <= Best)
			{
				continue;
			}
			FHitResult Roof;
			if (bSky && World->SweepSingleByObjectType(Roof, On.Location + FVector(0.0, 0.0, 40000.0), On.Location + FVector(0.0, 0.0, 260.0), FQuat::Identity,
						FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), FCollisionShape::MakeSphere(180.f)))
			{
				continue;
			}
			FPathFindingQuery Query(nullptr, *Ground, From.Location, On.Location);
			Query.SetAllowPartialPaths(false);
			if (Nav->TestPathSync(Query))
			{
				Best = Worth;
				Out = On.Location;
			}
		}
	}
	return Best > -1.0e9;
}

bool WowGround::Ends(UWorld* World, FVector (&Out)[2])
{
	int32 Count[2] = {0, 0};
	Out[0] = Out[1] = FVector::ZeroVector;
	for (TActorIterator<APlayerStart> It(World); It; ++It)
	{
		for (int32 T = 0; T < 2; ++T)
		{
			if (It->PlayerStartTag == FName(*FString::Printf(TEXT("Team%d"), T)))
			{
				Out[T] += It->GetActorLocation();
				++Count[T];
			}
		}
	}
	if (Count[0] == 0 || Count[1] == 0)
	{
		return false;
	}
	Out[0] /= Count[0];
	Out[1] /= Count[1];
	return FVector::Dist2D(Out[0], Out[1]) > 1000.0;
}

TArray<FVector> WowGround::Between(UWorld* World, const TArray<FVector2D>& Shares, double Radius)
{
	TArray<FVector> Places;
	FVector E[2];
	if (!Ends(World, E))
	{
		return Places;
	}
	const FVector Along = E[1] - E[0];
	const FVector Right = FVector::CrossProduct(FVector::UpVector, Along.GetSafeNormal2D());
	for (const FVector2D& S : Shares)
	{
		const FVector Want = E[0] + Along * S.X + Right * S.Y * HalfWidth;
		FVector Found;
		if (!Open(World, Want, 2600.0, Radius, Found))
		{
			return TArray<FVector>();
		}
		Places.Add(Found);
	}
	return Places;
}
