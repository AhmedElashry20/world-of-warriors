// A thrown grenade (frag, smoke or stun) in the world. The server flies it with the rules'
// Wow::GrenadeSim (bounces off the static world, rolls, fuse) and decides what it does when the fuse
// runs out; clients see it through replicated movement and the burst event.
//   Frag: damage falling off with distance to everyone with a clear line (armour takes its share).
//   Smoke: a cloud for 25 s that hides whoever is behind it (UWowSmokeSubsystem, the AI's sight).
//   Stun: blinds whoever sees it go off, the more the nearer and the more they face it.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowCombat.h"

#include "WowThrowable.generated.h"

class UStaticMeshComponent;

DECLARE_DYNAMIC_MULTICAST_DELEGATE_TwoParams(FWowBurstEvent, int32, Kind, FVector, Where);

UCLASS()
class WORLDOFWARRIORS_API AWowThrowable : public AActor
{
	GENERATED_BODY()

public:
	AWowThrowable();

	// Server: starts the flight. `Velocity` in Unreal units (cm/s); `FuseLeft` after cooking.
	void Launch(int32 InKind, const FVector& Velocity, double FuseLeft, AController* InThrower);

	UFUNCTION(BlueprintPure, Category = "Wow")
	int32 GetKind() const { return Kind; }

	// Everyone: it went off here (effects, sound).
	UPROPERTY(BlueprintAssignable, Category = "Wow")
	FWowBurstEvent OnBurst;

	// Server: what a blast at `Where` does to everyone round it, the grenade's harm falling off as its own does.
	// `By` is who set it off, `With` what the kill is put down to; `Through` gives no cover from it (the grenade).
	static void Harm(UWorld* World, const FVector& Where, AController* By, FName With, const AActor* Through);
	// Server: every bot in earshot hears it, the game and the town around.
	static void Heard(UWorld* World, const FVector& Where);

	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

protected:
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	UStaticMeshComponent* Body = nullptr;

	UPROPERTY(ReplicatedUsing = OnRep_Kind)
	int32 Kind = Wow::Throwables::Frag;
	// Its model, by what it is (the weapons' set; a Blueprint's own art stays).
	UFUNCTION()
	void OnRep_Kind();

	UFUNCTION(NetMulticast, Reliable)
	void MulticastBurst(FVector Where);

private:
	void Burst();
	void Stun(const FVector& Where);

	Wow::GrenadeSim Sim;
	TWeakObjectPtr<AController> Thrower;
	bool bFlying = false;
	double SeenFrom = 0.0;  // the world's time the thrower's own hand is seen to let it go
};
