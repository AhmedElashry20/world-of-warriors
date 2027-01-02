#include "UI/WowFitting.h"

#include "DeviceProfiles/DeviceProfileManager.h"
#include "DynamicRHI.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/World.h"
#include "Game/WowMenuMode.h"
#include "Game/WowUserSettings.h"
#include "HAL/PlatformMemory.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "RHIStats.h"
#include "Rules/WowMachine.h"
#include "ShaderPipelineCache.h"

namespace
{
	constexpr double SettleSeconds = 1.4;
	constexpr double CountSeconds = 1.6;
	constexpr double QuietSeconds = 2.0;   // after the menu's city is up
	constexpr float MeasuredShare = 75.f;

	Wow::Machine::Facts About()
	{
		Wow::Machine::Facts F;
#if PLATFORM_MAC
		F.Is = Wow::Machine::Family::Mac;
#endif
		F.MemoryGb = static_cast<double>(FPlatformMemory::GetConstants().TotalPhysical) / (1024.0 * 1024.0 * 1024.0);
		FTextureMemoryStats Memory;
		RHIGetTextureMemoryStats(Memory);
		// (A Mac's GPU shares the machine's memory.)
		F.VideoGb = !PLATFORM_MAC && Memory.DedicatedVideoMemory > 0 ? static_cast<double>(Memory.DedicatedVideoMemory) / (1024.0 * 1024.0 * 1024.0) : 0.0;
		return F;
	}
}

bool FWowFitting::CanMeasure()
{
	return PLATFORM_DESKTOP && FApp::CanEverRender() && !IsRunningDedicatedServer() && !GIsEditor && UWowUserSettings::Mutable()
		&& (!FApp::IsUnattended() || FParse::Param(FCommandLine::Get(), TEXT("WowFit")));
}

void FWowFitting::ByPlan()
{
#if PLATFORM_ANDROID || PLATFORM_IOS
	UWowUserSettings* S = UWowUserSettings::Mutable();
	if (!S || S->Fitted != 0)
	{
		return;
	}
	const FString Profile = UDeviceProfileManager::Get().GetActiveDeviceProfileName();
	Wow::Machine::Facts F = About();
	F.Is = Wow::Machine::Family::Phone;
	F.GpuIndex = 0.0;
	// (The profile knows the phone's GPU, this its memory: the weaker of the two leads.)
	Wow::Machine::Tier Tier = Wow::Machine::ByProfile(TCHAR_TO_UTF8(*Profile));
	if (Tier == Wow::Machine::Tier::Count || Wow::Machine::Choose(F) == Wow::Machine::Tier::PhoneLow)
	{
		Tier = Wow::Machine::Choose(F);
	}
	const Wow::Machine::Plan& P = Wow::Machine::PlanOf(Tier);
	S->ScalabilityQuality.SetFromSingleQualityLevel(P.Quality);
	S->ScalabilityQuality.ResolutionQuality = static_cast<float>(P.Largest);
	S->SetFrameRateLimit(static_cast<float>(P.Fps));
	S->SetDynamicResolutionEnabled(true);
	S->Fitted = 1;
	UE_LOG(LogTemp, Display, TEXT("FITTED: %s, %.1f GB: %hs, level %d at %.0f%%, %d frames a second"), *Profile, F.MemoryGb, Wow::Machine::NameOf(Tier), P.Quality, P.Largest, P.Fps);
	S->ApplyNonResolutionSettings();
	S->Changed();
#endif
}

void FWowFitting::Begin()
{
	UWowUserSettings* S = UWowUserSettings::Mutable();
	if (IsOn() || !S || !CanMeasure())
	{
		return;
	}
	Before = S->ScalabilityQuality;
	bHeld = S->IsDynamicResolutionEnabled();
	S->ScalabilityQuality.SetFromSingleQualityLevel(Wow::Machine::FitLevel);
	S->ScalabilityQuality.ResolutionQuality = MeasuredShare;
	S->SetDynamicResolutionEnabled(false);
	S->ApplyNonResolutionSettings();
	Began = FPlatformTime::Seconds();
	Sum = SumGpu = 0.0;
	Counted = 0;
}

void FWowFitting::Step(UWorld* World, bool bQuiet)
{
	const double Now = FPlatformTime::Seconds();
	UWowUserSettings* S = UWowUserSettings::Mutable();
	if (!IsOn())
	{
		const bool bFirst = S && S->Fitted == 0 && bQuiet && World && World->HasBegunPlay() && World->GetAuthGameMode<AWowMenuGameMode>() && CanMeasure();
		Quiet = !bFirst ? 0.0 : (Quiet > 0.0 ? Quiet : Now);
		if (bFirst && Now - Quiet > QuietSeconds)
		{
			Begin();
		}
		return;
	}
	if (!bQuiet || !World)
	{
		End(false);
		return;
	}
	// (Pipelines still being made would be counted as the machine's slowness.)
	if (FShaderPipelineCache::NumPrecompilesRemaining() > 0 && Now - Began < 20.0)
	{
		Began = FMath::Max(Began, Now - SettleSeconds * 0.5);
		return;
	}
	if (Now - Began < SettleSeconds)
	{
		return;
	}
	Sum += FApp::GetDeltaTime() * 1000.0;
	SumGpu += FPlatformTime::ToMilliseconds(RHIGetGPUFrameCycles());
	++Counted;
	if (Now - Began > SettleSeconds + CountSeconds && Counted > 5)
	{
		End(true);
	}
}

void FWowFitting::End(bool bKeep)
{
	UWowUserSettings* S = UWowUserSettings::Mutable();
	Began = Quiet = 0.0;
	if (!S)
	{
		return;
	}
	S->ScalabilityQuality = Before;
	S->SetDynamicResolutionEnabled(bHeld);
	FVector2D View(1920.0, 1080.0);
	if (GEngine && GEngine->GameViewport)
	{
		GEngine->GameViewport->GetViewportSize(View);
	}
	if (bKeep && Counted > 0 && View.X > 0.0)
	{
		const double Frame = Sum / Counted, Gpu = SumGpu / Counted;
		// (The menu's lamps and its blur cost what a street with soldiers in it does: 16.6 ms beside 13 to 16.)
		// The GPU's own time where it is told (a limit or the screen's rhythm would hide it), never more than the frame's.
		const double Ms = (Gpu > 1.0 ? FMath::Min(Gpu, Frame) : Frame);
		const double Out = View.X * View.Y;
		const Wow::Machine::Facts F = About();
		const double Fps = S->GetFrameRateLimit() > 0.f ? S->GetFrameRateLimit() : 60.0;
		const Wow::Machine::Fitted Best = Wow::Machine::Fit(Ms, Out * FMath::Square(MeasuredShare / 100.0), Out, FMath::Min(Fps, 60.0), Wow::Machine::MostFor(F));
		S->ScalabilityQuality.SetFromSingleQualityLevel(Best.Quality);
		S->ScalabilityQuality.ResolutionQuality = static_cast<float>(Best.Share);
		S->SetDynamicResolutionEnabled(true);
		S->Fitted = 1;
		UE_LOG(LogTemp, Display, TEXT("FITTED: a frame %.1f ms, the GPU %.1f ms at %.0fx%.0f x %.0f%%, %.0f GB: level %d at %.0f%%"), Frame, Gpu, View.X, View.Y, MeasuredShare,
			F.MemoryGb, Best.Quality, Best.Share);
	}
	S->ApplyNonResolutionSettings();
	S->Changed();
}
