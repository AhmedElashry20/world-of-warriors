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
#include "Survival/WowVitalsComponent.h"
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
	// (On the ground CalcVelocity steps it by Movement::GroundVelocity; these are the push in the air.)
	MaxAcceleration = 1800.f;
	BrakingDecelerationWalking = 1600.f;
	GroundFriction = 8.f;
	SetCrouchedHalfHeight(static_cast<float>(Wow::Movement::HalfCrouch * 100.0));
	// Floating with the head out (1 would settle the body under the surface).
	Buoyancy = 1.15f;
	SetNetworkMoveDataContainer(MoveDataContainer);
	SetMoveResponseDataContainer(MoveResponseContainer);
}

void FWowBodyMoves::Serialize(FArchive& Ar)
{
	uint8 Low = static_cast<uint8>(FMath::RoundToInt(FMath::Clamp(Posture.Low, 0.0, 1.0) * 255.0));
	uint8 Lying = static_cast<uint8>(FMath::RoundToInt(FMath::Clamp(Posture.Lying, 0.0, 1.0) * 255.0));
	uint8 Down = Posture.bDown ? 1 : 0;
	uint8 Kind = static_cast<uint8>(Path.Active() ? Path.Kind : Wow::Movement::Traverse::None);
	Ar << Low << Lying << Down << SlideLeft << Kind;
	if (Kind != 0)
	{
		Ar << Path.From.X << Path.From.Y << Path.From.Z << Path.To.X << Path.To.Y << Path.To.Z << Path.Peak << Path.Total << Path.Left;
	}
	if (Ar.IsLoading())
	{
		Posture.Low = Low / 255.0;
		Posture.Lying = Lying / 255.0;
		Posture.bDown = Down != 0;
		Path.Kind = static_cast<Wow::Movement::Traverse>(FMath::Min<uint8>(Kind, static_cast<uint8>(Wow::Movement::Traverse::Window)));
	}
}

void FWowMoveResponseContainer::ServerFillResponseData(const UCharacterMovementComponent& CharacterMovement, const FClientAdjustment& PendingAdjustment)
{
	FCharacterMoveResponseDataContainer::ServerFillResponseData(CharacterMovement, PendingAdjustment);
	if (const UWowMovementComponent* Move = Cast<UWowMovementComponent>(&CharacterMovement))
	{
		Moves = Move->BodyMoves();
	}
}

bool FWowMoveResponseContainer::Serialize(UCharacterMovementComponent& CharacterMovement, FArchive& Ar, UPackageMap* PackageMap)
{
	if (!FCharacterMoveResponseDataContainer::Serialize(CharacterMovement, Ar, PackageMap))
	{
		return false;
	}
	if (IsCorrection())
	{
		Moves.Serialize(Ar);
	}
	return !Ar.IsError();
}

void UWowMovementComponent::OnClientCorrectionReceived(FNetworkPredictionData_Client_Character& ClientData, float TimeStamp, FVector NewLocation, FVector NewVelocity,
	FMovementBaseInterfaceData* NewMovementBaseInterfaceData, FName NewBaseBoneName, bool bHasBase, bool bBaseRelativePosition, uint8 ServerMovementMode,
	FVector ServerGravityDirection)
{
	Super::OnClientCorrectionReceived(ClientData, TimeStamp, NewLocation, NewVelocity, NewMovementBaseInterfaceData, NewBaseBoneName, bHasBase, bBaseRelativePosition,
		ServerMovementMode, ServerGravityDirection);
	// The server's word on what the body was in the middle of: the moves since are replayed from it.
	Body = MoveResponseContainer.Moves;
	++Corrections;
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
	if (!bWantsToSprint || IsCrouching() || bWantsToProne || !CharacterOwner || IsSwimming() || Body.Posture.Lying > 0.0 || Body.Posture.Low > 0.6 || IsTraversing())
	{
		return false;
	}
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
	if (Wc && Wc->GetVitals() && !Wc->GetVitals()->CanSprint())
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
	// The count before a match: the squads stand ready, nobody goes before it is over.
	if (const AWowGameState* GS = GetWorld() ? GetWorld()->GetGameState<AWowGameState>() : nullptr; GS && GS->bHeld)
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
	const int Stance = Body.Posture.Stance(IsSliding());
	if (Wc && Wc->IsKnocked())
	{
		Speed = Wow::Movement::ProneSpeed * Wow::Downed::CrawlFactor;
	}
	else if (Body.Posture.Busy())
	{
		// On its way to the ground or up: the feet have other work.
		Speed = Wow::Movement::ProneSpeed * 0.7;
	}
	else if (Stance == Wow::Movement::Prone)
	{
		Speed = Wow::Movement::ProneSpeed;
	}
	else if (IsCrouching() || Stance == Wow::Movement::Crouch)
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
	bSavedBusy = false;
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
		|| bSavedBusy || Other->bSavedBusy || FMath::Abs(SavedAirTime - Other->SavedAirTime) > 0.1)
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
		bSavedBusy = Move->IsSliding() || Move->IsTraversing() || !Move->BodyMoves().Posture.Settled();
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
	if (AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner))
	{
		Wc->GiveCanopy();
	}
	SetMovementMode(MOVE_Custom, static_cast<uint8>(Wow::Drop::Phase::Plane));
	CharacterOwner->TeleportTo(Plane->FromHold(Local) + Up, CharacterOwner->GetActorRotation(), false, true);
	HoldOn(Plane);
}

