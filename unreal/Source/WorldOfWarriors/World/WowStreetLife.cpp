#include "World/WowStreetLife.h"

#include "Camera/PlayerCameraManager.h"
#include "Components/AudioComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "Fx/WowFxSubsystem.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "Sound/SoundAttenuation.h"
#include "Sound/SoundBase.h"

namespace
{
	TAutoConsoleVariable<float> CVarBulb(TEXT("wow.StreetBulb"), 9.f, TEXT("A stall's bulb by night (candela)"));
	TAutoConsoleVariable<int32> CVarStreetTraffic(TEXT("wow.StreetTraffic"), 5, TEXT("Cars on the roads round the ground at once"));

	constexpr int32 BulbPool = 20;
	constexpr double BulbReach = 5500.0;     // cm
	constexpr double RadioReach = 2200.0;
	constexpr double LifePickEvery = 0.3;        // s
	constexpr double RoadSeen = 26000.0;     // a car further than this from the eye waits
	constexpr double LaneOff = 170.0;        // cm to the right of the road's middle
	const FVector OffTheRoad(0.0, 0.0, -100000.0);
}

AWowStreetLife::AWowStreetLife()
{
	PrimaryActorTick.bCanEverTick = true;
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
	RootComponent->SetMobility(EComponentMobility::Movable);
	SetCanBeDamaged(false);
}

void AWowStreetLife::BeginPlay()
{
	Super::BeginPlay();
	if (GetNetMode() == NM_DedicatedServer)
	{
		SetActorTickEnabled(false);
		return;
	}
	for (int32 I = 0; I < FMath::Min(BulbPool, Bulbs.Num()); ++I)
	{
		UPointLightComponent* L = NewObject<UPointLightComponent>(this);
		L->SetupAttachment(RootComponent);
		L->SetMobility(EComponentMobility::Movable);
		L->SetIntensityUnits(ELightUnits::Candelas);
		L->SetAttenuationRadius(650.f);
		L->SetSourceRadius(4.f);
		L->SetCastShadows(false);
		L->SetVolumetricScatteringIntensity(0.f);
		L->SetIntensity(0.f);
		L->SetVisibility(false);
		L->RegisterComponent();
		Lights.Add(L);
		LightAt.Add(INDEX_NONE);
	}
	for (const FWowStreetRoad& R : Roads)
	{
		TArray<double>& Run = RoadRuns.AddDefaulted_GetRef();
		double Sum = 0.0;
		for (int32 K = 0; K < R.Line.Num(); ++K)
		{
			Sum += K > 0 ? FVector::Dist(R.Line[K - 1], R.Line[K]) : 0.0;
			Run.Add(Sum);
		}
	}
	const int32 Most = Roads.Num() && Cars.Num() ? CVarStreetTraffic.GetValueOnGameThread() : 0;
	for (int32 K = 0; Most > 0 && K < Cars.Num(); ++K)
	{
		FKindNow& Kind = Kinds.AddDefaulted_GetRef();
		for (UStaticMesh* Mesh : Cars[K].Parts)
		{
			UInstancedStaticMeshComponent* C = NewObject<UInstancedStaticMeshComponent>(this);
			C->SetMobility(EComponentMobility::Movable);
			C->SetStaticMesh(Mesh);
			C->SetupAttachment(RootComponent);
			C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
			C->SetCanEverAffectNavigation(false);
			C->bAffectDistanceFieldLighting = false;
			C->SetNumCustomDataFloats(3);
			C->RegisterComponent();
			Kind.Parts.Add(C);
			Bodies.Add(C);
		}
	}
	for (int32 I = 0; I < Most && Kinds.Num(); ++I)
	{
		FCarNow& Car = Traffic.AddDefaulted_GetRef();
		Car.Kind = I % Kinds.Num();
		Car.Wait = Dice.FRandRange(0.f, 14.f);
		const TArray<FLinearColor>& Paints = Cars[Car.Kind].Paints;
		const FLinearColor Paint = Paints.Num() ? Paints[Dice.RandRange(0, Paints.Num() - 1)] : FLinearColor::White;
		for (UInstancedStaticMeshComponent* C : Kinds[Car.Kind].Parts)
		{
			Car.Slot = C->AddInstance(FTransform(OffTheRoad), true);
			const float Tint[3] = {Paint.R, Paint.G, Paint.B};
			C->SetCustomData(Car.Slot, MakeArrayView(Tint, 3));
		}
	}
	if (Radios.Num() && Tunes.Num())
	{
		Radio = NewObject<UAudioComponent>(this);
		Radio->SetupAttachment(RootComponent);
		Radio->bAutoActivate = false;
		Radio->bOverrideAttenuation = true;
		Radio->AttenuationOverrides.bAttenuate = true;
		Radio->AttenuationOverrides.bSpatialize = true;
		Radio->AttenuationOverrides.AttenuationShapeExtents = FVector(120.0, 0.0, 0.0);
		Radio->AttenuationOverrides.FalloffDistance = static_cast<float>(RadioReach);
		// (A small box of a speaker: little under 300 Hz, heard from afar without its top.)
		Radio->AttenuationOverrides.bAttenuateWithLPF = true;
		Radio->AttenuationOverrides.LPFRadiusMin = 300.f;
		Radio->AttenuationOverrides.LPFRadiusMax = static_cast<float>(RadioReach);
		Radio->SetVolumeMultiplier(0.5f);
		Radio->RegisterComponent();
	}
}

