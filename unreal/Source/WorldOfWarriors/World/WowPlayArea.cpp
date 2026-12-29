#include "World/WowPlayArea.h"

#include "Components/SceneComponent.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerStart.h"

AWowPlayArea::AWowPlayArea()
{
	PrimaryActorTick.bCanEverTick = false;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Middle"));
}

const AWowPlayArea* AWowPlayArea::In(const UWorld* World)
{
	if (World)
	{
		if (TActorIterator<AWowPlayArea> It(World); It)
		{
			return *It;
		}
	}
	return nullptr;
}

FBox2D AWowPlayArea::Box() const
{
	const FVector2D Middle(GetActorLocation());
	return FBox2D(Middle - Half, Middle + Half);
}

FVector2D AWowPlayArea::OnStreet(const FVector2D& At) const
{
	FVector2D Best = At;
	double Nearest = TNumericLimits<double>::Max();
	for (const FVector& P : Streets)
	{
		const double D = FVector2D::DistSquared(FVector2D(P), At);
		if (D < Nearest)
		{
			Nearest = D;
			Best = FVector2D(P);
		}
	}
	return Best;
}

FVector2D AWowPlayArea::StartsOf(int32 Team) const
{
	const FName Tag(*FString::Printf(TEXT("Team%d"), Team));
	FVector2D Sum = FVector2D::ZeroVector;
	int32 Count = 0;
	for (TActorIterator<APlayerStart> It(GetWorld()); It; ++It)
	{
		if (It->PlayerStartTag == Tag)
		{
			Sum += FVector2D(It->GetActorLocation());
			++Count;
		}
	}
	return Count > 0 ? Sum / Count : FVector2D(Landmark);
}
