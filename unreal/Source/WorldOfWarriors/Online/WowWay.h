// A way for players to find each other: the local network (WowWayLan), the game's own service
// (WowWayService) or Epic Online Services (Source/WorldOfWarriorsEpic). Each knows squads and rooms and
// ends the same: an address to go to. UWowOnline (WowOnline.h) is what the screens talk to; it picks the way.
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowOnlineRules.h"

class UWowOnline;

enum class EWowWay : uint8 { Lan, Service, Epic };

struct FWowMate
{
	FString Id;
	FString Name;
	Wow::Online::Hand Hand = Wow::Online::Hand::Mouse;
	bool bLeads = false;
	bool bMe = false;
};

struct FWowSquad
{
	bool bIn = false;
	bool bAsking = false;  // a code was typed, no answer yet
	FString Code;
	TArray<FWowMate> Mates;

	bool Leads() const { return bIn && Mates.ContainsByPredicate([](const FWowMate& M) { return M.bMe && M.bLeads; }); }
};

// A room as the list shows it.
struct FWowRoom
{
	EWowWay Way = EWowWay::Lan;
	FString Id;
	FString Name;
	FString Mode;
	FString City;
	FString PoolKey;      // "", "any", "touch", "pad", "mouse"
	int32 Players = 0;
	int32 Size = 0;
	int32 PingMs = -1;    // not measured
	bool bPrivate = false;
	bool bOtherVersion = false;
	FString Address;
};

// A room to open, or (Quick) a match to find. `City` is the map's name, "any": whichever is on.
struct FWowWish
{
	FString Mode = TEXT("tdm");
	FString City = TEXT("any");
	FString Time;          // "morning", "noon", "sunset", "night", "rain", "" : the match's own
	int32 Size = 16;       // both sides together
	bool bBots = true;     // in the empty places
	bool bPrivate = false; // by its code only
	bool bMixed = false;   // every kind of control
	TOptional<EWowWay> Way; // not set: the best there is
};

struct FWowSeek
{
	enum class EState : uint8 { None, Looking, Starting, Going };
	EState State = EState::None;
	double Since = 0.0;
	int32 Players = 0;     // looking for the same
	FString RoomCode;      // of the private room being opened
	bool bNobody = false;  // no server for it just now
};

struct FWowRegion
{
	FString Id;
	FString Host;
	int32 Port = 0;
	int32 PingMs = -1;
};

class FWowWay
{
public:
	explicit FWowWay(UWowOnline& InOnline) : Online(InOnline) {}
	virtual ~FWowWay() = default;

	virtual EWowWay Kind() const = 0;
	// Whether it can be used on this device now.
	virtual bool IsOn() const = 0;
	virtual void Tick(double /*Now*/) {}
	// The program ends, or the way is turned off: what must be said is said.
	virtual void Close() {}

	// ---- The squad ----
	virtual void MakeSquad() = 0;
	// Says what became of it: the squad is there, or UWowOnline::CodeFailed.
	virtual void JoinSquad(const FString& Code) = 0;
	virtual void LeaveSquad() = 0;
	virtual bool CanKick() const { return false; }
	virtual void KickMate(const FString& /*Id*/) {}
	virtual const FWowSquad& Squad() const = 0;
	// The leader is off to `Address` ("": back to the menu; ":7777": this very device); the others follow.
	virtual void SquadGoes(const FString& /*Address*/) {}

	// ---- Rooms and matches ----
	virtual void WatchRooms(bool /*bOn*/) {}
	virtual void AddRooms(TArray<FWowRoom>& /*Out*/) const {}
	virtual void OpenRoom(const FWowWish& Wish) = 0;
	// A private room by its code: false when there is none here; else it says what became of it.
	virtual bool JoinByCode(const FString& /*Code*/) { return false; }
	virtual void JoinRoom(const FWowRoom& Room) = 0;
	virtual void Quick(const FWowWish& Wish) = 0;
	virtual void StopLooking() {}

protected:
	UWowOnline& Online;
};
