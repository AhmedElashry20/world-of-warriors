#include "Fx/WowFxSubsystem.h"
#include "WowCompat.h"

#include "Audio/WowSoundSubsystem.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/DecalComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Engine/DirectionalLight.h"
#include "Engine/ExponentialHeightFog.h"
#include "Components/LightComponent.h"
#include "Rules/WowLife.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "Components/PointLightComponent.h"
#include "Components/PostProcessComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Fx/WowFxSet.h"
#include "Materials/MaterialParameterCollection.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Kismet/KismetMaterialLibrary.h"
#include "NiagaraComponent.h"
#include "NiagaraFunctionLibrary.h"
#include "NiagaraSystem.h"
#include "PhysicalMaterials/PhysicalMaterial.h"
#include "PhysicsEngine/PhysicsSettings.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"
#include "Rules/WowCompass.h"

namespace
{
	constexpr int32 LightPool = 8;

	// The effect assets' user parameters (README, "Effects").
	const FName PCount(TEXT("Count"));
	const FName PLife(TEXT("Life"));
	const FName PColourFrom(TEXT("ColourFrom"));
	const FName PColourTo(TEXT("ColourTo"));
	const FName PSpeedMin(TEXT("SpeedMin"));
	const FName PSpeedMax(TEXT("SpeedMax"));
	const FName PSize(TEXT("Size"));
	const FName PSpread(TEXT("Spread"));
	const FName PGravity(TEXT("Gravity"));
	const FName PDirection(TEXT("Direction"));
	const FName PAdditive(TEXT("Additive"));
	const FName PFlat(TEXT("Flat"));
	const FName PHead(TEXT("Head"));
	const FName PTail(TEXT("Tail"));

	FLinearColor ToColour(const Wow::Fx::Colour& C)
	{
		return FLinearColor(static_cast<float>(C.R), static_cast<float>(C.G), static_cast<float>(C.B), static_cast<float>(C.A));
	}

	// The rules' surface name of what a trace struck (its physical material's surface type, as the
	// project names them; a soldier: flesh).
	std::string SurfaceName(const FHitResult& Hit)
	{
		if (Cast<AWowCharacter>(Hit.GetActor()))
		{
			return "flesh";
		}
		if (Hit.PhysMaterial.IsValid())
		{
			for (const FPhysicalSurfaceName& Named : UPhysicsSettings::Get()->PhysicalSurfaces)
			{
				if (Named.Type == Hit.PhysMaterial->SurfaceType)
				{
					return TCHAR_TO_UTF8(*Named.Name.ToString().ToLower());
				}
			}
		}
		// Unnamed ground and walls: concrete (a house, a road), as the test bed's default.
		return "concrete";
	}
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
		UE_LOG(LogTemp, Warning, TEXT("Wow effects: no effect set (Project Settings > World of Warriors Effects); drawing none"));
	}
	// The flash lights, made once and reused (a light made per shot would cost a frame on a burst).
	FActorSpawnParameters Params;
	Params.ObjectFlags |= RF_Transient;
	Host = InWorld.SpawnActor<AActor>(AActor::StaticClass(), FTransform::Identity, Params);
	if (Host)
	{
		USceneComponent* Root = NewObject<USceneComponent>(Host);
		Host->SetRootComponent(Root);
		Root->RegisterComponent();
		for (int32 I = 0; I < LightPool; ++I)
		{
			UPointLightComponent* L = NewObject<UPointLightComponent>(Host);
			L->SetupAttachment(Root);
			L->SetMobility(EComponentMobility::Movable);
			L->SetCastShadows(false);
			L->SetIntensityUnits(ELightUnits::Unitless);
			L->SetLightColor(FLinearColor(1.f, 0.78f, 0.45f));
			L->SetAttenuationRadius(static_cast<float>(Wow::Fx::FlashLightRange * 100.0));
			L->SetIntensity(0.f);
			L->SetVisibility(false);
			L->RegisterComponent();
			Lights.Add(L);
			LightLeft.Add(0.0);
		}
	}
	Tracers.SetNum(Wow::Fx::MaxTracers);
	Holes.SetNum(Wow::Fx::MaxHoles);
	Scorches.SetNum(8);
}

