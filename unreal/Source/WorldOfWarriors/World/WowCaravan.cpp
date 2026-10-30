#include "World/WowCaravan.h"

#include "GameFramework/GameStateBase.h"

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
	// Not plain replicated movement: the clients move it along its route themselves (Path).
	SetReplicateMovement(false);
	PrimaryActorTick.bCanEverTick = true;
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
}

void AWowCaravan::Track(AWowCaravanRoute* Route, double Along)
{
	UWorld* World = GetWorld();
	if (!World || !HasAuthority() || !Route)
	{
		return;
	}
	const AGameStateBase* GS = World->GetGameState();
	const double Now = GS ? GS->GetServerWorldTimeSeconds() : World->GetTimeSeconds();
	// Its pace, smoothed (it stops to wait for its escort, starts again).
	if (LastAlong >= 0.0 && Now > LastAt)
	{
		const double Step = (Along - LastAlong) / (Now - LastAt);
		Pace = Step <= 0.0 ? 0.0 : FMath::Lerp(Pace, Step, 0.3);
	}
	LastAlong = Along;
	LastAt = Now;
	FVector Forward;
	const FVector Where = Route->At(Along, &Forward);
	Place(Where, Forward);
	// Told again when the clients' reckoning would be half a metre off, its pace changed, or every 2 s.
	const double Reckoned = Path.Along + Path.Speed * (Now - Path.At);
	if (Path.Route != Route || FMath::Abs(Reckoned - Along) > 0.5 || FMath::Abs(Path.Speed - Pace) > 0.1 || Now - Path.At > 2.0)
	{
		Path.Route = Route;
		Path.Along = static_cast<float>(Along);
		Path.Speed = static_cast<float>(Pace);
		Path.At = Now;
	}
}

void AWowCaravan::Halt()
{
	UWorld* World = GetWorld();
	if (!World || !HasAuthority() || !Path.Route)
	{
		return;
	}
	const AGameStateBase* GS = World->GetGameState();
	Pace = 0.0;
	Path.Along = static_cast<float>(LastAlong >= 0.0 ? LastAlong : Path.Along);
	Path.Speed = 0.f;
	Path.At = GS ? GS->GetServerWorldTimeSeconds() : World->GetTimeSeconds();
}

void AWowCaravan::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	UWorld* World = GetWorld();
	const AWowCaravanRoute* R = Path.Route.Get();
	const AGameStateBase* GS = World ? World->GetGameState() : nullptr;
	if (!World || HasAuthority() || !R || !GS)
	{
		return;
	}
	// Reckoned from the last word (at most 3 s on: a lost word does not send it off the end).
	const double Since = FMath::Clamp(GS->GetServerWorldTimeSeconds() - Path.At, 0.0, 3.0);
	const double Along = FMath::Clamp(Path.Along + Path.Speed * Since, 0.0, R->LengthMetres());
	FVector Forward;
	const FVector Want = R->At(Along, &Forward);
	// Eased onto the reckoning (a small correction does not jump; a big one, the first, snaps).
	const FVector Now = FVector::DistSquared(GetActorLocation(), Want) > FMath::Square(300.0) ? Want
		: FMath::VInterpTo(GetActorLocation(), Want, DeltaSeconds, 8.f);
	SetActorLocationAndRotation(Now, FMath::RInterpTo(GetActorRotation(), FRotator(0.0, Forward.Rotation().Yaw, 0.0), DeltaSeconds, 6.f));
}

void AWowCaravan::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowCaravan, Health);
	DOREPLIFETIME(AWowCaravan, MaxHealth);
	DOREPLIFETIME(AWowCaravan, Progress);
	DOREPLIFETIME(AWowCaravan, Path);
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
