#include "Game/WowGameMode.h"

#include "AI/WowBotController.h"
#include "AI/WowCoverMap.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/GameInstance.h"
#include "Engine/World.h"
#include "Game/WowBackendSubsystem.h"
#include "Game/WowServerLink.h"
#include "Kismet/GameplayStatics.h"
#include "Online/WowStore.h"
#include "Online/WowTogether.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Survival/WowVitalsComponent.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/GameSession.h"
#include "GameFramework/PlayerStart.h"
#include "Player/WowCharacter.h"
#include "Player/WowOutfit.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowLife.h"
#include "Rules/WowOnlineRules.h"
#include "Rules/WowWeather.h"
#include "Survival/WowAnimal.h"
#include "Rules/WowTraining.h"
#include "TimerManager.h"
#include "UI/WowHUD.h"
#include "World/WowPlayArea.h"
#include "WorldOfWarriors.h"

AWowGameMode::AWowGameMode()
{
	PrimaryActorTick.bCanEverTick = true;
	DefaultPawnClass = AWowCharacter::StaticClass();
	PlayerControllerClass = AWowPlayerController::StaticClass();
	PlayerStateClass = AWowPlayerState::StaticClass();
	GameStateClass = AWowGameState::StaticClass();
	HUDClass = AWowHUD::StaticClass();
	BotControllerClass = AWowBotController::StaticClass();
}

void AWowGameMode::InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage)
{
	Super::InitGame(MapName, Options, ErrorMessage);
	// ?team=<1..50>: how many on a side; ?bots=0: nobody in the empty places; ?minutes=<1..60>: how long
	// (what a room asks for, from the server's own command line: backend/ops/supervisor.py).
	TeamSize = FMath::Clamp(UGameplayStatics::GetIntOption(Options, TEXT("team"), TeamSize), 1, 50);
	bBots = bBots && UGameplayStatics::ParseOption(Options, TEXT("bots")) != TEXT("0");
	if (const int32 Minutes = UGameplayStatics::GetIntOption(Options, TEXT("minutes"), 0); Minutes > 0)
	{
		TimeLimit = FMath::Min(TimeLimit, FMath::Min(Minutes, 60) * 60.f);
	}
	Wow::MatchRules R;
	// ?squad=2..12: soldiers a side, as the lobby asked (the modes that are fought side against side).
	const FString Squad = UGameplayStatics::ParseOption(Options, TEXT("squad"));
	if (bBots && !Squad.IsEmpty())
	{
		TeamSize = FMath::Clamp(FCString::Atoi(*Squad), 2, 12);
	}
	// ?bots=easy|normal|hard: how well they fight (none asked for: as strong as a player).
	const FString Bots = UGameplayStatics::ParseOption(Options, TEXT("bots")).ToLower();
	BotLevel = Bots == TEXT("easy") ? 0 : (Bots == TEXT("normal") ? 1 : (Bots == TEXT("hard") ? 2 : BotLevel));
	// ?limit=5..500: the score that wins, when not the mode's own.
	const FString Limit = UGameplayStatics::ParseOption(Options, TEXT("limit"));
	if (!Limit.IsEmpty())
	{
		ScoreLimit = FMath::Clamp(FCString::Atoi(*Limit), 5, 500);
	}
	// (A bigger team match goes to more: eight a side to forty, twelve to sixty. What decides most of them is the clock.)
	if (bSquadPlay && Limit.IsEmpty() && TeamSize > 6)
	{
		ScoreLimit = ScoreLimit * TeamSize / 6;
	}
	R.TeamSize = TeamSize;
	R.ScoreLimit = ScoreLimit;
	R.TimeLimit = TimeLimit;
	R.Warmup = Warmup;
	R.Results = Results;
	R.RespawnTime = RespawnTime;
	R.bFriendlyFire = bFriendlyFire;
	UWowTogether::Get(this)->Opened(Options, R, bBots);
	Match = MakeUnique<Wow::TeamMatch>(R);
	// The team match: the last minute counts double, level at the end plays on.
	Match->bDoubleLast = bSquadPlay;
	Match->Overtime = bSquadPlay ? 90.0 : 0.0;
	bDemo = UGameplayStatics::GetIntOption(Options, TEXT("demo"), 0) != 0;
	bStartPlayersAsSpectators = bDemo;
	ServerTag = FGuid::NewGuid().ToString(EGuidFormats::Digits).Left(8).ToLower();
}

