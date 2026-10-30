#include "World/WowCaravan.h"

#include "Components/SceneComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Net/UnrealNetwork.h"

// ---- A route -----------------------------------------------------------------------------------

AWowCaravanRoute::AWowCaravanRoute()
{
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
}

TArray<FVector> AWowCaravanRoute::WorldPoints() const
{
	TArray<FVector> Out;
	Out.Add(GetActorLocation());
	for (const FVector& P : Points)
	{
		Out.Add(GetActorTransform().TransformPosition(P));
	}
	return Out;
}

double AWowCaravanRoute::LengthMetres() const
{
	const TArray<FVector> W = WorldPoints();
	double L = 0.0;
	for (int32 I = 1; I < W.Num(); ++I)
	{
		L += FVector::Dist(W[I - 1], W[I]);
	}
	return L / 100.0;
}

FVector AWowCaravanRoute::At(double Metres, FVector* Forward) const
{
	const TArray<FVector> W = WorldPoints();
	double Left = FMath::Max(0.0, Metres) * 100.0;
	for (int32 I = 1; I < W.Num(); ++I)
	{
		const double Seg = FVector::Dist(W[I - 1], W[I]);
		if (Left <= Seg || I == W.Num() - 1)
		{
			const FVector Dir = Seg > 0.0 ? (W[I] - W[I - 1]) / Seg : FVector::ForwardVector;
			if (Forward)
			{
				*Forward = Dir;
			}
			return W[I - 1] + Dir * FMath::Min(Left, Seg);
		}
		Left -= Seg;
	}
	if (Forward)
	{
		*Forward = FVector::ForwardVector;
	}
	return W[0];
}

AWowCaravanRoute* AWowCaravanRoute::Find(UWorld* InWorld, FName Name)
{
	for (TActorIterator<AWowCaravanRoute> It(InWorld); It; ++It)
	{
		if (It->Route == Name)
		{
			return *It;
		}
	}
	return nullptr;
}

// ---- A caravan ---------------------------------------------------------------------------------

AWowCaravan::AWowCaravan()
{
	bReplicates = true;
	SetReplicateMovement(true);
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
}

void AWowCaravan::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowCaravan, Health);
	DOREPLIFETIME(AWowCaravan, MaxHealth);
	DOREPLIFETIME(AWowCaravan, Progress);
}

void AWowCaravan::Place(const FVector& Where, const FVector& Forward)
{
	SetActorLocationAndRotation(Where, FRotator(0.0, Forward.Rotation().Yaw, 0.0));
}

void AWowCaravan::SetState(float InHealth, float InMaxHealth, float InProgress)
{
	Health = InHealth;
	MaxHealth = InMaxHealth;
	Progress = InProgress;
}