void AWowStreetLife::PickBulbs(const FVector& Eye)
{
	TArray<TPair<double, int32>> Near;
	for (int32 I = 0; I < Bulbs.Num(); ++I)
	{
		const double D = FVector::DistSquared2D(Bulbs[I], Eye);
		if (D < BulbReach * BulbReach)
		{
			Near.Emplace(D, I);
		}
	}
	Near.Sort([](const TPair<double, int32>& A, const TPair<double, int32>& B) { return A.Key < B.Key; });
	Near.SetNum(FMath::Min(Near.Num(), Lights.Num()));
	TSet<int32> Wanted;
	for (const TPair<double, int32>& N : Near)
	{
		Wanted.Add(N.Value);
	}
	// A light stays at its bulb as long as that is one of the nearest.
	for (int32& At : LightAt)
	{
		if (At != INDEX_NONE && Wanted.Remove(At) == 0)
		{
			At = INDEX_NONE;
		}
	}
	int32 Free = 0;
	for (const int32 I : Wanted)
	{
		while (LightAt.IsValidIndex(Free) && LightAt[Free] != INDEX_NONE)
		{
			++Free;
		}
		if (!LightAt.IsValidIndex(Free))
		{
			break;
		}
		LightAt[Free] = I;
		Lights[Free]->SetWorldLocation(Bulbs[I]);
		if (BulbLooks.IsValidIndex(I))
		{
			Lights[Free]->SetLightColor(BulbLooks[I].CopyWithNewOpacity(1.f), false);
		}
	}
}

void AWowStreetLife::Shine(const FVector& Eye, float Night, double Now)
{
	const float Candela = CVarBulb.GetValueOnGameThread();
	for (int32 I = 0; I < Lights.Num(); ++I)
	{
		float Power = 0.f;
		if (LightAt[I] != INDEX_NONE && Night > 0.f)
		{
			const double D = FVector::Dist2D(Bulbs[LightAt[I]], Eye);
			Power = Candela * Night * static_cast<float>(1.0 - FMath::SmoothStep(BulbReach * 0.6, BulbReach, D));
			// Bad wiring: steady, then a stutter for a second now and then (Shaders/WowStreets.ush shows the
			// same on the glass, by the same clock and place).
			const float Bad = BulbLooks.IsValidIndex(LightAt[I]) ? BulbLooks[LightAt[I]].A : 0.f;
			if (Bad > 0.f)
			{
				const double Own = FMath::Frac(LightAt[I] * 0.618034) * 9.0;
				const double Beat = FMath::Fmod(Now + Own * 3.0, 7.0 + Own);
				Power *= Beat < 1.1 && FMath::Sin(Now * 47.0 + Own) * FMath::Sin(Now * 31.0) > 0.0 ? 1.f - Bad : 1.f;
			}
		}
		const bool bOn = Power > Candela * 0.01f;
		if (bOn && !FMath::IsNearlyEqual(Lights[I]->Intensity, Power, Candela * 0.01f))
		{
			Lights[I]->SetIntensity(Power);
		}
		if (Lights[I]->IsVisible() != bOn)
		{
			Lights[I]->SetVisibility(bOn);
		}
	}
}

