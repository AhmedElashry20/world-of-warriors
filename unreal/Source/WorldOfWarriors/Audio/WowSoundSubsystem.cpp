#include "Audio/WowSoundSubsystem.h"

#include "Audio/WowAmbienceSubsystem.h"
#include "Audio/WowSoundSet.h"
#include "AudioDevice.h"
#include "AudioDeviceManager.h"
#include "AudioMixerBlueprintLibrary.h"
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
#include "Sound/SoundAttenuation.h"
#include "Sound/SoundBase.h"
#include "Sound/SoundConcurrency.h"
#include "Sound/SoundSubmix.h"
#include "SubmixEffects/AudioMixerSubmixEffectDynamicsProcessor.h"
#include "SubmixEffects/AudioMixerSubmixEffectReverb.h"

namespace
{
	// Actors or components tagged so are roofs (under one: indoors).
	const FName RoofTag(TEXT("Roof"));

	constexpr double OwnShotDb = -1.0;
	constexpr double OwnBodyDb = -10.0;      // the thump under it: felt, and the crack heard over it
	constexpr double TailEvery = 0.09;       // seconds: a burst's tails run into one another
	constexpr double EchoEvery = 0.16;
	constexpr double EchoReach = 160.0;      // metres: of a shot farther off only the tail comes back
	constexpr double OutThere = 14.0;        // metres: heard from inside, a shot this far off is out there
	// At once of each way (EWay): shots, slaps, one's own, tails, hands; the farthest, then the oldest, gives way.
	constexpr int32 AtOnce[] = {14, 12, 5, 9, 4, 8};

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
		return;
	}
	SetUpMix();
}

void UWowSoundSubsystem::Deinitialize()
{
	if (Limit)
	{
		// (The device outlives the level: a limiter left on it would be there twice in the next.)
		UAudioMixerBlueprintLibrary::RemoveMasterSubmixEffect(GetWorld(), Limit);
	}
	if (Set && Fight)
	{
		for (const TPair<FName, USoundBase*>& S : Set->Sounds)
		{
			if (S.Value && S.Value->SoundSubmixObject == Fight)
			{
				S.Value->SoundSubmixObject = nullptr;
			}
		}
	}
	if (FAudioDeviceManager* Devices = GEngine ? GEngine->GetAudioDeviceManager() : nullptr)
	{
		for (USoundSubmix* Mix : {Fight, Room})
		{
			if (Mix)
			{
				Devices->UnregisterSoundSubmix(Mix);
			}
		}
	}
	Super::Deinitialize();
}

