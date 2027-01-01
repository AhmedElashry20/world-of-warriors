// The body as others see it: what he does is told to his Mover (Rules/WowBody.h) each frame, and the
// clips it asks for are given to the mesh (WowBodyAnim.h). Then his death: a clip by the way the shot
// went, then limp, with the bullet's push; the weapon let go.
#include "Player/WowLookComponent.h"

#include "Animation/AnimSequence.h"
#include "Camera/PlayerCameraManager.h"
#include "Combat/WowMedView.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/BoxComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "PhysicsEngine/ConstraintInstance.h"
#include "Player/WowBodyAnim.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookSet.h"
#include "Player/WowMotionSet.h"
#include "Player/WowMovementComponent.h"
#include "Rules/WowCombat.h"

// From the plane to the ground the pose is the drop's, where there is one (UWowChute).
#if __has_include("Player/WowChute.h")
#include "Player/WowChute.h"
#define WOW_CHUTE 1
#else
#define WOW_CHUTE 0
#endif

namespace
{
	// The weapon stays up this long after the last shot or hit near by, seconds; shots are near within
	// this far, cm.
	constexpr double AlertFor = 6.0;
	constexpr double AlertNear = 3500.0;
	// The ground is felt for under the feet of those this near the eye, cm.
	constexpr double FeltWithin = 4000.0;
	// How long he falls by the clip before his weight takes him, and how long his muscles still hold
	// something of the clip's pose after that, seconds; a shot in the head puts them out at once.
	constexpr float FallTime = 0.36f, HoldTime = 0.85f;
	constexpr float HeadFallTime = 0.12f, HeadHoldTime = 0.3f;
	// How fast a limb may go as he is let go, cm/s and degrees/s: a man falls, he is not thrown.
	constexpr double FallSpeed = 260.0, FallSpin = 420.0;
	// When what is left of the fall is taken out of him, so that he comes to rest, seconds.
	constexpr float RestFrom = 1.1f, RestBy = 2.2f;
	constexpr float WaitForBlow = 0.07f;

	// The clip of a name, and how it steps: from the motion set, or as near as the look set has it.
	class FShelf : public Wow::Body::IClips
	{
	public:
		FShelf(const UWowMotionSet* InMoves, const UWowLookSet* InSet) : Moves(InMoves), Set(InSet) {}

		const UAnimSequence* Clip(const std::string& Name, Wow::Body::ClipFacts& Out) const
		{
			const FName Key(UTF8_TO_TCHAR(Name.c_str()));
			if (Moves)
			{
				const FWowMotion* M = Moves->Clips.Find(Key);
				if (!M || !M->Clip)
				{
					return nullptr;
				}
				Out = {M->Clip->GetPlayLength(), M->Pace, M->Cycles, M->At};
				return M->Clip;
			}
			// (It has four ways, not eight, and no clips of bare hands.)
			FString Word = Key.ToString().Replace(TEXT("bare_"), TEXT("rifle_"));
			if (Word == TEXT("jump") || Word == TEXT("fall"))
			{
				Word = TEXT("rifle_air");
			}
			for (const TCHAR* End : {TEXT("_fl"), TEXT("_fr"), TEXT("_bl"), TEXT("_br")})
			{
				if (Word.EndsWith(End))
				{
					Word.LeftChopInline(1);
				}
			}
			UAnimSequence* const* C = Set->BodyClips.Find(FName(*Word));
			if (!C || !*C)
			{
				return nullptr;
			}
			const float* Pace = Set->Paces.Find(FName(*Word));
			Out = {(*C)->GetPlayLength(), Pace ? *Pace : 0.0, 1.0, 0.0};
			return *C;
		}
		virtual bool Find(const std::string& Name, Wow::Body::ClipFacts& Out) const override { return Clip(Name, Out) != nullptr; }

	private:
		const UWowMotionSet* Moves;
		const UWowLookSet* Set;
	};

	// Knocked down he lies and crawls, his hands empty (AWowCharacter::IsKnocked, where there is one).
	template <typename SoldierType>
	bool IsDown(const SoldierType* S)
	{
		if constexpr (requires { S->IsKnocked(); })
		{
			return S->IsKnocked();
		}
		else
		{
			return false;
		}
	}

	// How far down he is and what he climbs over, where the movement tells of it (AWowCharacter::Posture,
	// TraverseKind); else the stance alone is gone by.
	template <typename SoldierType>
	void TellMoves(const SoldierType* S, Wow::Body::Order& O)
	{
		if constexpr (requires { S->Posture().Lying; })
		{
			O.Low = S->Posture().Low;
			O.Lying = S->Posture().Lying;
		}
		if constexpr (requires { S->TraverseShare(); })
		{
			O.Over = static_cast<int>(S->TraverseKind());
			O.OverShare = S->TraverseShare();
		}
	}
}

