#include "Player/WowCharacter.h"

#include "AIController.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowMedView.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Core/WowConvert.h"
#include "Data/WowBalanceAsset.h"
#include "Game/WowGameState.h"
#include "Game/WowUserSettings.h"
#include "GameFramework/Controller.h"
#include "GameFramework/PlayerController.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowChute.h"
#include "Player/WowDeathView.h"
#include "Player/WowArmsComponent.h"
#include "Player/WowHands.h"
#include "Player/WowInputFrame.h"
#include "Player/WowLookComponent.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowPlayerController.h"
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
	// Soldiers walk through each other (the Godot game's NetPlayer.collision_mask: the world only). Two
	// bodies that stop each other cannot be predicted: each machine has the other a moment behind.
	GetCapsuleComponent()->SetCollisionResponseToChannel(ECC_Pawn, ECR_Ignore);
	bUseControllerRotationYaw = true;

	Camera = CreateDefaultSubobject<UCameraComponent>(TEXT("Camera"));
	Camera->SetupAttachment(GetCapsuleComponent());
	// The rules' standing eye: 1.62 m over the feet (PlaceEye moves it with the posture).
	Camera->SetRelativeLocation(EyeOffset);
	// Turned each frame by UpdateView (the look plus recoil, punch and lean).
	Camera->bUsePawnControlRotation = false;
	Camera->SetFieldOfView(BaseFov);

	Arms = CreateDefaultSubobject<USkeletalMeshComponent>(TEXT("Arms"));
	Arms->SetupAttachment(Camera);
	Arms->SetOnlyOwnerSee(true);
	Arms->SetCastShadow(false);
	Arms->SetCollisionEnabled(ECollisionEnabled::NoCollision);

	Vitals = CreateDefaultSubobject<UWowVitalsComponent>(TEXT("Vitals"));
	Weapon = CreateDefaultSubobject<UWowWeaponComponent>(TEXT("Weapon"));
	// The body stands on the capsule's foot and faces its front (its mesh looks along -Y).
	GetMesh()->SetRelativeLocationAndRotation(FVector(0.f, 0.f, -90.f), FRotator(0.f, 90.f, 0.f));
	LookOf = CreateDefaultSubobject<UWowLookComponent>(TEXT("Look"));
	Chute = CreateDefaultSubobject<UWowChute>(TEXT("Chute"));
	HandsOf = CreateDefaultSubobject<UWowArmsComponent>(TEXT("Hands"));
	MedOf = CreateDefaultSubobject<UWowMedView>(TEXT("Med"));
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
	DOREPLIFETIME_CONDITION(AWowCharacter, RepTraverse, COND_SimulatedOnly);
	DOREPLIFETIME(AWowCharacter, bKnocked);
	DOREPLIFETIME_CONDITION(AWowCharacter, bCanopy, COND_OwnerOnly);
	DOREPLIFETIME(AWowCharacter, Reviving);
	DOREPLIFETIME_CONDITION(AWowCharacter, RepAds, COND_SimulatedOnly);
	DOREPLIFETIME_CONDITION(AWowCharacter, RepHands, COND_SimulatedOnly);
	DOREPLIFETIME(AWowCharacter, bDead);
	DOREPLIFETIME_CONDITION(AWowCharacter, Moved, COND_SimulatedOnly);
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
	if (!Move)
	{
		return bIsCrouched ? Wow::Movement::Crouch : Wow::Movement::Stand;
	}
	// Diving through a window the body is level.
	if (Move->IsTraversing())
	{
		return Move->BodyMoves().Path.Kind == Wow::Movement::Traverse::Window ? Wow::Movement::Prone : Wow::Movement::Crouch;
	}
	return Move->BodyMoves().Posture.Stance(Move->IsSliding());
}

FVector AWowCharacter::EyeLocation() const
{
	if (Chute && Chute->IsOutside())
	{
		return Chute->Eye();
	}
	return GetActorLocation() + GetActorRotation().RotateVector(EyeOffset);
}

