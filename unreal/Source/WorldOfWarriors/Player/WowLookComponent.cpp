#include "Player/WowLookComponent.h"

#include "Animation/AnimSequence.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "Game/WowGameState.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookAnim.h"
#include "Player/WowLookSet.h"
#include "Player/WowMovementComponent.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Rules/WowCombat.h"

namespace
{
	const FName WeaponBone(TEXT("weapon"));
	const FName MagBone(TEXT("mag"));
	// The body bends from here up for a look up or down and for a reload.
	const FName UpperBody(TEXT("CC_Base_Waist"));
	// The look the aim clips were made at (radians: export_soldier.gd's AIM).
	constexpr float AimedAt = 1.f;
	// A sight's ring is seen only through its window: from this much of the way to the eye on.
	constexpr float RingFrom = 0.45f;
	const TCHAR* const Ways[] = {TEXT("f"), TEXT("b"), TEXT("l"), TEXT("r")};
}

UWowLookComponent::UWowLookComponent()
{
	PrimaryComponentTick.bCanEverTick = true;
}

AWowCharacter* UWowLookComponent::Soldier() const
{
	return Cast<AWowCharacter>(GetOwner());
}

bool UWowLookComponent::IsDressed() const
{
	const AWowCharacter* S = Soldier();
	return S && S->GetMesh() && S->GetMesh()->GetSkeletalMeshAsset();
}

void UWowLookComponent::BeginPlay()
{
	Super::BeginPlay();
	if (GetNetMode() == NM_DedicatedServer)
	{
		SetComponentTickEnabled(false);
		return;
	}
	Dress();
}

void UWowLookComponent::Dress()
{
	AWowCharacter* S = Soldier();
	Set = GetDefault<UWowLookSettings>()->LookSet.LoadSynchronous();
	// A Blueprint's own art stays as it was made.
	if (!Set || !Set->Body || !S || !S->GetMesh() || S->GetMesh()->GetSkeletalMeshAsset())
	{
		return;
	}
	bDressed = true;
	const auto Piece = [S](USkeletalMeshComponent* Holder, const FName& Bone)
	{
		UStaticMeshComponent* G = NewObject<UStaticMeshComponent>(S);
		G->SetupAttachment(Holder, Bone);
		G->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		G->SetCanEverAffectNavigation(false);
		G->RegisterComponent();
		return G;
	};
	// The body: its owner does not see it (the arms are theirs) but does see its shadow.
	USkeletalMeshComponent* Body = S->GetMesh();
	Body->SetSkeletalMesh(Set->Body);
	Body->SetAnimInstanceClass(UWowLookAnim::StaticClass());
	Body->SetOwnerNoSee(true);
	Body->bCastHiddenShadow = true;
	BodyGun = Piece(Body, WeaponBone);
	BodyMag = Piece(Body, MagBone);
	for (UStaticMeshComponent* G : {BodyGun, BodyMag})
	{
		G->SetOwnerNoSee(true);
		G->bCastHiddenShadow = true;
	}
	if (USkeletalMeshComponent* Arms = S->GetArms(); Arms && Set->Arms && !Arms->GetSkeletalMeshAsset())
	{
		Arms->SetSkeletalMesh(Set->Arms);
		Arms->SetAnimInstanceClass(UWowLookAnim::StaticClass());
		// (Its bounds are its rest pose's, behind the eye: never culled for them.)
		Arms->SetBoundsScale(4.f);
		ViewGun = Piece(Arms, WeaponBone);
		ViewMag = Piece(Arms, MagBone);
		for (UStaticMeshComponent* G : {ViewGun, ViewMag})
		{
			G->SetOnlyOwnerSee(true);
			G->SetCastShadow(false);
		}
		if (Set->RingMesh && Set->RingMaterial)
		{
			ViewRing = NewObject<UStaticMeshComponent>(S);
			ViewRing->SetupAttachment(ViewGun);
			ViewRing->SetRelativeRotation(FRotator(0.0, 0.0, 90.0));
			ViewRing->SetCollisionEnabled(ECollisionEnabled::NoCollision);
			ViewRing->SetCanEverAffectNavigation(false);
			ViewRing->SetOnlyOwnerSee(true);
			ViewRing->SetCastShadow(false);
			// (Over the sight's glass, whichever is nearer.)
			ViewRing->SetTranslucentSortPriority(1);
			ViewRing->SetStaticMesh(Set->RingMesh);
			RingLook = ViewRing->CreateDynamicMaterialInstance(0, Set->RingMaterial);
			ViewRing->RegisterComponent();
		}
	}
	HoldWeapon(FName("rifle"));
}