const UAnimSequence* UWowLookComponent::Motion(const FName& Name) const
{
	Wow::Body::ClipFacts F;
	return FShelf(Moves, Set).Clip(TCHAR_TO_UTF8(*Name.ToString()), F);
}

void UWowLookComponent::Alert()
{
	AlertAt = GetWorld()->GetTimeSeconds();
}

void UWowLookComponent::HeardShot(FVector From, FVector To)
{
	// (One soldier's own weapon tells of each of its shots, a pellet at a time.)
	++Shots;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		if (It->GetLook() && FMath::PointDistToSegmentSquared(It->GetActorLocation(), From, To) < FMath::Square(AlertNear))
		{
			It->GetLook()->Alert();
		}
	}
}

void UWowLookComponent::FeelGround(double (&Floor)[2], FVector (&Up)[2]) const
{
	const AWowCharacter* S = Soldier();
	const FVector Feet = S->GetMesh()->GetComponentLocation();
	const APlayerController* PC = GetWorld()->GetFirstPlayerController();
	if (!PC || !PC->PlayerCameraManager || FVector::DistSquared(PC->PlayerCameraManager->GetCameraLocation(), Feet) > FMath::Square(FeltWithin))
	{
		return;
	}
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowFeet), false, S);
	for (int32 K = 0; K < 2; ++K)
	{
		const FVector Foot = WowConvert::ToUnreal(Frame->Mover.FootAt[K]);
		const FVector At(Foot.X, Foot.Y, Feet.Z);
		FHitResult Hit;
		if (GetWorld()->LineTraceSingleByObjectType(Hit, At + FVector(0.0, 0.0, 45.0), At - FVector(0.0, 0.0, 45.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params)
			&& !Hit.bStartPenetrating && Hit.ImpactNormal.Z > 0.6)
		{
			Floor[K] = (Hit.ImpactPoint.Z - Feet.Z) / 100.0;
			Up[K] = Hit.ImpactNormal;
		}
	}
}

