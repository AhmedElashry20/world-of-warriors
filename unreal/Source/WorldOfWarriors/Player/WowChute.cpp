#include "Player/WowChute.h"

#include "Animation/AnimSequence.h"
#include "Audio/WowSoundSet.h"
#include "Camera/CameraComponent.h"
#include "Components/AudioComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookAnim.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowOutfit.h"
#include "Sound/SoundAttenuation.h"
#include "GameFramework/PlayerController.h"
#include "Rules/WowCombat.h"
#include "UI/WowUiSubsystem.h"
#include "World/WowOpSet.h"
#include "World/WowPlane.h"

using namespace Wow::Drop;

namespace
{
	// Where the parachute hangs from the body (cm over the capsule's middle: over the shoulders).
	const FVector Risers(-6.0, 0.0, 62.0);
	constexpr float OpenTime = 1.9f;       // seconds from the bag to a flying canopy
	constexpr float ShowExit = 1.6f;       // seconds the leap is watched from close by
	constexpr float RollTimeDown = 0.95f;  // the roll on landing
	constexpr float RollFrom = 2.3f;       // metres a second across that ask for one
	constexpr float LieFor = 14.f;         // seconds the canopy lies on the ground, the last fading
	constexpr float CanopyBank = 0.24f;    // radians at a full turn
	constexpr float CanopyFlare = 0.35f;
	const TCHAR* const Backs[] = {TEXT("CC_Base_Spine02"), TEXT("spine_04"), TEXT("spine_03"), TEXT("Spine2"), TEXT("spine_02")};

	float Soft(float A, float B, float X)
	{
		return FMath::SmoothStep(A, B, X);
	}

	float Lead(float From, float To, float Rate, float DeltaTime)
	{
		return From + (To - From) * (1.f - FMath::Exp(-Rate * DeltaTime));
	}

	// How the canopy fills: (across, along, up), of its own size.
	FVector Filling(float T)
	{
		// The bag streams out on its lines; the cells take air from the middle; it shoots a little
		// past its width and settles.
		const float Stream = Soft(0.f, 0.32f, T);
		const float Fill = Soft(0.30f, 1.25f, T);
		const float Breath = Fill >= 1.f ? 0.07f * FMath::Exp(-(T - 1.25f) * 3.2f) * FMath::Cos((T - 1.25f) * 9.f) : 0.f;
		return FVector(0.22f + 0.78f * Soft(0.3f, 0.9f, T), 0.05f + 0.95f * Fill * Fill + Breath, (0.12f + 0.88f * Stream) * (1.f + 0.06f * (1.f - Fill)));
	}
}

UWowChute::UWowChute()
{
	PrimaryComponentTick.bCanEverTick = true;
	PrimaryComponentTick.TickGroup = TG_PostPhysics;
}

AWowCharacter* UWowChute::Soldier() const
{
	return Cast<AWowCharacter>(GetOwner());
}

bool UWowChute::IsMine() const
{
	const AWowCharacter* S = Soldier();
	return S && S->IsLocallyControlled() && S->IsPlayerControlled();
}

void UWowChute::BeginPlay()
{
	Super::BeginPlay();
	if (GetNetMode() == NM_DedicatedServer)
	{
		SetComponentTickEnabled(false);
		return;
	}
	Set = UWowOpSet::Get();
}

void UWowChute::EndPlay(const EEndPlayReason::Type Reason)
{
	for (UAudioComponent* A : {Wind, Flap})
	{
		if (A)
		{
			A->Stop();
		}
	}
	Super::EndPlay(Reason);
}

UStaticMeshComponent* UWowChute::Piece(const TCHAR* Mesh, USceneComponent* On, bool bShadow)
{
	UStaticMesh* M = Set ? Set->Mesh(Mesh) : nullptr;
	if (!M)
	{
		return nullptr;
	}
	UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(GetOwner());
	C->SetMobility(EComponentMobility::Movable);
	C->SetStaticMesh(M);
	C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	C->SetCanEverAffectNavigation(false);
	C->SetCastShadow(bShadow);
	C->SetupAttachment(On);
	C->RegisterComponent();
	return C;
}

UAudioComponent* UWowChute::Voice(const TCHAR* Name, USceneComponent* On, bool bFlat)
{
	const UWowSoundSet* Sounds = GetDefault<UWowAudioSettings>()->SoundSet.LoadSynchronous();
	USoundBase* Sound = Sounds ? Sounds->Find(FName(Name)) : nullptr;
	if (!Sound)
	{
		return nullptr;
	}
	UAudioComponent* A = NewObject<UAudioComponent>(GetOwner());
	A->bAutoActivate = false;
	A->SetupAttachment(On);
	A->SetSound(Sound);
	A->bAllowSpatialization = !bFlat;
	if (!bFlat)
	{
		A->bOverrideAttenuation = true;
		A->AttenuationOverrides.bAttenuate = true;
		A->AttenuationOverrides.bSpatialize = true;
		A->AttenuationOverrides.DistanceAlgorithm = EAttenuationDistanceModel::NaturalSound;
		A->AttenuationOverrides.AttenuationShapeExtents = FVector(300.f);
		A->AttenuationOverrides.FalloffDistance = 6000.f;
	}
	A->RegisterComponent();
	return A;
}