void UWowLookComponent::HoldWeapon(FName NewHold)
{
	Hold = NewHold;
	const auto Of = [this](const TMap<FName, UStaticMesh*>& From) { UStaticMesh* const* M = From.Find(Hold); return M ? *M : nullptr; };
	const FVector* Shift = Set->BodyShifts.Find(Hold);
	BodyGun->SetStaticMesh(Of(Set->Guns));
	BodyGun->SetRelativeLocation(Shift ? *Shift : FVector::ZeroVector);
	// (A shell in the hand is seen only by the player, whose clip carries it.)
	BodyMag->SetStaticMesh(Hold == FName("rifle") ? Of(Set->Mags) : nullptr);
	if (ViewGun)
	{
		ViewGun->SetStaticMesh(Of(Set->Guns));
		ViewMag->SetStaticMesh(Of(Set->Mags));
	}
	if (const FVector4* Ring = ViewRing ? Set->Rings.Find(Hold) : nullptr)
	{
		ViewRing->SetRelativeLocation(FVector(*Ring));
		ViewRing->SetRelativeScale3D(FVector(Ring->W / 100.0));
	}
}

void UWowLookComponent::ShowTeam(int32 Team)
{
	ShownTeam = Team;
	USkeletalMeshComponent* Body = Soldier()->GetMesh();
	for (const TPair<FName, UMaterialInterface*>& Cloth : Set->SecondTeam)
	{
		const int32 I = Body->GetMaterialIndex(Cloth.Key);
		if (I != INDEX_NONE)
		{
			Body->SetMaterial(I, Team == 1 ? Cloth.Value : nullptr);
		}
	}
}

const UAnimSequence* UWowLookComponent::Clip(bool bBody, const TCHAR* Name) const
{
	const TMap<FName, UAnimSequence*>& From = bBody ? Set->BodyClips : Set->ArmsClips;
	UAnimSequence* const* C = From.Find(FName(*FString::Printf(TEXT("%s_%s"), *Hold.ToString(), Name)));
	return C ? *C : nullptr;
}

void UWowLookComponent::Lead(TMap<const UAnimSequence*, float>& Weights, const TMap<const UAnimSequence*, float>& To, float DeltaTime, float Rate) const
{
	const bool bFirst = Weights.IsEmpty();
	const float K = bFirst ? 1.f : 1.f - FMath::Exp(-Rate * DeltaTime);
	for (const TPair<const UAnimSequence*, float>& T : To)
	{
		if (T.Key)
		{
			Weights.FindOrAdd(T.Key, 0.f);
		}
	}
	for (auto It = Weights.CreateIterator(); It; ++It)
	{
		const float* Want = To.Find(It->Key);
		It->Value += ((Want ? *Want : 0.f) - It->Value) * K;
		if (!Want && It->Value < 0.01f)
		{
			It.RemoveCurrent();
		}
	}
}

void UWowLookComponent::TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction)
{
	Super::TickComponent(DeltaTime, TickType, TickFunction);
	AWowCharacter* S = Soldier();
	if (!bDressed || !S)
	{
		return;
	}
	const AWowPlayerState* PS = S->GetPlayerState<AWowPlayerState>();
	if (PS && PS->Team != ShownTeam)
	{
		ShowTeam(PS->Team);
	}
	const bool bHands = S->IsAlive() && !S->HandsBusy();
	if (S->GetArms())
	{
		// (Through a scope only what it shows is seen, if there is one to draw: the HUD's.)
		const bool bScoped = Set->ScopeMaterial && S->GetWeapon() && S->GetWeapon()->IsScoped();
		S->GetArms()->SetVisibility(bHands && !bScoped, true);
	}
	const bool bBodyGun = S->GetMesh()->IsVisible() && (bHands || !S->IsAlive());
	BodyGun->SetVisibility(bBodyGun);
	BodyMag->SetVisibility(bBodyGun);
	if (!S->IsAlive())
	{
		return;  // the ragdoll has the body
	}
	if (const UWowWeaponComponent* W = S->GetWeapon())
	{
		const FName Now = W->HeldHold();
		if (Now != Hold)
		{
			HoldWeapon(Now);
			ReloadFor = -1.f;
		}
		const bool bReloading = W->GetState().bReloading;
		ReloadFor = !bReloading ? -1.f : ReloadFor < 0.f ? 0.f : ReloadFor + DeltaTime;
	}
	ReloadBy = FMath::FInterpConstantTo(ReloadBy, ReloadFor >= 0.f ? 1.f : 0.f, DeltaTime, 6.f);
	Clock += DeltaTime;
	MoveBody(DeltaTime);
	if (S->GetArms() && S->IsLocallyControlled() && S->IsPlayerControlled())
	{
		MoveArms(DeltaTime);
	}
}

