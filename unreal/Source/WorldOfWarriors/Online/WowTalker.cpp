#include "Online/WowTalker.h"

#include "AudioCaptureCore.h"
#include "Engine/World.h"
#include "GameFramework/WorldSettings.h"
#include "Misc/CommandLine.h"
#include "Misc/FileHelper.h"
#include "Misc/Parse.h"
#include "Online/WowTogether.h"
#include "WorldOfWarriors.h"

// ---- What is heard -------------------------------------------------------------------------------

UWowTalkSound::UWowTalkSound(const FObjectInitializer& ObjectInitializer)
	: Super(ObjectInitializer)
{
	NumChannels = 1;
	bAutoActivate = false;
	bAllowSpatialization = false;
	bIsUISound = true;
}

bool UWowTalkSound::Init(int32& SampleRate)
{
	SpeakersRate = SampleRate;
	return true;
}

void UWowTalkSound::Add(int32 Who, uint8 Number, const TArray<uint8>& Sound)
{
	FScopeLock Held(&Lock);
	TUniquePtr<FVoice>& V = Voices.FindOrAdd(Who);
	if (!V)
	{
		V = MakeUnique<FVoice>();
	}
	V->Words.Add(Number, Sound.GetData(), static_cast<std::size_t>(Sound.Num()));
}

float UWowTalkSound::Loudness(int32 Who) const
{
	FScopeLock Held(&Lock);
	const TUniquePtr<FVoice>* V = Voices.Find(Who);
	return V && (*V)->Words.IsSpeaking() ? (*V)->Words.Loudness() : 0.f;
}

TArray<int32> UWowTalkSound::Speakers() const
{
	FScopeLock Held(&Lock);
	TArray<int32> Out;
	Voices.GetKeys(Out);
	return Out;
}

void UWowTalkSound::Pull(int32 Who, int32 Count, TArray<float>& Out)
{
	FScopeLock Held(&Lock);
	if (const TUniquePtr<FVoice>* V = Voices.Find(Who))
	{
		for (int32 I = 0; I < Count; ++I)
		{
			Out.Add((*V)->Words.Next());
		}
	}
}

int32 UWowTalkSound::OnGenerateAudio(float* OutAudio, int32 NumSamples)
{
	FMemory::Memzero(OutAudio, static_cast<SIZE_T>(NumSamples) * sizeof(float));
	FScopeLock Held(&Lock);
	TArray<float, TInlineAllocator<2048>> One;
	One.SetNumUninitialized(NumSamples);
	for (const TPair<int32, TUniquePtr<FVoice>>& V : Voices)
	{
		if (!V.Value->Words.IsSpeaking())
		{
			continue;
		}
		V.Value->Rate.Fill(One.GetData(), static_cast<std::size_t>(NumSamples), SpeakersRate, [&V]() { return V.Value->Words.Next(); });
		for (int32 I = 0; I < NumSamples; ++I)
		{
			OutAudio[I] = FMath::Clamp(OutAudio[I] + One[I], -1.f, 1.f);
		}
	}
	return NumSamples;
}

// ---- What is said --------------------------------------------------------------------------------

UWowTalker::~UWowTalker() { Close(); }

void UWowTalker::Close()
{
	if (Microphone)
	{
		Microphone->AbortStream();
		Microphone.Reset();
	}
	bHeld = false;
}

bool UWowTalker::OpenMicrophone()
{
#if !UE_BUILD_SHIPPING
	FString From;
	if (File.IsEmpty() && FParse::Value(FCommandLine::Get(), TEXT("WowTalkFrom="), From))
	{
		TArray<uint8> Bytes;
		FFileHelper::LoadFileToArray(Bytes, *From);
		// (A plain WAV: one channel, 16 bits; its rate at byte 24, its samples after "data".)
		for (int32 I = 12; I + 8 < Bytes.Num();)
		{
			const int32 Size = static_cast<int32>(*reinterpret_cast<const uint32*>(&Bytes[I + 4]));
			if (FMemory::Memcmp(&Bytes[I], "data", 4) == 0)
			{
				const int16* S = reinterpret_cast<const int16*>(&Bytes[I + 8]);
				for (int32 K = 0; K < FMath::Min(Size, Bytes.Num() - I - 8) / 2; ++K)
				{
					File.Add(S[K] / 32768.f);
				}
				break;
			}
			I += 8 + Size + (Size & 1);
		}
		FileRate = Bytes.Num() > 28 ? *reinterpret_cast<const uint32*>(&Bytes[24]) : 0.0;
	}
#endif
	if (!File.IsEmpty())
	{
		return true;
	}
	if (Microphone)
	{
		return true;
	}
	if (bNoMicrophone)
	{
		return false;
	}
	Microphone = MakeUnique<Audio::FAudioCapture>();
	Audio::FAudioCaptureDeviceParams Params;
	const bool bOpen = Microphone->OpenAudioCaptureStream(Params, [this](const void* In, int32 Frames, int32 Channels, int32 Rate, double, bool) {
		Give(static_cast<const float*>(In), Frames, Channels, Rate);  // (its own thread; Close ends it first)
	}, 1024);
	if (!bOpen)
	{
		UE_LOG(LogWow, Log, TEXT("Online: no microphone to talk with"));
		Microphone.Reset();
		bNoMicrophone = true;
	}
	return bOpen;
}

void UWowTalker::Give(const float* Samples, int32 Frames, int32 Channels, double Rate)
{
	FScopeLock Held(&Lock);
	if (Said.size() < static_cast<std::size_t>(Wow::Talk::Rate))  // (a second at most: the game stood still)
	{
		Slower.Add(Samples, static_cast<std::size_t>(Frames), Channels, Rate, Said);
	}
}

