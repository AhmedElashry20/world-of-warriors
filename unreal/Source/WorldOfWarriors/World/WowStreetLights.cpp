#include "World/WowStreetLights.h"

#include "Camera/PlayerCameraManager.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/SpotLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Fx/WowFxSubsystem.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "Scalability.h"
#include "World/WowDoors.h"
#include "World/WowPlayArea.h"

namespace
{
	// (Against a sun of 9 and a moon of 0.36 on the ground: Tools/import_city.py, light().)
	TAutoConsoleVariable<float> CVarLamp(TEXT("wow.StreetLamp"), 430.f, TEXT("A street lamp's light (candela)"));
	TAutoConsoleVariable<float> CVarLantern(TEXT("wow.DoorLantern"), 6.f, TEXT("A door lantern's light (candela)"));
	TAutoConsoleVariable<float> CVarRoom(TEXT("wow.RoomLantern"), 5.f, TEXT("The light of the lantern in a room (candela)"));
	TAutoConsoleVariable<int32> CVarShadows(TEXT("wow.LampShadows"), 1, TEXT("Whether the street lamps throw shadows"));

	// (By the shadows' level: each of them throws its own.)
	constexpr int32 LampPools[] = {10, 16, 24, 34, 48};
	constexpr double LampEvery = 2600.0;   // cm from one to the next, at the least
	constexpr double ArmHeight = 520.0;    // the arm's plate, over the street
	constexpr double ArmOut = 146.0, ArmUp = 30.0;   // the lens, from the plate
	constexpr int32 LanternPool = 40;
	constexpr int32 RoomPools[] = {2, 3, 5, 7, 9};
	constexpr double RoomWide = 1200.0;  // cm: from a lantern to its room's own door, at the most
	constexpr double PickEvery = 0.25;   // s
	// The Godot version's colours of the same lamps (night_light.gdshaderinc, night_light.gd).
	const FLinearColor LampColour(1.f, 0.7f, 0.42f);
	const FLinearColor LanternColour(1.f, 0.62f, 0.32f);
	// (A room is lit by this alone, so its walls would be nothing but orange with the doors'.)
	const FLinearColor RoomColour(1.f, 0.8f, 0.58f);
	// The old sodium lamps and the cold white ones put up since.
	const FLinearColor SodiumColour(1.f, 0.56f, 0.24f);
	const FLinearColor LedColour(0.78f, 0.88f, 1.f);
	// A new district's: over the road, and by its paths and in its arcades.
	const FLinearColor ModernColour(1.f, 0.86f, 0.70f), ModernLowColour(1.f, 0.78f, 0.56f);
	constexpr double ModernLow = 600.0;          // cm: a lamp under this height is a low one
	constexpr float ModernLowShare = 0.11f;      // of a street lamp's light
	constexpr float ModernLanternShare = 2.4f;   // of a door lantern's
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
	if (GetNetMode() == NM_DedicatedServer || (Lamps.IsEmpty() && Lanterns.IsEmpty() && Rooms.IsEmpty()))
	{
		SetActorTickEnabled(false);
		return;
	}
	const auto Make = [this](FKind& Kind, const TArray<FVector>& Places, int32 Most, double Reach, bool bStreet)
	{
		const bool bRoom = &Kind == &Kinds[2], bShadows = (bStreet || bRoom) && CVarShadows.GetValueOnGameThread() != 0;
		Kind.Places = &Places;
		Kind.Reach = Reach;
		for (int32 I = 0; I < FMath::Min(Most, Places.Num()); ++I)
		{
			UPointLightComponent* L = nullptr;
			if (bStreet)
			{
				USpotLightComponent* Spot = NewObject<USpotLightComponent>(this);
				Spot->SetOuterConeAngle(76.f);
				Spot->SetInnerConeAngle(44.f);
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
			L->SetLightColor(bStreet ? LampColour : bRoom ? RoomColour : bModern ? ModernLowColour : LanternColour, false);
			L->SetAttenuationRadius(bStreet ? 2100.f : !bRoom ? 900.f : bShadows ? 1100.f : 480.f);
			L->SetSourceRadius(bStreet ? 14.f : 6.f);
			// (A room's without its shadows would shine through its walls: then it does with less reach.)
			L->SetCastShadows(bShadows);
			L->SetVolumetricScatteringIntensity(bStreet ? 1.5f : 0.f);
			L->SetIntensity(0.f);
			L->SetVisibility(false);
			L->RegisterComponent();
			Kind.Pool.Add(L);
			Kind.At.Add(INDEX_NONE);
			Made.Add(L);
		}
	};
	AllLamps = Lamps;
	if (!bModern)
	{
		FillDarkStreets();
	}
	const int32 Level = FMath::Clamp(Scalability::GetQualityLevels().ShadowQuality, 0, static_cast<int32>(UE_ARRAY_COUNT(LampPools)) - 1);
	Make(Kinds[0], AllLamps, LampPools[Level], 16000.0, true);
	Make(Kinds[1], Lanterns, LanternPool, 8000.0, false);
	Make(Kinds[2], Rooms, RoomPools[Level], 4500.0, false);
}

void AWowStreetLights::FillDarkStreets()
{
	UStaticMesh* Arm = LoadObject<UStaticMesh>(nullptr, TEXT("/Game/Streets/Meshes/arm_lamp.arm_lamp"));
	const TActorIterator<AWowPlayArea> First(GetWorld());
	const AWowPlayArea* Area = First ? *First : nullptr;
	// (The walled town of old has no such lamps, nor any on posts.)
	if (!Arm || !Area || Lamps.IsEmpty())
	{
		return;
	}
	const double From = FPlatformTime::Seconds();
	FCollisionQueryParams Query(SCENE_QUERY_STAT(WowStreetLamps), true);
	const FCollisionObjectQueryParams Houses(ECC_WorldStatic);
	const auto Wall = [&](const FVector& A, const FVector& Way, double Far, FHitResult& Hit) {
		return GetWorld()->LineTraceSingleByObjectType(Hit, A, A + Way * Far, Houses, Query) && !Hit.bStartPenetrating && FMath::Abs(Hit.ImpactNormal.Z) < 0.08;
	};
	TArray<FTransform> Arms;
	for (const FVector& Street : Area->Streets)
	{
		const bool bLit = AllLamps.ContainsByPredicate([&Street](const FVector& L) { return FVector::DistSquared2D(L, Street) < FMath::Square(LampEvery); });
		if (bLit)
		{
			continue;
		}
		const FVector Up = Street + FVector(0.0, 0.0, ArmHeight);
		FHitResult Best;
		double Nearest = 900.0;
		for (int32 I = 0; I < 12; ++I)
		{
			const FVector Way = FRotator(0.0, I * 30.0, 0.0).Vector();
			FHitResult Hit;
			if (Wall(Up, Way, Nearest, Hit) && Hit.Distance > 190.0)
			{
				Nearest = Hit.Distance;
				Best = Hit;
			}
		}
		if (!Best.bBlockingHit)
		{
			continue;
		}
		// A plain piece of wall, no window and no edge: the same depth a little to each side and below.
		const FVector Out = Best.ImpactNormal.GetSafeNormal2D(), Along(-Out.Y, Out.X, 0.0);
		bool bPlain = true;
		for (const FVector& Off : {Along * 22.0, Along * -22.0, FVector(0.0, 0.0, 34.0), FVector(0.0, 0.0, -60.0), FVector(0.0, 0.0, -140.0)})
		{
			FHitResult Hit;
			bPlain = bPlain && Wall(Best.ImpactPoint + Out * 60.0 + Off, -Out, 90.0, Hit) && FMath::Abs(Hit.Distance - 60.0) < 4.0;
		}
		// ... and nothing hanging where the head is to be.
		FHitResult Hung;
		bPlain = bPlain && !GetWorld()->LineTraceSingleByObjectType(Hung, Best.ImpactPoint + Out * 8.0 + FVector(0.0, 0.0, 14.0), Best.ImpactPoint + Out * 185.0 + FVector(0.0, 0.0, 34.0), Houses, Query);
		if (!bPlain)
		{
			continue;
		}
		// (The shapes stand with their backs to the wall, their fronts down their own -X.)
		Arms.Emplace((-Out).Rotation(), Best.ImpactPoint);
		AllLamps.Add(Best.ImpactPoint + Out * ArmOut + FVector(0.0, 0.0, ArmUp - 8.0));
	}
	if (Arms.Num() > 0)
	{
		UInstancedStaticMeshComponent* Held = NewObject<UInstancedStaticMeshComponent>(this);
		Held->SetStaticMesh(Arm);
		Held->SetupAttachment(RootComponent);
		Held->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		Held->SetCastShadow(false);   // (its own light would throw its head over the whole street)
		Held->bAffectDistanceFieldLighting = false;
		Held->RegisterComponent();
		Held->AddInstances(Arms, false, true);
	}
	UE_LOG(LogTemp, Display, TEXT("LAMPS: %d of the map's, %d on walls, %.0f ms"), Lamps.Num(), Arms.Num(), (FPlatformTime::Seconds() - From) * 1000.0);
}

bool AWowStreetLights::Shows(int32 Room, const FVector& Eye)
{
	const AWowDoors* Doors = AWowDoors::Of(GetWorld());
	if (!Doors)
	{
		return true;
	}
	if (RoomDoors.Num() != Rooms.Num())
	{
		RoomDoors.Init(INDEX_NONE, Rooms.Num());
		for (int32 I = 0; I < Rooms.Num(); ++I)
		{
			double Best = RoomWide;
			for (int32 K = 0; K < Doors->Num(); ++K)
			{
				const FVector Off = Doors->Middle(K) - Rooms[I];
				if (const double D = Off.Size2D(); D < Best && FMath::Abs(Off.Z) < 500.0)
				{
					Best = D;
					RoomDoors[I] = K;
				}
			}
		}
	}
	const int32 Door = RoomDoors[Room];
	if (Door == INDEX_NONE || Doors->IsOpen(Door))
	{
		return true;
	}
	// (Behind the shut door, as the lantern is, and no further from it than a room is wide.)
	const FVector Mid = Doors->Middle(Door), Out = Doors->Hinges[Door].GetRotation().GetForwardVector();
	return FVector::Dist2D(Rooms[Room], Eye) < RoomWide && ((Eye - Mid) | Out) * ((Rooms[Room] - Mid) | Out) > 0.0;
}

void AWowStreetLights::Pick(FKind& Kind, const FVector& Eye)
{
	const TArray<FVector>& Places = *Kind.Places;
	TArray<TPair<double, int32>> Near;
	for (int32 I = 0; I < Places.Num(); ++I)
	{
		const double D = FVector::Dist2D(Places[I], Eye);
		if (D < Kind.Reach && (&Kind != &Kinds[2] || Shows(I, Eye)))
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
			Kind.Pool[Free]->SetLightColor(bModern ? (Places[I].Z < ModernLow ? ModernLowColour : ModernColour) : Own < Cold ? LedColour : FMath::Lerp(SodiumColour, LampColour, Own), false);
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
			const FVector& Place = (*Kind.Places)[Kind.At[I]];
			const double D = FVector::Dist2D(Place, Eye);
			const float Share = !bModern ? 1.f : &Kind == &Kinds[1] ? ModernLanternShare : &Kind == &Kinds[0] && Place.Z < ModernLow ? ModernLowShare : 1.f;
			Power = Candela * Share * Night * static_cast<float>(1.0 - FMath::SmoothStep(Kind.Fade * 0.67, Kind.Fade, D));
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
	if (Night <= 0.f && !bShown && Rooms.IsEmpty())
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
	const float Power[3] = {CVarLamp.GetValueOnGameThread(), CVarLantern.GetValueOnGameThread(), CVarRoom.GetValueOnGameThread()};
	// (By day the eye that comes in from the sun finds a room dim: its lantern is turned up for it.)
	const float Lit[3] = {Night, Night, FMath::Lerp(1.f, 0.65f, Night)};
	for (int32 K = 0; K < 3; ++K)
	{
		if (!Kinds[K].Places || (K < 2 && Night <= 0.f && !bShown))
		{
			continue;
		}
		if (bPick)
		{
			Pick(Kinds[K], Eye);
		}
		Shine(Kinds[K], Eye, Power[K], Lit[K]);
	}
	bShown = Night > 0.f;
}