FVector AWowCharacter::FeetLocation() const
{
	return GetActorLocation() - FVector(0.0, 0.0, GetCapsuleComponent()->GetScaledCapsuleHalfHeight());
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
	// Use held beside a mate who is down: he goes down on a knee to him of himself.
	const AWowCharacter* Raises = !bPathDriven && In.Has(Wow::Input::Use) ? UWowMedView::MateOf(this) : nullptr;
	const bool bKneels = Raises != nullptr;
	if (Move)
	{
		Move->bWantsToSprint = bPathDriven ? In.Has(Wow::Input::Sprint) && !In.Has(Wow::Input::Fire) : Wow::Movement::IsSprinting(In);
		Move->bWantsToWalk = In.Has(Wow::Input::Walk);
		Move->bWantsToProne = In.Has(Wow::Input::Prone) && !bKneels;
		Move->bWantsToAim = In.Has(Wow::Input::Aim);
	}
	const bool bInAir = Wow::Drop::InAir(DropPhase());
	if (bInAir)
	{
		// Nothing to crouch on in the air.
	}
	else if (In.Has(Wow::Input::Crouch) || In.Has(Wow::Input::Prone) || bKneels)
	{
		Crouch();
	}
	else
	{
		UnCrouch();
	}
	// One jump a press; held in the air it still catches an edge just out of reach (and leaves the
	// plane, opens the parachute: there Use does as Jump).
	const bool bJump = (In.Has(Wow::Input::Jump) && !In.Has(Wow::Input::Crouch) && !In.Has(Wow::Input::Prone)) || (bInAir && In.Has(Wow::Input::Use));
	if (bJump && (!bJumpWasDown || !Move || !Move->IsMovingOnGround() || bPathDriven))
	{
		Jump();
	}
	else
	{
		StopJumping();
	}
	bJumpWasDown = bJump;
	// The move: the rules' wish direction (yaw turns the stick), handed to the movement component.
	if (!bPathDriven)
	{
		AddMovementInput(WowConvert::DirToUnreal(Wow::Movement::WishDir(In)), 1.f);
		if (Raises && Wow::Movement::WishDir(In).Length() < 0.1)
		{
			// Up to his side, where the hands reach him, if he is not there.
			const FVector Off = FeetLocation() - UWowMedView::WoundOf(Raises);
			const FVector To = UWowMedView::SideOf(Raises, FeetLocation()) - FeetLocation();
			if (To.Size2D() > 12.0 && (Off.Size2D() > 92.0 || Off.Size2D() < 58.0 || FMath::Abs(FVector::DotProduct(Off, Raises->GetActorForwardVector())) > 45.0))
			{
				AddMovementInput(To.GetSafeNormal2D(), 0.7f);
			}
		}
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
	In.Buttons = Weapon->BusyButtons(In.Buttons, HandsBusy() || IsWeaponAway());
	// (Nor does anybody fire before the count of a match is over.)
	if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>(); GS && GS->bHeld)
	{
		In.Buttons &= ~(Wow::Input::Fire | Wow::Input::Grenade | Wow::Input::Melee);
	}
	Frame.Buttons = In.Buttons;
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	const bool bGrounded = Move ? Move->IsMovingOnGround() : true;
	Weapon->StepInput(Frame, In, DeltaSeconds, GetVelocity().Size2D() / 100.f, bGrounded, Move && Move->CanSprintNow());
}

void AWowCharacter::StepLean(const Wow::Input& In, float DeltaSeconds)
{
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	const bool bMay = !Move || (!Move->CanSprintNow() && !Move->IsSliding() && !Move->IsTraversing() && !bKnocked);
	Lean = static_cast<float>(Wow::Movement::LeanToward(Lean, In, DeltaSeconds, bMay));
	// Only as far as there is room beside the head.
	if (FMath::Abs(Lean) > 0.05f)
	{
		const FVector Up(0.0, 0.0, EyeOffset.Z);
		const FVector Side = GetActorRightVector() * FMath::Sign(Lean) * Wow::Movement::LeanOffset * 100.0;
		const double Room = Clear(GetActorLocation() + Up, Side) / (Wow::Movement::LeanOffset * 100.0);
		Lean = FMath::Clamp(Lean, static_cast<float>(-Room), static_cast<float>(Room));
	}
}

bool AWowCharacter::IsWeaponAway() const
{
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	return Move && (Move->IsTraversing() || Move->BodyMoves().Posture.Busy());
}