void AWowGameMode::InitGameState()
{
	Super::InitGameState();
	AWowGameState* GS = GetGameState<AWowGameState>();
	if (!GS)
	{
		return;
	}
	GS->bChooseWeapons = bChooseWeapons;
	GS->WeatherSeed = WeatherSeed >= 0 ? WeatherSeed : FMath::RandRange(1, MAX_int32 - 1);
	// ?time=morning|noon|sunset|night|rain|night_rain: the light a match is played in.
	Wow::Weather::TimeOfDay Time;
	const FString Asked = UGameplayStatics::ParseOption(OptionsString, TEXT("time"));
	if (!Asked.IsEmpty() && Wow::Weather::TimeNamed(TCHAR_TO_UTF8(*Asked.ToLower()), Wow::Balance(), Time))
	{
		GS->MatchHour = static_cast<float>(Time.Hour);
		if (Time.bRain)
		{
			GS->WeatherForce = static_cast<int32>(Wow::Weather::Kind::Rain);
		}
	}
#if !UE_BUILD_SHIPPING
	// Development: -WowWeather=clear|dusty|storm|rain holds that weather, to see it without waiting.
	FString Forced;
	if (FParse::Value(FCommandLine::Get(), TEXT("WowWeather="), Forced))
	{
		static const TCHAR* Kinds[] = {TEXT("clear"), TEXT("dusty"), TEXT("storm"), TEXT("rain")};
		for (int32 K = 0; K < UE_ARRAY_COUNT(Kinds); ++K)
		{
			if (Forced.Equals(Kinds[K], ESearchCase::IgnoreCase))
			{
				GS->WeatherForce = K;
			}
		}
	}
#endif
}

void AWowGameMode::PreLoginAsync(const FString& Options, const FString& Address, const FUniqueNetIdRepl& UniqueId,
	const FOnPreLoginCompleteDelegate& OnComplete)
{
	UWowServerLink* Link = UWowServerLink::Of(this);
	if (!Link || !Link->WantsTickets())
	{
		Super::PreLoginAsync(Options, Address, UniqueId, OnComplete);
		return;
	}
	// The engine's own checks first (a full server costs nobody their ticket); then the backend says
	// who the ticket is for. Nobody is let in before it has.
	FString Error;
	PreLogin(Options, Address, UniqueId, Error);
	if (!Error.IsEmpty())
	{
		OnComplete.ExecuteIfBound(Error);
		return;
	}
	Link->Redeem(UGameplayStatics::ParseOption(Options, TEXT("ticket")), FWowTicketTaken::CreateWeakLambda(this,
		[OnComplete](const FString& Refused, const FWowPassenger&) { OnComplete.ExecuteIfBound(Refused); }));
}

FString AWowGameMode::InitNewPlayer(APlayerController* NewPlayerController, const FUniqueNetIdRepl& UniqueId, const FString& Options, const FString& Portal)
{
	const FString Error = Super::InitNewPlayer(NewPlayerController, UniqueId, Options, Portal);
	// The name the player chose (the engine's own Name option is the computer's).
	const FString Called = UTF8_TO_TCHAR(Wow::Online::CleanName(TCHAR_TO_UTF8(*UGameplayStatics::ParseOption(Options, TEXT("wow_name")))).c_str());
	if (!Called.IsEmpty())
	{
		ChangeName(NewPlayerController, Called, false);
	}
	AWowPlayerState* PS = StateOf(NewPlayerController);
	UWowServerLink* Link = UWowServerLink::Of(this);
	if (Link && Link->WantsTickets())
	{
		// Who plays, and as whom, is what the backend said of the ticket; nothing the client says.
		const TOptional<FWowPassenger> Who = Link->Board(UGameplayStatics::ParseOption(Options, TEXT("ticket")), NewPlayerController);
		if (!Who.IsSet())
		{
			return TEXT("online.err_ticket");
		}
		if (PS)
		{
			PS->SetPlayerName(Who->Name);
			PlayAs(PS, Who->Character);
		}
		UWowTogether::Get(this)->Came(NewPlayerController, Options);
		return Error;
	}
#if !UE_BUILD_SHIPPING
	// Development only, and only where no ticket is asked for: the character to play is named in the
	// join options (?wow_char=<id>).
	const FString Char = UGameplayStatics::ParseOption(Options, TEXT("wow_char")).ToLower();
	if (PS && UWowBackendSubsystem::IsCharacterId(Char))
	{
		PlayAs(PS, Char);
	}
#endif
	UWowTogether::Get(this)->Came(NewPlayerController, Options);
	return Error;
}

