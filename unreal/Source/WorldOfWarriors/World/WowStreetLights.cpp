#include "World/WowStreetLights.h"

#include "Camera/PlayerCameraManager.h"
#include "Components/PointLightComponent.h"
#include "Components/SpotLightComponent.h"
#include "Engine/World.h"
#include "Fx/WowFxSubsystem.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"

namespace
{
	// (Against a sun of 9 and a moon of 0.36 on the ground: Tools/import_city.py, light().)
	TAutoConsoleVariable<float> CVarLamp(TEXT("wow.StreetLamp"), 230.f, TEXT("A street lamp's light (candela)"));
	TAutoConsoleVariable<float> CVarLantern(TEXT("wow.DoorLantern"), 6.f, TEXT("A door lantern's light (candela)"));
	TAutoConsoleVariable<int32> CVarShadows(TEXT("wow.LampShadows"), 1, TEXT("Whether the street lamps throw shadows"));

	constexpr int32 LampPool = 24;
	constexpr int32 LanternPool = 40;
	constexpr double PickEvery = 0.25;   // s
	// The Godot version's colours of the same lamps (night_light.gdshaderinc, night_light.gd).
	const FLinearColor LampColour(1.f, 0.7f, 0.42f);
	const FLinearColor LanternColour(1.f, 0.62f, 0.32f);
	// The old sodium lamps and the cold white ones put up since.
	const FLinearColor SodiumColour(1.f, 0.56f, 0.24f);
	const FLinearColor LedColour(0.78f, 0.88f, 1.f);
}

AWowStreetLights::AWowStreetLights()
{
	PrimaryActorTick.bCanEverTick = true;
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	RootComponent->SetMobility(EComponentMobility::Movable);
	SetCanBeDamaged(false);
}

void AWowStreetLights::BeginPlay()
{
	Super::BeginPlay();
	if (GetNetMode() == NM_DedicatedServer || (Lamps.IsEmpty() && Lanterns.IsEmpty()))
	{
		SetActorTickEnabled(false);
		return;
	}
	const auto Make = [this](FKind& Kind, const TArray<FVector>& Places, int32 Most, double Reach, bool bStreet)
	{
		Kind.Places = &Places;
		Kind.Reach = Reach;
		for (int32 I = 0; I < FMath::Min(Most, Places.Num()); ++I)
		{
			UPointLightComponent* L = nullptr;
			if (bStreet)
			{
				USpotLightComponent* Spot = NewObject<USpotLightComponent>(this);
				Spot->SetOuterConeAngle(76.f);
				Spot->SetInnerConeAngle(30.f);
				Spot->SetRelativeRotation(FRotator(-90.0, 0.0, 0.0));
				L = Spot;
			}
			else
			{
				L = NewObject<UPointLightComponent>(this);
			}
			L->SetupAttachment(RootComponent);
			L->SetMobility(EComponentMobility::Movable);
			L->SetIntensityUnits(ELightUnits::Candelas);
			L->SetLightColor(bStreet ? LampColour : LanternColour, false);
			L->SetAttenuationRadius(bStreet ? 1700.f : 900.f);
			L->SetSourceRadius(bStreet ? 14.f : 6.f);
			L->SetCastShadows(bStreet && CVarShadows.GetValueOnGameThread() != 0);
			L->SetVolumetricScatteringIntensity(bStreet ? 1.5f : 0.f);
			L->SetIntensity(0.f);
			L->SetVisibility(false);
			L->RegisterComponent();
			Kind.Pool.Add(L);
			Kind.At.Add(INDEX_NONE);
			Made.Add(L);
		}
	};
	Make(Kinds[0], Lamps, LampPool, 16000.0, true);
	Make(Kinds[1], Lanterns, LanternPool, 8000.0, false);
}