void AWowCharacter::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	UWowMovementComponent* Moves = Cast<UWowMovementComponent>(GetCharacterMovement());
	if (Moves && GetLocalRole() == ROLE_SimulatedProxy)
	{
		Moves->StepProxy(RepStance, RepStance == Wow::Movement::Slide, DeltaSeconds);
	}
	// When what it climbs over was first seen (another machine's: how far through it is by the clock).
	if (const uint8 Kind = static_cast<uint8>(TraverseKind()); Kind != SeenTraverse)
	{
		SeenTraverse = Kind;
		TraverseAt = GetWorld()->GetTimeSeconds();
	}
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
	LogPose();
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
	RepTraverse = static_cast<uint8>(Moves && Moves->IsTraversing() ? Moves->BodyMoves().Path.Kind : Wow::Movement::Traverse::None);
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
	const bool bBreath = !Vitals || Vitals->GetStamina() >= static_cast<float>(Vitals->JumpCost());
	return !IsAsleep() && !bKnocked && bBreath && Super::CanJumpInternal_Implementation();
}

void AWowCharacter::CheckJumpInput(float DeltaTime)
{
	// The jump key at a wall, a ledge or a window goes over it, up it or through it (on the owner,
	// in its replays and on the server alike: all of them ask here).
	UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	if (bPressedJump && Move && Move->TryTraverse())
	{
		JumpCurrentCountPreJump = JumpCurrentCount;
		// (The engine lets go of the key when the body leaves its feet: this move must still say it
		// was down, or the server walks this one and starts the climb a move later.)
		bPressedJump = true;
		return;
	}
	Super::CheckJumpInput(DeltaTime);
}

