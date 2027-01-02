// What the interface keeps across maps, one for each running game: the way from the menu into a match
// and back, with the picture held over the screen while a map loads; the buttons' sounds, the menu's
// music and the player's volumes; whether the hand is on the gamepad or on the keyboard (the prompts
// follow); the player's keys. Nothing of it exists on a dedicated server.
#pragma once

#include "CoreMinimal.h"
#include "InputCoreTypes.h"
#include "Rules/WowKeys.h"
#include "Subsystems/GameInstanceSubsystem.h"
#include "Tickable.h"
#include "UI/WowFitting.h"

#include "WowUiSubsystem.generated.h"

class IInputProcessor;
class SWidget;
class AGameStateBase;
class SWowCurtain;
class UAudioComponent;
class UInputMappingContext;

// A mode, a map or an hour as the lobby offers it.
struct FWowOffer
{
	FName Id;
	FString NameKey;
	FString NoteKey;
	FName Icon;
	FName Picture;
	// A mode's class ("/Script/WorldOfWarriors.WowGameMode"): offered only when this build has it.
	FString Class;
	// A mission's level and its own hour (Content/Data/Story/<id>.story).
	FName Level;
	FName Hour;
};

// What is played: the lobby's choice, and what the loading screen shows.
struct FWowMatchChoice
{
	FName Mode = FName("tdm");
	FName Map = FName("Riyadh");
	FName Time = FName("noon");
	int32 Squad = 4;
	int32 Bots = 2;
	FName Mission;

	FString Options() const;  // "game=tdm?time=noon?squad=4?bots=hard"
};

UCLASS()
class WORLDOFWARRIORS_API UWowUiSubsystem : public UGameInstanceSubsystem, public FTickableGameObject
{
	GENERATED_BODY()

public:
	static UWowUiSubsystem* Get(const UObject* World);

	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;
	virtual void Tick(float DeltaTime) override;
	virtual bool IsTickable() const override { return !IsTemplate(); }
	virtual bool IsTickableWhenPaused() const override { return true; }
	virtual bool IsTickableInEditor() const override { return false; }
	virtual UWorld* GetTickableGameObjectWorld() const override;
	virtual TStatId GetStatId() const override { RETURN_QUICK_DECLARE_CYCLE_STAT(UWowUiSubsystem, STATGROUP_Tickables); }

	// ---- What is offered ---- (only maps and modes that are there)
	static const TArray<FWowOffer>& Modes();
	static const TArray<FWowOffer>& Hours();
	static TArray<FWowOffer> Maps();
	static const TArray<int32>& Squads();
	static const FWowOffer* FindMode(FName Id);
	static const TArray<FWowOffer>& Missions();
	// The mode being played, by its class (also on a client); null for one the lobby does not know.
	static const FWowOffer* ModeOf(const AGameStateBase* State);
	// The picture of a level ("art_map_riyadh"), the general one when it has none.
	static FName PictureOfMap(FName Level);

	// ---- Going there ----
	void StartMatch(const FWowMatchChoice& Choice);
	void GoToMenu();
	// A room of this device's own (Online/WowOnline.h has the options), and somebody's server: the picture
	// stays until he is in it, or until UWowOnline says it came to nothing.
	void OpenRoom(FName Map, FName Mode, FName Hour, const FString& Options);
	void GoToServer(FName Map, FName Mode);
	// Everything stands behind the picture until the map is up, its soldier there and its first light in.
	bool IsTravelling() const { return Curtain.IsValid(); }

	// ---- Sound ----
	static void Play(FName Sound, float Volume = 1.f, float Pitch = 1.f);
	void PlayMusic(bool bOn);
	void ApplyVolumes();

	// ---- The graphics levels this machine can hold ----
	FWowFitting Fitting;
	bool bPlanned = false;   // a phone's plan looked at

	// ---- The hands ----
	static bool UsingPad() { return bPadInHand; }
	static void NotePad(bool bPad);

	// ---- The keys ---- (the controller hands over the context it built; the settings page changes it)
	void TakeKeys(UInputMappingContext* Context);
	const Wow::Keys::Bindings& Keys() const { return Bound; }
	FKey KeyOf(const FString& Slot) const;
	// The first key of an action for the hand in use ("Button256"), for the HUD's prompts.
	FKey KeyFor(FName Action, bool bPad) const;
	// The key of a button of the rules as it is written in a sentence, for what the player holds now.
	static FText KeyName(const APlayerController* PC, uint32 Button);
	void Rebind(const FString& Slot, const FKey& Key);
	void ResetKeys();
	// The actions the last Rebind left with no key.
	const TArray<FString>& LastLosers() const { return Losers; }

private:
	void ShowCurtain(FName Map, FName Mode, FName Hour, FName Picture, const FText& Title = FText::GetEmpty());
	void DropCurtain();
	void Travel(const FString& Map, const FString& Options);
	void ApplyKeys();
	void SaveKeys();

	static bool bPadInHand;
	static TWeakObjectPtr<UWowUiSubsystem> Last;

	TSharedPtr<IInputProcessor> Watcher;
	TSharedPtr<SWowCurtain> Curtain;
	// The journey: a frame for the picture to be seen, the map's package read beside it, then the map itself.
	enum class ELeg : uint8 { None, Shown, Reading, Opening, Joining, Settling, Lifting };
	ELeg Leg = ELeg::None;
	int32 LegFrames = 0;
	double LegAt = 0.0;
	FString GoingTo;
	FString GoingWith;
	TWeakObjectPtr<UWorld> LeftBehind;
	// What was read ahead, held until the map is opened from it.
	UPROPERTY()
	TObjectPtr<UPackage> ReadAhead = nullptr;
	UPROPERTY()
	TObjectPtr<UWorld> ReadWorld = nullptr;

	UPROPERTY()
	TObjectPtr<UAudioComponent> Music = nullptr;
	int32 Track = -1;
	bool bMusic = false;
	TWeakObjectPtr<UWorld> VolumesIn;
	TWeakObjectPtr<UWorld> ArtLeftIn;   // the match whose beginning took the menus' pictures off the memory

	Wow::Keys::Bindings Bound;
	UPROPERTY()
	TObjectPtr<UInputMappingContext> Context = nullptr;
	// Each mapping of the context, by its slot.
	TArray<FString> SlotOfMapping;
	TArray<FString> Losers;
};