void AWowStreetLights::Pick(FKind& Kind, const FVector& Eye)
{
	const TArray<FVector>& Places = *Kind.Places;
	TArray<TPair<double, int32>> Near;
	for (int32 I = 0; I < Places.Num(); ++I)
	{
		const double D = FVector::Dist2D(Places[I], Eye);
		if (D < Kind.Reach)
		{
			Near.Emplace(D, I);
		}
	}
	Near.Sort([](const TPair<double, int32>& A, const TPair<double, int32>& B) { return A.Key < B.Key; });
	// (More of them than lights: the last one shown is dark already when the next takes its light.)
	Kind.Fade = Near.Num() > Kind.Pool.Num() ? Near[Kind.Pool.Num()].Key : Kind.Reach;
	Near.SetNum(FMath::Min(Near.Num(), Kind.Pool.Num()));
	// A light stays at its lamp as long as that is one of the nearest.
	TSet<int32> Wanted;
	for (const TPair<double, int32>& N : Near)
	{
		Wanted.Add(N.Value);
	}
	for (int32& At : Kind.At)
	{
		if (At != INDEX_NONE && Wanted.Remove(At) == 0)
		{
			At = INDEX_NONE;
		}
	}
	int32 Free = 0;
	for (const int32 I : Wanted)
	{
		while (Kind.At.IsValidIndex(Free) && Kind.At[Free] != INDEX_NONE)
		{
			++Free;
		}
		if (!Kind.At.IsValidIndex(Free))
		{
			break;
		}
		Kind.At[Free] = I;
		Kind.Pool[Free]->SetWorldLocation(Places[I]);
		if (&Kind == &Kinds[0])
		{
			// (A street was done at a time: the lamps near each other are mostly of a kind.)
			const uint32 Street = GetTypeHash(FIntPoint(FMath::FloorToInt32(Places[I].X / 9000.0), FMath::FloorToInt32(Places[I].Y / 9000.0)));
			const float Own = static_cast<float>((Street * 2654435761u) >> 8) / 16777216.f;
			Kind.Pool[Free]->SetLightColor(Own < Cold ? LedColour : FMath::Lerp(SodiumColour, LampColour, Own), false);
		}
	}
}

void AWowStreetLights::Shine(FKind& Kind, const FVector& Eye, float Candela, float Night)
{
	for (int32 I = 0; I < Kind.Pool.Num(); ++I)
	{
		ULocalLightComponent* L = Kind.Pool[I];
		float Power = 0.f;
		if (Kind.At[I] != INDEX_NONE)
		{
			const double D = FVector::Dist2D((*Kind.Places)[Kind.At[I]], Eye);
			Power = Candela * Night * static_cast<float>(1.0 - FMath::SmoothStep(Kind.Fade * 0.67, Kind.Fade, D));
		}
		const bool bOn = Power > Candela * 0.004f;
		if (bOn && !FMath::IsNearlyEqual(L->Intensity, Power, Candela * 0.004f))
		{
			L->SetIntensity(Power);
		}
		if (L->IsVisible() != bOn)
		{
			L->SetVisibility(bOn);
		}
	}
}

void AWowStreetLights::Tick(float DeltaTime)
{
	Super::Tick(DeltaTime);
	const UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>();
	const float Night = Fx ? Fx->NightShare() : 0.f;
	if (Night <= 0.f && !bShown)
	{
		return;
	}
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	if (!PC || !PC->PlayerCameraManager)
	{
		return;
	}
	const FVector Eye = PC->PlayerCameraManager->GetCameraLocation();
	PickLeft -= DeltaTime;
	const bool bPick = PickLeft <= 0.0;
	if (bPick)
	{
		PickLeft = PickEvery;
	}
	const float Power[2] = {CVarLamp.GetValueOnGameThread(), CVarLantern.GetValueOnGameThread()};
	for (int32 K = 0; K < 2; ++K)
	{
		if (!Kinds[K].Places)
		{
			continue;
		}
		if (bPick)
		{
			Pick(Kinds[K], Eye);
		}
		Shine(Kinds[K], Eye, Power[K], Night);
	}
	bShown = Night > 0.f;
}
