#include "Game/WowStoryMode.h"

#include "AI/WowBotController.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/GameInstance.h"
#include "Game/WowBackendSubsystem.h"
#include "Components/SceneComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/Char.h"
#include "Misc/FileHelper.h"
#include "Misc/PackageName.h"
#include "Misc/Paths.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "Survival/WowVitalsComponent.h"
#include "GameFramework/PawnMovementComponent.h"
#include "NavigationPath.h"
#include "NavigationSystem.h"
#include "World/WowPlayArea.h"

#include "TimerManager.h"
#include "WorldOfWarriors.h"

#include <algorithm>

namespace
{
	// A body put somewhere else keeps no speed from where it was (a fall would hurt it on landing).
	void StopAfterTeleport(APawn* P)
	{
		if (UPawnMovementComponent* Move = P ? P->GetMovementComponent() : nullptr)
		{
			Move->StopMovementImmediately();
		}
	}

	bool LoadMission(const std::string& Id, Wow::Story::Mission& Out)
	{
		FString Text;
		std::string Error;
		return FFileHelper::LoadFileToString(Text, *(FPaths::ProjectContentDir() / TEXT("Data/Story") / (FString(UTF8_TO_TCHAR(Id.c_str())) + TEXT(".story"))))
			&& Wow::Story::Parse(TCHAR_TO_UTF8(*Text), Out, Error);
	}

	std::vector<std::string> MissionOrder()
	{
		TArray<FString> Lines;
		FFileHelper::LoadFileToStringArray(Lines, *(FPaths::ProjectContentDir() / TEXT("Data/Story/order.txt")));
		std::vector<std::string> Ids;
		for (const FString& L : Lines)
		{
			if (const FString Id = L.TrimStartAndEnd(); !Id.IsEmpty())
			{
				Ids.push_back(TCHAR_TO_UTF8(*Id));
			}
		}
		return Ids;
	}

	// The walk from `From` to `To` (cm), empty when there is no whole way.
	TArray<FVector> Walk(UWorld* World, const FVector& From, const FVector& To)
	{
		const UNavigationPath* Path = UNavigationSystemV1::FindPathToLocationSynchronously(World, From, To);
		return Path && Path->IsValid() && !Path->IsPartial() ? Path->PathPoints : TArray<FVector>();
	}

	double LengthOf(const TArray<FVector>& Way)
	{
		double Out = 0.0;
		for (int32 I = 1; I < Way.Num(); ++I)
		{
			Out += FVector::Dist(Way[I - 1], Way[I]);
		}
		return Out;
	}

	// The point `Short` cm before the end of the way.
	FVector BackAlong(const TArray<FVector>& Way, double Short)
	{
		for (int32 I = Way.Num() - 1; I > 0; --I)
		{
			const double D = FVector::Dist(Way[I], Way[I - 1]);
			if (D >= Short && D > 0.0)
			{
				return FMath::Lerp(Way[I], Way[I - 1], Short / D);
			}
			Short -= D;
		}
		return Way[0];
	}
}

// ---- A place ----------------------------------------------------------------------------------

AWowStoryPlace::AWowStoryPlace()
{
	SetRootComponent(CreateDefaultSubobject<USceneComponent>(TEXT("Root")));
}

// ---- The mode ---------------------------------------------------------------------------------

AWowStoryGameMode::AWowStoryGameMode()
{
	// A mission, not a match: no score to reach, no clock, no bots filling teams.
	ScoreLimit = 1000000000;
	TimeLimit = 1.0e9f;
	bBots = false;
	bChooseWeapons = false;  // (the mission issues them)
	bSquadPlay = false;
	Warmup = 0.5f;  // (the briefing is the client's: play starts at once)
}

void AWowStoryGameMode::InitGameState()
{
	Super::InitGameState();
	if (AWowGameState* GS = GetGameState<AWowGameState>())
	{
		GS->bWorld = true;  // no score line: a mission, not a match
	}
}

void AWowStoryGameMode::StartPlay()
{
	GetGameState<AWowGameState>()->OnRep_World();
	// The places before anyone is placed (the first body goes to the start).
	FindPlaces();
	Super::StartPlay();
}

