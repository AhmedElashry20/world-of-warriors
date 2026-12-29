#include "Player/WowMovementComponent.h"

#include "GameFramework/Character.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Core/WowConvert.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "GameFramework/PhysicsVolume.h"
#include "PhysicalMaterials/PhysicalMaterial.h"
#include "PhysicsEngine/PhysicsSettings.h"
#include "Rules/WowLife.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"
#include "World/WowPlane.h"

UWowMovementComponent::UWowMovementComponent()
	: bWantsToSprint(false), bWantsToWalk(false), bWantsToProne(false), bWantsToAim(false)
{
	GetNavAgentPropertiesRef().bCanCrouch = true;
	// A bot is walked by acceleration, as a player: it gathers speed, and its legs are seen to move.
	GetNavMovementProperties()->bUseAccelerationForPaths = true;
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
	SetNetworkMoveDataContainer(MoveDataContainer);
}

FWowNetworkMoveDataContainer::FWowNetworkMoveDataContainer()
{
	NewMoveData = &Moves[0];
	PendingMoveData = &Moves[1];
	OldMoveData = &Moves[2];
}

void FWowNetworkMoveData::ClientFillNetworkMoveData(const FSavedMove_Character& ClientMove, ENetworkMoveType MoveType)
{
	FCharacterNetworkMoveData::ClientFillNetworkMoveData(ClientMove, MoveType);
	AirTime = static_cast<const FSavedMove_Wow&>(ClientMove).SavedAirTime;
}

bool FWowNetworkMoveData::Serialize(UCharacterMovementComponent& CharacterMovement, FArchive& Ar, UPackageMap* PackageMap, ENetworkMoveType MoveType)
{
	FCharacterNetworkMoveData::Serialize(CharacterMovement, Ar, PackageMap, MoveType);
	Ar << AirTime;
	return !Ar.IsError();
}

void UWowMovementComponent::MoveAutonomous(float ClientTimeStamp, float DeltaTime, uint8 CompressedFlags, const FVector& NewAccel)
{
	// The owner's time for this move's air, held near the server's own (a client cannot pick a
	// gust from far off).
	const AWowGameState* GS = GetWorld() ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	const double Now = GS ? GS->CalendarNow() : 0.0;
	const FWowNetworkMoveData* Sent = static_cast<const FWowNetworkMoveData*>(GetCurrentNetworkMoveData());
	const double Asked = Sent && FMath::IsFinite(Sent->AirTime) && Sent->AirTime != 0.0 ? Sent->AirTime : Now;
	AirTime = FMath::Clamp(Asked, Now - AirBehind, Now + AirAhead);
	Super::MoveAutonomous(ClientTimeStamp, DeltaTime, CompressedFlags, NewAccel);
}

double UWowMovementComponent::AirClock() const
{
	const AWowGameState* GS = GetWorld() ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	const double Now = GS ? GS->CalendarNow() : 0.0;
	// A move's own time while it is recent; else (none yet, a body left standing) the clock now.
	return AirTime != 0.0 && FMath::Abs(AirTime - Now) <= 2.0 ? AirTime : Now;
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
		// The rules' swim: a share of the run (PROJECT_NOTES.md section 4: 42%).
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
	return static_cast<float>(Speed * 100.0 * CurrentGoing().Speed) * BodyFactor;
}

Wow::Going UWowMovementComponent::CurrentGoing() const
{
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
	if (!Wc || !IsMovingOnGround())
	{
		return Wow::Going();
	}
	// The way it is pushed (a player's stick), else the way it goes (a bot on its path).
	const FVector Acc = GetCurrentAcceleration();
	const FVector Way = Acc.SizeSquared2D() >= 1.0 ? Acc : (Velocity.SizeSquared2D() > 30.0 * 30.0 ? Velocity : FVector::ZeroVector);
	if (Way.IsNearlyZero())
	{
		return Wow::Going();
	}
	const Wow::Balance& B = Wc->Rules();
	const Wow::Vec3 Dir = WowConvert::DirToRules(Way.GetSafeNormal2D());
	const double Grade = CurrentFloor.IsWalkableFloor() ? Wow::Terrain::Grade(Dir, WowConvert::DirToRules(CurrentFloor.HitResult.ImpactNormal)) : 0.0;
	const AWowGameState* GS = GetWorld() ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	const Wow::Vec2 Wind = GS ? GS->WindAt(AirClock(), B) : AWowGameState::WindIn(GetWorld(), B);
	return Wow::GoingFor(GroundSurface(), Grade, Dir, Wind, B);
}

