// The match modes beyond the team match (the rules in WowMatch / WowLoot):
//   AWowCombatOpGameMode: PUBG's combat operation: everyone drops from a plane (free fall, then
//     a parachute), starts with a pistol, loots the houses; a shrinking circle hurts outside, no
//     coming back, the last team standing wins.
//   AWowDominationGameMode: Call of Duty's Domination: three flags, held flags earn the points.
//   AWowLifeGameMode: Life mode's world: hunger, thirst and fatigue on, campfires, wells, palms;
//     a death evacuates the body to base (a start tagged "Base"), costs 20% of the money (through
//     the backend, once per death), and keeps the gear.
//   AWowHardpointGameMode: Call of Duty's Hardpoint: one zone that moves every minute; a team
//     alone in it earns a point a second.
#pragma once

#include "CoreMinimal.h"
#include "Game/WowGameMode.h"
#include "Rules/WowCombat.h"
#include "Rules/WowLife.h"
#include "Rules/WowLiving.h"
#include "Rules/WowMatch.h"
#include "Templates/UniquePtr.h"

#include "WowModes.generated.h"

enum class EWowSettled : uint8;  // Game/WowBackendSubsystem.h

class AWowCaravan;
class AWowCaravanRoute;
class AWowCharacter;
class AWowPlane;
class AWowPlayerController;

UCLASS()
class WORLDOFWARRIORS_API AWowCombatOpGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowCombatOpGameMode();

	// The fighting area on the ground (Unreal X/Y, cm): the first circle holds all of it.
	UPROPERTY(EditAnywhere, Category = "Wow")
	FBox2D FightArea = FBox2D(FVector2D(-18000.0, -18000.0), FVector2D(18000.0, 18000.0));

	// Actors with this tag are where the loot lies at the start of a round. A map with none has its
	// places found as the round starts: by the houses' walls and out in the open, on walkable ground.
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName LootSpotTag = FName(TEXT("LootSpot"));

	// How many square metres of the area there are to one of those places.
	UPROPERTY(EditAnywhere, Category = "Wow")
	float LootSpread = 520.f;

	// The long guns found in the houses (weapon rows; none: every long gun in the table).
	UPROPERTY(EditAnywhere, Category = "Wow")
	TArray<FName> LootGuns;

	// Start each round in the plane over the area (off: on the ground at the player starts). The
	// warm-up is the boarding: it ends as soon as everyone is in the hold.
	UPROPERTY(EditAnywhere, Category = "Wow")
	bool bDropFromPlane = true;

	// How far outside the area the desert strip lies (cm), and how high over the area's ground (its
	// low plateau stands clear of the dunes).
	UPROPERTY(EditAnywhere, Category = "Wow")
	float StripFar = 260000.f;
	UPROPERTY(EditAnywhere, Category = "Wow")
	float StripHigh = 2400.f;

	virtual void OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With) override;
	virtual void RestartPlayer(AController* NewPlayer) override;
	virtual void Tick(float DeltaSeconds) override;
	// A bot with no long gun goes for the nearest; else to a place in the circle, moving on in it.
	virtual bool BotGoal(const AController* Bot, FVector& Out) const override;
	// As PUBG's squads: a first fall only knocks a soldier down while one of his own still stands to
	// come for him; when none does any more, those who are down are out.
	virtual bool MateStands(const AWowCharacter* Soldier) const override;
	virtual void OnSoldierKnocked(AWowCharacter* Soldier) override;

protected:
	virtual bool CanRespawn(AController* /*C*/) const override { return false; }
	virtual bool MayChooseGun() const override { return false; }  // (guns are found)
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;

private:
	TUniquePtr<Wow::ShrinkingZone> Zone;
	// This round's plane, waiting on its strip (made the first time somebody is to board).
	AWowPlane* PlaneOfRound();
	// `C`'s new body behind the ramp (or, the plane gone already, in its seat).
	void Board(AController* C);
	// The ramp up and away; anyone still outside is in its seat.
	void StartPlane();
	// Anyone still aboard near the far edge runs out, and at it is put out.
	void TickPlane();
	void StripGuns(AWowCharacter* Soldier) const;
	TArray<FVector> FindSpots(uint64 Seed) const;
	TWeakObjectPtr<AWowPlane> Plane;
	int32 PlaneRound = -1;
	int32 InFile = 0;
	double AboardFor = 0.0;
	double AreaGround = 0.0;
	static constexpr double BoardingTime = 24.0;
};

UCLASS()
class WORLDOFWARRIORS_API AWowDominationGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowDominationGameMode();

	UPROPERTY(EditAnywhere, Category = "Wow")
	FBox2D FightArea = FBox2D(FVector2D(-9000.0, -6000.0), FVector2D(9000.0, 6000.0));

