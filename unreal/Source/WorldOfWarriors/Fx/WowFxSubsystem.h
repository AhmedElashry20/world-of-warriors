// Effects on a player's machine (never on a dedicated server), by the rules' Wow::Fx: the muzzle's
// flash, gas and spent cases, tracers, what a bullet strikes (dust, chips, sparks, a hole, by what the
// wall is made of), blood, grenades, and the weather: rain, lightning, the dust storm's wall, the sun and
// the night. In parts: WowFxShots.cpp, WowFxBlood.cpp, WowFxBlast.cpp, WowFxWeather.cpp; the cards they
// all draw with are WowFxCards'.
#pragma once

#include "CoreMinimal.h"
#include "Fx/WowFxCards.h"
#include "Engine/Scene.h"
#include "Rules/WowCombat.h"
#include "Rules/WowFx.h"
#include "Rules/WowWeather.h"
#include "Subsystems/WorldSubsystem.h"
#include "Tickable.h"

#include "WowFxSubsystem.generated.h"

class APlayerController;
class AWowCharacter;
class UAudioComponent;
class UDecalComponent;
class UMaterialInstanceDynamic;
class UMaterialInterface;
class UMaterialParameterCollection;
class UPointLightComponent;
class UPostProcessComponent;
class UStaticMeshComponent;
class UTexture2D;
class UWowFxCards;
class UWowFxSet;
class UWowFxSurfaces;
struct FHitResult;

UCLASS()
class WORLDOFWARRIORS_API UWowFxSubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void OnWorldBeginPlay(UWorld& InWorld) override;
	virtual void Deinitialize() override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

	// One tick's shots from `Shooter` (its eye `From`, each pellet's end; bit i of `Bodies`: pellet
	// i struck a body, as the server says), fired with `Data` (null: what he holds).
	void Volley(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, int32 Bodies = 0, const Wow::WeaponData* Data = nullptr);
	// The bodies of a volley this machine drew already as its own prediction (the server's word on them
	// comes after): their blood alone.
	void Bodies(const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends, int32 Bits, const Wow::WeaponData* Data = nullptr);
	// A soldier struck: where, the bullet's way, what it took off him (health points), whether it was his
	// last. The same hit told twice (by the volley and by the soldier) is drawn once.
	void Hit(const AWowCharacter* Who, const FVector& Where, const FVector& Direction, float Amount, bool bKilled);
	// A grenade going off (Wow::Throwables kind).
	void Burst(int32 Kind, const FVector& Where);
	// A parked car going up (its middle, how it stands, how far it reaches), its smoke while it burns (0 thin
	// and grey .. 1 black), and ground spice in the air (UWowStreetHarm).
	void CarBurst(const FVector& Middle, const FQuat& Turn, const FVector& Half);
	void CarSmoke(const FVector& At, float Black, float Much);
	// A flame on `Foot` for the next second or so, `Wide` cm across its picture: a fire is a few of these, one after another.
	// `Carried`: the speed of whoever it burns on (cm/s).
	void Flame(const FVector& Foot, float Wide, float Tall, float Burns, const FVector& Carried = FVector::ZeroVector);
	// The thin smoke off clothes that burn, or have just gone out.
	void Smoulder(const FVector& At, float Much, const FVector& Carried);
	void Powder(const FVector& At, const FLinearColor& Colour, float Much = 1.f);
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
	// How open the sky is over the eye (0 under a roof .. 1), while it rains.
	float OpenSky() const { return EyeOpen; }

	// ---- For the pictures' test (Tests/WowFxTests.cpp).
	// Something struck of a given stuff, whatever is really there.
	void Struck(Wow::Fx::Surface What, const FVector& At, const FVector& Normal, const FVector& Way, float Light = 0.7f);
	UWowFxCards* GetCards() const { return Cards; }
	// The storm's wall held this far off (metres), the next bolt now.
	void HoldFront(double Metres) { HeldFront = Metres; }
	void StrikeNow(double Bearing, double Distance);
	// The way the wall runs over the ground (zero while there is none).
	FVector2D FrontWay() const { return WallWay; }

