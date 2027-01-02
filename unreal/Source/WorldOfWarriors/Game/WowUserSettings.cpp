#include "Game/WowUserSettings.h"

#include "Engine/Engine.h"
#include "Framework/Application/SlateApplication.h"
#include "HAL/IConsoleManager.h"
#include "HAL/PlatformMemory.h"
#include "Internationalization/Culture.h"
#include "Internationalization/Internationalization.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Rendering/SlateRenderer.h"

const UWowUserSettings& UWowUserSettings::Get()
{
	const UWowUserSettings* S = GEngine ? Cast<UWowUserSettings>(GEngine->GetGameUserSettings()) : nullptr;
	return S ? *S : *GetDefault<UWowUserSettings>();
}

UWowUserSettings* UWowUserSettings::Mutable()
{
	return GEngine ? Cast<UWowUserSettings>(GEngine->GetGameUserSettings()) : nullptr;
}

void UWowUserSettings::SetToDefaults()
{
	Super::SetToDefaults();
	// (The engine's own part starts with a limit on battery and none else; the vertical sync off.)
	const UWowUserSettings* D = Cast<UWowUserSettings>(GetClass()->GetDefaultObject(false));
	if (!D || D == this)
	{
		return;
	}
	for (TFieldIterator<FProperty> It(UWowUserSettings::StaticClass(), EFieldIteratorFlags::ExcludeSuper); It; ++It)
	{
		// The lobby's choices are not settings: "back to default" leaves them.
		static const TSet<FName> Kept = {FName("PlayerName"), FName("Primary"), FName("SoldierFace"), FName("SoldierCloth"), FName("LastMode"),
			FName("LastMap"), FName("LastTime"), FName("LastSquad"), FName("LastBots"), FName("LastMission"), FName("Language"), FName("Fitted")};
		if (!Kept.Contains(It->GetFName()))
		{
			It->CopyCompleteValue_InContainer(this, D);
		}
	}
}

void UWowUserSettings::ApplyNonResolutionSettings()
{
	Super::ApplyNonResolutionSettings();
	ApplyGame();
}

FString UWowUserSettings::LanguageNow() const
{
	return FInternationalization::Get().GetCurrentLanguage()->GetTwoLetterISOLanguageName();
}

