// The combat operation's transport: it waits on a desert strip with its ramp down while the squad
// walks aboard, rolls, is next seen banking round onto its line, crosses the fighting area with the
// ramp open, and climbs away. One actor on the server; every machine works out where it is from the
// same few times (Wow::Drop::Flight), so all see the same and what stands in the hold stands still in
// it: the riders' movement is based on this actor's root, their places sent in the plane's own space.
// The drawing (UWowOpSet), the lights and the sounds are only where somebody looks.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Rules/WowDrop.h"

#include "WowPlane.generated.h"

class AWowCharacter;
class UAudioComponent;
class UMaterialInstanceDynamic;
class UPointLightComponent;
class USpotLightComponent;
class UBoxComponent;
class UStaticMeshComponent;
class UWowOpSet;

// The round's flight as sent (server times in seconds, places in cm).
USTRUCT()
struct FWowSortie
{
	GENERATED_BODY()

	UPROPERTY()
	FVector From = FVector::ZeroVector;
	UPROPERTY()
	FVector Velocity = FVector::ZeroVector;
	UPROPERTY()
	float Duration = 0.f;
	UPROPERTY()
	float Turn = 1.f;
	// The strip: where the plane stands on it, and which way it will roll (degrees).
	UPROPERTY()
	FVector Strip = FVector::ZeroVector;
	UPROPERTY()
	float StripYaw = 0.f;
	// When boarding began, and when the ramp went up and it rolled (0: still boarding).
	UPROPERTY()
	double BoardAt = 0.0;
	UPROPERTY()
	double RollAt = 0.0;
	// When the commander sends them aboard: at the end of what he has to say, or sooner.
	UPROPERTY()
	double GoAt = 0.0;
};

UCLASS(NotBlueprintable)
class WORLDOFWARRIORS_API AWowPlane : public AActor
{
	GENERATED_BODY()

public:
	AWowPlane();

	enum class ELeg : uint8 { Board, Roll, Fly, Gone };

	// Server: the round's flight, boarding from now on the strip.
	void Prepare(const Wow::Drop::Flight& Flight, const FVector& Strip, float StripYaw);
	// Server: the ramp up and away. Returns the server time it will come over the area.
	double Roll();
	// Server: this round's place aboard (a seat, a place in the file behind the ramp) for `Who`.
	int32 SeatOf(const AWowCharacter* Who);
	// The how manieth of them `Who` is (his place in the hall and before the commander).
	int32 OrderOf(const AWowCharacter* Who);
	// Server: whether everyone alive (the players among them only) is in the hold.
	bool AllAboard(bool bPlayers) const;
	// Server: the commander sends them aboard now, whatever he has not said yet.
	void MoveOut();
	// Server: where a bot aboard goes now (world direction, at most unit length), whether it runs, and
	// whether it leaps (each at its own share of the way over the area).
	FVector BotWish(AWowCharacter* Bot, bool& bLeap, bool& bHurry);
	// Which way a bot that stands looks (degrees): at the commander while he talks.
	double BotFaces(const AWowCharacter* Bot) const;
	// What the commander says now, and how far into it he is (seconds).
	Wow::Drop::Talk::Line Says(double& Into) const;
	// Which of the round's tasks he gives them.
	int32 Job() const;
	// Whether he has told them all, and they are to go aboard.
	bool IsTold() const { return Clock >= Sortie.GoAt; }
	// Whom nobody plays: the commander.
	static const FName ChiefTag;

	const FWowSortie& GetSortie() const { return Sortie; }
	ELeg Leg() const;
	// Seconds from the area's edge (below 0 before it).
	double Seconds() const;
	double Share() const;
	// The hold as the rules walk it, now.
	Wow::Drop::Hold::State Hold() const;
	// The plane's velocity now (cm/s).
	FVector GoingAt() const;
	// The hold's space and the world's (cm, the plane as it lies now).
	Wow::Vec3 ToHold(const FVector& World) const;
	FVector FromHold(const Wow::Vec3& Local) const;

