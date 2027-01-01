// The team match on the server (the rules' Wow::TeamMatch): teams filled with bots, who may hurt
// whom, kills and scores, warm-up / play / results, respawns. Only the server has a game mode;
// clients see the match through AWowGameState and AWowPlayerState.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "Rules/WowEscort.h"
#include "Rules/WowJobs.h"
#include "Rules/WowMatch.h"
#include "Rules/WowReturns.h"
#include "Rules/WowSquad.h"
#include "Rules/WowShop.h"
#include "Rules/WowTraining.h"
#include "Templates/UniquePtr.h"

#include "WowGameMode.generated.h"

class AWowPickup;
class AWowCharacter;

class AWowBotController;
class AWowPlayerState;
class AWowStrongpoint;

UCLASS()
class WORLDOFWARRIORS_API AWowGameMode : public AGameModeBase
{
	GENERATED_BODY()
	friend class UWowNetTrial;  // (the network's trials end a match when they are through)
	friend class UWowTogether;  // (who comes in, on which side, and who comes back)

public:
	AWowGameMode();

	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	int32 TeamSize = 4;

	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	int32 ScoreLimit = 30;

	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	float TimeLimit = 480.f;

	// The squads stand ready at their starts, are told where they are and what for, and the count.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	float Warmup = 10.f;

	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	float Results = 10.f;

	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	float RespawnTime = 3.f;

	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	bool bFriendlyFire = false;

	// Fill empty places with bots.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	bool bBots = true;

	// They dress as they like out of the wardrobe (Wow::Store::OfBot), where a side is not told by its cloth.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	bool bBotsDress = false;

	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	TSubclassOf<AWowBotController> BotControllerClass;

	// How good they are (Wow::Ai::Level: 0 easy, 1 normal, 2 hard; ?bots=easy|normal|hard asks for one),
	// below 0 each as strong as a player.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	int32 BotLevel = -1;

	// The weather (Wow::Weather): 0 always clear (the team modes: the same air for both sides),
	// above 0 that world's seed (Life mode: one seed, so every server has the same sky), -1 a
	// fresh one each time the map starts (the combat operation).
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	int32 WeatherSeed = 0;

	// Each player picks his own long gun (not where guns are found, bought or issued).
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	bool bChooseWeapons = true;

	// Whether a hit from `Shooter`'s soldier on `Victim`'s does damage (phase, teams).
	virtual bool CanDamage(AController* Shooter, AController* Victim) const;
	// The share of a hit `Victim` takes (a story mission's one to keep alive takes less).
	virtual float DamageShare(const AController* /*By*/, const AController* /*Victim*/) const { return 1.f; }
	// A soldier died (from its vitals): score it, and bring the victim back after RespawnTime.
	virtual void OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With);

	virtual void InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage) override;
	virtual void InitGameState() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
	virtual void PreLogin(const FString& Options, const FString& Address, const FUniqueNetIdRepl& UniqueId, FString& ErrorMessage) override;
	virtual void PreLoginAsync(const FString& Options, const FString& Address, const FUniqueNetIdRepl& UniqueId, const FOnPreLoginCompleteDelegate& OnComplete) override;
	virtual void PostLogin(APlayerController* NewPlayer) override;
	virtual void Logout(AController* Exiting) override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void StartPlay() override;
	virtual void RestartPlayer(AController* NewPlayer) override;
	// He looks down the street he stands in, not at the wall beside him.
	virtual void FinishRestartPlayer(AController* NewPlayer, const FRotator& StartRotation) override;
	// No body could be put where he was to stand: tried again in a moment, in another place. Nobody is
	// left out of the match for a cart in the way.
	virtual void FailedToRestartPlayer(AController* NewPlayer) override;
	virtual AActor* ChoosePlayerStart_Implementation(AController* Player) override;
	virtual FString InitNewPlayer(APlayerController* NewPlayerController, const FUniqueNetIdRepl& UniqueId, const FString& Options, const FString& Portal) override;
	virtual void SetPlayerDefaults(APawn* PlayerPawn) override;
	virtual void ChangeName(AController* Other, const FString& S, bool bNameChange) override;

protected:
	// The modes' own parts (the combat operation, Domination): whether a fallen soldier comes
	// back, what happens when play starts, each tick of play.
	virtual bool CanRespawn(AController* /*C*/) const { return true; }
	virtual void OnPlayStarted() {}
	virtual void TickPlay(float /*DeltaSeconds*/) {}
	virtual void SyncModeState() {}
