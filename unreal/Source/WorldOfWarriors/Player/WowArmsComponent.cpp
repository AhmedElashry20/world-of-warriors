#include "Player/WowArmsComponent.h"

#include "Animation/AnimInstanceProxy.h"
#include "BoneContainer.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Player/WowCharacter.h"
#include "Player/WowChute.h"
#include "Player/WowGunSet.h"
#include "Player/WowLookSet.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowOutfit.h"
#include "Rules/WowCombat.h"
#include "Rules/WowJson.h"
#include "Survival/WowVitalsComponent.h"
#include "WorldOfWarriors.h"

namespace
{
	// The first person's field of view (across 16:9, degrees) with the weapon at the hip and at the eye.
	constexpr float HipFov = 76.f;
	constexpr float AimFov = 62.f;
	// Drawn this much smaller and nearer: at arm's length on the screen, never through a wall.
	constexpr float Small = 0.4f;
	// A sight's ring is seen only through its window: from this much of the way to the eye on.
	constexpr double RingFrom = 0.45;
	constexpr double RingWide = 0.0125;  // metres

	// The motion's space (X right, Y up, -Z ahead, metres) and the meshes' (X right, Z up, -Y ahead, cm).
	FVector Placed(const Wow::Vec3& V)
	{
		return FVector(V.X, V.Z, V.Y) * 100.0;
	}
	FQuat Turned(const Wow::Quat& Q)
	{
		return FQuat(-Q.X, -Q.Z, -Q.Y, Q.W);
	}
	FTransform Put(const Wow::Xf& X)
	{
		return FTransform(Turned(X.R), Placed(X.P));
	}
}

void FWowArmsProxy::PreUpdate(UAnimInstance* In, float DeltaSeconds)
{
	FAnimInstanceProxy::PreUpdate(In, DeltaSeconds);
	Locals = CastChecked<UWowArmsAnim>(In)->Locals;
}

bool FWowArmsProxy::Evaluate(FPoseContext& Output)
{
	const FBoneContainer& Bones = Output.Pose.GetBoneContainer();
	Output.ResetToRefPose();
	for (const FCompactPoseBoneIndex I : Output.Pose.ForEachBoneIndex())
	{
		const int32 Bone = Bones.MakeMeshPoseIndex(I).GetInt();
		if (Locals.IsValidIndex(Bone))
		{
			Output.Pose[I] = Locals[Bone];
		}
	}
	return true;
}

UWowArmsComponent::UWowArmsComponent()
{
	PrimaryComponentTick.bCanEverTick = true;
	PrimaryComponentTick.TickGroup = TG_PrePhysics;
}

AWowCharacter* UWowArmsComponent::Soldier() const
{
	return Cast<AWowCharacter>(GetOwner());
}

UWowGunSet* UWowArmsComponent::GunSet()
{
	return GetDefault<UWowLookSettings>()->GunSet.LoadSynchronous();
}

const Wow::Arms::Book* UWowArmsComponent::Facts()
{
	static Wow::Arms::Book Book;
	static bool bRead = false;
	static bool bGood = false;
	const UWowGunSet* From = bRead ? nullptr : GunSet();
	if (!bRead && From)
	{
		bRead = true;
		Wow::Json::Value Said;
		std::string Why;
		bGood = Wow::Json::Parse(TCHAR_TO_UTF8(*From->Facts), Said, &Why) && Book.Read(Said, &Why);
		if (!bGood)
		{
			UE_LOG(LogWow, Error, TEXT("The weapons' facts cannot be read: %s"), UTF8_TO_TCHAR(Why.c_str()));
		}
	}
	return bGood ? &Book : nullptr;
}

void UWowArmsComponent::BeginPlay()
{
	Super::BeginPlay();
	if (GetNetMode() == NM_DedicatedServer)
	{
		SetComponentTickEnabled(false);
		return;
	}
	// After the soldier has looked about this frame, and before the arms' own bones are worked out.
	PrimaryComponentTick.AddPrerequisite(GetOwner(), GetOwner()->PrimaryActorTick);
	if (AWowCharacter* S = Soldier(); S && S->GetArms())
	{
		S->GetArms()->PrimaryComponentTick.AddPrerequisite(this, PrimaryComponentTick);
	}
}