void UWowChute::Say(const TCHAR* Name, const FVector& At, float Volume, float Pitch, float Reach) const
{
	const UWowSoundSet* Sounds = GetDefault<UWowAudioSettings>()->SoundSet.LoadSynchronous();
	USoundBase* Sound = Sounds ? Sounds->Find(FName(Name)) : nullptr;
	if (!Sound)
	{
		return;
	}
	if (UAudioComponent* A = UGameplayStatics::SpawnSoundAtLocation(this, Sound, At, FRotator::ZeroRotator, Volume, Pitch, 0.f, nullptr, nullptr, true))
	{
		FSoundAttenuationSettings Far;
		Far.bAttenuate = true;
		Far.bSpatialize = true;
		Far.DistanceAlgorithm = EAttenuationDistanceModel::NaturalSound;
		Far.AttenuationShapeExtents = FVector(400.f);
		Far.FalloffDistance = Reach;
		A->AdjustAttenuation(Far);
	}
}

// ---- What happens --------------------------------------------------------------------------

void UWowChute::Enter(Phase Was, Phase Now)
{
	AWowCharacter* S = Soldier();
	Since = 0.f;
	if (Now == Phase::Chute)
	{
		// The snatch: the body is stopped by the shoulders, and swings under the canopy.
		Jolt = 1.f;
		SwingRate = 2.4f;
		Lying = -1.f;
		Say(TEXT("chute_open"), S->GetActorLocation() + FVector(0.0, 0.0, 400.0), 1.f, FMath::FRandRange(0.95f, 1.05f), 16000.f);
	}
	if (Now == Phase::Ground && Was != Phase::Plane)
	{
		Dropped = 0.f;
		TouchDown = static_cast<float>(Gliding);
		bRolled = TouchDown > RollFrom && S->IsAlive();
		if (!Puff)
		{
			Puff = Piece(TEXT("cloud"), S->GetRootComponent(), false);
		}
		if (Puff)
		{
			// The dust the boots throw up.
			Puff->SetUsingAbsoluteLocation(true);
			Puff->SetUsingAbsoluteRotation(true);
			Puff->SetWorldLocation(S->GetActorLocation() - FVector(0.0, 0.0, S->GetSimpleCollisionHalfHeight() - 14.0));
			Puff->SetCustomPrimitiveDataVector4(4, FVector4(FMath::FRandRange(0.f, 60.f), FMath::FRandRange(0.f, 60.f), 5.0, 0.0));
		}
		if (Was == Phase::Chute && Canopy)
		{
			Lying = 0.f;
			LeftAt = Canopy->GetComponentTransform();
			Canopy->SetUsingAbsoluteLocation(true);
			Canopy->SetUsingAbsoluteRotation(true);
			Canopy->SetWorldLocationAndRotation(LeftAt.GetLocation(), LeftAt.GetRotation());
		}
	}
}

void UWowChute::TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction)
{
	Super::TickComponent(DeltaTime, TickType, TickFunction);
	AWowCharacter* S = Soldier();
	const UWowMovementComponent* Move = S ? Cast<UWowMovementComponent>(S->GetCharacterMovement()) : nullptr;
	if (!Move)
	{
		return;
	}
	const Phase Now = S->DropPhase();
	if (Now != PhaseWas)
	{
		Enter(PhaseWas, Now);
		PhaseWas = Now;
	}
	Since += DeltaTime;
	Dropped += DeltaTime;
	const bool bAir = Now == Phase::FreeFall || Now == Phase::Chute;
	if (bAir)
	{
		Falling = -S->GetVelocity().Z / 100.0;
		Gliding = S->GetVelocity().Size2D() / 100.0;
		Over = Move->HeightOverGround();
	}
	StepBody(DeltaTime);
	StepCanopy(DeltaTime);
	StepPack();
	StepAir(DeltaTime);
	if (Puff)
	{
		constexpr float Lives = 2.2f;
		Puff->SetVisibility(Dropped < Lives);
		if (Dropped < Lives)
		{
			const float Size = 0.45f + 1.25f * (1.f - FMath::Exp(-2.6f * Dropped));
			Puff->SetWorldScale3D(FVector(Size, Size, Size * 0.42f));
			Puff->SetCustomPrimitiveDataVector4(0, FVector4(0.86, 0.66, 0.45, 0.62f * Soft(0.f, 0.12f, Dropped) * (1.f - Soft(0.3f, Lives, Dropped))));
		}
	}
	StepSounds(DeltaTime);
}