void AWowStoryGameMode::InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage)
{
	Super::InitGame(MapName, Options, ErrorMessage);
	const FString Folder = FPaths::ProjectContentDir() / TEXT("Data/Story");
	FString Id = UGameplayStatics::ParseOption(Options, TEXT("mission"));
	if (Id.IsEmpty())
	{
		// The first of the order.
		FString Order;
		FFileHelper::LoadFileToString(Order, *(Folder / TEXT("order.txt")));
		TArray<FString> Ids;
		Order.ParseIntoArrayLines(Ids);
		Id = Ids.IsEmpty() ? FString() : Ids[0];
	}
	Id.TrimStartAndEndInline();  // (a file checked out with CRLF ends its lines in \r)
	// Only a plain id names a file (nothing from the options reaches the path otherwise).
	for (const TCHAR Ch : Id)
	{
		if (!FChar::IsAlnum(Ch) && Ch != TEXT('_'))
		{
			Id.Reset();
			break;
		}
	}
	FString Text;
	Wow::Story::Mission M;
	std::string Error;
	if (Id.IsEmpty() || !FFileHelper::LoadFileToString(Text, *(Folder / (Id + TEXT(".story")))) || !Wow::Story::Parse(TCHAR_TO_UTF8(*Text), M, Error))
	{
		UE_LOG(LogWow, Error, TEXT("Story: mission '%s' not read (%s)"), *Id, UTF8_TO_TCHAR(Error.c_str()));
		return;
	}
	for (const std::string& P : M.Problems())
	{
		UE_LOG(LogWow, Error, TEXT("Story: %s: %s"), *Id, UTF8_TO_TCHAR(P.c_str()));
	}
	Story = MakeUnique<Wow::Story::Director>(M);
}

void AWowStoryGameMode::FindPlaces()
{
	Places.clear();
	for (TActorIterator<AWowStoryPlace> It(GetWorld()); It; ++It)
	{
		if (!It->Place.IsNone())
		{
			Places[TCHAR_TO_UTF8(*It->Place.ToString())] = WowConvert::ToRules(It->GetActorLocation());
		}
	}
	PlacesFromStreets();
	if (Story)
	{
		Story->SetMap(Places, Streets);
	}
	if (Places.find("landmark") == Places.end())
	{
		UE_LOG(LogWow, Warning, TEXT("Story: the level has no AWowStoryPlace named 'landmark'"));
	}
}

void AWowStoryGameMode::PlacesFromStreets()
{
	Streets.clear();
	const AWowPlayArea* Area = AWowPlayArea::In(GetWorld());
	if (!Area || Area->Streets.IsEmpty())
	{
		return;
	}
	for (const FVector& P : Area->Streets)
	{
		Streets.push_back(WowConvert::ToRules(P));
	}
	const auto Has = [this](const char* Name) { return Places.find(Name) != Places.end(); };
	const auto Put = [this, &Has](const char* Name, const FVector& At) {
		if (!Has(Name))
		{
			Places[Name] = WowConvert::ToRules(At);
		}
	};
	Put("landmark", Area->Landmark);
	const FVector Mark = WowConvert::ToUnreal(Places["landmark"]);
	// The street point between `Near` and `Far` m off (straight) whose walk is nearest `Want` m.
	const auto Pick = [this, Area, &Mark](double Near, double Far, double Want, bool bTo) {
		TArray<FVector> Ring;
		for (const FVector& P : Area->Streets)
		{
			const double D = FVector::Dist2D(P, Mark) / 100.0;
			if (D >= Near && D <= Far)
			{
				Ring.Add(P);
			}
		}
		// (A path is a search of its own: a spread of them is enough.)
		const int32 Step = FMath::Max(1, Ring.Num() / 120);
		FVector Best = Ring.IsEmpty() ? Mark : Ring[0];
		double Off = TNumericLimits<double>::Max();
		for (int32 I = 0; I < Ring.Num(); I += Step)
		{
			const TArray<FVector> Way = bTo ? Walk(GetWorld(), Ring[I], Mark) : Walk(GetWorld(), Mark, Ring[I]);
			if (!Way.IsEmpty() && FMath::Abs(LengthOf(Way) / 100.0 - Want) < Off)
			{
				Off = FMath::Abs(LengthOf(Way) / 100.0 - Want);
				Best = Ring[I];
			}
		}
		return Best;
	};
	// The test bed's numbers: the start 130 m off, the car 60 m walk off, the approach 25 m short,
	// "mid" halfway along the walk in.
	if (!Has("start"))
	{
		Put("start", Pick(65.0, 130.0, 130.0, true));
	}
	if (!Has("extract"))
	{
		Put("extract", Pick(20.0, 80.0, 60.0, false));
	}
	TArray<FVector> Way = Walk(GetWorld(), WowConvert::ToUnreal(Places["start"]), Mark);
	if (Way.Num() < 2)
	{
		Way = {WowConvert::ToUnreal(Places["start"]), Mark};
	}
	Put("landmark_approach", BackAlong(Way, 2500.0));
	Put("mid", BackAlong(Way, LengthOf(Way) * 0.5));
}