void UWowSoundSubsystem::SetUpMix()
{
	UWorld* World = GetWorld();
	for (const int32 Most : AtOnce)
	{
		USoundConcurrency* C = NewObject<USoundConcurrency>(this);
		C->Concurrency.MaxCount = Most;
		C->Concurrency.ResolutionRule = EMaxConcurrentResolutionRule::StopFarthestThenOldest;
		C->Concurrency.VoiceStealReleaseTime = 0.05f;
		Limits.Add(C);
	}
	FAudioDeviceManager* Devices = GEngine ? GEngine->GetAudioDeviceManager() : nullptr;
	if (Devices && World->GetAudioDeviceRaw())
	{
		// The engine takes some decibels off every sound to leave room (6 on this machine, 3 on another, none on a
		// third); the limiter at the end keeps that room here, the same on all.
		World->GetAudioDeviceRaw()->SetPlatformAudioHeadroom(1.f);
		// A fight's loudest and its next to loudest brought nearer to each other (data/audio/mix.json "weapons").
		Press = NewObject<USubmixEffectDynamicsProcessorPreset>(this);
		FSubmixEffectDynamicsProcessorSettings P;
		P.DynamicsProcessorType = ESubmixEffectDynamicsProcessorType::Compressor;
		P.LinkMode = ESubmixEffectDynamicsChannelLinkMode::Peak;
		P.ThresholdDb = -13.f;
		P.Ratio = 2.5f;
		P.KneeBandwidthDb = 6.f;
		// (Late on purpose: the crack that begins a shot goes through whole, what follows it is pressed.)
		P.LookAheadMsec = 0.f;
		P.AttackTimeMsec = 6.f;
		P.ReleaseTimeMsec = 160.f;
		P.OutputGainDb = 3.f;
		Press->SetSettings(P);
		// (The mixes are the device's, which keeps them for ever while it has them: never a part of the level, or the
		// engine ends the game when the level closes. Deinitialize gives them back.)
		UPackage* Out = GetTransientPackage();
		Fight = NewObject<USoundSubmix>(Out, MakeUniqueObjectName(Out, USoundSubmix::StaticClass(), TEXT("WowFightMix")));
		Fight->SubmixEffectChain.Add(Press);
		Devices->RegisterSoundSubmix(Fight);

		Reverb = NewObject<USubmixEffectReverbPreset>(this);
		Room = NewObject<USoundSubmix>(Out, MakeUniqueObjectName(Out, USoundSubmix::StaticClass(), TEXT("WowRoomMix")));
		Room->SubmixEffectChain.Add(Reverb);
		Devices->RegisterSoundSubmix(Room);

		// The end of it all: nothing over -1 dB.
		Limit = NewObject<USubmixEffectDynamicsProcessorPreset>(this);
		FSubmixEffectDynamicsProcessorSettings L;
		L.DynamicsProcessorType = ESubmixEffectDynamicsProcessorType::Limiter;
		L.LinkMode = ESubmixEffectDynamicsChannelLinkMode::Peak;
		L.ThresholdDb = -1.f;
		L.KneeBandwidthDb = 0.f;
		L.LookAheadMsec = 4.f;
		L.AttackTimeMsec = 1.f;
		L.ReleaseTimeMsec = 90.f;
		Limit->SetSettings(L);
		UAudioMixerBlueprintLibrary::AddMasterSubmixEffect(World, Limit);

		// The weapons' recordings go out through the fight's mix (as the settings page gives each its class).
		for (const TPair<FName, USoundBase*>& S : Set->Sounds)
		{
			if (S.Value && S.Value->GetPathName().Contains(TEXT("/Weapons/")))
			{
				S.Value->SoundSubmixObject = Fight;
			}
		}
	}
	// Near things: the set's own fade, and some of them into the room's ringing.
	NearHere = Set->NearAttenuation ? DuplicateObject(Set->NearAttenuation, this) : NewObject<USoundAttenuation>(this);
	Placed = NewObject<USoundAttenuation>(this);
	if (Room)
	{
		// (The engine keeps the making of one of these to itself: its own array makes it.)
		NearHere->Attenuation.bEnableSubmixSends = true;
		const FArrayProperty* Sends = FindFProperty<FArrayProperty>(FSoundAttenuationSettings::StaticStruct(),
			GET_MEMBER_NAME_CHECKED(FSoundAttenuationSettings, SubmixSendSettings));
		FScriptArrayHelper Each(Sends, &NearHere->Attenuation.SubmixSendSettings);
		FAttenuationSubmixSendSettings& Send = *reinterpret_cast<FAttenuationSubmixSendSettings*>(Each.GetRawPtr(Each.AddValue()));
		Send.SoundSubmix = Room;
		Send.SendLevelControlMethod = ESendLevelControlMethod::Linear;
		// (Beside one the thing itself; across the street mostly what the walls give of it.)
		Send.MinSendLevel = 0.6f;
		Send.MaxSendLevel = 1.f;
		Send.MinSendDistance = 100.f;
		Send.MaxSendDistance = 2500.f;
	}
	// A shot, a blast, a wall's slap: its level is worked out here, the engine gives it its side and its walls.
	FSoundAttenuationSettings& A = Placed->Attenuation;
	A.bAttenuate = false;
	A.bSpatialize = true;
	A.NonSpatializedRadiusStart = 300.f;
	A.NonSpatializedRadiusEnd = 80.f;
	A.bEnableOcclusion = true;
	A.OcclusionTraceChannel = ECC_Visibility;
	A.OcclusionLowPassFilterFrequency = 1800.f;
	A.OcclusionVolumeAttenuation = 0.5f;
	A.OcclusionInterpolationTime = 0.05f;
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
	// (The one in the room with us, whoever tagged the roof or not.)
	const bool bWithUs = Here == Wow::Acoustics::Place::Room && C->IsLocallyControlled() && C->IsPlayerControlled();
	FHitResult Hit;
	// A city's ground has no material of its own to tell by: paved, unless this one's streets are earth.
	const UWowAmbienceSubsystem* City = World->GetSubsystem<UWowAmbienceSubsystem>();
	FString Surface = City && City->IsLoaded() && City->IsPaved() ? TEXT("road") : TEXT("sand");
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
	return Wow::Sound::GroundFor(TCHAR_TO_UTF8(*Surface), bIndoor || bWithUs);
}