void UWowChute::StepBody(float DeltaTime)
{
	AWowCharacter* S = Soldier();
	const FVector Feet(0.0, 0.0, -S->GetSimpleCollisionHalfHeight());
	const FVector Going = S->GetActorRotation().UnrotateVector(S->GetVelocity()) / 100.0;
	const float Yaw = static_cast<float>(S->GetActorRotation().Yaw);
	const float TurnRate = DeltaTime > 0.f ? FMath::FindDeltaAngleDegrees(YawWas, Yaw) / DeltaTime : 0.f;
	YawWas = Yaw;
	Moved = FVector::ZeroVector;
	FQuat Want = FQuat::Identity;
	switch (PhaseWas)
	{
	case Phase::Plane:
	{
		const AWowPlane* Plane = AWowPlane::In(GetWorld());
		if (!Plane)
		{
			break;
		}
		// The feet flat on the hold's floor however it banks; a sitter faces across it, on the seat.
		const Wow::Vec3 At = Plane->ToHold(S->GetActorLocation() + Feet);
		const bool bStill = S->GetVelocity().Size2D() < 25.0;
		const int32 Seat = Wow::Drop::Hold::SeatNear(At);
		const bool bSits = bStill && Seat >= 0 && Plane->Seconds() < -DoorLead + 0.6;
		Sitting = Lead(Sitting, bSits ? 1.f : 0.f, 5.f, DeltaTime);
		FQuat Floor = S->GetActorQuat().Inverse() * Plane->GetActorQuat() * FQuat(FRotator(0.0, Yaw - Plane->GetActorRotation().Yaw, 0.0));
		if (Sitting > 0.01f)
		{
			const double Inward = Plane->GetActorRotation().Yaw + (At.X > 0.0 ? -90.0 : 90.0);
			const FQuat Across = S->GetActorQuat().Inverse() * Plane->GetActorQuat() * FQuat(FRotator(0.0, FMath::FindDeltaAngleDegrees(Plane->GetActorRotation().Yaw, Inward), 0.0));
			Floor = FQuat::Slerp(Floor, Across, Sitting);
			// Onto the middle of the seat, whichever step short of it the walk stopped.
			const Wow::Vec3 Place = Seat >= 0 ? Wow::Drop::Hold::Seat(Seat) : At;
			Moved = S->GetActorQuat().UnrotateVector(Plane->FromHold(Place) - Plane->FromHold(At)) * Sitting;
		}
		Turned = Floor;
		About = Feet;
		return;
	}
	case Phase::FreeFall:
	{
		// How it dives shows in how it falls (the rules' speeds), so every machine sees the same.
		const float Dive = static_cast<float>(FMath::Clamp((Falling - FallSlow) / (FallFast - FallSlow), 0.0, 1.0));
		Steep = Lead(Steep, Dive, 4.f, DeltaTime);
		Steer = Lead(Steer, FMath::Clamp(static_cast<float>(Going.Y) / 14.f + TurnRate / 160.f, -1.f, 1.f), 4.f, DeltaTime);
		// Tipped off the ramp onto its belly, then flat to the wind, or head down and arms back.
		const float Tip = Soft(0.05f, 0.95f, Since);
		const float Ahead = FMath::Clamp(static_cast<float>(Going.X) / 24.f, -0.6f, 1.f);
		const float Lie = FMath::Lerp(-78.f - 8.f * Ahead, -138.f, Steep) + 3.f * FMath::Sin(Since * 2.3f);
		Want = FQuat(FRotator(FMath::Lerp(8.f, Lie, Tip), 0.f, 0.f));
		Want = FQuat(FRotator(0.f, 0.f, (26.f * Steer + 3.f * FMath::Sin(Since * 1.7f + 1.f)) * Tip)) * Want;
		About = FVector(0.0, 0.0, 6.0);
		Turned = FQuat::Slerp(Turned, Want, 1.f - FMath::Exp(-9.f * DeltaTime));
		return;
	}
	case Phase::Chute:
	{
		Steep = Lead(Steep, 0.f, 6.f, DeltaTime);
		FlareSeen = Lead(FlareSeen, static_cast<float>(Flare(Over)), 8.f, DeltaTime);
		Steer = Lead(Steer, FMath::Clamp(static_cast<float>(Going.Y / ChuteSpeed) + TurnRate / 70.f, -1.f, 1.f), 5.f, DeltaTime);
		// The legs thrown forward by the snatch, then a pendulum that dies away; out with each turn.
		SwingRate += (-Swing * 7.5f - SwingRate * 0.85f) * DeltaTime;
		Swing += SwingRate * DeltaTime;
		const float Drift = static_cast<float>(Going.X) * 1.1f;
		Want = FQuat(FRotator(FMath::RadiansToDegrees(Swing) * 0.9f + 4.f + 9.f * FlareSeen - Drift * 0.4f, 0.f, 13.f * Steer + 1.6f * FMath::Sin(Since * 1.3f)));
		About = Risers;
		Turned = FQuat::Slerp(Turned, Want, 1.f - FMath::Exp(-(Since < 0.6f ? 7.f : 10.f) * DeltaTime));
		return;
	}
	default:
		break;
	}
	Sitting = 0.f;
	Steep = 0.f;
	FlareSeen = Lead(FlareSeen, 0.f, 3.f, DeltaTime);
	if (bRolled && Dropped < RollTimeDown)
	{
		// Over the shoulder and up again, turning about the hips, low.
		const float T = Dropped / RollTimeDown;
		Turned = FQuat(FRotator(-360.f * Soft(0.04f, 0.9f, T), 0.f, 0.f));
		About = Feet + FVector(0.0, 0.0, 52.0);
		Moved = FVector(0.0, 0.0, -18.0 * FMath::Sin(PI * FMath::Clamp(T, 0.f, 1.f)));
		return;
	}
	About = Feet;
	Turned = FQuat::Slerp(Turned, FQuat::Identity, 1.f - FMath::Exp(-14.f * DeltaTime));
	if (Dropped > 1.5f)
	{
		Turned = FQuat::Identity;
	}
}