void AWowCharacter::OnJumped_Implementation()
{
	Super::OnJumped_Implementation();
	// Paid for on the server; only a jump paid for trains.
	if (HasAuthority() && Vitals && Vitals->PayJump())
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
	return Wow::Drop::HandsBusy(DropPhase()) || (Move && Move->IsSwimming()) || IsAsleep() || bKnocked || (Chute && Chute->IsTelling());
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
	PlaceEye();
	Camera->SetRelativeLocation(EyeOffset);

	APlayerController* PC = Cast<APlayerController>(GetController());
	if (!PC || !PC->IsLocalController())
	{
		// Seen from outside (or a bot): the camera just follows the look (replicated aim on proxies).
		Camera->SetWorldRotation(GetBaseAimRotation());
		// The feel starts again from rest when it is next this machine's own body.
		bHasLastLook = false;
		LastBreath = FVector2D::ZeroVector;
		ViewHands.Reset();
		HeadFeel.Reset();
		ShowBody(false);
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

	// The head's own life: the steps, a landing, a blow, a shock, a sprint's wider view.
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	Wow::View::HeadIn Head;
	Head.Dt = DeltaSeconds;
	Head.Speed = GetVelocity().Size2D() / 100.0;
	Head.RunSpeed = CachedRules.RunSpeed;
	Head.TurnRate = DeltaSeconds > 0.f ? -FMath::DegreesToRadians(FRotator::NormalizeAxis(static_cast<float>(GetControlRotation().Yaw) - LastYaw)) / DeltaSeconds : 0.0;
	LastYaw = static_cast<float>(GetControlRotation().Yaw);
	Head.bGrounded = !Move || Move->IsMovingOnGround();
	Head.Down = -GetVelocity().Z / 100.0;
	Head.bSprinting = Move && Move->CanSprintNow() && Head.Speed > CachedRules.RunSpeed;
	Head.bLimping = Vitals && Vitals->GetProgress().bLegWound;
	Head.Ads = Ads;
	Head.Body = Posture();
	Head.bSliding = IsSliding();
	Head.Over = TraverseKind();
	Head.OverShare = TraverseShare();
	Head.Shake = ViewShake;
	const Wow::View::HeadOut Out = HeadFeel.Step(Head);

	// Rules -> Unreal: pitch up is up in both; a positive rules yaw turns left, Unreal's right.
	// Unreal roll: positive banks the right side down, as the rules'.
	const FVector2D Recoil = Weapon ? Weapon->RecoilDegrees() : FVector2D::ZeroVector;
	const Wow::Vec3 Kick = ViewKick.Angles();
	FRotator View = GetControlRotation();
	View.Pitch += static_cast<float>(Recoil.X + Kick.X + Out.Pitch);
	View.Yaw -= static_cast<float>(Recoil.Y + Kick.Y + Out.Yaw);
	View.Roll = static_cast<float>(Wow::View::LeanRoll(Lean) + Kick.Z + FeelRoll + Out.Roll);
	// (What the hands' own work does to the head: a throw, a blow. Seen only.)
	View += HandsOf ? HandsOf->Head() : FRotator::ZeroRotator;
	// (A finger on the free-look button turns the head alone.)
	View += UWowHands::FreeLookOf(PC);
	Camera->SetWorldRotation(View);
	Camera->AddRelativeLocation(FVector(-Out.Offset.Z, Out.Offset.X, Out.Offset.Y) * 100.0);
	StepShoulder(DeltaSeconds, Ads);
	// From behind, aiming brings the camera in and narrows the view less than the sight does.
	const double Wide = UWowUserSettings::Get().Fov;  // (the player's own setting; 90 unless he changed it)
	const double Zoom = Data ? Wow::View::Fov(Wide, *Data, FMath::SmoothStep(0.0, 1.0, Ads)) : Wide;
	const double Behind = Wide * Wow::View::BoomFov * FMath::Lerp(1.0, 0.8, Ads);
	const double Share = bFromBehind ? FMath::SmoothStep(0.0, 1.0, static_cast<double>(BehindShare)) : 0.0;
	Camera->SetFieldOfView(static_cast<float>(FMath::Lerp(Zoom, Behind, Share) * Out.Fov));
	if (Chute)
	{
		Chute->View(Camera, DeltaSeconds);
	}
}

const Wow::Movement::Posture& AWowCharacter::Posture() const
{
	static const Wow::Movement::Posture Standing;
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	return Move ? Move->BodyMoves().Posture : Standing;
}

bool AWowCharacter::IsSliding() const
{
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	return Move && Move->IsSliding();
}

Wow::Movement::Traverse AWowCharacter::TraverseKind() const
{
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	if (GetLocalRole() == ROLE_SimulatedProxy)
	{
		return static_cast<Wow::Movement::Traverse>(FMath::Min<uint8>(RepTraverse, static_cast<uint8>(Wow::Movement::Traverse::Window)));
	}
	return Move && Move->IsTraversing() ? Move->BodyMoves().Path.Kind : Wow::Movement::Traverse::None;
}

float AWowCharacter::TraverseShare() const
{
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(GetCharacterMovement());
	if (GetLocalRole() != ROLE_SimulatedProxy)
	{
		return Move && Move->IsTraversing() ? static_cast<float>(Move->BodyMoves().Path.Share()) : 0.f;
	}
	double Whole = 0.0;
	switch (TraverseKind())
	{
	case Wow::Movement::Traverse::Vault: Whole = Wow::Movement::VaultTime; break;
	case Wow::Movement::Traverse::Climb: Whole = Wow::Movement::ClimbTime; break;
	case Wow::Movement::Traverse::Over: Whole = Wow::Movement::OverTime; break;
	case Wow::Movement::Traverse::Window: Whole = Wow::Movement::WindowTime; break;
	default: return 0.f;
	}
	return static_cast<float>(FMath::Clamp((GetWorld()->GetTimeSeconds() - TraverseAt) / Whole, 0.0, 1.0));
}

double AWowCharacter::Clear(const FVector& From, const FVector& Way) const
{
	const double Far = Way.Size();
	if (Far < 0.5 || !GetWorld())
	{
		return Far;
	}
	constexpr float Skull = 11.f;
	FHitResult Hit;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowEye), false, this);
	if (GetWorld()->SweepSingleByObjectType(Hit, From, From + Way, FQuat::Identity, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects),
			FCollisionShape::MakeSphere(Skull), Params))
	{
		return Hit.bStartPenetrating ? 0.0 : static_cast<double>(Hit.Distance);
	}
	return Far;
}

void AWowCharacter::PlaceEye()
{
	const Wow::Movement::Posture& Body = Posture();
	// Over a wall or through a window the body is bent: the eye goes where the head does.
	const Wow::Movement::EyeOver Bent = Wow::Movement::OverEye(TraverseKind(), TraverseShare());
	const double Up = (Body.Eye(IsSliding()) - Bent.Down) * 100.0 - GetCapsuleComponent()->GetScaledCapsuleHalfHeight();
	// Capsule space (the body faces the look): rules (x right, z back) -> Unreal (y right, x forward).
	const Wow::Vec3 Side = Wow::Movement::LeanOffsetFor(0.0, Lean);
	const FVector Out((Body.Ahead() + Bent.Ahead) * 100.0 - Side.Z * 100.0, Side.X * 100.0, Side.Y * 100.0);
	EyeOffset = FVector(0.0, 0.0, Up);
	const double Far = Out.Size();
	if (Far > 0.5)
	{
		const FVector Way = GetActorRotation().RotateVector(Out);
		EyeOffset += Out * (Clear(GetActorLocation() + EyeOffset, Way) / Far);
	}
}

