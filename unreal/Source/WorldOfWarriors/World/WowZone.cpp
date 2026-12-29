#include "World/WowZone.h"

#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Rules/WowMath.h"
#include "World/WowOpSet.h"

namespace
{
	constexpr double WallHigh = 14000.0;  // cm
	constexpr double LineHigh = 260.0;
	constexpr double Foot = 400.0;        // how far under the ground it begins (the streets are not flat)
}

AWowZoneView::AWowZoneView()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = false;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Place"));
	Now = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Now"));
	Next = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Next"));
	for (UStaticMeshComponent* C : {Now, Next})
	{
		C->SetupAttachment(RootComponent);
		C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		C->SetCanEverAffectNavigation(false);
		C->SetCastShadow(false);
		C->SetVisibility(false);
	}
}

void AWowZoneView::Put(UStaticMeshComponent* Wall, UMaterialInstanceDynamic* Look, const FVector2D& At, double Wide, double High) const
{
	// (The mesh is a metre round and a metre high.)
	Wall->SetWorldLocation(FVector(At, Ground - Foot));
	Wall->SetWorldScale3D(FVector(Wide / 100.0, Wide / 100.0, (High + Foot) / 100.0));
	Wall->SetVisibility(true);
	if (Look)
	{
		Look->SetScalarParameterValue(TEXT("Round"), static_cast<float>(Wow::Math::Tau * Wide / 100.0));
		Look->SetScalarParameterValue(TEXT("High"), static_cast<float>((High + Foot) / 100.0));
	}
}

void AWowZoneView::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	if (!NowLook)
	{
		const UWowOpSet* Set = UWowOpSet::Get();
		UStaticMesh* M = Set ? Set->Mesh(TEXT("zone")) : nullptr;
		if (!M)
		{
			SetActorTickEnabled(false);
			return;
		}
		Now->SetStaticMesh(M);
		Next->SetStaticMesh(M);
		NowLook = Now->CreateDynamicMaterialInstance(0);
		NextLook = Next->CreateDynamicMaterialInstance(0);
		if (NextLook)
		{
			NextLook->SetScalarParameterValue(TEXT("Wall"), 0.f);
			NextLook->SetVectorParameterValue(TEXT("Hue"), FLinearColor(0.85f, 0.92f, 1.f));
		}
		for (UMaterialInstanceDynamic* L : {NowLook, NextLook})
		{
			if (L)
			{
				L->SetScalarParameterValue(TEXT("Foot"), static_cast<float>(Foot / 100.0));
			}
		}
	}
	if (!GS || GS->ZoneRadius <= 0.f || GS->Phase != EWowMatchPhase::Playing)
	{
		Now->SetVisibility(false);
		Next->SetVisibility(false);
		Radius = 0.0;
		return;
	}
	const FVector2D Want(GS->ZoneCentre);
	if (!bGround)
	{
		// The street under the middle of it (a roof there only lifts the wall's foot by a storey or so).
		const FVector From(Want, 20000.0);
		Ground = 0.0;
		TArray<FHitResult> Hits;
		if (GetWorld()->LineTraceMultiByObjectType(Hits, From, From - FVector(0.0, 0.0, 40000.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
		{
			Ground = Hits.Last().ImpactPoint.Z;
		}
		bGround = true;
	}
	// Smoothly between what the server says.
	const double K = Radius <= 0.0 || FMath::Abs(Radius - GS->ZoneRadius) > 4000.0 ? 1.0 : 1.0 - FMath::Exp(-6.0 * DeltaSeconds);
	Radius += (GS->ZoneRadius - Radius) * K;
	Centre += (Want - Centre) * K;
	Put(Now, NowLook, Centre, FMath::Max(Radius, 1.0), WallHigh);
	const bool bNext = GS->ZoneNextRadius > 0.f && GS->ZoneNextRadius < GS->ZoneRadius - 50.f;
	if (bNext)
	{
		Put(Next, NextLook, FVector2D(GS->ZoneNextCentre), GS->ZoneNextRadius, LineHigh);
	}
	else
	{
		Next->SetVisibility(false);
	}
}

bool UWowZoneSubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	const UWorld* World = Cast<UWorld>(Outer);
	return Super::ShouldCreateSubsystem(Outer) && World && World->IsGameWorld() && !IsRunningDedicatedServer();
}

TStatId UWowZoneSubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowZoneSubsystem, STATGROUP_Tickables);
}

void UWowZoneSubsystem::Tick(float DeltaTime)
{
	const AWowGameState* GS = View ? nullptr : GetWorld()->GetGameState<AWowGameState>();
	if (GS && GS->ZoneRadius > 0.f && GetWorld()->GetNetMode() != NM_DedicatedServer)
	{
		FActorSpawnParameters Params;
		Params.ObjectFlags |= RF_Transient;
		View = GetWorld()->SpawnActor<AWowZoneView>(Params);
	}
}
