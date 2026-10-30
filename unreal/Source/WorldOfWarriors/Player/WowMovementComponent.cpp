#include "Player/WowMovementComponent.h"

#include "GameFramework/Character.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "GameFramework/PhysicsVolume.h"
#include "Rules/WowLife.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"

UWowMovementComponent::UWowMovementComponent()
	: bWantsToSprint(false), bWantsToWalk(false), bWantsToProne(false), bWantsToAim(false)
{
	GetNavAgentPropertiesRef().bCanCrouch = true;
	bCanWalkOffLedgesWhenCrouching = true;
	// A soldier with kit: about half a metre of jump (the rules' JumpVelocity 3.2 m/s).
	JumpZVelocity = 320.f;
	AirControl = 0.2f;
	// The rules' ground acceleration feel: quick but not instant.
	MaxAcceleration = 1800.f;
	BrakingDecelerationWalking = 1600.f;
	GroundFriction = 8.f;
	// Floating with the head out (1 would settle the body under the surface).
	Buoyancy = 1.15f;
}

bool UWowMovementComponent::CanSprintNow() const
{
	if (!bWantsToSprint || IsCrouching() || bWantsToProne || !CharacterOwner || IsSwimming())
	{
		return false;
	}
	const FVector Acc = GetCurrentAcceleration().GetSafeNormal2D();
	return FVector::DotProduct(Acc, CharacterOwner->GetActorForwardVector()) > 0.5f;
}

float UWowMovementComponent::GetMaxSpeed() const
{
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
	// Asleep: still (the server's word: a client's moves are held to it as well).
	if (Wc && Wc->IsAsleep())
	{
		return 0.f;
	}
	if (MovementMode == MOVE_Swimming)
	{
		// The rules' swim: a share of the run (CLAUDE.md section 4: 42%).
		static const Wow::Balance Fallback;
		const Wow::Balance& Swim = Wc ? Wc->Rules() : Fallback;
		return static_cast<float>(Swim.RunSpeed * Swim.SwimSpeedFactor * 100.0) * (Wc ? Wc->GetSpeedFactor() : 1.f);
	}
	if (MovementMode != MOVE_Walking && MovementMode != MOVE_NavWalking)
	{
		return Super::GetMaxSpeed();
	}
	const Wow::Balance Defaults;
	const Wow::Balance& B = Wc ? Wc->Rules() : Defaults;
	const double AimSlow = bWantsToAim && Wc && Wc->GetWeapon() ? Wc->GetWeapon()->AdsMoveFactor() : 1.0;
	double Speed;
	if (bWantsToProne)
	{
		Speed = Wow::Movement::ProneSpeed;
	}
	else if (IsCrouching())
	{
		Speed = B.CrouchSpeed * AimSlow;
	}
	else if (bWantsToWalk)
	{
		Speed = B.WalkSpeed * AimSlow;
	}
	else if (CanSprintNow())
	{
		Speed = B.SprintSpeed;
	}
	else
	{
		Speed = B.RunSpeed * AimSlow;
	}
	const float BodyFactor = Wc ? Wc->GetSpeedFactor() : 1.f;
	return static_cast<float>(Speed * 100.0) * BodyFactor;
}

void UWowMovementComponent::UpdateFromCompressedFlags(uint8 Flags)
{
	Super::UpdateFromCompressedFlags(Flags);
	bWantsToSprint = (Flags & FSavedMove_Character::FLAG_Custom_0) != 0;
	bWantsToWalk = (Flags & FSavedMove_Character::FLAG_Custom_1) != 0;
	bWantsToProne = (Flags & FSavedMove_Character::FLAG_Custom_2) != 0;
	bWantsToAim = (Flags & FSavedMove_Character::FLAG_Custom_3) != 0;
}

