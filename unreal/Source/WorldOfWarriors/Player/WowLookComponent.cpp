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
#include "Player/WowChute.h"
#include "Player/WowLookAnim.h"
#include "Player/WowLookSet.h"
#include "Player/WowMovementComponent.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Rules/WowCombat.h"

namespace
{
	const FName WeaponBone(TEXT("weapon"));
	const FName MagBone(TEXT("mag"));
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
		// (Nor while the view is still outside, coming down from the drop.)
		const bool bOutside = S->GetChute() && S->GetChute()->IsOutside();
		S->GetArms()->SetVisibility(bHands && !bScoped && !bOutside, true);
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

void UWowLookComponent::LayReload(FWowPlay& Play, const UAnimSequence* Clip) const
{
	if (!Clip || ReloadBy <= 0.f)
	{
		return;
	}
	const AWowCharacter* S = Soldier();
	const Wow::WeaponData* Data = S->GetWeapon() ? S->GetWeapon()->HeldData() : nullptr;
	const float Whole = Data ? FMath::Max(0.2f, static_cast<float>(Data->ReloadTime)) : 2.f;
	const float Share = ReloadFor < 0.f ? 1.f : FMath::Clamp(ReloadFor / Whole, 0.f, 1.f);
	Play.Over = {Clip, Share * Clip->GetPlayLength(), FMath::SmoothStep(0.f, 1.f, ReloadBy)};
}