bool UWowArmsComponent::Dress()
{
	if (bTried)
	{
		return bDressed;
	}
	bTried = true;
	AWowCharacter* S = Soldier();
	USkeletalMeshComponent* Arms = S ? S->GetArms() : nullptr;
	Set = GunSet();
	const Wow::Arms::Book* Book = Facts();
	// A Blueprint's own arms stay as they were made.
	if (!Set || !Set->Arms || !Book || !Book->Skeleton.IsWhole() || !Arms || Arms->GetSkeletalMeshAsset())
	{
		return false;
	}
	Arms->SetSkeletalMesh(Set->Arms);
	Arms->SetAnimInstanceClass(UWowArmsAnim::StaticClass());
	// (Its bounds are its rest pose's, behind the eye: never culled for them.)
	Arms->SetBoundsScale(6.f);
	Arms->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::FirstPerson);
	Arms->SetRelativeTransform(FTransform(FRotator(0.0, 90.0, 0.0)));

	// The mesh's own bones at rest, and which of them the motion moves.
	const FReferenceSkeleton& Names = Set->Arms->GetRefSkeleton();
	const int32 Count = Names.GetNum();
	Rest.SetNum(Count);
	RestLocal.SetNum(Count);
	ParentOf.SetNum(Count);
	for (int32 I = 0; I < Count; ++I)
	{
		ParentOf[I] = Names.GetParentIndex(I);
		RestLocal[I] = Names.GetRefBonePose()[I];
		Rest[I] = ParentOf[I] >= 0 ? RestLocal[I] * Rest[ParentOf[I]] : RestLocal[I];
	}
	BoneOf.Reset();
	for (const Wow::Arms::Bone& B : Book->Skeleton.Bones)
	{
		const int32 At = Names.FindBoneIndex(FName(UTF8_TO_TCHAR(B.Name.c_str())));
		BoneOf.Add(At);
		if (At == INDEX_NONE)
		{
			UE_LOG(LogWow, Warning, TEXT("The arms have no bone %s"), UTF8_TO_TCHAR(B.Name.c_str()));
		}
		else if (!Rest[At].GetLocation().Equals(Placed(B.Rest.P), 0.05))
		{
			UE_LOG(LogWow, Warning, TEXT("The arms' bone %s is not where the facts say"), UTF8_TO_TCHAR(B.Name.c_str()));
		}
	}
	if (Set->RingMesh && Set->RingMaterial)
	{
		RingPiece = NewObject<UStaticMeshComponent>(S);
		RingPiece->SetupAttachment(Arms);
		RingPiece->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		RingPiece->SetCanEverAffectNavigation(false);
		RingPiece->SetOnlyOwnerSee(true);
		RingPiece->SetCastShadow(false);
		RingPiece->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::FirstPerson);
		// (Over the sight's glass, whichever is nearer.)
		RingPiece->SetTranslucentSortPriority(1);
		RingPiece->SetStaticMesh(Set->RingMesh);
		RingLook = RingPiece->CreateDynamicMaterialInstance(0, Set->RingMaterial);
		RingPiece->SetVisibility(false);
		RingPiece->RegisterComponent();
	}
	if (UCameraComponent* Eye = S->GetCamera())
	{
		Eye->SetEnableFirstPersonFieldOfView(true);
		Eye->SetFirstPersonFieldOfView(HipFov);
		Eye->SetEnableFirstPersonScale(true);
		Eye->SetFirstPersonScale(Small);
	}
	// His own body stays in the world for its shadow, and does not shade the arms it does not have.
	if (USkeletalMeshComponent* Body = S->GetMesh())
	{
		Body->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::WorldSpaceRepresentation);
		TArray<USceneComponent*> On;
		Body->GetChildrenComponents(true, On);
		for (USceneComponent* C : On)
		{
			if (UPrimitiveComponent* P = Cast<UPrimitiveComponent>(C); P && P->bOwnerNoSee)
			{
				P->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::WorldSpaceRepresentation);
			}
		}
	}
	Motion = MakeUnique<Wow::Arms::Motion>(*Book);
	bDressed = true;
	Wear(Worn);
	return true;
}

double UWowArmsComponent::FreeAhead() const
{
	// How far the way ahead is clear: a weapon's length, no thinner than its stock.
	const AWowCharacter* S = Soldier();
	const FVector From = S->EyeLocation();
	const FVector Along = S->GetCamera()->GetForwardVector();
	constexpr double Reach = 110.0;
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowArms), false, S);
	FHitResult Hit;
	const bool bHit = GetWorld()->SweepSingleByObjectType(Hit, From, From + Along * Reach, FQuat::Identity,
		FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllObjects), FCollisionShape::MakeSphere(6.f), Params);
	return bHit ? FMath::Max(0.0, Hit.Distance / 100.0) : 10.0;
}