// ---- The view from behind ------------------------------------------------------------------------

void AWowCharacter::StepShoulder(float DeltaSeconds, double Ads)
{
	const AWowPlayerController* PC = Cast<AWowPlayerController>(GetController());
	const Wow::WeaponData* Data = Weapon ? Weapon->HeldData() : nullptr;
	if (!IsAlive())
	{
		// The view leaves the eye (UWowDeathView): the body is there to be seen.
		bFromBehind = false;
		HelpShare = 0.f;
		ShowBody(true);
		return;
	}
	// Through a scope the eye is at it.
	const bool bScope = Data && Data->bScope && Ads > 0.15;
	// (From the plane to the ground the drop has a view of its own.)
	const bool bDrop = Chute && Chute->IsOutside();
	const bool bWant = PC && PC->IsThirdPerson() && !bScope && !bDrop;
	BehindShare = FMath::FInterpConstantTo(BehindShare, bWant ? 1.f : 0.f, DeltaSeconds, bScope ? 9.f : 5.f);
	bFromBehind = BehindShare > 0.3f && !bBoomClose;
	StepHelped(DeltaSeconds);
	ShowBody(bFromBehind || HelpShare > 0.25f || (Chute && Chute->IsSeen()));
}

void AWowCharacter::ShowBody(bool bShow)
{
	USkeletalMeshComponent* Body = GetMesh();
	if (!Body || GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	// (Every frame while they differ: the look's parts are made and changed as it goes.)
	if (!bShow && !bBodyShown)
	{
		return;
	}
	bBodyShown = bShow;
	const auto Turn = [this](USceneComponent* Root, bool bHide)
	{
		TArray<USceneComponent*> Parts;
		Root->GetChildrenComponents(true, Parts);
		Parts.Add(Root);
		for (USceneComponent* C : Parts)
		{
			UPrimitiveComponent* P = Cast<UPrimitiveComponent>(C);
			if (!P)
			{
				continue;
			}
			if (P->bOwnerNoSee != bHide)
			{
				P->SetOwnerNoSee(bHide);
			}
			// (A body drawn for its shadow alone beside first-person arms is never seen by its player,
			// whatever the flag above says: it is of the world while he sees it from behind.)
			if (!bHide && P->FirstPersonPrimitiveType == EFirstPersonPrimitiveType::WorldSpaceRepresentation)
			{
				ShadowOnly.Add(P);
				P->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::None);
			}
			else if (bHide && ShadowOnly.Remove(P) > 0)
			{
				P->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::WorldSpaceRepresentation);
			}
		}
	};
	Turn(Body, !bShow);
	if (Arms)
	{
		Turn(Arms, bShow);
	}
}

// Being dressed by a mate: the view leaves the eye and looks over his own body at who kneels beside it
// (from the eye there is only a knee to see).
void AWowCharacter::StepHelped(float DeltaSeconds)
{
	const AWowCharacter* By = bKnocked && Reviving > 0 ? UWowMedView::HelperOf(this) : nullptr;
	bool bRoom = false;
	if (By)
	{
		const FVector Wound = UWowMedView::WoundOf(this), Over = Wound + FVector(0.0, 0.0, 25.0);
		const FVector Away = (Wound - By->FeetLocation()).GetSafeNormal2D();
		const FVector Way = Away * 128.0 + GetActorForwardVector() * 62.0 + FVector(0.0, 0.0, 62.0);
		const double Far = Clear(Over, Way);
		bRoom = Far > 85.0;
		const FVector At = Over + Way.GetSafeNormal() * Far - GetActorLocation();
		const FVector To = FMath::Lerp(Wound, By->GetActorLocation() + FVector(0.0, 0.0, 25.0), 0.5) - GetActorLocation();
		const double Soft = HelpShare > 0.f ? 1.0 - FMath::Exp(-5.0 * DeltaSeconds) : 1.0;
		HelpAt = FMath::Lerp(HelpAt, At, Soft);
		HelpTo = FMath::Lerp(HelpTo, To, Soft);
	}
	HelpShare = FMath::FInterpConstantTo(HelpShare, bRoom ? 1.f : 0.f, DeltaSeconds, 2.2f);
}

