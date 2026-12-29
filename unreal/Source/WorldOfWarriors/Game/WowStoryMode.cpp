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
	if (Places.find("landmark") == Places.end())
	{
		UE_LOG(LogWow, Warning, TEXT("Story: the level has no AWowStoryPlace named 'landmark'"));
	}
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
	// Sides, not a match's ids: no friendly fire.
	return !A || !B || A->Team != B->Team || Shooter == Victim;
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

TArray<FVector> AWowStoryGameMode::SpotsAround(const FVector& At, double Near, double Far, int32 N) const
{
	TArray<FVector> Out;
	for (int32 I = 0; I < N; ++I)
	{
		const double Angle = 2.0 * PI * (static_cast<double>(I) + FMath::FRand() * 0.5) / FMath::Max(1, N);
		const double Dist = FMath::Lerp(Near, Far, FMath::FRand()) * 100.0;
		FVector P = At + FVector(FMath::Cos(Angle) * Dist, FMath::Sin(Angle) * Dist, 0.0);
		FHitResult Ground;
		// (As far up and down as a steep hill goes on the way there.)
		const FVector Up(0.0, 0.0, FMath::Max(3000.0, Dist));
		if (GetWorld()->LineTraceSingleByObjectType(Ground, P + Up, P - Up,
				FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
		{
			P = Ground.ImpactPoint;
		}
		Out.Add(P + FVector(0.0, 0.0, 100.0));
	}
	return Out;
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
			const int32 Id = SpawnBot(0, Meet + FVector(100.0, 150.0 * I - 75.0, 100.0), 1.f);
			if (Id != 0)
			{
				FriendIds.Add(Id);
			}
		}
	}
	if (O.Spawn > 0 && Story)
	{
		for (const FVector& P : SpotsAround(PlaceAt(O.SpawnAt), O.SpawnNear, O.SpawnFar, O.Spawn))
		{
			const int32 Id = SpawnBot(1, P, static_cast<float>(Wow::Story::EnemySkill));
			if (Id != 0)
			{
				Story->Sent(Id);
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
	FString Order;
	FFileHelper::LoadFileToString(Order, *(FPaths::ProjectContentDir() / TEXT("Data/Story/order.txt")));
	TArray<FString> Lines;
	Order.ParseIntoArrayLines(Lines);
	std::vector<std::string> Ids;
	for (FString& L : Lines)
	{
		L.TrimStartAndEndInline();
		Ids.push_back(TCHAR_TO_UTF8(*L));
	}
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
	std::string Error;
	FString Text;
	if (FFileHelper::LoadFileToString(Text, *(FPaths::ProjectContentDir() / TEXT("Data/Story") / (FString(UTF8_TO_TCHAR(Next.c_str())) + TEXT(".story"))))
		&& Wow::Story::Parse(TCHAR_TO_UTF8(*Text), NextM, Error))
	{
		const FString Level = TEXT("/Game/Maps/") + FString(UTF8_TO_TCHAR(NextM.Map.c_str()));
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
	std::vector<Wow::Story::Enemy> Enemies;
	for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
	{
		const AWowCharacter* E = B.Value.IsValid() ? Cast<AWowCharacter>(B.Value->GetPawn()) : nullptr;
		if (Story->IsEnemy(B.Key))
		{
			Enemies.push_back({B.Key, E ? E->CurrentPose().Feet : Wow::Vec3{}, E && E->IsAlive()});
		}
	}
	Carry(Story->Tick(DeltaSeconds, Places, Feet, bAlive, W && W->IsUseHeld(), Enemies));
}

bool AWowStoryGameMode::BotGoal(const AController* Bot, FVector& Out) const
{
	if (!Story)
	{
		return false;
	}
	int32 Id = 0;
	for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
	{
		if (B.Value.Get() == Bot)
		{
			Id = B.Key;
			break;
		}
	}
	if (Id == 0)
	{
		return false;
	}
	const AController* Me = Hero();
	const APawn* HeroBody = Me ? Me->GetPawn() : nullptr;
	const Wow::Story::Step* St = Story->GetMission().Current();
	if (FriendIds.Contains(Id))
	{
		// Those who come along keep with the player while there is nothing to hold; else the place.
		const bool bWalking = St && (St->K == Wow::Story::Kind::Goto || St->K == Wow::Story::Kind::Clear || St->K == Wow::Story::Kind::Extract);
		if (Story->GetMission().bAlliesFollow && bWalking && HeroBody)
		{
			Out = HeroBody->GetActorLocation() + HeroBody->GetActorRightVector() * (FriendIds.IndexOfByKey(Id) == 0 ? 160.0 : -160.0);
			return true;
		}
		Out = PlaceAt("landmark");
		return true;
	}
	// Enemies: the step's place, or the player once only stragglers are left.
	if (HeroBody && St && St->K == Wow::Story::Kind::Clear)
	{
		std::vector<Wow::Story::Enemy> Alive;
		for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
		{
			const AWowCharacter* E = B.Value.IsValid() ? Cast<AWowCharacter>(B.Value->GetPawn()) : nullptr;
			Alive.push_back({B.Key, Wow::Vec3{}, E && E->IsAlive()});
		}
		if (Story->StragglersCome(Alive))
		{
			Out = HeroBody->GetActorLocation();
			return true;
		}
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
	// The last of a square to clear: the marker shows the nearest of them.
	const AController* Me = Hero();
	const APawn* HeroBody = Me ? Me->GetPawn() : nullptr;
	if (HeroBody && St && St->K == Wow::Story::Kind::Clear)
	{
		std::vector<Wow::Story::Enemy> Alive;
		double Best = TNumericLimits<double>::Max();
		FVector Nearest = GS->StoryTarget;
		for (const TPair<int32, TWeakObjectPtr<AWowBotController>>& B : Bots)
		{
			const AWowCharacter* E = B.Value.IsValid() ? Cast<AWowCharacter>(B.Value->GetPawn()) : nullptr;
			const bool bUp = E && E->IsAlive();
			Alive.push_back({B.Key, Wow::Vec3{}, bUp});
			if (bUp && Story->IsEnemy(B.Key))
			{
				const double D = FVector::Dist(E->GetActorLocation(), HeroBody->GetActorLocation());
				if (D < Best)
				{
					Best = D;
					Nearest = E->GetActorLocation();
				}
			}
		}
		if (Story->StragglersCome(Alive))
		{
			GS->StoryTarget = Nearest;
		}
	}
}
