// Story mode (?game=story?mission=<id>): one story mission (the rules' Wow::Story::Director) on a
// level that names its places with AWowStoryPlace actors ("start", "landmark", "landmark_approach",
// "extract", or any a mission names). The server sends the enemies each step needs (bots, team 1,
// worse shots than a match's), keeps the friends with the player or at the place, brings a fallen
// player back at the checkpoint, and tells the clients the mission's state and its radio lines.
// The missions: Content/Data/Story/<id>.story (made by unreal/Tools/make_data.py from data/story;
// package Content/Data/Story as a non-asset directory).
#pragma once

#include "CoreMinimal.h"
#include "Game/WowGameMode.h"
#include "GameFramework/Actor.h"
#include "Rules/WowStoryDirector.h"
#include "Templates/UniquePtr.h"

#include "WowStoryMode.generated.h"

class AWowBotController;

UCLASS()
class WORLDOFWARRIORS_API AWowStoryPlace : public AActor
{
	GENERATED_BODY()

public:
	AWowStoryPlace();

	// Its name in the missions' steps.
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName Place;
};

UCLASS()
class WORLDOFWARRIORS_API AWowStoryGameMode : public AWowGameMode
{
	GENERATED_BODY()

public:
	AWowStoryGameMode();
	virtual bool MayChooseGun() const override { return false; }  // (the mission's own)

	virtual void InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage) override;
	virtual void PostLogin(APlayerController* NewPlayer) override;
	virtual void RestartPlayer(AController* NewPlayer) override;
	virtual bool CanDamage(AController* Shooter, AController* Victim) const override;
	virtual bool CanRespawn(AController* C) const override;
	virtual void OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With) override;
	virtual bool BotGoal(const AController* Bot, FVector& Out) const override;
	virtual void InitGameState() override;
	virtual void StartPlay() override;

protected:
	virtual int32 TeamOf(int32 MatchId) const override { return 0; }
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;

private:
	void FindPlaces();
	FVector PlaceAt(const std::string& Name) const;
	AController* Hero() const;
	int32 SpawnBot(int32 Team, const FVector& At, float Skill);
	void RemoveBot(int32 Id);
	void Carry(const Wow::Story::Orders& O);
	// `N` spots on the ground between `Near` and `Far` m from `At`, spread round it.
	TArray<FVector> SpotsAround(const FVector& At, double Near, double Far, int32 N) const;

	TUniquePtr<Wow::Story::Director> Story;
	std::map<std::string, Wow::Vec3> Places;
	TMap<int32, TWeakObjectPtr<AWowBotController>> Bots;
	TArray<int32> FriendIds;
	int32 NextBot = -1000;
	double EndAt = -1.0;
	bool bWon = false;
	// The mission's player: the first who joined (the next, once it has left).
	TWeakObjectPtr<APlayerController> First;
	void Finish();
	// The missions each player's character has done (read at login), for the next mission.
	TMap<TWeakObjectPtr<APlayerController>, TArray<FString>> DoneBy;
	void RecordWin();
};
