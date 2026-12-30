// What a player can send us when something went wrong: one small text file for each time the game was
// opened, in the folder of its logs (the account's page opens it). The game that players get writes no
// log of its own, so this says the little that is needed: the version, the device, each map with how
// long it took and how fast it ran, why a connection ended, and whether the last run ended by itself.
// No name, account, address or place is in it; anybody may read it before sending it.
#pragma once

#include "CoreMinimal.h"
#include "Engine/EngineBaseTypes.h"
#include "Subsystems/GameInstanceSubsystem.h"
#include "WowDiary.generated.h"

class UNetDriver;
class UWorld;

UCLASS()
class WORLDOFWARRIORS_API UWowDiary : public UGameInstanceSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;

	// A line with the time since the start. For what happened, never for who.
	void Note(const FString& What);
	// The folder with these files, the log and what a crash leaves.
	static FString Folder();
	static void OpenFolder();
	const FString& File() const { return Path; }

private:
	void Leaving(const FString& Map);
	void Entered(UWorld* World);
	void NetworkFailed(UWorld* World, UNetDriver* Driver, ENetworkFailure::Type Kind, const FString& Why);
	void MapDone();

	FString Path;
	FString Map;
	double Began = 0.0;
	double LoadBegan = 0.0;
	double MapBegan = 0.0;
	uint64 MapFrames = 0;
	FDelegateHandle OnLeaving;
	FDelegateHandle OnEntered;
	FDelegateHandle OnFailed;
};
