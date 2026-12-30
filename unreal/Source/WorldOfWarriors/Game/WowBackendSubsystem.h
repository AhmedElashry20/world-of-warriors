// The game server's link to the backend (backend/: the API v1). Only dedicated or listen servers
// use it; game clients never talk to the backend.
//   WOW_BACKEND_URL     e.g. https://api.example/v1   (from the environment, never in the build)
//   WOW_SERVICE_TOKEN   the service token              (from the environment / secret manager)
// Without them it does nothing (a local test match keeps working).
// Economy transactions go through an outbox (the rules' Wow::Backend::Outbox): sent until the
// backend has them, retried with back-off, saved on shutdown and reloaded at start, never doubled
// (each carries its unique id).
#pragma once

#include "CoreMinimal.h"
#include "WowCompat.h"
#include "Containers/Ticker.h"
#include "Interfaces/IHttpRequest.h"
#include "Rules/WowLiving.h"
#include "Rules/WowOutbox.h"
#include "Rules/WowRules.h"
#include "Subsystems/GameInstanceSubsystem.h"

#include "WowBackendSubsystem.generated.h"

// A character as the backend keeps it.
struct FWowCharacterRecord
{
	FString Id;
	FString Name;
	Wow::Character Sheet;
	int32 Version = 0;
	// When the character was made (unix seconds; 0 not known): its age counts from that day.
	double CreatedAt = 0.0;
	// The items in the character's account (its supplies; read with it). bItems false: not read.
	TMap<FString, int32> Items;
	bool bItems = false;
};

DECLARE_DELEGATE_OneParam(FWowCharacterLoaded, const TOptional<FWowCharacterRecord>&);
// A character's account items (unset: not read).
using FWowItemCounts = TMap<FString, int32>;  // a comma inside a macro argument splits it
DECLARE_DELEGATE_OneParam(FWowItemsLoaded, const TOptional<FWowItemCounts>&);
// A claim on a character for this server: claimed (or renewed), held by another server, or no
// answer (the backend unreachable: not a refusal).
enum class EWowClaim : uint8
{
	Claimed,
	Held,
	Failed,
};
// (`bWasMine`, when claimed: this server held it last, or nobody ever did; false: another server
// did since, so whatever this server kept of the character is old.)
DECLARE_DELEGATE_TwoParams(FWowClaimed, EWowClaim, bool /*bWasMine*/);
// A Life character's state between servers (backend schema 9): its text and version (0: none
// yet); unset: not read.
struct FWowLifeState
{
	FString State;
	int32 Version = 0;
};
DECLARE_DELEGATE_OneParam(FWowLifeLoaded, const TOptional<FWowLifeState>&);
// A save: saved (the new version), stale (another version is there), not the holder, or no answer.
enum class EWowLifeSaved : uint8
{
	Saved,
	Stale,
	NotHolder,
	Refused,  // malformed or no such character: trying again will not help
	Failed,
};
DECLARE_DELEGATE_TwoParams(FWowLifeSavedDone, EWowLifeSaved, int32 /*Version*/);
// The story missions a character has done (unset: not read).
DECLARE_DELEGATE_OneParam(FWowStoryLoaded, const TOptional<TArray<FString>>&);
// A character's money as the backend holds it (unset: not read).
DECLARE_DELEGATE_OneParam(FWowMoneyLoaded, const TOptional<int64>&);

// The Living World mode (backend schema 15, docs/LIVING_WORLD.md): a person's answer to one line.
// `Error` is the backend's refusal key (living.err_locked: not paid; living.err_limit: the day's
// lines used; living.npc_busy: the model or the backend did not answer); empty when it answered.
struct FWowLivingReply
{
	FString Error;
	FString Say;           // the person's words, or a string key when `bCanned`
	bool bCanned = false;
	TOptional<Wow::Living::Card> Card;  // a mission the backend accepted from the conversation
	int32 Used = 0;
	int32 Limit = 0;
	// The line's recording to ask for (LivingVoice), when the people are voiced (empty: not).
	FString Voice;
};
DECLARE_DELEGATE_OneParam(FWowLivingTalked, const FWowLivingReply&);
// A spoken line as the backend sends it (a WVA1 stream: Wow::Voice::Decode); unset: none.
DECLARE_DELEGATE_OneParam(FWowVoiceLoaded, const TOptional<TArray<uint8>>&);