public:
	// Server: `Who` buys `Offer` at a stall; the toast to show now (empty: none). Only Life mode sells.
	virtual FString OnBuy(AWowCharacter* /*Who*/, const Wow::Shop::Offer& /*Offer*/) { return TEXT("toast.shop_closed"); }
	// Server: `Who` takes caravan escort `Def` at its post; the toast to show now. Only Life mode.
	virtual FString OnEscortStart(AWowCharacter* /*Who*/, const Wow::Escort::Def& /*Def*/) { return TEXT("toast.shop_closed"); }
	// Server: `Who` sells to a stall that buys `Offer`; the toast to show now.
	virtual FString OnSell(AWowCharacter* /*Who*/, const Wow::Shop::Offer& /*Offer*/) { return TEXT("toast.shop_closed"); }
	// Server: `Who` handed a parcel over in time: pay it (once, under `Out.Instance`).
	virtual void OnJobDelivered(AWowCharacter* /*Who*/, const Wow::Jobs::Outcome& /*Out*/) {}
	// Server: a body nobody controls was killed (a player's, left behind for a while after a logout).
	virtual void OnBodyKilled(AWowCharacter* /*Body*/, AController* /*Killer*/) {}
	// `Who` used job point `Point`; true when that was taken (a Living World delivery's parcel taken
	// or handed over there: the point's own job waits).
	virtual bool OnJobPointUsed(AWowCharacter* /*Who*/, FName /*Point*/) { return false; }
	// `Who` came to talk to Living World person `Npc` (Use at them).
	virtual void OnPersonUsed(AWowCharacter* /*Who*/, FName /*Npc*/) {}
	// A game animal of kind `Animal` died, by `Killer` (may be null: unknown).
	virtual void OnAnimalKilled(AController* /*Killer*/, FName /*Animal*/) {}
	// Server: `Who` gathered at `Source` on `Day` (a palm, the crate): its supplies before and after.
	// False: not given after all (taken here already: the supplies are as before).
	virtual bool OnGathered(AWowCharacter* /*Who*/, FName /*Source*/, int32 /*Day*/, const std::map<std::string, int>& /*Before*/,
		const std::map<std::string, int>& /*After*/) { return true; }

	// Server: `Who`'s body trained `Activity` (Wow::Progression::Train already applied to its sheet,
	// `Trained` after it): recorded once with the backend (the gains, the day's practice, the
	// experience) and kept on the record the next body starts from. Guests keep nothing.
	virtual void OnTrained(AController* Who, const FString& Activity, double Intensity, int32 Day, const Wow::Progression::TrainResult& R,
		const Wow::Character& Trained);
	// Server: `Who` spent a free point on `Key` (Wow::Progression::SpendPoint already applied to the
	// body's sheet, `Sheet` after it): sent once to the backend, after the training still held
	// (whose experience may have given the point), and kept on the record.
	virtual void OnPointSpent(AController* Who, Wow::Attr Key, const Wow::Character& Sheet);
	// Server: whether a hit by `Attacker` on `Target` (a soldier or a game animal) trains: game, or a
	// living, awake, controlled soldier of the other side (never a teammate, a friend in Life mode,
	// a sleeper or a body left behind). Asked before the hit lands.
	virtual bool IsTrainingTarget(AController* Attacker, AActor* Target) const;
	// The world's calendar: seconds since its epoch (the same on every server), and its day (training
	// counts its daily practice by it in every mode).
	static double WorldCalendarNow();
	static int32 WorldDay(const Wow::Balance& B);
	// The world day of a moment (unix seconds), -1 for 0 (not known).
	static int32 WorldDayAt(double UnixSeconds, const Wow::Balance& B);

	// Whether `Bot` may take `Other` for an enemy at all (Life mode's raiders keep to their caravan).
	virtual bool BotMayTarget(const AController* /*Bot*/, const AWowCharacter* /*Other*/) const { return true; }
	// Whether `Bot` stands guard and has to make `Other` out first (Wow::Ai::Notice), not at first sight.
	virtual bool BotIsWary(const AController* /*Bot*/, const AWowCharacter* /*Other*/) const { return false; }
	// Whether `Bot` stands guard over a place, and which: it looks from side to side with its back to it.
	virtual bool BotGuards(const AController* /*Bot*/, FVector& /*Place*/) const { return false; }
	// Whether a soldier out of health falls and may be raised instead of dying (the combat operation:
	// while a mate of his still stands); told when one has fallen.
	virtual bool MateStands(const AWowCharacter* /*Who*/) const { return false; }
	virtual void OnSoldierKnocked(AWowCharacter* /*Who*/) {}
	// Where a bot goes when it is not fighting: where its squad's leader sends it; false: its own patrol.
	virtual bool BotGoal(const AController* Bot, FVector& Out) const;
	// What lies about that a bot with no fight should go and get (`May`: one it has not given up on); null: nothing.
	virtual const AWowPickup* BotFetches(const AController* /*Bot*/, TFunctionRef<bool(const AWowPickup&)> /*May*/) const { return nullptr; }
	// The player a bot keeps with (he leads its four), and where it comes down from the plane (false: where it likes).
	virtual const AWowCharacter* BotLead(const AController* /*Bot*/) const { return nullptr; }
	virtual bool BotLands(const AController* /*Bot*/, Wow::Vec2& /*Out*/) const { return false; }
	// The squads stand still now (the count before a match, the result after it); `LookAt`: what they face.
	bool StandsBy(const AController* Bot, FVector& LookAt) const;

	// ---- Sides that fight as squads (Game/WowSquadPlay.cpp) ----
	// Says something on side `Side`'s radio (-1: on every side's), to its players: a key and data.
	void Radio(int32 Side, FName Key, int32 Place = -1, const FVector& At = FVector::ZeroVector, AController* By = nullptr, int32 GoodFor = -1);
	// The middle of a side's starts, on the ground.
	FVector HomeOf(int32 Side) const;