bool UWowMovementComponent::CanOpenAgain() const
{
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
	return MovementMode == MOVE_Falling && Wc && Wc->HasCanopy() && Wc->IsAlive() && !Wc->IsKnocked()
		&& Velocity.Z <= -100.0 * Wow::Drop::AgainSink && Wow::Drop::OpensAgain(true, HeightOverGround(), Velocity.Z / 100.0);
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
	// Knocked down: on the ground, whatever is asked.
	if (Wc && Wc->IsKnocked())
	{
		bWantsToCrouch = true;
		bWantsToProne = true;
	}
	// Crouching out of a sprint: a slide (before the engine crouches the body).
	if (bWantsToCrouch && !bWantsToProne && !IsCrouching() && !IsSliding()
		&& Wow::Movement::SlideStarts(Velocity.Size2D() / 100.0, IsMovingOnGround(), Wc ? Wc->Rules() : Wow::Balance()))
	{
		Body.SlideLeft = static_cast<float>(Wow::Movement::SlideTime);
		Velocity.X *= Wow::Movement::SlideBoost;
		Velocity.Y *= Wow::Movement::SlideBoost;
	}
	Super::UpdateCharacterStateBeforeMovement(DeltaSeconds);
	StepBody(DeltaSeconds);
	bDropJump = CharacterOwner && CharacterOwner->bPressedJump;
	if (bDropJump && CanOpenAgain())
	{
		SetMovementMode(MOVE_Custom, static_cast<uint8>(Wow::Drop::Phase::Chute));
	}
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
	if (CustomMovementMode == TraverseMode)
	{
		PhysTraverse(DeltaTime, Iterations);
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
	const double Was = UpdatedComponent->GetComponentLocation().Z;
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
	// Caught (a bot hung on a parapet for a whole round, and the circle waited for him): off with a kick, else cut loose.
	const bool bSinks = Was - UpdatedComponent->GetComponentLocation().Z > -0.25 * Delta.Z;
	Snagged = Now != Wow::Drop::Phase::Chute || bSinks || Delta.Z >= 0.0 ? 0.0 : Snagged + DeltaTime;
	if (Snagged > Wow::Drop::SnagCut)
	{
		Snagged = 0.0;
		SetMovementMode(MOVE_Falling);
	}
	else if (Snagged > Wow::Drop::SnagPush)
	{
		const FVector Off = Hit.IsValidBlockingHit() && Hit.Normal.Size2D() > 0.1 ? FVector(Hit.Normal.GetSafeNormal2D()) : Facing.Vector();
		FHitResult Kick(1.f);
		SafeMoveUpdatedComponent(Off * Wow::Drop::KickSpeed * 100.0 * DeltaTime, UpdatedComponent->GetComponentQuat(), true, Kick);
	}
}

// ---- The body's own moves --------------------------------------------------------------------

namespace
{
	// The solid world as the rules' search for a way over sees it: what does not move, by the
	// collision the body itself meets.
	struct FSolidWorld : Wow::Movement::ISolid
	{
		const UWorld* World = nullptr;
		const ACharacter* Me = nullptr;

		virtual bool Ray(const Wow::Vec3& From, const Wow::Vec3& To, Wow::Vec3& OutHit) const override
		{
			FHitResult Hit;
			FCollisionQueryParams Params(SCENE_QUERY_STAT(WowTraverse), false, Me);
			if (!World->LineTraceSingleByChannel(Hit, WowConvert::ToUnreal(From), WowConvert::ToUnreal(To), ECC_Pawn, Params, Statics()))
			{
				return false;
			}
			OutHit = WowConvert::ToRules(Hit.bStartPenetrating ? FVector(Hit.TraceStart) : FVector(Hit.ImpactPoint));
			return true;
		}
		virtual bool Room(const Wow::Vec3& Feet, double Height) const override
		{
			const double Half = Height * 50.0 - 2.0;
			const FCollisionShape Shape = FCollisionShape::MakeCapsule(28.f, static_cast<float>(Half));
			FCollisionQueryParams Params(SCENE_QUERY_STAT(WowTraverseRoom), false, Me);
			return !World->OverlapBlockingTestByChannel(WowConvert::ToUnreal(Feet) + FVector(0.0, 0.0, Half + 4.0), FQuat::Identity, ECC_Pawn, Shape, Params, Statics());
		}
		// Not other soldiers: they walk off, and each machine has them elsewhere.
		static FCollisionResponseParams Statics()
		{
			FCollisionResponseParams Out(ECR_Block);
			Out.CollisionResponse.SetResponse(ECC_Pawn, ECR_Ignore);
			Out.CollisionResponse.SetResponse(ECC_PhysicsBody, ECR_Ignore);
			return Out;
		}
	};
}

void UWowMovementComponent::StepBody(float DeltaSeconds)
{
	if (IsSliding())
	{
		Body.SlideLeft = FMath::Max(0.f, Body.SlideLeft - DeltaSeconds);
		if (!bWantsToCrouch || bWantsToProne || !IsMovingOnGround() || Velocity.Size2D() < Wow::Movement::SlideMinSpeed * 100.0)
		{
			Body.SlideLeft = 0.f;
		}
	}
	const bool bFlat = CharacterOwner->GetCapsuleComponent()->GetUnscaledCapsuleHalfHeight() < 0.5f * 100.f * static_cast<float>(Wow::Movement::HalfProne + Wow::Movement::HalfCrouch);
	const bool bFits = !bFlat || bWantsToProne || [this]()
	{
		// Under something low it stays down until it has crawled out.
		FSolidWorld Solid;
		Solid.World = GetWorld();
		Solid.Me = CharacterOwner;
		const FVector Feet = UpdatedComponent->GetComponentLocation() - FVector(0.0, 0.0, CharacterOwner->GetCapsuleComponent()->GetScaledCapsuleHalfHeight());
		return Solid.Room(WowConvert::ToRules(Feet), 2.0 * Wow::Movement::HalfCrouch);
	}();
	const bool bLie = (bWantsToProne || !bFits) && !IsFalling() && MovementMode != MOVE_Custom && MovementMode != MOVE_Swimming;
	Body.Posture.Step(IsCrouching(), bLie, IsSliding(), DeltaSeconds);
	FitCapsule();
}

void UWowMovementComponent::FitCapsule()
{
	if (!CharacterOwner || !IsCrouching())
	{
		return;
	}
	const bool bLies = Body.Posture.Stance(false) == Wow::Movement::Prone;
	const float Want = static_cast<float>((bLies ? Wow::Movement::HalfProne : Wow::Movement::HalfCrouch) * 100.0);
	if (!FMath::IsNearlyEqual(GetCrouchedHalfHeight(), Want))
	{
		SetCrouchedHalfHeight(Want);
	}
	if (!FMath::IsNearlyEqual(CharacterOwner->GetCapsuleComponent()->GetUnscaledCapsuleHalfHeight(), Want, 0.1f))
	{
		Crouch(CharacterOwner->GetLocalRole() == ROLE_SimulatedProxy);
	}
}

void UWowMovementComponent::StepProxy(int32 Stance, bool bSliding, float DeltaSeconds)
{
	Body.SlideLeft = bSliding ? 1.f : 0.f;
	Body.Posture.Step(Stance == Wow::Movement::Crouch, Stance == Wow::Movement::Prone, bSliding, DeltaSeconds);
	FitCapsule();
}

void UWowMovementComponent::CalcVelocity(float DeltaTime, float Friction, bool bFluid, float BrakingDeceleration)
{
	// On the ground a soldier has weight (Movement::GroundVelocity); anything else moves as the engine has it.
	if (!HasValidData() || !IsMovingOnGround() || bHasRequestedVelocity || HasAnimRootMotion() || DeltaTime < MIN_TICK_TIME
		|| CharacterOwner->GetLocalRole() == ROLE_SimulatedProxy)
	{
		Super::CalcVelocity(DeltaTime, Friction, bFluid, BrakingDeceleration);
		return;
	}
	const Wow::Vec3 Now = WowConvert::DirToRules(FVector(Velocity.X, Velocity.Y, 0.0) / 100.0);
	Wow::Vec3 Next;
	if (IsSliding())
	{
		const FVector Floor = CurrentFloor.IsWalkableFloor() ? FVector(CurrentFloor.HitResult.ImpactNormal) : FVector::UpVector;
		Next = Wow::Movement::SlideStep(Now, WowConvert::DirToRules(Floor), -GetGravityZ() / 100.0, DeltaTime);
	}
	else
	{
		const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
		static const Wow::Balance Defaults;
		const float MaxA = GetMaxAcceleration();
		const FVector Wish = MaxA > 0.f ? FVector(Acceleration / MaxA) : FVector::ZeroVector;
		Next = Wow::Movement::GroundVelocity(Now, WowConvert::DirToRules(Wish), GetMaxSpeed() / 100.0, Wc ? Wc->Rules().RunSpeed : Defaults.RunSpeed, DeltaTime,
			Body.Posture.Lying > 0.0);
	}
	const FVector Out = WowConvert::DirToUnreal(Next) * 100.0;
	Velocity = FVector(Out.X, Out.Y, Velocity.Z);
}

void UWowMovementComponent::ProcessLanded(const FHitResult& Hit, float RemainingTime, int32 Iterations)
{
	// The harder the landing, the less of the pace is left after it.
	const double Keep = Wow::Movement::LandKeep(-Velocity.Z / 100.0);
	Velocity.X *= Keep;
	Velocity.Y *= Keep;
	Super::ProcessLanded(Hit, RemainingTime, Iterations);
}

void UWowMovementComponent::MoveSmooth(const FVector& InVelocity, const float DeltaSeconds, FStepDownResult* OutStepDownResult)
{
	// Another machine's soldier on its way over a wall is carried through it as the server says.
	if (MovementMode == MOVE_Custom && CustomMovementMode == TraverseMode && UpdatedComponent)
	{
		MoveUpdatedComponent(InVelocity * DeltaSeconds, UpdatedComponent->GetComponentQuat(), false);
		return;
	}
	Super::MoveSmooth(InVelocity, DeltaSeconds, OutStepDownResult);
}

bool UWowMovementComponent::TryTraverse()
{
	if (IsTraversing())
	{
		return true;
	}
	const bool bRising = MovementMode == MOVE_Falling && Velocity.Z > -100.f;
	if (!CharacterOwner || !UpdatedComponent || !GetWorld() || (!IsMovingOnGround() && !bRising) || bWantsToCrouch || bWantsToProne || IsCrouching()
		|| !Body.Posture.Settled() || IsSliding())
	{
		return false;
	}
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
	if (Wc && (Wc->IsAsleep() || Wc->IsKnocked()))
	{
		return false;
	}
	FSolidWorld Solid;
	Solid.World = GetWorld();
	Solid.Me = CharacterOwner;
	const double Half = CharacterOwner->GetCapsuleComponent()->GetScaledCapsuleHalfHeight();
	const FVector Feet = UpdatedComponent->GetComponentLocation() - FVector(0.0, 0.0, Half);
	const double Yaw = CharacterOwner->bClientUpdating ? static_cast<double>(ReplayYaw) : CharacterOwner->GetActorRotation().Yaw;
	Wow::Movement::TraversePath Path;
	if (!Wow::Movement::FindTraverse(Solid, WowConvert::ToRules(Feet), WowConvert::YawToRules(Yaw), Path))
	{
		return false;
	}
	Body.Path = Path;
	Velocity = FVector::ZeroVector;
	SetMovementMode(MOVE_Custom, TraverseMode);
	return true;
}

void UWowMovementComponent::PhysTraverse(float DeltaTime, int32 Iterations)
{
	Wow::Movement::TraversePath& Path = Body.Path;
	const double Half = CharacterOwner->GetCapsuleComponent()->GetScaledCapsuleHalfHeight();
	const FVector From = UpdatedComponent->GetComponentLocation();
	if (Path.Active())
	{
		Path.Left = FMath::Max(0.0, Path.Left - static_cast<double>(DeltaTime));
		const FVector To = WowConvert::ToUnreal(Path.At(Path.Share())) + FVector(0.0, 0.0, Half);
		Velocity = (To - From) / DeltaTime;
		// Through nothing that matters: the way was found clear, and the edge itself is gone over.
		MoveUpdatedComponent(To - From, UpdatedComponent->GetComponentQuat(), false);
	}
	if (!Path.Active())
	{
		// Out of it ahead, quicker if the stick is still pushed.
		const FVector Ahead = CharacterOwner->GetActorForwardVector();
		const bool bOn = FVector::DotProduct(Acceleration.GetSafeNormal2D(), Ahead) > 0.5;
		Path = Wow::Movement::TraversePath();
		Velocity = Ahead * Wow::Movement::TraverseExit * (bOn ? 200.0 : 100.0);
		bForceNextFloorCheck = true;
		SetMovementMode(MOVE_Walking);
	}
}
