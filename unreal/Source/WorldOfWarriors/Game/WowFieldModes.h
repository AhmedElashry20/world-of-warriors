// The modes fought for places on the ground, and free for all (the rules are WowMatch's and WowWar's):
//   AWowDominationGameMode: Call of Duty's Domination: three places with a mast each; held ones earn the
//     points.
//   AWowHardpointGameMode: Call of Duty's Hardpoint: one place that moves every minute, called twenty
//     seconds before; a team alone in it earns a point a second.
//   AWowWarGameMode: the war of armies: five places in a row between the two sides; the one held long
//     enough falls and the front moves on. A chapter of the campaign (?chapter=1..5) has its own numbers.
//   AWowFreeForAllGameMode: everyone for himself.
// The places are the level's own (AWowStrongpoint), by their real names.
#pragma once

#include "CoreMinimal.h"
#include "Game/WowGameMode.h"
#include "Rules/WowWar.h"

#include "WowFieldModes.generated.h"

class AWowStrongpoint;

UCLASS()
class WORLDOFWARRIORS_API AWowDominationGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowDominationGameMode();
	virtual void InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage) override;

protected:
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;
	virtual void PairGoals(int32 Side, int32 Pairs, std::vector<Wow::Squad::Goal>& Out) override;
	virtual FVector FightAt(int32 Side) const override;

private:
	void Gather();
	UPROPERTY(Transient)
	TArray<TObjectPtr<AWowStrongpoint>> Places;
	TUniquePtr<Wow::Domination> Flags;
	std::vector<std::array<int, 2>> At;
	// Side * 64 + pair -> the flag it goes for.
	TMap<int32, int32> GoesFor;
	double ChooseLeft = 0.0;
};

UCLASS()
class WORLDOFWARRIORS_API AWowHardpointGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowHardpointGameMode();
	virtual void InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage) override;

protected:
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;
	virtual void PairGoals(int32 Side, int32 Pairs, std::vector<Wow::Squad::Goal>& Out) override;
	virtual FVector FightAt(int32 Side) const override;

private:
	void Gather();
	AWowStrongpoint* PlaceAt(const Wow::Vec2& P) const;
	UPROPERTY(Transient)
	TArray<TObjectPtr<AWowStrongpoint>> Places;
	TUniquePtr<Wow::Hardpoint> Zone;
	bool bWarned = false;
};

UCLASS()
class WORLDOFWARRIORS_API AWowWarGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowWarGameMode();
	virtual void InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage) override;

protected:
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;
	virtual void PairGoals(int32 Side, int32 Pairs, std::vector<Wow::Squad::Goal>& Out) override;
	virtual FVector FightAt(int32 Side) const override;
	virtual double WaitFor(const AController* Victim) const override;

private:
	void Gather();
	UPROPERTY(Transient)
	TArray<TObjectPtr<AWowStrongpoint>> Places;
	TUniquePtr<Wow::War::Front> Front;
	int32 Chapter = 1;
	bool bLate = false;
};

UCLASS()
class WORLDOFWARRIORS_API AWowFreeForAllGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowFreeForAllGameMode();
	virtual void InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage) override;

	// How many fight, each alone.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	int32 Fighters = 8;
};