FNetworkPredictionData_Client* UWowMovementComponent::GetPredictionData_Client() const
{
	if (ClientPredictionData == nullptr)
	{
		UWowMovementComponent* Mutable = const_cast<UWowMovementComponent*>(this);
		Mutable->ClientPredictionData = new FNetworkPredictionData_Client_Wow(*this);
	}
	return ClientPredictionData;
}

void FSavedMove_Wow::Clear()
{
	Super::Clear();
	bSavedWantsToSprint = false;
	bSavedWantsToWalk = false;
	bSavedWantsToProne = false;
	bSavedWantsToAim = false;
}

uint8 FSavedMove_Wow::GetCompressedFlags() const
{
	uint8 Result = Super::GetCompressedFlags();
	if (bSavedWantsToSprint)
	{
		Result |= FLAG_Custom_0;
	}
	if (bSavedWantsToWalk)
	{
		Result |= FLAG_Custom_1;
	}
	if (bSavedWantsToProne)
	{
		Result |= FLAG_Custom_2;
	}
	if (bSavedWantsToAim)
	{
		Result |= FLAG_Custom_3;
	}
	return Result;
}

bool FSavedMove_Wow::CanCombineWith(const FSavedMovePtr& NewMove, ACharacter* InCharacter, float MaxDelta) const
{
	const FSavedMove_Wow* Other = static_cast<const FSavedMove_Wow*>(NewMove.Get());
	if (bSavedWantsToSprint != Other->bSavedWantsToSprint || bSavedWantsToWalk != Other->bSavedWantsToWalk
		|| bSavedWantsToProne != Other->bSavedWantsToProne || bSavedWantsToAim != Other->bSavedWantsToAim)
	{
		return false;
	}
	return Super::CanCombineWith(NewMove, InCharacter, MaxDelta);
}

void FSavedMove_Wow::SetMoveFor(ACharacter* C, float InDeltaTime, FVector const& NewAccel, FNetworkPredictionData_Client_Character& ClientData)
{
	Super::SetMoveFor(C, InDeltaTime, NewAccel, ClientData);
	if (const UWowMovementComponent* Move = Cast<UWowMovementComponent>(C->GetCharacterMovement()))
	{
		bSavedWantsToSprint = Move->bWantsToSprint;
		bSavedWantsToWalk = Move->bWantsToWalk;
		bSavedWantsToProne = Move->bWantsToProne;
		bSavedWantsToAim = Move->bWantsToAim;
	}
}

void FSavedMove_Wow::PrepMoveFor(ACharacter* C)
{
	Super::PrepMoveFor(C);
	if (UWowMovementComponent* Move = Cast<UWowMovementComponent>(C->GetCharacterMovement()))
	{
		Move->bWantsToSprint = bSavedWantsToSprint;
		Move->bWantsToWalk = bSavedWantsToWalk;
		Move->bWantsToProne = bSavedWantsToProne;
		Move->bWantsToAim = bSavedWantsToAim;
		Move->ReplayPitch = static_cast<float>(SavedControlRotation.Pitch);
	}
}

FSavedMovePtr FNetworkPredictionData_Client_Wow::AllocateNewMove()
{
	return FSavedMovePtr(new FSavedMove_Wow());
}

// ---- The drop ------------------------------------------------------------------------------

Wow::Drop::Phase UWowMovementComponent::DropPhase() const
{
	if (MovementMode != MOVE_Custom || CustomMovementMode < 1 || CustomMovementMode > 3)
	{
		return Wow::Drop::Phase::Ground;
	}
	return static_cast<Wow::Drop::Phase>(CustomMovementMode);
}

void UWowMovementComponent::StartDrop(const FVector& At, const FVector& PlaneVelocity)
{
	if (!CharacterOwner || !CharacterOwner->HasAuthority())
	{
		return;
	}
	CharacterOwner->TeleportTo(At, CharacterOwner->GetActorRotation(), false, true);
	Velocity = PlaneVelocity;
	SetMovementMode(MOVE_Custom, static_cast<uint8>(Wow::Drop::Phase::Plane));
}

