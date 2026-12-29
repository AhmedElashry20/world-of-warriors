#include "World/WowPlayArea.h"

#include "Components/SceneComponent.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerStart.h"
#include "Core/WowConvert.h"
#include "Rules/WowGround.h"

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

const std::vector<Wow::Vec3>& AWowPlayArea::Known() const
{
	if (KnownStreets.size() != static_cast<size_t>(Streets.Num()))
	{
		KnownStreets.clear();
		for (const FVector& P : Streets)
		{
			KnownStreets.push_back(WowConvert::ToRules(P));
		}
	}
	return KnownStreets;
}

double AWowPlayArea::GroundAt(const FVector2D& At, double Else) const
{
	return Wow::Ground::At(Known(), WowConvert::GroundToRules(FVector(At, 0.0)), Else / 100.0) * 100.0;
}

double AWowPlayArea::GroundForPlane(const FBox2D& Area, double Else) const
{
	return Wow::Ground::ForPlane(Known(), WowConvert::AreaToRules<Wow::Rect>(Area), Else / 100.0) * 100.0;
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