TStatId UWowFxSubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowFxSubsystem, STATGROUP_Tickables);
}

void UWowFxSubsystem::StepAir(float DeltaTime)
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_DedicatedServer || !World->GetGameState<AWowGameState>())
	{
		return;
	}
	static const Wow::Balance Defaults;
	const APlayerController* PC = World->GetFirstPlayerController();
	const AWowCharacter* Me = PC ? Cast<AWowCharacter>(PC->GetPawn()) : nullptr;
	const Wow::Balance& B = Me ? Me->Rules() : Defaults;
	const Wow::Vec2 W = AWowGameState::WindIn(World, B);
	Wind = WowConvert::DirToUnreal(Wow::Vec3{W.X, 0.0, W.Y});
	// The dust and the rain as shown, eased toward the sky's (a forced change or a late join does
	// not snap the view).
	const Wow::Weather::Sky Sky = AWowGameState::SkyIn(World, B);
	const auto Ease = [DeltaTime](double Shown, double To, double PerSec) {
		return Shown < 0.0 || FMath::Abs(To - Shown) < 0.002 ? To : FMath::FInterpConstantTo(Shown, To, static_cast<double>(DeltaTime), PerSec);
	};
	ShownDust = Ease(ShownDust, Sky.Dust, 0.2);
	ShownRain = Ease(ShownRain, Sky.Rain, 0.2);
	ShownWet = Ease(ShownWet, Sky.Wet, 0.05);
	Wow::Weather::Sky Shown = Sky;
	Shown.Dust = ShownDust;
	Shown.Rain = ShownRain;
	Shown.Wet = ShownWet;
	StepRain(DeltaTime, Shown);
	if (const AWowGameState* GS = World->GetGameState<AWowGameState>(); GS && GS->HourNow(B) >= 0.0)
	{
		// Rain clouds dim the sun as dust does.
		StepSun(GS->HourNow(B), B, FMath::Max(ShownDust, 0.8 * ShownRain));
	}
	// The map's fog: found once (looked for again every few seconds while there is none).
	if (!Fog.IsValid())
	{
		FogLookLeft -= DeltaTime;
		if (FogLookLeft > 0.0)
		{
			return;
		}
		FogLookLeft = 5.0;
		for (TActorIterator<AExponentialHeightFog> It(World); It; ++It)
		{
			if (UExponentialHeightFogComponent* F = It->GetComponent())
			{
				Fog = F;
				ClearFog = F->FogDensity;
				ShownFog = -1.0;
				break;
			}
		}
		if (!Fog.IsValid())
		{
			return;
		}
	}
	const double Density = Wow::Weather::FogIn(Shown, ClearFog, B);
	if (Density != ShownFog)
	{
		ShownFog = Density;
		Fog->SetFogDensity(static_cast<float>(Density));
	}
}

void UWowFxSubsystem::StepRain(float DeltaTime, const Wow::Weather::Sky& Sky)
{
	UWorld* World = GetWorld();
	if (Set && Set->Weather)
	{
		UKismetMaterialLibrary::SetScalarParameterValue(World, Set->Weather, TEXT("Wet"), static_cast<float>(Sky.Wet));
		UKismetMaterialLibrary::SetScalarParameterValue(World, Set->Weather, TEXT("Rain"), static_cast<float>(Sky.Rain));
		UKismetMaterialLibrary::SetScalarParameterValue(World, Set->Weather, TEXT("Dust"), static_cast<float>(Sky.Dust));
	}
	if (!Set || !Set->Rain)
	{
		return;
	}
	const APlayerController* PC = World->GetFirstPlayerController();
	const APlayerCameraManager* Cam = PC ? PC->PlayerCameraManager.Get() : nullptr;
	if (!Cam)
	{
		return;
	}
	UNiagaraComponent* R = RainNow.Get();
	if (Sky.Rain < 0.01)
	{
		if (R && R->IsActive())
		{
			R->Deactivate();  // the streaks in the air fall out
		}
		return;
	}
	if (!R)
	{
		// (A system that would not start, culled or broken, is tried again only now and then.)
		RainRetryLeft -= DeltaTime;
		if (RainRetryLeft > 0.0)
		{
			return;
		}
		RainRetryLeft = 5.0;
		R = UNiagaraFunctionLibrary::SpawnSystemAtLocation(World, Set->Rain, Cam->GetCameraLocation(), FRotator::ZeroRotator, FVector::OneVector,
			false, true, ENCPoolMethod::None);
		RainNow = R;
		if (!R)
		{
			return;
		}
	}
	else if (!R->IsActive())
	{
		R->Activate();
	}
	// Round the eye (the system spawns in a box about it and its streaks collide with the depth:
	// none under a roof); slanted by the wind.
	R->SetWorldLocation(Cam->GetCameraLocation());
	R->SetVariableFloat(TEXT("Rate"), RainMostPerSec * static_cast<float>(Sky.Rain));
	R->SetVariableVec3(TEXT("Wind"), Wind * 100.0);
}