void UWowLookComponent::MoveBody(float DeltaTime)
{
	AWowCharacter* S = Soldier();
	USkeletalMeshComponent* Mesh = S->GetMesh();
	UWowBodyAnim* Anim = Cast<UWowBodyAnim>(Mesh->GetAnimInstance());
	if (!Anim)
	{
		return;
	}
	const UWowWeaponComponent* W = S->GetWeapon();
	const double Now = GetWorld()->GetTimeSeconds();
	// The body stands on the capsule's foot, whatever its height now.
	const FVector At(0.0, 0.0, -S->GetCapsuleComponent()->GetScaledCapsuleHalfHeight());
	// (A host draws its guests off their place, as far back as their lines need: AWowCharacter::DrawGuest.)
	const bool bGuest = S->GetNetMode() == NM_ListenServer && !S->IsLocallyControlled();
	const FVector Was = S->GetBaseTranslationOffset();
	const FVector Stands = bGuest ? At + (Mesh->GetRelativeLocation() - Was) : At;
	if (!Stands.Equals(Mesh->GetRelativeLocation(), 0.05) && S->GetLocalRole() != ROLE_SimulatedProxy)
	{
		Mesh->SetRelativeLocation(Stands);
	}
	if (!At.Equals(Was, 0.05))
	{
		// (What the movement smooths other machines' soldiers about.)
		S->CacheInitialMeshOffset(At, bGuest ? S->GetBaseRotationOffset().Rotator() : Mesh->GetRelativeRotation());
	}

	Wow::Body::Order O;
	const FVector Feet = Mesh->GetComponentLocation();
	O.Feet = WowConvert::ToRules(Feet);
	O.Yaw = WowConvert::YawToRules(Mesh->GetComponentRotation().Yaw - 90.0);
	O.Velocity = WowConvert::DirToRules(S->GetVelocity() / 100.0);
#if WOW_CHUTE
	if (TMap<const UAnimSequence*, float> Air; S->GetChute() && S->GetChute()->Pose(Air))
	{
		// (Led from one to another as the drop goes on; the body's own mind waits till he lands.)
		for (const TPair<const UAnimSequence*, float>& A : Air)
		{
			AirWeights.FindOrAdd(A.Key, AirWeights.IsEmpty() ? A.Value : 0.f);
		}
		Anim->Play = FWowPlay();
		for (auto It = AirWeights.CreateIterator(); It; ++It)
		{
			const float* Want = Air.Find(It->Key);
			It->Value = FMath::FInterpTo(It->Value, Want ? *Want : 0.f, DeltaTime, 12.f);
			if (!Want && It->Value < 0.01f)
			{
				It.RemoveCurrent();
				continue;
			}
			Anim->Play.Clips.Add({It->Key, static_cast<float>(FMath::Fmod(Now, FMath::Max(0.01, static_cast<double>(It->Key->GetPlayLength())))), It->Value});
		}
		S->GetChute()->Finish(Anim->Play);
		Anim->Body = nullptr;
		Anim->bTurned = false;
		bSeenBefore = false;
		return;
	}
	AirWeights.Reset();
#endif
	const bool bKnocked = IsDown(S);
	O.Stance = bKnocked || S->IsAsleep() ? static_cast<int>(Wow::Movement::Prone) : S->Stance();
	O.bGrounded = !S->GetCharacterMovement()->IsFalling();
	O.bSwims = S->GetCharacterMovement()->IsSwimming();
	// (Whether he sprints is told by his pace: his buttons are known on his own machine only.)
	O.bSprinting = S->GetVelocity().Size2D() > (S->Rules().RunSpeed + 0.5) * 100.0;
	// (Where he aims, not where the camera is: the pawn's own word for it is the view's, which may be
	// another's. Without a controller here it is what the server tells of him.)
	O.Pitch = WowConvert::PitchToRules(FRotator::NormalizeAxis(S->GetController() ? S->GetControlRotation().Pitch : S->GetBaseAimRotation().Pitch));
	O.Lean = S->CurrentPose().Lean;
	O.Kind = Wow::Body::HoldOf(TCHAR_TO_UTF8(*Hold.ToString()));
	O.Key = bOwnModel ? std::string(TCHAR_TO_UTF8(*Model.ToString().ToLower())) : std::string();
	O.bHandsFree = S->HandsBusy();
	O.bHurt = bKnocked && S->IsAlive();
	O.bBends = S->GetMed() && S->GetMed()->Doing() == Wow::Medic::Act::Revive;
	if (W)
	{
		O.Ads = S->SeenAds();
		if (const uint32 Own = W->GetLocalShots(); Own != SeenOwnShots)
		{
			SeenOwnShots = Own;
			Alert();
		}
	}
	const uint8 Do = S->SeenHands();
	const uint8 Doing = Do & 3;
	if (bSeenBefore)
	{
		Throws += Doing == AWowCharacter::HandsThrew && (HandsWere & 3) != Doing ? 1 : 0;
		Strikes += (Do >> 2) != (HandsWere >> 2) ? 1 : 0;
	}
	if (Doing == AWowCharacter::HandsCook || Doing == AWowCharacter::HandsThrew || (Do >> 2) != (HandsWere >> 2))
	{
		Alert();
	}
	HandsWere = Do;
	O.Does = Doing == AWowCharacter::HandsCook ? 1 : Doing == AWowCharacter::HandsTreat ? 2 : 0;
	O.Throws = Throws;
	O.Strikes = Strikes;
	O.Pushes = S->GetDoorPushes();
	O.PushAt = WowConvert::ToRules(S->GetDoorSpot());
	O.Shots = Shots;
	O.Reload = ReloadFor >= 0.f ? static_cast<double>(ReloadShare()) : -1.0;
	if (O.Ads > 0.05 || ReloadFor >= 0.f)
	{
		Alert();
	}
	O.bThreat = !bAtEase && Now - AlertAt < AlertFor;
	O.bGone = !bSeenBefore || FVector::DistSquared(WasAt, Feet) > FMath::Square(300.0);
	WasAt = Feet;
	bSeenBefore = true;
	FVector Up[2] = {FVector::UpVector, FVector::UpVector};
	if (O.bGrounded && !O.bSwims && O.Stance != Wow::Movement::Prone)
	{
		FeelGround(O.Floor, Up);
	}
	for (int32 K = 0; K < 2; ++K)
	{
		O.FloorUp[K] = Wow::Math::RotateYaw(WowConvert::DirToRules(Up[K]), -O.Yaw);
	}
	TellMoves(S, O);
	if (bKnocked)
	{
		O.Low = O.Lying = -1.0;
	}
	const FShelf Shelf(Moves, Set);
	Frame->Mover.Step(O, static_cast<double>(DeltaTime), Shelf);

	Anim->Play = FWowPlay();
	for (const Wow::Body::Played& P : Frame->Mover.Clips())
	{
		Wow::Body::ClipFacts F;
		Anim->Play.Clips.Add({Shelf.Clip(P.Name, F), static_cast<float>(P.Time), static_cast<float>(P.Weight)});
	}
	Anim->Body = Frame;
	Anim->bTurned = !Moves ? false : Moves->bTurned;
	Anim->Fall = FWowClip();
}