namespace
{
	// The reload's clip at the share of the weapon's own time that has gone.
	void LayReload(FWowPlay& Play, const UAnimSequence* Clip, const AWowCharacter& S, float For, float By)
	{
		if (!Clip || By <= 0.f)
		{
			return;
		}
		const Wow::WeaponData* Data = S.GetWeapon() ? S.GetWeapon()->HeldData() : nullptr;
		const float Whole = Data ? FMath::Max(0.2f, static_cast<float>(Data->ReloadTime)) : 2.f;
		const float Share = For < 0.f ? 1.f : FMath::Clamp(For / Whole, 0.f, 1.f);
		Play.Over = {Clip, Share * Clip->GetPlayLength(), FMath::SmoothStep(0.f, 1.f, By)};
	}
}

void UWowLookComponent::MoveBody(float DeltaTime)
{
	AWowCharacter* S = Soldier();
	UWowLookAnim* Anim = Cast<UWowLookAnim>(S->GetMesh()->GetAnimInstance());
	if (!Anim)
	{
		return;
	}
	const FVector Going = S->GetActorRotation().UnrotateVector(S->GetVelocity());
	const float Speed = static_cast<float>(FVector2D(Going).Size()) / 100.f;
	TMap<const UAnimSequence*, float> To;
	const auto Add = [this, &To](const TCHAR* Name, float W)
	{
		if (const UAnimSequence* C = W > 0.f ? Clip(true, Name) : nullptr)
		{
			To.FindOrAdd(C) += W;
		}
	};
	const auto PaceOf = [this](const TCHAR* Name)
	{
		const float* P = Set->Paces.Find(FName(*FString::Printf(TEXT("%s_%s"), *Hold.ToString(), Name)));
		return P ? *P : 1.f;
	};
	const int32 Stance = S->Stance();
	const bool bLying = Stance == Wow::Movement::Prone;
	if (S->GetCharacterMovement()->IsFalling())
	{
		Add(TEXT("air"), 1.f);
	}
	else if (bLying || Stance == Wow::Movement::Crouch)
	{
		const float Moving = FMath::Clamp(Speed / 0.4f, 0.f, 1.f);
		Add(bLying ? TEXT("lie") : TEXT("crouch"), 1.f - Moving);
		Add(bLying ? TEXT("crawl") : TEXT("sneak"), Moving);
	}
	else
	{
		// The way it goes, shared among ahead, back, left and right; and how fast, between the gaits
		// whose own paces are either side (a run and a sprint only go ahead).
		const FVector2D Dir = FVector2D(Going).GetSafeNormal();
		float Way[4] = {FMath::Max(0.f, float(Dir.X)), FMath::Max(0.f, float(-Dir.X)), FMath::Max(0.f, float(-Dir.Y)), FMath::Max(0.f, float(Dir.Y))};
		const float Sum = Way[0] + Way[1] + Way[2] + Way[3];
		float Walk = 0.f, Jog = 0.f;
		for (int32 K = 0; K < 4; ++K)
		{
			Way[K] = Sum > 0.f ? Way[K] / Sum : (K == 0 ? 1.f : 0.f);
			Walk += Way[K] * PaceOf(*FString::Printf(TEXT("walk_%s"), Ways[K]));
			Jog += Way[K] * PaceOf(*FString::Printf(TEXT("jog_%s"), Ways[K]));
		}
		const float Run = PaceOf(TEXT("run")), Fast = PaceOf(TEXT("sprint"));
		const auto Between = [Speed](float A, float B) { return FMath::Clamp((Speed - A) / FMath::Max(B - A, 0.01f), 0.f, 1.f); };
		const float A = Between(0.f, Walk), B = Between(Walk, Jog), C = Way[0] > 0.6f ? Between(Jog, Run) : 0.f, D = Way[0] > 0.6f ? Between(Run, Fast) : 0.f;
		Add(TEXT("idle"), 1.f - A);
		for (int32 K = 0; K < 4; ++K)
		{
			Add(*FString::Printf(TEXT("walk_%s"), Ways[K]), A * (1.f - B) * Way[K]);
			Add(*FString::Printf(TEXT("jog_%s"), Ways[K]), B * (1.f - C) * Way[K]);
		}
		Add(TEXT("run"), C * (1.f - D));
		Add(TEXT("sprint"), D);
	}
	Lead(BodyWeights, To, DeltaTime, 12.f);

	// The steps go on as far as the feet carry it: the gaits in the mix share them, so they stay in time.
	FWowPlay& Play = Anim->Play;
	float Stride = 0.f, Stepping = 0.f;
	Play = FWowPlay();
	for (const TPair<const UAnimSequence*, float>& W : BodyWeights)
	{
		FWowClip& C = Play.Clips.AddDefaulted_GetRef();
		C.Clip = W.Key;
		C.Weight = W.Value;
		const FName* Name = Set->BodyClips.FindKey(const_cast<UAnimSequence*>(W.Key));
		const float* Pace = Name ? Set->Paces.Find(*Name) : nullptr;
		if (Pace && *Pace > 0.f)
		{
			// (The run's clip is two whole cycles.)
			const float Cycles = W.Key->GetPlayLength() > 1.3f && Name->ToString().EndsWith(TEXT("_run")) ? 2.f : 1.f;
			C.Time = FMath::Fmod(Step, Cycles) / Cycles * W.Key->GetPlayLength();
			Stride += W.Value * *Pace * W.Key->GetPlayLength() / Cycles;
			Stepping += W.Value;
		}
		else
		{
			C.Time = FMath::Fmod(Clock, FMath::Max(0.01f, W.Key->GetPlayLength()));
		}
	}
	if (Stepping > 0.01f)
	{
		Step = FMath::Fmod(Step + FMath::Min(DeltaTime * Speed / FMath::Max(Stride / Stepping, 0.2f), 0.2f), 2.f);
	}

	// The look up and down (others get it with the aim), and the reload, on the upper body.
	const float Pitch = bLying ? 0.f : FMath::DegreesToRadians(FRotator::NormalizeAxis(S->GetBaseAimRotation().Pitch));
	PitchSeen = FMath::FInterpTo(PitchSeen, Pitch, DeltaTime, 18.f);
	Play.UpperFrom = UpperBody;
	Play.Level = Clip(true, TEXT("idle"));
	Play.Aimed = Clip(true, PitchSeen > 0.f ? TEXT("up") : TEXT("down"));
	Play.AimBy = FMath::Min(FMath::Abs(PitchSeen) / AimedAt, 1.3f);
	if (!bLying)
	{
		LayReload(Play, Clip(true, TEXT("reload")), *S, ReloadFor, ReloadBy);
	}
	const float Half = S->GetCapsuleComponent()->GetScaledCapsuleHalfHeight();
	const FVector Foot(bLying ? -85.f : 0.f, 0.f, -Half + (bLying ? 14.f : 0.f));
	const FVector Was = S->GetMesh()->GetRelativeLocation();
	const FVector At(FMath::FInterpTo(Was.X, Foot.X, DeltaTime, 10.f), 0.f, Foot.Z);
	if (!At.Equals(Was, 0.05f))
	{
		S->GetMesh()->SetRelativeLocation(At);
		// (What the movement smooths other machines' soldiers about.)
		S->CacheInitialMeshOffset(At, S->GetMesh()->GetRelativeRotation());
	}
}