void UWowFxSubsystem::StepSun(double Hour, const Wow::Balance& B, double Dust)
{
	if (!SunLight.IsValid())
	{
		SunLookLeft -= GetWorld()->GetDeltaSeconds();
		if (SunLookLeft > 0.0)
		{
			return;
		}
		SunLookLeft = 5.0;
		for (TActorIterator<ADirectionalLight> It(GetWorld()); It; ++It)
		{
			if (It->GetLightComponent() && It->GetLightComponent()->Mobility == EComponentMobility::Movable)
			{
				SunLight = *It;
				SunIntensity = It->GetLightComponent()->Intensity;
				SunWarmth = It->GetLightComponent()->Temperature;
				// (A light that already stands at its true bearing: noon's is due south, Tools/import_look.py.)
				SunYaw = It->ActorHasTag(TEXT("TrueSun")) ? 0.0 : It->GetActorRotation().Yaw;
				break;
			}
		}
		if (!SunLight.IsValid())
		{
			return;
		}
	}
	const Wow::Weather::SunAt S = Wow::Weather::Sun(Hour, Dust, B);
	// The windows' lamps come on as the sun goes under.
	const float Night = 1.f - FMath::SmoothStep(-5.f, 3.f, static_cast<float>(S.SunElevation));
	if (FMath::Abs(Night - ShownNight) > 0.004f)
	{
		City = City ? City : GetDefault<UWowFxSettings>()->City.LoadSynchronous();
		if (City)
		{
			UKismetMaterialLibrary::SetScalarParameterValue(this, City, TEXT("Night"), Night);
		}
		ShownNight = Night;
		// (The moon's light looks blue beside the lamps'.)
		SunLight->GetLightComponent()->SetTemperature(FMath::Lerp(SunWarmth, MoonWarmth, Night));
		// The eye opens to the night, but a night still looks like one.
		if (Host && !Eye)
		{
			Eye = NewObject<UPostProcessComponent>(Host);
			Eye->SetupAttachment(Host->GetRootComponent());
			Eye->bUnbound = true;
			Eye->Priority = 1.f;
			Eye->Settings.bOverride_AutoExposureBias = true;
			Eye->Settings.AutoExposureBias = NightExposure;
			Eye->RegisterComponent();
		}
		if (Eye)
		{
			Eye->BlendWeight = Night;
		}
	}
	// A directional light shines along its forward vector: pitched down by the light's height (the
	// sun's, or the moon's at night). Moved only when it has moved enough to see (a moved light
	// throws its cached shadows away).
	const FRotator Aim(-S.Elevation, SunYaw + S.Azimuth, 0.0);
	if (!Aim.Equals(SunLight->GetActorRotation(), 0.1f))
	{
		SunLight->SetActorRotation(Aim);
	}
	const float Intensity = SunIntensity * static_cast<float>(S.Light);
	ULightComponent* L = SunLight->GetLightComponent();
	if ((Intensity == 0.f && L->Intensity != 0.f)
		|| !FMath::IsNearlyEqual(L->Intensity, Intensity, FMath::Max(0.001f, 0.02f * FMath::Max(Intensity, L->Intensity))))
	{
		L->SetIntensity(Intensity);
	}
}