protected:
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;
	virtual bool BotGoal(const AController* Bot, FVector& Out) const override;

private:
	TUniquePtr<Wow::Domination> Flags;
	double FloorZ = 0.0;
};

UCLASS()
class WORLDOFWARRIORS_API AWowHardpointGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowHardpointGameMode();

	UPROPERTY(EditAnywhere, Category = "Wow")
	FBox2D FightArea = FBox2D(FVector2D(-9000.0, -6000.0), FVector2D(9000.0, 6000.0));

protected:
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;
	virtual bool BotGoal(const AController* Bot, FVector& Out) const override;

private:
	TUniquePtr<Wow::Hardpoint> Zone;
	double FloorZ = 0.0;
};

UCLASS()
class WORLDOFWARRIORS_API AWowLifeGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowLifeGameMode();

	virtual void InitGameState() override;
	virtual void BeginPlay() override;
	virtual void SetPlayerDefaults(APawn* PlayerPawn) override;
	virtual bool MayChooseGun() const override { return false; }  // (what he owns)
	virtual void OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With) override;
	virtual AActor* ChoosePlayerStart_Implementation(AController* Player) override;
	virtual void Logout(AController* Exiting) override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
	virtual void RestartPlayer(AController* NewPlayer) override;
	virtual void PostLogin(APlayerController* NewPlayer) override;
	// A death's respawn timer: not for a body that lives again already (started over meanwhile).
	virtual void Respawn(AController* C) override;
	virtual void OnBodyKilled(AWowCharacter* Body, AController* Killer) override;
	virtual void OnJobDelivered(AWowCharacter* Who, const Wow::Jobs::Outcome& Out) override;
	virtual FString OnBuy(AWowCharacter* Who, const Wow::Shop::Offer& Offer) override;
	virtual FString OnSell(AWowCharacter* Who, const Wow::Shop::Offer& Offer) override;
	virtual FString OnEscortStart(AWowCharacter* Who, const Wow::Escort::Def& Def) override;
	virtual bool BotGoal(const AController* Bot, FVector& Out) const override;
	// A raider fights its caravan's escort, whoever comes near the caravan and whoever shot at it in
	// the last 20 s, no one else (not a passer-by, not a body a logout left).
	virtual bool BotMayTarget(const AController* Bot, const AWowCharacter* Other) const override;
	static constexpr double RaiderInterest = 4000.0;  // cm around the caravan
	// Only players come back (raiders do not).
	virtual bool CanRespawn(AController* C) const override;

	// The caravan an escort moves (a Blueprint child with its look).
	UPROPERTY(EditAnywhere, Category = "Wow")
	TSubclassOf<AWowCaravan> CaravanClass;
	// Anyone can hurt anyone (no teams in the world), once play is on.
	virtual bool CanDamage(AController* Shooter, AController* Victim) const override;
	// Life mode trains on game and on raiders (bots), never on other players.
	virtual bool IsTrainingTarget(AController* Attacker, AActor* Target) const override;
private:
	// Each world day (24 real minutes at the default time scale), every shop's purse is brought back
	// up to the balance's floor (once a day and shop across all servers: the reward's id is the shop
	// and the day). A shop is done for the day only once its balance was read and nothing of its was
	// still waiting to be sent (a sale queued but not yet written would read as too little: an overpay).
	void TopUpPurses();
	TMap<FString, int32> PurseDays;  // shop -> the day it was last seen to
	TSet<FString> PurseReading;      // shops with a read in flight
	double PurseLookAt = 0.0;
public:
	virtual bool OnGathered(AWowCharacter* Who, FName Source, int32 Day, const std::map<std::string, int>& Before,
		const std::map<std::string, int>& After) override;

	// Living World (docs/LIVING_WORLD.md): `PC` said `Text` to person `Npc`. Checked here (near
	// them, not fighting, not too fast, a character the backend knows), sent to the backend, and
	// the answer (and any mission card) sent back to the player.
	void LivingSay(AWowPlayerController* PC, FName Npc, const FString& Text);
	// `PC` took (or turned down) the mission card last offered.
	void LivingAnswer(AWowPlayerController* PC, const FString& MissionId, bool bAccept);
	// `PC` gave up its mission from a conversation (nothing paid; the backend is told).
	void LivingAbandon(AWowPlayerController* PC);
	virtual void OnAnimalKilled(AController* Killer, FName Animal) override;
	virtual bool OnJobPointUsed(AWowCharacter* Who, FName Point) override;
	virtual void OnPersonUsed(AWowCharacter* Who, FName Npc) override;

	// Server: `C`'s body is leaving (a death, a logout): its gear is kept for its next body, and
	// what changed in its supplies is sent.
	void KeepGear(const AController* C);
	// Server: `C` is leaving the game. Its gear and its state (health, hunger, thirst, fatigue) are
	// kept, and a living body stays in the world, uncontrolled and killable, for LingerSeconds (a
	// logout is no escape from a fight or from thirst). True: the body was kept (unpossessed).
	bool Leave(AController* C);
	static constexpr double LingerSeconds = 30.0;

	// Where the evacuated come back.
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName BaseTag = FName(TEXT("Base"));