void UWowLookComponent::Struck(const FVector& Where, const FVector& Direction, float Amount)
{
	const AWowCharacter* S = Soldier();
	if (!S || !Frame)
	{
		return;
	}
	Alert();
	BlowAt = Where;
	BlowWay = Direction.GetSafeNormal();
	BlowHard = FMath::Clamp(Amount / 35.f, 0.35f, 2.f);
	BlowWhen = GetWorld()->GetTimeSeconds();
	const USkeletalMeshComponent* Mesh = S->GetMesh();
	const double Yaw = WowConvert::YawToRules(Mesh->GetComponentRotation().Yaw - 90.0);
	const auto Own = [Yaw](const FVector& V) { return Wow::Math::RotateYaw(WowConvert::DirToRules(V), -Yaw); };
	Frame->Mover.Hit({Own((Where - Mesh->GetComponentLocation()) / 100.0), Own(BlowWay), static_cast<double>(BlowHard)});
}

bool UWowLookComponent::FallDown()
{
	AWowCharacter* S = Soldier();
	if (!bDressed || !Frame || !S || !S->GetMesh() || GetNetMode() == NM_DedicatedServer)
	{
		return false;
	}
	FallenFor = 0.f;
	// (Seen or not, his limbs must be where he is when they are let go.)
	S->GetMesh()->VisibilityBasedAnimTickOption = EVisibilityBasedAnimTickOption::AlwaysTickPoseAndRefreshBones;
	return true;
}

void UWowLookComponent::MoveFall(float DeltaTime)
{
	AWowCharacter* S = Soldier();
	USkeletalMeshComponent* Mesh = S->GetMesh();
	UWowBodyAnim* Anim = Cast<UWowBodyAnim>(Mesh->GetAnimInstance());
	if (FallenFor < 0.f || !Anim)
	{
		return;
	}
	if (bLimp)
	{
		LieStill(DeltaTime);
		return;
	}
	const double Now = GetWorld()->GetTimeSeconds();
	const bool bBlow = Now - BlowWhen < 0.6;
	if (!bFalls)
	{
		// (The word of the last hit may come a moment after the word of the death.)
		FallenFor += DeltaTime;
		if (!bBlow && FallenFor < WaitForBlow)
		{
			return;
		}
		bFalls = true;
		FVector Way = bBlow ? BlowWay : S->GetVelocity().GetSafeNormal2D();
		Way = Way.IsNearlyZero() ? -S->GetActorForwardVector() : Way;
		const FVector Own = S->GetActorRotation().UnrotateVector(Way);
		// From the front he is thrown back, from behind forward, from a side to the other.
		const FString Name = Own.X < -0.6 ? FString::Printf(TEXT("die_f_%d"), 1 + GetUniqueID() % 3) : Own.X > 0.6 ? FString(TEXT("die_b_1")) : FString(Own.Y > 0.0 ? TEXT("die_l_1") : TEXT("die_r_1"));
		Falls = S->Stance() == Wow::Movement::Prone || !Moves ? nullptr : Motion(FName(*Name));
		bHeadShot = bBlow && FVector::DistSquared(BlowAt, Mesh->GetBoneLocation(FName("CC_Base_Head")) + FVector(0.0, 0.0, 8.0)) < FMath::Square(20.0);
		DropWeapon(Way * 60.0 + S->GetVelocity());
		FallenFor = 0.f;
	}
	const float Clip = !Falls ? 0.f : bHeadShot ? HeadFallTime : FallTime;
	FallenFor += DeltaTime;
	if (Falls)
	{
		Anim->Fall = {Falls, FMath::Min(FallenFor, Falls->GetPlayLength() - 0.02f), FMath::SmoothStep(0.f, 1.f, FallenFor / 0.16f)};
	}
	if (FallenFor < Clip)
	{
		return;
	}
	// His weight takes him: he goes on as he was going, the bullet's push where it struck.
	bLimp = true;
	LimpFor = 0.f;
	Mesh->SetCollisionProfileName(TEXT("Ragdoll"));
	Mesh->SetCollisionResponseToChannel(ECC_Pawn, ECR_Ignore);
	Mesh->SetSimulatePhysics(true);
	const FVector Going = S->GetVelocity() * 0.6;
	for (FBodyInstance* B : Mesh->Bodies)
	{
		if (B && B->IsValidBodyInstance())
		{
			B->SetLinearVelocity((B->GetUnrealWorldVelocity() + Going).GetClampedToMaxSize(FallSpeed), false);
			B->SetAngularVelocityInRadians(B->GetUnrealWorldAngularVelocityInRadians().GetClampedToMaxSize(FMath::DegreesToRadians(FallSpin)), false);
		}
	}
	for (FConstraintInstance* C : Mesh->Constraints)
	{
		if (C)
		{
			C->SetAngularDriveMode(EAngularDriveMode::SLERP);
			C->SetOrientationDriveSLERP(true);
			C->SetAngularVelocityDriveSLERP(true);
		}
	}
	Mesh->bUpdateJointsFromAnimation = true;
	LieStill(0.f);
	if (bBlow)
	{
		const FName Bone = Mesh->FindClosestBone(BlowAt, nullptr, 0.f, true);
		Mesh->AddImpulseAtLocation(BlowWay * 1500.0 * BlowHard, BlowAt, Bone);
	}
}