void AWowGameMode::PlayAs(AWowPlayerState* PS, const FString& Id)
{
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!Backend || !Backend->IsEnabled())
	{
		return;
	}
	PS->CharacterId = Id;
	TWeakObjectPtr<AWowPlayerState> Weak(PS);
	Backend->LoadCharacter(Id, FWowCharacterLoaded::CreateWeakLambda(this, [this, Weak](const TOptional<FWowCharacterRecord>& Rec) {
		AWowPlayerState* State = Weak.Get();
		if (!State || !Rec.IsSet())
		{
			UE_LOG(LogWow, Warning, TEXT("Backend: character not loaded; playing as a guest"));
			return;
		}
		State->Record = Rec;
		State->SetPlayerName(Rec->Name);
		UE_LOG(LogWow, Log, TEXT("Backend: player %d's character read: level %d, %.0f experience"), State->MatchId, Rec->Sheet.Level, Rec->Sheet.Xp);
		// The body already in the world takes the sheet at once: all of it before the match, and with the
		// match on its level, skills and attributes alone (the rest would heal it mid-fight).
		AController* C = Cast<AController>(State->GetOwner());
		APawn* P = C ? C->GetPawn() : nullptr;
		const AWowGameState* GS = GetGameState<AWowGameState>();
		if (P && GS && GS->Phase == EWowMatchPhase::Playing)
		{
			ApplyRecordMidPlay(P);
			return;
		}
		if (P)
		{
			SetPlayerDefaults(P);
		}
	}));
}

void AWowGameMode::ApplyRecordMidPlay(APawn* Body)
{
	AWowPlayerState* PS = Body ? Body->GetPlayerState<AWowPlayerState>() : nullptr;
	AWowCharacter* Soldier = Cast<AWowCharacter>(Body);
	UWowVitalsComponent* V = Soldier ? Soldier->GetVitals() : nullptr;
	if (!PS || !PS->Record.IsSet() || !V)
	{
		return;
	}
	// The character's attributes, skills and level on the body already living (its health, needs
	// and supplies stay).
	Wow::Character From = Wow::NewCharacter(PS->Record->Sheet.Attrs, Soldier->Rules());
	From.Skl = PS->Record->Sheet.Skl;
	From.Level = PS->Record->Sheet.Level;
	From.Xp = PS->Record->Sheet.Xp;
	From.FreePoints = PS->Record->Sheet.FreePoints;
	From.Practices = PS->Record->Sheet.Practices;
	From.StartDay = WorldDayAt(PS->Record->CreatedAt, Soldier->Rules());
	V->ApplyProgress(From);
	// What the body learned that the record read does not have yet (on its way): kept on the
	// record too, for the next body.
	Wow::Training::Merge(PS->Record->Sheet, V->GetSheet(), Soldier->Rules());
}

void AWowGameMode::SetPlayerDefaults(APawn* PlayerPawn)
{
	Super::SetPlayerDefaults(PlayerPawn);
	const AWowPlayerState* PS = PlayerPawn ? PlayerPawn->GetPlayerState<AWowPlayerState>() : nullptr;
	AWowCharacter* Soldier = Cast<AWowCharacter>(PlayerPawn);
	// The long gun he picked, from this life on.
	if (PS && Soldier && Soldier->GetWeapon())
	{
		Soldier->GetWeapon()->TakeChosen(PS->Primary);
	}
	if (!PS || !PS->Record.IsSet() || !Soldier || !Soldier->GetVitals())
	{
		return;
	}
	// The character's own body: attributes, skills, level; full health and supplies for this life.
	Wow::Character Sheet = Wow::NewCharacter(PS->Record->Sheet.Attrs, Soldier->Rules());
	Sheet.Skl = PS->Record->Sheet.Skl;
	Sheet.Level = PS->Record->Sheet.Level;
	Sheet.Xp = PS->Record->Sheet.Xp;
	Sheet.FreePoints = PS->Record->Sheet.FreePoints;
	Sheet.Practices = PS->Record->Sheet.Practices;
	Sheet.StartDay = WorldDayAt(PS->Record->CreatedAt, Soldier->Rules());
	Soldier->GetVitals()->SetCharacter(Sheet);
}

void AWowGameMode::ChangeName(AController* Other, const FString& S, bool bNameChange)
{
	// A character of the backend's keeps the name it has there; a guest's is cut to what fits a list.
	const AWowPlayerState* PS = StateOf(Other);
	const FString Name = S.TrimStartAndEnd().Left(20);
	if (!Name.IsEmpty() && !(PS && PS->Record.IsSet()))
	{
		Super::ChangeName(Other, Name, bNameChange);
	}
}