protected:
	virtual void ApplyRecordMidPlay(APawn* Body) override;
	virtual void TickPlay(float DeltaSeconds) override;

private:
	// What a character keeps between bodies (a death, a reconnect) and how its supplies follow
	// the backend's items (the backend is the truth: a body takes its items, then sends its changes).
	struct FKeep
	{
		FString CharacterId;           // empty: a guest (nothing in the backend)
		bool bBody = false;            // a body's gear is stored
		TMap<FString, int32> Supplies;
		double FlaskMl = 0.0;
		float Vest = 0.f;
		float Helmet = 0.f;
		TOptional<Wow::Loadout::Kit> Kit;
		Wow::Escort::Run Escort;  // a caravan escorted (and the day's escorts)
		Wow::Jobs::Run Job;  // a parcel carried (kept through a logout; a death loses it first)
		// Living World: the mission from a conversation, the card last offered (not taken yet), when
		// the last line was sent, and whether its answer is still awaited.
		Wow::Living::Run Living;
		TOptional<Wow::Living::Card> LivingOffer;
		double LivingLineAt = -100.0;
		bool bLivingWaiting = false;
		// A talk step just done at a person: who, who sent the player, and the step's line (told to
		// that person with the player's next line to them).
		FName VisitNpc;
		FString VisitFrom;
		FString VisitWhy;
		int32 LivingVoiceLine = 0;  // the spoken lines sent (the player puts each one's parts together)
		// The spoken line on its way to the player: its parts, the next to send, the person, the line.
		TArray<TArray<uint8>> VoiceOut;
		int32 VoiceNext = 0;
		FName VoiceNpc;
		int32 VoiceOutLine = 0;
		// The body's state, kept through a logout (not a death: the evacuated are looked after).
		bool bVitals = false;
		double Health = 0.0;
		double Fatigue = 0.0;
		double Hunger = 0.0;
		double Thirst = 0.0;
		double BleedRate = 0.0;
		bool bLegWound = false;
		bool bArmWound = false;
		Wow::Life::Daily Daily;
		TArray<FName> TakenToday;
		int32 TakenDay = -1;
		// What the backend has been told of its items, and the body whose supplies follow it
		// (only that body's changes are sent).
		TOptional<std::map<std::string, int>> Written;
		TWeakObjectPtr<APawn> Synced;
		// When to read the backend's items again (< 0: not needed), and whether a read is out.
		double BaselineAt = -1.0;
		bool bReading = false;
		// When to read its money for the HUD (< 0: not needed; it waits for the money lane).
		double MoneyAt = -1.0;
		bool bMoneyReading = false;
		// This server's claim on the character (one server at a time): held, being asked, next renewal.
		bool bClaimed = false;
		bool bClaiming = false;
		double ClaimAt = -1.0;
		// Its state between servers (backend schema 9): the version read (< 0: not read yet: no
		// save before it is), a read or save out, when to save, a save due (it is leaving), and the
		// text last saved (nothing new: no save).
		int32 LifeVersion = -1;
		int32 ClaimGen = 0;          // bumped on each fresh claim (an older load's answer is ignored)
		bool bLastWasMine = true;    // the latest fresh claim's answer: this server held it last
		double ClaimedAt = -1.0;     // when the last claim the backend confirmed was asked
		double ClaimAskedAt = -1.0;
		double RetryAt = -1.0;       // a failed save is not sent again before this
		FString RefusedText;         // the state the backend refused (not sent again)
		bool bChangedSinceClaim = false;  // died or took an escort before the load came: keep this
		double LoadRetry = 5.0;
		bool bLifeLoading = false;
		bool bLifeSaving = false;
		bool bSaveDue = false;
		double SaveAt = -1.0;
		FString LastSaved;
	};
	TMap<FString, FKeep> Kept;
	// Caravans on their way, by the escort's key: the caravan, its route, its raiders, and when the
	// leftovers go once it is over.
	struct FEscortLive
	{
		TWeakObjectPtr<AWowCaravan> Caravan;
		TWeakObjectPtr<AWowCaravanRoute> Route;
		TArray<TWeakObjectPtr<AController>> Raiders;
		double EndAt = -1.0;
	};
	TMap<FString, FEscortLive> Escorts;
	TMap<const AController*, FString> RaiderOf;
	static constexpr int32 RaiderTeam = 99;
	static constexpr int32 MaxRaiders = 24;
	void StepEscorts(float DeltaSeconds);
	void SpawnRaiders(const FString& Key, int32 Count, int32 Wave);
	void EndEscort(const FString& Key);
	void ToastTo(const FString& Key, const TCHAR* Toast, int32 Number = 0) const;
	// Living World: what a mission's step means (the backend told, the toast, the HUD), the HUD's
	// copy of the mission, the deadlines, and a clear's raiders (held at the place, theirs to fight).
	void LivingOutcome(const FString& Key, const Wow::Living::Outcome& O);
	AWowPlayerController* PlayerOf(const FString& Key) const;
	void PublishLiving(const FString& Key);
	// Whether this level has what the step needs (its job points, its escort's post, its person).
	bool StepPlayable(const Wow::Living::Step& S) const;
	void StepLiving();
	// A spoken line goes to its player a part a tick (an RPC's array may hold 2048 bytes, and a
	// burst would fill the channel's reliable buffer and drop the connection).
	void StepVoices();
	static constexpr int32 VoicePartBytes = 1536;
	static constexpr int32 VoiceMaxBytes = 400000;
	// 1: its raiders are out; 0: none could be spawned now (the cap: try again); -1: no such place.
	int32 StartClear(const FString& Key, const Wow::Living::Step& Card);
	void EndClear(const FString& Key);
	struct FClearLive
	{
		FVector Place = FVector::ZeroVector;
		TArray<TWeakObjectPtr<AController>> Raiders;
	};
	TMap<FString, FClearLive> Clears;
	TMap<const AController*, FString> ClearRaiderOf;
	double LivingCheckAt = 0.0;
	// Purchases sent and not yet answered (lost with a restart: the next body reads the backend's).
	Wow::Shop::Pending Purchases;
	void HandOver(const FString& Key, const Wow::Shop::Pending::Order& Order, const TCHAR* Toast);
	// Bodies left behind by a logout, by key, and when they go.
	struct FLinger
	{
		TWeakObjectPtr<AWowCharacter> Body;
		double Until = 0.0;
	};
	TMap<FString, FLinger> Lingering;
	void KeepBody(const FString& Key, const FString& CharacterId, const AWowCharacter* Body);
	void EndLinger(const FString& Key);
	// The character's body: its player's, else the one a logout left behind.
	AWowCharacter* AnyBodyOf(const FString& Key) const;
	// The keep key of an outbox lane ("char:<id>" and "items:<id>" are both the character's).
	static FString KeyOfLane(const FString& Lane);
	static FString ItemsLane(const FString& CharacterId) { return TEXT("items:") + CharacterId; }
	double SyncLeft = 0.0;
	static constexpr double SyncEvery = 2.0;
	// The character's key, "char:<id>" (the backend id named at login: the same through a
	// reconnect, before its record has loaded), else the player's net id or name for a guest.
	static FString KeyOf(const AController* C);
	static FString CharacterIdOf(const AController* C);
	// `bSupplies` false: everything but the supplies (those are the backend's items, read apart).
	void ApplyKeep(const FKeep& K, AWowCharacter* Soldier, bool bSupplies = true);
	// The state between servers: written from what is kept, read into it; loaded once claimed, saved
	// every SaveEvery and when the character leaves.
	static FString LifeText(const FKeep& K, int32 Today);
	static bool ReadLife(const FString& Text, FKeep& K);
	void LoadLife(const FString& Key, bool bWasMine, int32 Gen);
	int32 Today() const;
	void SaveLives();
	static constexpr double SaveEvery = 60.0;
	void SyncSupplies(const AController* C);
	// Reads the backend's items for the characters that need them (once their queued changes are in).
	void ReadBaselines();
	void ReadMoney();
	void KeepClaims();
	// `C` may not play this character here (held by another server): its body goes, unkept.
	void Refuse(APlayerController* C, const TCHAR* Why);
	// The character played on another server since: drop what is kept here and give it a new body.
	void StartOver(const FString& Key);
	static constexpr int32 ClaimTtl = 60;
	static constexpr double ClaimEvery = 20.0;
	APawn* BodyOf(const FString& Key) const;
	void OnEntrySettled(const FString& Id, const FString& Lane, EWowSettled How);
};
