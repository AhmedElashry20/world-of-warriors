#include "Audio/WowSoundSubsystem.h"

#include "Audio/WowSoundSet.h"
#include "Fx/WowFxSubsystem.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/AudioComponent.h"
#include "Game/WowGameState.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "PhysicalMaterials/PhysicalMaterial.h"
#include "PhysicsEngine/PhysicsSettings.h"
#include "Player/WowCharacter.h"
#include "Player/WowMovementComponent.h"
#include "Rules/WowCombat.h"
#include "Sound/SoundBase.h"
#include "TimerManager.h"

namespace
{
	// Actors or components tagged so are roofs (under one: indoors).
	const FName RoofTag(TEXT("Roof"));

	float Linear(double Db)
	{
		return static_cast<float>(FMath::Pow(10.0, Db / 20.0));
	}
}

bool UWowSoundSubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	// Game worlds only (not the editor's preview worlds); a dedicated server stops in OnWorldBeginPlay.
	const UWorld* World = Cast<UWorld>(Outer);
	return World && (World->WorldType == EWorldType::Game || World->WorldType == EWorldType::PIE);
}

void UWowSoundSubsystem::OnWorldBeginPlay(UWorld& InWorld)
{
	Super::OnWorldBeginPlay(InWorld);
	if (InWorld.GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	const UWowAudioSettings* Settings = GetDefault<UWowAudioSettings>();
	Set = Settings ? Settings->SoundSet.LoadSynchronous() : nullptr;
	if (!Set)
	{
		UE_LOG(LogTemp, Warning, TEXT("Wow sounds: no sound set (Project Settings > World of Warriors Audio); playing none"));
	}
}

TStatId UWowSoundSubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowSoundSubsystem, STATGROUP_Tickables);
}

bool UWowSoundSubsystem::Listener(FVector& Ear) const
{
	const APlayerController* PC = GetWorld() ? GetWorld()->GetFirstPlayerController() : nullptr;
	if (!PC || !PC->PlayerCameraManager)
	{
		return false;
	}
	Ear = PC->PlayerCameraManager->GetCameraLocation();
	return true;
}

Wow::Sound::Ground UWowSoundSubsystem::GroundUnder(const AWowCharacter* C) const
{
	UWorld* World = GetWorld();
	const FVector At = C->GetActorLocation();
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowStepGround), false, C);
	Params.bReturnPhysicalMaterial = true;
	// Under a roof (within 6 m overhead, tagged "Roof" on its actor or component: a tree, a bridge
	// or an awning is not a house): indoors, tile.
	FHitResult Up;
	const bool bIndoor = World->LineTraceSingleByObjectType(Up, At, At + FVector(0.0, 0.0, 600.0),
							 FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params)
		&& ((Up.GetActor() && Up.GetActor()->ActorHasTag(RoofTag)) || (Up.GetComponent() && Up.GetComponent()->ComponentHasTag(RoofTag)));
	FHitResult Hit;
	FString Surface = TEXT("sand");
	if (World->LineTraceSingleByObjectType(Hit, At, At - FVector(0.0, 0.0, 150.0),
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params)
		&& Hit.PhysMaterial.IsValid())
	{
		// The physical material's surface type, by the name the project gives it (the rules' names).
		const EPhysicalSurface Type = Hit.PhysMaterial->SurfaceType;
		for (const FPhysicalSurfaceName& Named : UPhysicsSettings::Get()->PhysicalSurfaces)
		{
			if (Named.Type == Type)
			{
				Surface = Named.Name.ToString().ToLower();
				break;
			}
		}
	}
	return Wow::Sound::GroundFor(TCHAR_TO_UTF8(*Surface), bIndoor);
}

