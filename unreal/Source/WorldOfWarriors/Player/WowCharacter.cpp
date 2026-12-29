#include "Player/WowCharacter.h"

#include "AIController.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Core/WowConvert.h"
#include "Data/WowBalanceAsset.h"
#include "Game/WowGameState.h"
#include "GameFramework/Controller.h"
#include "GameFramework/PlayerController.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowInputFrame.h"
#include "Player/WowLookComponent.h"
#include "Player/WowMovementComponent.h"
#include "Rules/WowLife.h"
#include "Rules/WowWeather.h"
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
	Camera->SetRelativeLocation(FVector(0.f, 0.f, EyeHeight));
	// Turned each frame by UpdateView (the look plus recoil, punch and lean).
	Camera->bUsePawnControlRotation = false;
	Camera->SetFieldOfView(BaseFov);

	Arms = CreateDefaultSubobject<USkeletalMeshComponent>(TEXT("Arms"));
	Arms->SetupAttachment(Camera);
	Arms->SetOnlyOwnerSee(true);
	Arms->SetCastShadow(false);
	Arms->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Arms->SetRelativeLocation(ArmsRest);

	Vitals = CreateDefaultSubobject<UWowVitalsComponent>(TEXT("Vitals"));
	Weapon = CreateDefaultSubobject<UWowWeaponComponent>(TEXT("Weapon"));
	// The body stands on the capsule's foot and faces its front (its mesh looks along -Y).
	GetMesh()->SetRelativeLocationAndRotation(FVector(0.f, 0.f, -90.f), FRotator(0.f, 90.f, 0.f));
	LookOf = CreateDefaultSubobject<UWowLookComponent>(TEXT("Look"));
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
	DOREPLIFETIME_CONDITION(AWowCharacter, RepStance, COND_SimulatedOnly);
	DOREPLIFETIME_CONDITION(AWowCharacter, RepAds, COND_SimulatedOnly);
	DOREPLIFETIME_CONDITION(AWowCharacter, RepHands, COND_SimulatedOnly);
	DOREPLIFETIME(AWowCharacter, bDead);
	DOREPLIFETIME(AWowCharacter, bNightVision);
}

bool AWowCharacter::IsAlive() const
{
	return !bDead;
}