void UWowArmsComponent::Tell(Wow::Arms::In& In, float DeltaTime)
{
	const AWowCharacter* S = Soldier();
	const UWowWeaponComponent* W = S->GetWeapon();
	const Wow::Loadout* Kit = W ? W->GetLoadout() : nullptr;
	const UWowMovementComponent* Move = Cast<UWowMovementComponent>(S->GetCharacterMovement());
	In.Dt = DeltaTime;

	const FRotator Look = S->GetControlRotation();
	if (bHasLastLook)
	{
		const double Up = FRotator::NormalizeAxis(Look.Pitch - LastLook.Pitch);
		const double Right = FRotator::NormalizeAxis(Look.Yaw - LastLook.Yaw);
		// (A jump of the look in one frame is the game setting it, not a turn.)
		if (FMath::Abs(Up) < 30.0 && FMath::Abs(Right) < 30.0)
		{
			In.TurnPitch = FMath::DegreesToRadians(Up);
			In.TurnYaw = -FMath::DegreesToRadians(Right);
		}
	}
	LastLook = Look;
	bHasLastLook = true;
	In.Pitch = FMath::DegreesToRadians(FRotator::NormalizeAxis(Look.Pitch));

	const FVector V = S->GetActorRotation().UnrotateVector(S->GetVelocity()) / 100.0;
	In.Velocity = {V.Y, V.Z, -V.X};
	In.bGrounded = !Move || Move->IsMovingOnGround();
	In.bSprinting = Move && Move->bWantsToSprint && Move->CanSprintNow() && V.Size2D() > 2.5;
	In.bCrouched = S->Stance() == Wow::Movement::Crouch;
	In.bProne = S->Stance() == Wow::Movement::Prone;
	In.Lean = S->GetLean();
	if (const UWowVitalsComponent* Body = S->GetVitals(); Body && Body->GetMaxStamina() > 0.f)
	{
		In.Tired = FMath::Clamp(1.0 - Body->GetStamina() / Body->GetMaxStamina(), 0.0, 1.0);
	}
	In.bBreathHeld = S->GetBreathState() == 1;
	Free = FreeAhead();
	In.Free = Free;
	In.bBusy = !S->IsAlive() || S->HandsBusy();
	In.Looks = Looks;
	In.Pushes = S->GetDoorPushes();
	if (!Kit)
	{
		return;
	}
	const Wow::WeaponSim& Held = Kit->Current();
	const Wow::WeaponData& Data = Held.Data;
	In.Gun = TCHAR_TO_UTF8(*W->HeldKey().ToString());
	const FName Weapon(UTF8_TO_TCHAR(Data.Id.c_str()));
	if (Weapon != LastWeapon)
	{
		LastWeapon = Weapon;
		++Pull;
	}
	In.Pull = Pull;
	In.EquipTime = Data.EquipTime;
	In.Ads = Held.Ads;
	In.bScope = Data.bScope;
	In.bTrigger = (W->GetHeldButtons() & Wow::Input::Fire) != 0;
	In.Shots = W->GetLocalShots();
	In.Ammo = Held.Ammo;
	In.Interval = 60.0 / FMath::Max(Data.RoundsPerMinute, 1.0);
	In.KickBack = Data.KickBack;
	In.KickRot = Data.KickRot;
	In.bReloading = Held.IsReloading();
	In.bPerRound = Data.bReloadPerRound;
	if (In.bReloading && !bWasReloading)
	{
		bEmptied = Held.Ammo == 0;
	}
	bWasReloading = In.bReloading;
	In.bEmptied = bEmptied;
	In.ReloadTime = bEmptied && !Data.bReloadPerRound ? Data.ReloadEmptyTime : Data.ReloadTime;
	In.ReloadShare = In.bReloading ? FMath::Clamp(1.0 - Held.ReloadLeft / FMath::Max(In.ReloadTime, 0.05), 0.0, 1.0) : 0.0;
	In.Grenade = Kit->Cook > 0.0 ? (Kit->bCookFlash ? 3 : Kit->bCookSmoke ? 2 : 1) : 0;
	In.Cooked = FMath::Max(Kit->Cook, 0.0);
	In.Throws = W->GetLocalThrows();
	if (Kit->HealLeft > 0.0)
	{
		In.Heal = Kit->HealKind;
		In.HealTime = Wow::Loadout::UseTime(Kit->HealKind);
		In.HealShare = FMath::Clamp(1.0 - Kit->HealLeft / FMath::Max(In.HealTime, 0.05), 0.0, 1.0);
	}
	In.bAway = Kit->bAway;
	In.Strikes = W->GetLocalStrikes();
}