bool UWowChute::Pose(TMap<const UAnimSequence*, float>& To) const
{
	const AWowCharacter* S = Soldier();
	if (!Set || !S)
	{
		return false;
	}
	bool bAny = false;
	const auto Add = [this, &To, &bAny](const TCHAR* Name, float W)
	{
		const UAnimSequence* C = W > 0.001f ? Set->Clip(Name) : nullptr;
		if (C)
		{
			To.FindOrAdd(C) += W;
			bAny = true;
		}
	};
	if (IsTelling())
	{
		Add(*Telling.ToString(), 1.f);
		return bAny;
	}
	switch (PhaseWas)
	{
	case Phase::Plane:
	{
		if (S->GetVelocity().Size2D() >= 25.0)
		{
			return false;
		}
		const AWowPlane* Plane = AWowPlane::In(GetWorld());
		if (!Plane || Plane->Leg() == AWowPlane::ELeg::Board)
		{
			Add(TEXT("plane_sit"), Sitting);
			Add(TEXT("plane_wait"), 1.f - Sitting);
			return bAny;
		}
		Add(TEXT("plane_sit"), Sitting);
		Add(TEXT("plane_stand"), 1.f - Sitting);
		return bAny;
	}
	case Phase::FreeFall:
	{
		const float Leap = 1.f - Soft(0.25f, 0.8f, Since);
		Add(TEXT("fall_exit"), Leap);
		Add(TEXT("fall_free"), (1.f - Leap) * (1.f - Steep));
		Add(TEXT("fall_dive"), (1.f - Leap) * Steep);
		return bAny;
	}
	case Phase::Chute:
	{
		const float Snatch = 1.f - Soft(0.35f, 1.3f, Since);
		const float Turn = FMath::Abs(Steer) * (1.f - Snatch) * (1.f - FlareSeen);
		Add(TEXT("chute_open"), Snatch);
		Add(TEXT("chute_flare"), FlareSeen * (1.f - Snatch));
		Add(Steer < 0.f ? TEXT("chute_left") : TEXT("chute_right"), Turn);
		Add(TEXT("chute_hang"), FMath::Max(0.f, (1.f - Snatch) * (1.f - FlareSeen) - Turn));
		return bAny;
	}
	default:
		if (bRolled && Dropped < RollTimeDown * 0.92f)
		{
			Add(TEXT("land_roll"), 1.f);
			return bAny;
		}
		if (!bRolled && Dropped < 0.45f)
		{
			Add(TEXT("land_step"), 1.f);
			return bAny;
		}
		return false;
	}
}

void UWowChute::Finish(FWowPlay& Play) const
{
	const AWowCharacter* S = Soldier();
	if (!Set || !S)
	{
		return;
	}
	const bool bAir = PhaseWas != Phase::Ground;
	if (bAir || Dropped < 1.5f)
	{
		// From the capsule's space (where it is thought of) into the mesh's.
		const FTransform Mesh = S->GetMesh()->GetRelativeTransform();
		const FTransform W = FTransform(-About) * FTransform(Turned, About + Moved);
		Play.Whole = Mesh * W * Mesh.Inverse();
		Play.AimBy = bAir ? 0.f : Play.AimBy;
	}
	if (PhaseWas == Phase::Plane && S->GetVelocity().Size2D() >= 25.0)
	{
		// Nothing in the hands: they swing with the steps.
		const UWowMovementComponent* Move = Cast<UWowMovementComponent>(S->GetCharacterMovement());
		const UAnimSequence* Arms = Set->Clip(Move && Move->IsRunningOut() ? TEXT("free_run") : TEXT("free_walk"));
		if (Arms)
		{
			float Share = 0.f;
			float Most = 0.f;
			for (const FWowClip& C : Play.Clips)
			{
				if (C.Clip && C.Weight > Most)
				{
					Most = C.Weight;
					Share = C.Time / FMath::Max(0.01f, C.Clip->GetPlayLength());
				}
			}
			Play.Over = {Arms, Share * Arms->GetPlayLength(), 1.f};
		}
	}
}

// ---- The parachute -------------------------------------------------------------------------

void UWowChute::StepPack()
{
	AWowCharacter* S = Soldier();
	USkeletalMeshComponent* Body = S->GetMesh();
	const bool bWorn = S->IsAlive() && (PhaseWas != Phase::Ground || Dropped < 2.5f);
	if (!bWorn)
	{
		if (Pack)
		{
			Pack->SetVisibility(false);
		}
		return;
	}
	if (!Pack)
	{
		const USkeletalMesh* M = Body ? Body->GetSkeletalMeshAsset() : nullptr;
		if (!M)
		{
			return;
		}
		// On whichever bone of the back this body has, at its own place there in the body's rest pose.
		const FReferenceSkeleton& Bones = M->GetRefSkeleton();
		for (const TCHAR* Name : Backs)
		{
			const int32 I = Bones.FindBoneIndex(FName(Name));
			if (I == INDEX_NONE)
			{
				continue;
			}
			FTransform Rest = Bones.GetRefBonePose()[I];
			for (int32 P = Bones.GetParentIndex(I); P != INDEX_NONE; P = Bones.GetParentIndex(P))
			{
				Rest = Rest * Bones.GetRefBonePose()[P];
			}
			Pack = Piece(TEXT("pack"), Body);
			if (Pack)
			{
				Pack->AttachToComponent(Body, FAttachmentTransformRules::KeepRelativeTransform, FName(Name));
				// The way this body faces at rest, from its boots (the pack's own is along X).
				const auto Where = [&Bones](std::initializer_list<const TCHAR*> Names)
				{
					FVector At = FVector::ZeroVector;
					for (const TCHAR* N : Names)
					{
						int32 B = Bones.FindBoneIndex(FName(N));
						FTransform T = FTransform::Identity;
						for (; B != INDEX_NONE; B = Bones.GetParentIndex(B))
						{
							T = T * Bones.GetRefBonePose()[B];
						}
						At += T.GetLocation();
					}
					return At;
				};
				const FVector Boots = Where({TEXT("CC_Base_L_ToeBase"), TEXT("CC_Base_R_ToeBase"), TEXT("ball_l"), TEXT("ball_r")})
					- Where({TEXT("CC_Base_L_Foot"), TEXT("CC_Base_R_Foot"), TEXT("foot_l"), TEXT("foot_r")});
				const double Faces = FMath::GridSnap(static_cast<double>(Boots.Rotation().Yaw), 90.0);
				const FTransform On(FRotator(0.0, Faces, 0.0), FVector::ZeroVector);
				Pack->SetRelativeTransform(On.GetRelativeTransform(Rest));
			}
			break;
		}
	}
	if (Pack)
	{
		Pack->SetVisibility(Body->IsVisible());
	}
}

