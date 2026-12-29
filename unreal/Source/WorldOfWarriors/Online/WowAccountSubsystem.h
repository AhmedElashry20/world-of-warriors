// The player's account on this device (backend/README.md, "Accounts"): no form and no password. The
// device makes a secret once and keeps it; showing it to the client API opens the account (or makes one
// with a soldier of its own). An account is taken to another device by a code used once, or by an
// Apple, Google, Epic, PlayStation or Xbox sign-in tied to it; it can be copied and erased from here.
//   Online/FrontUrl (DefaultGame.ini, section /Script/WorldOfWarriors.WowAccountSubsystem) or, before
//   it, WOW_FRONT_URL (environment): where the client API is, e.g. https://play.example/v1. Empty: the
//   online part is off and the game plays on this device alone.
//   -WowDevice=<name>: another device's secret on the same computer (two players at one desk, tests).
// Everything else the game asks of the client API (finding a match, squads) goes through Call().
#pragma once

#include "CoreMinimal.h"
#include "Subsystems/GameInstanceSubsystem.h"

#include "WowAccountSubsystem.generated.h"

class FJsonObject;

struct FWowSoldier
{
	FString Id;
	FString Name;
	int32 Level = 1;
};

// The account as the backend shows it to its own player.
struct FWowAccount
{
	FString Id;
	bool bGuest = true;          // nothing but this device's secret (and its other devices') opens it
	TArray<FString> Links;       // "apple", "google", "epic", "psn", "xbox"
	int32 Devices = 1;
	FString Age;                 // "child", "teen", "adult", or empty: not asked yet
	TArray<FWowSoldier> Soldiers;
};

// `Error`: a string-table key; empty when it went well.
DECLARE_DELEGATE_OneParam(FWowAccountDone, const FString& /*Error*/);
// A client API answer: its code (0: none came), its JSON (null: none), the error's string-table key.
DECLARE_DELEGATE_ThreeParams(FWowFrontAnswer, int32 /*Code*/, const TSharedPtr<FJsonObject>&, const FString& /*Error*/);
DECLARE_DELEGATE_ThreeParams(FWowMoveCode, const FString& /*Error*/, const FString& /*Code*/, int32 /*Seconds*/);
DECLARE_DELEGATE_TwoParams(FWowAccountCopy, const FString& /*Error*/, const FString& /*File*/);
DECLARE_MULTICAST_DELEGATE(FWowAccountChanged);

UCLASS(Config = Game)
class WORLDOFWARRIORS_API UWowAccountSubsystem : public UGameInstanceSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Initialize(FSubsystemCollectionBase& Collection) override;

	static UWowAccountSubsystem* Of(const UObject* Where);

	// Whether there is a client API to talk to at all.
	bool IsOn() const { return !Front.IsEmpty(); }
	bool HasPass() const;
	const FWowAccount& Account() const { return Mine; }
	FWowAccountChanged OnChanged;

	// Opens this device's account (makes one the first time). Asked again while it is under way: all are
	// answered together.
	void SignIn(FWowAccountDone Done);

	// Asks the client API `Path` ("/match/search"), signed in first when need be, and once more with a
	// new pass when the old one was not taken. `Body` may be null (GET).
	void Call(const FString& Verb, const FString& Path, const TSharedPtr<FJsonObject>& Body, FWowFrontAnswer Done);

	// The account page.
	void Refresh(FWowAccountDone Done);
	// A code for another device: read it out there within its time.
	void NewMoveCode(FWowMoveCode Done);
	// This device takes over the account of `Code`. "online.err_device_in_use": this device has an
	// account of its own; ask the player, then again with `bReplace` (that one is erased if nothing
	// else opens it).
	void MoveHere(const FString& Code, bool bReplace, FWowAccountDone Done);
	void SetAge(const FString& Band, FWowAccountDone Done);
	void RenameSoldier(const FString& SoldierId, const FString& Name, FWowAccountDone Done);
	// Everything kept about the player, written to a file of theirs.
	void SaveCopy(FWowAccountCopy Done);
	// The account and its data, erased now; this device forgets it.
	void Erase(FWowAccountDone Done);

	// Signing in with somebody else's account: "apple", "google", "epic", "psn" or "xbox". A platform's own
	// code shows its window and gives a signed token (it says so once, at start, with Offer: until one
	// does, no such button is shown); this carries the token to the backend, which checks the signature.
	// The nonce goes into an Apple or Google sign-in as the lower-case hex of its SHA-256.
	using FShowSignIn = TFunction<void(const FString& /*Nonce*/, TFunction<void(const FString& /*SignedToken, empty: given up*/)>)>;
	static void Offer(const FString& Provider, FShowSignIn Show);
	static TArray<FString> Providers();
	// Shows `Provider`'s window and ties what comes of it to this account.
	void Tie(const FString& Provider, FWowAccountDone Done);
	void AskNonce(TDelegate<void(const FString& /*Error*/, const FString& /*Nonce*/)> Done);
	// Ties the sign-in to this account, or (`bOpen`) opens the account it is tied to on this device.
	void UseSignIn(const FString& Provider, const FString& SignedToken, const FString& Nonce, bool bOpen, FWowAccountDone Done);
	void RemoveLink(const FString& Provider, FWowAccountDone Done);

private:
	// The device's secret: read, or made and kept (empty: this device has no safe random numbers, or
	// nowhere to keep it).
	FString Secret();
	void ForgetSecret();
	FString SecretFile() const;
	void Send(const FString& Verb, const FString& Path, const TSharedPtr<FJsonObject>& Body, bool bSigned, FWowFrontAnswer Done);
	// Takes a sign-in's answer in (pass and account).
	bool Opened(const TSharedPtr<FJsonObject>& Answer);
	void Read(const FJsonObject& Account);
	TSharedRef<FJsonObject> DeviceBody();

	UPROPERTY(Config)
	FString FrontUrl;

	FString Front;
	FString Pass;
	double PassUntil = 0.0;
	FString Kept;
	FWowAccount Mine;
	TArray<FWowAccountDone> WaitingToSignIn;
	bool bSigningIn = false;
};