void UWowSoundSubsystem::StepWind(float DeltaTime, const FVector& Ear)
{
	UWorld* World = GetWorld();
	USoundBase* Sound = Set ? Set->Find(FName(TEXT("wind"))) : nullptr;
	// In a game's world only (not a menu's: no game state there).
	if (!World || !Sound || !World->GetGameState<AWowGameState>())
	{
		return;
	}
	if (!WindLoop)
	{
		// 2D, looping (the import marks the ambience loops), started anywhere in it; a game sound
		// (it pauses with the game, as Play2D's).
		WindLoop = UGameplayStatics::CreateSound2D(World, Sound, 1.f, 1.f, 0.f, nullptr, false, false);
		if (!WindLoop)
		{
			return;
		}
		WindLoop->bIsUISound = false;
		WindLoop->Play(FMath::FRandRange(0.f, 20.f));
	}
	else if (!WindLoop->IsPlaying())
	{
		WindLoop->Play();  // (a recording imported without its loop ends: started again)
	}
	// The place round the ear: a roof over it, walls round it (the test bed's rays).
	PlaceLeft -= DeltaTime;
	if (PlaceLeft <= 0.0)
	{
		PlaceLeft = Wow::Sound::PlaceEvery;
		FCollisionQueryParams Params(SCENE_QUERY_STAT(WowPlace), false);
		const APlayerController* PC = World->GetFirstPlayerController();
		if (PC && PC->GetPawn())
		{
			Params.AddIgnoredActor(PC->GetPawn());
		}
		FHitResult Hit;
		// The buildings only (not the people, a passing vehicle, a tree's leaves).
		const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
		const bool bRoof = World->LineTraceSingleByObjectType(Hit, Ear, Ear + FVector(0.0, 0.0, Wow::Sound::RoofRay * 100.0), Statics, Params);
		int32 Walls = 0;
		for (int32 I = 0; bRoof && I < Wow::Sound::WallRays; ++I)
		{
			const double A = 2.0 * PI * I / Wow::Sound::WallRays;
			const FVector Dir(FMath::Cos(A) * Wow::Sound::WallRay * 100.0, FMath::Sin(A) * Wow::Sound::WallRay * 100.0, 0.0);
			for (const double Dy : Wow::Sound::WallHeights)
			{
				const FVector From = Ear + FVector(0.0, 0.0, Dy * 100.0);
				if (World->LineTraceSingleByObjectType(Hit, From, From + Dir, Statics, Params))
				{
					++Walls;
					break;
				}
			}
		}
		PlaceTarget = Wow::Sound::EnclosureOf(bRoof, Walls);
	}
	Enclosure = FMath::FInterpConstantTo(Enclosure, PlaceTarget, static_cast<double>(DeltaTime), 2.0);
	static const Wow::Balance Defaults;
	const APlayerController* PC = World->GetFirstPlayerController();
	const AWowCharacter* Me = PC ? Cast<AWowCharacter>(PC->GetPawn()) : nullptr;
	const Wow::Balance& B = Me ? Me->Rules() : Defaults;
	const double Strength = Wow::Wind::Strength(AWowGameState::WindIn(World, B), B);
	const double Db = Wow::Sound::WindDb(Enclosure, Strength, AWowGameState::SkyIn(World, B).Dust);
	WindLoop->SetVolumeMultiplier(static_cast<float>(FMath::Pow(10.0, Db / 20.0)));
}