const std::string& UWowMovementComponent::GroundSurface() const
{
	static const std::string Water = "water";
	if (!CharacterOwner || !UpdatedComponent)
	{
		return SurfaceCached;
	}
	// Wading (shallower than a swim): the water's going, whatever is under it.
	const APhysicsVolume* Volume = GetPhysicsVolume();
	if (Volume && Volume->bWaterVolume && WaterDepthIn(Volume) > 0.2)
	{
		return Water;
	}
	const FVector At = UpdatedComponent->GetComponentLocation();
	if (At.Equals(SurfaceAt, 0.1))
	{
		return SurfaceCached;
	}
	SurfaceAt = At;
	// No physical material (a prop, a floor not yet given one): neutral going, not the sand's.
	SurfaceCached = "road";
	const UCapsuleComponent* Capsule = CharacterOwner->GetCapsuleComponent();
	const double Half = Capsule ? Capsule->GetScaledCapsuleHalfHeight() : 90.0;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowGround), true, CharacterOwner);
	Params.bReturnPhysicalMaterial = true;
	FHitResult Hit;
	if (GetWorld()
		&& GetWorld()->LineTraceSingleByObjectType(Hit, At, At - FVector(0.0, 0.0, Half + 60.0),
			FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params)
		&& Hit.PhysMaterial.IsValid())
	{
		const EPhysicalSurface Type = Hit.PhysMaterial->SurfaceType;
		for (const FPhysicalSurfaceName& Named : UPhysicsSettings::Get()->PhysicalSurfaces)
		{
			if (Named.Type == Type)
			{
				SurfaceCached = TCHAR_TO_UTF8(*Named.Name.ToString().ToLower());
				break;
			}
		}
	}
	// A surface the rules give no going (metal, concrete): as a road.
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
	if (Wc && Wc->Rules().Surfaces.count(SurfaceCached) == 0)
	{
		SurfaceCached = "road";
	}
	return SurfaceCached;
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
	SavedAirTime = 0.0;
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
		|| bSavedWantsToProne != Other->bSavedWantsToProne || bSavedWantsToAim != Other->bSavedWantsToAim
		|| FMath::Abs(SavedAirTime - Other->SavedAirTime) > 0.1)
	{
		return false;
	}
	return Super::CanCombineWith(NewMove, InCharacter, MaxDelta);
}

void FSavedMove_Wow::SetMoveFor(ACharacter* C, float InDeltaTime, FVector const& NewAccel, FNetworkPredictionData_Client_Character& ClientData)
{
	Super::SetMoveFor(C, InDeltaTime, NewAccel, ClientData);
	if (UWowMovementComponent* Move = Cast<UWowMovementComponent>(C->GetCharacterMovement()))
	{
		// This move's air: the clock now, kept for the move's replays and sent with it.
		const AWowGameState* GS = C->GetWorld() ? C->GetWorld()->GetGameState<AWowGameState>() : nullptr;
		Move->AirTime = GS ? GS->CalendarNow() : 0.0;
		SavedAirTime = Move->AirTime;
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
		Move->ReplayYaw = static_cast<float>(SavedControlRotation.Yaw);
		Move->AirTime = SavedAirTime;
	}
}

FSavedMovePtr FNetworkPredictionData_Client_Wow::AllocateNewMove()
{
	return FSavedMovePtr(new FSavedMove_Wow());
}

// ---- The drop ------------------------------------------------------------------------------

Wow::Drop::Phase UWowMovementComponent::DropPhase() const
{
	if (MovementMode != MOVE_Custom || CustomMovementMode < 1 || CustomMovementMode > RunningOut)
	{
		return Wow::Drop::Phase::Ground;
	}
	return CustomMovementMode == RunningOut ? Wow::Drop::Phase::Plane : static_cast<Wow::Drop::Phase>(CustomMovementMode);
}

