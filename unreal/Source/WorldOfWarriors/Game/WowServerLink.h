// A dedicated game server's word with the backend (backend/README.md, "A game server's side"): it says
// every five seconds that it is there and who may still come, takes the tickets players come with before
// anybody is let in, stops taking players when told to drain, and ends when its match is over
// (Wow::Servers::ServerLife). It also writes how it is doing (tick times, players, bytes, memory) to a
// file every five seconds for the supervisor (backend/ops/supervisor.py); nothing in it names a player.
//   WOW_PUBLIC_ADDRESS  where players reach this machine (an address or a name)  (environment)
//   WOW_REGION          the region of the backend's list this machine is in; "local" when not set
//   -WowServer=<name>  -WowMatch=<order>  -WowMode=<mode>  -WowSize=<players>  -WowServerDir=<folder>
// With the backend and WOW_PUBLIC_ADDRESS set nobody comes in without a ticket. Without them it takes
// anyone, as a match on one's own machine does; the file is written all the same.
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowServerLife.h"
#include "Subsystems/GameInstanceSubsystem.h"
#include "WowCompat.h"

#include "WowServerLink.generated.h"

class AController;
class APlayerController;
class UWowBackendSubsystem;

// Who a ticket was for, as the backend says (never the client).
struct FWowPassenger
{
	FString Player;     // the account's id
	FString Character;  // the soldier it plays
	FString Name;
	FString Squad;      // the squad's tag, the same for everybody in it; empty: alone
	FString Room;
	FString Control;    // "touch", "pad" or "mouse"
	FString Age;        // "child", "teen" or "adult" (not asked yet: "child")
};

// `Error` is a string-table key; empty: let in.
DECLARE_DELEGATE_TwoParams(FWowTicketTaken, const FString& /*Error*/, const FWowPassenger&);

UCLASS()
class WORLDOFWARRIORS_API UWowServerLink : public UGameInstanceSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;

	static UWowServerLink* Of(const UObject* Where);
	// The game's version (ProjectVersion): servers and clients of different ones are never put together.
	static FString Version();

	// Whether nobody comes in without a ticket.
	bool WantsTickets() const { return bTickets; }
	// Asks the backend who the ticket is for. A ticket is taken once, by one server.
	void Redeem(const FString& Ticket, FWowTicketTaken Done);
	// The player of a ticket redeemed here comes in: who it is (unset: no such ticket).
	TOptional<FWowPassenger> Board(const FString& Ticket, APlayerController* Who);
	// Who a player's ticket was for; null without tickets.
	const FWowPassenger* PassengerOf(const AController* Who) const;
	// What a player was seen to play with, when it is not what they said ("mouse"): kept by the
	// matchmaker for the rest of the day.
	void SawControl(const AController* Who, const FString& Control);
	// A match has ended and its results were shown.
	void MatchOver() { bMatchOver = true; }

	Wow::Servers::Stand State() const { return Life.Now(); }

private:
	bool Tick(float DeltaSeconds);
	void Beat();
	void Measure();
	void EndNow(const TCHAR* Why);
	int32 Players() const;
	int32 Bots() const;
	UWowBackendSubsystem* Backend() const;

	struct FAboard
	{
		FWowPassenger Who;
		TWeakObjectPtr<APlayerController> Controller;
		double At = 0.0;
	};
	// Tickets taken, by ticket, until their players come in; then by account.
	TMap<FString, FAboard> Waiting;
	TMap<FString, FAboard> Aboard;
	TMap<FString, FString> Seen;

	FWowTickHandle TickHandle;
	Wow::Servers::ServerLife Life{false};
	Wow::Servers::TickMeter Meter;     // the last five seconds
	Wow::Servers::TickMeter Minute;    // the last minute (the log's line)
	FString Name;
	FString Match;
	FString Mode;
	FString Region;
	FString Address;
	FString File;      // the metrics; the same with .drain beside it: told to drain by the supervisor
	int32 Port = 7777;
	int32 Size = 0;
	bool bTickets = false;
	bool bDrain = false;
	bool bMatchOver = false;
	bool bEnding = false;
	double NextBeat = 0.0;
	double NextLine = 0.0;
	double Started = 0.0;
	double Closing = 0.0;
	double LastMeasure = 0.0;
	double LastTick = 0.0;
	uint32 LastIn = 0;
	uint32 LastOut = 0;
	double InPerSecond = 0.0;
	double OutPerSecond = 0.0;
	double Tick95 = 0.0;
};
