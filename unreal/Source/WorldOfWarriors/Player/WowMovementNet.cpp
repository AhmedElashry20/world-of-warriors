// How other machines' soldiers are moved here, and when a player's moves were made (Rules/WowPath.h).
#include "Player/WowMovementComponent.h"

#include "Components/CapsuleComponent.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "Player/WowCharacter.h"

void UWowMovementComponent::HeardPlace(const Wow::Net::Place& Place)
{
	AWowGameState* GS = GetWorld() ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	if (GS && !Seen.IsEmpty() && Seen.Newest().Speed.Length() >= Wow::Net::Path::Rest)
	{
		GS->HeardPlace(Seen.Newest().T);
	}
	Seen.Add(Place);
}

double UWowMovementComponent::MovedAt()
{
	const double Now = GetWorld()->GetTimeSeconds();
	const bool bGuest = CharacterOwner && CharacterOwner->GetRemoteRole() == ROLE_AutonomousProxy && !CharacterOwner->IsLocallyControlled();
	const FNetworkPredictionData_Server_Character* Server = bGuest && HasPredictionData_Server() ? GetPredictionData_Server_Character() : nullptr;
	if (!Server || Server->CurrentClientTimeStamp <= 0.f)
	{
		DatedMove = Now;
	}
	else if (Server->CurrentClientTimeStamp != DatedStamp)
	{
		DatedStamp = Server->CurrentClientTimeStamp;
		DatedMove = Dated.Date(static_cast<double>(DatedStamp), Now);
	}
	return DatedMove;
}

void UWowMovementComponent::SmoothCorrection(const FVector& OldLocation, const FQuat& OldRotation, const FVector& NewLocation, const FQuat& NewRotation)
{
	if (CharacterOwner && CharacterOwner->GetLocalRole() == ROLE_SimulatedProxy)
	{
		if (Seen.IsEmpty() && UpdatedComponent)
		{
			UpdatedComponent->SetWorldLocationAndRotation(NewLocation, NewRotation, false, nullptr, ETeleportType::TeleportPhysics);
		}
		bNetworkSmoothingComplete = true;
		return;  // (its place is on the path: HeardPlace)
	}
	// A host's guests: the body stands where the server has it, and is drawn by AWowCharacter::DrawGuest.
	if (UpdatedComponent)
	{
		UpdatedComponent->SetWorldLocationAndRotation(NewLocation, NewRotation, false, nullptr, ETeleportType::TeleportPhysics);
	}
	bNetworkSmoothingComplete = true;
}

void UWowMovementComponent::SmoothClientPosition(float)
{
	bNetworkSmoothingComplete = true;
}

void UWowMovementComponent::SimulatedTick(float DeltaSeconds)
{
	const AWowCharacter* S = Cast<AWowCharacter>(CharacterOwner);
	const AWowGameState* GS = GetWorld() ? GetWorld()->GetGameState<AWowGameState>() : nullptr;
	Wow::Net::Place P;
	if (!S || !GS || !UpdatedComponent || !Seen.At(GS->DrawnAt(), P))
	{
		Super::SimulatedTick(DeltaSeconds);
		return;
	}
	if (bNetworkMovementModeChanged)
	{
		ApplyNetworkMovementMode(CharacterOwner->GetReplicatedMovementMode());
		bNetworkMovementModeChanged = false;
	}
	bNetworkUpdateReceived = false;
	bJustTeleported = false;
	if (!S->IsAlive())
	{
		return;
	}
	Velocity = FVector(P.Speed.X, P.Speed.Y, P.Speed.Z);
	const FVector At(P.At.X, P.At.Y, P.At.Z + CharacterOwner->GetCapsuleComponent()->GetScaledCapsuleHalfHeight());
	UpdatedComponent->SetWorldLocationAndRotation(At, FRotator(0.0, P.Yaw, 0.0), false, nullptr, ETeleportType::None);
	UpdateComponentVelocity();
	LastUpdateLocation = At;
	LastUpdateRotation = UpdatedComponent->GetComponentQuat();
	LastUpdateVelocity = Velocity;
}