AWowPlane* UWowMovementComponent::PlaneUnder() const
{
	if (DropPhase() != Wow::Drop::Phase::Plane)
	{
		return nullptr;
	}
	const UPrimitiveComponent* Under = CharacterOwner ? Cast<UPrimitiveComponent>(CharacterOwner->GetMovementBaseObject()) : nullptr;
	AWowPlane* Plane = Under ? Cast<AWowPlane>(Under->GetOwner()) : nullptr;
	return Plane ? Plane : AWowPlane::In(GetWorld());
}

void UWowMovementComponent::OnMovementModeChanged(EMovementMode PreviousMovementMode, uint8 PreviousCustomMode)
{
	Super::OnMovementModeChanged(PreviousMovementMode, PreviousCustomMode);
	const Wow::Drop::Phase Now = DropPhase();
	if (UCapsuleComponent* Capsule = CharacterOwner ? CharacterOwner->GetCapsuleComponent() : nullptr)
	{
		// From the hold to the ground nobody is in anybody's way (a hold full of men; those put out
		// together would come down in a stack, the canopy of one opening over the next one's head).
		const ECollisionResponse Was = GetDefault<AWowCharacter>()->GetCapsuleComponent()->GetCollisionResponseToChannel(ECC_Pawn);
		Capsule->SetCollisionResponseToChannel(ECC_Pawn, Now == Wow::Drop::Phase::Ground ? Was : ECR_Ignore);
	}
	bFastAttachedMove = Now == Wow::Drop::Phase::Plane;
	if (Now == Wow::Drop::Phase::Plane)
	{
		// (Any mode but walking takes the base away: given back here, on every machine.)
		HoldOn(AWowPlane::In(GetWorld()));
	}
}

void UWowMovementComponent::HoldOn(AWowPlane* Plane)
{
	UPrimitiveComponent* Floor = Plane ? Cast<UPrimitiveComponent>(Plane->GetRootComponent()) : nullptr;
	if (Floor && CharacterOwner && CharacterOwner->GetMovementBaseObject() != Floor)
	{
		SetBase(Floor);
		SaveBaseLocation();
	}
}

void UWowMovementComponent::StartDrop(AWowPlane* Plane, const Wow::Vec3& Local)
{
	if (!Plane || !CharacterOwner || !CharacterOwner->HasAuthority())
	{
		return;
	}
	const FVector Up(0.0, 0.0, CharacterOwner->GetSimpleCollisionHalfHeight());
	Velocity = FVector::ZeroVector;
	SetMovementMode(MOVE_Custom, static_cast<uint8>(Wow::Drop::Phase::Plane));
	CharacterOwner->TeleportTo(Plane->FromHold(Local) + Up, CharacterOwner->GetActorRotation(), false, true);
	HoldOn(Plane);
}

void UWowMovementComponent::RunOut()
{
	if (CharacterOwner && CharacterOwner->HasAuthority() && DropPhase() == Wow::Drop::Phase::Plane && !IsRunningOut())
	{
		SetMovementMode(MOVE_Custom, RunningOut);
	}
}

void UWowMovementComponent::LeavePlane()
{
	if (!CharacterOwner || !CharacterOwner->HasAuthority() || DropPhase() != Wow::Drop::Phase::Plane)
	{
		return;
	}
	const AWowPlane* Plane = PlaneUnder();
	const FVector Going = Plane ? Plane->GoingAt() : FVector::ZeroVector;
	Velocity = WowConvert::DirToUnreal(Wow::Drop::LeaveVelocity(WowConvert::DirToRules(Going / 100.0))) * 100.0;
	SetMovementMode(MOVE_Custom, static_cast<uint8>(Wow::Drop::Phase::FreeFall));
}

