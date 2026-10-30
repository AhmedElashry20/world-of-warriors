#include "Player/WowMovementComponent.h"

#include "GameFramework/Character.h"
#include "Combat/WowWeaponComponent.h"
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
}

bool UWowMovementComponent::CanSprintNow() const
{
	if (!bWantsToSprint || IsCrouching() || bWantsToProne || !CharacterOwner)
	{
		return false;
	}
	const FVector Acc = GetCurrentAcceleration().GetSafeNormal2D();
	return FVector::DotProduct(Acc, CharacterOwner->GetActorForwardVector()) > 0.5f;
}

float UWowMovementComponent::GetMaxSpeed() const
{
	if (MovementMode != MOVE_Walking && MovementMode != MOVE_NavWalking)
	{
		return Super::GetMaxSpeed();
	}
	const AWowCharacter* Wc = Cast<AWowCharacter>(CharacterOwner);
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
	}
}

FSavedMovePtr FNetworkPredictionData_Client_Wow::AllocateNewMove()
{
	return FSavedMovePtr(new FSavedMove_Wow());
}