void UWowChute::StepCanopy(float DeltaTime)
{
	AWowCharacter* S = Soldier();
	if (PhaseWas != Phase::Chute)
	{
		if (Lines)
		{
			Lines->SetVisibility(false);
		}
		Shroud(DeltaTime);
		return;
	}
	if (!Canopy)
	{
		Canopy = Piece(TEXT("canopy"), S->GetRootComponent());
		Lines = Piece(TEXT("lines"), S->GetRootComponent());
		Cloth = Canopy ? Canopy->CreateDynamicMaterialInstance(0) : nullptr;
		WowOutfit::Chute(Cloth, WowOutfit::ChoiceOf(WowOutfit::Of(S->GetPlayerState<AWowPlayerState>()), "chute"));
	}
	if (!Canopy)
	{
		return;
	}
	// Each step along with the body, over the shoulders: pitched back through the flare and by the
	// snatch, banked into a turn.
	const FVector Open = Filling(Since * 1.9f / OpenTime);
	const float Surge = (1.f - Soft(0.f, 1.6f, Since)) * 0.35f;
	const FRotator Lie(FMath::RadiansToDegrees(CanopyFlare * FlareSeen + Surge + 0.35f * Swing), 0.f, FMath::RadiansToDegrees(CanopyBank) * Steer);
	for (UStaticMeshComponent* C : {Canopy, Lines})
	{
		if (!C)
		{
			continue;
		}
		C->SetUsingAbsoluteLocation(false);
		C->SetUsingAbsoluteRotation(false);
		C->SetVisibility(true);
		C->SetRelativeTransform(FTransform(Lie, Risers, Open));
	}
	if (Cloth)
	{
		const float Loose = 1.f - Soft(0.7f, 1.7f, Since);
		Cloth->SetScalarParameterValue(TEXT("Flutter"), 0.35f + 2.6f * Loose + 0.5f * FlareSeen);
		// The brakes: the tail pulled down on the side it turns to, both sides for the flare.
		Cloth->SetScalarParameterValue(TEXT("BrakeL"), FMath::Clamp(FMath::Max(-Steer, FlareSeen), 0.f, 1.f));
		Cloth->SetScalarParameterValue(TEXT("BrakeR"), FMath::Clamp(FMath::Max(Steer, FlareSeen), 0.f, 1.f));
		Cloth->SetScalarParameterValue(TEXT("Crumple"), 0.f);
		Cloth->SetScalarParameterValue(TEXT("Seen"), 1.f);
	}
}

void UWowChute::Shroud(float DeltaTime)
{
	if (!Canopy)
	{
		return;
	}
	if (Lying < 0.f)
	{
		Canopy->SetVisibility(false);
		return;
	}
	Lying += DeltaTime;
	if (Lying > LieFor)
	{
		Lying = -1.f;
		Canopy->SetVisibility(false);
		return;
	}
	// The air goes out of it: it sinks behind whoever hung under it, folding down on itself (the cloth's own
	// bending lays it on the ground: WowOp.ush), lies there, then is gone.
	const float Down = Soft(0.f, 2.3f, Lying);
	const FRotator Was = LeftAt.Rotator();
	const FVector Along = FRotator(0.0, Was.Yaw, 0.0).Vector();
	const FVector Aside = FRotator(0.0, Was.Yaw + 90.0, 0.0).Vector();
	const double Foot = Risers.Z + Soldier()->GetSimpleCollisionHalfHeight();
	const FVector Spot = LeftAt.GetLocation() - Along * 400.0 + Aside * 60.0;
	if (Lying - DeltaTime <= 0.f)
	{
		// (The ground where it will lie, and how it slopes.)
		FHitResult Hit;
		LieOn = FTransform(FRotator(0.0, Was.Yaw, 0.0), Spot - FVector(0.0, 0.0, Foot));
		if (GetWorld()->LineTraceSingleByObjectType(Hit, Spot + FVector(0.0, 0.0, 60.0), Spot - FVector(0.0, 0.0, Foot + 400.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)) && Hit.ImpactNormal.Z > 0.75)
		{
			LieOn = FTransform(FRotationMatrix::MakeFromZX(Hit.ImpactNormal, Along).ToQuat(), Hit.ImpactPoint);
		}
	}
	const float Fall = Down * Down;
	const FQuat Hung(FRotator(FMath::Lerp(static_cast<float>(Was.Pitch), 24.f, FMath::Min(1.f, 3.f * Down)), Was.Yaw, Was.Roll));
	Canopy->SetWorldTransform(FTransform(FQuat::Slerp(Hung, LieOn.GetRotation(), Fall), FMath::Lerp(LeftAt.GetLocation(), LieOn.GetLocation(), Soft(0.f, 1.f, Down))));
	Canopy->SetVisibility(true);
	if (Cloth)
	{
		Cloth->SetScalarParameterValue(TEXT("Flutter"), FMath::Lerp(2.4f, 0.12f, Down));
		Cloth->SetScalarParameterValue(TEXT("Crumple"), Down);
		Cloth->SetScalarParameterValue(TEXT("BrakeL"), 0.f);
		Cloth->SetScalarParameterValue(TEXT("BrakeR"), 0.f);
		Cloth->SetScalarParameterValue(TEXT("Seen"), 1.f - Soft(LieFor - 1.8f, LieFor, Lying));
	}
}

