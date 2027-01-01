// Character movement with the rules' speeds (Wow::Movement::WishSpeed): walk, run, sprint (only
// mostly forward, not while firing or aiming), crouch, prone, slowed while aiming and by the
// body's state (fatigue, injury, age, load: the server's speed factor, replicated). Sprint, walk
// and prone travel in the saved moves' flags, so the owning client predicts them and the server
// replays them (Unreal's server-authoritative movement with client prediction).
// The combat operation's drop (the rules' Wow::Drop: the plane, the free fall, the parachute) is a
// custom movement mode, predicted and replayed the same way; its sub-mode is the drop's phase.
// Aboard, the body walks the plane's hold by the rules (Wow::Drop::Hold), based on the plane: its
// place is sent in the plane's own space, however the plane banks.
// The body's own moves (Rules/WowMove.h: its weight, going down to crouch and prone, the slide, the
// way over a wall, up a ledge or through a window) are stepped here too, on the owner and the server
// from the same moves; a correction brings the server's state of them along, so the owner's replay
// starts from it.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Rules/WowDrop.h"
#include "Rules/WowMove.h"
#include "Rules/WowPath.h"
#include "Rules/WowWeather.h"

#include <string>

#include "WowMovementComponent.generated.h"

class APhysicsVolume;
class AWowPlane;

// A move as sent to the server, with the calendar time the owner made it at (the wind and the
// weather in its going), so the server simulates the same air the owner predicted.
struct FWowNetworkMoveData : public FCharacterNetworkMoveData
{
	double AirTime = 0.0;

	virtual void ClientFillNetworkMoveData(const FSavedMove_Character& ClientMove, ENetworkMoveType MoveType) override;
	virtual bool Serialize(UCharacterMovementComponent& CharacterMovement, FArchive& Ar, UPackageMap* PackageMap, ENetworkMoveType MoveType) override;
};

struct FWowNetworkMoveDataContainer : public FCharacterNetworkMoveDataContainer
{
	FWowNetworkMoveDataContainer();
	FWowNetworkMoveData Moves[3];
};

// What the body is in the middle of: sent with the server's corrections.
struct FWowBodyMoves
{
	Wow::Movement::Posture Posture;
	Wow::Movement::TraversePath Path;
	float SlideLeft = 0.f;

	void Serialize(FArchive& Ar);
};

struct FWowMoveResponseContainer : public FCharacterMoveResponseDataContainer
{
	FWowBodyMoves Moves;

	virtual void ServerFillResponseData(const UCharacterMovementComponent& CharacterMovement, const FClientAdjustment& PendingAdjustment) override;
	virtual bool Serialize(UCharacterMovementComponent& CharacterMovement, FArchive& Ar, UPackageMap* PackageMap) override;
};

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

	// Whether the sprint the owner asks for is allowed now (mostly forward, standing, the breath and
	// both legs for it).
	bool CanSprintNow() const;

	// The body's own moves now (Rules/WowMove.h).
	const FWowBodyMoves& BodyMoves() const { return Body; }
	// Its own machine, on a server: how many times the server has put its moves right (the net test).
	int32 GetCorrections() const { return Corrections; }
	bool IsSliding() const { return Body.SlideLeft > 0.f; }
	bool IsTraversing() const { return Body.Path.Active(); }
	// On what the owner's Jump finds ahead (a low wall, a ledge, a window) the body goes over it, up it
	// or through it instead of jumping. False: nothing there, jump.
	bool TryTraverse();
	// Seen from another machine: the posture eased towards the stance the server sends.
	void StepProxy(int32 Stance, bool bSliding, float DeltaSeconds);
	// The custom mode's sub-mode while traversing (1 to 3 are the drop's phases).
	static constexpr uint8 TraverseMode = 5;       // (1 to 4 are the drop's: Wow::Drop::Phase and RunningOut)

	// The ground and the wind for the move now (Wow::GoingFor: surface, slope, wind): the factor on
	// the gait's speed and the effort (the server's vitals tire the body by it). Standing, in the
	// air, swimming: easy going. The owner predicts it and the server replays it from the same
	// ground and the same clock-made wind.
	Wow::Going CurrentGoing() const;
	// The calendar time the air of the move being simulated is taken at: the owner's clock when it
	// made the move (sent with it, replayed from the saved move; the server holds it to within
	// AirBehind .. AirAhead of its own clock), else the clock now (a bot, the host's own body).
	double AirClock() const;
	double AirTime = 0.0;
	static constexpr double AirBehind = 1.0;
	static constexpr double AirAhead = 0.5;

	// The rules' name of the ground under the feet (its physical material's surface type, by the
	// names in DefaultEngine.ini; "water" wading; "road", neutral, with no material or one the rules
	// give no going).
	const std::string& GroundSurface() const;

	// The drop's phase (Ground when not in it).
	Wow::Drop::Phase DropPhase() const;
	// Server: aboard `Plane` with the feet at `Local` (the rules' plane space).
	void StartDrop(AWowPlane* Plane, const Wow::Vec3& Local);
	// Falling from a height with the canopy on his back: Jump opens it now (the key not asked about).
	bool CanOpenAgain() const;
	// Server: up and out now (a bot's jump point, the far edge of the area near): runs down the hold.
	void RunOut();
	// Server: out of the plane now (the far edge of the area).
	void LeavePlane();
	// Running down the hold to the leap.
	bool IsRunningOut() const { return MovementMode == MOVE_Custom && CustomMovementMode == RunningOut; }
	// The plane under the feet (null: not aboard, or not known here yet).
	AWowPlane* PlaneUnder() const;
	// Metres down to whatever is under the feet (up to 2 km).
	double HeightOverGround() const;

	// In water deeper than the rules' SwimDepth over the feet (a Water physics volume's surface less
	// the ground under the body): only then does it swim. Shallower water is walked through.
	virtual bool IsInWater() const override;
	virtual void PhysicsVolumeChanged(class APhysicsVolume* NewVolume) override;

	// Another machine's soldier is drawn along the places the server sends (Wow::Net::Path), a little in
	// the past, and not run on by guesses and pulled back: its feet were at `Place.At` at `Place.T`.
	void HeardPlace(const Wow::Net::Place& Place);
	// Server: when the body's newest move was made, in the server's time (a player's by its own clock,
	// so an uneven line is not an uneven walk to the others); what the pose log and the others go by.
	double MovedAt();
	virtual void SmoothCorrection(const FVector& OldLocation, const FQuat& OldRotation, const FVector& NewLocation, const FQuat& NewRotation) override;
	virtual void SmoothClientPosition(float DeltaSeconds) override;
	virtual void SimulatedTick(float DeltaSeconds) override;
	// Metres of water over the ground under the body (0: none).
	double WaterDepth() const;
	double WaterDepthIn(const class APhysicsVolume* Volume) const;