int32 AWowCharacter::Stance() const
{
	// Seen from another machine: as the server sends it.
	if (!HasAuthority() && !IsLocallyControlled())
	{
		return RepStance;
	}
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

float AWowCharacter::SeenAds() const
{
	return !HasAuthority() && !IsLocallyControlled() ? RepAds / 252.f : (Weapon ? Weapon->AdsAmount() : 0.f);
}

uint8 AWowCharacter::SeenHands() const
{
	if (!HasAuthority() && !IsLocallyControlled())
	{
		return RepHands;
	}
	const Wow::Loadout* Kit = Weapon ? Weapon->GetLoadout() : nullptr;
	if (!Kit)
	{
		return HandsIdle;
	}
	const uint8 Do = Kit->ThrowLeft > 0.0 ? HandsThrew : Kit->Cook > 0.0 ? HandsCook : Kit->HealLeft > 0.0 ? HandsTreat : HandsIdle;
	return static_cast<uint8>(Do | (Weapon->GetStrikes() << 2));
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
	// Asleep: the body lies still (the frame's buttons and stick count for nothing).
	if (IsAsleep())
	{
		In.Buttons = 0;
		In.Move = {};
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
	const bool bInAir = Wow::Drop::InAir(DropPhase());
	if (bInAir)
	{
		// Nothing to crouch on in the air.
	}
	else if (In.Has(Wow::Input::Crouch) || In.Has(Wow::Input::Prone))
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

void AWowCharacter::StepWeapon(const FWowInputFrame& InFrame, float DeltaSeconds)
{
	Wow::Input In;
	if (bDead || !Weapon || !InFrame.ToRules(In))
	{
		return;
	}
	// From the plane to the ground the weapon is put away (the same on the server and the owner).
	FWowInputFrame Frame = InFrame;
	In.Buttons = Weapon->BusyButtons(In.Buttons, HandsBusy());
	Frame.Buttons = In.Buttons;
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
	UpdateView(DeltaSeconds);
	// The jump by Agility (the server and the owner alike: the owner predicts it).
	if (UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement()); Move && Vitals)
	{
		Move->JumpZVelocity = static_cast<float>(CachedRules.JumpVelocity * 100.0 * Vitals->JumpFactor());
	}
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
		// The pills' energy: a faster run above its mark (Wow::Loadout::BoostSpeedFactor).
		if (Weapon && Weapon->GetLoadout())
		{
			SpeedFactor *= static_cast<float>(Weapon->GetLoadout()->BoostSpeedFactor());
		}
	}
	RepStance = static_cast<uint8>(Stance());
	// (In steps of a quarter: enough to draw by, and sent seldom.)
	RepAds = static_cast<uint8>(FMath::RoundToInt(FMath::Clamp(SeenAds(), 0.f, 1.f) * 4.f) * 63);
	RepHands = SeenHands();
	// The goggles come off when they are no longer carried (sold, dropped) or the body dies.
	if (bNightVision && (bDead || !Vitals || !Wow::NightVision::Owns(Vitals->GetSheet())))
	{
		bNightVision = false;
	}
}

void AWowCharacter::ServerNightVision_Implementation(bool bOn)
{
	bNightVision = bOn && !bDead && Vitals && Wow::NightVision::Owns(Vitals->GetSheet());
}

void AWowCharacter::StepNightVision()
{
	if (!Camera)
	{
		return;
	}
	FPostProcessSettings& P = Camera->PostProcessSettings;
	if (!bNightVision || !IsAlive())
	{
		if (bNightVisionShown)
		{
			P.bOverride_AutoExposureBias = false;
			P.bOverride_ColorSaturation = false;
			P.bOverride_ColorGain = false;
			P.bOverride_FilmGrainIntensity = false;
			P.bOverride_BloomIntensity = false;
			P.bOverride_VignetteIntensity = false;
			bNightVisionShown = false;
		}
		return;
	}
	// The scene's light: the sun's or the moon's (Life mode's clock); other modes are by day.
	double Light = 1.0;
	if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>(); GS && GS->bWorld)
	{
		const Wow::Weather::Sky Sky = GS->SkyNow(CachedRules);
		Light = Wow::Weather::Sun(Wow::Life::HourAt(GS->CalendarNow(), CachedRules), FMath::Max(Sky.Dust, 0.8 * Sky.Rain), CachedRules).Light;
	}
	const Wow::NightVision::Look L = Wow::NightVision::For(Light, CachedRules);
	P.bOverride_AutoExposureBias = true;
	P.AutoExposureBias = static_cast<float>(L.ExposureStops);
	P.bOverride_ColorSaturation = true;
	P.ColorSaturation = FVector4(0.0, 0.0, 0.0, 1.0);
	P.bOverride_ColorGain = true;
	P.ColorGain = FVector4(0.35, 1.0, 0.4, 1.0);
	P.bOverride_FilmGrainIntensity = true;
	P.FilmGrainIntensity = static_cast<float>(L.Grain);
	P.bOverride_BloomIntensity = true;
	P.BloomIntensity = static_cast<float>(1.0 + 4.0 * L.Wash);
	P.bOverride_VignetteIntensity = true;
	P.VignetteIntensity = 0.9f;
	Camera->PostProcessBlendWeight = 1.f;
	bNightVisionShown = true;
}

bool AWowCharacter::IsAsleep() const
{
	return Vitals && Vitals->IsSleeping();
}

bool AWowCharacter::CanJumpInternal_Implementation() const
{
	// A jump costs stamina (the rules' JumpStaminaCost): with too little, no jump (the owner
	// predicts by the replicated stamina).
	const bool bBreath = !Vitals || Vitals->GetStamina() >= static_cast<float>(CachedRules.JumpStaminaCost);
	return !IsAsleep() && bBreath && Super::CanJumpInternal_Implementation();
}