void UWowMovementComponent::LeavePlane(const FVector& PlaneVelocity)
{
	if (!CharacterOwner || !CharacterOwner->HasAuthority() || DropPhase() != Wow::Drop::Phase::Plane)
	{
		return;
	}
	Velocity = WowConvert::DirToUnreal(Wow::Drop::LeaveVelocity(WowConvert::DirToRules(PlaneVelocity / 100.0))) * 100.0;
	SetMovementMode(MOVE_Custom, static_cast<uint8>(Wow::Drop::Phase::FreeFall));
}

double UWowMovementComponent::HeightOverGround() const
{
	if (!UpdatedComponent || !CharacterOwner)
	{
		return 0.0;
	}
	const float Half = CharacterOwner->GetCapsuleComponent() ? CharacterOwner->GetCapsuleComponent()->GetScaledCapsuleHalfHeight() : 90.f;
	const FVector Feet = UpdatedComponent->GetComponentLocation() - FVector(0.0, 0.0, Half);
	FHitResult Hit;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowDropGround), false, CharacterOwner);
	if (GetWorld()->LineTraceSingleByObjectType(Hit, Feet, Feet - FVector(0.0, 0.0, 200000.0),
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params))
	{
		return (Feet.Z - Hit.ImpactPoint.Z) / 100.0;
	}
	return 2000.0;
}

void UWowMovementComponent::UpdateCharacterStateBeforeMovement(float DeltaSeconds)
{
	// Asleep: no crouch or prone (before Super crouches; the server replays the moves' flags: held
	// to it). The jump is refused by AWowCharacter::CanJumpInternal_Implementation.
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
	if (Wc && Wc->IsAsleep())
	{
		bWantsToCrouch = false;
		bWantsToProne = false;
	}
	Super::UpdateCharacterStateBeforeMovement(DeltaSeconds);
	bDropJump = CharacterOwner && CharacterOwner->bPressedJump;
	// Wading deeper or coming out within one water volume: the depth decides (on the owner and in
	// the server's replay alike, from the position).
	// (Falling: only on the way down, so a water jump out at a ledge is not pulled back in.)
	if ((MovementMode == MOVE_Walking || (MovementMode == MOVE_Falling && Velocity.Z <= 0.f)) && CanEverSwim() && IsInWater())
	{
		SetMovementMode(MOVE_Swimming);
	}
	else if (MovementMode == MOVE_Swimming && !IsInWater())
	{
		SetMovementMode(MOVE_Falling);
	}
}

double UWowMovementComponent::WaterDepth() const
{
	return WaterDepthIn(GetPhysicsVolume());
}

double UWowMovementComponent::WaterDepthIn(const APhysicsVolume* Volume) const
{
	if (!Volume || !Volume->bWaterVolume || !UpdatedComponent || !CharacterOwner)
	{
		return 0.0;
	}
	// The water's surface: the top of the volume's bounds.
	const double Surface = Volume->GetComponentsBoundingBox(true).Max.Z;
	const FVector Here = UpdatedComponent->GetComponentLocation();
	if (Here.Equals(DepthAt, 1.0) && DepthVolume.Get() == Volume)
	{
		return DepthCached;
	}
	DepthAt = Here;
	DepthVolume = Volume;
	const float Half = CharacterOwner->GetCapsuleComponent() ? CharacterOwner->GetCapsuleComponent()->GetScaledCapsuleHalfHeight() : 90.f;
	const FVector Feet = Here - FVector(0.0, 0.0, Half);
	// The ground under the body (the bed of the river, the sea floor), up to 20 m down.
	FHitResult Hit;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowWaterDepth), false, CharacterOwner);
	Params.AddIgnoredActor(Volume);  // the water itself is not the bed
	const double Floor = GetWorld()->LineTraceSingleByObjectType(Hit, Feet + FVector(0.0, 0.0, 50.0), Feet - FVector(0.0, 0.0, 2000.0),
							 FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params)
		? Hit.ImpactPoint.Z
		: Feet.Z - 2000.0;
	DepthCached = FMath::Max(0.0, (Surface - Floor) / 100.0);
	return DepthCached;
}

