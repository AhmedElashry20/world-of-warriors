// Life mode's game animals (the rules' Wow::Hunt), run by the server:
//   AWowAnimal          one animal: grazes, wanders, runs from soldiers it senses and shots it
//                       hears; hit by the same hitscan as soldiers (lag-compensated: its own pose
//                       log); its death leaves an AWowCarcass
//   AWowAnimalSpawner   keeps a few of one kind around a place, each back RespawnSeconds after it dies
// Their look (mesh, animation) is set in a Blueprint child; the rules decide everything else.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "GameFramework/Character.h"
#include "Rules/WowHunt.h"

#include "WowAnimal.generated.h"

class AWowAnimalSpawner;
class AWowCarcass;
class UDataTable;

UCLASS()
class WORLDOFWARRIORS_API AWowAnimal : public ACharacter
{
	GENERATED_BODY()

public:
	AWowAnimal();

	// Server: what it is and where its home is (the spawner calls it right after spawning).
	void Setup(const Wow::Hunt::AnimalDef& Def, uint64 Seed, AWowAnimalSpawner* From);

	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// (On a client, from the replicated death: the mind is the server's.)
	bool IsAlive() const { return !bDead && (Mind.IsSet() || !HasAuthority()); }
	virtual void BeginPlay() override;
	const Wow::Hunt::AnimalDef* Def() const { return Mind.IsSet() ? &Mind->Def() : nullptr; }
	// Where it stood at server tick `Tick` (fractional, AWowCharacter::PoseRate): feet and yaw
	// (rules units). False when it was not there then.
	bool SampleAt(double Tick, Wow::Vec3& Feet, double& Yaw) const;
	// Server: hit for `Damage` by a shot from `From` (world); true when it killed it.
	// Server: hurt by `Damage` from `From`; true when it died. `By`: who did it (the game mode is
	// told of a kill: a hunt from a conversation counts it).
	bool Hurt(float Damage, const FVector& From, AController* By = nullptr);
	// Server: a shot fired at `From` (world): the animals in earshot hear it.
	static void HeardShot(UWorld* World, const FVector& From);

	// The carcass it leaves (a Blueprint child with the look).
	UPROPERTY(EditAnywhere, Category = "Wow")
	TSubclassOf<AWowCarcass> CarcassClass;

protected:
	// Dead (everyone: the Blueprint look plays it; the body is hidden as the carcass appears).
	UPROPERTY(ReplicatedUsing = OnRep_Dead, BlueprintReadOnly, Category = "Wow")
	bool bDead = false;

	// Its top speed (cm/s), for the clients' movement (a fleeing animal must not be held to a walk).
	UPROPERTY(ReplicatedUsing = OnRep_TopSpeed)
	float TopSpeed = 120.f;

	UFUNCTION()
	void OnRep_Dead();
	UFUNCTION()
	void OnRep_TopSpeed();

private:
	void Die();
	Wow::Vec3 Feet() const;
	TOptional<Wow::Hunt::Animal> Mind;
	TWeakObjectPtr<AWowAnimalSpawner> Spawner;
	Wow::Hunt::Steer Last;
	double ThinkLeft = 0.0;
	bool bShot = false;
	Wow::Vec3 ShotFrom;
	struct FPose
	{
		double Tick = 0.0;
		Wow::Vec3 Feet;
		double Yaw = 0.0;
	};
	TArray<FPose> Poses;  // a ring, oldest overwritten
	int32 PoseNext = 0;
	int32 LastTick = -1;
	static constexpr double ThinkEvery = 0.1;
	static constexpr int32 PoseCount = 64;
};

UCLASS()
class WORLDOFWARRIORS_API AWowAnimalSpawner : public AActor
{
	GENERATED_BODY()

public:
	AWowAnimalSpawner();

	// The kinds (rows of FWowAnimalRow: Content/Data/Animals.csv) and which one lives here.
	UPROPERTY(EditAnywhere, Category = "Wow")
	TObjectPtr<UDataTable> Animals;

	UPROPERTY(EditAnywhere, Category = "Wow")
	FName Kind = FName(TEXT("gazelle"));

	UPROPERTY(EditAnywhere, Category = "Wow")
	TSubclassOf<AWowAnimal> AnimalClass;

	UPROPERTY(EditAnywhere, Category = "Wow", meta = (ClampMin = "1", ClampMax = "12"))
	int32 Count = 4;

	// How far from the spawner they appear (cm).
	UPROPERTY(EditAnywhere, Category = "Wow")
	float Radius = 1500.f;

	virtual void BeginPlay() override;

	// Server: one of its animals died; another comes after the kind's RespawnSeconds.
	void Died();

private:
	void SpawnOne();
	bool Find(Wow::Hunt::AnimalDef& Out) const;
	int32 Spawned = 0;
};
