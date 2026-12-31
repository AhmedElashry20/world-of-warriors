// Story mode (?game=story?mission=<id>): one story mission (the rules' Wow::Story::Director). Its
// places ("start", "landmark", "landmark_approach", "mid", "extract", or any a mission names) are the
// level's AWowStoryPlace actors; those it has none of are found on its play area's streets. The server sends the enemies each step needs (bots, team 1,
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

	virtual void InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage) override;
	virtual void PostLogin(APlayerController* NewPlayer) override;
	virtual void RestartPlayer(AController* NewPlayer) override;
	virtual bool CanDamage(AController* Shooter, AController* Victim) const override;
	virtual bool CanRespawn(AController* C) const override;
	virtual void OnSoldierKilled(AController* Victim, AController* Killer, bool bHead, FName With) override;
	virtual bool BotGoal(const AController* Bot, FVector& Out) const override;
	virtual float DamageShare(const AController* By, const AController* Victim) const override;
	virtual void InitGameState() override;
	virtual void StartPlay() override;

protected:
	virtual int32 TeamOf(int32 MatchId) const override { return 0; }
	virtual void OnPlayStarted() override;
	virtual void TickPlay(float DeltaSeconds) override;
	virtual void SyncModeState() override;
	// A captive is left alone; in a stealth step the sentries see only the player, and the friends
	// hold their fire.
	virtual bool BotMayTarget(const AController* Bot, const AWowCharacter* Other) const override;
	// The sentries of a stealth step make the player out little by little.
	virtual bool BotIsWary(const AController* Bot, const AWowCharacter* Other) const override;
	virtual bool BotGuards(const AController* Bot, FVector& Place) const override;

private:
	void FindPlaces();
	// The places the level names none of, from its play area's streets (as the test bed finds them).
	void PlacesFromStreets();
	// The mission bot's id (0: none of the mission's).
	int32 IdOf(const AController* C) const;
	// Where the captive waits: the rescue step's place.
	FVector CaptiveAt() const;
	// A sentry has taken the player in, by the bots' own senses.
	bool Spotted() const;
	// Each enemy as the director knows it.
	std::vector<Wow::Story::Enemy> EnemiesNow() const;
	FVector PlaceAt(const std::string& Name) const;
	AController* Hero() const;
	int32 SpawnBot(int32 Team, const FVector& At, float Skill);
	void RemoveBot(int32 Id);
	void Carry(const Wow::Story::Orders& O);
	// A spot of the director's, put on the ground, where a body stands.
	FVector Standing(const Wow::Vec3& Spot) const;

	TUniquePtr<Wow::Story::Director> Story;
	std::map<std::string, Wow::Vec3> Places;
	std::vector<Wow::Vec3> Streets;
	// Why it was lost, or what the win finished (a string key).
	FName EndKey;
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
