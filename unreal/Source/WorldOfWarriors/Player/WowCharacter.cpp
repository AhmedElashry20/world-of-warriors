#include "Player/WowCharacter.h"

#include "AIController.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Core/WowConvert.h"
#include "Data/WowBalanceAsset.h"
#include "GameFramework/Controller.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowInputFrame.h"
#include "Player/WowMovementComponent.h"
#include "Survival/WowVitalsComponent.h"

AWowCharacter::AWowCharacter(const FObjectInitializer& ObjectInitializer)
	: Super(ObjectInitializer.SetDefaultSubobjectClass<UWowMovementComponent>(ACharacter::CharacterMovementComponentName))
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = true;
	SetReplicateMovement(true);
	// The rules' body: 1.8 m tall standing, 0.27 m radius (Hitscan's body capsule).
	GetCapsuleComponent()->InitCapsuleSize(30.f, 90.f);
	bUseControllerRotationYaw = true;

	Camera = CreateDefaultSubobject<UCameraComponent>(TEXT("Camera"));
	Camera->SetupAttachment(GetCapsuleComponent());
	// The rules' standing eye: 1.62 m over the feet (the capsule's centre is 0.9 m up).
	Camera->SetRelativeLocation(FVector(0.f, 0.f, 72.f));
	Camera->bUsePawnControlRotation = true;
	Camera->SetFieldOfView(90.f);

	Vitals = CreateDefaultSubobject<UWowVitalsComponent>(TEXT("Vitals"));
	Weapon = CreateDefaultSubobject<UWowWeaponComponent>(TEXT("Weapon"));
}

void AWowCharacter::BeginPlay()
{
	// The numbers first: the components read them in their own BeginPlay (called from Super's).
	CachedRules = Balance ? Balance->ToRules() : Wow::Balance();
	Super::BeginPlay();
	if (UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement()))
	{
		Move->JumpZVelocity = static_cast<float>(CachedRules.JumpVelocity * 100.0);
		Move->MaxWalkSpeedCrouched = static_cast<float>(CachedRules.CrouchSpeed * 100.0);
	}
}

void AWowCharacter::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowCharacter, SpeedFactor);
	DOREPLIFETIME_CONDITION(AWowCharacter, Lean, COND_SkipOwner);
	DOREPLIFETIME(AWowCharacter, bDead);
}

bool AWowCharacter::IsAlive() const
{
	return !bDead;
}

int32 AWowCharacter::Stance() const
{
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	if (Move && Move->bWantsToProne)
	{
		return Wow::Movement::Prone;
	}
	return bIsCrouched ? Wow::Movement::Crouch : Wow::Movement::Stand;
}

FVector AWowCharacter::EyeLocation() const
{
	return Camera ? Camera->GetComponentLocation() : GetActorLocation();
}

Wow::Pose AWowCharacter::CurrentPose() const
{
	Wow::Pose P;
	// The rules measure from the feet: the bottom of the capsule.
	const FVector Feet = GetActorLocation() - FVector(0.f, 0.f, GetCapsuleComponent()->GetScaledCapsuleHalfHeight());
	P.Feet = WowConvert::ToRules(Feet);
	P.Stance = Stance();
	P.bAlive = IsAlive();
	P.Yaw = WowConvert::YawToRules(GetActorRotation().Yaw);
	P.Lean = Lean;
	return P;
}

void AWowCharacter::ApplyInput(const FWowInputFrame& Frame, float DeltaSeconds)
{
	if (bDead)
	{
		return;
	}
	Wow::Input In;
	if (!Frame.ToRules(In))
	{
		return;
	}
	UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	// Movement is only ever driven where the pawn is controlled (the player's own machine, or the
	// server for a bot); the movement component sends it to the server, which checks and replays it.
	if (!IsLocallyControlled())
	{
		return;
	}
	// A bot's body is moved by its path follower; its sprint button is taken as it is.
	const bool bPathDriven = Cast<AAIController>(GetController()) != nullptr;
	if (Move)
	{
		Move->bWantsToSprint = bPathDriven ? In.Has(Wow::Input::Sprint) && !In.Has(Wow::Input::Fire) : Wow::Movement::IsSprinting(In);
		Move->bWantsToWalk = In.Has(Wow::Input::Walk);
		Move->bWantsToProne = In.Has(Wow::Input::Prone);
		Move->bWantsToAim = In.Has(Wow::Input::Aim);
	}
	if (In.Has(Wow::Input::Crouch) || In.Has(Wow::Input::Prone))
	{
		Crouch();
	}
	else
	{
		UnCrouch();
	}
	if (In.Has(Wow::Input::Jump) && !In.Has(Wow::Input::Crouch) && !In.Has(Wow::Input::Prone))
	{
		Jump();
	}
	else
	{
		StopJumping();
	}
	// The move: the rules' wish direction (yaw turns the stick), handed to the movement component.
	if (!bPathDriven)
	{
		AddMovementInput(WowConvert::DirToUnreal(Wow::Movement::WishDir(In)), 1.f);
	}
	StepLean(In, DeltaSeconds);
	// A bot steps its weapons with its own tick; a player's controller does it at a fixed rate.
	if (bPathDriven)
	{
		StepWeapon(Frame, DeltaSeconds);
	}
}

void AWowCharacter::StepWeapon(const FWowInputFrame& Frame, float DeltaSeconds)
{
	Wow::Input In;
	if (bDead || !Weapon || !Frame.ToRules(In))
	{
		return;
	}
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	const bool bGrounded = Move ? Move->IsMovingOnGround() : true;
	Weapon->StepInput(Frame, In, DeltaSeconds, GetVelocity().Size2D() / 100.f, bGrounded, Move && Move->CanSprintNow());
}

void AWowCharacter::StepLean(const Wow::Input& In, float DeltaSeconds)
{
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	Lean = static_cast<float>(Wow::Movement::LeanToward(Lean, In, DeltaSeconds, !Move || !Move->CanSprintNow()));
}

void AWowCharacter::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!HasAuthority())
	{
		return;
	}
	// The pose log, one entry per simulation tick (lag compensation).
	const int32 TickNow = static_cast<int32>(GetWorld()->GetTimeSeconds() * PoseRate);
	if (TickNow != LastLoggedTick)
	{
		PoseLog.Record(TickNow, CurrentPose());
		LastLoggedTick = TickNow;
	}
	if (Vitals)
	{
		SpeedFactor = Vitals->SpeedFactor();
	}
}

void AWowCharacter::Die()
{
	if (!HasAuthority() || bDead)
	{
		return;
	}
	bDead = true;
	GoLimp();
	SetLifeSpan(10.f);
}

void AWowCharacter::OnRep_Dead()
{
	if (bDead)
	{
		GoLimp();
	}
}

void AWowCharacter::GoLimp()
{
	GetCharacterMovement()->DisableMovement();
	GetCapsuleComponent()->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	if (USkeletalMeshComponent* Body = GetMesh())
	{
		Body->SetCollisionProfileName(TEXT("Ragdoll"));
		Body->SetSimulatePhysics(true);
	}
}
