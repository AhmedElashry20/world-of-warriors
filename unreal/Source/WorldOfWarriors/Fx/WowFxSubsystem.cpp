#include "Fx/WowFxSubsystem.h"

#include "Audio/WowSoundSubsystem.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/AudioComponent.h"
#include "Components/DecalComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "Fx/WowFxCards.h"
#include "Fx/WowFxSet.h"
#include "Fx/WowFxSurfaces.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInterface.h"
#include "Player/WowCharacter.h"
#include "Sound/SoundBase.h"

namespace
{
	constexpr int32 LightPool = 8;
	constexpr int32 CasePool = 36;
}

bool UWowFxSubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	const UWorld* World = Cast<UWorld>(Outer);
	return World && (World->WorldType == EWorldType::Game || World->WorldType == EWorldType::PIE);
}

void UWowFxSubsystem::OnWorldBeginPlay(UWorld& InWorld)
{
	Super::OnWorldBeginPlay(InWorld);
	if (InWorld.GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	const UWowFxSettings* Settings = GetDefault<UWowFxSettings>();
	Set = Settings ? Settings->FxSet.LoadSynchronous() : nullptr;
	if (!Set)
	{
		UE_LOG(LogTemp, Warning, TEXT("Wow effects: no effect set (Tools/import_fx.py makes it); drawing none"));
	}
	const FString Map = InWorld.GetMapName().RightChop(InWorld.StreamingLevelsPrefix.Len());
	const FString Named = TEXT("/Game/Fx/Surfaces_") + Map;
	if (FPackageName::DoesPackageExist(Named))
	{
		Surfaces = LoadObject<UWowFxSurfaces>(nullptr, *(Named + TEXT(".Surfaces_") + Map));
	}
	FActorSpawnParameters Params;
	Params.ObjectFlags |= RF_Transient;
	Host = InWorld.SpawnActor<AActor>(AActor::StaticClass(), FTransform::Identity, Params);
	if (!Host)
	{
		return;
	}
	USceneComponent* Root = NewObject<USceneComponent>(Host);
	Host->SetRootComponent(Root);
	Root->RegisterComponent();
	// The flash lights, made once and reused (a light made per shot would cost a frame on a burst).
	for (int32 I = 0; I < LightPool; ++I)
	{
		UPointLightComponent* L = NewObject<UPointLightComponent>(Host);
		L->SetupAttachment(Root);
		L->SetMobility(EComponentMobility::Movable);
		L->SetCastShadows(false);
		L->SetIntensityUnits(ELightUnits::Candelas);
		L->SetIntensity(0.f);
		L->SetVisibility(false);
		L->RegisterComponent();
		Lights.Add(L);
		LightNow.AddDefaulted();
	}
	if (Set)
	{
		static const FName Kinds[] = {"Struck", "Puff", "Wisp", "Blast", "Flash", "Streak", "Glow", "Bits", "Splash", "Gush", "Fire"};
		static_assert(UE_ARRAY_COUNT(Kinds) == static_cast<int32>(EWowCard::Count));
		TArray<UMaterialInterface*> Looks;
		for (const FName& K : Kinds)
		{
			Looks.Add(Set->Look(K));
		}
		Cards = NewObject<UWowFxCards>(Host);
		Cards->SetupAttachment(Root);
		Cards->SetLooks(Looks);
		Cards->OnStain = [this](const FVector& At, const FVector& Normal, const FVector& Flew, float Size) { Stain(At, Normal, Flew, Size); };
		Cards->RegisterComponent();
		for (int32 I = 0; I < CasePool; ++I)
		{
			UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(Host);
			C->SetupAttachment(Root);
			C->SetMobility(EComponentMobility::Movable);
			C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
			C->SetCastShadow(false);
			C->SetReceivesDecals(false);
			C->SetVisibility(false);
			C->RegisterComponent();
			CaseBodies.Add(C);
		}
	}
	Cases.SetNum(CasePool);
	Tracers.SetNum(Wow::Fx::MaxTracers);
	Holes.SetNum(Wow::Fx::MaxHoles);
	Scorches.SetNum(8);
	Stains.SetNum(72);
	Pools.SetNum(12);
	Clothes.SetNum(40);
}

void UWowFxSubsystem::Deinitialize()
{
	if (Cards)
	{
		Cards->OnStain = nullptr;
	}
	Super::Deinitialize();
}

TStatId UWowFxSubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowFxSubsystem, STATGROUP_Tickables);
}

