// Who plays together on this server (Rules/WowOnlineRules.h has the rules): the door (full, another
// version, a private room's code, the kind of controls), friends on one side, a seat kept for two
// minutes for whoever's line dropped, what each really plays with, who hears whom, reports. Only a
// server uses it; each player's own machine is told through its UWowLink.
#pragma once

#include "CoreMinimal.h"
#include "Components/ActorComponent.h"
#include "Rules/WowMatch.h"
#include "Rules/WowOnlineRules.h"
#include "Rules/WowRules.h"
#include "Rules/WowTalk.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowTogether.generated.h"

class AWowCharacter;
class AWowGameMode;
class AWowPlayerState;
class UWowTogether;

namespace Wow
{
class Loadout;
}

// A player's own line to the server for all of this, on its controller (the server makes it).
UCLASS()
class WORLDOFWARRIORS_API UWowLink : public UActorComponent
{
	GENERATED_BODY()

public:
	UWowLink();

	// This machine's own (a client's, or the host's); null outside a match.
	static UWowLink* Mine(const UWorld* World);

	// The seat this player has here: what brings it back after a drop (Online/WowOnline.h keeps it).
	UFUNCTION(Client, Reliable)
	void ClientSeat(int32 Number, const FString& Secret);
	UFUNCTION(Client, Reliable)
	void ClientProve(int32 Number);
	UFUNCTION(Server, Reliable)
	void ServerProve(int32 Number, const FString& Secret);
	// A string key: why the server is about to close the line.
	UFUNCTION(Client, Reliable)
	void ClientGoodbye(const FString& Key);

	// The friends' code, when a squad is made or joined in the middle of a match.
	UFUNCTION(Server, Reliable)
	void ServerSquad(const FString& Code);
	// The squad's leader goes back to the menu and takes the others along: each is told by the server
	// (nothing else reaches them all when friends are on different networks).
	UFUNCTION(Server, Reliable)
	void ServerSquadHome();
	UFUNCTION(Client, Reliable)
	void ClientSquadHome(int32 LeaderId);
	UFUNCTION(Server, Reliable)
	void ServerMute(int32 PlayerId, bool bMute);
	// `Reason`: 0 voice, 1 cheating, 2 other.
	UFUNCTION(Server, Reliable)
	void ServerReport(int32 PlayerId, uint8 Reason);

	// Push to talk: a tenth of a second or less of mu-law speech (Rules/WowTalk.h).
	UFUNCTION(Server, Unreliable)
	void ServerTalk(uint8 Channel, uint8 Number, const TArray<uint8>& Sound);
	UFUNCTION(Client, Unreliable)
	void ClientTalk(int32 PlayerId, uint8 Number, const TArray<uint8>& Sound);

	// Those this machine's player muted: asked of the server, and kept here (nothing of theirs is played).
	bool IsMuted(int32 PlayerId) const { return Muted.Contains(PlayerId); }
	void Mute(int32 PlayerId, bool bMute);

private:
	friend class UWowTogether;
	TSet<int32> Muted;
	Wow::Online::Bucket Asks{2.0, 12.0};
	Wow::Online::Bucket Sounds{60.0, 30.0};
};

UCLASS()
class WORLDOFWARRIORS_API UWowTogether : public UWorldSubsystem
{
	GENERATED_BODY()

public:
	static UWowTogether* Get(const UObject* World);

	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;

	// ---- From the game mode ----
	// The match's own options: ?size=8 (both sides together), ?bots=off, ?code=234567 (a private room),
	// ?mixed=1 (every kind of control).
	void Opened(const FString& Options, Wow::MatchRules& Rules, bool& bBots);
	// Before a line is taken: "" to let it in, else the string key of why not.
	FString Refuse(const FString& Options);
	void Came(APlayerController* Who, const FString& Options);
	// The side `Who` plays on (its friends' where there is room).
	int32 Join(APlayerController* Who);
	void Left(AController* Who);

	// ---- From the links ----
	void Prove(APlayerController* Who, int32 Number, const FString& Secret);
	void SetSquad(APlayerController* Who, const FString& Code);
	void SquadHome(APlayerController* By);
	void Report(APlayerController* By, int32 PlayerId, uint8 Reason);
	void Talk(APlayerController* By, uint8 Channel, uint8 Number, const TArray<uint8>& Sound);

	// Closed out for good, told why.
	void Kick(APlayerController* Who, const FString& Key);
	// The host goes, or the server ends: every guest is told why; how many there were.
	int32 SayGoodbye(const FString& Key);

	// How many may play here at once, how many people do.
	int32 Size() const;
	int32 People() const;
	Wow::Online::Pool Pool;
	const FString& Code() const { return RoomCode; }
	// For whoever keeps reports (the backend): by whom, about whom, why.
	DECLARE_MULTICAST_DELEGATE_ThreeParams(FReported, AWowPlayerState*, AWowPlayerState*, uint8);
	FReported OnReported;

	virtual bool DoesSupportWorldType(const EWorldType::Type Type) const override { return Type == EWorldType::Game || Type == EWorldType::PIE; }

private:
	// What somebody whose line dropped comes back to.
	struct FKept
	{
		int32 Team = -1;
		int32 Round = 0;
		Wow::TeamMatch::Stats Stats;
		FString Name;
		FString Squad;
		bool bAlive = false;
		FVector At = FVector::ZeroVector;
		FRotator Look = FRotator::ZeroRotator;
		TSharedPtr<Wow::Loadout> Kit;
		TSharedPtr<Wow::Character> Sheet;
	};
	struct FGuest
	{
		TWeakObjectPtr<APlayerController> Who;
		TWeakObjectPtr<UWowLink> Link;
		FString Squad;
		Wow::Online::HandWatch Hand;
		int32 Claims = 0;        // the seat it says is its own
		double ProveBy = 0.0;
		bool bLeft = false;
	};

	AWowGameMode* Mode() const;
	AWowPlayerState* StateOf(const AController* Who) const;
	FGuest* GuestOf(const AController* Who);
	void Settle();
	void NumberSquads();
	void GiveSeat(FGuest& G);
	void Restore(FGuest& G, int32 Player);
	void InputTaken(AWowCharacter* Who, float Turn, uint8 Hand);

	TArray<FGuest> Guests;
	TMap<int32, FKept> Kept;  // by match id
	Wow::Online::Seats Seats;
	TArray<FString> SquadCodes;  // a squad's number is its place here, from 1
	TSet<uint64> Reported;
	FString RoomCode;
	FTimerHandle Timer;
	FDelegateHandle Input;
};