void UWowSoundSubsystem::LookRound(const FVector& Ear)
{
	UWorld* World = GetWorld();
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowPlace), false);
	const APlayerController* PC = World->GetFirstPlayerController();
	if (PC && PC->GetPawn())
	{
		Params.AddIgnoredActor(PC->GetPawn());
	}
	// The buildings only (not the people, a passing vehicle, a tree's leaves).
	const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	FHitResult Hit;
	Walls.Up = World->LineTraceSingleByObjectType(Hit, Ear, Ear + FVector(0.0, 0.0, Wow::Sound::RoofRay * 100.0), Statics, Params) ? Hit.Distance / 100.0 : -1.0;
	for (int32 I = 0; I < Wow::Acoustics::Rays; ++I)
	{
		const double Turn = 2.0 * PI * I / Wow::Acoustics::Rays;
		const FVector Dir = WowConvert::DirToUnreal(Wow::Vec3{FMath::Cos(Turn), 0.0, FMath::Sin(Turn)});
		// Over what stands about (a cart, a wall one looks over) for the street's houses; under a roof the
		// room's own walls too, below the sills of its windows.
		const FVector High = Ear + FVector(0.0, 0.0, Wow::Sound::WallHeights[1] * 100.0);
		double D = World->LineTraceSingleByObjectType(Hit, High, High + Dir * Wow::Acoustics::FarRay * 100.0, Statics, Params) ? Hit.Distance / 100.0 : -1.0;
		if (Walls.Up >= 0.0 && (D < 0.0 || D > Wow::Acoustics::RoomWall))
		{
			const FVector Low = Ear + FVector(0.0, 0.0, Wow::Sound::WallHeights[0] * 100.0);
			if (World->LineTraceSingleByObjectType(Hit, Low, Low + Dir * Wow::Acoustics::RoomWall * 100.0, Statics, Params))
			{
				D = Hit.Distance / 100.0;
			}
		}
		Walls.Side[I] = D;
	}
	const Wow::Acoustics::Place Was = Here;
	Here = Wow::Acoustics::PlaceOf(Walls);
	if (Reverb && (Here != Was || Clock <= Wow::Sound::PlaceEvery))
	{
		const Wow::Acoustics::Ring R = Wow::Acoustics::RingOf(Here);
		FSubmixEffectReverbSettings E;
		E.DecayTime = static_cast<float>(R.Seconds);
		E.WetLevel = static_cast<float>(R.Wet);
		E.DryLevel = 0.f;
		E.Gain = 1.f;
		E.GainHF = static_cast<float>(R.Bright);
		E.DecayHFRatio = static_cast<float>(FMath::Lerp(0.35, 0.8, R.Bright));
		E.ReflectionsGain = 0.4f;
		E.LateDelay = Here == Wow::Acoustics::Place::Square || Here == Wow::Acoustics::Place::Street ? 0.045f : 0.012f;
		Reverb->SetSettings(E);
	}
}