	// This world's plane (null: none).
	static AWowPlane* In(const UWorld* World);

	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

private:
	UPROPERTY(VisibleAnywhere, Category = "Wow")
	UBoxComponent* Base = nullptr;

	UPROPERTY(ReplicatedUsing = OnRep_Sortie)
	FWowSortie Sortie;
	UFUNCTION()
	void OnRep_Sortie();

	// The server's clock here, run evenly: a client's estimate of it steps, and the plane would jerk.
	double Clock = 0.0;
	bool bClock = false;
	void StepClock(float DeltaSeconds);
	FTransform PlaceNow() const;
	Wow::Drop::Flight FlightOf() const;

	TMap<TWeakObjectPtr<const AWowCharacter>, int32> Seats;
	TMap<TWeakObjectPtr<const AWowCharacter>, int32> Orders;
	// Where he stands on the strip (cm), which does not move with the plane.
	FVector OnStrip(const Wow::Vec3& Local) const;
	int32 NextSeat = 0;
	double JumpShareOf(int32 Seat) const;
	// When `Bot` leaves: at a moment of its own, or just after the player it keeps with.
	double GoesAt(const AWowCharacter* Bot, int32 Seat) const;
	// Each who has left, and when (the share of the way over the area).
	TMap<TWeakObjectPtr<const AWowCharacter>, double> Left;

	// ---- What is seen and heard
	void Build();
	void Look(float DeltaSeconds);
	void Listen(float DeltaSeconds);
	void StepFade(float DeltaSeconds);
	UStaticMeshComponent* Part(const TCHAR* Mesh, USceneComponent* On, const FVector& At = FVector::ZeroVector);

	UPROPERTY(Transient)
	UWowOpSet* Set = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* Ramp = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* Door = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* Gear = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* Strip = nullptr;
	// The hall they come out of, the leaves of its door and its lamps.
	UPROPERTY(Transient)
	UStaticMeshComponent* Hall = nullptr;
	UPROPERTY(Transient)
	TArray<UStaticMeshComponent*> Leaves;
	UPROPERTY(Transient)
	TArray<UPointLightComponent*> HallLights;
	void StepHall();
	// The commander: each machine's own, seen and never met.
	UPROPERTY(Transient)
	AWowCharacter* Chief = nullptr;
	bool bChiefCame = false;
	void StepChief();
	UPROPERTY(Transient)
	TArray<UStaticMeshComponent*> Props;
	UPROPERTY(Transient)
	TArray<UStaticMeshComponent*> Discs;
	UPROPERTY(Transient)
	TArray<UStaticMeshComponent*> Flaps;
	UPROPERTY(Transient)
	TArray<UStaticMeshComponent*> Heat;
	UPROPERTY(Transient)
	UStaticMeshComponent* Desert = nullptr;
	// The map's own hills and sea, out of the way while the plane stands on its strip.
	TArray<TWeakObjectPtr<UStaticMeshComponent>> Country;
	bool bCountryAway = false;
	void ShowCountry(bool bShow);
	UPROPERTY(Transient)
	TArray<UStaticMeshComponent*> Dust;
	void BlowDust(bool bGround);
	UPROPERTY(Transient)
	TArray<UMaterialInstanceDynamic*> Skins;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* RedLamp = nullptr;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* GreenLamp = nullptr;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* Strobes = nullptr;
	UPROPERTY(Transient)
	TArray<UPointLightComponent*> HoldLights;
	UPROPERTY(Transient)
	UPointLightComponent* JumpLight = nullptr;
	UPROPERTY(Transient)
	UPointLightComponent* Beacon = nullptr;
	UPROPERTY(Transient)
	UAudioComponent* Drone = nullptr;
	UPROPERTY(Transient)
	UAudioComponent* Rush = nullptr;

	bool bBuilt = false;
	float Spin = 0.f;
	float PropRate = 0.f;
	float Fade = 0.f;
	float Flex = 0.f;
	FVector EarWas = FVector::ZeroVector;
	bool bEar = false;
	float Pitched = 1.f;
};