FVector AWowStoryGameMode::PlaceAt(const std::string& Name) const
{
	auto It = Places.find(Name);
	if (It == Places.end())
	{
		It = Places.find("landmark");
	}
	return It == Places.end() ? FVector::ZeroVector : WowConvert::ToUnreal(It->second);
}

void AWowStoryGameMode::PostLogin(APlayerController* NewPlayer)
{
	Super::PostLogin(NewPlayer);
	// Every player is on the player's side (TeamOf keeps it so).
	if (AWowPlayerState* PS = NewPlayer ? NewPlayer->GetPlayerState<AWowPlayerState>() : nullptr)
	{
		PS->Team = 0;
	}
	if (!First.IsValid())
	{
		First = NewPlayer;
	}
	// What its character has done (the next mission is chosen from it).
	const AWowPlayerState* PS = NewPlayer ? NewPlayer->GetPlayerState<AWowPlayerState>() : nullptr;
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (PS && Backend && !PS->CharacterId.IsEmpty())
	{
		TWeakObjectPtr<APlayerController> Who(NewPlayer);
		Backend->LoadStory(PS->CharacterId, FWowStoryLoaded::CreateWeakLambda(this, [this, Who](const TOptional<TArray<FString>>& Done) {
			if (Done.IsSet() && Who.IsValid())
			{
				DoneBy.Add(Who, Done.GetValue());
			}
		}));
	}
}

void AWowStoryGameMode::RecordWin()
{
	// Each player's character: the mission done (once), and its experience (once: the event's id
	// is the mission and the character).
	UWowBackendSubsystem* Backend = GetGameInstance() ? GetGameInstance()->GetSubsystem<UWowBackendSubsystem>() : nullptr;
	if (!Backend || !Story)
	{
		return;
	}
	const Wow::Story::Mission& M = Story->GetMission();
	const FString Mission = UTF8_TO_TCHAR(M.Id.c_str());
	for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
	{
		const AWowPlayerState* PS = It->Get() ? It->Get()->GetPlayerState<AWowPlayerState>() : nullptr;
		if (!PS || PS->CharacterId.IsEmpty())
		{
			continue;
		}
		// A mission carried out trains the head (Tactics), once a mission: only when the missions it
		// has done were read (unread, a replay could not be told from a first time).
		const AWowCharacter* Body = It->Get()->GetPawn<AWowCharacter>();
		const TArray<FString>* Before = DoneBy.Find(It->Get());
		if (Body && Body->GetVitals() && Before && !Before->Contains(Mission))
		{
			Body->GetVitals()->Train(TEXT("operation"), 2.0);
		}
		Backend->QueueStoryDone(PS->CharacterId, Mission);
		if (M.Xp > 0.0)
		{
			Backend->QueueXp((TEXT("xp:story:") + Mission + TEXT(":") + PS->CharacterId).Left(64), PS->CharacterId, M.Xp, TEXT("story:") + Mission);
		}
		if (TArray<FString>* Done = DoneBy.Find(It->Get()))
		{
			Done->AddUnique(Mission);
		}
	}
}

AController* AWowStoryGameMode::Hero() const
{
	// The mission's player: the first who joined; once it has left, the next there is.
	if (APlayerController* PC = First.Get())
	{
		return PC;
	}
	for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
	{
		if (APlayerController* PC = It->Get())
		{
			const_cast<AWowStoryGameMode*>(this)->First = PC;
			return PC;
		}
	}
	return nullptr;
}