void UWowSoundSubsystem::StepWind(float DeltaTime)
{
	UWorld* World = GetWorld();
	USoundBase* Sound = Set ? Set->Find(FName(TEXT("wind"))) : nullptr;
	if (!Sound)
	{
		return;
	}
	if (!WindLoop)
	{
		// 2D, looping (the import marks the ambience loops), started anywhere in it; a game sound
		// (it pauses with the game, as one's hands).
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
	static const Wow::Balance Defaults;
	const APlayerController* PC = World->GetFirstPlayerController();
	const AWowCharacter* Me = PC ? Cast<AWowCharacter>(PC->GetPawn()) : nullptr;
	const Wow::Balance& B = Me ? Me->Rules() : Defaults;
	double Strength = Wow::Wind::Strength(AWowGameState::WindIn(World, B), B);
	double Dust = AWowGameState::SkyIn(World, B).Dust;
	double Under = 0.0;
	const UWowAmbienceSubsystem* City = World->GetSubsystem<UWowAmbienceSubsystem>();
	if (City && City->IsLoaded())
	{
		// (What moves in the wind there sounds for itself: the city's own air, with a storm on its way in it.)
		const Wow::Ambience::Air& Air = City->Air();
		Strength = FMath::Min(1.0, Wow::Wind::Strength({Wow::Ambience::WindFelt(Air.Wind, Air.Coming), 0.0}, B));
		Dust = Air.Dust;
		Under = Wow::Ambience::BareWind(FMath::Max(Strength, Dust));
	}
	const double Db = Wow::Sound::WindDb(Enclosure, Strength, Dust) + Under + 0.6 * CityDuck.Db();
	WindLoop->SetVolumeMultiplier(Linear(Db));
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
	Clock += DeltaTime;
	CityDuck.Step(DeltaTime);
	// What is due now of what was on its way.
	for (int32 I = 0; I < Coming.Num();)
	{
		Coming[I].Left -= DeltaTime;
		if (Coming[I].Left > 0.0)
		{
			++I;
			continue;
		}
		const FCue C = Coming[I];
		Coming.RemoveAtSwap(I);
		Emit(C);
	}
	// In a game's world only (not a menu's: no game state there).
	if (bEar && World->GetGameState<AWowGameState>())
	{
		PlaceLeft -= DeltaTime;
		if (PlaceLeft <= 0.0)
		{
			PlaceLeft = Wow::Sound::PlaceEvery;
			LookRound(Ear);
		}
		Enclosure = FMath::FInterpConstantTo(Enclosure, Wow::Acoustics::EnclosureOf(Here), static_cast<double>(DeltaTime), 2.0);
		StepWind(DeltaTime);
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
		Play(UTF8_TO_TCHAR(Wow::Sound::StepKey(W.Under, NextTake()).c_str()), EWay::Near, WowConvert::ToUnreal(P.Feet), Step.VolumeDb,
			static_cast<float>(0.92 + 0.16 * Rng.Unit()));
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

void UWowSoundSubsystem::Bang(const FVector& Where, double Distance, bool bOwn, bool bSuppressed)
{
	CityDuck.Push(Wow::Acoustics::DuckOfShot(Distance, bOwn, bSuppressed), 0.12, 0.8);
	if (UWowAmbienceSubsystem* City = GetWorld()->GetSubsystem<UWowAmbienceSubsystem>())
	{
		City->Bang(Where, Wow::Acoustics::Frightens(bSuppressed));
	}
}

void UWowSoundSubsystem::Answer(const FString& ShotKey, Wow::Acoustics::Weight Weight, const FVector& From, const FVector& Ear, double Distance,
	bool bOwn, bool bSuppressed, double ShotDb, float Pitch)
{
	using namespace Wow::Acoustics;
	// Inside, a shot outside rolls through the streets, and comes in with its top gone.
	const bool bOut = Here == Wow::Acoustics::Place::Room && !bOwn && Distance > OutThere;
	const Wow::Acoustics::Place P = bOut ? Wow::Acoustics::Place::Street : Here;
	const double Db = Wow::Acoustics::TailDb(P, Weight, Distance, bOwn, bSuppressed) - (bOut ? 7.0 : 0.0);
	const double Late = Wow::Sound::Delay(Distance);
	// (A burst's tails run into one another: one more is only laid when it is heard over the last.)
	if (Db > -46.0 && (Clock + Late - TailAt > TailEvery || Db > TailDb + 6.0))
	{
		TailAt = Clock + Late;
		TailDb = Db;
		Play(UTF8_TO_TCHAR(TailKey(P, Weight, NextTake()).c_str()), EWay::Tail, From, Db, static_cast<float>(0.95 + 0.1 * Rng.Unit()), Late,
			bOut ? 1100.0 : FMath::Max(AirTop(Distance), 2500.0));
	}
	if (bSuppressed || Distance > EchoReach || Clock - EchoAt < EchoEvery || Here == Wow::Acoustics::Place::Room)
	{
		return;
	}
	EchoAt = Clock;
	for (const Echo& E : Echoes(WowConvert::ToRules(Ear), WowConvert::ToRules(From), Walls, 2))
	{
		// (From before the wall, not from in it.)
		const FVector Wall = WowConvert::ToUnreal(E.At);
		Play(ShotKey, EWay::Echo, Wall + (Ear - Wall).GetSafeNormal() * 80.0, ShotDb + E.Db, Pitch * 0.98f, Late + E.Delay, 3200.0);
	}
}

void UWowSoundSubsystem::Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, const Wow::WeaponData& Data,
	bool bSuppressed)
{
	FVector Ear;
	if (!Set || Ends.IsEmpty() || !Listener(Ear))
	{
		return;
	}
	const int32 Bangs = FMath::Max(1, Ends.Num() / FMath::Max(Data.Pellets, 1));
	const bool bOwn = Shooter && Shooter->IsLocallyControlled() && Shooter->IsPlayerControlled();
	const std::string& Kind = Data.SoundKind();
	const double Distance = bOwn ? 0.0 : FVector::Dist(Ear, From) / 100.0;
	const double Late = Wow::Sound::Delay(Distance);
	FString Key = UTF8_TO_TCHAR((bSuppressed ? Wow::Acoustics::SuppressedKey(Kind) : Wow::Sound::GunshotKey(Kind, Distance, bOwn)).c_str());
	const double ShotDb = bOwn ? (bSuppressed ? Wow::Acoustics::ShotDb(Kind, 0.0, true) : OwnShotDb) : Wow::Acoustics::ShotDb(Kind, Distance, bSuppressed);
	if (ShotDb > -79.0)
	{
		for (int32 I = 0; I < Bangs; ++I)
		{
			const float Pitch = static_cast<float>(Data.SoundPitch * (0.96 + 0.08 * Rng.Unit()));
			Play(Key, bOwn ? EWay::Own : EWay::Shot, From, ShotDb, Pitch, Late, Wow::Acoustics::AirTop(Distance));
			if (bOwn && !bSuppressed)
			{
				Play(UTF8_TO_TCHAR(Wow::Acoustics::BodyKey(Kind).c_str()), EWay::Own, From, OwnBodyDb, Pitch);
			}
			Answer(Key, Wow::Acoustics::WeightOf(Kind), From, Ear, Distance, bOwn, bSuppressed, ShotDb, Pitch);
		}
		Bang(From, Distance, bOwn, bSuppressed);
	}
	if (bOwn)
	{
		return;
	}
	// Passing our head: one crack where the nearest pellet went by (the bullet outruns its sound), a hiss
	// alone where it went by farther off or slower than sound.
	const Wow::Vec3 EarR = WowConvert::ToRules(Ear);
	double Best = Wow::Acoustics::WhizzWithin;
	bool bPast = false;
	Wow::Vec3 Where;
	for (const FVector& End : Ends)
	{
		Wow::Vec3 W;
		if (Wow::Acoustics::Passing(WowConvert::ToRules(From), WowConvert::ToRules(End), EarR, Best, W))
		{
			Best = (W - EarR).Length();
			Where = W;
			bPast = true;
		}
	}
	if (!bPast)
	{
		return;
	}
	const float Pitch = static_cast<float>(0.92 + 0.16 * Rng.Unit());
	const bool bCrack = Best < Wow::Sound::CrackWithin && !bSuppressed;
	if (bCrack)
	{
		Play(UTF8_TO_TCHAR(Wow::Sound::CrackKey(NextTake()).c_str()), EWay::Near, WowConvert::ToUnreal(Where), 0.0, Pitch);
	}
	Play(UTF8_TO_TCHAR(Wow::Acoustics::WhizzKey(NextTake()).c_str()), EWay::Near, WowConvert::ToUnreal(Where),
		(bCrack ? -9.0 : -4.0) - 6.0 * Best / Wow::Acoustics::WhizzWithin, Pitch);
}

void UWowSoundSubsystem::PlayNear(const FString& Key, const FVector& At, double VolumeDb)
{
	Play(Key, EWay::Near, At, VolumeDb, static_cast<float>(0.94 + 0.12 * Rng.Unit()));
}

void UWowSoundSubsystem::Handling(const std::vector<Wow::Sound::Cue>& Cues)
{
	for (const Wow::Sound::Cue& C : Cues)
	{
		Play(UTF8_TO_TCHAR(C.Key.c_str()), EWay::Hand, FVector::ZeroVector, C.VolumeDb, static_cast<float>(0.97 + 0.06 * Rng.Unit()), C.Delay);
	}
}

void UWowSoundSubsystem::Burst(int32 Kind, const FVector& Where)
{
	FVector Ear;
	if (!Set || !Listener(Ear) || (Kind != Wow::Throwables::Frag && Kind != Wow::Throwables::Flash))
	{
		return;
	}
	const bool bFlash = Kind == Wow::Throwables::Flash;
	const double Distance = FVector::Dist(Ear, Where) / 100.0;
	const double Late = Wow::Sound::Delay(Distance);
	const double Db = Wow::Acoustics::BlastDb(Distance) - (bFlash ? 2.0 : 0.0);
	if (Db < -70.0)
	{
		return;
	}
	// (A stun grenade: the same blast, small and sharp.)
	const FString Key = Distance > Wow::Sound::FarShot ? TEXT("explosion_far") : TEXT("explosion_close");
	const float Pitch = static_cast<float>((bFlash ? 1.7 : 1.0) * (0.97 + 0.06 * Rng.Unit()));
	Play(Key, EWay::Shot, Where, Db, Pitch, Late, Wow::Acoustics::AirTop(Distance));
	Answer(Key, bFlash ? Wow::Acoustics::Weight::Heavy : Wow::Acoustics::Weight::Boom, Where, Ear, Distance, false, false, Db, Pitch);
	const double Ring = bFlash ? Wow::Acoustics::RingAfterFlash(Distance) : Wow::Acoustics::RingAfterBlast(Distance);
	if (Ring > -79.0)
	{
		Play(TEXT("flash_ring"), EWay::Hand, Where, Ring, 1.f, Late);
	}
	Bang(Where, Distance, false, false);
	if (Distance < 60.0)
	{
		CityDuck.Push(Wow::Acoustics::BlastDuckDb, 0.8, Wow::Acoustics::BlastDuckSeconds - 0.8);
	}
}

USoundAttenuation* UWowSoundSubsystem::NearFade() const
{
	return NearHere ? NearHere : (Set ? Set->NearAttenuation : nullptr);
}

void UWowSoundSubsystem::Play(const FString& Key, EWay Way, const FVector& At, double VolumeDb, float Pitch, double DelaySeconds, double Top)
{
	const FName Name(*Key);
	FCue C;
	C.Sound = Set ? Set->Find(Name) : nullptr;
	if (!C.Sound)
	{
		return;
	}
	Counts.FindOrAdd(Name) += 1;
	C.At = At;
	C.Way = Way;
	C.Volume = Linear(VolumeDb);
	C.Pitch = Pitch;
	C.Top = static_cast<float>(FMath::Min(Top, 20000.0));
	C.Left = DelaySeconds;
	if (DelaySeconds < 0.02)
	{
		Emit(C);
		return;
	}
	Coming.Add(C);  // heard when it gets here
}

void UWowSoundSubsystem::Emit(const FCue& C)
{
	UWorld* World = GetWorld();
	const bool bPlaced = C.Way == EWay::Near || C.Way == EWay::Shot || C.Way == EWay::Echo;
	USoundConcurrency* AtMost = Limits.IsValidIndex(static_cast<int32>(C.Way)) ? Limits[static_cast<int32>(C.Way)] : nullptr;
	if (C.Way == EWay::Near)
	{
		// (Most of what is heard: no component for it.)
		UGameplayStatics::PlaySoundAtLocation(World, C.Sound, C.At, FRotator::ZeroRotator, C.Volume, C.Pitch, 0.f, NearFade(), AtMost);
		return;
	}
	FAudioDevice::FCreateComponentParams Params(World);
	Params.bPlay = false;
	Params.bAutoDestroy = true;
	Params.bStopWhenOwnerDestroyed = true;
	if (AtMost)
	{
		Params.ConcurrencySet.Add(AtMost);
	}
	if (bPlaced)
	{
		Params.AttenuationSettings = Placed;
		Params.SetLocation(C.At);
	}
	UAudioComponent* Out = FAudioDevice::CreateComponent(C.Sound, Params);
	if (!Out)
	{
		return;  // (no sound on this machine)
	}
	Out->bAllowSpatialization = bPlaced;
	Out->bIsUISound = false;   // it stops when the game is paused
	Out->SetVolumeMultiplier(C.Volume);
	Out->SetPitchMultiplier(C.Pitch);
	if (C.Top < 19000.f)
	{
		Out->SetLowPassFilterEnabled(true);
		Out->SetLowPassFilterFrequency(C.Top);
	}
	if (Room && (C.Way == EWay::Own || C.Way == EWay::Hand))
	{
		Out->SetSubmixSend(Room, C.Way == EWay::Own ? 0.35f : 0.8f);
	}
	Out->Play();
}