void UWowFxSubsystem::Tick(float DeltaTime)
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_DedicatedServer || !Host)
	{
		return;
	}
	StepAir(DeltaTime);
	StepLights(DeltaTime);
	if (!Set)
	{
		return;
	}
	StepTracers(DeltaTime);
	StepOwnFlash(DeltaTime);
	StepCases(DeltaTime);
	StepBarrels(DeltaTime);
	StepWounded(DeltaTime);
	StepMarks(DeltaTime);
	StepClouds(DeltaTime);
	StepView(DeltaTime);
	if (Cards)
	{
		Warm();
		Cards->Step(DeltaTime, Wind * 100.0);
	}
}

void UWowFxSubsystem::Warm()
{
	// Each look drawn once at the start, a speck too faint to see: the first shot of a match does not
	// wait for the graphics card to learn how.
	FVector Camera;
	if (WarmLeft <= 0 || !Ear(Camera))
	{
		return;
	}
	--WarmLeft;
	const FVector Fore = GetWorld()->GetFirstPlayerController()->PlayerCameraManager->GetCameraRotation().Vector();
	for (int32 K = 0; K < static_cast<int32>(EWowCard::Count); ++K)
	{
		FWowCard C;
		C.Kind = static_cast<EWowCard>(K);
		C.At = Camera + Fore * 150.0;
		C.Wide = C.WideTo = 0.2f;
		C.From = C.To = FLinearColor(0.f, 0.f, 0.f, 0.004f);
		C.FadeOut = 0.f;
		C.Gain = 0.f;
		Cards->Now(C);
	}
}

bool UWowFxSubsystem::Ear(FVector& Out) const
{
	const APlayerController* PC = GetWorld() ? GetWorld()->GetFirstPlayerController() : nullptr;
	if (!PC || !PC->PlayerCameraManager)
	{
		return false;
	}
	Out = PC->PlayerCameraManager->GetCameraLocation();
	return true;
}

AWowCharacter* UWowFxSubsystem::Mine() const
{
	const APlayerController* PC = GetWorld() ? GetWorld()->GetFirstPlayerController() : nullptr;
	return PC ? Cast<AWowCharacter>(PC->GetPawn()) : nullptr;
}

const Wow::Balance& UWowFxSubsystem::Numbers() const
{
	static const Wow::Balance Defaults;
	const AWowCharacter* Me = Mine();
	return Me ? Me->Rules() : Defaults;
}

FVector UWowFxSubsystem::Around(const FVector& Way, double Degrees)
{
	// Within a cone about the way, even over its cap.
	const double Z = 1.0 - Rng.Unit() * (1.0 - FMath::Cos(FMath::DegreesToRadians(FMath::Min(Degrees, 180.0))));
	const double A = Rng.Unit() * 2.0 * UE_DOUBLE_PI, R = FMath::Sqrt(FMath::Max(0.0, 1.0 - Z * Z));
	FVector X, Y;
	Way.FindBestAxisVectors(X, Y);
	return Way * Z + X * (R * FMath::Cos(A)) + Y * (R * FMath::Sin(A));
}