protected:
	// This mode's sides start, move, hold and come back as squads (Life mode, the story and the combat
	// operation do not).
	bool bSquadPlay = true;
	// ?demo=1: bots fill both sides with nobody there to play, and who joins only watches (tests, pictures).
	bool bDemo = false;
	// What the briefing says is to be done, by key.
	FName ModeKey = FName(TEXT("mode.tdm"));
	FName OrderKey = FName(TEXT("brief.tdm"));

	// Where each pair of `Side` is to go now. Here: the team match, from place to place and to the sound of guns.
	virtual void PairGoals(int32 Side, int32 Pairs, std::vector<Wow::Squad::Goal>& Out);
	// Where the fight is for `Side`: the fallen come back within reach of it.
	virtual FVector FightAt(int32 Side) const;
	// Seconds one who falls now waits.
	virtual double WaitFor(const AController* Victim) const;
	Wow::Squad::Goal GoalAt(const AWowStrongpoint& Place, int32 Number, bool bTake = true) const;
	// The modes' own counting: who stands within `Radius` cm of `At`.
	void Standing(const FVector& At, double Radius, int32 (&Count)[2], TArray<int32>& Who) const;

	void TickSquads(float DeltaSeconds);
	void BringBack(float DeltaSeconds);
	// A place for one who starts or comes back; false: anywhere (the old way, a player start).
	bool PlaceFor(AController* C, FTransform& Out);
	void MakeStarts(int32 Side);
	bool FindReturn(int32 Side, const TArray<FVector>& Beside, FVector& Out) const;
	FTransform Stand(const FVector& Foot, const FVector& Facing) const;
	// Whether a body can be put there, as the engine will ask when it is.
	bool HasRoom(const FTransform& At) const;

	Wow::Returns::Queue Fallen;
	TMap<int32, TArray<FTransform>> Starts;
	TMap<TWeakObjectPtr<AController>, FTransform> Given;
	// Nobody hurts one who has just come back, nor he anybody, before this time.
	TMap<TWeakObjectPtr<AController>, double> ReadyAt;
	struct FHunt
	{
		int32 Place = -1;
		double Since = 0.0;
	};
	TMap<int32, FHunt> Hunts;

	void JoinMatch(AController* C, int32 Id);

	AWowPlayerState* StateOf(AController* C) const;
	void SyncState();
	// A player's side as SyncState sets it (the match's team; Story mode: all on the player's side).
	virtual int32 TeamOf(int32 MatchId) const;
	virtual void Respawn(AController* C);

	TUniquePtr<Wow::TeamMatch> Match;
	TMap<int32, TWeakObjectPtr<AController>> ById;

protected:
	// A character's record arrived while the body is already in play: its level, skills and attributes go
	// on it; its health, needs and supplies stay (a fresh sheet mid-fight would heal it).
	void ApplyRecordMidPlay(APawn* Body);

	// Training not sent yet, by character id (Wow::Training::Pending: summed per activity, sent
	// as one event every TrainingFlushEvery seconds, when the day turns, when it would pass one
	// event's limits, when the player leaves and when the server stops; not one event per unit).
	TMap<FString, Wow::Training::Pending> PendingTraining;
	double TrainingFlushLeft = 0.0;
	static constexpr double TrainingFlushEvery = 30.0;
	// Sends `CharacterId`'s pending training (empty: everyone's).
	void FlushTraining(const FString& CharacterId = FString());
	void SendTraining(const FString& CharacterId, const Wow::Training::Batch& P);

	// This server process's tag (in the ids of what it records).
	const FString& GetServerTag() const { return ServerTag; }

	// The player plays the backend's character `Id` (its record read, then its body made from it).
	void PlayAs(AWowPlayerState* PS, const FString& Id);
	void BalanceBots();

private:
	void OnPhaseStarted(int32 Phase);
	// Results: each player's match money and experience to the backend (once per match).
	void RecordResults();
	// Reads every player's character again from the backend (after the match's events).
	void RefreshRecords();
	FTimerHandle RefreshTimer;
	int32 RefreshTries = 0;
	// The characters still to read again after the match (by id).
	TSet<FString> ToRefresh;
	// The balance a controller's body plays by (the defaults with no body).
	static const Wow::Balance& RulesFor(const AController* C);

	// This server process, in the ids of what it records (so two servers' matches never collide).
	FString ServerTag;

	int32 NextPlayerId = 1;
	int32 NextBotId = -1;
	bool bBalancing = false;
};