bool UWowMovementComponent::IsInWater() const
{
	if (!Super::IsInWater())
	{
		return false;
	}
	static const Wow::Balance Defaults;
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
	return Wow::Life::IsDeep(WaterDepth(), Wc ? Wc->Rules() : Defaults);
}

void UWowMovementComponent::PhysicsVolumeChanged(APhysicsVolume* NewVolume)
{
	// Into water too shallow to swim: walked through (the engine would start swimming at once).
	// (The new volume is passed in: the component may not have taken it yet.)
	static const Wow::Balance Defaults;
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
	if (NewVolume && NewVolume->bWaterVolume && !Wow::Life::IsDeep(WaterDepthIn(NewVolume), Wc ? Wc->Rules() : Defaults))
	{
		return;
	}
	Super::PhysicsVolumeChanged(NewVolume);
}

void UWowMovementComponent::PhysCustom(float DeltaTime, int32 Iterations)
{
	const Wow::Drop::Phase Now = DropPhase();
	if (DeltaTime < MIN_TICK_TIME || !CharacterOwner || !UpdatedComponent)
	{
		return;
	}
	++Iterations;
	if (Now == Wow::Drop::Phase::Ground)
	{
		SetMovementMode(MOVE_Falling);
		StartNewPhysics(DeltaTime, Iterations);
		return;
	}
	// What the owner asks for: the stick (the acceleration, as AddMovementInput set it), the look's
	// pitch and Jump, all as this move had them (saved and replayed like the rest of the move).
	const float MaxA = GetMaxAcceleration();
	const FVector Stick = MaxA > 0.f ? Acceleration / MaxA : FVector::ZeroVector;
	const double PitchDeg = CharacterOwner->bClientUpdating ? ReplayPitch : CharacterOwner->GetControlRotation().Pitch;
	const double Pitch = WowConvert::PitchToRules(PitchDeg);
	// Aboard, the body's own velocity is the plane's (StartDrop set it; the server's corrections
	// carry it), not the game state's copy, which may not have arrived yet.
	const Wow::Vec3 Mine = WowConvert::DirToRules(Velocity / 100.0);
	const Wow::Drop::StepResult R = Wow::Drop::Step(Now, Mine, WowConvert::DirToRules(Stick), Pitch, bDropJump,
		Now == Wow::Drop::Phase::Plane ? 1e9 : HeightOverGround(), -GetGravityZ() / 100.0, DeltaTime, Mine);
	Velocity = WowConvert::DirToUnreal(R.Velocity) * 100.0;
	if (R.Next != Now)
	{
		SetMovementMode(MOVE_Custom, static_cast<uint8>(R.Next));
	}
	const FVector Delta = Velocity * DeltaTime;
	if (Now == Wow::Drop::Phase::Plane && R.Next == Wow::Drop::Phase::Plane)
	{
		// Aboard: carried with the plane, through nothing.
		MoveUpdatedComponent(Delta, UpdatedComponent->GetComponentQuat(), false);
		return;
	}
	FHitResult Hit(1.f);
	SafeMoveUpdatedComponent(Delta, UpdatedComponent->GetComponentQuat(), true, Hit);
	if (Hit.IsValidBlockingHit())
	{
		if (IsValidLandingSpot(UpdatedComponent->GetComponentLocation(), Hit))
		{
			// Feet down: walking again (and the weapon back in the hands). ProcessLanded only
			// switches to walking from falling, so fall first (else it would land again and again).
			SetMovementMode(MOVE_Falling);
			ProcessLanded(Hit, DeltaTime * (1.f - Hit.Time), Iterations);
			return;
		}
		SlideAlongSurface(Delta, 1.f - Hit.Time, Hit.Normal, Hit, true);
	}
}
