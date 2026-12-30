// Playing with others, for the screens: who I am, my squad and its code, friends on the same network,
// rooms (a list, by code, by address), a quick match, the region, the way back into a match whose line
// dropped, the players of the match being played (their lines, muting, reporting), talking, and one
// message when something could not be done. How players find each other is behind it (WowWay.h); what a
// server decides about them is Online/WowTogether.h.
//
//   Name on a command line, for several on one computer:  -WowName=Ali -WowDevice=<any word>
//   Settings (DefaultGame.ini, [/Script/WorldOfWarriors.WowOnline]): bLan, bEpic.
#pragma once

#include "CoreMinimal.h"
#include "Engine/EngineBaseTypes.h"
#include "Online/WowWay.h"
#include "Rules/WowOnlineRules.h"
#include "Subsystems/GameInstanceSubsystem.h"
#include "Tickable.h"

#include "WowOnline.generated.h"

class UNetDriver;
class UWowTalker;

// A player of the match, as the list shows them.
struct FWowSomeone
{
	int32 PlayerId = 0;
	FString Name;
	int32 Team = 0;
	int32 Kills = 0;
	int32 Deaths = 0;
	int32 PingMs = 0;
	int32 Bars = 4;           // Wow::Online::Bars
	Wow::Online::Hand Hand = Wow::Online::Hand::Mouse;
	int32 Squad = 0;
	bool bMe = false;
	bool bBot = false;
	bool bMuted = false;
	bool bTalks = false;
	bool bReported = false;
};

UCLASS(Config = Game)
class WORLDOFWARRIORS_API UWowOnline : public UGameInstanceSubsystem, public FTickableGameObject
{
	GENERATED_BODY()

public:
	static UWowOnline* Get(const UObject* World);
	// The game's version (ProjectVersion): only the same ones play together.
	static const FString& Version();

	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;
	virtual void Tick(float DeltaTime) override;
	virtual bool IsTickable() const override { return !IsTemplate() && bUp; }
	virtual bool IsTickableWhenPaused() const override { return true; }
	virtual UWorld* GetTickableGameObjectWorld() const override;
	virtual TStatId GetStatId() const override { RETURN_QUICK_DECLARE_CYCLE_STAT(UWowOnline, STATGROUP_Tickables); }

	// Anything here changed: the squad, the rooms, the friends, the search, a message. (Numbers that move
	// all the time, seconds and pings, are read when they are drawn.)
	FSimpleMulticastDelegate OnChanged;
	void Changed() { bChanged = true; }  // (told once a frame)

	// ---- Who I am ----
	const FString& Name() const { return MyName; }
	bool SetName(const FString& Typed);  // false: not a name the game takes
	const FString& Device() const { return MyDevice; }
	// What the player really uses, as the last key, stick or finger said.
	Wow::Online::Hand Hand() const;
	static void NoteHand(Wow::Online::Hand Hand);
	// With every kind of control, or among those like mine.
	bool IsMixed() const { return bMixed; }
	void SetMixed(bool bOn);

	// ---- The squad ----
	const FWowSquad& Squad() const;
	void MakeSquad();
	void LeaveSquad();
	bool CanKick() const;
	void KickMate(const FString& Id);
	int32 SquadSize() const { return FMath::Max(1, Squad().Mates.Num()); }

	// ---- A code somebody read out: a squad's or a private room's, on whichever way it is found ----
	void UseCode(const FString& Typed);
	bool IsUsingCode() const { return CodeStep >= 0; }

	// ---- Friends on the same network, and those played with before ----
	const Wow::Online::FriendList& Friends() const { return People; }
	void Invite(const FString& Id);
	bool WasInvited(const FString& Id) const { return Invited.Contains(Id); }
	const TOptional<Wow::Online::Call>& Invitation() const { return Asked; }
	void AnswerInvitation(bool bYes);
	void ForgetFriend(const FString& Id);

	// ---- Rooms ----
	void WatchRooms(bool bOn);
	TArray<FWowRoom> Rooms() const;
	void OpenRoom(const FWowWish& Wish);
	void JoinRoom(const FWowRoom& Room);
	void JoinByAddress(const FString& Typed);
	// Of the private room this device hosts or plays in, to be read out to friends.
	const FString& RoomCode() const { return PlayingCode; }

	// ---- A quick match ----
	void Quick(const FWowWish& Wish);
	void StopLooking();
	const FWowSeek& Seek() const { return Looking; }
	const TArray<FWowRegion>& Regions() const { return Places; }
	const FString& Region() const { return MyRegion; }  // "": the nearest
	void SetRegion(const FString& Id);
	const FWowRegion* Nearest() const;

