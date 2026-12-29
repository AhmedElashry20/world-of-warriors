#include "Audio/WowAmbienceSubsystem.h"

#include "Audio/WowSoundSet.h"
#include "Audio/WowSoundSubsystem.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/AudioComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/WorldSettings.h"
#include "Misc/FileHelper.h"
#include "Misc/PackageName.h"
#include "Misc/Paths.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"
#include "Rules/WowJson.h"
#include "Rules/WowWeather.h"
#include "Sound/SoundBase.h"

namespace
{
	constexpr int32 PoolMost = 40;         // the rules' voices, those still fading, the movers
	constexpr double LookAtAir = 0.5;      // seconds between two looks at the sky
	constexpr double MoverForgotten = 0.33;
	constexpr double MoverReach = 90.0;    // metres
	constexpr double MoverNear = 6.0;

	bool ReadJson(const FString& Name, Wow::Json::Value& Out)
	{
		FString Text;
		const FString Path = FPaths::ProjectContentDir() / TEXT("Data/Ambience") / Name;
		if (!FPaths::FileExists(Path) || !FFileHelper::LoadFileToString(Text, *Path))
		{
			return false;
		}
		std::string Error;
		if (!Wow::Json::Parse(TCHAR_TO_UTF8(*Text), Out, &Error))
		{
			UE_LOG(LogTemp, Error, TEXT("Wow ambience: %s: %s"), *Name, UTF8_TO_TCHAR(Error.c_str()));
			return false;
		}
		return true;
	}

	// What the air leaves of the top over a distance, and walls all round of what is outside (Hz).
	float TopLeft(double Metres, double Enclosure, bool bFlat)
	{
		const double Far = 20000.0 * FMath::Exp(-Metres / 260.0);
		const double In = bFlat ? FMath::Lerp(20000.0, 900.0, FMath::Sqrt(FMath::Clamp(Enclosure, 0.0, 1.0))) : 20000.0;
		return static_cast<float>(FMath::Clamp(FMath::Min(Far, In), 700.0, 20000.0));
	}
}

bool UWowAmbienceSubsystem::ShouldCreateSubsystem(UObject* Outer) const
{
	const UWorld* World = Cast<UWorld>(Outer);
	return World && (World->WorldType == EWorldType::Game || World->WorldType == EWorldType::PIE);
}

TStatId UWowAmbienceSubsystem::GetStatId() const
{
	RETURN_QUICK_DECLARE_CYCLE_STAT(UWowAmbienceSubsystem, STATGROUP_Tickables);
}