void AWowGameMode::RecordResults()
{
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!Backend || !Backend->IsEnabled() || !Match)
	{
		return;
	}
	for (const TPair<int32, TWeakObjectPtr<AController>>& Pair : ById)
	{
		AWowPlayerState* PS = StateOf(Pair.Value.Get());
		const auto Stats = Match->PlayerStats.find(Pair.Key);
		if (!PS || Pair.Key <= 0 || !PS->Record.IsSet() || Stats == Match->PlayerStats.end())
		{
			continue;
		}
		const int32 Xp = Wow::TeamMatch::MatchXp(Stats->second.Score, Match->Winner, Match->TeamFor(Pair.Key));
		// Money: as much as the experience, paid once per match and character (the event id).
		const FString EventId = FString::Printf(TEXT("match:%s:%d:%s"), *ServerTag, Match->Round, *PS->Record->Id);
		Backend->QueueReward(EventId, TEXT("char:") + PS->Record->Id, Xp, FString::Printf(TEXT("match:%s:%d"), *ServerTag, Match->Round));
		// Experience: one event per match and character too, levelled up by the backend (never doubled,
		// never lost on a lost reply). The sheet here follows at once for the next life in this match;
		// the next load brings the backend's (and its version).
		Backend->QueueXp(TEXT("xp:") + EventId, PS->Record->Id, Xp, FString::Printf(TEXT("match:%s:%d"), *ServerTag, Match->Round));
	}
	// The records read again once the backend has had time to level them up (the version, level
	// and free points are the backend's; nothing is worked out here that it has not confirmed).
	RefreshTries = 0;
	ToRefresh.Reset();
	for (const TPair<int32, TWeakObjectPtr<AController>>& Pair : ById)
	{
		const AWowPlayerState* PS = StateOf(Pair.Value.Get());
		if (PS && PS->Record.IsSet())
		{
			ToRefresh.Add(PS->Record->Id);
		}
	}
	GetWorldTimerManager().SetTimer(RefreshTimer, this, &AWowGameMode::RefreshRecords, 10.f, false);
}

void AWowGameMode::RefreshRecords()
{
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!Backend || !Backend->IsEnabled())
	{
		return;
	}
	for (const TPair<int32, TWeakObjectPtr<AController>>& Pair : ById)
	{
		AWowPlayerState* PS = StateOf(Pair.Value.Get());
		if (!PS || !PS->Record.IsSet() || !ToRefresh.Contains(PS->Record->Id))
		{
			continue;
		}
		// Read once what this server sent for the character has been answered (the match's
		// experience, a spent point, training): the backend's copy then has all of it, and a point
		// it refused is gone from it too.
		if (Backend->HasMoneyLane(PS->Record->Id))
		{
			continue;
		}
		TWeakObjectPtr<AWowPlayerState> Weak(PS);
		TWeakObjectPtr<UWowBackendSubsystem> WeakBackend(Backend);
		const FString Id = PS->Record->Id;
		Backend->LoadCharacter(Id, FWowCharacterLoaded::CreateWeakLambda(this, [this, Weak, WeakBackend, Id](const TOptional<FWowCharacterRecord>& Fresh) {
			AWowPlayerState* S = Weak.Get();
			const UWowBackendSubsystem* B = WeakBackend.Get();
			// Something sent while it was read (a point spent meanwhile): this copy may lack it; read again.
			if (!S || !Fresh.IsSet() || !B || B->HasMoneyLane(Id) || !S->Record.IsSet() || S->Record->Id != Id)
			{
				return;
			}
			// Training still held here (not sent yet) stays.
			FWowCharacterRecord Merged = Fresh.GetValue();
			Wow::Training::Merge(Merged.Sheet, S->Record->Sheet, RulesFor(Cast<AController>(S->GetOwner())));
			S->Record = Merged;
			ToRefresh.Remove(Id);
		}));
	}
	// Those still to read: again shortly (a backend away: on and on, more slowly; said once).
	if (!ToRefresh.IsEmpty())
	{
		++RefreshTries;
		if (RefreshTries == 12)
		{
			UE_LOG(LogWow, Warning, TEXT("Backend: %d character(s) not read again after the match yet; still trying"), ToRefresh.Num());
		}
		GetWorldTimerManager().SetTimer(RefreshTimer, this, &AWowGameMode::RefreshRecords, RefreshTries < 12 ? 5.f : 30.f, false);
	}
}

const Wow::Balance& AWowGameMode::RulesFor(const AController* C)
{
	static const Wow::Balance Defaults;
	const AWowCharacter* Body = C ? Cast<AWowCharacter>(C->GetPawn()) : nullptr;
	return Body ? Body->Rules() : Defaults;
}

