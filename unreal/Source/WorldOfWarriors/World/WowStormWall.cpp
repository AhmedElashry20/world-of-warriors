#include "World/WowStormWall.h"

#include "Components/AudioComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/ExponentialHeightFog.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Rules/WowMatch.h"
#include "Sound/SoundAttenuation.h"
#include "Sound/SoundWave.h"
#include "Player/WowCharacter.h"
#include "World/WowPlayArea.h"

// (Named: the module's files are compiled several in one.)
namespace WowStorm
{
	const TCHAR* RoomPath = TEXT("/Game/Modes/SM_Room.SM_Room");
	const TCHAR* LookPath = TEXT("/Game/Modes/Materials/M_ModeStorm.M_ModeStorm");
	const TCHAR* RoarPath = TEXT("/Game/Modes/Sounds/S_StormRoar.S_StormRoar");
	constexpr double LowWall = 68.0;     // m: its height far off at first, so that the city's sky is left
	constexpr double HighWall = 128.0;   // and at the last, when it stands over the street
	constexpr double Gathers = 6.0;      // seconds it takes to come up, and to fall when a round is over
	constexpr double Heard = 70.0;       // m from its face its roar is a third of itself
	constexpr double Ln2 = 0.6931471805599453;

	/**
	 * What a metre of the air before it takes of what is behind (1/m), from the eye to `To` (cm): the weather's own
	 * dust and fog lie before the wall as before everything else, and the engine does not lay them on a thing it marches
	 * through. Without it the wall stood clear in a sandstorm that hid the towers before it. (HeightFogCommon.ush.)
	 */
	double Veil(const UExponentialHeightFogComponent* Fog, double Eye, double To)
	{
		if (!Fog || !Fog->IsVisible())
		{
			return 0.0;
		}
		const double Falloff = FMath::Max<double>(Fog->FogHeightFalloff, 0.001) * 0.001, Foot = Fog->GetComponentLocation().Z;
		const double At = FMath::Pow(2.0, -Falloff * FMath::Max(Eye - Foot, -1.0e5)), Way = Falloff * (To - Eye);
		const double Mean = FMath::Abs(Way) > 0.01 ? (1.0 - FMath::Pow(2.0, -Way)) / (Way * Ln2) : 1.0;
		return Fog->FogDensity * 0.1 * Ln2 * At * Mean;
	}
}

bool UWowStormSubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	const UWorld* World = Cast<UWorld>(Outer);
	return Super::ShouldCreateSubsystem(Outer) && World && World->IsGameWorld() && !IsRunningDedicatedServer();
}

TStatId UWowStormSubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowStormSubsystem, STATGROUP_Tickables);
}