private:
	// ---- The whole (WowFxSubsystem.cpp)
	bool Ear(FVector& Out) const;
	AWowCharacter* Mine() const;
	const Wow::Balance& Numbers() const;
	FVector Around(const FVector& Way, double Degrees);
	double Between(double A, double B) { return Rng.Range(A, B); }
	// A short light: `Power` 1 a rifle's flash, warm unless told.
	void Light(const FVector& At, float Power, double Seconds, double RangeM, const FLinearColor& Colour = FLinearColor(1.f, 0.62f, 0.3f));
	void StepLights(float DeltaTime);
	UDecalComponent* Decal(UMaterialInterface* Material, const FVector& At, const FVector& Normal, double Size, double Depth, const FLinearColor& Mark,
		float LifeSpan, float FadeDelay, double Roll);
	void PlayAt(const char* Key, const FVector& At, double Db);
	UAudioComponent* Loop(UAudioComponent*& Slot, FName Sound, float Volume);
	static void Keep(TArray<TWeakObjectPtr<UDecalComponent>>& Slots, Wow::Fx::Ring& Ring, UDecalComponent* New);

	// ---- Shots (WowFxShots.cpp)
	struct FMuzzle
	{
		FVector At = FVector::ZeroVector;
		FVector Fore = FVector::ForwardVector;
		FVector Right = FVector::RightVector;
		FVector Up = FVector::UpVector;
		FVector Port = FVector::ZeroVector;      // where the spent cases leave, if that is known
		bool bKnown = false;
	};
	FMuzzle MuzzleOf(const AWowCharacter* Shooter, const FVector& Eye, const FVector& Toward, FName Hold) const;
	void Flash(const AWowCharacter* Shooter, const FMuzzle& From, const Wow::Fx::Muzzle& Look, bool bOwn, bool bQuiet);
	void Impact(const FVector& From, const FVector& End, bool bSound);
	void Marked(Wow::Fx::Surface What, const FVector& At, const FVector& Normal, const FVector& Way, float Pale, bool bSound, bool bHole);
	Wow::Fx::Surface SurfaceAt(const FHitResult& Hit, float& Pale) const;
	void Fly(const FVector& From, const FVector& To, double Speed, double Length, bool bRicochet);
	void StepTracers(float DeltaTime);
	void StepOwnFlash(float DeltaTime);
	void Eject(const FMuzzle& From, const Wow::Fx::Muzzle& Look, const FVector& Carried);
	void StepCases(float DeltaTime);
	void StepBarrels(float DeltaTime);

	// ---- Blood (WowFxBlood.cpp)
	bool Bleeds() const;
	void Stain(const FVector& At, const FVector& Normal, const FVector& Flew, float Size);
	void OnBodyOf(const AWowCharacter* Who, const FVector& Where, const FVector& Direction, float Amount, bool bEntry);
	void StepWounded(float DeltaTime);
	void StepMarks(float DeltaTime);
	void StepView(float DeltaTime);
	void Warm();

	// ---- Grenades (WowFxBlast.cpp)
	void Frag(const FVector& Where);
	void StepClouds(float DeltaTime);

	// ---- The weather (WowFxWeather.cpp)
	// The air each tick: the wind, and the map's height fog thickened by the dust (Wow::Weather).
	void StepAir(float DeltaTime);
	// The whole picture's numbers over the level's own (Fx/WowPicture.cpp), when one has changed.
	void StepPicture();
	// The map's sun (its first directional light) moved by the hour of the world or the match
	// (Wow::Weather::Sun): day and night. The light must be Movable.
	void StepSun(double Hour, const Wow::Balance& B, double Dust);
	// Where the sun or the moon stands, the city's lamps, the eye that opens to the dark.
	void StepNight(const Wow::Weather::SunAt& S);
	void StepRain(float DeltaTime, const Wow::Weather::Sky& Sky);
	void StepRoofs(const FVector& Eye);
	void StepStorm(float DeltaTime, const Wow::Weather::Sky& Sky, const Wow::Balance& B);
	void StepPalms(float DeltaTime);
	void StepLightning(float DeltaTime, const Wow::Weather::Sky& Sky);
	struct FBoltNow
	{
		double At = 0.0;      // the world's clock
		double Bearing = 0.0;
		double Distance = 0.0;
		uint32 Seed = 0;
		bool bHeard = false;
		TArray<TPair<FVector, FVector>> Line;
		TArray<float> Wide;
	};
	void Draw(FBoltNow& Bolt) const;
	void StepClouded(const Wow::Weather::Sky& Sky);
	float RoofAt(const FVector& At) const;

	UPROPERTY(Transient)
	UWowFxSet* Set = nullptr;
	UPROPERTY(Transient)
	UWowFxSurfaces* Surfaces = nullptr;
	// The actor holding what is drawn (components need an owner).
	UPROPERTY(Transient)
	AActor* Host = nullptr;
	UPROPERTY(Transient)
	UWowFxCards* Cards = nullptr;

	UPROPERTY(Transient)
	TArray<UPointLightComponent*> Lights;
	struct FLightNow
	{
		double Left = 0.0;
		double Whole = 1.0;
		float Power = 0.f;
	};
	TArray<FLightNow> LightNow;

	struct FTracerSlot
	{
		Wow::Fx::Tracer Rules;
		bool bRicochet = false;
	};
	TArray<FTracerSlot> Tracers;
	// The flame at the player's own muzzle: it goes with the barrel, which his shot has thrown up by the next frame.
	TArray<FWowCard> OwnFlash;
	TWeakObjectPtr<const AWowCharacter> OwnFlashOf;

	TArray<TWeakObjectPtr<UDecalComponent>> Holes;
	Wow::Fx::Ring HoleRing{Wow::Fx::MaxHoles};
	TArray<TWeakObjectPtr<UDecalComponent>> Scorches;
	Wow::Fx::Ring ScorchRing{8};
	TArray<TWeakObjectPtr<UDecalComponent>> Stains;
	Wow::Fx::Ring StainRing{72};
	TArray<TWeakObjectPtr<UDecalComponent>> Pools;
	Wow::Fx::Ring PoolRing{12};
	TArray<TWeakObjectPtr<UDecalComponent>> Clothes;
	Wow::Fx::Ring ClothRing{40};

	// Blood that still spreads and dries.
	struct FMark
	{
		TWeakObjectPtr<UDecalComponent> On;
		FLinearColor Look = FLinearColor::Black;
		double Born = 0.0;
		double Spreads = 0.0;   // seconds until it is all there (0: at once)
		float Most = 1.f;
		bool bPool = false;
	};
	TArray<FMark> Marks;
	double MarksLeft = 0.0;

	// What each soldier near does: his barrel's heat, his rounds, his blood.
	struct FSoldierNow
	{
		int32 Rounds = 0;
		double LastShot = -100.0;
		float Heat = 0.f;
		double WispLeft = 0.0;
		double DripLeft = 1.0;
		double LastHit = -100.0;
		FVector LastHitAt = FVector::ZeroVector;
		float Health = -1.f;
		bool bDead = false;
		double DeadFor = 0.0;
		bool bPooled = false;
		// Knocked down: how long, whether it has gathered under him, and where the last of his trail is.
		double DownFor = 0.0;
		bool bDownPool = false;
		FVector Trail = FVector::ZeroVector;
	};
	// What a man who is down leaves under him and, crawling, after him.
	void StepDown(const AWowCharacter* Who, FSoldierNow& Him, float DeltaTime);
	TMap<TWeakObjectPtr<const AWowCharacter>, FSoldierNow> Soldiers;

	UPROPERTY(Transient)
	TArray<UStaticMeshComponent*> CaseBodies;
	struct FCase
	{
		FVector At = FVector::ZeroVector;
		FVector Velocity = FVector::ZeroVector;
		FQuat Turn = FQuat::Identity;
		FVector Spin = FVector::ZeroVector;  // radians/s
		double Delay = 0.0;
		double Age = -1.0;                   // (less than none: free)
		int32 Kind = 0;
		int32 Bounces = 0;
		bool bRests = false;
		float Half = 0.4f;
	};
	TArray<FCase> Cases;
	int32 CaseNext = 0;

	struct FCloud
	{
		FVector At = FVector::ZeroVector;
		double Born = 0.0;
		FVector Drift = FVector::ZeroVector;
		FVector Slid = FVector::ZeroVector;
		float Seed = 0.f;
	};
	TArray<FCloud> Clouds;
	UPROPERTY(Transient)
	TArray<UStaticMeshComponent*> CloudBodies;
	UPROPERTY(Transient)
	TArray<UMaterialInstanceDynamic*> CloudLooks;
	FVector LastBlast = FVector::ZeroVector;
	double LastBlastAt = -100.0;

	// What a hurt man sees.
	Wow::Fx::Hurt HurtNow;
	UPROPERTY(Transient)
	UPostProcessComponent* ViewPost = nullptr;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* ViewLook = nullptr;
	TWeakObjectPtr<const AWowCharacter> HurtWho;

	// Beyond these (metres from the camera) shots leave no marks and flashes no light.
	static constexpr double MarksWithin = 150.0;
	static constexpr double LightsWithin = 80.0;
	FVector Wind = FVector::ZeroVector;
	// The map's height fog and its own density (the clear air); looked for again now and then.
	uint32 PictureShown = 0;
	FPostProcessSettings OwnFilm;
	FVector2f OwnHaze = FVector2f::ZeroVector;
	float OwnSkyLight = 1.f;
	float OwnBeams = 1.f;
	TWeakObjectPtr<class UExponentialHeightFogComponent> Fog;
	float ClearFog = 0.f;
	float ClearBeams = 1.f;  // the map's own VolumetricFogExtinctionScale
	FLinearColor ClearFogColour = FLinearColor::Black;
	FColor ClearFogWhite = FColor::White;
	double FogLookLeft = 0.0;
	double ShownDust = -1.0;  // (-1: none shown yet)
	double ShownRain = -1.0;
	double ShownWet = -1.0;
	// The sand a storm has left on what stands in the street (0 to 1): the rain washes it off. Each machine's own, only seen.
	double Laid = -1.0;
	double ShownFog = -1.0;

	UPROPERTY(Transient)
	UStaticMeshComponent* RainBody = nullptr;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* RainLook = nullptr;
	UPROPERTY(Transient)
	UTexture2D* RoofMap = nullptr;
	static constexpr int32 RoofCells = 96;
	static constexpr double RoofCell = 50.0;  // cm
	TArray<float> Roofs;                      // the height of the first thing under the sky
	TArray<FIntPoint> RoofOf;                 // which square of the world each holds
	int32 RoofNext = 0;
	int32 RoofsUnknown = RoofCells * RoofCells;
	FVector RainFallen = FVector::ZeroVector;
	float EyeOpen = 1.f;
	double SplashDue = 0.0;
	UPROPERTY(Transient)
	UAudioComponent* RainLoop = nullptr;
	UPROPERTY(Transient)
	UAudioComponent* DripLoop = nullptr;
	UPROPERTY(Transient)
	UAudioComponent* StormLoop = nullptr;

	UPROPERTY(Transient)
	UStaticMeshComponent* WallBody = nullptr;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* WallLook = nullptr;
	FVector WallRoll = FVector::ZeroVector;
	FVector2D WallWay = FVector2D::ZeroVector;
	double HeldFront = 1.0e12;                // (less than 1e11: held, for the pictures)
	double SandDue = 0.0;
	int32 WarmLeft = 45;  // frames

	TArray<TWeakObjectPtr<class UInstancedStaticMeshComponent>> Palms;
	bool bPalmsBlow = false;
	double PalmsLeft = 0.0;

	TArray<FBoltNow> Bolts;
	double LastBolt = -1.0e9;
	UPROPERTY(Transient)
	class UDirectionalLightComponent* BoltLamp = nullptr;

	TWeakObjectPtr<class UVolumetricCloudComponent> Sky3d;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* SkyLook = nullptr;
	float ClearCover = -0.2f;
	float ClearThick = 0.008f;
	float ClearFoot = 5.f;   // km
	float ClearHigh = 10.f;
	double SkyLookLeft = 0.0;
	double ShownCloud = -1.0;

	TWeakObjectPtr<class ADirectionalLight> SunLight;
	float SunIntensity = 0.f;
	float SunWarmth = 5200.f;
	static constexpr float MoonWarmth = 9000.f;  // K
	double SunYaw = 0.0;
	UPROPERTY(Transient)
	UMaterialParameterCollection* City = nullptr;
	float ShownNight = -1.f;
	UPROPERTY(Transient)
	UPostProcessComponent* NightEye = nullptr;
	// By day under rain clouds the eye opens further than the level lets it (Tools/import_night.py: -3), or a wet
	// afternoon looks like a night; but the picture stays a little duller than a clear day's.
	UPROPERTY(Transient)
	UPostProcessComponent* RainEye = nullptr;
	static constexpr float RainOpens = -0.35f, RainDarkest = -6.f, RainWarmest = 5700.f;  // stops, EV, K
	static constexpr float NightExposure = -0.15f;  // (by day the level's own: 0.3)
	double SunLookLeft = 0.0;
	Wow::Math::Random Rng{0x6678ull};
	TArray<FHeardShot> Heard;  // one per shooter, the latest
};
