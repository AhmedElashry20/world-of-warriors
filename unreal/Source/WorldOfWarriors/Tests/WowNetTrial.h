// Two to four real clients and a server on one machine, each its own process, playing a set list by
// simulated keys: they come in, walk, run, shoot each other, die, come back, take things up, change
// weapons, throw, heal, drop out and return, and finish the match. Each process writes what it holds
// (places, health, rounds, scores, shots) with this machine's one clock; Tools/net_table.py puts the
// server's beside each client's. Tools/net_test.sh runs it. Nothing of this exists without -WowTrial
// on the command line, nor in a shipping build.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Info.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowNetTrial.generated.h"

class APlayerController;
class AWowCharacter;

// What the players do now, from the server to all of them.
UCLASS(NotPlaceable, Transient)
class AWowTrialSheet : public AInfo
{
	GENERATED_BODY()

public:
	AWowTrialSheet();
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	UPROPERTY(Replicated)
	int32 Step = -1;
	// The players' names, in pairs of enemies: the first against the second, the third against the fourth.
	UPROPERTY(Replicated)
	TArray<FString> Cast;
	// The one who drops out and comes back.
	UPROPERTY(Replicated)
	FString Leaver;
};

UCLASS()
class UWowNetTrial : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override { RETURN_QUICK_DECLARE_CYCLE_STAT(UWowNetTrial, STATGROUP_Tickables); }

	enum EStep : int32
	{
		Gather, Walk, Run, DuelA, DuelB, Kill, Back, Loot, Pistol, Rifle, Throw, Hurt, Heal, Leave, Returned, Crowd, Finish, Result, Over
	};

	UFUNCTION()
	void HeardShot(FVector From, FVector To);
	UFUNCTION()
	void HeardBurst(int32 Kind, FVector Where);

private:
	void Say(const TCHAR* Kind, const FString& Rest);
	void Note(bool bServer);
	void Listen();
	void Direct(float DeltaTime);
	void Play(APlayerController* PC, float DeltaTime);
	void Lie(APlayerController* PC, float DeltaTime);
	void Enter(int32 Step);
	void LetGo(APlayerController* PC);
	void Hold(APlayerController* PC, const FKey& Key, bool bDown);
	AWowCharacter* Named(const FString& Name) const;
	bool OpenPair(int32 Which, double Apart, FVector& A, FVector& B) const;

	TUniquePtr<FArchive> Out;
	FString Me;            // "server", or the player's name
	FString Plan;          // "full", "crowd", "cheat"
	int32 Wanted = 2;
	UPROPERTY()
	AWowTrialSheet* Sheet = nullptr;
	double StepAt = 0.0;   // this machine's clock
	int32 Seen = -1;       // the step a client is in
	double LastFull = 0.0;
	double LastNet = 0.0;
	TSet<FKey> Down;
	TSet<TWeakObjectPtr<UObject>> Heard;
	float Swing = 0.f;
	FVector LastOwn = FVector::ZeroVector;
	bool bHasOwn = false;
	int32 Lies = 0;
	uint32 LieSeq = 1000000;
	double LieAt = 0.0;
	bool bSentAway = false;
};
