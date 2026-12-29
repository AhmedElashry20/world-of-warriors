#include "World/WowShutters.h"

#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/GameStateBase.h"
#include "Materials/MaterialInterface.h"
#include "Net/UnrealNetwork.h"

AWowShutters::AWowShutters()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.TickInterval = 0.5f;
	bReplicates = true;
	bAlwaysRelevant = true;
	SetNetUpdateFrequency(4.f);
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	Sheets = CreateDefaultSubobject<UInstancedStaticMeshComponent>(TEXT("Sheets"));
	Sheets->SetupAttachment(GetRootComponent());
	Sheets->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Sheets->SetGenerateOverlapEvents(false);
	Sheets->SetCanEverAffectNavigation(false);
	Sheets->SetCastShadow(false);
	Sheets->bAffectDistanceFieldLighting = false;
	Sheets->bAffectDynamicIndirectLighting = false;
	Sheets->SetCullDistances(9000, 11000);
	Sheets->SetNumCustomDataFloats(Floats);
}

void AWowShutters::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowShutters, Moved);
}

float AWowShutters::ServerTime() const
{
	const AGameStateBase* GS = GetWorld()->GetGameState();
	return GS ? static_cast<float>(GS->GetServerWorldTimeSeconds()) : static_cast<float>(GetWorld()->GetTimeSeconds());
}

int32 AWowShutters::Down() const
{
	int32 N = 0;
	for (const float M : Moved)
	{
		N += M > 0.f;
	}
	return N;
}

void AWowShutters::BeginPlay()
{
	Super::BeginPlay();
	if (HasAuthority())
	{
		Moved.Init(0.f, Fronts.Num());
		LastShot.Init(-1000.f, Fronts.Num());
	}
	if (GetNetMode() == NM_DedicatedServer || Fronts.IsEmpty())
	{
		return;
	}
	UStaticMesh* Sheet = LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Plane.Plane"));
	UMaterialInterface* Look = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/People/Materials/M_Shutter.M_Shutter"), nullptr, LOAD_NoWarn | LOAD_Quiet);
	if (!Sheet || !Look)
	{
		return;
	}
	Sheets->SetStaticMesh(Sheet);
	Sheets->SetMaterial(0, Look);
	// (The engine's plane lies flat, a metre a side: stood up, its top up, its face out of the shop.)
	const FQuat Up = FRotationMatrix::MakeFromZY(FVector::ForwardVector, FVector::UpVector).ToQuat();
	TArray<FTransform> At;
	for (const FTransform& F : Fronts)
	{
		const FVector Size = F.GetScale3D();
		At.Add(FTransform(F.GetRotation() * Up, F.GetLocation(), FVector(Size.Y, Size.Z, 1.0)));
	}
	Sheets->AddInstances(At, false, true, false);
	FRandomStream Dice(77);
	for (int32 I = 0; I < Fronts.Num(); ++I)
	{
		const float Own[Floats] = {0.f, 0.f, static_cast<float>(Fronts[I].GetScale3D().Z * 100.0), Dice.FRand()};
		Sheets->SetCustomData(I, TArrayView<const float>(Own, Floats));
	}
	bDrawn = true;
	OnRep_Moved();
}

void AWowShutters::OnRep_Moved()
{
	if (!bDrawn)
	{
		return;
	}
	const float Behind = static_cast<float>(GetWorld()->GetTimeSeconds()) - ServerTime();
	for (int32 I = 0; I < Moved.Num() && I < Fronts.Num(); ++I)
	{
		Sheets->SetCustomDataValue(I, 0, FMath::Abs(Moved[I]) + Behind, false);
		Sheets->SetCustomDataValue(I, 1, FMath::Sign(Moved[I]), false);
	}
	Sheets->MarkRenderInstancesDirty();
}

void AWowShutters::HeardShot(UWorld* World, const FVector& From)
{
	for (TActorIterator<AWowShutters> It(World); World && It; ++It)
	{
		if (!It->HasAuthority())
		{
			continue;
		}
		const float Now = It->ServerTime();
		bool bAny = false;
		for (int32 I = 0; I < It->Moved.Num(); ++I)
		{
			if (FVector::Dist2D(It->Fronts[I].GetLocation(), From) > Hears)
			{
				continue;
			}
			It->LastShot[I] = Now;
			if (It->Moved[I] <= 0.f)
			{
				// (Each hand on its own chain: the nearer the shot the sooner, and no two together.)
				It->Moved[I] = Now + 0.4f + static_cast<float>(FVector::Dist2D(It->Fronts[I].GetLocation(), From) / 4500.0) * 1.6f + FMath::FRand() * 1.8f;
				bAny = true;
			}
		}
		if (bAny)
		{
			It->OnRep_Moved();
		}
	}
}

void AWowShutters::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!HasAuthority())
	{
		return;
	}
	const float Now = ServerTime();
	bool bAny = false;
	for (int32 I = 0; I < Moved.Num(); ++I)
	{
		if (Moved[I] > 0.f && Now - LastShot[I] > QuietFor)
		{
			Moved[I] = -(Now + FMath::FRand() * 12.f);
			LastShot[I] = Now + 12.f;
			bAny = true;
		}
	}
	if (bAny)
	{
		OnRep_Moved();
	}
}
