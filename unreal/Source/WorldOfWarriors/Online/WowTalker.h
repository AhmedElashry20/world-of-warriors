// Talking to each other while a key is held (Rules/WowTalk.h: the sound's code, its order on arrival, who
// hears whom; the server passes it on: UWowTogether::Talk). The microphone is opened the first time the
// player holds the key, never before, and rests when the key is let go.
//   -WowTalkFrom=<file.wav> (16-bit): that sound instead of the microphone; -WowTalkTo=<folder>: what
//   each voice sounded like, written there as <player id>.wav (trials; not in a shipping build).
#pragma once

#include "Components/SynthComponent.h"
#include "CoreMinimal.h"
#include "Rules/WowTalk.h"
#include "UObject/Object.h"

#include "WowTalker.generated.h"

namespace Audio { class FAudioCapture; }

// The voices heard now, mixed into one sound.
UCLASS()
class UWowTalkSound : public USynthComponent
{
	GENERATED_BODY()

public:
	UWowTalkSound(const FObjectInitializer& ObjectInitializer);

	void Add(int32 Who, uint8 Number, const TArray<uint8>& Sound);
	float Loudness(int32 Who) const;
	// (Trials: a voice's next samples at Wow::Talk::Rate, instead of the speakers'.)
	void Pull(int32 Who, int32 Count, TArray<float>& Out);
	TArray<int32> Speakers() const;

protected:
	virtual bool Init(int32& SampleRate) override;
	virtual int32 OnGenerateAudio(float* OutAudio, int32 NumSamples) override;

private:
	struct FVoice
	{
		Wow::Talk::Ahead Words;
		Wow::Talk::Up Rate;
	};
	mutable FCriticalSection Lock;
	TMap<int32, TUniquePtr<FVoice>> Voices;
	double SpeakersRate = 48000.0;
};

UCLASS()
class WORLDOFWARRIORS_API UWowTalker : public UObject
{
	GENERATED_BODY()

public:
	virtual ~UWowTalker() override;

	// The key goes down and up.
	void Start(Wow::Talk::Channel To);
	void Stop();
	bool IsHeld() const { return bHeld; }
	Wow::Talk::Channel Channel() const { return Speaking; }
	// There is a microphone and the player let the game use it (true until it was tried).
	bool CanTalk() const { return !bNoMicrophone; }
	bool IsTalking(int32 PlayerId, bool bMe) const;
	float MyLoudness() const { return MineLoud; }
	// How loud the others are (the settings').
	void SetVolume(float V) { Volume = V; }

	// Every frame, from UWowOnline.
	void Step(UWorld* World);
	void Heard(int32 PlayerId, uint8 Number, const TArray<uint8>& Sound);
	void Close();

private:
	bool OpenMicrophone();
	void Give(const float* Samples, int32 Frames, int32 Channels, double Rate);
	void StepTrial(double Now);

	bool bHeld = false;
	bool bNoMicrophone = false;
	Wow::Talk::Channel Speaking = Wow::Talk::Channel::Team;
	TUniquePtr<Audio::FAudioCapture> Microphone;
	FCriticalSection Lock;
	Wow::Talk::Down Slower;
	std::vector<float> Said;   // at Wow::Talk::Rate, not sent yet
	uint8 Number = 0;
	float MineLoud = 0.f;
	float Volume = 1.f;

	UPROPERTY()
	TObjectPtr<UWowTalkSound> Sound = nullptr;
	TWeakObjectPtr<UWorld> SoundIn;

	// Trials.
	TArray<float> File;
	double FileRate = 0.0;
	double FileAt = 0.0;
	double TrialAt = 0.0;
	FString WriteTo;
	TMap<int32, TArray<int16>> Written;
};