void UWowSoundSubsystem::Tick(float DeltaTime)
{
	UWorld* World = GetWorld();
	// (Without a sound set the steps still run: their dust is drawn.)
	if (!World || World->GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	FVector Ear;
	const bool bEar = Listener(Ear);
	if (bEar)
	{
		StepWind(DeltaTime, Ear);
	}
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		const AWowCharacter* C = *It;
		const UWowMovementComponent* Move = Cast<UWowMovementComponent>(C->GetCharacterMovement());
		if (!Move)
		{
			continue;
		}
		const Wow::Pose P = C->CurrentPose();
		const bool bOwn = C->IsLocallyControlled() && C->IsPlayerControlled();
		// Sprinting as every machine can tell (the sprint button only reaches the server): faster than a run.
		const double Speed = C->GetVelocity().Size2D() / 100.0;
		const bool bSprinting = Speed > C->Rules().RunSpeed * 1.05;
		FWalker& W = Striders.FindOrAdd(C);
		// The ground last stepped on (traced again on each step heard): the stride only needs it for dust.
		const Wow::Sound::Step Step = W.Strider.Update(P.Feet, WowConvert::DirToRules(C->GetVelocity() / 100.0), Move->IsMovingOnGround(),
			C->IsAlive(), P.Stance, bSprinting, W.Under, bOwn);
		// Out of earshot: kept in step, nothing traced or played.
		if (!Step.bStep || !bEar || FVector::Dist(Ear, C->GetActorLocation()) > HearSteps * 100.0)
		{
			continue;
		}
		W.Under = GroundUnder(C);
		Play(UTF8_TO_TCHAR(Wow::Sound::StepKey(W.Under, NextTake()).c_str()), WowConvert::ToUnreal(P.Feet), Step.VolumeDb,
			static_cast<float>(0.92 + 0.16 * Rng.Unit()), false);
		// The sand a stride or a landing kicks up (the rules said how much; the ground was just read).
		if (Step.Dust > 0.0 && W.Under == Wow::Sound::Ground::Soft)
		{
			if (UWowFxSubsystem* Fx = World->GetSubsystem<UWowFxSubsystem>())
			{
				Fx->Dust(WowConvert::ToUnreal(P.Feet), Step.Dust, C->GetVelocity());
			}
		}
	}
	// Forget the bodies gone.
	for (auto It = Striders.CreateIterator(); It; ++It)
	{
		if (!It->Key.IsValid())
		{
			It.RemoveCurrent();
		}
	}
}

void UWowSoundSubsystem::Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, const Wow::WeaponData& Data)
{
	if (!Set || Ends.IsEmpty())
	{
		return;
	}
	const int32 Bangs = FMath::Max(1, Ends.Num() / FMath::Max(Data.Pellets, 1));
	const bool bOwn = Shooter && Shooter->IsLocallyControlled() && Shooter->IsPlayerControlled();
	FVector Ear;
	const bool bEar = Listener(Ear);
	const double Distance = bEar ? FVector::Dist(Ear, From) / 100.0 : 0.0;
	for (int32 I = 0; I < Bangs; ++I)
	{
		const float Pitch = static_cast<float>(Data.SoundPitch * (0.96 + 0.08 * Rng.Unit()));
		if (bOwn)
		{
			Play2D(UTF8_TO_TCHAR(Wow::Sound::GunshotKey(Data.SoundKind(), 0.0, true).c_str()), -1.0, Pitch);
		}
		else if (bEar)
		{
			Play(UTF8_TO_TCHAR(Wow::Sound::GunshotKey(Data.SoundKind(), Distance, false).c_str()), From,
				Distance > Wow::Sound::FarShot ? 4.0 : 2.0, Pitch, true, Wow::Sound::Delay(Distance));
		}
	}
	if (bOwn || !bEar)
	{
		return;
	}
	// Passing our head: one crack where the nearest pellet went by (the bullet outruns its sound).
	const Wow::Vec3 EarR = WowConvert::ToRules(Ear);
	double Best = Wow::Sound::CrackWithin;
	bool bCrack = false;
	Wow::Vec3 Where;
	for (const FVector& End : Ends)
	{
		Wow::Vec3 W;
		if (Wow::Sound::NearMiss(WowConvert::ToRules(From), WowConvert::ToRules(End), EarR, W) && (W - EarR).Length() < Best)
		{
			Best = (W - EarR).Length();
			Where = W;
			bCrack = true;
		}
	}
	if (bCrack)
	{
		Play(UTF8_TO_TCHAR(Wow::Sound::CrackKey(NextTake()).c_str()), WowConvert::ToUnreal(Where), 0.0,
			static_cast<float>(0.92 + 0.16 * Rng.Unit()), false);
	}
}