bool UWowStormSubsystem::Make()
{
	if (Air || bMissing)
	{
		return Air != nullptr;
	}
	UStaticMesh* Room = LoadObject<UStaticMesh>(nullptr, WowStorm::RoomPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	UMaterialInterface* Dust = LoadObject<UMaterialInterface>(nullptr, WowStorm::LookPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
	if (!Room || !Dust)
	{
		bMissing = true;
		return false;
	}
	FActorSpawnParameters Params;
	Params.ObjectFlags |= RF_Transient;
	Host = GetWorld()->SpawnActor<AActor>(Params);
	USceneComponent* Root = NewObject<USceneComponent>(Host);
	Host->SetRootComponent(Root);
	Root->RegisterComponent();
	Air = NewObject<UStaticMeshComponent>(Host);
	Air->SetupAttachment(Root);
	Air->SetMobility(EComponentMobility::Movable);
	Air->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Air->SetCanEverAffectNavigation(false);
	Air->SetCastShadow(false);
	Air->SetStaticMesh(Room);
	// (Behind every other thing that is seen through: smoke, glass, the fire of a gun.)
	Air->SetTranslucentSortPriority(-9);
	Air->SetWorldScale3D(FVector(140.0));
	Air->RegisterComponent();
	Look = Air->CreateDynamicMaterialInstance(0, Dust);
	if (USoundWave* Wave = LoadObject<USoundWave>(nullptr, WowStorm::RoarPath, nullptr, LOAD_NoWarn | LOAD_Quiet))
	{
		// From the side it is nearest on; how loud is worked out here, not by the distance to it.
		Roar = NewObject<UAudioComponent>(Host);
		Roar->SetupAttachment(Root);
		Roar->SetSound(Wave);
		Roar->bAutoActivate = false;
		Roar->bOverrideAttenuation = true;
		Roar->AttenuationOverrides.bAttenuate = false;
		Roar->AttenuationOverrides.bSpatialize = true;
		Roar->AttenuationOverrides.NonSpatializedRadiusStart = 900.f;
		Roar->RegisterComponent();
	}
	return true;
}

void UWowStormSubsystem::Tick(float DeltaTime)
{
	Super::Tick(DeltaTime);
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	// (From the strip, which lies far outside the circle, and from the plane the land is seen as it is: the
	// storm rises round it while he hangs under his canopy.)
	const APlayerController* His = GetWorld()->GetFirstPlayerController();
	const AWowCharacter* Me = His ? His->GetPawn<AWowCharacter>() : nullptr;
	const bool bAloft = Me && (Me->DropPhase() == Wow::Drop::Phase::Plane || Me->DropPhase() == Wow::Drop::Phase::FreeFall);
	const bool bOn = GS && GS->ZoneRadius > 0.f && GS->Phase == EWowMatchPhase::Playing && !bAloft;
	if ((!bOn && Amount <= 0.f) || !Make())
	{
		return;
	}
	if (bOn)
	{
		const FVector2D Want(GS->ZoneCentre);
		if (Amount <= 0.f || GS->ZoneRadius > Radius + 6000.0)
		{
			// A round begins (or he has just come in): where it stands.
			const AWowPlayArea* Place = AWowPlayArea::In(GetWorld());
			Ground = Place ? Place->Landmark.Z : 0.0;
			Centre = Want;
			Radius = First = GS->ZoneRadius;
		}
		const double K = 1.0 - FMath::Exp(-4.0 * DeltaTime);
		Centre += (Want - Centre) * K;
		Radius += (GS->ZoneRadius - Radius) * K;
	}
	Amount = static_cast<float>(FMath::Clamp(Amount + (bOn ? DeltaTime : -DeltaTime) / WowStorm::Gathers, 0.0, 1.0));
	Air->SetVisibility(Amount > 0.f);
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	if (Amount <= 0.f || !PC)
	{
		if (Roar && Roar->IsPlaying())
		{
			Roar->Stop();
		}
		return;
	}
	FVector Eye;
	FRotator Facing;
	PC->GetPlayerViewPoint(Eye, Facing);
	Air->SetWorldLocation(Eye);
	// It rolls up its own face, drifts round, and drives in: faster while it comes on.
	const bool bComes = GS && GS->ZoneState == static_cast<int32>(Wow::ShrinkingZone::State::Shrinking);
	Roll += FVector(bComes ? 0.030 : 0.012, -0.020, 0.008) * DeltaTime;
	if (Look)
	{
		const double Closed = 1.0 - FMath::Clamp(Radius / FMath::Max(First, 1.0), 0.0, 1.0);
		Look->SetVectorParameterValue(TEXT("Ring"), FLinearColor(static_cast<float>(Centre.X / 100.0), static_cast<float>(Centre.Y / 100.0), static_cast<float>(Radius / 100.0), static_cast<float>(Ground / 100.0)));
		Look->SetVectorParameterValue(TEXT("Roll"), FLinearColor(Roll));
		Look->SetScalarParameterValue(TEXT("Tall"), static_cast<float>(FMath::Lerp(WowStorm::LowWall, WowStorm::HighWall, FMath::Sqrt(Closed))));
		Look->SetScalarParameterValue(TEXT("Amount"), Amount);
		if (!Fog.IsValid())
		{
			if (TActorIterator<AExponentialHeightFog> It(GetWorld()); It)
			{
				Fog = It->GetComponent();
			}
		}
		Look->SetScalarParameterValue(TEXT("Veil"), static_cast<float>(WowStorm::Veil(Fog.Get(), Eye.Z, Ground + 3000.0)));
	}
	if (Roar)
	{
		const FVector2D Off = FVector2D(Eye) - Centre;
		const double Before = FMath::Max(0.0, -Behind(Eye)) / 100.0;
		const FVector Side = (Off.IsNearlyZero() ? FVector::ForwardVector : FVector(Off, 0.0).GetSafeNormal()) * FMath::Clamp(Before * 100.0, 1.0, 2500.0);
		Roar->SetWorldLocation(Eye + Side);
		const double Loud = (0.10 + 0.90 * FMath::Exp(-Before / WowStorm::Heard)) * (bComes ? 1.0 : 0.75);
		if (!Roar->IsPlaying())
		{
			Roar->Play();
		}
		Roar->SetVolumeMultiplier(static_cast<float>(Loud) * Amount);
		// (Far off only the deep of it carries.)
		Roar->SetLowPassFilterEnabled(true);
		Roar->SetLowPassFilterFrequency(static_cast<float>(500.0 + 15000.0 * FMath::Exp(-Before / 24.0)));
	}
}