void UWowMovementComponent::StepAboard(float DeltaTime)
{
	AWowPlane* Plane = PlaneUnder();
	if (!Plane)
	{
		return;
	}
	// (A teleport leaves a body without its base; the plane would fly off from under it.)
	HoldOn(Plane);
	const FVector Up(0.0, 0.0, CharacterOwner->GetSimpleCollisionHalfHeight());
	const Wow::Vec3 At = Plane->ToHold(UpdatedComponent->GetComponentLocation() - Up);
	const FRotator Heading(0.0, Plane->GetActorRotation().Yaw, 0.0);
	const float MaxA = GetMaxAcceleration();
	const FVector Stick = MaxA > 0.f ? Heading.UnrotateVector(Acceleration / MaxA) : FVector::ZeroVector;
	const Wow::Drop::Hold::State Now = Plane->Hold();
	if (bDropJump && Now.bOut && !IsRunningOut())
	{
		SetMovementMode(MOVE_Custom, RunningOut);
	}
	else if (bDropJump && Now.bApron && CharacterOwner->HasAuthority() && At.Z > Wow::Drop::Hold::Hinge)
	{
		// Straight to its seat (the walk aboard skipped); the server says so, the owner is told.
		MoveUpdatedComponent(Plane->FromHold(Wow::Drop::Hold::Seat(Plane->SeatOf(Cast<AWowCharacter>(CharacterOwner)))) + Up - UpdatedComponent->GetComponentLocation(),
			UpdatedComponent->GetComponentQuat(), false);
		Velocity = FVector::ZeroVector;
		return;
	}
	const Wow::Drop::Hold::Walked W = Wow::Drop::Hold::Step(At, WowConvert::DirToRules(Heading.UnrotateVector(Velocity) / 100.0), WowConvert::DirToRules(Stick),
		bWantsToSprint != 0, IsRunningOut(), Now, DeltaTime);
	MoveUpdatedComponent(Plane->FromHold(W.At) + Up - UpdatedComponent->GetComponentLocation(), UpdatedComponent->GetComponentQuat(), false);
	Velocity = Heading.RotateVector(WowConvert::DirToUnreal(W.Velocity)) * 100.0;
	if (W.bOut)
	{
		// Off the end of the ramp: the plane's own way, a little of it, and the leap.
		const FVector Going = Plane->GoingAt();
		Velocity = WowConvert::DirToUnreal(Wow::Drop::LeaveVelocity(WowConvert::DirToRules(Going / 100.0))) * 100.0;
		SetMovementMode(MOVE_Custom, static_cast<uint8>(Wow::Drop::Phase::FreeFall));
	}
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
	// Another machine's soldier: on as it was last told to go (its stick is not known here).
	if (CharacterOwner->GetLocalRole() == ROLE_SimulatedProxy)
	{
		MoveUpdatedComponent(Velocity * DeltaTime, UpdatedComponent->GetComponentQuat(), Now != Wow::Drop::Phase::Plane);
		return;
	}
	if (Now == Wow::Drop::Phase::Plane)
	{
		StepAboard(DeltaTime);
		return;
	}
	// What the owner asks for: the stick (the acceleration, as AddMovementInput set it), the look
	// and Jump, all as this move had them (saved and replayed like the rest of the move).
	const float MaxA = GetMaxAcceleration();
	const FVector Stick = MaxA > 0.f ? Acceleration / MaxA : FVector::ZeroVector;
	const FRotator View = CharacterOwner->GetControlRotation();
	const double Pitch = WowConvert::PitchToRules(CharacterOwner->bClientUpdating ? ReplayPitch : View.Pitch);
	const FRotator Facing(0.0, CharacterOwner->bClientUpdating ? ReplayYaw : View.Yaw, 0.0);
	const double Ahead = FVector::DotProduct(Stick, Facing.Vector());
	const Wow::Drop::StepResult R = Wow::Drop::Step(Now, WowConvert::DirToRules(Velocity / 100.0), WowConvert::DirToRules(Stick), Pitch, bDropJump,
		HeightOverGround(), -GetGravityZ() / 100.0, DeltaTime, {}, Ahead);
	Velocity = WowConvert::DirToUnreal(R.Velocity) * 100.0;
	if (R.Next != Now)
	{
		SetMovementMode(MOVE_Custom, static_cast<uint8>(R.Next));
	}
	const FVector Delta = Velocity * DeltaTime;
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