private:
	Wow::Net::Path Seen;
	Wow::Net::Timeline Dated;
	double DatedMove = 0.0;
	float DatedStamp = -1.f;
	// The last depth read and where (the engine asks often in a tick; a replay asks elsewhere).
	mutable FVector DepthAt = FVector(TNumericLimits<double>::Max());
	mutable double DepthCached = 0.0;
	mutable TWeakObjectPtr<const APhysicsVolume> DepthVolume;
	FWowNetworkMoveDataContainer MoveDataContainer;
	// The last ground read and where (read again anywhere else: the ground is a matter of the
	// place alone, so the owner and the server read the same at the same place).
	mutable FVector SurfaceAt = FVector(TNumericLimits<double>::Max());
	mutable std::string SurfaceCached = "road";

public:

	// The look of the move being replayed on the owner after a correction (the saved move's; the
	// live control rotation is the newest frame's).
	float ReplayPitch = 0.f;
	float ReplayYaw = 0.f;

	virtual void CalcVelocity(float DeltaTime, float Friction, bool bFluid, float BrakingDeceleration) override;
	virtual void ProcessLanded(const FHitResult& Hit, float RemainingTime, int32 Iterations) override;
	virtual void MoveSmooth(const FVector& InVelocity, const float DeltaSeconds, FStepDownResult* OutStepDownResult = nullptr) override;

protected:
	virtual void PhysCustom(float DeltaTime, int32 Iterations) override;
	virtual void OnMovementModeChanged(EMovementMode PreviousMovementMode, uint8 PreviousCustomMode) override;
	virtual void MoveAutonomous(float ClientTimeStamp, float DeltaTime, uint8 CompressedFlags, const FVector& NewAccel) override;
	virtual void UpdateCharacterStateBeforeMovement(float DeltaSeconds) override;
	virtual void OnClientCorrectionReceived(class FNetworkPredictionData_Client_Character& ClientData, float TimeStamp, FVector NewLocation, FVector NewVelocity,
		FMovementBaseInterfaceData* NewMovementBaseInterfaceData, FName NewBaseBoneName, bool bHasBase, bool bBaseRelativePosition, uint8 ServerMovementMode,
		FVector ServerGravityDirection) override;

private:
	int32 Corrections = 0;
	FWowBodyMoves Body;
	FWowMoveResponseContainer MoveResponseContainer;
	// One step of the body's moves: the slide's start and end, the posture, the capsule's height.
	void StepBody(float DeltaSeconds);
	void PhysTraverse(float DeltaTime, int32 Iterations);
	// The capsule of a crouched body: lower once it lies down.
	void FitCapsule();
	// Jump as this move had it: latched before the engine clears the jump input (which it does
	// before the physics runs), so the drop sees it on the owner, in replays and on the server.
	bool bDropJump = false;
	// Seconds under the canopy without coming down (caught on something).
	double Snagged = 0.0;
	// Still the plane's phase, but running for the ramp: a sub-mode of its own, so the owner and the
	// server cannot differ about it.
	static constexpr uint8 RunningOut = 4;
	void StepAboard(float DeltaTime);
	// The plane as what it stands on: carried along by it, turned with it, told in its own space.
	void HoldOn(AWowPlane* Plane);
};

class FSavedMove_Wow : public FSavedMove_Character
{
public:
	typedef FSavedMove_Character Super;

	uint8 bSavedWantsToSprint : 1;
	uint8 bSavedWantsToWalk : 1;
	uint8 bSavedWantsToProne : 1;
	uint8 bSavedWantsToAim : 1;
	// In the middle of something (going down, sliding, over a wall): such moves are not joined.
	uint8 bSavedBusy : 1;
	double SavedAirTime = 0.0;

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