// ---- The air going past, and its sound -------------------------------------------------------

void UWowChute::StepAir(float DeltaTime)
{
	const AWowCharacter* S = Soldier();
	const float Rush = PhaseWas == Phase::FreeFall ? Soft(7.f, 28.f, static_cast<float>(S->GetVelocity().Size() / 100.0)) : 0.f;
	if (!IsMine() || (Rush <= 0.f && !Streaks))
	{
		return;
	}
	if (!Streaks)
	{
		Streaks = Piece(TEXT("streaks"), S->GetRootComponent(), false);
		if (!Streaks)
		{
			return;
		}
		Streaks->SetUsingAbsoluteLocation(true);
		Streaks->SetUsingAbsoluteRotation(true);
		StreakLook = Streaks->CreateDynamicMaterialInstance(0);
	}
	Pull = Lead(Pull, Rush, 3.f, DeltaTime);
	Streaks->SetVisibility(Pull > 0.02f);
	if (S->GetCamera())
	{
		Streaks->SetWorldLocationAndRotation(S->GetCamera()->GetComponentLocation(), FRotationMatrix::MakeFromZ(S->GetVelocity().GetSafeNormal() + FVector(0.0, 0.0, -0.001)).ToQuat());
	}
	if (StreakLook)
	{
		StreakLook->SetScalarParameterValue(TEXT("Strength"), Pull);
	}
}

void UWowChute::StepSounds(float DeltaTime)
{
	const AWowCharacter* S = Soldier();
	const bool bFalling = PhaseWas == Phase::FreeFall;
	const bool bHanging = PhaseWas == Phase::Chute;
	if (IsMine() && (bFalling || bHanging) && !Wind)
	{
		Wind = Voice(TEXT("sky_wind"), S->GetRootComponent(), true);
		if (Wind)
		{
			Wind->Play();
		}
	}
	if (Wind)
	{
		// From a breath under the canopy to a roar diving (the test bed's mix: -16 to -3 dB falling,
		// 0.88 to 1.18 of its pitch, -22 dB hanging).
		const float K = static_cast<float>(FMath::Clamp((Falling - 10.0) / 20.0, 0.0, 1.0));
		const float Db = bFalling ? FMath::Lerp(-14.f, -1.f, K) : (bHanging ? -20.f : -80.f);
		const float Want = Db <= -79.f ? 0.f : FMath::Pow(10.f, Db / 20.f);
		Wind->SetVolumeMultiplier(FMath::Max(0.0001f, Lead(Wind->VolumeMultiplier, Want, 4.f, DeltaTime)));
		Wind->SetPitchMultiplier(bFalling ? FMath::Lerp(0.88f, 1.18f, K) : 0.85f);
		if (!bFalling && !bHanging && Wind->VolumeMultiplier < 0.002f)
		{
			Wind->Stop();
			Wind = nullptr;
		}
	}
	if (bHanging && !Flap && Canopy)
	{
		Flap = Voice(TEXT("chute_flap"), Canopy, false);
		if (Flap)
		{
			Flap->SetRelativeLocation(FVector(0.0, 0.0, 550.0));
			Flap->Play();
		}
	}
	if (Flap)
	{
		if (bHanging)
		{
			const float Hard = FMath::Max(1.f - Soft(0.6f, 2.2f, Since), static_cast<float>(FMath::Clamp((Falling - 2.4) / 4.6, 0.0, 1.0)));
			Flap->SetVolumeMultiplier(FMath::Pow(10.f, FMath::Lerp(-12.f, -4.f, Hard) / 20.f));
			Flap->SetPitchMultiplier(0.94f + 0.16f * Hard);
		}
		else
		{
			Flap->Stop();
			Flap = nullptr;
		}
	}
}