void UWowAmbienceSubsystem::OnWorldBeginPlay(UWorld& InWorld)
{
	Super::OnWorldBeginPlay(InWorld);
	if (InWorld.GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	const UWowAudioSettings* Settings = GetDefault<UWowAudioSettings>();
	Set = Settings ? Settings->SoundSet.LoadSynchronous() : nullptr;
	FString Level = FPackageName::GetShortName(InWorld.GetMapName());
	Level.RemoveFromStart(InWorld.StreamingLevelsPrefix);
	Wow::Json::Value City, Table;
	if (!Set || !ReadJson(Level + TEXT(".json"), City) || !ReadJson(TEXT("sounds.json"), Table))
	{
		return;
	}
	// (Each match a little otherwise.)
	std::string Error;
	const uint64 Seed = FPlatformTime::Cycles64();
	if (!Scene.Load(Table, City, Seed, &Error))
	{
		UE_LOG(LogTemp, Error, TEXT("Wow ambience: %s: %s"), *Level, UTF8_TO_TCHAR(Error.c_str()));
		return;
	}
	bPaved = !City.Has("paved") || City["paved"].Truth();
	UE_LOG(LogTemp, Log, TEXT("Wow ambience: %s, %d sounds"), *Level, static_cast<int32>(Scene.Sounds().size()));
}

void UWowAmbienceSubsystem::Bang(const FVector& Where, double WithinMetres)
{
	Scene.Bang(WowConvert::ToRules(Where), WithinMetres);
}

void UWowAmbienceSubsystem::AddPlace(FName Kind, FVector Where)
{
	Wow::Ambience::Place P;
	P.At = WowConvert::ToRules(Where);
	Scene.Add(TCHAR_TO_UTF8(*Kind.ToString()), P);
}

int32 UWowAmbienceSubsystem::Take()
{
	for (int32 I = 0; I < Pool.Num(); ++I)
	{
		if (!Busy[I] && Pool[I])
		{
			Busy[I] = true;
			return I;
		}
	}
	UWorld* World = GetWorld();
	if (Pool.Num() >= PoolMost || !World)
	{
		return INDEX_NONE;
	}
	UAudioComponent* C = NewObject<UAudioComponent>(World->GetWorldSettings());
	C->bAutoActivate = false;
	C->bAutoDestroy = false;
	C->bStopWhenOwnerDestroyed = true;
	C->bIsUISound = false;
	C->bOverrideAttenuation = true;
	FSoundAttenuationSettings A;
	// The rules know the distance; the engine is asked for the side it comes from and what stands between.
	A.bAttenuate = false;
	A.bSpatialize = true;
	A.bAttenuateWithLPF = false;
	A.NonSpatializedRadiusStart = 260.f;
	A.NonSpatializedRadiusEnd = 60.f;
	A.bEnableOcclusion = true;
	A.OcclusionTraceChannel = ECC_Visibility;
	A.OcclusionLowPassFilterFrequency = 1500.f;
	A.OcclusionVolumeAttenuation = 0.6f;
	A.OcclusionInterpolationTime = 0.5f;
	C->AttenuationOverrides = A;
	C->SetLowPassFilterEnabled(true);
	C->RegisterComponentWithWorld(World);
	Pool.Add(C);
	Busy.Add(true);
	return Pool.Num() - 1;
}

void UWowAmbienceSubsystem::Give(int32 Slot)
{
	if (Pool.IsValidIndex(Slot))
	{
		if (Pool[Slot])
		{
			Pool[Slot]->Stop();
		}
		Busy[Slot] = false;
	}
}

void UWowAmbienceSubsystem::Hold(int32 Slot, float Db, float Gain, double Metres, bool bFlat) const
{
	UAudioComponent* C = Pool.IsValidIndex(Slot) ? Pool[Slot] : nullptr;
	if (!C)
	{
		return;
	}
	C->SetVolumeMultiplier(FMath::Max(0.0001f, Gain * static_cast<float>(FMath::Pow(10.0, (Db + CityDb) / 20.0))));
	C->SetLowPassFilterFrequency(TopLeft(Metres, Now.Enclosure, bFlat));
}

bool UWowAmbienceSubsystem::Start(FPlaying& P, USoundBase* Sound, const FVector& At, float Pitch)
{
	P.Slot = Take();
	UAudioComponent* C = Pool.IsValidIndex(P.Slot) ? Pool[P.Slot] : nullptr;
	if (!C)
	{
		return false;
	}
	C->SetSound(Sound);
	C->bAllowSpatialization = !P.bFlat;
	C->AttenuationOverrides.bEnableOcclusion = !P.bFlat && P.Distance < 90.0;
	C->SetWorldLocation(At);
	C->SetPitchMultiplier(Pitch);
	Hold(P.Slot, P.Db, P.Gain, P.Distance, P.bFlat);
	// (A loop from anywhere in it: two of a kind are never in step.)
	const float Long = Sound->GetDuration();
	C->Play(P.bLoop && Long > 1.f && Long < 1000.f ? FMath::FRandRange(0.f, Long * 0.9f) : 0.f);
	return true;
}

void UWowAmbienceSubsystem::SeeAir(float DeltaTime)
{
	UWorld* World = GetWorld();
	const UWowSoundSubsystem* Sounds = World->GetSubsystem<UWowSoundSubsystem>();
	Now.Enclosure = Sounds ? Sounds->Enclosed() : 0.0;
	CityDb = Sounds ? Sounds->CityDb() : 0.0;
	AirLeft -= DeltaTime;
	if (bHeld || AirLeft > 0.0)
	{
		return;
	}
	AirLeft = LookAtAir;
	static const Wow::Balance Defaults;
	const APlayerController* PC = World->GetFirstPlayerController();
	const AWowCharacter* Me = PC ? Cast<AWowCharacter>(PC->GetPawn()) : nullptr;
	const Wow::Balance& B = Me ? Me->Rules() : Defaults;
	const AWowGameState* GS = World->GetGameState<AWowGameState>();
	const double Hour = GS ? GS->HourNow(B) : -1.0;
	// (A map that keeps its own light keeps a late afternoon's.)
	Now.Hour = Hour < 0.0 ? 16.8 : Hour;
	const Wow::Vec2 Wind = AWowGameState::WindIn(World, B);
	Now.Wind = FMath::Sqrt(Wind.X * Wind.X + Wind.Y * Wind.Y);
	const Wow::Weather::Sky Sky = AWowGameState::SkyIn(World, B);
	Now.Rain = Sky.Rain;
	Now.Dust = Sky.Dust;
	const bool bWorse = (Sky.Next == Wow::Weather::Kind::Storm || Sky.Next == Wow::Weather::Kind::Rain) && Sky.Now != Sky.Next && Sky.Now != Wow::Weather::Kind::Storm;
	Now.Coming = Wow::Ambience::StormComing(bWorse, Sky.NextIn);
}

void UWowAmbienceSubsystem::Mover(int32 Id, FName Sound, FVector Where, float VolumeDb, float Pitch)
{
	UWorld* World = GetWorld();
	const APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
	if (!Set || !PC || !PC->PlayerCameraManager)
	{
		return;
	}
	const double Metres = FVector::Dist(PC->PlayerCameraManager->GetCameraLocation(), Where) / 100.0;
	FMoving* M = Moving.Find(Id);
	if (!M)
	{
		USoundBase* S = Metres < MoverReach * 0.95 ? Set->Find(Sound) : nullptr;
		if (!S)
		{
			return;
		}
		FPlaying P;
		P.bLoop = true;
		P.Distance = Metres;
		if (!Start(P, S, Where, Pitch))
		{
			return;
		}
		M = &Moving.Add(Id);
		M->Slot = P.Slot;
	}
	M->At = Where;
	M->Unseen = 0.0;
	M->Db = VolumeDb + static_cast<float>(Wow::Ambience::FallOff(Metres, MoverNear, MoverReach));
	if (Pool.IsValidIndex(M->Slot) && Pool[M->Slot])
	{
		Pool[M->Slot]->SetWorldLocation(Where);
		Pool[M->Slot]->SetPitchMultiplier(Pitch);
		Hold(M->Slot, M->Db, M->Gain, Metres, false);
	}
}

void UWowAmbienceSubsystem::Tick(float DeltaTime)
{
	UWorld* World = GetWorld();
	const APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
	if (!Set || !PC || !PC->PlayerCameraManager || World->GetNetMode() == NM_DedicatedServer || !World->GetGameState<AWowGameState>())
	{
		return;
	}
	SeeAir(DeltaTime);
	for (auto It = Moving.CreateIterator(); It; ++It)
	{
		FMoving& M = It->Value;
		M.Unseen += DeltaTime;
		M.Gain = FMath::Clamp(M.Gain + (M.Unseen > MoverForgotten ? -3.f : 2.f) * DeltaTime, 0.f, 1.f);
		if (M.Unseen > MoverForgotten && M.Gain <= 0.f)
		{
			Give(M.Slot);
			It.RemoveCurrent();
		}
	}
	if (!Scene.IsLoaded())
	{
		return;
	}
	const FVector Ear = PC->PlayerCameraManager->GetCameraLocation();
	Scene.Step(DeltaTime, WowConvert::ToRules(Ear), Now);
	for (FPlaying& P : Playing)
	{
		P.bGone = true;
	}
	for (const Wow::Ambience::Voice& V : Scene.Voices())
	{
		FPlaying* P = Playing.FindByPredicate([&V](const FPlaying& One) { return One.Id == V.Id; });
		const FVector At = WowConvert::ToUnreal(V.At);
		if (!P)
		{
			const Wow::Ambience::Sound& S = Scene.Sounds()[static_cast<std::size_t>(V.Sound)];
			const FString Key = S.Takes > 1 ? FString::Printf(TEXT("%s_%d"), UTF8_TO_TCHAR(S.Key.c_str()), V.Take + 1) : FString(UTF8_TO_TCHAR(S.Key.c_str()));
			USoundBase* Sound = Set->Find(FName(*Key));
			FPlaying New;
			New.Id = V.Id;
			New.bLoop = V.bLoop;
			New.bFlat = V.bFlat;
			New.Db = static_cast<float>(V.Db);
			New.Distance = V.Distance;
			New.Gain = V.bLoop ? 0.f : 1.f;
			if (!Sound)
			{
				if (!Missing.Contains(Key))
				{
					Missing.Add(Key);
					UE_LOG(LogTemp, Warning, TEXT("Wow ambience: no recording \"%s\" in the sound set (Tools/import_ambience.py)"), *Key);
				}
			}
			else
			{
				Start(New, Sound, At, static_cast<float>(V.Pitch));
			}
			// (Without a component it is still counted as sounding: it is not tried again every frame.)
			P = &Playing.Add_GetRef(New);
		}
		P->bGone = false;
		P->Db = static_cast<float>(V.Db);
		P->Distance = V.Distance;
		if (Pool.IsValidIndex(P->Slot) && Pool[P->Slot] && !P->bFlat)
		{
			Pool[P->Slot]->SetWorldLocation(At);
		}
	}
	for (int32 I = Playing.Num() - 1; I >= 0; --I)
	{
		FPlaying& P = Playing[I];
		// In over half a second (a loop), out over a fifth.
		P.Gain = FMath::Clamp(P.Gain + (P.bGone ? -5.f : 2.f) * DeltaTime, 0.f, 1.f);
		if (P.bGone && P.Gain <= 0.f)
		{
			Give(P.Slot);
			Playing.RemoveAtSwap(I);
			continue;
		}
		Hold(P.Slot, P.Db, P.Gain, P.Distance, P.bFlat);
	}
}

TArray<TPair<FString, float>> UWowAmbienceSubsystem::Sounding() const
{
	TArray<TPair<FString, float>> Out;
	for (const Wow::Ambience::Voice& V : Scene.Voices())
	{
		Out.Emplace(FString(UTF8_TO_TCHAR(Scene.Sounds()[static_cast<std::size_t>(V.Sound)].Id.c_str())), static_cast<float>(V.Db));
	}
	Out.Sort([](const TPair<FString, float>& A, const TPair<FString, float>& B) { return A.Value > B.Value; });
	return Out;
}

int32 UWowAmbienceSubsystem::Voices() const
{
	int32 N = 0;
	for (int32 I = 0; I < Pool.Num(); ++I)
	{
		N += Busy[I] && Pool[I] && Pool[I]->IsPlaying() ? 1 : 0;
	}
	return N;
}