void AWowStoryGameMode::RestartPlayer(AController* NewPlayer)
{
	Super::RestartPlayer(NewPlayer);
	// A player back after a fall: at the checkpoint (the start of the step in play).
	if (Story && Cast<APlayerController>(NewPlayer) && NewPlayer->GetPawn() && !Places.empty())
	{
		NewPlayer->GetPawn()->TeleportTo(PlaceAt(Story->Checkpoint()) + FVector(0.0, 0.0, 100.0), NewPlayer->GetPawn()->GetActorRotation());
		StopAfterTeleport(NewPlayer->GetPawn());
	}
}

bool AWowStoryGameMode::CanDamage(AController* Shooter, AController* Victim) const
{
	const AWowGameState* GS = GetGameState<AWowGameState>();
	const AWowPlayerState* A = Shooter ? Shooter->GetPlayerState<AWowPlayerState>() : nullptr;
	const AWowPlayerState* B = Victim ? Victim->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!GS || GS->Phase != EWowMatchPhase::Playing)
	{
		return false;
	}
	// A captive not yet reached cannot be hurt (its guards would shoot it before the player came).
	if (Story && FriendIds.IsValidIndex(Story->GetMission().Captive()) && IdOf(Victim) == FriendIds[Story->GetMission().Captive()])
	{
		return false;
	}
	// Sides, not a match's ids: no friendly fire.
	return !A || !B || A->Team != B->Team || Shooter == Victim;
}

int32 AWowStoryGameMode::IdOf(const AController* C) const
{
	for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
	{
		if (C && B.Value.Get() == C)
		{
			return B.Key;
		}
	}
	return 0;
}

float AWowStoryGameMode::DamageShare(const AController* By, const AController* Victim) const
{
	const int32 Ally = FriendIds.IndexOfByKey(IdOf(Victim));
	return Story && Ally != INDEX_NONE && Story->IsEnemy(IdOf(By)) ? static_cast<float>(Story->AllyHitShare(Ally)) : 1.f;
}

bool AWowStoryGameMode::BotMayTarget(const AController* Bot, const AWowCharacter* Other) const
{
	if (!Story)
	{
		return true;
	}
	const int32 Id = IdOf(Bot), His = IdOf(Other ? Other->GetController() : nullptr);
	const int32 Held = Story->GetMission().Captive();
	if (FriendIds.IsValidIndex(Held) && (Id == FriendIds[Held] || His == FriendIds[Held]))
	{
		return false;
	}
	if (!Story->GetMission().Unseen())
	{
		return true;
	}
	// (The step's first moments are for reading it and getting down.)
	return !FriendIds.Contains(Id) && !FriendIds.Contains(His) && Story->GetMission().StepElapsed() >= Wow::Story::StealthSettles;
}

bool AWowStoryGameMode::BotIsWary(const AController* Bot, const AWowCharacter* Other) const
{
	return Story && Story->GetMission().Unseen() && Story->IsEnemy(IdOf(Bot)) && Other && Other->GetController() == Hero();
}

bool AWowStoryGameMode::BotGuards(const AController* Bot, FVector& Place) const
{
	if (!Story || !Story->GetMission().Unseen() || !Story->PostOf(IdOf(Bot)))
	{
		return false;
	}
	Place = PlaceAt(Story->Place());
	return true;
}

FVector AWowStoryGameMode::CaptiveAt() const
{
	const Wow::Story::Mission& M = Story->GetMission();
	for (size_t I = M.StepIndex(); I < M.Steps.size(); ++I)
	{
		if (M.Steps[I].K == Wow::Story::Kind::Rescue)
		{
			return PlaceAt(M.Steps[I].At);
		}
	}
	return PlaceAt("landmark");
}

bool AWowStoryGameMode::CanRespawn(AController* C) const
{
	return Cast<APlayerController>(C) != nullptr;  // the mission's bots stay down
}

void AWowStoryGameMode::OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With)
{
	for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
	{
		if (B.Value.Get() == Victim)
		{
			if (Story)
			{
				Story->Down(B.Key);
				if (FriendIds.Contains(B.Key))
				{
					Story->FriendDown(FriendIds.IndexOfByKey(B.Key));
				}
			}
			if (FriendIds.Contains(B.Key))
			{
				// A friend down: back at the place after a while (Rashid's section holds).
				FTimerHandle Back;
				const int32 Id = B.Key;
				GetWorldTimerManager().SetTimer(Back, FTimerDelegate::CreateWeakLambda(this, [this, Id]() {
					if (TWeakObjectPtr<AWowBotController>* F = Bots.Find(Id))
					{
						if (AWowBotController* Bot = F->Get())
						{
							Respawn(Bot);
							if (APawn* P = Bot->GetPawn())
							{
								// Its old path led from where it fell: forgotten, so it does not walk back there.
								Bot->StopMovement();
								P->TeleportTo(PlaceAt("landmark") + FVector(0.0, 0.0, 100.0), P->GetActorRotation());
								StopAfterTeleport(P);
							}
						}
					}
				}), 20.f, false);
			}
			break;
		}
	}
	Super::OnSoldierKilled(Victim, Killer, bHead, With);
}