void UWowArmsComponent::Wear(const Wow::Store::Outfit& O)
{
	Worn = O;
	for (const TPair<FName, UStaticMeshComponent*>& P : Pieces)
	{
		WowOutfit::Paint(P.Value, WowOutfit::ChoiceOf(Worn, "gun"));
	}
	if (Soldier())
	{
		WowOutfit::Sleeves(Soldier()->GetArms(), WowOutfit::ChoiceOf(Worn, "top"));
	}
}

UStaticMeshComponent* UWowArmsComponent::Piece(FName Of, FName Part)
{
	const FName Key(*FString::Printf(TEXT("%s/%s"), *Of.ToString(), *Part.ToString()));
	if (UStaticMeshComponent** Known = Pieces.Find(Key))
	{
		return *Known;
	}
	const FWowGunLook* Look = Set->Guns.Find(Of);
	UStaticMesh* const* Mesh = Look ? Look->Parts.Find(Part) : nullptr;
	UStaticMeshComponent* New = nullptr;
	if (Mesh && *Mesh)
	{
		New = NewObject<UStaticMeshComponent>(GetOwner());
		New->SetupAttachment(Soldier()->GetArms());
		New->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		New->SetCanEverAffectNavigation(false);
		New->SetOnlyOwnerSee(true);
		New->SetCastShadow(false);
		New->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::FirstPerson);
		New->SetBoundsScale(3.f);
		New->SetStaticMesh(*Mesh);
		New->RegisterComponent();
		WowOutfit::Paint(New, WowOutfit::ChoiceOf(Worn, "gun"));
	}
	Pieces.Add(Key, New);
	return New;
}

void UWowArmsComponent::Lay(const FString& Of, const std::vector<Wow::Arms::PartAt>& Parts)
{
	for (const Wow::Arms::PartAt& P : Parts)
	{
		const FName Part(UTF8_TO_TCHAR(P.Name.c_str()));
		if (UStaticMeshComponent* C = P.bShown ? Piece(FName(*Of), Part) : nullptr)
		{
			C->SetRelativeTransform(Put(P.At));
			C->SetVisibility(true);
			Laid.Add(FName(*FString::Printf(TEXT("%s/%s"), *Of, *Part.ToString())));
		}
	}
}

void UWowArmsComponent::Pose()
{
	UWowArmsAnim* Anim = Cast<UWowArmsAnim>(Soldier()->GetArms()->GetAnimInstance());
	const Wow::Arms::Book* Book = Facts();
	if (!Anim || !Book || Shown.Bones.size() != Book->Skeleton.Bones.size())
	{
		return;
	}
	// Each bone carries its flesh from where it was modelled to where it is now.
	TArray<FTransform> At = Rest;
	TArray<bool, TInlineAllocator<96>> bMoved;
	bMoved.SetNumZeroed(At.Num());
	for (int32 I = 0; I < BoneOf.Num(); ++I)
	{
		// (The root stays where it is: the mesh is culled by where its root is.)
		if (BoneOf[I] != INDEX_NONE && ParentOf[BoneOf[I]] >= 0)
		{
			const size_t K = static_cast<size_t>(I);
			At[BoneOf[I]] = Rest[BoneOf[I]] * Put(Shown.Bones[K] * Book->Skeleton.Bones[K].Rest.Back());
			bMoved[BoneOf[I]] = true;
		}
	}
	Anim->Locals.SetNum(At.Num());
	for (int32 I = 0; I < At.Num(); ++I)  // (parents come first)
	{
		if (!bMoved[I] && ParentOf[I] >= 0)
		{
			At[I] = RestLocal[I] * At[ParentOf[I]];
		}
		Anim->Locals[I] = ParentOf[I] >= 0 ? At[I].GetRelativeTransform(At[ParentOf[I]]) : At[I];
	}
}