void UWowFxSubsystem::Tick(float DeltaTime)
{
	StepAir(DeltaTime);
	for (int32 I = 0; I < Lights.Num(); ++I)
	{
		if (LightLeft[I] > 0.0)
		{
			LightLeft[I] -= DeltaTime;
			if (LightLeft[I] <= 0.0 && Lights[I])
			{
				Lights[I]->SetVisibility(false);
			}
		}
	}
	for (FTracerSlot& T : Tracers)
	{
		if (!T.Rules.Active())
		{
			continue;
		}
		Wow::Vec3 Head;
		Wow::Vec3 Tail;
		UNiagaraComponent* Beam = T.Beam.Get();
		if (!T.Rules.Step(DeltaTime, Head, Tail) || !Beam)
		{
			if (Beam)
			{
				Beam->DestroyComponent();
			}
			T.Beam.Reset();
			continue;
		}
		WowSetNiagaraPosition(Beam, PHead, WowConvert::ToUnreal(Head));
		WowSetNiagaraPosition(Beam, PTail, WowConvert::ToUnreal(Tail));
	}
}

void UWowFxSubsystem::Puff(const Wow::Fx::Puff& Look, const FVector& At, const FVector& Direction)
{
	if (!Set || !Set->Puff || Look.Count <= 0)
	{
		return;
	}
	// Pooled, and not started until its numbers are in.
	UNiagaraComponent* P = UNiagaraFunctionLibrary::SpawnSystemAtLocation(GetWorld(), Set->Puff, At, Direction.Rotation(), FVector(1.f), true,
		false, ENCPoolMethod::AutoRelease);
	if (!P)
	{
		return;
	}
	// The rules' numbers, in Unreal's units (cm, cm/s, cm/s²).
	P->SetVariableInt(PCount, Look.Count);
	P->SetVariableFloat(PLife, static_cast<float>(Look.Life));
	P->SetVariableLinearColor(PColourFrom, ToColour(Look.From));
	P->SetVariableLinearColor(PColourTo, ToColour(Look.To));
	P->SetVariableFloat(PSpeedMin, static_cast<float>(Look.SpeedMin * 100.0));
	P->SetVariableFloat(PSpeedMax, static_cast<float>(Look.SpeedMax * 100.0));
	P->SetVariableFloat(PSize, static_cast<float>(Look.Size * 100.0));
	P->SetVariableFloat(PSpread, static_cast<float>(Look.Spread));
	P->SetVariableVec3(PGravity, WowConvert::DirToUnreal(Look.Gravity) * 100.0);
	P->SetVariableVec3(PDirection, Direction.GetSafeNormal());
	P->SetVariableBool(PAdditive, Look.bAdditive);
	P->SetVariableFloat(PFlat, static_cast<float>(Look.Flat));
	P->Activate(true);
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

void UWowFxSubsystem::Light(const FVector& At, float Intensity, double Seconds)
{
	FVector Camera;
	const bool bCamera = Ear(Camera);
	if (bCamera && FVector::Dist(Camera, At) > LightsWithin * 100.0)
	{
		return;
	}
	// A free light, else the one farthest from the camera (a near flash matters more).
	int32 Pick = INDEX_NONE;
	double Farthest = -1.0;
	for (int32 I = 0; I < Lights.Num(); ++I)
	{
		if (!Lights[I])
		{
			continue;
		}
		if (LightLeft[I] <= 0.0)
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
	if (Pick == INDEX_NONE)
	{
		return;
	}
	Lights[Pick]->SetWorldLocation(At);
	Lights[Pick]->SetIntensity(Intensity);
	Lights[Pick]->SetVisibility(true);
	LightLeft[Pick] = Seconds;
}

UDecalComponent* UWowFxSubsystem::Decal(UMaterialInterface* Material, const FVector& At, const FVector& Normal, double Size, double Depth,
	float LifeSpan, float FadeDelay)
{
	if (!Material)
	{
		return nullptr;
	}
	// Facing out of the surface, turned at random about it (no two alike). The decal's X is its
	// depth (kept thin: it paints the surface, not what stands on it).
	FRotator Facing = (-Normal).Rotation();
	Facing.Roll = static_cast<float>(Rng.Unit() * 360.0);
	const float Half = static_cast<float>(Size * 50.0);
	UDecalComponent* D = UGameplayStatics::SpawnDecalAtLocation(GetWorld(), Material, FVector(static_cast<float>(Depth * 50.0), Half, Half), At,
		Facing, LifeSpan);
	if (D && FadeDelay > 0.f)
	{
		D->SetFadeOut(FadeDelay, LifeSpan - FadeDelay, false);
	}
	return D;
}

void UWowFxSubsystem::Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, int32 Bodies)
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_DedicatedServer || Ends.IsEmpty())
	{
		return;
	}
	// The flash: a card at the muzzle (not over our own sight: our own is the weapon model's) and a
	// short light on what is around it.
	const bool bOwn = Shooter && Shooter->IsLocallyControlled() && Shooter->IsPlayerControlled();
	const FVector Facing = (Ends[0] - From).GetSafeNormal();
	if (!bOwn)
	{
		Wow::Fx::Puff Flash;
		Flash.Count = 1;
		Flash.Life = Wow::Fx::FlashTime;
		Flash.From = {1.0, 0.85, 0.55, 1.0};
		Flash.To = {1.0, 0.6, 0.2, 0.0};
		Flash.Size = Wow::Fx::FlashSize;
		Flash.Gravity = {};
		Flash.bAdditive = true;
		Puff(Flash, From + Facing * 40.0, Facing);
	}
	Light(From + Facing * 60.0, 5000.f, Wow::Fx::FlashLightTime);
	// Heard: the compass marks where others fire from (the latest per shooter, kept a few seconds).
	if (!bOwn && Shooter)
	{
		const double Now = World->GetTimeSeconds();
		Heard.RemoveAll([Now, Shooter](const FHeardShot& H) {
			return !H.Who.IsValid() || H.Who.Get() == Shooter || Now - H.Time > Wow::Compass::GunfireShown;
		});
		Heard.Add({Shooter, From, Now});
	}
	for (int32 I = 0; I < Ends.Num(); ++I)
	{
		const FVector& End = Ends[I];
		if (Set && Set->Tracer)
		{
			for (FTracerSlot& T : Tracers)
			{
				if (T.Rules.Active())
				{
					continue;
				}
				Wow::Vec3 Head;
				Wow::Vec3 Tail;
				if (T.Rules.Start(WowConvert::ToRules(From), WowConvert::ToRules(End)) && T.Rules.Step(0.0, Head, Tail))
				{
					// Placed before it is started (never drawn for a frame where the asset's defaults are).
					UNiagaraComponent* Beam = UNiagaraFunctionLibrary::SpawnSystemAtLocation(World, Set->Tracer, From, Facing.Rotation(),
						FVector(1.f), false, false);
					if (Beam)
					{
						WowSetNiagaraPosition(Beam, PHead, WowConvert::ToUnreal(Head));
						WowSetNiagaraPosition(Beam, PTail, WowConvert::ToUnreal(Tail));
						Beam->Activate(true);
					}
					T.Beam = Beam;
				}
				break;
			}
		}
		// One impact sound per volley (a shotgun's pellets strike together).
		const bool bBody = I < 31 && (Bodies & (1 << I)) != 0;
		Impact(From, End, bBody, I == 0);
	}
}

