// Effects on a player's machine (never on a dedicated server), from the rules' Wow::Fx: tracers,
// the muzzle flash (a card and a short light), what a bullet strikes (a puff and its sound by the
// surface, a hole except in flesh), dust kicked up in the sand, a grenade's blast (four layers, a
// flash, lights, a scorch mark that fades).
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowCombat.h"
#include "Rules/WowFx.h"
#include "Subsystems/WorldSubsystem.h"
#include "Tickable.h"

#include "WowFxSubsystem.generated.h"

class AWowCharacter;
class UDecalComponent;
class UNiagaraComponent;
class UPointLightComponent;
class UWowFxSet;

UCLASS()
class WORLDOFWARRIORS_API UWowFxSubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void OnWorldBeginPlay(UWorld& InWorld) override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

	// One tick's shots from `Shooter` (its muzzle `From`, each pellet's end).
	void Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends);
	// A grenade going off (Wow::Throwables kind).
	void Burst(int32 Kind, const FVector& Where);
	// Dust at the feet (a step or a landing in the sand), `Carried` the walker's velocity (cm/s).
	void Dust(const FVector& At, double Strength, const FVector& Carried);
	// The wind the dust and smoke drift with (m/s, Unreal axes), when the world has one.
	void SetWind(const FVector& MetresPerSecond) { Wind = MetresPerSecond; }

private:
	void Puff(const Wow::Fx::Puff& Look, const FVector& At, const FVector& Direction);
	void Light(const FVector& At, float Intensity, double Seconds);
	void Impact(const FVector& From, const FVector& End);
	void Hole(UMaterialInterface* Material, const FVector& At, const FVector& Normal, double Size, float LifeSpan, float FadeDelay);

	UPROPERTY()
	TObjectPtr<UWowFxSet> Set;

	// The actor holding the flash lights (components need an owner).
	UPROPERTY()
	TObjectPtr<AActor> Host;

	UPROPERTY()
	TArray<TObjectPtr<UPointLightComponent>> Lights;
	TArray<double> LightLeft;

	struct FTracerSlot
	{
		Wow::Fx::Tracer Rules;
		TWeakObjectPtr<UNiagaraComponent> Beam;
	};
	TArray<FTracerSlot> Tracers;

	TArray<TWeakObjectPtr<UDecalComponent>> Holes;
	Wow::Fx::Ring HoleRing{Wow::Fx::MaxHoles};
	FVector Wind = FVector::ZeroVector;
	Wow::Math::Random Rng{0x6678ull};
};