void AWowStoryGameMode::OnPlayStarted()
{
	Super::OnPlayStarted();
	FindPlaces();
	if (Story)
	{
		Carry(Story->Begin());
		// The player (or players) to the start.
		for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
		{
			if (APawn* P = It->Get() ? It->Get()->GetPawn() : nullptr)
			{
				P->TeleportTo(PlaceAt("start") + FVector(0.0, 0.0, 100.0), P->GetActorRotation());
				StopAfterTeleport(P);
			}
		}
	}
}

FVector AWowStoryGameMode::Standing(const Wow::Vec3& Spot) const
{
	FVector P = WowConvert::ToUnreal(Spot);
	FHitResult Ground;
	// (Streets lie on the ground; a ring's spot, on a map without them, may be up or down a hill.)
	const FVector Up(0.0, 0.0, Streets.empty() ? 6000.0 : 300.0);
	if (GetWorld()->LineTraceSingleByObjectType(Ground, P + Up, P - Up,
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
	{
		P = Ground.ImpactPoint;
	}
	return P + FVector(0.0, 0.0, 100.0);
}

int32 AWowStoryGameMode::SpawnBot(int32 Team, const FVector& At, float Skill)
{
	FActorSpawnParameters Params;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	AWowBotController* Bot = GetWorld()->SpawnActor<AWowBotController>(BotControllerClass ? *BotControllerClass : AWowBotController::StaticClass(), Params);
	if (!Bot)
	{
		return 0;
	}
	const int32 Id = NextBot--;
	Bot->Skill = Skill;
	if (AWowPlayerState* PS = Bot->GetPlayerState<AWowPlayerState>())
	{
		PS->Team = Team;
		PS->MatchId = Id;  // (its own id: the bots' brains tell their contacts apart by it)
		PS->SetPlayerName(FString::Printf(TEXT("BOT %d"), -Id));  // labelled as a bot, as every bot is
	}
	const FRotator Facing(0.0, (PlaceAt("landmark") - At).Rotation().Yaw, 0.0);
	Bot->SetControlRotation(Facing);
	APawn* Body = SpawnDefaultPawnAtTransform(Bot, FTransform(Facing, At));
	if (!Body)
	{
		Bot->Destroy();
		return 0;
	}
	Bot->Possess(Body);
	SetPlayerDefaults(Body);
	Bots.Add(Id, Bot);
	return Id;
}

void AWowStoryGameMode::RemoveBot(int32 Id)
{
	TWeakObjectPtr<AWowBotController> Bot;
	if (!Bots.RemoveAndCopyValue(Id, Bot) || !Bot.IsValid())
	{
		return;
	}
	if (APawn* Body = Bot->GetPawn())
	{
		Body->Destroy();
	}
	Bot->Destroy();
}

void AWowStoryGameMode::Carry(const Wow::Story::Orders& O)
{
	for (const int Id : O.Remove)
	{
		RemoveBot(Id);
	}
	if (O.FriendsToSpawn > 0)
	{
		const FVector Meet = PlaceAt(O.FriendsAt);
		for (int32 I = 0; I < O.FriendsToSpawn; ++I)
		{
			// A captive waits where it is held, not where the player meets the others.
			const bool bHeld = Story && I == Story->GetMission().Captive();
			const int32 Id = SpawnBot(0, (bHeld ? CaptiveAt() : Meet) + FVector(100.0, 150.0 * I - 75.0, 100.0), 1.f);
			if (Id != 0)
			{
				FriendIds.Add(Id);
			}
		}
	}
	if (O.Spawn > 0 && Story)
	{
		for (const Wow::Vec3& Spot : O.Spots)
		{
			const int32 Id = SpawnBot(1, Standing(Spot), static_cast<float>(Story->Skill()));
			if (Id != 0)
			{
				Story->Sent(Id);
				if (O.bSentries)
				{
					Story->Stand(Id, Spot);
				}
			}
		}
	}
	for (const Wow::Story::Line& L : O.Lines)
	{
		for (FConstPlayerControllerIterator It = GetWorld()->GetPlayerControllerIterator(); It; ++It)
		{
			if (AWowPlayerController* PC = Cast<AWowPlayerController>(It->Get()))
			{
				PC->ClientRadio(FName(UTF8_TO_TCHAR(L.Who.c_str())), FName(UTF8_TO_TCHAR(L.Say.c_str())));
			}
		}
	}
	// Won: what was planted goes up as the car pulls away.
	for (const std::string& At : O.Blasts)
	{
		if (AWowGameState* GS = GetGameState<AWowGameState>())
		{
			GS->MulticastBlast(PlaceAt(At));
		}
	}
	if ((O.bWon || O.bFailed) && EndAt < 0.0)
	{
		UE_LOG(LogWow, Log, TEXT("Story: %s %s"), UTF8_TO_TCHAR((Story ? Story->GetMission().Id.c_str() : "")), O.bWon ? TEXT("won") : TEXT("failed"));
		bWon = O.bWon;
		if (Story)
		{
			const Wow::Story::Mission& M = Story->GetMission();
			std::string Key = M.FailKey().empty() && M.Overrun() >= Wow::Story::OverrunTime ? "story.failed_overrun" : M.FailKey();
			if (bWon)
			{
				const std::vector<std::string> Ids = MissionOrder();
				const auto It = std::find(Ids.begin(), Ids.end(), M.Id);
				Wow::Story::Mission After;
				const int Next = It != Ids.end() && It + 1 != Ids.end() && LoadMission(*(It + 1), After) ? After.Chapter : 0;
				Key = Wow::Story::WonHead(M.Chapter, Next);
			}
			EndKey = Key.empty() ? FName() : FName(UTF8_TO_TCHAR(Key.c_str()));
		}
		EndAt = GetWorld()->GetTimeSeconds() + 10.0;
		if (bWon)
		{
			RecordWin();
		}
	}
}

void AWowStoryGameMode::Finish()
{
	// The next mission once won (the same again once lost), on its map if the project has a level
	// of that name under /Game/Maps, else on this one.
	const std::vector<std::string> Ids = MissionOrder();
	const Wow::Story::Mission& M = Story->GetMission();
	std::string Next = M.Id;
	if (bWon)
	{
		// The first the mission's player has not done yet (by the order), else the one after this.
		std::vector<std::string> Done = {M.Id};
		if (const TArray<FString>* Had = DoneBy.Find(First))
		{
			for (const FString& D : *Had)
			{
				Done.push_back(TCHAR_TO_UTF8(*D));
			}
			Next = Wow::Story::NextId(Ids, Done);
		}
		else
		{
			const auto It = std::find(Ids.begin(), Ids.end(), M.Id);
			Next = It != Ids.end() && It + 1 != Ids.end() ? *(It + 1) : M.Id;
		}
	}
	FString MapName = UGameplayStatics::GetCurrentLevelName(this);
	Wow::Story::Mission NextM;
	if (LoadMission(Next, NextM))
	{
		// (By the data's name, "riyadh_olaya"; the level is RiyadhOlaya.)
		TArray<FString> Words;
		FString(UTF8_TO_TCHAR(NextM.Map.c_str())).ParseIntoArray(Words, TEXT("_"));
		FString Level = TEXT("/Game/Maps/");
		for (FString& Word : Words)
		{
			Word[0] = FChar::ToUpper(Word[0]);
			Level += Word;
		}
		if (FPackageName::DoesPackageExist(Level))
		{
			MapName = Level;
		}
	}
	GetWorld()->ServerTravel(MapName + TEXT("?game=story?mission=") + UTF8_TO_TCHAR(Next.c_str()));
}

void AWowStoryGameMode::TickPlay(float DeltaSeconds)
{
	Super::TickPlay(DeltaSeconds);
	if (!Story)
	{
		return;
	}
	if (EndAt >= 0.0)
	{
		if (GetWorld()->GetTimeSeconds() >= EndAt)
		{
			EndAt = 1.0e30;  // (once)
			Finish();
		}
		return;
	}
	const AController* Me = Hero();
	const AWowCharacter* Body = Me ? Cast<AWowCharacter>(Me->GetPawn()) : nullptr;
	const bool bAlive = Body && Body->IsAlive();
	const Wow::Vec3 Feet = Body ? Body->CurrentPose().Feet : Wow::Vec3{};
	const UWowWeaponComponent* W = Body ? Body->GetWeapon() : nullptr;
	Carry(Story->Tick(DeltaSeconds, Places, Feet, bAlive, W && W->IsUseHeld(), EnemiesNow(), Spotted()));
	// The one to keep alive patches itself up out of the fire.
	const int32 Ward = Story->GetMission().EscortAlly();
	const TWeakObjectPtr<AWowBotController>* Bot = FriendIds.IsValidIndex(Ward) ? Bots.Find(FriendIds[Ward]) : nullptr;
	const AWowCharacter* Him = Bot && Bot->IsValid() ? Cast<AWowCharacter>((*Bot)->GetPawn()) : nullptr;
	if (Him && Him->IsAlive() && Him->GetVitals())
	{
		UWowVitalsComponent* V = Him->GetVitals();
		V->HealTo(static_cast<float>(Story->Mend(DeltaSeconds, V->GetHealth())));
	}
}

std::vector<Wow::Story::Enemy> AWowStoryGameMode::EnemiesNow() const
{
	const AController* Me = Hero();
	const AWowCharacter* Body = Me ? Cast<AWowCharacter>(Me->GetPawn()) : nullptr;
	std::vector<Wow::Story::Enemy> Out;
	for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
	{
		const AWowCharacter* E = B.Value.IsValid() ? Cast<AWowCharacter>(B.Value->GetPawn()) : nullptr;
		if (!Story->IsEnemy(B.Key))
		{
			continue;
		}
		Wow::Story::Enemy Foe{B.Key, E ? E->CurrentPose().Feet : Wow::Vec3{}, E && E->IsAlive()};
		// A clear line matters only to a rescue's guards.
		const Wow::Story::Step* St = Story->GetMission().Current();
		if (St && St->K == Wow::Story::Kind::Rescue && E && Body)
		{
			FHitResult Wall;
			Foe.bInSight = !GetWorld()->LineTraceSingleByObjectType(Wall, Body->EyeLocation(), E->EyeLocation(),
				FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects));
		}
		Out.push_back(Foe);
	}
	return Out;
}

bool AWowStoryGameMode::Spotted() const
{
	const AController* Me = Hero();
	const AWowCharacter* Body = Me ? Cast<AWowCharacter>(Me->GetPawn()) : nullptr;
	const AWowPlayerState* PS = Me ? Me->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!Story->GetMission().Unseen() || !Body || !Body->IsAlive() || !PS)
	{
		return false;
	}
	const Wow::Vec3 Feet = Body->CurrentPose().Feet;
	for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
	{
		const AWowCharacter* E = B.Value.IsValid() ? Cast<AWowCharacter>(B.Value->GetPawn()) : nullptr;
		const Wow::Ai::Brain* Brain = E && E->IsAlive() && Story->IsEnemy(B.Key) ? B.Value->GetBrain() : nullptr;
		if (!Brain)
		{
			continue;
		}
		// It has made him out, it fights him, or it has gone to look where it heard him (his shot).
		if (B.Value->GetNotice().IsFull() || (Brain->Mode == Wow::Ai::State::Combat && Brain->Target == PS->MatchId))
		{
			return true;
		}
		if (Brain->Mode == Wow::Ai::State::Investigate
			&& FMath::Square(Brain->LastKnown.X - Feet.X) + FMath::Square(Brain->LastKnown.Z - Feet.Z) <= FMath::Square(Wow::Story::HeardNear))
		{
			return true;
		}
	}
	return false;
}