// How a queued entry ended.
enum class EWowSettled : uint8
{
	Applied,
	Duplicate,  // the backend had it already (this send changed nothing)
	Refused,
	GivenUp,    // too many failures: in the dead letters
};
// An entry ended (its id and lane).
DECLARE_MULTICAST_DELEGATE_ThreeParams(FWowEntrySettled, const FString& /*Id*/, const FString& /*Lane*/, EWowSettled);
// The character's new version once saved; 0: not saved (stale, refused or unreachable).
DECLARE_DELEGATE_OneParam(FWowSaved, int32);

// A plain question's answer: the reply's code (0: no answer) and its JSON (null: none).
DECLARE_DELEGATE_TwoParams(FWowAnswered, int32 /*Code*/, const TSharedPtr<class FJsonObject>&);

UCLASS()
class WORLDOFWARRIORS_API UWowBackendSubsystem : public UGameInstanceSubsystem
{
	GENERATED_BODY()

public:
	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;

	bool IsEnabled() const { return !BaseUrl.IsEmpty() && !Token.IsEmpty(); }

	// Asks the service API something once, now (a ticket, a server's word: UWowServerLink); nothing is
	// kept or sent again.
	void Ask(const FString& Verb, const FString& Path, const TSharedRef<class FJsonObject>& Body, FWowAnswered Done) const;

	// Queues one economy transaction (its JSON, the backend's format) to be sent until the backend
	// has it. False when that id is already queued or done. `Route`: another path for it (empty: the
	// economy's transactions).
	// `Lane` (a character's account, "char:<id>", or its items, "items:<id>"): its entries reach the
	// backend in the order queued.
	bool QueueTransaction(const FString& Id, const FString& JsonBody, const FString& Route = FString(), const FString& Lane = FString());

	// Every entry that ends (applied, duplicate, refused, given up).
	FWowEntrySettled OnSettled;
	// Whether a character's entries are all delivered; drops its waiting entries whose id starts
	// with `Prefix` (a resync replaces them).
	bool HasLane(const FString& Lane) const { return Outbox.HasLane(TCHAR_TO_UTF8(*Lane)); }
	int32 DropLane(const FString& Lane, const FString& Prefix);
	// The items in a character's account.
	void LoadItems(const FString& CharacterId, FWowItemsLoaded Done);
	// One game server at a time per character (backend schema 7): claims it for `TtlSeconds`
	// (renew before it lapses), or releases it.
	void ClaimSession(const FString& CharacterId, int32 TtlSeconds, FWowClaimed Done);
	void ReleaseSession(const FString& CharacterId);
	// The character's state between servers: read it, or save it over `Version` (this server must
	// hold the claim).
	void LoadLife(const FString& CharacterId, FWowLifeLoaded Done);
	void SaveLife(const FString& CharacterId, int32 Version, const FString& State, FWowLifeSavedDone Done);
	// This server's name in the claims: the machine and the instance, the same across restarts.
	FString ServerName() const;
	// The story missions the character has done (backend schema 10), and recording one won (sent
	// until the backend has it; a second time changes nothing).
	void LoadStory(const FString& CharacterId, FWowStoryLoaded Done);
	bool QueueStoryDone(const FString& CharacterId, const FString& Mission);
	// The character's money (its account's balance), for showing it.
	void LoadMoney(const FString& CharacterId, FWowMoneyLoaded Done);
	// Any account's money ("shop:<name>" ...; unset: not read).
	void LoadAccountMoney(const FString& Account, FWowMoneyLoaded Done);
	// Whether anything of the character's money lane is still to be delivered (its pay, purchases,
	// death penalties, XP): the money read waits for them.
	bool HasMoneyLane(const FString& CharacterId) const { return Outbox.HasLane(TCHAR_TO_UTF8(*(TEXT("char:") + CharacterId))); }

	// A reward of money (and the event id that keeps it from being paid twice).
	bool QueueReward(const FString& EventId, const FString& Account, int64 Money, const FString& Reason);