void UWowFxSubsystem::Light(const FVector& At, float Power, double Seconds, double RangeM, const FLinearColor& Colour)
{
	FVector Camera;
	const bool bCamera = Ear(Camera);
	if (Power <= 0.f || (bCamera && FVector::Dist(Camera, At) > (LightsWithin + RangeM * 2.0) * 100.0))
	{
		return;
	}
	// A free light, else the one farthest from the camera (a near flash matters more).
	int32 Pick = INDEX_NONE;
	double Farthest = -1.0;
	for (int32 I = 0; I < Lights.Num(); ++I)
	{
		if (LightNow[I].Left <= 0.0)
		{
			Pick = I;
			break;
		}
		const double D = bCamera ? FVector::Dist(Camera, Lights[I]->GetComponentLocation()) : 0.0;
		if (D > Farthest)
		{
			Farthest = D;
			Pick = I;
		}
	}
	if (Pick == INDEX_NONE || !Lights[Pick])
	{
		return;
	}
	UPointLightComponent* L = Lights[Pick];
	L->SetWorldLocation(At);
	L->SetAttenuationRadius(static_cast<float>(RangeM * 100.0));
	L->SetLightColor(Colour);
	L->SetIntensity(Power);
	// (A blast's own light would burn the smoke about it white, in the squares smoke is lit by. What burns in it glows by itself.)
	L->SetAffectTranslucentLighting(Power < 400.f);
	L->SetVisibility(true);
	LightNow[Pick] = {Seconds, FMath::Max(Seconds, 0.001), Power};
}

void UWowFxSubsystem::StepLights(float DeltaTime)
{
	for (int32 I = 0; I < Lights.Num(); ++I)
	{
		FLightNow& N = LightNow[I];
		if (N.Left <= 0.0 || !Lights[I])
		{
			continue;
		}
		N.Left -= DeltaTime;
		if (N.Left <= 0.0)
		{
			Lights[I]->SetVisibility(false);
			continue;
		}
		const float Share = static_cast<float>(N.Left / N.Whole);
		Lights[I]->SetIntensity(N.Power * Share * Share);
	}
}

UDecalComponent* UWowFxSubsystem::Decal(UMaterialInterface* Material, const FVector& At, const FVector& Normal, double Size, double Depth,
	const FLinearColor& Mark, float LifeSpan, float FadeDelay, double Roll)
{
	if (!Material || !Host)
	{
		return nullptr;
	}
	// Facing out of the surface, turned about it. The decal's X is its depth (kept thin: it paints
	// the surface, not what stands on it).
	FRotator Facing = (-Normal).Rotation();
	Facing.Roll = static_cast<float>(Roll);
	const float Half = static_cast<float>(Size * 50.0);
	UDecalComponent* D = UGameplayStatics::SpawnDecalAtLocation(GetWorld(), Material, FVector(static_cast<float>(Depth * 50.0), Half, Half), At, Facing, LifeSpan);
	if (D)
	{
		D->SetDecalColor(Mark);
		D->SetFadeScreenSize(0.002f);
		if (FadeDelay > 0.f)
		{
			D->SetFadeOut(FadeDelay, LifeSpan - FadeDelay, false);
		}
	}
	return D;
}

void UWowFxSubsystem::Keep(TArray<TWeakObjectPtr<UDecalComponent>>& Slots, Wow::Fx::Ring& Ring, UDecalComponent* New)
{
	// The oldest goes when a new one needs its place.
	TWeakObjectPtr<UDecalComponent>& Slot = Slots[Ring.Next()];
	if (UDecalComponent* Old = Slot.Get())
	{
		Old->DestroyComponent();
	}
	Slot = New;
}

void UWowFxSubsystem::PlayAt(const char* Key, const FVector& At, double Db)
{
	if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
	{
		Sounds->PlayNear(UTF8_TO_TCHAR(Key), At, Db);
	}
}

UAudioComponent* UWowFxSubsystem::Loop(UAudioComponent*& Slot, FName Sound, float Volume)
{
	USoundBase* S = Set ? Set->Sound(Sound) : nullptr;
	if (!S)
	{
		return nullptr;
	}
	if (Volume < 0.004f)
	{
		if (Slot && Slot->IsPlaying())
		{
			Slot->Stop();
		}
		return Slot;
	}
	if (!Slot)
	{
		Slot = UGameplayStatics::CreateSound2D(GetWorld(), S, 1.f, 1.f, 0.f, nullptr, false, false);
		if (!Slot)
		{
			return nullptr;
		}
		Slot->bIsUISound = false;
	}
	Slot->SetVolumeMultiplier(Volume);
	if (!Slot->IsPlaying())
	{
		Slot->Play(FMath::FRandRange(0.f, 5.f));
	}
	return Slot;
}
