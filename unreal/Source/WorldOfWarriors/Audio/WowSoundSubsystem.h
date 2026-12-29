// Sounds on a player's machine (never on a dedicated server): the rules' Wow::Sound decides which
// and when, this plays them from the sound set (UWowSoundSet).
// - Footsteps of every soldier, by stride, on the ground under them (its physical material's
//   surface: Config/DefaultEngine.ini names them as the rules do), tile under a roof.
// - Gunshots: our own close, with the punch of the weapon's body; others' close or far by distance,
//   arriving after the flash at the speed of sound, their top taken by the air; a crack where a bullet
//   passed close by our ear, a hiss where it passed a little farther.
// - The place answers (Wow::Acoustics): rays round the ear tell a lane from a street, a square, a covered
//   souq, a room or open ground; each has its tail under every shot, the nearest walls throw it back by
//   themselves, and steps and hands ring in it (a reverb of the place).
// - Grenades: the blast (close or far, delayed the same way), its tail, the ears ringing near it.
// - The mix: shots and blasts are pressed together on their way out (so a fight stays readable), a limiter
//   ends it all (nothing clips), and loud things push the city down (UWowAmbienceSubsystem) for a moment.
// Walls muffle through the attenuation's occlusion.
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowAcoustics.h"
#include "Rules/WowCombat.h"
#include "Rules/WowSound.h"
#include "Subsystems/WorldSubsystem.h"
#include "Tickable.h"

#include "WowSoundSubsystem.generated.h"

class AWowCharacter;
class UWowSoundSet;
class USoundAttenuation;
class USoundBase;
class USoundConcurrency;
class USoundSubmix;
class USubmixEffectDynamicsProcessorPreset;
class USubmixEffectReverbPreset;

UCLASS()
class WORLDOFWARRIORS_API UWowSoundSubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void OnWorldBeginPlay(UWorld& InWorld) override;
	virtual void Deinitialize() override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

	// The shots of one tick from `Shooter` (its muzzle `From`; each pellet's end in `Ends`): a bang
	// per shot fired (Ends / the weapon's pellets), and one crack for the pellet passing nearest.
	// `bSuppressed`: a can on the muzzle (heard near only, the city hardly minds it).
	void Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, const Wow::WeaponData& Data,
		bool bSuppressed = false);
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

	// The place round the ear, how shut in it is (0 .. 1, smoothed), and how far a fight pushes the city
	// down now (dB).
	Wow::Acoustics::Place Place() const { return Here; }
	double Enclosed() const { return Enclosure; }
	double CityDb() const { return CityDuck.Db(); }

private:
	// How a sound is given out: near things fade as the set says (Near); a shot or a wall's slap has its
	// distance in its level already (Shot, Echo); one's own shots (Own), the place's tails (Tail), one's own
	// hands and the marks on the screen (Hand) have no direction.
	enum class EWay : uint8 { Near, Shot, Echo, Own, Tail, Hand, Count };
	struct FCue
	{
		USoundBase* Sound = nullptr;  // (the set keeps it)
		FVector At = FVector::ZeroVector;
		EWay Way = EWay::Near;
		float Volume = 1.f;
		float Pitch = 1.f;
		float Top = 20000.f;          // Hz: duller below this
		double Left = 0.0;            // seconds before it gets here
	};
	void Play(const FString& Key, EWay Way, const FVector& At, double VolumeDb, float Pitch, double DelaySeconds = 0.0, double Top = 20000.0);
	void Emit(const FCue& C);
	// The place's answer to a shot of this weight fired at `From`, `Distance` metres off.
	void Answer(const FString& ShotKey, Wow::Acoustics::Weight Weight, const FVector& From, const FVector& Ear, double Distance, bool bOwn,
		bool bSuppressed, double ShotDb, float Pitch);
	void Bang(const FVector& Where, double Distance, bool bOwn, bool bSuppressed);
	void SetUpMix();
	void LookRound(const FVector& Ear);
	bool Listener(FVector& Ear) const;
	Wow::Sound::Ground GroundUnder(const AWowCharacter* C) const;
	int32 NextTake() { return static_cast<int32>(Rng.Next() & 0x7fffffff); }
	// The wind's loop round the listener (scenes/range/ambience.gd): louder in a gale and a storm,
	// rising before one, muffled under a roof and inside walls.
	void StepWind(float DeltaTime);

	UPROPERTY()
	UWowSoundSet* Set = nullptr;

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
	class UAudioComponent* WindLoop = nullptr;
	double PlaceLeft = 0.0;
	double Enclosure = 0.0;
	Wow::Acoustics::Place Here = Wow::Acoustics::Place::Open;
	Wow::Acoustics::Look Walls;
	Wow::Acoustics::Duck CityDuck;
	TArray<FCue> Coming;          // on their way here
	double Clock = 0.0;
	double TailAt = -10.0;        // when a tail last began, and how loud
	double TailDb = -80.0;
	double EchoAt = -10.0;

	// The mix (made here, not assets: it is the same for every set).
	UPROPERTY()
	USoundSubmix* Fight = nullptr;
	UPROPERTY()
	USoundSubmix* Room = nullptr;
	UPROPERTY()
	USubmixEffectDynamicsProcessorPreset* Press = nullptr;
	UPROPERTY()
	USubmixEffectDynamicsProcessorPreset* Limit = nullptr;
	UPROPERTY()
	USubmixEffectReverbPreset* Reverb = nullptr;
	UPROPERTY()
	USoundAttenuation* NearHere = nullptr;
	UPROPERTY()
	USoundAttenuation* Placed = nullptr;
	UPROPERTY()
	TArray<USoundConcurrency*> Limits;    // by EWay
	Wow::Math::Random Rng{0x736f756e64ull};
};