void UWowArmsComponent::Ring()
{
	if (!RingPiece)
	{
		return;
	}
	const FName Key(UTF8_TO_TCHAR(Shown.Gun.c_str()));
	const FWowGunLook* Look = Set->Guns.Find(Key);
	const Wow::Arms::Thing* Thing = Facts()->Find(Shown.Gun);
	const double Seen = Look && Look->bRing && Thing ? FMath::Clamp((Shown.Aim - RingFrom) / (1.0 - RingFrom), 0.0, 1.0) : 0.0;
	bool bShow = false;
	if (Seen > 0.0)
	{
		// The ring hangs far ahead where the barrel points: on the window it is where the eye's own line
		// along the barrel goes through, and past the window's edge there is none.
		const Wow::Vec3 Ahead = Shown.GunAt.R * Wow::Vec3{0.0, 0.0, -1.0};
		const Wow::Vec3 Window = Shown.GunAt * Thing->Sight;
		const double Far = Window.Dot(Ahead);
		const Wow::Vec3 At = Ahead * Far;
		constexpr double Half = 0.0115;
		const double Off = (At - Window).Length();
		if (Far > 0.02 && Off < Half * 1.4)
		{
			bShow = true;
			// (The plane faces up its own Z: turned to face the eye.)
			RingPiece->SetRelativeTransform(FTransform(Turned(Shown.GunAt.R) * FQuat(FRotator(0.0, 0.0, 90.0)), Placed(At), FVector(RingWide)));
			RingLook->SetScalarParameterValue(TEXT("Seen"), static_cast<float>(Seen * FMath::Clamp((Half * 1.4 - Off) / (Half * 0.5), 0.0, 1.0)));
		}
	}
	RingPiece->SetVisibility(bShow && bSeen);
}

void UWowArmsComponent::TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction)
{
	Super::TickComponent(DeltaTime, TickType, TickFunction);
	AWowCharacter* S = Soldier();
	const APlayerController* PC = S ? Cast<APlayerController>(S->GetController()) : nullptr;
	bSeen = false;
	if (!PC || !PC->IsLocalController() || !Dress())
	{
		bHasLastLook = false;
		HeadTurn = FRotator::ZeroRotator;
		return;
	}
	if (DeltaTime > 0.f)
	{
		Wow::Arms::In In;
		Tell(In, DeltaTime);
		Shown = Motion->Step(In);
		HeadTurn = FRotator(Shown.Camera.X, -Shown.Camera.Y, Shown.Camera.Z);
	}
	// (Through a scope only what it shows is seen: the HUD draws it.)
	const bool bScoped = S->GetWeapon() && S->GetWeapon()->IsScoped();
	// (Nor while the view is outside him: from the plane to the ground, or from behind his shoulder.)
	const bool bOutside = (S->GetChute() && S->GetChute()->IsOutside()) || S->IsSeenFromBehind();
	bSeen = Shown.bArms && S->IsAlive() && !bScoped && !bOutside;
	S->GetArms()->SetVisibility(bSeen);
	Laid.Reset();
	if (bSeen)
	{
		Pose();
		Lay(UTF8_TO_TCHAR(Shown.Gun.c_str()), Shown.Parts);
		Lay(UTF8_TO_TCHAR(Shown.Prop.c_str()), Shown.PropParts);
	}
	for (const TPair<FName, UStaticMeshComponent*>& P : Pieces)
	{
		if (P.Value && !Laid.Contains(P.Key))
		{
			P.Value->SetVisibility(false);
		}
	}
	Ring();
	if (UCameraComponent* Eye = S->GetCamera())
	{
		Eye->SetFirstPersonFieldOfView(FMath::Lerp(HipFov, AimFov, Aim()));
	}
}

bool UWowArmsComponent::OnWeapon(const Wow::Vec3& At, FTransform& Out) const
{
	const AWowCharacter* S = Soldier();
	const APlayerController* PC = S ? Cast<APlayerController>(S->GetController()) : nullptr;
	if (!bSeen || Shown.Gun.empty() || !PC)
	{
		return false;
	}
	const FTransform Arms = S->GetArms()->GetComponentTransform();
	const FVector Where = Arms.TransformPosition(Placed(Shown.GunAt * At));
	const FVector Along = Arms.TransformVectorNoScale(Placed(Shown.GunAt.R * Wow::Vec3{0.0, 0.0, -1.0})).GetSafeNormal();
	FMinimalViewInfo View;
	S->GetCamera()->GetCameraView(0.f, View);
	// (At its true distance: a flash there is as large beside the barrel as the barrel is drawn.)
	Out = FTransform(Along.ToOrientationQuat(), View.TransformWorldToFirstPerson(Where, true));
	return true;
}

bool UWowArmsComponent::MuzzleAt(FTransform& Out) const
{
	const Wow::Arms::Thing* Thing = bDressed ? Facts()->Find(Shown.Gun) : nullptr;
	return Thing && OnWeapon(Thing->Muzzle, Out);
}

bool UWowArmsComponent::EjectAt(FTransform& Out) const
{
	const Wow::Arms::Thing* Thing = bDressed ? Facts()->Find(Shown.Gun) : nullptr;
	return Thing && OnWeapon(Thing->Eject, Out);
}