void AWowCharacter::OnJumped_Implementation()
{
	Super::OnJumped_Implementation();
	// Paid for on the server; only a jump paid for trains.
	if (HasAuthority() && Vitals && Vitals->SpendStrike(CachedRules.JumpStaminaCost, 0.0))
	{
		Vitals->Train(TEXT("jump"));
	}
}

void AWowCharacter::Landed(const FHitResult& Hit)
{
	// (The fall's speed is still the body's here: the movement zeroes it after this.)
	const double Down = FMath::Max(0.0, static_cast<double>(-GetVelocity().Z)) / 100.0;  // (4.27: the velocity is float)
	Super::Landed(Hit);
	if (HasAuthority() && Vitals)
	{
		Vitals->Fell(Down);
	}
}

bool AWowCharacter::HandsBusy() const
{
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	return Wow::Drop::HandsBusy(DropPhase()) || (Move && Move->IsSwimming()) || IsAsleep();
}

Wow::Drop::Phase AWowCharacter::DropPhase() const
{
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	return Move ? Move->DropPhase() : Wow::Drop::Phase::Ground;
}

void AWowCharacter::UpdateView(float DeltaSeconds)
{
	if (!Camera)
	{
		return;
	}
	// Aboard the plane nobody is seen (as PUBG's).
	if (USkeletalMeshComponent* Body = GetMesh())
	{
		Body->SetVisibility(DropPhase() != Wow::Drop::Phase::Plane);
	}
	// The side step of the lean, on every machine: the server's shots leave from this eye too.
	// Capsule space (the body faces the look): rules (x right, z back) -> Unreal (y right, x forward).
	const Wow::Vec3 Side = Wow::Movement::LeanOffsetFor(0.0, Lean);
	Camera->SetRelativeLocation(FVector(-Side.Z * 100.0, Side.X * 100.0, EyeHeight + Side.Y * 100.0));

	APlayerController* PC = Cast<APlayerController>(GetController());
	if (!PC || !PC->IsLocalController())
	{
		// Seen from outside (or a bot): the camera just follows the look (replicated aim on proxies).
		Camera->SetWorldRotation(GetBaseAimRotation());
		// The feel starts again from rest when it is next this machine's own body.
		bHasLastLook = false;
		LastBreath = FVector2D::ZeroVector;
		ViewHands.Reset();
		return;
	}
	const Wow::WeaponData* Data = Weapon ? Weapon->HeldData() : nullptr;
	const double Ads = Weapon ? Weapon->AdsAmount() : 0.0;
	const uint32 Shots = Weapon ? Weapon->GetLocalShots() : SeenShots;
	if (Data && IsAlive())
	{
		for (uint32 N = SeenShots; N != Shots; ++N)
		{
			ViewKick.Shot(*Data, Ads, Wow::Math::Mix(static_cast<uint64>(N)));
		}
	}
	SeenShots = Shots;
	ViewKick.Step(DeltaSeconds);
	double FeelRoll = 0.0;
	StepFeel(PC, DeltaSeconds, Ads, FeelRoll);
	StepNightVision();

	// Rules -> Unreal: pitch up is up in both; a positive rules yaw turns left, Unreal's right.
	// Unreal roll: positive banks the right side down, as the rules' (to confirm on first run).
	const FVector2D Recoil = Weapon ? Weapon->RecoilDegrees() : FVector2D::ZeroVector;
	const Wow::Vec3 Kick = ViewKick.Angles();
	FRotator View = GetControlRotation();
	View.Pitch += static_cast<float>(Recoil.X + Kick.X);
	View.Yaw -= static_cast<float>(Recoil.Y + Kick.Y);
	View.Roll = static_cast<float>(Wow::View::LeanRoll(Lean) + Kick.Z + FeelRoll);
	Camera->SetWorldRotation(View);
	Camera->SetFieldOfView(Data ? static_cast<float>(Wow::View::Fov(BaseFov, *Data, Ads)) : BaseFov);
}