void AWowCharacter::CalcCamera(float DeltaTime, FMinimalViewInfo& OutResult)
{
	CalcOwnCamera(DeltaTime, OutResult);
	if (HelpShare > 0.f)
	{
		const double Share = FMath::SmoothStep(0.0, 1.0, static_cast<double>(HelpShare));
		const FVector At = GetActorLocation() + HelpAt;
		OutResult.Location = FMath::Lerp(OutResult.Location, At, Share);
		OutResult.Rotation = FQuat::Slerp(OutResult.Rotation.Quaternion(), (GetActorLocation() + HelpTo - At).ToOrientationQuat(), Share).Rotator();
	}
}

void AWowCharacter::CalcOwnCamera(float DeltaTime, FMinimalViewInfo& OutResult)
{
	Super::CalcCamera(DeltaTime, OutResult);
	if (BehindShare <= 0.f)
	{
		bBoomClose = false;
		BoomLong = 1.0;
		Shoulder = WantShoulder = 1.0;
		return;
	}
	const double Share = FMath::SmoothStep(0.0, 1.0, static_cast<double>(BehindShare));
	const double Ads = Weapon ? Weapon->AdsAmount() : 0.0;
	const Wow::Movement::Posture& Body = Posture();
	const Wow::View::Boom Boom = Wow::View::ShoulderBoom(Ads, Body.Low, Body.Lying);
	// Looking up, the camera goes down only a little; then only the view turns up.
	FRotator Turn = OutResult.Rotation;
	Turn.Pitch = FMath::Min(FRotator::NormalizeAxis(Turn.Pitch), FMath::RadiansToDegrees(Wow::View::BoomUpSwing));
	Turn.Roll = 0.0;
	const FRotationMatrix Axes(Turn);
	// From the eye without the head's bobbing: seen from behind the body moves, not the camera.
	const FVector Eye = EyeLocation();
	// A lean to the left brings the view over that shoulder (round a corner on that side the right one
	// sees only the wall), one to the right back again.
	WantShoulder = FMath::Abs(Lean) > 0.35f ? FMath::Sign(static_cast<double>(Lean)) : WantShoulder;
	Shoulder = FMath::FInterpTo(Shoulder, WantShoulder, static_cast<double>(DeltaTime), 7.0);
	const FVector Side = Axes.GetScaledAxis(EAxis::Y) * Boom.Side.X * Shoulder * 100.0 * Share + FVector(0.0, 0.0, Boom.Side.Y * 100.0 * Share);
	const FVector Back = Axes.GetScaledAxis(EAxis::X) * -Boom.Back.Z * 100.0 * Share;
	// First out to the shoulder, then back from there: against a wall behind, the head stays to one side.
	const FVector Out = Eye + Side.GetSafeNormal() * Clear(Eye, Side);
	const double Whole = FMath::Max(1.0, Back.Size());
	const double Room = Clear(Out, Back) / Whole;
	// In at once when something comes between, out again gently.
	BoomLong = Room < BoomLong ? Room : FMath::FInterpTo(BoomLong, Room, static_cast<double>(DeltaTime), 6.0);
	const FVector At = Out + Back * BoomLong;
	const FVector Gone = (At - Eye) / 100.0;
	const FVector Look = OutResult.Rotation.Vector();
	const double Aside = (Gone - Look * FVector::DotProduct(Gone, Look)).Size();
	bBoomClose = BehindShare >= 1.f && Wow::View::BoomTooClose(Gone.Size(), Aside, bBoomClose);
	ShoulderAt = At;
	if (bBoomClose)
	{
		return;
	}
	OutResult.Location = FMath::Lerp(OutResult.Location, At, Share);
	// (The head's rolling is the eye's; from behind only a trace of it.)
	OutResult.Rotation.Roll *= 1.0 - 0.8 * Share;
}

