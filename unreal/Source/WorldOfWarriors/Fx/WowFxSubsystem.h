// Effects on a player's machine (never on a dedicated server), from the rules' Wow::Fx: tracers,
// the muzzle flash (a card and a short light), what a bullet strikes (a puff and its sound by the
// surface, a hole except in flesh), dust kicked up in the sand, a grenade's blast (four layers, a
// flash, lights, a scorch mark that fades).
#pragma once

#include "CoreMinimal.h"
#include "Rules/WowCombat.h"
#include "Rules/WowFx.h"
#include "Rules/WowWeather.h"
#include "Subsystems/WorldSubsystem.h"
#include "Tickable.h"

#include "WowFxSubsystem.generated.h"

class AWowCharacter;
class UDecalComponent;
class UMaterialInterface;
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

	// One tick's shots from `Shooter` (its muzzle `From`, each pellet's end; bit i of `Bodies`: pellet
	// i struck a soldier, as the server says).
	void Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, int32 Bodies = 0);
	// A grenade going off (Wow::Throwables kind).
	void Burst(int32 Kind, const FVector& Where);
	// Dust at the feet (a step or a landing in the sand), `Carried` the walker's velocity (cm/s).
	void Dust(const FVector& At, double Strength, const FVector& Carried);
	// Others heard firing lately (where from, when, by the world's clock): the compass shows them.
	struct FHeardShot
	{
		TWeakObjectPtr<const AWowCharacter> Who;
		FVector At = FVector::ZeroVector;
		double Time = 0.0;
	};
	const TArray<FHeardShot>& HeardShots() const { return Heard; }
	// The wind the dust and smoke drift with (m/s, Unreal axes): the clock-made wind each tick
	// (AWowGameState::WindNow); a world without the game state keeps the one set here.
	void SetWind(const FVector& MetresPerSecond) { Wind = MetresPerSecond; }

	// How far on the night is, 0 (day) to 1: the city's lamps burn by it.
	float NightShare() const { return FMath::Max(0.f, ShownNight); }

private:
	void Puff(const Wow::Fx::Puff& Look, const FVector& At, const FVector& Direction);
	void Light(const FVector& At, float Intensity, double Seconds);
	void Impact(const FVector& From, const FVector& End, bool bBody, bool bSound);
	UDecalComponent* Decal(UMaterialInterface* Material, const FVector& At, const FVector& Normal, double Size, double Depth, float LifeSpan,
		float FadeDelay);
	bool Ear(FVector& Out) const;
	// The air each tick: the wind, and the map's height fog thickened by the dust (Wow::Weather).
	void StepAir(float DeltaTime);
	// The map's sun (its first directional light) moved by the hour of the world or the match
	// (Wow::Weather::Sun): day and night. The light must be Movable.
	void StepSun(double Hour, const Wow::Balance& B, double Dust);
	// The rain round the camera (the set's Rain, its rate by the sky's rain) and the weather's
	// parameters for the materials (the set's Weather: Wet, Rain, Dust).
	void StepRain(float DeltaTime, const Wow::Weather::Sky& Sky);

	UPROPERTY()
	UWowFxSet* Set = nullptr;

	// The actor holding the flash lights (components need an owner).
	UPROPERTY()
	AActor* Host = nullptr;

	UPROPERTY()
	TArray<UPointLightComponent*> Lights;
	TArray<double> LightLeft;

	struct FTracerSlot
	{
		Wow::Fx::Tracer Rules;
		TWeakObjectPtr<UNiagaraComponent> Beam;
	};
	TArray<FTracerSlot> Tracers;

	TArray<TWeakObjectPtr<UDecalComponent>> Holes;
	Wow::Fx::Ring HoleRing{Wow::Fx::MaxHoles};
	TArray<TWeakObjectPtr<UDecalComponent>> Scorches;
	Wow::Fx::Ring ScorchRing{8};
	// Beyond these (metres from the camera) shots leave no marks and flashes no light.
	static constexpr double MarksWithin = 150.0;
	static constexpr double LightsWithin = 50.0;
	FVector Wind = FVector::ZeroVector;
	// The map's height fog and its own density (the clear air); looked for again now and then.
	TWeakObjectPtr<class UExponentialHeightFogComponent> Fog;
	float ClearFog = 0.f;
	double FogLookLeft = 0.0;
	double ShownDust = -1.0;  // (-1: none shown yet)
	double ShownRain = -1.0;
	double ShownWet = -1.0;
	double ShownFog = -1.0;
	TWeakObjectPtr<UNiagaraComponent> RainNow;
	double RainRetryLeft = 0.0;
	static constexpr float RainMostPerSec = 12000.f;  // streaks a second in the heaviest rain
	TWeakObjectPtr<class ADirectionalLight> SunLight;
	float SunIntensity = 0.f;
	float SunWarmth = 5200.f;
	static constexpr float MoonWarmth = 9000.f;  // K
	double SunYaw = 0.0;
	UPROPERTY(Transient)
	UMaterialParameterCollection* City = nullptr;
	float ShownNight = -1.f;
	UPROPERTY(Transient)
	class UPostProcessComponent* Eye = nullptr;
	static constexpr float NightExposure = -0.15f;  // (by day the level's own: 0.3)
	double SunLookLeft = 0.0;
	Wow::Math::Random Rng{0x6678ull};
	TArray<FHeardShot> Heard;  // one per shooter, the latest
};