FText UWowChute::Hint() const
{
	const AWowCharacter* S = Soldier();
	const auto Said = [](const TCHAR* Key) { return FText::FromStringTable(TEXT("WowStrings"), Key); };
	FFormatNamedArguments Args;
	Args.Add(TEXT("key"), UWowUiSubsystem::KeyName(S->GetController<APlayerController>(), Wow::Input::Use));
	switch (PhaseWas)
	{
	case Phase::Plane:
	{
		const AWowPlane* Plane = AWowPlane::In(GetWorld());
		if (!Plane)
		{
			break;
		}
		if (Plane->Leg() == AWowPlane::ELeg::Board)
		{
			const bool bIn = Plane->ToHold(S->GetActorLocation()).Z < Wow::Drop::Hold::Hinge - 0.4;
			return bIn ? Said(TEXT("op.wait")) : FText::Format(Said(Plane->IsTold() ? TEXT("op.board") : TEXT("op.listen")), Args);
		}
		const double T = Plane->Seconds();
		return T > -DoorLead - 2.0 && T < 0.0 ? Said(TEXT("op.stand_by")) : FText::GetEmpty();
	}
	case Phase::FreeFall:
		return Over > ChuteEarliest ? Said(TEXT("op.fall")) : FText::GetEmpty();
	case Phase::Chute:
		return Over < 25.0 ? Said(TEXT("op.flare")) : (Since < 8.f ? Said(TEXT("op.steer")) : FText::GetEmpty());
	default:
		break;
	}
	return FText::GetEmpty();
}

// ---- The view ------------------------------------------------------------------------------