	// Experience for a character, once per event id (the backend levels it up by the game's rules);
	// sent until the backend has it, like money.
	bool QueueXp(const FString& EventId, const FString& CharacterId, double Xp, const FString& Reason);
	// A skill training for a character, once per event id (backend schema 11): the gains the rules
	// worked out for `Activity` x `Intensity` on calendar day `Day`; the backend keeps that day's
	// practice too. In the character's lane (after the experience and money before it).
	// A free point spent on `Attribute` ("strength" ...), once per event id (backend schema 12).
	bool QueuePoint(const FString& EventId, const FString& CharacterId, const FString& Attribute);
	bool QueueSkill(const FString& EventId, const FString& CharacterId, const FString& Activity, double Intensity, int32 Day,
		const std::map<std::string, double>& Gains);

	// Life mode's supplies: what changed (item -> +gained / -used) since last written, once per
	// event id (a day's gather: an id of its own, so it is taken once a day across servers).
	bool QueueSupplies(const FString& EventId, const FString& CharacterId, const TMap<FString, int32>& Changes, const FString& Reason);

	// Life mode's stall: the character pays `Price` to "shop:<Shop>" for `Count` of `Item`, once per
	// id, in the character's money lane (after its pay). Refused when it cannot pay.
	bool QueuePurchase(const FString& EventId, const FString& CharacterId, const FString& Shop, const FString& Item, int32 Count, int64 Price,
		const FString& Reason);
	// Life mode's stall buying from the character: `Count` of `Item` to "shop:<Shop>" for `Price`
	// from the shop's purse, once per id, in the character's items lane (after its item changes).
	bool QueueSale(const FString& EventId, const FString& CharacterId, const FString& Shop, const FString& Item, int32 Count, int64 Price,
		const FString& Reason);
	bool HasSale(const FString& CharacterId) const { return Outbox.HasInLane(TCHAR_TO_UTF8(*(TEXT("items:") + CharacterId)), "sale:"); }
	// Whether one of the character's purchases is still to be delivered (its items read waits for it).
	bool HasPurchase(const FString& CharacterId) const { return Outbox.HasInLane(TCHAR_TO_UTF8(*(TEXT("char:") + CharacterId)), "buy:"); }

	// Life mode's death: `Percent` of the character's money taken, once per event id (the backend
	// works the amount out under its lock).
	bool QueueDeathPenalty(const FString& EventId, const FString& CharacterId, int32 Percent, const FString& Reason);

	// Living World: one line to person `Npc` (a paid feature: the backend checks the player's
	// entitlement and the day's limit). `Facts`: short facts about the world now (time, weather)
	// the person may know. Not queued: a line is said once, now, or not at all.
	void LivingTalk(const FString& CharacterId, const FString& Npc, const FString& Text, const FString& Lang,
		const TMap<FString, FString>& Facts, FWowLivingTalked Done);
	// A mission from a conversation: "accepted", "done" (the backend pays its money and experience,
	// once) or "failed"; sent until the backend has it, in the character's money lane (in order).
	bool QueueLivingState(const FString& MissionId, const FString& CharacterId, const FString& State);
	// A person's line spoken (made by the backend's text-to-speech service the first time, then kept).
	void LivingVoice(const FString& LineId, FWowVoiceLoaded Done);

	void LoadCharacter(const FString& CharacterId, FWowCharacterLoaded Done);
	// Saves attributes, skills and the free points left over `Version` (spending points; level and
	// xp only change through QueueXp); the new version (0 when not saved).
	void SaveCharacter(const FWowCharacterRecord& Record, FWowSaved Done);

	// A character id as the backend makes them (a UUID); anything else is never sent.
	static bool IsCharacterId(const FString& Id);
	// A reply body written by the backend (its JSON with a result or an error), not by a proxy.
	static bool IsBackendAnswer(const FString& Body);

	int32 PendingCount() const { return static_cast<int32>(Outbox.Size()); }

private:
	bool Tick(float DeltaSeconds);
	void Send(const Wow::Backend::Pending& P);
	TSharedRef<IHttpRequest, ESPMode::ThreadSafe> Request(const FString& Verb, const FString& Path) const;
	FString OutboxFile() const;
	// Writes what is pending now (to a new file, then moved over the old one): a crash loses nothing
	// that was queued.
	void SaveOutbox() const;
	// Several servers on one machine each keep their own (-WowInstance=<name>, else the port).
	FString Instance;
	double Now() const;

	FString BaseUrl;
	FString Token;
	Wow::Backend::Outbox Outbox;
	FWowTickHandle TickHandle;  // (WowCompat.h: the ticker differs between 4.27 and 5.x)
	int32 InFlight = 0;
	static constexpr int32 MaxInFlight = 8;
};