double AWowGameMode::WorldCalendarNow()
{
	static const FDateTime Epoch(2026, 1, 1);
	return (FDateTime::UtcNow() - Epoch).GetTotalSeconds();
}

int32 AWowGameMode::WorldDay(const Wow::Balance& B)
{
	return Wow::Life::DayAt(WorldCalendarNow(), B);
}

int32 AWowGameMode::WorldDayAt(double UnixSeconds, const Wow::Balance& B)
{
	if (!(UnixSeconds > 0.0))
	{
		return -1;
	}
	static const double EpochUnix = (FDateTime(2026, 1, 1) - FDateTime(1970, 1, 1)).GetTotalSeconds();
	return FMath::Max(0, Wow::Life::DayAt(UnixSeconds - EpochUnix, B));
}

bool AWowGameMode::IsTrainingTarget(AController* Attacker, AActor* Target) const
{
	if (Cast<AWowAnimal>(Target))
	{
		return true;
	}
	const AWowCharacter* Body = Cast<AWowCharacter>(Target);
	AController* Victim = Body ? Body->GetController() : nullptr;
	if (!Body || !Victim || !Body->IsAlive() || Body->IsAsleep())
	{
		return false;
	}
	const AWowPlayerState* A = StateOf(Attacker);
	const AWowPlayerState* V = StateOf(Victim);
	return A && V && A->Team >= 0 && V->Team >= 0 && A->Team != V->Team;
}

void AWowGameMode::OnTrained(AController* Who, const FString& Activity, double Intensity, int32 Day, const Wow::Progression::TrainResult& R,
	const Wow::Character& Trained)
{
	AWowPlayerState* PS = StateOf(Who);
	if (!PS || !PS->Record.IsSet() || R.Gains.empty())
	{
		return;
	}
	// The next body (a respawn) starts from what this one learned.
	Wow::Training::Merge(PS->Record->Sheet, Trained, RulesFor(Who));
	const FString Cid = PS->Record->Id;
	for (const Wow::Training::Batch& Full : PendingTraining.FindOrAdd(Cid).Add(TCHAR_TO_UTF8(*Activity), Intensity, Day, R))
	{
		SendTraining(Cid, Full);
	}
}

void AWowGameMode::OnPointSpent(AController* Who, Wow::Attr Key, const Wow::Character& Sheet)
{
	AWowPlayerState* PS = StateOf(Who);
	if (!PS || !PS->Record.IsSet())
	{
		return;
	}
	// The record follows the body's level (training's experience may have given the point), then
	// takes the point by name (never inferred from a body's attributes).
	const Wow::Balance& B = RulesFor(Who);
	Wow::Training::Merge(PS->Record->Sheet, Sheet, B);
	if (!Wow::Progression::SpendPoint(PS->Record->Sheet, Key, B))
	{
		return;  // the character has no such point (a body not built from it): nothing to send
	}
	// The training held goes first: its experience may be what gave this point.
	FlushTraining(PS->Record->Id);
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (Backend && Backend->IsEnabled())
	{
		Backend->QueuePoint(TEXT("points:") + FGuid::NewGuid().ToString(EGuidFormats::Digits).ToLower(), PS->Record->Id,
			UTF8_TO_TCHAR(Wow::AttrKey(Key)));
	}
}

void AWowGameMode::SendTraining(const FString& CharacterId, const Wow::Training::Batch& P)
{
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!Backend || !Backend->IsEnabled())
	{
		return;
	}
	// One id for the skills and (prefixed) the experience: each sent until the backend has it, never twice.
	const FString Id = TEXT("train:") + FGuid::NewGuid().ToString(EGuidFormats::Digits).ToLower();
	const FString Activity = UTF8_TO_TCHAR(P.Activity.c_str());
	Backend->QueueSkill(Id, CharacterId, Activity, P.Intensity, P.Day, P.Gains);
	if (P.Xp > 0.0)
	{
		Backend->QueueXp(TEXT("xp:") + Id, CharacterId, P.Xp, TEXT("train:") + Activity);
	}
}

void AWowGameMode::FlushTraining(const FString& CharacterId)
{
	for (auto It = PendingTraining.CreateIterator(); It; ++It)
	{
		if (!CharacterId.IsEmpty() && It.Key() != CharacterId)
		{
			continue;
		}
		for (const Wow::Training::Batch& P : It.Value().TakeAll())
		{
			SendTraining(It.Key(), P);
		}
		It.RemoveCurrent();
	}
}

void AWowGameMode::EndPlay(const EEndPlayReason::Type Reason)
{
	FlushTraining();
	Super::EndPlay(Reason);
}

AWowPlayerState* AWowGameMode::StateOf(AController* C) const
{
	return C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
}

