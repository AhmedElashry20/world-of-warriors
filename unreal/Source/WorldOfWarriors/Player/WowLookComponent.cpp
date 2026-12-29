#include "Player/WowLookComponent.h"

#include "Animation/AnimSequence.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "Game/WowGameState.h"
#include "Misc/PackageName.h"
#include "Player/WowBodyAnim.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookAnim.h"
#include "Player/WowLookSet.h"
#include "Player/WowMotionSet.h"
#include "Player/WowMovementComponent.h"
#include "PhysicsEngine/PhysicsAsset.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Rules/WowCombat.h"

// Where the player's own arms and every weapon's own model are kept by another (UWowArmsComponent), the
// arms are its, and others see the weapon that is truly held; else both are the look set's.
#if __has_include("Player/WowArmsComponent.h")
#include "Player/WowArmsComponent.h"
#include "Player/WowGunSet.h"
#define WOW_OWN_ARMS 1
#else
#define WOW_OWN_ARMS 0
#endif

namespace
{
	const FName WeaponBone(TEXT("weapon"));
	const FName MagBone(TEXT("mag"));

	// The soldier tells of his hits where he has a word for it (AWowCharacter::OnWowHit); asked for in
	// this way, the look is the same with and without it.
	template <typename SoldierType>
	void ListenForHits(SoldierType* S, UWowLookComponent* Me)
	{
		if constexpr (requires { S->OnWowHit; })
		{
			S->OnWowHit.AddWeakLambda(Me, [Me](const auto& Hit) { Me->Struck(Hit.Where, Hit.Direction, Hit.Amount); });
		}
	}
}

namespace
{
	// The model in his hands, and whether it is put away, where the weapon tells of them.
	template <typename WeaponType>
	FName ModelIn(const WeaponType* W)
	{
		if constexpr (requires { W->HeldKey(); })
		{
			return W->HeldKey();
		}
		else
		{
			return NAME_None;
		}
	}
	template <typename WeaponType>
	bool IsAway(const WeaponType* W)
	{
		if constexpr (requires { W->GetState().bAway; })
		{
			return W && W->GetState().bAway;
		}
		else
		{
			return false;
		}
	}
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
	Body->SetAnimInstanceClass(UWowBodyAnim::StaticClass());
	if (UPhysicsAsset* Limbs = GetDefault<UWowLookSettings>()->Limbs.LoadSynchronous())
	{
		Body->SetPhysicsAsset(Limbs);
	}
	// (Moved, then thought of, then drawn: no part of him a frame behind another.)
	AddTickPrerequisiteComponent(S->GetCharacterMovement());
	Body->AddTickPrerequisiteComponent(this);
	const TSoftObjectPtr<UWowMotionSet>& Theirs = GetDefault<UWowLookSettings>()->MotionSet;
	Moves = !Theirs.IsNull() && FPackageName::DoesPackageExist(Theirs.GetLongPackageName()) ? Theirs.LoadSynchronous() : nullptr;
	Frame = MakeShared<FWowBody>();
	Frame->Rig = FWowBody::Learn(Set->Body);
	ListenForHits(S, this);
	if (S->GetWeapon())
	{
		S->GetWeapon()->OnShot.AddDynamic(this, &UWowLookComponent::HeardShot);
	}
	Body->SetOwnerNoSee(true);
	Body->bCastHiddenShadow = true;
	BodyGun = Piece(Body, WeaponBone);
	BodyMag = Piece(Body, MagBone);
	for (UStaticMeshComponent* G : {BodyGun, BodyMag})
	{
		G->SetOwnerNoSee(true);
		G->bCastHiddenShadow = true;
	}
#if !WOW_OWN_ARMS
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
#endif
	HoldWeapon(FName("rifle"), NAME_None);
}

void UWowLookComponent::HoldWeapon(FName NewHold, FName NewModel)
{
	Hold = NewHold;
	Model = NewModel;
	UStaticMesh* Own = nullptr;
#if WOW_OWN_ARMS
	if (const UWowGunSet* Guns = UWowArmsComponent::GunSet())
	{
		const FWowGunLook* Look = Guns->Guns.Find(Model);
		Own = Look ? Look->Whole : nullptr;
	}
#endif
	bOwnModel = Own != nullptr;
	const auto Of = [this](const TMap<FName, UStaticMesh*>& From) { UStaticMesh* const* M = From.Find(Hold); return M ? *M : nullptr; };
	BodyGun->SetStaticMesh(Own ? Own : Of(Set->Guns));
	// (A weapon's own model has its magazine in it. A shell in the hand is seen only by the player,
	// whose clip carries it.)
	BodyMag->SetStaticMesh(!Own && Hold == FName("rifle") ? Of(Set->Mags) : nullptr);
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
#if !WOW_OWN_ARMS
	if (S->GetArms())
	{
		// (Through a scope only what it shows is seen, if there is one to draw: the HUD's.)
		const bool bScoped = Set->ScopeMaterial && S->GetWeapon() && S->GetWeapon()->IsScoped();
		S->GetArms()->SetVisibility(bHands && !bScoped, true);
	}
#endif
	const bool bBodyGun = S->GetMesh()->IsVisible() && ((bHands && !IsAway(S->GetWeapon())) || !S->IsAlive());
	BodyGun->SetVisibility(bBodyGun);
	BodyMag->SetVisibility(bBodyGun && (!S->IsAlive() || Frame->Mover.bMagazineShown));
	if (!S->IsAlive())
	{
		MoveFall(DeltaTime);
		return;
	}
	if (const UWowWeaponComponent* W = S->GetWeapon())
	{
		const FName Now = W->HeldHold();
		const FName NowModel = ModelIn(W);
		if (Now != Hold || NowModel != Model)
		{
			HoldWeapon(Now, NowModel);
			ReloadFor = -1.f;
		}
		const bool bReloading = W->GetState().bReloading;
		ReloadFor = !bReloading ? -1.f : ReloadFor < 0.f ? 0.f : ReloadFor + DeltaTime;
	}
	ReloadBy = FMath::FInterpConstantTo(ReloadBy, ReloadFor >= 0.f ? 1.f : 0.f, DeltaTime, 6.f);
	MoveBody(DeltaTime);
#if !WOW_OWN_ARMS
	if (S->GetArms() && S->IsLocallyControlled() && S->IsPlayerControlled())
	{
		MoveArms(DeltaTime);
	}
#endif
}

float UWowLookComponent::ReloadShare() const
{
	const AWowCharacter* S = Soldier();
	const Wow::WeaponData* Data = S->GetWeapon() ? S->GetWeapon()->HeldData() : nullptr;
	const float Whole = Data ? FMath::Max(0.2f, static_cast<float>(Data->ReloadTime)) : 2.f;
	return ReloadFor < 0.f ? 1.f : FMath::Clamp(ReloadFor / Whole, 0.f, 1.f);
}

void UWowLookComponent::LayReload(FWowPlay& Play, const UAnimSequence* Clip) const
{
	if (Clip && ReloadBy > 0.f)
	{
		Play.Over = {Clip, ReloadShare() * Clip->GetPlayLength(), FMath::SmoothStep(0.f, 1.f, ReloadBy)};
	}
}