void UWowLookComponent::MoveArms(float DeltaTime)
{
	AWowCharacter* S = Soldier();
	UWowLookAnim* Anim = Cast<UWowLookAnim>(S->GetArms()->GetAnimInstance());
	if (!Anim)
	{
		return;
	}
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(S->GetCharacterMovement());
	const bool bSprinting = Move && Move->bWantsToSprint && Move->CanSprintNow() && S->GetVelocity().Size2D() > 250.0;
	Sprint = FMath::FInterpConstantTo(Sprint, bSprinting && ReloadFor < 0.f ? 1.f : 0.f, DeltaTime, 5.f);
	const float Aim = FMath::SmoothStep(0.f, 1.f, S->GetWeapon() ? S->GetWeapon()->AdsAmount() : 0.f);
	const float Fast = FMath::SmoothStep(0.f, 1.f, Sprint) * (1.f - Aim);
	FWowPlay& Play = Anim->Play;
	Play = FWowPlay();
	Play.Clips.Add({Clip(false, TEXT("hip")), 0.f, (1.f - Aim) * (1.f - Fast)});
	Play.Clips.Add({Clip(false, TEXT("aim")), 0.f, Aim});
	Play.Clips.Add({Clip(false, TEXT("sprint")), 0.f, Fast});
	LayReload(Play, Clip(false, TEXT("reload")), *S, ReloadFor, ReloadBy);
	if (ViewRing)
	{
		const float Seen = Set->Rings.Contains(Hold) ? FMath::Clamp((Aim - RingFrom) / (1.f - RingFrom), 0.f, 1.f) : 0.f;
		ViewRing->SetVisibility(Seen > 0.f && ViewGun->IsVisible());
		RingLook->SetScalarParameterValue(TEXT("Seen"), Seen);
	}
}