void UWowTalker::Start(Wow::Talk::Channel To)
{
	Speaking = To;
	if (bHeld)
	{
		return;
	}
	if (!OpenMicrophone())
	{
		return;
	}
	{
		FScopeLock Held(&Lock);
		Said.clear();
	}
	bHeld = true;
	TrialAt = FPlatformTime::Seconds();
	if (Microphone)
	{
		Microphone->StartStream();
	}
}

void UWowTalker::Stop()
{
	if (bHeld && Microphone)
	{
		Microphone->StopStream();
	}
	bHeld = false;
	MineLoud = 0.f;
}

void UWowTalker::Step(UWorld* World)
{
	const double Now = FPlatformTime::Seconds();
	UWowLink* Link = UWowLink::Mine(World);
	if (World && World->HasBegunPlay() && SoundIn.Get() != World && World->GetNetMode() != NM_Standalone)
	{
		SoundIn = World;
		Sound = NewObject<UWowTalkSound>(World->GetWorldSettings());
		Sound->RegisterComponentWithWorld(World);
		Sound->Start();
	}
	if (Sound && SoundIn.Get() == World)
	{
		Sound->SetVolumeMultiplier(Volume);
	}
	StepTrial(Now);
	if (!bHeld)
	{
		return;
	}
	if (!Link)
	{
		Stop();
		return;
	}
	std::vector<float> Out;
	{
		FScopeLock Held(&Lock);
		const std::size_t Whole = Said.size() / Wow::Talk::Frame * Wow::Talk::Frame;
		Out.assign(Said.begin(), Said.begin() + static_cast<std::ptrdiff_t>(Whole));
		Said.erase(Said.begin(), Said.begin() + static_cast<std::ptrdiff_t>(Whole));
	}
	for (std::size_t At = 0; At + Wow::Talk::Frame <= Out.size(); At += Wow::Talk::Frame)
	{
		const std::vector<float> One(Out.begin() + static_cast<std::ptrdiff_t>(At), Out.begin() + static_cast<std::ptrdiff_t>(At + Wow::Talk::Frame));
		float Peak = 0.f;
		for (const float S : One)
		{
			Peak = FMath::Max(Peak, FMath::Abs(S));
		}
		MineLoud = FMath::Max(Peak, MineLoud * 0.8f);
		const std::vector<std::uint8_t> Code = Wow::Talk::Encode(One);
		Link->ServerTalk(static_cast<uint8>(Speaking), Number++, TArray<uint8>(Code.data(), static_cast<int32>(Code.size())));
	}
}

void UWowTalker::Heard(int32 PlayerId, uint8 InNumber, const TArray<uint8>& InSound)
{
	if (Sound)
	{
		Sound->Add(PlayerId, InNumber, InSound);
	}
}

bool UWowTalker::IsTalking(int32 PlayerId, bool bMe) const
{
	return bMe ? bHeld && MineLoud > 0.02f : (Sound && Sound->Loudness(PlayerId) > 0.02f);
}

void UWowTalker::StepTrial(double Now)
{
#if !UE_BUILD_SHIPPING
	const double Dt = FMath::Min(Now - TrialAt, 0.5);
	if (bHeld && !File.IsEmpty() && FileRate > 0.0)
	{
		// The file goes by as fast as speech would.
		const int32 From = static_cast<int32>(FileAt * FileRate);
		FileAt += Dt;
		const int32 To = FMath::Min(static_cast<int32>(FileAt * FileRate), File.Num());
		if (To > From)
		{
			Give(&File[From], To - From, 1, FileRate);
		}
	}
	if (WriteTo.IsEmpty() && !FParse::Value(FCommandLine::Get(), TEXT("WowTalkTo="), WriteTo))
	{
		WriteTo = TEXT("-");
	}
	if (WriteTo != TEXT("-") && Sound)
	{
		for (const int32 Who : Sound->Speakers())
		{
			TArray<float> Got;
			Sound->Pull(Who, FMath::RoundToInt32(Dt * Wow::Talk::Rate), Got);
			TArray<int16>& All = Written.FindOrAdd(Who);
			for (const float S : Got)
			{
				All.Add(static_cast<int16>(FMath::Clamp(S, -1.f, 1.f) * 32767.f));
			}
			if (All.Num() / 8000 != (All.Num() - Got.Num()) / 8000)
			{
				TArray<uint8> Wav;
				const auto Put32 = [&Wav](uint32 V) { Wav.Append(reinterpret_cast<const uint8*>(&V), 4); };
				const auto Put16 = [&Wav](uint16 V) { Wav.Append(reinterpret_cast<const uint8*>(&V), 2); };
				const auto Tag = [&Wav](const char* T) { Wav.Append(reinterpret_cast<const uint8*>(T), 4); };
				const uint32 Size = static_cast<uint32>(All.Num()) * 2;
				Tag("RIFF"); Put32(36 + Size); Tag("WAVE"); Tag("fmt "); Put32(16); Put16(1); Put16(1);
				Put32(Wow::Talk::Rate); Put32(Wow::Talk::Rate * 2); Put16(2); Put16(16); Tag("data"); Put32(Size);
				Wav.Append(reinterpret_cast<const uint8*>(All.GetData()), All.Num() * 2);
				FFileHelper::SaveArrayToFile(Wav, *(WriteTo / FString::Printf(TEXT("%d.wav"), Who)));
			}
		}
	}
	TrialAt = Now;
#endif
}