void AWowCharacter::StepFeel(APlayerController* PC, float DeltaSeconds, double Ads, double& OutRoll)
{
	OutRoll = 0.0;
	if (!(DeltaSeconds > 0.f))
	{
		return;  // (no time: nothing moves, the arms stay where they are)
	}
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	// The look's own turn this frame (the player's mouse or stick): the control rotation since the
	// last frame, after the breath was added to it.
	const FRotator Look = PC->GetControlRotation();
	Wow::View::HandsIn In;
	In.Dt = DeltaSeconds;
	if (bHasLastLook)
	{
		In.LookPitch = FRotator::NormalizeAxis(Look.Pitch - LastLook.Pitch);
		In.LookYaw = -FRotator::NormalizeAxis(Look.Yaw - LastLook.Yaw);  // rules: left positive
		// A jump of the look in one frame is the game setting it (a teleport, a respawn, the
		// server's correction), not a turn: the hands do not swing for it.
		if (FMath::Abs(In.LookPitch) > 30.0 || FMath::Abs(In.LookYaw) > 30.0)
		{
			In.LookPitch = 0.0;
			In.LookYaw = 0.0;
		}
	}
	const FVector Vel = GetVelocity();
	In.Speed = Vel.Size2D() / 100.0;
	In.Strafe = In.Speed > 0.1 ? FVector::DotProduct(Vel.GetSafeNormal2D(), GetActorRightVector()) : 0.0;
	In.bGrounded = !Move || Move->IsMovingOnGround();
	In.bSprinting = Move && Move->bWantsToSprint && Move->CanSprintNow();
	In.bCrouched = bIsCrouched;
	In.Ads = IsAlive() && !HandsBusy() ? Ads : 0.0;
	if (Vitals && Vitals->GetMaxStamina() > 0.f)
	{
		In.StaminaShare = Vitals->GetStamina() / Vitals->GetMaxStamina();
		In.Fatigue = Vitals->GetFatigue();
	}
	// Held breath: the sprint key, aimed and standing still (as the test bed's ScopeBreath).
	In.bHoldBreath = Move && Move->bWantsToSprint && In.Speed < 0.3;
	const double BreathPitchWas = LastBreath.X;
	const double BreathYawWas = LastBreath.Y;
	const Wow::View::HandsOut Out = ViewHands.Step(In, CachedRules);
	// The aimed breath moves the look itself, by its change since the last frame (the player's
	// own aim, sent as any look: the server never adds it). Dead or not aiming its target is none,
	// so what is still in the look is taken back out.
	FRotator Breathed = Look;
	const double DPitch = Out.BreathPitch - BreathPitchWas;
	const double DYaw = Out.BreathYaw - BreathYawWas;
	if (DPitch != 0.0 || DYaw != 0.0)
	{
		Breathed.Pitch = FMath::ClampAngle(Breathed.Pitch + static_cast<float>(DPitch), -89.f, 89.f);
		Breathed.Yaw -= static_cast<float>(DYaw);
		PC->SetControlRotation(Breathed);
	}
	LastBreath = FVector2D(Out.BreathPitch, Out.BreathYaw);
	BreathState = Out.BreathState;
	LastLook = Breathed;
	bHasLastLook = true;
	OutRoll = Out.CameraRoll;
	if (Arms)
	{
		// Rules view space (x right, y up, z back) -> the camera's (x forward, y right, z up), cm.
		const FVector Offset(-Out.Offset.Z * 100.0, Out.Offset.X * 100.0, Out.Offset.Y * 100.0);
		const FRotator Turn(static_cast<float>(Out.Angles.X), static_cast<float>(-Out.Angles.Y), static_cast<float>(Out.Angles.Z));
		const FTransform Rest(ArmsRestRotation, ArmsRest);
		Arms->SetRelativeTransform(Rest * FTransform(Turn, Offset));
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
	// (Where he is seen he falls first, by the way the shot went, and is limp then.)
	if (LookOf && LookOf->FallDown())
	{
		return;
	}
	if (USkeletalMeshComponent* Body = GetMesh())
	{
		Body->SetCollisionProfileName(TEXT("Ragdoll"));
		Body->SetSimulatePhysics(true);
	}
}