void UWowChute::View(UCameraComponent* Camera, float DeltaTime)
{
	AWowCharacter* S = Soldier();
	EyeAt = Camera->GetComponentLocation();
	const bool bDrop = PhaseWas != Phase::Ground || S->DropPhase() != Phase::Ground;
	const bool bShown = Set && S->GetMesh() && S->GetMesh()->GetSkeletalMeshAsset() && S->IsAlive();
	// (Straight out as it begins; back into the eye over most of a second once it stands.)
	const float To = bShown && (bDrop || Dropped < (bRolled ? 1.05f : 0.45f)) ? 1.f : 0.f;
	Outside = To > Outside ? 1.f : FMath::FInterpConstantTo(Outside, To, DeltaTime, 1.7f);
	// In the hold the eye stays half set for the light outside: a dim hold is dim.
	const AWowPlane* Hull = PhaseWas == Phase::Plane ? AWowPlane::In(GetWorld()) : nullptr;
	// (More so with the ramp down: the land below is what one looks at, and those by the ramp stand dark
	// against it.)
	const float OpenTo = Hull && Hull->Leg() == AWowPlane::ELeg::Fly ? static_cast<float>(FMath::Clamp(1.0 - Hull->Hold().Ramp / Wow::Drop::Hold::RampShut, 0.0, 1.0)) : 0.f;
	const float Dim = Hull && Hull->ToHold(Camera->GetComponentLocation()).Z < Wow::Drop::Hold::Hinge + 0.6 ? 1.f + 0.75f * OpenTo : 0.f;
	Dimmed = Lead(Dimmed, Dim, 2.5f, DeltaTime);
	Camera->PostProcessSettings.bOverride_AutoExposureBias = Dimmed > 0.01f;
	Camera->PostProcessSettings.AutoExposureBias = -1.15f * Dimmed;
	if (Outside <= 0.f)
	{
		return;
	}
	const AWowPlane* Plane = PhaseWas == Phase::Plane ? AWowPlane::In(GetWorld()) : nullptr;
	FRotator Look = Camera->GetComponentRotation();
	float WantBack = 200.f, WantRise = 8.f, WantSide = 42.f, WantWide = 84.f, Rate = 3.f;
	FVector Pivot = S->GetActorLocation() + FVector(0.0, 0.0, 62.0);
	if (Plane && Sitting > 0.01f)
	{
		// Seated, one looks about from the aisle: past the knees of the row, not through its heads.
		Wow::Vec3 Mid = Plane->ToHold(Pivot);
		Mid.X *= 1.0 - 0.92 * Sitting;
		Mid.Y -= 0.12 * Sitting;
		Pivot = Plane->FromHold(Mid);
	}
	const float Speed = static_cast<float>(S->GetVelocity().Size() / 100.0);
	float Shake = 0.f;
	switch (PhaseWas)
	{
	case Phase::Plane:
		Shake = Plane && Plane->Leg() != AWowPlane::ELeg::Board ? 0.22f : 0.04f;
		if (Plane && Plane->Leg() == AWowPlane::ELeg::Board)
		{
			WantBack = 290.f;
			WantRise = 22.f;
		}
		else if (Sitting > 0.5f)
		{
			WantBack = 125.f;
			WantRise = 6.f;
			WantSide = 0.f;
		}
		break;
	case Phase::FreeFall:
	{
		// Close as it leaps, then out to see the ground come up; wider the faster it falls.
		const float Out = Soft(0.f, ShowExit, Since);
		WantBack = FMath::Lerp(230.f, 330.f, Out) + 70.f * Steep;
		WantRise = FMath::Lerp(20.f, 62.f, Out);
		WantSide = FMath::Lerp(40.f, 0.f, Out);
		WantWide = FMath::Lerp(86.f, 100.f, Soft(10.f, 31.f, Speed));
		Shake = 0.25f + 0.75f * Soft(12.f, 31.f, Speed);
		Pivot = S->GetActorLocation() + FVector(0.0, 0.0, 10.0);
		Rate = 2.4f;
		break;
	}
	case Phase::Chute:
		WantBack = FMath::Lerp(860.f, 430.f, FlareSeen);
		WantRise = FMath::Lerp(190.f, 70.f, FlareSeen);
		WantSide = 0.f;
		WantWide = 90.f;
		Shake = 0.12f + 0.9f * (1.f - Soft(0.f, 1.f, Since));
		Pivot = S->GetActorLocation() + FVector(0.0, 0.0, 60.0);
		Rate = Since < 1.4f ? 3.2f : 2.2f;
		break;
	default:
		WantBack = 260.f;
		WantRise = 20.f;
		WantSide = 25.f;
		Rate = 4.f;
		break;
	}
	if (Since > 90.f)
	{
		Rate = 100.f;
	}
	Back = Lead(Back, WantBack, Rate, DeltaTime);
	Rise = Lead(Rise, WantRise, Rate, DeltaTime);
	Side = Lead(Side, WantSide, Rate, DeltaTime);
	Wide = Lead(Wide, WantWide, Rate, DeltaTime);
	Jolt = Lead(Jolt, 0.f, 3.4f, DeltaTime);
	FQuat View = FQuat(Look);
	if (Plane)
	{
		// In the hold the hold is still and the world outside tips.
		const FRotator Lies = Plane->GetActorRotation();
		View = Plane->GetActorQuat() * FQuat(FRotator(0.0, -Lies.Yaw, 0.0)) * View;
	}
	const double T = GetWorld()->GetTimeSeconds();
	const FRotator Shaken(Shake * (0.55f * FMath::Sin(T * 23.1) + 0.45f * FMath::Sin(T * 37.7 + 1.0)) * 0.5f - 7.f * Jolt * FMath::Cos(Since * 11.f),
		Shake * 0.35f * FMath::Sin(T * 29.3 + 2.0), Shake * 0.5f * FMath::Sin(T * 19.7 + 0.5) + 2.5f * Jolt * FMath::Sin(Since * 9.f));
	View = View * FQuat(Shaken);
	FVector At = Pivot + View.RotateVector(FVector(-Back, Side, 0.0)) + FVector(0.0, 0.0, Rise);
	if (Plane && Plane->ToHold(Pivot).Z < Wow::Drop::Hold::Hinge + 0.5)
	{
		// Inside the hold's own walls.
		using namespace Wow::Drop::Hold;
		const Wow::Vec3 From = Plane->ToHold(Pivot);
		Wow::Vec3 C = Plane->ToHold(At);
		const Wow::Drop::Hold::State H = Plane->Hold();
		const double BackMost = H.Ramp > 0.1 ? Hinge - 0.25 : Hinge + RampLong - 0.3;
		double K = 1.0;
		const auto Within = [&K](double A, double B, double Low, double High)
		{
			if (B > High && B > A) { K = FMath::Min(K, FMath::Max(0.0, (High - A) / (B - A))); }
			if (B < Low && B < A) { K = FMath::Min(K, FMath::Max(0.0, (A - Low) / (A - B))); }
		};
		Within(From.X, C.X, -(Half - 0.22), Half - 0.22);
		Within(From.Y, C.Y, 0.35, Tall - 0.32);
		Within(From.Z, C.Z, Front + 0.25, H.bApron ? 1e3 : BackMost);
		At = FMath::Lerp(Pivot, At, K);
	}
	else if (Plane && Plane->Leg() == AWowPlane::ELeg::Board)
	{
		// Within the hall's walls, or outside them; through its front only where the door is.
		using namespace Wow::Drop::Hold;
		const Wow::Vec3 From = Plane->ToHold(Pivot);
		const Wow::Vec3 C = Plane->ToHold(At);
		double K = 1.0;
		const auto Stop = [&K](double A, double B, double Edge) { K = B != A ? FMath::Min(K, FMath::Clamp((Edge - A) / (B - A), 0.0, 1.0)) : K; };
		const bool bIn = From.Z > HallFront;
		if ((C.Z > HallFront) != bIn)
		{
			const double Way = (HallFront - From.Z) / (C.Z - From.Z);
			if (FMath::Abs(FMath::Lerp(From.X, C.X, Way)) > DoorHalf - 0.2)
			{
				Stop(From.Z, C.Z, HallFront + (bIn ? 0.2 : -0.25));
			}
		}
		if (bIn || C.Z > HallFront)
		{
			const double Lockers = HallHalf - 0.75;
			if (FMath::Abs(C.X) > Lockers) { Stop(From.X, C.X, C.X > 0.0 ? Lockers : -Lockers); }
			if (C.Z > HallBack - 0.3) { Stop(From.Z, C.Z, HallBack - 0.3); }
			if (C.Y > 1.75) { Stop(From.Y, C.Y, 1.75); }
		}
		if (C.Y < 0.25 - Sill) { Stop(From.Y, C.Y, 0.25 - Sill); }
		At = FMath::Lerp(Pivot, At, K);
	}
	else if (!Plane)
	{
		FHitResult Hit;
		FCollisionQueryParams Params(SCENE_QUERY_STAT(WowDropView), false, S);
		if (GetWorld()->SweepSingleByObjectType(Hit, Pivot, At, FQuat::Identity, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects),
				FCollisionShape::MakeSphere(14.f), Params))
		{
			At = Hit.Location;
		}
	}
	const float K = Soft(0.f, 1.f, Outside);
	Camera->SetWorldLocationAndRotation(FMath::Lerp(EyeAt, At, K), FQuat::Slerp(FQuat(Look), View, K));
	Camera->SetFieldOfView(FMath::Lerp(Camera->FieldOfView, Wide, K));
}
