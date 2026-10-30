#include "Fx/WowFxSubsystem.h"

#include "Audio/WowSoundSubsystem.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/DecalComponent.h"
#include "Components/PointLightComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Fx/WowFxSet.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "NiagaraComponent.h"
#include "NiagaraFunctionLibrary.h"
#include "NiagaraSystem.h"
#include "PhysicalMaterials/PhysicalMaterial.h"
#include "PhysicsEngine/PhysicsSettings.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"

namespace
{
	constexpr int32 LightPool = 8;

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
}

TStatId UWowFxSubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowFxSubsystem, STATGROUP_Tickables);
}

void UWowFxSubsystem::Tick(float DeltaTime)
{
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
		Beam->SetVariableVec3(TEXT("Head"), WowConvert::ToUnreal(Head));
		Beam->SetVariableVec3(TEXT("Tail"), WowConvert::ToUnreal(Tail));
	}
}

void UWowFxSubsystem::Puff(const Wow::Fx::Puff& Look, const FVector& At, const FVector& Direction)
{
	if (!Set || !Set->Puff || Look.Count <= 0)
	{
		return;
	}
	UNiagaraComponent* P = UNiagaraFunctionLibrary::SpawnSystemAtLocation(GetWorld(), Set->Puff, At, Direction.Rotation());
	if (!P)
	{
		return;
	}
	// The rules' numbers, in Unreal's units (cm, cm/s, cm/s²).
	P->SetVariableInt(TEXT("Count"), Look.Count);
	P->SetVariableFloat(TEXT("Life"), static_cast<float>(Look.Life));
	P->SetVariableLinearColor(TEXT("ColourFrom"), ToColour(Look.From));
	P->SetVariableLinearColor(TEXT("ColourTo"), ToColour(Look.To));
	P->SetVariableFloat(TEXT("SpeedMin"), static_cast<float>(Look.SpeedMin * 100.0));
	P->SetVariableFloat(TEXT("SpeedMax"), static_cast<float>(Look.SpeedMax * 100.0));
	P->SetVariableFloat(TEXT("Size"), static_cast<float>(Look.Size * 100.0));
	P->SetVariableFloat(TEXT("Spread"), static_cast<float>(Look.Spread));
	P->SetVariableVec3(TEXT("Gravity"), WowConvert::DirToUnreal(Look.Gravity) * 100.0);
	P->SetVariableVec3(TEXT("Direction"), Direction.GetSafeNormal());
	P->SetVariableBool(TEXT("Additive"), Look.bAdditive);
	P->SetVariableFloat(TEXT("Flat"), static_cast<float>(Look.Flat));
}

void UWowFxSubsystem::Light(const FVector& At, float Intensity, double Seconds)
{
	for (int32 I = 0; I < Lights.Num(); ++I)
	{
		if (LightLeft[I] <= 0.0 && Lights[I])
		{
			Lights[I]->SetWorldLocation(At);
			Lights[I]->SetIntensity(Intensity);
			Lights[I]->SetVisibility(true);
			LightLeft[I] = Seconds;
			return;
		}
	}
}

void UWowFxSubsystem::Hole(UMaterialInterface* Material, const FVector& At, const FVector& Normal, double Size, float LifeSpan, float FadeDelay)
{
	if (!Material)
	{
		return;
	}
	// Facing out of the surface, turned at random about it (no two holes alike).
	FRotator Facing = (-Normal).Rotation();
	Facing.Roll = static_cast<float>(Rng.Unit() * 360.0);
	const float Cm = static_cast<float>(Size * 100.0);
	UDecalComponent* D = UGameplayStatics::SpawnDecalAtLocation(GetWorld(), Material, FVector(Cm * 0.5f, Cm * 0.5f, Cm * 0.5f), At, Facing, LifeSpan);
	if (!D)
	{
		return;
	}
	if (FadeDelay > 0.f)
	{
		D->SetFadeOut(FadeDelay, LifeSpan - FadeDelay, true);
	}
	// The oldest hole goes when a new one needs its place.
	TWeakObjectPtr<UDecalComponent>& Slot = Holes[HoleRing.Next()];
	if (UDecalComponent* Old = Slot.Get())
	{
		Old->DestroyComponent();
	}
	Slot = D;
}

void UWowFxSubsystem::Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends)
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
	for (const FVector& End : Ends)
	{
		if (Set && Set->Tracer)
		{
			for (FTracerSlot& T : Tracers)
			{
				if (T.Rules.Active())
				{
					continue;
				}
				if (T.Rules.Start(WowConvert::ToRules(From), WowConvert::ToRules(End)))
				{
					T.Beam = UNiagaraFunctionLibrary::SpawnSystemAtLocation(World, Set->Tracer, From, Facing.Rotation(), FVector(1.f), false);
				}
				break;
			}
		}
		Impact(From, End);
	}
}

void UWowFxSubsystem::Impact(const FVector& From, const FVector& End)
{
	// What the bullet struck where it ended: traced a little past the end on this machine (the
	// server sends where, not what).
	const FVector Dir = (End - From).GetSafeNormal();
	FHitResult Hit;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowImpactFx), true);
	Params.bReturnPhysicalMaterial = true;
	if (!GetWorld()->LineTraceSingleByChannel(Hit, End - Dir * 30.0, End + Dir * 30.0, ECC_Visibility, Params))
	{
		return;
	}
	const Wow::Fx::Impact I = Wow::Fx::ImpactFor(Wow::Fx::SurfaceFor(SurfaceName(Hit)));
	Puff(I.Look, Hit.ImpactPoint + Hit.ImpactNormal * 2.0, Hit.ImpactNormal);
	const std::string Key = Wow::Fx::ImpactSoundKey(I, static_cast<int>(Rng.Next() & 0xffff));
	if (!Key.empty())
	{
		if (UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>())
		{
			Sounds->PlayNear(UTF8_TO_TCHAR(Key.c_str()), Hit.ImpactPoint, I.VolumeDb);
		}
	}
	if (I.bHole && Set)
	{
		Hole(Set->Hole, Hit.ImpactPoint, Hit.ImpactNormal, Wow::Fx::HoleSize, 0.f, 0.f);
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
		Hole(Set->Scorch, Hit.ImpactPoint, Hit.ImpactNormal, Wow::Fx::ScorchSize, Life, Life * 0.5f);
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