bool AWowStoryGameMode::BotGoal(const AController* Bot, FVector& Out) const
{
	if (!Story)
	{
		return false;
	}
	const int32 Id = IdOf(Bot);
	if (Id == 0)
	{
		return false;
	}
	const AController* Me = Hero();
	const APawn* HeroBody = Me ? Me->GetPawn() : nullptr;
	const Wow::Story::Step* St = Story->GetMission().Current();
	// A sentry of a stealth step stands at its post.
	if (const Wow::Vec3* Post = Story->PostOf(Id))
	{
		Out = WowConvert::ToUnreal(*Post);
		return true;
	}
	if (FriendIds.Contains(Id))
	{
		// A captive stays where it is held until it is reached.
		if (FriendIds.IndexOfByKey(Id) == Story->GetMission().Captive())
		{
			Out = CaptiveAt();
			return true;
		}
		// Those who come along keep with the player while there is nothing to hold; else the place.
		const bool bWalking = St && (St->K == Wow::Story::Kind::Goto || St->K == Wow::Story::Kind::Clear || St->K == Wow::Story::Kind::Extract
			|| St->K == Wow::Story::Kind::Search || St->K == Wow::Story::Kind::Rescue);
		if (Story->GetMission().bAlliesFollow && bWalking && HeroBody)
		{
			Out = HeroBody->GetActorLocation() + HeroBody->GetActorRightVector() * (FriendIds.IndexOfByKey(Id) == 0 ? 160.0 : -160.0);
			return true;
		}
		Out = PlaceAt("landmark");
		return true;
	}
	// Enemies: the step's place; the player once only stragglers are left (or a rescue's guards are
	// called), and on the way out (they are after the player, not the car).
	if (HeroBody && St && (St->K == Wow::Story::Kind::Extract || Story->StragglersCome(EnemiesNow())))
	{
		Out = HeroBody->GetActorLocation();
		return true;
	}
	Out = PlaceAt(Story->Place());
	return true;
}