void AWowGameMode::JoinMatch(AController* C, int32 Id)
{
	if (AWowPlayerState* PS = StateOf(C))
	{
		PS->MatchId = Id;
		APlayerController* Player = Cast<APlayerController>(C);
		// (Friends on one side, a kept seat's own side: Online/WowTogether.h.)
		PS->Team = Player ? UWowTogether::Get(this)->Join(Player) : Match->Join(Id);
		ById.Add(Id, C);
	}
}

void AWowGameMode::PreLogin(const FString& Options, const FString& Address, const FUniqueNetIdRepl& UniqueId, FString& ErrorMessage)
{
	ErrorMessage = UWowTogether::Get(this)->Refuse(Options);
	if (ErrorMessage.IsEmpty())
	{
		Super::PreLogin(Options, Address, UniqueId, ErrorMessage);
	}
}

void AWowGameMode::PostLogin(APlayerController* NewPlayer)
{
	// (His side first: he starts among his own squad.)
	if (bSquadPlay && !bDemo)
	{
		JoinMatch(NewPlayer, NextPlayerId++);
	}
	Super::PostLogin(NewPlayer);
	// The same character already here (a line that dropped and has not timed out, another device of
	// the same player): the newest stays. (Life mode has dealt with its own: the body is kept.)
	const AWowPlayerState* Mine = StateOf(NewPlayer);
	TArray<APlayerController*> Older;
	for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It && Mine && !Mine->CharacterId.IsEmpty(); ++It)
	{
		const AWowPlayerState* Other = It->Get() != NewPlayer ? StateOf(It->Get()) : nullptr;
		if (Other && Other->CharacterId == Mine->CharacterId)
		{
			Older.Add(It->Get());
		}
	}
	for (APlayerController* Old : Older)
	{
		if (GameSession)
		{
			GameSession->KickPlayer(Old, FText::FromStringTable(FName(TEXT("WowStrings")), TEXT("kick.replaced")));
		}
	}
	if (!bSquadPlay && !bDemo)
	{
		JoinMatch(NewPlayer, NextPlayerId++);
	}
	BalanceBots();
	SyncState();
}

void AWowGameMode::StartPlay()
{
	Super::StartPlay();
	if (bDemo)
	{
		BalanceBots();
	}
}

void AWowGameMode::Logout(AController* Exiting)
{
	const AWowPlayerState* PS = StateOf(Exiting);
	if (PS && PS->Record.IsSet())
	{
		FlushTraining(PS->Record->Id);
	}
	// (A bot removed by BalanceBots comes through here too: it has already left the match.)
	const bool bPlayer = PS && PS->MatchId > 0;
	if (bPlayer)
	{
		UWowTogether::Get(this)->Left(Exiting);
		Match->Leave(PS->MatchId);
		ById.Remove(PS->MatchId);
	}
	Super::Logout(Exiting);
	if (bPlayer && !bBalancing)
	{
		BalanceBots();
	}
}

void AWowGameMode::BalanceBots()
{
	if (!bBots || !Match || bBalancing)
	{
		return;
	}
	TGuardValue<bool> Guard(bBalancing, true);
	const Wow::TeamMatch::BotChange Change = Match->BalanceBots(NextBotId);
	for (const int32 Id : Change.Removed)
	{
		if (TWeakObjectPtr<AController>* Found = ById.Find(Id))
		{
			if (AController* C = Found->Get())
			{
				if (APawn* P = C->GetPawn())
				{
					P->Destroy();
				}
				C->Destroy();
			}
			ById.Remove(Id);
		}
	}
	for (const int32 Id : Change.Added)
	{
		NextBotId = FMath::Min(NextBotId, Id - 1);
		FActorSpawnParameters Params;
		Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
		AWowBotController* Bot = GetWorld()->SpawnActor<AWowBotController>(BotControllerClass ? *BotControllerClass : AWowBotController::StaticClass(), Params);
		if (!Bot)
		{
			continue;
		}
		if (AWowPlayerState* PS = StateOf(Bot))
		{
			PS->MatchId = Id;
			PS->Team = Match->TeamFor(Id);
			PS->SetPlayerName(FString::Printf(TEXT("BOT %d"), -Id));
			if (bBotsDress)
			{
				PS->Outfit = WowOutfit::ToWire(Wow::Store::OfBot(UWowStore::Wardrobe(), static_cast<unsigned>(-Id)));
			}
		}
		if (BotLevel >= 0)
		{
			Bot->Skill = static_cast<float>(Wow::Ai::SkillFor(static_cast<Wow::Ai::Level>(BotLevel), FMath::FRand()));
		}
		ById.Add(Id, Bot);
		RestartPlayer(Bot);
	}
}