void UWowSoundSubsystem::PlayNear(const FString& Key, const FVector& At, double VolumeDb)
{
	Play(Key, At, VolumeDb, static_cast<float>(0.94 + 0.12 * Rng.Unit()), false);
}

void UWowSoundSubsystem::Handling(const std::vector<Wow::Sound::Cue>& Cues)
{
	for (const Wow::Sound::Cue& C : Cues)
	{
		const FString Key = UTF8_TO_TCHAR(C.Key.c_str());
		const double VolumeDb = C.VolumeDb;
		if (C.Delay < 0.02)
		{
			Play2D(Key, VolumeDb, static_cast<float>(0.97 + 0.06 * Rng.Unit()));
			continue;
		}
		FTimerHandle Handle;
		GetWorld()->GetTimerManager().SetTimer(Handle, FTimerDelegate::CreateWeakLambda(this, [this, Key, VolumeDb]() {
			Play2D(Key, VolumeDb, 1.f);
		}), static_cast<float>(C.Delay), false);
	}
}

void UWowSoundSubsystem::Burst(int32 Kind, const FVector& Where)
{
	FVector Ear;
	if (!Set || !Listener(Ear))
	{
		return;
	}
	const double Distance = FVector::Dist(Ear, Where) / 100.0;
	if (Kind == Wow::Throwables::Frag)
	{
		Play(Distance > Wow::Sound::FarShot ? TEXT("explosion_far") : TEXT("explosion_close"), Where, 4.0, 1.f, true,
			Wow::Sound::Delay(Distance));
	}
	else if (Kind == Wow::Throwables::Flash)
	{
		Play(TEXT("flash_ring"), Where, 2.0, 1.f, true, Wow::Sound::Delay(Distance));
	}
}

USoundAttenuation* UWowSoundSubsystem::NearFade() const
{
	return Set ? Set->NearAttenuation.Get() : nullptr;
}

void UWowSoundSubsystem::Play(const FString& Key, const FVector& At, double VolumeDb, float Pitch, bool bLoud, double DelaySeconds)
{
	const FName Name(*Key);
	USoundBase* Sound = Set ? Set->Find(Name) : nullptr;
	if (!Sound)
	{
		return;
	}
	Counts.FindOrAdd(Name) += 1;
	USoundAttenuation* Attenuation = bLoud ? Set->LoudAttenuation.Get() : Set->NearAttenuation.Get();
	UWorld* World = GetWorld();
	if (DelaySeconds < 0.02)
	{
		UGameplayStatics::PlaySoundAtLocation(World, Sound, At, Linear(VolumeDb), Pitch, 0.f, Attenuation);
		return;
	}
	// Heard when the sound gets here.
	FTimerHandle Handle;
	TWeakObjectPtr<UWorld> WeakWorld(World);
	TWeakObjectPtr<USoundBase> WeakSound(Sound);
	TWeakObjectPtr<USoundAttenuation> WeakAtt(Attenuation);
	const float Volume = Linear(VolumeDb);
	World->GetTimerManager().SetTimer(Handle, FTimerDelegate::CreateWeakLambda(this, [WeakWorld, WeakSound, WeakAtt, At, Volume, Pitch]() {
		if (WeakWorld.IsValid() && WeakSound.IsValid())
		{
			UGameplayStatics::PlaySoundAtLocation(WeakWorld.Get(), WeakSound.Get(), At, Volume, Pitch, 0.f, WeakAtt.Get());
		}
	}), static_cast<float>(DelaySeconds), false);
}

void UWowSoundSubsystem::Play2D(const FString& Key, double VolumeDb, float Pitch)
{
	const FName Name(*Key);
	USoundBase* Sound = Set ? Set->Find(Name) : nullptr;
	if (!Sound)
	{
		return;
	}
	Counts.FindOrAdd(Name) += 1;
	// A game sound (not a UI one: it stops when the game is paused).
	UGameplayStatics::PlaySound2D(GetWorld(), Sound, Linear(VolumeDb), Pitch, 0.f, nullptr, nullptr, false);
}
