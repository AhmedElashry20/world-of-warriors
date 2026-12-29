// The life of the city round a player, on his own machine (never on a dedicated server): the rules'
// Wow::Ambience::Scene says what is heard now, where and how loud (from Content/Data/Ambience: the table of
// sounds and this level's places); this gives each voice an audio component from a small pool, moves it,
// fades it, and dulls what is far or behind walls. A level without its file has none of it.
// - Other parts of the game may add to it: AddPlace (a radio, a fire, a fountain they have put in the
//   street), Mover (a car they drive: called each frame with where it is).
// - Everything it plays has the sound class of the set (the settings page's "ambience").
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowAmbience.h"
#include "Subsystems/WorldSubsystem.h"
#include "Tickable.h"

#include "WowAmbienceSubsystem.generated.h"

class UAudioComponent;
class USoundBase;
class UWowSoundSet;

UCLASS()
class WORLDOFWARRIORS_API UWowAmbienceSubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void OnWorldBeginPlay(UWorld& InWorld) override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

	// A shot or a blast heard by those who live here (UWowSoundSubsystem tells it).
	void Bang(const FVector& Where, double WithinMetres);

	// One more place of a kind the table knows ("radio", "cafe", "fountain", "bakery", "generator" ...:
	// Tools/make_ambience_places.py names them), heard from the next moment on.
	UFUNCTION(BlueprintCallable, Category = "Wow")
	void AddPlace(FName Kind, FVector Where);

	// Something that moves and sounds as it goes (`Sound`: a loop of the sound set, "car_run_1" ...). Call it
	// every frame with the same `Id`; a third of a second without a call and it fades.
	UFUNCTION(BlueprintCallable, Category = "Wow")
	void Mover(int32 Id, FName Sound, FVector Where, float VolumeDb = -10.f, float Pitch = 1.f);

	// Whether this level's streets are paved: the ground underfoot where nothing else tells it.
	bool IsPaved() const { return bPaved; }
	bool IsLoaded() const { return Scene.IsLoaded(); }
	const Wow::Ambience::Scene& Life() const { return Scene; }

	// What sounds now: each sound's name and its level (dB on its recording), the loudest first (tests).
	TArray<TPair<FString, float>> Sounding() const;
	// Components playing at this moment.
	int32 Voices() const;
	// The hour, the wind and the rest as last seen; a test may hold them (HoldAir).
	const Wow::Ambience::Air& Air() const { return Now; }
	void HoldAir(const Wow::Ambience::Air& A) { Now = A; bHeld = true; }

private:
	struct FPlaying
	{
		int32 Slot = INDEX_NONE;     // in Pool
		int32 Id = 0;                // the rules' voice
		float Gain = 0.f;            // its own fade, 0 .. 1
		float Db = -80.f;
		bool bGone = false;          // fading out
		bool bLoop = false;
		bool bFlat = false;
		double Distance = 0.0;
		float Shut = 0.f;            // how much stands between it and the ear, 0 .. 1
		float ShutTo = 0.f;
		double LookLeft = 0.0;
	};
	struct FMoving
	{
		int32 Slot = INDEX_NONE;
		float Gain = 0.f;
		float Db = 0.f;
		double Unseen = 0.0;
		float Shut = 0.f;
		float ShutTo = 0.f;
		double LookLeft = 0.0;
	};
	// Whether a house stands between: what sounds at a shop's front or in its doorway is not behind it.
	float Walled(const FVector& Ear, const FVector& At) const;
	bool Start(FPlaying& P, USoundBase* Sound, const FVector& At, float Pitch);
	int32 Take();
	void Give(int32 Slot);
	void Hold(int32 Slot, float Db, float Gain, double Metres, bool bFlat, float Shut) const;
	void SeeAir(float DeltaTime);

	Wow::Ambience::Scene Scene;
	Wow::Ambience::Air Now;
	bool bHeld = false;
	bool bPaved = true;
	double AirLeft = 0.0;
	double CityDb = 0.0;       // pushed down by a fight (UWowSoundSubsystem::CityDb)

	UPROPERTY()
	UWowSoundSet* Set = nullptr;
	UPROPERTY()
	TArray<UAudioComponent*> Pool;
	TArray<bool> Busy;
	TArray<FPlaying> Playing;
	TMap<int32, FMoving> Moving;
	TSet<FString> Missing;     // (each told of once)
};