bool AWowGameMode::CanDamage(AController* Shooter, AController* Victim) const
{
	const AWowPlayerState* A = StateOf(Shooter);
	const AWowPlayerState* B = StateOf(Victim);
	if (!Match || !A || !B)
	{
		return Match && Match->CurrentPhase == Wow::TeamMatch::Phase::Playing;
	}
	// (A moment's readiness for one who has just come back, on both ends of the shot.)
	const double Now = GetWorld()->GetTimeSeconds();
	if (Shooter != Victim && (ReadyAt.FindRef(Shooter) > Now || ReadyAt.FindRef(Victim) > Now))
	{
		return false;
	}
	return Match->CanDamage(A->MatchId, B->MatchId);
}

void AWowGameMode::OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With)
{
	// Its side's bots nearby lose heart (Wow::Ai::Brain::FriendDown: they may fall back).
	if (const APawn* Body = Victim ? Victim->GetPawn() : nullptr)
	{
		AWowBotController::TellFriendDown(GetWorld(), Victim, Body->GetActorLocation());
	}
	AWowPlayerState* V = StateOf(Victim);
	AWowPlayerState* K = StateOf(Killer);
	if (Match && V)
	{
		Match->OnKill(K ? K->MatchId : V->MatchId, V->MatchId, bHead);
		UE_LOG(LogWow, Log, TEXT("%s killed by %s with %s%s"), *V->GetPlayerName(), K ? *K->GetPlayerName() : TEXT("-"),
			*With.ToString(), bHead ? TEXT(" (head)") : TEXT(""));
	}
	SyncState();
	if (AWowGameState* GS = GetGameState<AWowGameState>())
	{
		GS->MulticastFallen(K, V, With, bHead);
	}
	if (bSquadPlay && V)
	{
		Radio(V->Team, FName(TEXT("radio.man_down")), -1, Victim->GetPawn() ? Victim->GetPawn()->GetActorLocation() : FVector::ZeroVector, Victim, 1 - V->Team);
		if (CanRespawn(Victim))
		{
			Fallen.Fell(V->MatchId, V->Team, WaitFor(Victim));
		}
	}
	else if (Victim && CanRespawn(Victim))
	{
		FTimerHandle Handle;
		TWeakObjectPtr<AController> Weak = Victim;
		GetWorldTimerManager().SetTimer(Handle, FTimerDelegate::CreateWeakLambda(this, [this, Weak]() {
			if (AController* C = Weak.Get())
			{
				Respawn(C);
			}
		}), RespawnTime, false);
	}
}

void AWowGameMode::Respawn(AController* C)
{
	if (APawn* Old = C->GetPawn())
	{
		C->UnPossess();
		// A dead body stays a moment (it is already out of the fight); a living one (a new match
		// starting) goes at once, so it cannot be shot or chosen as a target meanwhile.
		const AWowCharacter* Soldier = Cast<AWowCharacter>(Old);
		if (Soldier && !Soldier->IsAlive())
		{
			Old->SetLifeSpan(5.f);
		}
		else
		{
			Old->Destroy();
		}
	}
	RestartPlayer(C);
}

AActor* AWowGameMode::ChoosePlayerStart_Implementation(AController* Player)
{
	// A start tagged with the player's team ("Team0" / "Team1"), else any: one with nobody standing
	// on it if there is one, then the furthest from living enemies. (With no enemy alive, as at the
	// match's start, every distance ties: without the first test a whole team came in on one start.)
	constexpr double ClearRadius = 120.0;  // cm: two bodies' width and room to step out
	const AWowPlayerState* PS = StateOf(Player);
	const FName Tag = PS && PS->Team >= 0 ? FName(*FString::Printf(TEXT("Team%d"), PS->Team)) : NAME_None;
	APlayerStart* Best = nullptr;
	double BestScore = -1.0;
	bool bBestClear = false;
	for (TActorIterator<APlayerStart> It(GetWorld()); It; ++It)
	{
		APlayerStart* Start = *It;
		if (Tag != NAME_None && Start->PlayerStartTag != NAME_None && Start->PlayerStartTag != Tag)
		{
			continue;
		}
		double Nearest = 1e12;
		bool bClear = true;
		for (TActorIterator<AWowCharacter> C(GetWorld()); C; ++C)
		{
			if (!C->IsAlive())
			{
				continue;
			}
			const double Distance = FVector::Dist(C->GetActorLocation(), Start->GetActorLocation());
			bClear = bClear && Distance > ClearRadius;
			const AWowPlayerState* Other = C->GetPlayerState<AWowPlayerState>();
			if (Other && PS && Other->Team != PS->Team)
			{
				Nearest = FMath::Min(Nearest, Distance);
			}
		}
		if (!Best || (bClear && !bBestClear) || (bClear == bBestClear && Nearest > BestScore))
		{
			BestScore = Nearest;
			bBestClear = bClear;
			Best = Start;
		}
	}
	return Best ? Best : Super::ChoosePlayerStart_Implementation(Player);
}

