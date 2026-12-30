#include "Game/WowServerLink.h"

#include "Dom/JsonObject.h"
#include "Engine/GameInstance.h"
#include "Engine/NetDriver.h"
#include "Engine/World.h"
#include "Game/WowBackendSubsystem.h"
#include "Game/WowGameState.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/GameSession.h"
#include "GameFramework/PlayerController.h"
#include "HAL/FileManager.h"
#include "HAL/PlatformMemory.h"
#include "HAL/PlatformMisc.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Misc/ConfigCacheIni.h"
#include "Misc/FileHelper.h"
#include "Misc/Guid.h"
#include "Misc/Parse.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"
#include "Serialization/JsonWriter.h"
#include "WorldOfWarriors.h"

namespace
{
	constexpr double BeatEvery = 5.0;
	// A ticket taken waits this long for its player to finish loading the map.
	constexpr double BoardWithin = 600.0;
	// What was earned is given this long to reach the backend before the process ends (what does not is
	// kept in the outbox's file and sent by the next process of the same instance).
	constexpr double CloseMost = 20.0;

	FText Kick(const TCHAR* Key)
	{
		return FText::FromStringTable(FName(TEXT("WowStrings")), Key);
	}
}

bool UWowServerLink::ShouldCreateSubsystem(UObject* Outer) const
{
	return IsRunningDedicatedServer() && Super::ShouldCreateSubsystem(Outer);
}

UWowServerLink* UWowServerLink::Of(const UObject* Where)
{
	const UWorld* World = Where ? Where->GetWorld() : nullptr;
	return World && World->GetGameInstance() ? World->GetGameInstance()->GetSubsystem<UWowServerLink>() : nullptr;
}

FString UWowServerLink::Version()
{
	FString V;
	GConfig->GetString(TEXT("/Script/EngineSettings.GeneralProjectSettings"), TEXT("ProjectVersion"), V, GGameIni);
	return V.IsEmpty() ? FString(TEXT("0")) : V;
}

void UWowServerLink::Initialize(FSubsystemCollectionBase& Collection)
{
	Collection.InitializeDependency<UWowBackendSubsystem>();
	Super::Initialize(Collection);
	const TCHAR* Line = FCommandLine::Get();
	FParse::Value(Line, TEXT("Port="), Port);
	FParse::Value(Line, TEXT("WowMatch="), Match);
	FParse::Value(Line, TEXT("WowMode="), Mode);
	FParse::Value(Line, TEXT("WowSize="), Size);
	if (!FParse::Value(Line, TEXT("WowServer="), Name))
	{
		// (A name of its own each time it starts: the backend must not take a new process for the last one.)
		Name = FString::Printf(TEXT("srv-%d-%s"), Port, *FGuid::NewGuid().ToString(EGuidFormats::Digits).Left(8).ToLower());
	}
	Address = FPlatformMisc::GetEnvironmentVariable(TEXT("WOW_PUBLIC_ADDRESS"));
	Region = FPlatformMisc::GetEnvironmentVariable(TEXT("WOW_REGION"));
	if (Region.IsEmpty())
	{
		Region = TEXT("local");
	}
	FString Folder;
	if (!FParse::Value(Line, TEXT("WowServerDir="), Folder))
	{
		Folder = FPaths::ProjectSavedDir() / TEXT("Server");
	}
	FString Instance;
	if (!FParse::Value(Line, TEXT("WowInstance="), Instance))
	{
		Instance = FString::FromInt(Port);
	}
	File = Folder / FPaths::MakeValidFileName(Instance, TEXT('_')) + TEXT(".json");
	IFileManager::Get().Delete(*(File + TEXT(".drain")), false, true, true);
	bTickets = !Address.IsEmpty() && Backend() && Backend()->IsEnabled();
	Life = Wow::Servers::ServerLife(!Match.IsEmpty());
	Started = LastMeasure = LastTick = FPlatformTime::Seconds();
	NextLine = Started + 60.0;
	UE_LOG(LogWow, Log, TEXT("Server %s, version %s, region %s: %s"), *Name, *Version(), *Region,
		bTickets ? TEXT("players come with a ticket") : TEXT("no backend or no WOW_PUBLIC_ADDRESS: anyone may come"));
	TickHandle = FWowTicker::GetCoreTicker().AddTicker(FTickerDelegate::CreateUObject(this, &UWowServerLink::Tick), 0.f);
}