void AWowStoryGameMode::SyncModeState()
{
	AWowGameState* GS = GetGameState<AWowGameState>();
	if (!GS || !Story)
	{
		return;
	}
	const Wow::Story::Mission& M = Story->GetMission();
	GS->StoryState = static_cast<int32>(M.GetState());
	GS->StoryStep = static_cast<int32>(M.StepIndex());
	GS->StoryHoldLeft = static_cast<float>(M.HoldLeft());
	const Wow::Story::Step* St = M.Current();
	GS->StoryObjective = St ? FName(UTF8_TO_TCHAR(St->Objective.c_str())) : NAME_None;
	GS->StoryTarget = PlaceAt(Story->Place());
	const bool bPlaying = M.GetState() == Wow::Story::State::Playing;
	const bool bSearch = bPlaying && St && St->K == Wow::Story::Kind::Search;
	GS->StoryFound = bSearch ? M.FoundCount() : 0;
	GS->StoryCount = bSearch ? St->Count : 0;
	GS->StoryLimitLeft = bPlaying ? static_cast<float>(M.LimitLeft()) : 0.f;
	GS->bStoryUnseen = M.Unseen();
	GS->StoryNotice = 0.f;
	for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
	{
		const APawn* Sentry = GS->bStoryUnseen && B.Value.IsValid() ? B.Value->GetPawn() : nullptr;
		if (Sentry && B.Value->GetNotice().Share() > GS->StoryNotice)
		{
			GS->StoryNotice = static_cast<float>(B.Value->GetNotice().Share());
			GS->StoryNoticeFrom = Sentry->GetActorLocation();
		}
	}
	GS->StoryEnd = EndKey;
	// The marker: the nearest point of a search not yet found, or the nearest of the last enemies
	// (a square to clear, a rescue's guards).
	const AController* Me = Hero();
	const APawn* HeroBody = Me ? Me->GetPawn() : nullptr;
	if (!HeroBody || !bPlaying || !St)
	{
		return;
	}
	double Best = TNumericLimits<double>::Max();
	const auto Nearer = [&](const FVector& At) {
		const double D = FVector::Dist(At, HeroBody->GetActorLocation());
		if (D < Best)
		{
			Best = D;
			GS->StoryTarget = At;
		}
	};
	if (bSearch)
	{
		for (size_t I = 0; I < Story->SearchPoints().size(); ++I)
		{
			if (!M.IsFound(static_cast<int>(I)))
			{
				Nearer(WowConvert::ToUnreal(Story->SearchPoints()[I]));
			}
		}
	}
	else if (Story->StragglersCome(EnemiesNow()))
	{
		for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
		{
			const AWowCharacter* E = B.Value.IsValid() ? Cast<AWowCharacter>(B.Value->GetPawn()) : nullptr;
			if (E && E->IsAlive() && Story->IsEnemy(B.Key))
			{
				Nearer(E->GetActorLocation());
			}
		}
	}
}