void AWowStreetLife::PickRadio(const FVector& Eye)
{
	if (!Radio)
	{
		return;
	}
	int32 Best = INDEX_NONE;
	double Nearest = FMath::Square(RadioReach * 1.1);
	for (int32 I = 0; I < Radios.Num(); ++I)
	{
		// (The one that plays keeps playing until another is clearly nearer.)
		const double D = FVector::DistSquared(Radios[I], Eye) * (I == RadioAt ? 0.7 : 1.0);
		if (D < Nearest)
		{
			Nearest = D;
			Best = I;
		}
	}
	if (Best == RadioAt)
	{
		return;
	}
	RadioAt = Best;
	Radio->Stop();
	if (Best != INDEX_NONE)
	{
		Radio->SetWorldLocation(Radios[Best]);
		Radio->SetSound(Tunes[Best % Tunes.Num()]);
		// (In the middle of its tune, the same place for everyone who comes by.)
		Radio->Play(FMath::Frac(Best * 0.381966f) * 20.f);
	}
}

void AWowStreetLife::Drive(float DeltaTime, const FVector& Eye)
{
	for (FCarNow& Car : Traffic)
	{
		if (Car.Wait > 0.0)
		{
			Car.Wait -= DeltaTime;
			if (Car.Wait > 0.0)
			{
				continue;
			}
			Car.Road = Dice.RandRange(0, Roads.Num() - 1);
			Car.bBack = Dice.FRand() < 0.5f;
			Car.Along = 0.0;
			Car.Speed = Dice.FRandRange(700.f, 1250.f);
		}
		const TArray<FVector>& Line = Roads[Car.Road].Line;
		const TArray<double>& Run = RoadRuns[Car.Road];
		if (Line.Num() < 2)
		{
			Car.Wait = 5.0;
			continue;
		}
		Car.Along += Car.Speed * DeltaTime;
		const double Whole = Run.Last();
		const bool bDone = Car.Along >= Whole;
		const double S = Car.bBack ? Whole - Car.Along : Car.Along;
		int32 K = 1;
		while (K + 1 < Run.Num() && Run[K] < S)
		{
			++K;
		}
		const double T = FMath::Clamp((S - Run[K - 1]) / FMath::Max(1.0, Run[K] - Run[K - 1]), 0.0, 1.0);
		const FVector Way = (Line[K] - Line[K - 1]).GetSafeNormal2D() * (Car.bBack ? -1.0 : 1.0);
		// (Bends are taken round, not at the corner.)
		const FVector Next = Line.IsValidIndex(Car.bBack ? K - 2 : K + 1) ? (Car.bBack ? Line[K - 2] - Line[K - 1] : Line[K + 1] - Line[K]).GetSafeNormal2D() : Way;
		const double Left = Car.bBack ? S - Run[K - 1] : Run[K] - S;
		const FVector Fore = FMath::Lerp(Way, (Way + Next).GetSafeNormal2D(), FMath::Clamp(1.0 - Left / 600.0, 0.0, 1.0)).GetSafeNormal2D();
		const FVector Side(-Fore.Y, Fore.X, 0.0);
		const FVector At = FMath::Lerp(Line[K - 1], Line[K], T) + Side * LaneOff;
		const bool bSeen = !bDone && FVector::Dist2D(At, Eye) < RoadSeen;
		// (The kit's shapes look along their own -X.)
		const FTransform Where((-Fore).Rotation(), bSeen ? At : OffTheRoad);
		for (UInstancedStaticMeshComponent* C : Kinds[Car.Kind].Parts)
		{
			C->UpdateInstanceTransform(Car.Slot, Where, true, true, true);
		}
		if (bDone)
		{
			Car.Wait = Dice.FRandRange(4.f, 22.f);
		}
	}
}

void AWowStreetLife::Tick(float DeltaTime)
{
	Super::Tick(DeltaTime);
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	if (!PC || !PC->PlayerCameraManager)
	{
		return;
	}
	const FVector Eye = PC->PlayerCameraManager->GetCameraLocation();
	const UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>();
	const float Night = Fx ? Fx->NightShare() : 0.f;
	PickLeft -= DeltaTime;
	if (PickLeft <= 0.0)
	{
		PickLeft = LifePickEvery;
		PickRadio(Eye);
		if (Night > 0.f)
		{
			PickBulbs(Eye);
		}
	}
	if (Night > 0.f || bShown)
	{
		Shine(Eye, Night, GetWorld()->GetTimeSeconds());
		bShown = Night > 0.f;
	}
	Drive(DeltaTime, Eye);
}