void UWowServerLink::Deinitialize()
{
	if (TickHandle.IsValid())
	{
		FWowTicker::GetCoreTicker().RemoveTicker(TickHandle);
	}
	Super::Deinitialize();
}

UWowBackendSubsystem* UWowServerLink::Backend() const
{
	return GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
}

int32 UWowServerLink::Players() const
{
	const UWorld* World = GetWorld();
	AGameModeBase* GM = World ? World->GetAuthGameMode() : nullptr;
	return GM ? GM->GetNumPlayers() : 0;
}

int32 UWowServerLink::Bots() const
{
	const UWorld* World = GetWorld();
	const AGameStateBase* GS = World ? World->GetGameState() : nullptr;
	int32 N = 0;
	for (const TObjectPtr<APlayerState>& PS : GS ? GS->PlayerArray : TArray<TObjectPtr<APlayerState>>())
	{
		const AWowPlayerState* W = Cast<AWowPlayerState>(PS);
		N += W && W->MatchId < 0;
	}
	return N;
}

void UWowServerLink::Redeem(const FString& Ticket, FWowTicketTaken Done)
{
	UWowBackendSubsystem* B = Backend();
	if (!bTickets || !B || Ticket.IsEmpty() || Ticket.Len() > 1024 || Life.Now() == Wow::Servers::Stand::End)
	{
		Done.ExecuteIfBound(TEXT("online.err_ticket"), FWowPassenger());
		return;
	}
	const TSharedRef<FJsonObject> Body = MakeShared<FJsonObject>();
	Body->SetStringField(TEXT("server"), Name);
	Body->SetStringField(TEXT("ticket"), Ticket);
	B->Ask(TEXT("POST"), TEXT("/match/tickets/redeem"), Body, FWowAnswered::CreateWeakLambda(this, [this, Ticket, Done](int32 Code, const TSharedPtr<FJsonObject>& A) {
		FWowPassenger P;
		if (Code == 200 && A.IsValid() && A->TryGetStringField(TEXT("player"), P.Player) && A->TryGetStringField(TEXT("character"), P.Character)
			&& UWowBackendSubsystem::IsCharacterId(P.Character))
		{
			A->TryGetStringField(TEXT("name"), P.Name);
			A->TryGetStringField(TEXT("squad"), P.Squad);
			A->TryGetStringField(TEXT("room"), P.Room);
			A->TryGetStringField(TEXT("control"), P.Control);
			A->TryGetStringField(TEXT("age"), P.Age);
			FAboard& W = Waiting.Add(Ticket);
			W.Who = P;
			W.At = FPlatformTime::Seconds();
			Done.ExecuteIfBound(FString(), P);
			return;
		}
		FString Error;
		if (!A.IsValid() || !A->TryGetStringField(TEXT("error"), Error) || !Error.StartsWith(TEXT("online.")))
		{
			Error = TEXT("online.err_service");
			UE_LOG(LogWow, Warning, TEXT("Server: a ticket could not be asked about (%d)"), Code);
		}
		Done.ExecuteIfBound(Error, FWowPassenger());
	}));
}

TOptional<FWowPassenger> UWowServerLink::Board(const FString& Ticket, APlayerController* Who)
{
	FAboard Seat;
	if (Ticket.IsEmpty() || !Waiting.RemoveAndCopyValue(Ticket, Seat))
	{
		return TOptional<FWowPassenger>();
	}
	Seat.Controller = Who;
	Aboard.Add(Seat.Who.Player, Seat);
	return Seat.Who;
}

const FWowPassenger* UWowServerLink::PassengerOf(const AController* Who) const
{
	for (const TPair<FString, FAboard>& A : Aboard)
	{
		if (Who && A.Value.Controller.Get() == Who)
		{
			return &A.Value.Who;
		}
	}
	return nullptr;
}

void UWowServerLink::SawControl(const AController* Who, const FString& Control)
{
	const FWowPassenger* P = PassengerOf(Who);
	if (P && P->Control != Control)
	{
		Seen.Add(P->Player, Control);
	}
}