void UWowUserSettings::ApplyGame()
{
	if (IsRunningDedicatedServer() || !GEngine)
	{
		return;
	}
	GEngine->DisplayGamma = 2.2f * FMath::Clamp(Brightness, 0.6f, 1.6f);
	const auto Set = [](const TCHAR* Name, float V) {
		if (IConsoleVariable* C = IConsoleManager::Get().FindConsoleVariable(Name))
		{
			// (Over the project's own value, under the console's.)
			C->Set(V, ECVF_SetByCode);
		}
	};
	Set(TEXT("r.DefaultFeature.MotionBlur"), bMotionBlur ? 1.f : 0.f);
	Set(TEXT("wow.Blood"), bBlood ? 1.f : 0.f);
	// (Nanite's own fineness is not one of those a level's file may set.)
	const auto Follow = [](const TCHAR* Name, float V) {
		if (IConsoleVariable* C = IConsoleManager::Get().FindConsoleVariable(Name))
		{
			C->Set(V, ECVF_SetByGameSetting);
		}
	};
	static const float Edges[] = {3.f, 2.f, 1.3f, 1.f, 0.7f};
	Follow(TEXT("r.Nanite.MaxPixelsPerEdge"), Edges[FMath::Clamp(ScalabilityQuality.ViewDistanceQuality, 0, 4)]);
#if PLATFORM_ANDROID || PLATFORM_IOS
	// (A phone sold as 6 GB says about 5.5: under that the system ends a game that holds as many pictures as the levels ask.)
	if (FPlatformMemory::GetConstants().TotalPhysical < 5200ull * 1024 * 1024)
	{
		Follow(TEXT("r.Streaming.PoolSize"), 400.f);
	}
#endif
	// Holding the frame rate: the picture's own size shrinks and grows between half and what the player set.
	const float Fps = GetFrameRateLimit() > 0.f ? GetFrameRateLimit() : 60.f;
	const float Most = ScalabilityQuality.ResolutionQuality > 0.f ? ScalabilityQuality.ResolutionQuality : 100.f;
	Follow(TEXT("r.DynamicRes.OperationMode"), 1.f);
	Follow(TEXT("r.DynamicRes.FrameTimeBudget"), 1000.f / Fps);
	Follow(TEXT("r.DynamicRes.MinScreenPercentage"), FMath::Min(50.f, Most));
	Follow(TEXT("r.DynamicRes.MaxScreenPercentage"), Most);
	if (!GIsEditor && GEngine->GetDynamicResolutionUserSetting() != IsDynamicResolutionEnabled())
	{
		GEngine->SetDynamicResolutionUserSetting(IsDynamicResolutionEnabled());
	}
	if (SupportsHDRDisplayOutput() && IsHDREnabled() != bHdr)
	{
		EnableHDRDisplayOutput(bHdr);
	}
	// A culture on the command line (the picture tests) is kept.
	FString Asked;
	if (!GIsEditor && !FParse::Value(FCommandLine::Get(), TEXT("culture="), Asked) && !FParse::Value(FCommandLine::Get(), TEXT("language="), Asked))
	{
		const FString Want = Language == TEXT("en") ? TEXT("en") : TEXT("ar");
		if (LanguageNow() != Want)
		{
			FInternationalization::Get().SetCurrentLanguageAndLocale(Want);
		}
	}
	if (FSlateApplication::IsInitialized() && FSlateApplication::Get().GetRenderer())
	{
		const EColorVisionDeficiency Kinds[] = {EColorVisionDeficiency::NormalVision, EColorVisionDeficiency::Deuteranope, EColorVisionDeficiency::Protanope,
			EColorVisionDeficiency::Tritanope};
		const EColorVisionDeficiency Kind = Kinds[FMath::Clamp(static_cast<int32>(ColourSight), 0, 3)];
		FSlateApplication::Get().GetRenderer()->SetColorVisionDeficiencyType(Kind, Kind == EColorVisionDeficiency::NormalVision ? 0 : FMath::RoundToInt(ColourStrength * 10.f),
			true, false);
	}
}

void UWowUserSettings::Changed(bool bSave)
{
	ApplyGame();
	OnChanged.Broadcast();
	if (bSave)
	{
		SaveSettings();
	}
}

FLinearColor UWowUserSettings::CrosshairTint(int32 Index)
{
	static const FColor Tints[CrosshairTints] = {FColor(255, 255, 255), FColor(120, 255, 140), FColor(255, 210, 90), FColor(110, 230, 255), FColor(255, 90, 80),
		FColor(255, 120, 235)};
	return FLinearColor::FromSRGBColor(Tints[FMath::Clamp(Index, 0, CrosshairTints - 1)]);
}

FLinearColor UWowUserSettings::Friend()
{
	return FLinearColor::FromSRGBColor(FColor(0x5a, 0xa0, 0xd8));
}

FLinearColor UWowUserSettings::Foe()
{
	// Blue against a dull red is lost to some eyes: a bright orange there (blue and orange stay apart in
	// every common kind of colour blindness), a strong red for those who confuse blue.
	switch (Get().ColourSight)
	{
	case EWowColourSight::Deuteranopia:
	case EWowColourSight::Protanopia:
		return FLinearColor::FromSRGBColor(FColor(0xff, 0x9d, 0x2e));
	case EWowColourSight::Tritanopia:
		return FLinearColor::FromSRGBColor(FColor(0xff, 0x4a, 0x4a));
	default:
		return FLinearColor::FromSRGBColor(FColor(0xd0, 0x61, 0x4b));
	}
}

FLinearColor UWowUserSettings::Mate()
{
	return FLinearColor::FromSRGBColor(FColor(0xe8, 0xb8, 0x4a));
}

TArray<FString>& UWowUserSettings::Faces()
{
	static TArray<FString> All;
	return All;
}

TArray<FString>& UWowUserSettings::Cloths()
{
	static TArray<FString> All;
	return All;
}
