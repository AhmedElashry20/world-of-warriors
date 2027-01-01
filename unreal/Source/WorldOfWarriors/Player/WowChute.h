// A soldier from the transport's ramp to the ground, as it is seen and heard: how the body sits,
// stands in the hold, leaps, falls and hangs; the parachute on its back, over its head and lying on
// the ground after; the view from behind it (the drop is watched from outside, as PUBG's); the wind.
// Drawing only: the movement (UWowMovementComponent) and the rules (Wow::Drop) decide everything, and
// a dedicated server has none of this.
#pragma once

#include "Components/ActorComponent.h"
#include "CoreMinimal.h"
#include "Rules/WowDrop.h"

#include "WowChute.generated.h"

class AWowCharacter;
class UAnimSequence;
class UAudioComponent;
class UCameraComponent;
class UMaterialInstanceDynamic;
class UStaticMeshComponent;
class UWowOpSet;
struct FWowPlay;

UCLASS(ClassGroup = (Wow))
class WORLDOFWARRIORS_API UWowChute : public UActorComponent
{
	GENERATED_BODY()

public:
	UWowChute();

	virtual void BeginPlay() override;
	virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction) override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

	// The body's clips now (UWowLookComponent::MoveBody asks): false where its own steps do (walking
	// the hold, on the ground).
	bool Pose(TMap<const UAnimSequence*, float>& To) const;
	// What is laid over them: how the whole body lies in the air, and hands with nothing in them.
	void Finish(FWowPlay& Play) const;

	// The view (AWowCharacter::UpdateView, after the eye's own): from behind the body while it is in
	// the air, back into the eye as the feet come down.
	void View(UCameraComponent* Camera, float DeltaTime);
	// What the soldier is told now: boarding, standing by, steering (empty: nothing).
	FText Hint() const;
	bool IsOutside() const { return Outside > 0.02f; }
	// He tells the others something: this gesture from now on, the last one going over into it (none: done).
	void Tell(FName Gesture) { Telling = Gesture; }
	bool IsTelling() const { return !Telling.IsNone(); }
	// Far enough out to see the player's own body (AWowCharacter::ShowBody).
	bool IsSeen() const { return Outside > 0.12f; }
	// The eye itself while the camera is elsewhere.
	FVector Eye() const { return EyeAt; }

	// For the HUD: metres over the ground, metres a second down and across.
	double Height() const { return Over; }
	double Down() const { return Falling; }
	double Across() const { return Gliding; }

private:
	AWowCharacter* Soldier() const;
	void Enter(Wow::Drop::Phase Was, Wow::Drop::Phase Now);
	void StepBody(float DeltaTime);
	void StepCanopy(float DeltaTime);
	void StepPack();
	void StepSounds(float DeltaTime);
	void StepAir(float DeltaTime);
	void Shroud(float DeltaTime);   // the canopy down on the ground
	UStaticMeshComponent* Piece(const TCHAR* Mesh, USceneComponent* On, bool bShadow = true);
	UAudioComponent* Voice(const TCHAR* Name, USceneComponent* On, bool bFlat);
	void Say(const TCHAR* Name, const FVector& At, float Volume, float Pitch, float Reach) const;
	bool IsMine() const;

	UPROPERTY(Transient)
	UWowOpSet* Set = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* Canopy = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* Lines = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* Pack = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* Streaks = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* Puff = nullptr;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* Cloth = nullptr;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* StreakLook = nullptr;
	UPROPERTY(Transient)
	UAudioComponent* Wind = nullptr;
	UPROPERTY(Transient)
	UAudioComponent* Flap = nullptr;

	Wow::Drop::Phase PhaseWas = Wow::Drop::Phase::Ground;
	FName Telling;
	float Since = 100.f;         // seconds in this phase
	float Dropped = 100.f;       // seconds since the feet came down from a drop
	float TouchDown = 0.f;       // metres a second across as they did
	bool bRolled = false;
	// Led smoothly: the fall's steepness, the steering (-1 left .. 1 right), the flare, sitting.
	float Steep = 0.f;
	float Steer = 0.f;
	float FlareSeen = 0.f;
	float Sitting = 0.f;
	float Swing = 0.f;
	float SwingRate = 0.f;
	float Pull = 0.f;
	float YawWas = 0.f;
	double Over = 0.0;
	double Falling = 0.0;
	double Gliding = 0.0;
	FQuat Turned = FQuat::Identity;    // the whole body, in the capsule's space
	FVector About = FVector::ZeroVector;
	FVector Moved = FVector::ZeroVector;

	// The view.
	float Outside = 0.f;
	float Dimmed = 0.f;
	float Back = 200.f;
	float Rise = 0.f;
	float Side = 40.f;
	float Wide = 84.f;
	float Jolt = 0.f;
	FVector EyeAt = FVector::ZeroVector;

	// The canopy after the landing: where it was left, and how long ago.
	float Lying = -1.f;
	FTransform LeftAt;
	FTransform LieOn;
};
