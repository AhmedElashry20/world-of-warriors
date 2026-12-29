#include "World/WowPigeons.h"

#include "Audio/WowSoundSubsystem.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Rules/WowRules.h"

namespace
{
	const TCHAR* const BirdPath = TEXT("/Game/People/SM_Pigeon.SM_Pigeon");
	constexpr float LongAgo = -10000.f;
}

AWowPigeons::AWowPigeons()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = true;
	bAlwaysRelevant = true;
	SetNetUpdateFrequency(5.f);
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	Birds = CreateDefaultSubobject<UInstancedStaticMeshComponent>(TEXT("Birds"));
	Birds->SetupAttachment(GetRootComponent());
	Birds->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Birds->SetGenerateOverlapEvents(false);
	Birds->SetCanEverAffectNavigation(false);
	Birds->bAffectDistanceFieldLighting = false;
	Birds->bAffectDynamicIndirectLighting = false;
	Birds->SetReceivesDecals(false);
	Birds->SetCullDistances(11000, 13000);
	Birds->SetNumCustomDataFloats(Floats);
}

void AWowPigeons::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowPigeons, Rose);
}

float AWowPigeons::ServerTime() const
{
	const AGameStateBase* GS = GetWorld()->GetGameState();
	return GS ? static_cast<float>(GS->GetServerWorldTimeSeconds()) : static_cast<float>(GetWorld()->GetTimeSeconds());
}

bool AWowPigeons::AtRoost() const
{
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	if (!GS)
	{
		return false;
	}
	const Wow::Balance Usual;
	return Wow::Needs::IsNight(GS->HourNow(Usual), Usual);
}

void AWowPigeons::BeginPlay()
{
	Super::BeginPlay();
	if (HasAuthority())
	{
		std::vector<Wow::Vec3> At;
		for (const FVector& P : Places)
		{
			At.push_back(WowConvert::ToRules(P));
		}
		Flight = MakeUnique<Wow::Flocks::Flight>(At);
		Rose.Init(LongAgo, Places.Num());
	}
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	UStaticMesh* Bird = LoadObject<UStaticMesh>(nullptr, BirdPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	if (!Bird || Places.IsEmpty())
	{
		return;
	}
	Birds->SetStaticMesh(Bird);
	FRandomStream Dice(20261229);
	TArray<FTransform> At;
	TArray<float> Own;
	for (int32 I = 0; I < Places.Num(); ++I)
	{
		for (int32 K = 0; K < Wow::Flocks::Birds; ++K)
		{
			At.Add(FTransform(Places[I] + FVector(0.0, 0.0, 1.0)));
			Own.Append({Dice.FRand(), Dice.FRand(), Dice.FRand(), Dice.FRand(), LongAgo, Heights.IsValidIndex(I) ? Heights[I] : 1400.f});
		}
	}
	Birds->AddInstances(At, false, true, false);
	for (int32 K = 0; K < At.Num(); ++K)
	{
		Birds->SetCustomData(K, TArrayView<const float>(&Own[K * Floats], Floats));
	}
	Shown.Init(LongAgo, Places.Num());
	bDrawn = true;
}

void AWowPigeons::OnRep_Rose()
{
	if (!bDrawn)
	{
		return;
	}
	const float Behind = static_cast<float>(GetWorld()->GetTimeSeconds()) - ServerTime();
	UWowSoundSubsystem* Sound = GetWorld()->GetSubsystem<UWowSoundSubsystem>();
	for (int32 I = 0; I < Rose.Num() && I < Shown.Num(); ++I)
	{
		if (Rose[I] == Shown[I])
		{
			continue;
		}
		Shown[I] = Rose[I];
		for (int32 K = 0; K < Wow::Flocks::Birds; ++K)
		{
			Birds->SetCustomDataValue(I * Wow::Flocks::Birds + K, 4, Rose[I] + Behind, false);
		}
		if (Sound && ServerTime() - Rose[I] < 2.f)
		{
			Sound->PlayNear(TEXT("flock_rise"), Places[I] + FVector(0.0, 0.0, 250.0), 5.0);
		}
	}
	Birds->MarkRenderInstancesDirty();
}

void AWowPigeons::Rise(const std::vector<size_t>& Which)
{
	if (Which.empty())
	{
		return;
	}
	for (const size_t I : Which)
	{
		Rose[static_cast<int32>(I)] = ServerTime();
		++Rises;
	}
	OnRep_Rose();      // (a listen host sees them too)
}

void AWowPigeons::Startle(UWorld* World, const FVector& From, double Reach)
{
	for (TActorIterator<AWowPigeons> It(World); World && It; ++It)
	{
		if (It->HasAuthority() && It->Flight && !It->AtRoost())
		{
			It->Rise(It->Flight->Startle(WowConvert::ToRules(From), Reach));
		}
	}
}

void AWowPigeons::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	LookLeft -= DeltaSeconds;
	if (LookLeft > 0.0)
	{
		return;
	}
	LookLeft = LookEvery;
	const bool bGone = AtRoost();
	if (HasAuthority() && Flight)
	{
		Flight->Tick(LookEvery);
		for (TActorIterator<AWowCharacter> It(GetWorld()); It && !bGone; ++It)
		{
			if (It->IsAlive())
			{
				const double Speed = It->GetVelocity().Size2D() * 0.01;
				const int32 Stance = It->Stance();
				Rise(Flight->Startle(WowConvert::ToRules(It->GetActorLocation()), Wow::Flocks::ReachOf(Speed, Speed > 5.2, Stance == Wow::Movement::Crouch, Stance == Wow::Movement::Prone)));
			}
		}
	}
	if (!bDrawn)
	{
		return;
	}
	Birds->SetVisibility(!bGone);
	// Now and then the nearest of them is heard cooing.
	CooLeft -= LookEvery;
	const APlayerController* Player = GetWorld()->GetFirstPlayerController();
	if (CooLeft > 0.0 || bGone || !Player || !Player->PlayerCameraManager)
	{
		return;
	}
	CooLeft = FMath::FRandRange(3.5, 8.0);
	const FVector Ear = Player->PlayerCameraManager->GetCameraLocation();
	int32 Best = INDEX_NONE;
	double Nearest = 2200.0;
	for (int32 I = 0; I < Places.Num() && I < Rose.Num(); ++I)
	{
		const double D = FVector::Dist(Ear, Places[I]);
		if (D < Nearest && ServerTime() - Rose[I] > static_cast<float>(Wow::Flocks::Up))
		{
			Nearest = D;
			Best = I;
		}
	}
	UWowSoundSubsystem* Sound = GetWorld()->GetSubsystem<UWowSoundSubsystem>();
	if (Best != INDEX_NONE && Sound)
	{
		Sound->PlayNear(TEXT("coo"), Places[Best] + FVector(0.0, 0.0, 30.0), -6.0);
	}
}
