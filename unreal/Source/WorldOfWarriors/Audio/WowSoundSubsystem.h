// Sounds on a player's machine (never on a dedicated server): the rules' Wow::Sound decides which
// and when, this plays them from the sound set (UWowSoundSet).
// - Footsteps of every soldier, by stride, on the ground under them (its physical material's
//   surface: Config/DefaultEngine.ini names them as the rules do), tile under a roof.
// - Gunshots: our own close; others' close or far by distance, arriving after the flash at the
//   speed of sound; a crack where a bullet passed close by our ear.
// - Grenades: the blast (close or far, delayed the same way), the stun grenade's ring.
// Walls muffle through the attenuation's occlusion (the sound set's attenuations).
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowCombat.h"
#include "Rules/WowSound.h"
#include "Subsystems/WorldSubsystem.h"
#include "Tickable.h"

#include "WowSoundSubsystem.generated.h"

class AWowCharacter;
class UWowSoundSet;
class USoundAttenuation;

UCLASS()
class WORLDOFWARRIORS_API UWowSoundSubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void OnWorldBeginPlay(UWorld& InWorld) override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

	// The shots of one tick from `Shooter` (its muzzle `From`; each pellet's end in `Ends`): a bang
	// per shot fired (Ends / the weapon's pellets), and one crack for the pellet passing nearest.
	void Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, const Wow::WeaponData& Data);
	// A grenade going off (Wow::Throwables kind).
	void Burst(int32 Kind, const FVector& Where);
	// A short sound where something happened (an impact), heard near.
	void PlayNear(const FString& Key, const FVector& At, double VolumeDb);
	// The held weapon's handling, heard by its holder only (Wow::Sound::Handling).
	void Handling(const std::vector<Wow::Sound::Cue>& Cues);

	// How a near sound fades with distance (the sound set's; null when none is set): a person's
	// spoken line uses it too.
	USoundAttenuation* NearFade() const;

	// Times each key was played (diagnostics, tests).
	const TMap<FName, int32>& Played() const { return Counts; }

private:
	void Play(const FString& Key, const FVector& At, double VolumeDb, float Pitch, bool bLoud, double DelaySeconds = 0.0);
	void Play2D(const FString& Key, double VolumeDb, float Pitch);
	bool Listener(FVector& Ear) const;
	Wow::Sound::Ground GroundUnder(const AWowCharacter* C) const;
	int32 NextTake() { return static_cast<int32>(Rng.Next() & 0x7fffffff); }
	// The wind's loop round the listener (scenes/range/ambience.gd): louder in a gale and a storm,
	// muffled under a roof and inside walls (looked at four times a second).
	void StepWind(float DeltaTime, const FVector& Ear);

	UPROPERTY()
	TObjectPtr<UWowSoundSet> Set;

	struct FWalker
	{
		Wow::Sound::Strider Strider;
		Wow::Sound::Ground Under = Wow::Sound::Ground::Soft;
	};
	TMap<TWeakObjectPtr<const AWowCharacter>, FWalker> Striders;
	// Steps farther than this (metres) are not heard (the near attenuation's reach).
	static constexpr double HearSteps = 35.0;

	TMap<FName, int32> Counts;
	UPROPERTY()
	TObjectPtr<class UAudioComponent> WindLoop;
	double PlaceLeft = 0.0;
	double PlaceTarget = 0.0;
	double Enclosure = 0.0;
	Wow::Math::Random Rng{0x736f756e64ull};
};
