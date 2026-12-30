#include "Game/WowDiary.h"

#include "Engine/Engine.h"
#include "Engine/World.h"
#include "GenericPlatform/GenericPlatformDriver.h"
#include "HAL/FileManager.h"
#include "HAL/PlatformMemory.h"
#include "HAL/PlatformMisc.h"
#include "HAL/PlatformProcess.h"
#include "Internationalization/Culture.h"
#include "Internationalization/Internationalization.h"
#include "Misc/App.h"
#include "Misc/ConfigCacheIni.h"
#include "Misc/EngineVersion.h"
#include "Misc/FileHelper.h"
#include "Misc/PackageName.h"
#include "Misc/Paths.h"
#include "DynamicRHI.h"
#include "RHIGlobals.h"
#include "UObject/UObjectGlobals.h"

namespace
{
	const TCHAR* const Ended = TEXT("The game ended by itself.");
	constexpr int32 Kept = 10;
}

FString UWowDiary::Folder()
{
	return FPaths::ConvertRelativePathToFull(FPaths::ProjectLogDir());
}

void UWowDiary::OpenFolder()
{
#if PLATFORM_DESKTOP
	IFileManager::Get().MakeDirectory(*Folder(), true);
	FPlatformProcess::ExploreFolder(*Folder());
#endif
}

bool UWowDiary::ShouldCreateSubsystem(UObject* Outer) const
{
	// (A dedicated server has its own numbers and its keeper's log: Game/WowServerLink, backend/ops/supervisor.py.)
	return !IsRunningDedicatedServer() && !IsRunningCommandlet();
}

void UWowDiary::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	Began = MapBegan = FPlatformTime::Seconds();
	MapFrames = GFrameCounter;
	// The last ones, and whether the newest of them has its last line.
	TArray<FString> Old;
	IFileManager::Get().FindFiles(Old, *(Folder() / TEXT("diary-*.txt")), true, false);
	Old.Sort();
	FString Before;
	const bool bCut = Old.Num() > 0 && FFileHelper::LoadFileToString(Before, *(Folder() / Old.Last())) && !Before.Contains(Ended);
	for (int32 I = 0; I <= Old.Num() - Kept; ++I)
	{
		IFileManager::Get().Delete(*(Folder() / Old[I]), false, true, true);
	}
	Path = Folder() / FString::Printf(TEXT("diary-%s-%d.txt"), *FDateTime::UtcNow().ToString(TEXT("%Y%m%d-%H%M%S")), FPlatformProcess::GetCurrentProcessId() % 1000);
	FString Version, OsName, OsVersion;
	GConfig->GetString(TEXT("/Script/EngineSettings.GeneralProjectSettings"), TEXT("ProjectVersion"), Version, GGameIni);
	FPlatformMisc::GetOSVersions(OsName, OsVersion);
	Note(FString::Printf(TEXT("World of Warriors %s, %s, Unreal %s"), *Version, LexToString(FApp::GetBuildConfiguration()), *FEngineVersion::Current().ToString(EVersionComponent::Patch)));
	Note(FString::Printf(TEXT("%s %s, %s, %d cores, %d GB, picture by %s (%s)"), *OsName, *OsVersion, *FPlatformMisc::GetCPUBrand().TrimStartAndEnd(),
		FPlatformMisc::NumberOfCores(), FPlatformMemory::GetPhysicalGBRam(), *GRHIAdapterName, GDynamicRHI ? GDynamicRHI->GetName() : TEXT("none")));
	Note(FString::Printf(TEXT("Language %s"), *FInternationalization::Get().GetCurrentLanguage()->GetName()));
	if (bCut)
	{
		Note(FString::Printf(TEXT("The time before (%s) did not end by itself: it crashed, hung or was stopped."), *Old.Last()));
	}
	OnLeaving = FCoreUObjectDelegates::PreLoadMap.AddUObject(this, &UWowDiary::Leaving);
	OnEntered = FCoreUObjectDelegates::PostLoadMapWithWorld.AddUObject(this, &UWowDiary::Entered);
	if (GEngine)
	{
		OnFailed = GEngine->OnNetworkFailure().AddUObject(this, &UWowDiary::NetworkFailed);
	}
}

void UWowDiary::Deinitialize()
{
	FCoreUObjectDelegates::PreLoadMap.Remove(OnLeaving);
	FCoreUObjectDelegates::PostLoadMapWithWorld.Remove(OnEntered);
	if (GEngine)
	{
		GEngine->OnNetworkFailure().Remove(OnFailed);
	}
	MapDone();
	Note(Ended);
	Super::Deinitialize();
}

void UWowDiary::Note(const FString& What)
{
	// Opened and closed for each line: what was written is there whatever happens next.
	FFileHelper::SaveStringToFile(FString::Printf(TEXT("%8.1f  %s%s"), FPlatformTime::Seconds() - Began, *What, LINE_TERMINATOR), *Path,
		FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM, &IFileManager::Get(), FILEWRITE_Append);
}

void UWowDiary::MapDone()
{
	const double Lasted = FPlatformTime::Seconds() - MapBegan;
	if (!Map.IsEmpty() && Lasted > 1.0)
	{
		Note(FString::Printf(TEXT("Left %s after %.0f s, %.0f pictures a second on average"), *Map, Lasted, double(GFrameCounter - MapFrames) / Lasted));
	}
	Map.Reset();
}

void UWowDiary::Leaving(const FString& To)
{
	MapDone();
	LoadBegan = FPlatformTime::Seconds();
}

void UWowDiary::Entered(UWorld* World)
{
	if (!World || World->GetGameInstance() != GetGameInstance())
	{
		return;
	}
	Map = FPackageName::GetShortName(World->GetOutermost()->GetName());
	MapBegan = FPlatformTime::Seconds();
	MapFrames = GFrameCounter;
	Note(FString::Printf(TEXT("In %s (%s), loaded in %.1f s"), *Map, World->GetNetMode() == NM_Client ? TEXT("online") : TEXT("on this device"),
		LoadBegan > 0.0 ? MapBegan - LoadBegan : 0.0));
}

void UWowDiary::NetworkFailed(UWorld* World, UNetDriver* Driver, ENetworkFailure::Type Kind, const FString& Why)
{
	// (Our own reasons are the string table's keys; the engine's may have an address in them.)
	const bool bOurs = Why.StartsWith(TEXT("online.")) || Why.StartsWith(TEXT("kick."));
	Note(FString::Printf(TEXT("The connection ended: %s%s%s"), ENetworkFailure::ToString(Kind), bOurs ? TEXT(", ") : TEXT(""), bOurs ? *Why.Left(64) : TEXT("")));
}