void UWowFxSubsystem::Impact(const FVector& From, const FVector& End, bool bBody, bool bSound)
{
	FVector Camera;
	if (Ear(Camera) && FVector::Dist(Camera, End) > MarksWithin * 100.0)
	{
		return;
	}
	const FVector Dir = (End - From).GetSafeNormal();
	// A soldier struck (the server says so: its hit capsules are not this machine's collision): blood
	// where the bullet stopped, facing back along it, and no hole.
	if (bBody)
	{
		const Wow::Fx::Impact Blood = Wow::Fx::ImpactFor(Wow::Fx::Surface::Flesh);
		Puff(Blood.Look, End, -Dir);
		if (bSound)
		{
			if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
			{
				Sounds->PlayNear(UTF8_TO_TCHAR(Wow::Fx::ImpactSoundKey(Blood, static_cast<int>(Rng.Next() & 0xffff)).c_str()), End,
					Blood.VolumeDb);
			}
		}
		return;
	}
	// Else what the static world has there: traced a little either side of the end on this machine
	// (the server sends where, not what).
	FHitResult Hit;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowImpactFx), true);
	Params.bReturnPhysicalMaterial = true;
	if (!GetWorld()->LineTraceSingleByObjectType(Hit, End - Dir * 30.0, End + Dir * 30.0,
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
	{
		return;
	}
	const Wow::Fx::Impact I = Wow::Fx::ImpactFor(Wow::Fx::SurfaceFor(SurfaceName(Hit)));
	Puff(I.Look, Hit.ImpactPoint + Hit.ImpactNormal * 2.0, Hit.ImpactNormal);
	const std::string Key = bSound ? Wow::Fx::ImpactSoundKey(I, static_cast<int>(Rng.Next() & 0xffff)) : std::string();
	if (!Key.empty())
	{
		if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
		{
			Sounds->PlayNear(UTF8_TO_TCHAR(Key.c_str()), Hit.ImpactPoint, I.VolumeDb);
		}
	}
	if (I.bHole && Set)
	{
		// The oldest hole goes when a new one needs its place.
		TWeakObjectPtr<UDecalComponent>& Slot = Holes[HoleRing.Next()];
		if (UDecalComponent* Old = Slot.Get())
		{
			Old->DestroyComponent();
		}
		Slot = Decal(Set->Hole, Hit.ImpactPoint, Hit.ImpactNormal, Wow::Fx::HoleSize, 0.05, 0.f, 0.f);
	}
}

void UWowFxSubsystem::Burst(int32 Kind, const FVector& Where)
{
	UWorld* World = GetWorld();
	if (!World || World->GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	if (Kind == Wow::Throwables::Flash)
	{
		Light(Where + FVector(0.0, 0.0, 60.0), 60000.f, 0.15);
		return;
	}
	if (Kind != Wow::Throwables::Frag)
	{
		return;
	}
	const Wow::Vec3 W = WowConvert::DirToRules(Wind);
	for (const Wow::Fx::BlastLayer& L : Wow::Fx::BlastLayers(W))
	{
		Puff(L.Look, Where + FVector(0.0, 0.0, L.Height * 100.0), FVector::UpVector);
	}
	Wow::Fx::Puff Flash;
	Flash.Count = 1;
	Flash.Life = Wow::Fx::BlastFlashTime;
	Flash.From = {2.0, 1.4, 0.7, 1.0};
	Flash.To = {1.0, 0.5, 0.1, 0.0};
	Flash.Size = Wow::Fx::BlastFlashSize;
	Flash.Gravity = {};
	Flash.bAdditive = true;
	Puff(Flash, Where + FVector(0.0, 0.0, 60.0), FVector::UpVector);
	for (int32 I = 0; I < 3; ++I)
	{
		Light(Where + FVector(Rng.Range(-50.0, 50.0), Rng.Range(-50.0, 50.0), 80.0), 40000.f, 0.12);
	}
	// The mark on the ground under it: dark for half its time, then fading.
	FHitResult Hit;
	if (Set && World->LineTraceSingleByChannel(Hit, Where + FVector(0.0, 0.0, 50.0), Where - FVector(0.0, 0.0, 150.0), ECC_Visibility))
	{
		const float Life = static_cast<float>(Wow::Fx::ScorchTime);
		TWeakObjectPtr<UDecalComponent>& Slot = Scorches[ScorchRing.Next()];
		if (UDecalComponent* Old = Slot.Get())
		{
			Old->DestroyComponent();
		}
		Slot = Decal(Set->Scorch, Hit.ImpactPoint, Hit.ImpactNormal, Wow::Fx::ScorchSize, 0.25, Life, Life * 0.5f);
	}
}

void UWowFxSubsystem::Dust(const FVector& At, double Strength, const FVector& Carried)
{
	if (Strength <= 0.0)
	{
		return;
	}
	const Wow::Fx::Puff D = Wow::Fx::Dust(Strength, WowConvert::DirToRules(Carried / 100.0), WowConvert::DirToRules(Wind));
	const FVector Flat(Carried.X, Carried.Y, 0.0);
	Puff(D, At + FVector(0.0, 0.0, 8.0) + Flat * 0.06, (FVector::UpVector + Flat.GetSafeNormal() * 0.22).GetSafeNormal());
}
