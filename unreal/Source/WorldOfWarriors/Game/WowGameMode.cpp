#include "Game/WowGameMode.h"

#include "AI/WowBotController.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerStart.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "TimerManager.h"
#include "UI/WowHUD.h"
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
	Wow::MatchRules R;
	R.TeamSize = TeamSize;
	R.ScoreLimit = ScoreLimit;
	R.TimeLimit = TimeLimit;
	R.Warmup = Warmup;
	R.Results = Results;
	R.RespawnTime = RespawnTime;
	R.bFriendlyFire = bFriendlyFire;
	Match = MakeUnique<Wow::TeamMatch>(R);
}

AWowPlayerState* AWowGameMode::StateOf(AController* C) const
{
	return C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
}

void AWowGameMode::PostLogin(APlayerController* NewPlayer)
{
	Super::PostLogin(NewPlayer);
	if (AWowPlayerState* PS = StateOf(NewPlayer))
	{
		PS->MatchId = NextPlayerId++;
		PS->Team = Match->Join(PS->MatchId);
		ById.Add(PS->MatchId, NewPlayer);
	}
	BalanceBots();
	SyncState();
}

void AWowGameMode::Logout(AController* Exiting)
{
	const AWowPlayerState* PS = StateOf(Exiting);
	// (A bot removed by BalanceBots comes through here too: it has already left the match.)
	const bool bPlayer = PS && PS->MatchId > 0;
	if (bPlayer)
	{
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
	return Match->CanDamage(A->MatchId, B->MatchId);
}

void AWowGameMode::OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With)
{
	AWowPlayerState* V = StateOf(Victim);
	AWowPlayerState* K = StateOf(Killer);
	if (Match && V)
	{
		Match->OnKill(K ? K->MatchId : V->MatchId, V->MatchId, bHead);
		UE_LOG(LogWow, Log, TEXT("%s killed by %s with %s%s"), *V->GetPlayerName(), K ? *K->GetPlayerName() : TEXT("-"),
			*With.ToString(), bHead ? TEXT(" (head)") : TEXT(""));
	}
	SyncState();
	if (Victim && CanRespawn(Victim))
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
	// A start tagged with the player's team ("Team0" / "Team1"), else any; the one furthest from
	// living enemies.
	const AWowPlayerState* PS = StateOf(Player);
	const FName Tag = PS && PS->Team >= 0 ? FName(*FString::Printf(TEXT("Team%d"), PS->Team)) : NAME_None;
	APlayerStart* Best = nullptr;
	double BestScore = -1.0;
	for (TActorIterator<APlayerStart> It(GetWorld()); It; ++It)
	{
		APlayerStart* Start = *It;
		if (Tag != NAME_None && Start->PlayerStartTag != NAME_None && Start->PlayerStartTag != Tag)
		{
			continue;
		}
		double Nearest = 1e12;
		for (TActorIterator<AWowCharacter> C(GetWorld()); C; ++C)
		{
			const AWowPlayerState* Other = C->GetPlayerState<AWowPlayerState>();
			if (C->IsAlive() && Other && PS && Other->Team != PS->Team)
			{
				Nearest = FMath::Min(Nearest, FVector::Dist(C->GetActorLocation(), Start->GetActorLocation()));
			}
		}
		if (Nearest > BestScore)
		{
			BestScore = Nearest;
			Best = Start;
		}
	}
	return Best ? Best : Super::ChoosePlayerStart_Implementation(Player);
}

void AWowGameMode::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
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
	SyncState();
}

void AWowGameMode::OnPhaseStarted(int32 Phase)
{
	if (Phase == static_cast<int32>(Wow::TeamMatch::Phase::Playing))
	{
		OnPlayStarted();
	}
	// A new match: everyone back to a start with full kit.
	if (Phase == static_cast<int32>(Wow::TeamMatch::Phase::Warmup))
	{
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
	GS->Clock = static_cast<float>(FMath::Max(0.0, Match->Clock));
	GS->ScoreTeam0 = Match->Scores[0];
	GS->ScoreTeam1 = Match->Scores[1];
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
			PS->Team = Match->TeamFor(Pair.Key);
		}
	}
}
