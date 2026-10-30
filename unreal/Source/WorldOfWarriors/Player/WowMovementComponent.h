// Character movement with the rules' speeds (Wow::Movement::WishSpeed): walk, run, sprint (only
// mostly forward, not while firing or aiming), crouch, prone, slowed while aiming and by the
// body's state (fatigue, injury, age, load: the server's speed factor, replicated). Sprint, walk
// and prone travel in the saved moves' flags, so the owning client predicts them and the server
// replays them (Unreal's server-authoritative movement with client prediction).
// The combat operation's drop (the rules' Wow::Drop: the plane, the free fall, the parachute) is a
// custom movement mode, predicted and replayed the same way; its sub-mode is the drop's phase.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Rules/WowDrop.h"

#include "WowMovementComponent.generated.h"

class APhysicsVolume;

UCLASS()
class WORLDOFWARRIORS_API UWowMovementComponent : public UCharacterMovementComponent
{
	GENERATED_BODY()

public:
	UWowMovementComponent();

	// Held by the owner's input each frame (and replayed from the saved moves on the server).
	uint8 bWantsToSprint : 1;
	uint8 bWantsToWalk : 1;
	uint8 bWantsToProne : 1;
	// Aiming down sights slows the walk (the held weapon's factor). In the saved moves too, so the
	// server simulates the same speed as the client and does not correct it.
	uint8 bWantsToAim : 1;

	virtual float GetMaxSpeed() const override;
	virtual void UpdateFromCompressedFlags(uint8 Flags) override;
	virtual FNetworkPredictionData_Client* GetPredictionData_Client() const override;

	// Whether the sprint the owner asks for is allowed now (mostly forward, standing).
	bool CanSprintNow() const;

	// The drop's phase (Ground when not in it).
	Wow::Drop::Phase DropPhase() const;
	// Server: aboard the plane at `At`, carried at `PlaneVelocity` (cm/s) until Jump.
	void StartDrop(const FVector& At, const FVector& PlaneVelocity);
	// Server: out of the plane now (the far edge of the area; a bot's jump point).
	void LeavePlane(const FVector& PlaneVelocity);
	// Metres down to whatever is under the feet (up to 2 km).
	double HeightOverGround() const;

	// In water deeper than the rules' SwimDepth over the feet (a Water physics volume's surface less
	// the ground under the body): only then does it swim. Shallower water is walked through.
	virtual bool IsInWater() const override;
	virtual void PhysicsVolumeChanged(class APhysicsVolume* NewVolume) override;
	// Metres of water over the ground under the body (0: none).
	double WaterDepth() const;
	double WaterDepthIn(const class APhysicsVolume* Volume) const;

private:
	// The last depth read and where (the engine asks often in a tick; a replay asks elsewhere).
	mutable FVector DepthAt = FVector(TNumericLimits<double>::Max());
	mutable double DepthCached = 0.0;
	mutable TWeakObjectPtr<const APhysicsVolume> DepthVolume;

public:

	// The look's pitch of the move being replayed on the owner after a correction (the saved
	// move's; the live control rotation is the newest frame's).
	float ReplayPitch = 0.f;

protected:
	virtual void PhysCustom(float DeltaTime, int32 Iterations) override;
	virtual void UpdateCharacterStateBeforeMovement(float DeltaSeconds) override;

private:
	// Jump as this move had it: latched before the engine clears the jump input (which it does
	// before the physics runs), so the drop sees it on the owner, in replays and on the server.
	bool bDropJump = false;
};

class FSavedMove_Wow : public FSavedMove_Character
{
public:
	typedef FSavedMove_Character Super;

	uint8 bSavedWantsToSprint : 1;
	uint8 bSavedWantsToWalk : 1;
	uint8 bSavedWantsToProne : 1;
	uint8 bSavedWantsToAim : 1;

	virtual void Clear() override;
	virtual uint8 GetCompressedFlags() const override;
	virtual bool CanCombineWith(const FSavedMovePtr& NewMove, ACharacter* InCharacter, float MaxDelta) const override;
	virtual void SetMoveFor(ACharacter* C, float InDeltaTime, FVector const& NewAccel, FNetworkPredictionData_Client_Character& ClientData) override;
	virtual void PrepMoveFor(ACharacter* C) override;
};

class FNetworkPredictionData_Client_Wow : public FNetworkPredictionData_Client_Character
{
public:
	typedef FNetworkPredictionData_Client_Character Super;

	explicit FNetworkPredictionData_Client_Wow(const UCharacterMovementComponent& ClientMovement) : Super(ClientMovement) {}
	virtual FSavedMovePtr AllocateNewMove() override;
};