FRotator AWowCharacter::ShoulderAim() const
{
	const FRotator Look = GetControlRotation();
	if (!bFromBehind || !GetWorld())
	{
		return Look;
	}
	const FVector2D Recoil = Weapon ? Weapon->RecoilDegrees() : FVector2D::ZeroVector;
	const FVector Way = FRotator(Look.Pitch + Recoil.X, Look.Yaw - Recoil.Y, 0.0).Vector();
	const FVector Eye = EyeLocation();
	// From abreast of the eye on (what is between the camera and the body is not aimed at).
	const double Abreast = FMath::Max(0.0, FVector::DotProduct(Eye - ShoulderAt, Way));
	const FVector From = ShoulderAt + Way * (Abreast + 30.0);
	const FVector End = From + Way * 30000.0;
	FCollisionObjectQueryParams Things(FCollisionObjectQueryParams::AllStaticObjects);
	Things.AddObjectTypesToQuery(ECC_WorldDynamic);
	Things.AddObjectTypesToQuery(ECC_Pawn);
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowShoulderAim), true, this);
	FHitResult Hit;
	const FVector At = GetWorld()->LineTraceSingleByObjectType(Hit, From, End, Things, Params) ? FVector(Hit.ImpactPoint) : End;
	const FVector To = At - Eye;
	// Something right at the shoulder: straight on.
	if (FVector::DotProduct(To, Way) < 80.0)
	{
		return Look;
	}
	const FRotator Aim = To.Rotation();
	return FRotator(FRotator::NormalizeAxis(Aim.Pitch) - Recoil.X, Aim.Yaw + Recoil.Y, 0.0);
}

// ---- Being hit --------------------------------------------------------------------------------------

void AWowCharacter::MulticastHit_Implementation(FVector_NetQuantize10 Where, FVector_NetQuantizeNormal Normal, FVector_NetQuantizeNormal Direction, uint8 Part, float Amount,
	bool bKilled)
{
	FWowHit Hit;
	Hit.Where = Where;
	Hit.Normal = Normal;
	Hit.Direction = Direction;
	Hit.Part = Part;
	Hit.Amount = Amount;
	Hit.bKilled = bKilled;
	OnWowHit.Broadcast(Hit);
}

void AWowCharacter::ClientHurt_Implementation(FVector_NetQuantize From, float Amount, bool bHead)
{
	// The blow goes from there through the body: in the body's own frame, to its right and back.
	const FVector Along = GetActorRotation().UnrotateVector((GetActorLocation() - FVector(From)).GetSafeNormal2D());
	HeadFeel.Hurt(Amount * (bHead ? 1.4 : 1.0), Along.Y, -Along.X);
	if (AWowPlayerController* PC = Cast<AWowPlayerController>(GetController()))
	{
		PC->NoteHurt(From, Amount);
	}
	OnWowHurt.Broadcast(From, Amount, bHead);
}

namespace
{
	// The soldier whose eyes this machine's player sees with.
	AWowCharacter* OwnSoldier(const UWorld* World)
	{
		const APlayerController* PC = World && World->GetNetMode() != NM_DedicatedServer ? World->GetFirstPlayerController() : nullptr;
		return PC && PC->IsLocalController() ? PC->GetPawn<AWowCharacter>() : nullptr;
	}
}

void AWowCharacter::FeelBlast(const UWorld* World, const FVector& Where)
{
	if (AWowCharacter* Me = OwnSoldier(World))
	{
		Me->HeadFeel.Shake(Wow::View::Head::BlastShake(FVector::Dist(Where, Me->EyeLocation()) / 100.0));
	}
}

void AWowCharacter::FeelShots(const UWorld* World, const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends)
{
	UWowDeathView::NoteShots(World, Shooter, From, Ends);
	AWowCharacter* Me = OwnSoldier(World);
	if (!Me || Me == Shooter || !Me->IsAlive())
	{
		return;
	}
	const FVector Eye = Me->EyeLocation();
	double Nearest = 1e9;
	for (const FVector& End : Ends)
	{
		Nearest = FMath::Min(Nearest, FMath::PointDistToSegment(Eye, From, End));
	}
	Me->HeadFeel.Shake(Wow::View::Head::PassShake(Nearest / 100.0));
}

void AWowCharacter::SetKnocked(bool bNow)
{
	if (HasAuthority())
	{
		bKnocked = bNow;
		Reviving = 0;
	}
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
	In.bCrouched = Stance() != Wow::Movement::Stand;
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
}

void AWowCharacter::Die()
{
	if (!HasAuthority() || bDead)
	{
		return;
	}
	bDead = true;
	bKnocked = false;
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