	// ---- In a match ----
	bool IsPlaying() const;      // on somebody's server, or hosting
	bool IsHosting() const;
	TArray<FWowSomeone> Players() const;
	void Mute(int32 PlayerId, bool bMute);
	void Report(int32 PlayerId, uint8 Reason);
	// The line now, and for how long nothing has come over it.
	Wow::Online::Line Line() const;
	double SilentFor() const;
	// Out of the match to the menu; `bWithSquad`: the leader takes the others along. A host tells its
	// guests first.
	void LeaveMatch(bool bWithSquad = false);

	// ---- After a drop ---- (or after leaving by mistake: the seat is kept as long)
	bool IsReturning() const { return Back.IsOn(); }
	double ReturnSeconds() const;
	void GiveUpReturning();
	bool CanReturn() const;
	void Return();

	// ---- Talking ----
	UWowTalker* Talker() const { return Voice; }

	// ---- The message ---- (a string key; "" none)
	const FString& Trouble() const { return Problem; }
	void SetTrouble(const FString& Key);
	void ClearTrouble() { SetTrouble(FString()); }

	// ---- From the server (UWowLink) ----
	void SeatGiven(int32 Number, const FString& Secret);
	FString SeatSecret(int32 Number) const;
	void ToldGoodbye(const FString& Key);
	void LeaderWentHome(int32 PlayerId);
	void Heard(int32 PlayerId, uint8 Number, const TArray<uint8>& Sound);

	// ---- From the ways ----
	// To a server, with who I am; `More`: this server's own options ("?code=..?ticket=..").
	void GoTo(const FString& Address, const FString& More = FString());
	// This device becomes the server of a room, and its first player.
	void Host(const FWowWish& Wish, const FString& Code);
	void SetLooking(FWowSeek::EState State, int32 Players = 0, bool bNobody = false);
	void SetLookingCode(const FString& Code);
	// A code was looked for and is not good here ("online.err_squad" and "online.err_room": not known here;
	// another key: known, but no).
	void CodeFailed(const FString& Key);
	// The leader of another device calls (the local network).
	void Called(const Wow::Online::Call& C);
	Wow::Online::FriendList& FriendsForWay() { return People; }
	void SetRegions(const TArray<FWowRegion>& InPlaces);
	const TArray<FWowRegion>& MeasuredRegions() const { return Places; }
	FString HostedAddress() const;  // ":7777" while this device is a room's server and it is up

private:
	FWowWay* Way(EWowWay Which) const;
	FWowWay* Best() const;     // the way for something new
	FWowWay* SquadWay() const; // the one whose squad this device is in (or asks)
	void NextCodeStep();
	void Send(const FString& Address, const FString& More);
	void NetFailed(UWorld* World, UNetDriver* Driver, ENetworkFailure::Type Kind, const FString& Text);
	void TravelFailed(UWorld* World, ETravelFailure::Type Kind, const FString& Text);
	void Refused(const FString& Key);
	void GoHome();
	void Settle();
	void Remember() const;
	void Arrived();
	void PingRegions(double Now);
	static FString KeyOf(const FString& Text, ENetworkFailure::Type Kind);

	UPROPERTY(Config)
	bool bLan = true;
	UPROPERTY(Config)
	bool bEpic = false;

	TArray<TUniquePtr<FWowWay>> Ways;
	bool bUp = false;
	bool bChanged = false;
	bool bAsked = false;       // the rooms are being looked at

	FString MyName;
	FString MyDevice;
	bool bMixed = false;
	FString MyRegion;
	Wow::Online::FriendList People;
	TOptional<Wow::Online::Call> Asked;
	double AskedAt = 0.0;
	TMap<FString, double> Quiet;   // whose invitations were turned down, and when
	TMap<FString, double> Invited;

	FString CodeSaid;
	int32 CodeStep = -1;
	FString CodeUnasked;  // a way that could not be asked about it, and why

	FWowSeek Looking;
	FWowWish HostWish;
	FString HostCode;
	bool bHostTold = false;
	FString PlayingCode;

	// The last server, for the way back.
	FString LastAddress;
	FString LastMore;
	int32 Seat = 0;
	FString Secret;
	FString SeatAt;        // the address it is good for
	double SeatLeft = 0.0; // when this device was last in it
	FString Goodbye;       // told why the line is about to close
	bool bLeaving = false; // of the player's own will
	double LeaveAt = 0.0;
	bool bWasIn = false;
	FString SquadTold;     // where the squad was last sent by this device
	Wow::Online::Comeback Back;

	TArray<FWowRegion> Places;
	TSharedPtr<class FWowPinger> Pinger;
	TSet<int32> ReportedHere;

	UPROPERTY()
	TObjectPtr<UWowTalker> Voice = nullptr;

	FString Problem;
	FDelegateHandle NetHandle;
	FDelegateHandle TravelHandle;
};