bool UWowServerLink::Tick(float /*DeltaSeconds*/)
{
	// The frame's own work: its length less what it waited for the next one.
	const double Now = FPlatformTime::Seconds();
	const double Work = FMath::Max(0.0, (FApp::GetCurrentTime() - FApp::GetLastTime()) - FApp::GetIdleTime()) * 1000.0;
	const double Dt = Now - LastTick;
	LastTick = Now;
	const UWorld* World = GetWorld();
	if (!World || !World->GetAuthGameMode() || !World->HasBegunPlay())
	{
		return true;  // still loading: the backend hears of it when there is somewhere to come to
	}
	if (NextBeat > 0.0)  // (the map's own loading, before the first word, is no tick of a match)
	{
		Meter.Add(Work);
		Minute.Add(Work);
	}
	if (bEnding)
	{
		const UWowBackendSubsystem* B = Backend();
		if (Now >= Closing && (!B || B->PendingCount() == 0 || Now >= Closing + CloseMost))
		{
			FPlatformMisc::RequestExit(false);
		}
		return true;
	}
	const Wow::Servers::Stand Was = Life.Now();
	const Wow::Servers::Stand Is = Life.Tick(Dt, Players(), bDrain, bMatchOver);
	bMatchOver = false;
	if (Is != Was && Is == Wow::Servers::Stand::Draining)
	{
		UE_LOG(LogWow, Log, TEXT("Server: draining (%d players finish their match)"), Players());
	}
	if (Is == Wow::Servers::Stand::End)
	{
		EndNow(bDrain ? TEXT("drained") : TEXT("its match is over"));
		return true;
	}
	if (Now >= NextBeat)
	{
		NextBeat = Now + BeatEvery;
		Measure();
		Beat();
	}
	return true;
}

void UWowServerLink::Beat()
{
	const double Now = FPlatformTime::Seconds();
	for (auto It = Waiting.CreateIterator(); It; ++It)
	{
		if (Now - It.Value().At > BoardWithin)
		{
			It.RemoveCurrent();
		}
	}
	for (auto It = Aboard.CreateIterator(); It; ++It)
	{
		if (!It.Value().Controller.IsValid())
		{
			It.RemoveCurrent();
		}
	}
	bDrain = bDrain || IFileManager::Get().FileExists(*(File + TEXT(".drain")));
	UWowBackendSubsystem* B = Backend();
	const UWorld* World = GetWorld();
	const AGameModeBase* GM = World ? World->GetAuthGameMode() : nullptr;
	if (!bTickets || !B || !GM)
	{
		return;
	}
	const TSharedRef<FJsonObject> S = MakeShared<FJsonObject>();
	S->SetStringField(TEXT("server"), Name);
	S->SetStringField(TEXT("address"), Address);
	S->SetNumberField(TEXT("port"), Port);
	S->SetStringField(TEXT("region"), Region);
	S->SetStringField(TEXT("version"), Version());
	S->SetStringField(TEXT("map"), UGameplayStatics::GetCurrentLevelName(this, true));
	S->SetStringField(TEXT("mode"), Mode.IsEmpty() ? UGameplayStatics::ParseOption(GM->OptionsString, TEXT("game")) : Mode);
	S->SetStringField(TEXT("state"), Life.Now() == Wow::Servers::Stand::Open ? TEXT("open") : TEXT("draining"));
	S->SetNumberField(TEXT("players"), Players());
	S->SetNumberField(TEXT("bots"), Bots());
	S->SetNumberField(TEXT("size"), Size > 0 ? Size : (GM->GameSession ? GM->GameSession->MaxPlayers : 16));
	S->SetStringField(TEXT("match"), Match);
	S->SetNumberField(TEXT("tick_ms"), Tick95);
	const TSharedRef<FJsonObject> Hands = MakeShared<FJsonObject>();
	for (const TPair<FString, FString>& H : Seen)
	{
		Hands->SetStringField(H.Key, H.Value);
	}
	S->SetObjectField(TEXT("seen"), Hands);
	Seen.Reset();
	B->Ask(TEXT("POST"), TEXT("/match/servers"), S, FWowAnswered::CreateWeakLambda(this, [this](int32 Code, const TSharedPtr<FJsonObject>& A) {
		bool bTold = false;
		if (Code == 200 && A.IsValid() && A->TryGetBoolField(TEXT("drain"), bTold))
		{
			bDrain = bTold || IFileManager::Get().FileExists(*(File + TEXT(".drain")));
		}
		else if (Code != 200)
		{
			UE_LOG(LogWow, Warning, TEXT("Server: the backend did not take its word (%d)"), Code);
		}
	}));
}