void AWowGameMode::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	TrainingFlushLeft -= DeltaSeconds;
	if (TrainingFlushLeft <= 0.0)
	{
		TrainingFlushLeft = TrainingFlushEvery;
		FlushTraining();
	}
	if (!Match)
	{
		return;
	}
	const int32 Started = Match->Tick(DeltaSeconds);
	if (Started >= 0)
	{
		OnPhaseStarted(Started);
	}
	if (Match->CurrentPhase == Wow::TeamMatch::Phase::Playing)
	{
		TickPlay(DeltaSeconds);
	}
	if (bSquadPlay)
	{
		TickSquads(DeltaSeconds);
		BringBack(DeltaSeconds);
	}
	SyncState();
}

void AWowGameMode::OnPhaseStarted(int32 Phase)
{
	if (Phase == static_cast<int32>(Wow::TeamMatch::Phase::Results))
	{
		RecordResults();
	}
	if (Phase == static_cast<int32>(Wow::TeamMatch::Phase::Playing))
	{
		OnPlayStarted();
	}
	// A new match: everyone back to a start with full kit.
	if (Phase == static_cast<int32>(Wow::TeamMatch::Phase::Warmup))
	{
		Fallen.Clear();
		Starts.Reset();
		Hunts.Reset();
		if (UWowServerLink* Link = UWowServerLink::Of(this))
		{
			Link->MatchOver();
		}
		for (const TPair<int32, TWeakObjectPtr<AController>>& Pair : ById)
		{
			if (AController* C = Pair.Value.Get())
			{
				Respawn(C);
			}
		}
	}
}

void AWowGameMode::SyncState()
{
	AWowGameState* GS = GetGameState<AWowGameState>();
	if (!GS || !Match)
	{
		return;
	}
	GS->Phase = static_cast<EWowMatchPhase>(Match->CurrentPhase);
	// (Under zero in overtime: that is how every side knows.)
	GS->Clock = static_cast<float>(Match->IsOvertime() ? Match->Clock : FMath::Max(0.0, Match->Clock));
	GS->ScoreTeam0 = Match->Scores[0];
	GS->ScoreTeam1 = Match->Scores[1];
	if (Match->TeamCount > Wow::TeamMatch::Teams)
	{
		GS->TeamScores.SetNum(Match->TeamCount);
		for (int32 T = 0; T < Match->TeamCount; ++T)
		{
			GS->TeamScores[T] = Match->Scores[static_cast<size_t>(T)];
		}
	}
	GS->ModeKey = ModeKey;
	GS->OrderKey = OrderKey;
	if (GS->PlaceAr.IsEmpty() && GetWorld()->HasBegunPlay())
	{
		const AWowCoverMap* Map = AWowCoverMap::In(GetWorld(), false);
		const AWowPlayArea* Place = AWowPlayArea::In(GetWorld());
		GS->PlaceAr = Map && !Map->PlaceAr.IsEmpty() ? Map->PlaceAr : (Place ? Place->LandmarkAr : FString());
		GS->PlaceEn = Map && !Map->PlaceEn.IsEmpty() ? Map->PlaceEn : (Place ? Place->LandmarkEn : FString());
	}
	GS->bHeld = bSquadPlay && Match->CurrentPhase == Wow::TeamMatch::Phase::Warmup;
	GS->ScoreLimit = Match->Limit();
	GS->Winner = Match->Winner;
	GS->Round = Match->Round;
	SyncModeState();
	for (const TPair<int32, TWeakObjectPtr<AController>>& Pair : ById)
	{
		AWowPlayerState* PS = StateOf(Pair.Value.Get());
		const auto Stats = Match->PlayerStats.find(Pair.Key);
		if (PS && Stats != Match->PlayerStats.end())
		{
			PS->Kills = Stats->second.Kills;
			PS->Deaths = Stats->second.Deaths;
			PS->MatchScore = Stats->second.Score;
			PS->Team = TeamOf(Pair.Key);
		}
	}
}

int32 AWowGameMode::TeamOf(int32 MatchId) const
{
	return Match ? Match->TeamFor(MatchId) : -1;
}
