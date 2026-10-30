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
#include "Containers/Ticker.h"
#include "Interfaces/IHttpRequest.h"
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
	// The items in the character's account (its supplies; read with it). bItems false: not read.
	TMap<FString, int32> Items;
	bool bItems = false;
};

DECLARE_DELEGATE_OneParam(FWowCharacterLoaded, const TOptional<FWowCharacterRecord>&);
// The character's new version once saved; 0: not saved (stale, refused or unreachable).
DECLARE_DELEGATE_OneParam(FWowSaved, int32);

UCLASS()
class WORLDOFWARRIORS_API UWowBackendSubsystem : public UGameInstanceSubsystem
{
	GENERATED_BODY()

public:
	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;

	bool IsEnabled() const { return !BaseUrl.IsEmpty() && !Token.IsEmpty(); }

	// Queues one economy transaction (its JSON, the backend's format) to be sent until the backend
	// has it. False when that id is already queued or done. `Route`: another path for it (empty: the
	// economy's transactions).
	bool QueueTransaction(const FString& Id, const FString& JsonBody, const FString& Route = FString());

	// A reward of money (and the event id that keeps it from being paid twice).
	bool QueueReward(const FString& EventId, const FString& Account, int64 Money, const FString& Reason);

	// Experience for a character, once per event id (the backend levels it up by the game's rules);
	// sent until the backend has it, like money.
	bool QueueXp(const FString& EventId, const FString& CharacterId, double Xp, const FString& Reason);

	// Life mode's supplies: what changed (item -> +gained / -used) since last written, once per
	// event id. `bGift`: a gift only (the starter kit), sent as a reward.
	bool QueueSupplies(const FString& EventId, const FString& CharacterId, const TMap<FString, int32>& Changes, bool bGift = false);

	// Life mode's death: `Percent` of the character's money taken, once per event id (the backend
	// works the amount out under its lock).
	bool QueueDeathPenalty(const FString& EventId, const FString& CharacterId, int32 Percent, const FString& Reason);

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
	FTSTicker::FDelegateHandle TickHandle;
	int32 InFlight = 0;
	static constexpr int32 MaxInFlight = 8;
};