void UWowServerLink::Measure()
{
	const double Now = FPlatformTime::Seconds();
	const UWorld* World = GetWorld();
	const UNetDriver* Net = World ? World->GetNetDriver() : nullptr;
	if (Net)
	{
		// (Both count on and turn over: the difference is right all the same.)
		const double Span = FMath::Max(0.001, Now - LastMeasure);
		InPerSecond = static_cast<uint32>(Net->InTotalBytes - LastIn) / Span;
		OutPerSecond = static_cast<uint32>(Net->OutTotalBytes - LastOut) / Span;
		LastIn = Net->InTotalBytes;
		LastOut = Net->OutTotalBytes;
	}
	LastMeasure = Now;
	Tick95 = Meter.Under(0.95);
	const double Mb = FPlatformMemory::GetStats().UsedPhysical / (1024.0 * 1024.0);
	const TSharedRef<FJsonObject> M = MakeShared<FJsonObject>();
	M->SetNumberField(TEXT("at"), static_cast<double>(FDateTime::UtcNow().ToUnixTimestamp()));
	M->SetNumberField(TEXT("up_s"), FMath::FloorToDouble(Now - Started));
	M->SetStringField(TEXT("server"), Name);
	M->SetStringField(TEXT("match"), Match);
	M->SetStringField(TEXT("version"), Version());
	M->SetStringField(TEXT("map"), UGameplayStatics::GetCurrentLevelName(this, true));
	M->SetStringField(TEXT("state"), Life.Now() == Wow::Servers::Stand::Open ? TEXT("open") : TEXT("draining"));
	M->SetNumberField(TEXT("players"), Players());
	M->SetNumberField(TEXT("bots"), Bots());
	M->SetNumberField(TEXT("ticks"), Meter.Count());
	M->SetNumberField(TEXT("tick_avg_ms"), Meter.Average());
	M->SetNumberField(TEXT("tick_p95_ms"), Tick95);
	M->SetNumberField(TEXT("tick_p99_ms"), Meter.Under(0.99));
	M->SetNumberField(TEXT("tick_worst_ms"), Meter.Worst());
	M->SetNumberField(TEXT("ticks_late"), Meter.Over(1000.0 / 60.0));
	M->SetNumberField(TEXT("in_bytes_s"), FMath::RoundToDouble(InPerSecond));
	M->SetNumberField(TEXT("out_bytes_s"), FMath::RoundToDouble(OutPerSecond));
	M->SetNumberField(TEXT("memory_mb"), FMath::RoundToDouble(Mb));
	FString Text;
	FJsonSerializer::Serialize(M, TJsonWriterFactory<TCHAR, TCondensedJsonPrintPolicy<TCHAR>>::Create(&Text));
	const FString Temp = File + TEXT(".new");
	if (FFileHelper::SaveStringToFile(Text, *Temp, FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM))
	{
		IFileManager::Get().Move(*File, *Temp, true, true);
	}
	Meter.Reset();
	if (Now >= NextLine)
	{
		NextLine = Now + 60.0;
		UE_LOG(LogWow, Log, TEXT("Server: %d players, %d bots; tick %.2f ms (95%% under %.2f, 99%% under %.2f, longest %.1f; %d of %d late); in %.1f KB/s, out %.1f KB/s; %.0f MB"),
			Players(), Bots(), Minute.Average(), Minute.Under(0.95), Minute.Under(0.99), Minute.Worst(), Minute.Over(1000.0 / 60.0), Minute.Count(),
			InPerSecond / 1024.0, OutPerSecond / 1024.0, Mb);
		Minute.Reset();
	}
}

void UWowServerLink::EndNow(const TCHAR* Why)
{
	UE_LOG(LogWow, Log, TEXT("Server: ending, %s"), Why);
	bEnding = true;
	Closing = FPlatformTime::Seconds() + 2.0;  // (time for the players to be told)
	if (UWorld* World = GetWorld())
	{
		for (FConstPlayerControllerIterator It = World->GetPlayerControllerIterator(); It; ++It)
		{
			if (APlayerController* PC = It->Get())
			{
				PC->ClientReturnToMainMenuWithTextReason(Kick(TEXT("kick.server_closing")));
			}
		}
	}
	UWowBackendSubsystem* B = Backend();
	if (bTickets && B)
	{
		B->Ask(TEXT("POST"), TEXT("/match/servers/") + Name + TEXT("/gone"), MakeShared<FJsonObject>(), FWowAnswered());
	}
	IFileManager::Get().Delete(*File, false, true, true);
}
