// The cities that are not in the first download: fetched from the owner's file server inside the game,
// checked, put in place and mounted, so that the first download stays small. What is asked for, trusted
// and tried again: Rules/WowPackList.h. Which cities are left out of a build: Tools/package_mac.sh (its
// Content/Data/Packs/build.json; a build without that file has every city, as the editor does).
//   Only the menu and matches alone fetch; nothing is fetched while others are played with. A download
//   goes on where it stopped, also after the game was closed.
#pragma once

#include "Async/Future.h"
#include "CoreMinimal.h"
#include "Rules/WowPackList.h"
#include "Subsystems/GameInstanceSubsystem.h"
#include "Tickable.h"

#include "WowPacks.generated.h"

class IHttpRequest;

enum class EWowPack : uint8
{
	Here,       // it can be played
	Absent,
	Waiting,    // another is fetched before it
	Coming,
	Paused,     // part of it is here
	Checking,   // all of it came: is it what it should be?
	Failed,
};

UCLASS(Config = Game)
class WORLDOFWARRIORS_API UWowPacks : public UGameInstanceSubsystem, public FTickableGameObject
{
	GENERATED_BODY()

public:
	static UWowPacks* Of(const UObject* Where);
	// The cities this build was packed without (by their levels' names).
	static const TSet<FName>& LeftOut();

	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;
	virtual void Tick(float DeltaTime) override;
	virtual bool IsTickable() const override { return !IsTemplate() && !LeftOut().IsEmpty(); }
	virtual bool IsTickableWhenPaused() const override { return true; }
	virtual bool IsTickableInEditor() const override { return false; }
	virtual UWorld* GetTickableGameObjectWorld() const override;
	virtual TStatId GetStatId() const override { RETURN_QUICK_DECLARE_CYCLE_STAT(UWowPacks, STATGROUP_Tickables); }

	EWowPack StateOf(FName City) const;
	bool IsHere(FName City) const { return StateOf(City) == EWowPack::Here; }
	// How much of it is on the disk, 0 .. 1.
	float ShareOf(FName City) const;
	// Its whole size; 0 while the server's list is not here.
	int64 BytesOf(FName City) const;
	// What a player is told of it, one line (empty: it is here).
	FText WordsOf(FName City) const;

	// Fetched, after those asked for before it; asked for again: on with it.
	void Fetch(FName City);
	// Stopped for now; what came of it stays.
	void Pause(FName City);
	// What a press on it means: fetched, or stopped while it comes.
	void Press(FName City);
	// Its files away from the disk (never of the level being played). It can be fetched again.
	bool Remove(FName City);
	bool MayRemove(FName City) const;
	// What of it lies on the disk, as a player reads it ("340 MB").
	FText SizeHere(FName City) const;

private:
	enum class ETrouble : uint8 { None, Line, Room, Old, Off, Broken };
	struct FCity
	{
		bool bMounted = false;
		ETrouble Trouble = ETrouble::None;
		int64 Have = 0;      // bytes of it on the disk
	};

	void AskForList();
	void OnList(bool bCame, int32 Code, const FString& Text);
	void Step(FName City);
	void Ask(FName City, const Wow::Packs::File& File, int64 Have);
	void Stumble(ETrouble Why);
	void GiveUp(FName City, ETrouble Why);
	bool Mount(FName City);
	void Count(FName City);
	const Wow::Packs::Pack* PackOf(FName City) const;
	FString Folder(FName City) const;
	bool MayFetch() const;

	// Where the packs lie, one folder for each build and platform: <Url>/<build>/<platform>/packs.json
	// (empty: the owner has no file server yet, and nothing is fetched). https only.
	UPROPERTY(Config)
	FString Url;

	FString Base;                    // <Url>/<build>/<platform>
	FString Root;                    // where they are kept
	TMap<FName, FCity> Cities;
	TArray<FName> Queue;             // the first of them is being fetched
	Wow::Packs::List Known;
	bool bKnown = false;
	bool bAsking = false;
	TSharedPtr<IHttpRequest, ESPMode::ThreadSafe> Request;

	// The disk's work, done on another thread.
	enum class EWork : uint8 { None, Writing, Summing };
	EWork Work = EWork::None;
	TFuture<bool> Done;
	FString WorkFile;
	FName WorkCity;
	int32 Failed = 0;                // in a row
	int32 Wrong = 0;                 // times the file at hand came whole and was not what it should be
	double TryAt = 0.0;
};