void UWowLookComponent::LieStill(float DeltaTime)
{
	// The muscles go: the legs first, that they may give under him, the back and the arms after. Then
	// what is left of the fall is damped away.
	USkeletalMeshComponent* Mesh = Soldier()->GetMesh();
	const float Holds = bHeadShot ? HeadHoldTime : HoldTime, Was = LimpFor;
	LimpFor += DeltaTime;
	if (Was < Holds)
	{
		const float Left = FMath::Square(1.f - FMath::Clamp(LimpFor / Holds, 0.f, 1.f));
		for (FConstraintInstance* C : Mesh->Constraints)
		{
			if (C)
			{
				const FString Joint = C->JointName.ToString();
				const bool bLeg = Joint.Contains(TEXT("Thigh")) || Joint.Contains(TEXT("Calf"));
				C->SetAngularDriveParams((bLeg ? 130.f : 380.f) * Left, 5.f + (bLeg ? 9.f : 26.f) * Left, 0.f);
			}
		}
		if (LimpFor >= Holds)
		{
			Mesh->bUpdateJointsFromAnimation = false;
		}
	}
	if (LimpFor > RestFrom && Was < RestBy)
	{
		const float Rest = FMath::Clamp((LimpFor - RestFrom) / (RestBy - RestFrom), 0.f, 1.f);
		for (FBodyInstance* B : Mesh->Bodies)
		{
			if (B && B->IsValidBodyInstance())
			{
				B->LinearDamping = FMath::Lerp(0.08f, 1.2f, Rest);
				B->AngularDamping = FMath::Lerp(1.6f, 9.f, Rest);
				B->UpdateDampingProperties();
			}
		}
	}
}

void UWowLookComponent::DropWeapon(const FVector& Push)
{
	const UStaticMesh* Gun = BodyGun ? BodyGun->GetStaticMesh() : nullptr;
	if (!Gun || Dropped || !BodyGun->IsVisible())
	{
		return;
	}
	// The weapons have no shape of their own to fall by: a box round one does it.
	const FBoxSphereBounds Size = Gun->GetBounds();
	const FTransform At = BodyGun->GetComponentTransform();
	Dropped = NewObject<UBoxComponent>(GetOwner());
	Dropped->SetBoxExtent(FVector::Max(Size.BoxExtent * At.GetScale3D() * 0.9, FVector(1.5)), false);
	Dropped->SetWorldTransform(FTransform(At.GetRotation(), At.TransformPosition(Size.Origin)));
	Dropped->SetCollisionProfileName(TEXT("Ragdoll"));
	Dropped->SetCollisionResponseToAllChannels(ECR_Ignore);
	Dropped->SetCollisionResponseToChannel(ECC_WorldStatic, ECR_Block);
	Dropped->SetCanEverAffectNavigation(false);
	Dropped->RegisterComponent();
	BodyGun->AttachToComponent(Dropped, FAttachmentTransformRules::KeepWorldTransform);
	BodyMag->AttachToComponent(Dropped, FAttachmentTransformRules::KeepWorldTransform);
	Dropped->SetSimulatePhysics(true);
	Dropped->SetMassOverrideInKg(NAME_None, 3.6f);
	Dropped->SetAngularDamping(0.3f);
	// (It must not fall asleep standing on its muzzle.)
	Dropped->BodyInstance.SleepFamily = ESleepFamily::Sensitive;
	Dropped->SetPhysicsLinearVelocity(Push + FVector(0.0, 0.0, 40.0));
	Dropped->SetPhysicsAngularVelocityInDegrees(FVector(FMath::FRandRange(-90.0, 90.0), FMath::FRandRange(-90.0, 90.0), FMath::FRandRange(-60.0, 60.0)));
}
