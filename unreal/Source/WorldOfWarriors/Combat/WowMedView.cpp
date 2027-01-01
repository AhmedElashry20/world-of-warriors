#include "Combat/WowMedView.h"

#include "Audio/WowSoundSet.h"
#include "Audio/WowSoundSubsystem.h"
#include "BoneContainer.h"
#include "BonePose.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowKitSet.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Net/UnrealNetwork.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookAnim.h"
#include "Player/WowLookComponent.h"
#include "Rules/WowCombat.h"
#include "Survival/WowVitalsComponent.h"

using EWork = Wow::Medic::Act;
using Wow::Medic::Place;
using Wow::Medic::Rig;
using Wow::Vec3;

namespace
{
	// How long a bandage is seen on the arm, seconds, and how long the hands take to go when it is
	// broken off.
	constexpr double LooksOver = 15.0;  // degrees over the wound he is dressing
	constexpr double WornTime = 150.0;
	constexpr double LeaveTime = 0.24;
	constexpr double WeaponTime = 0.28;
	// Farther than this from the eye (cm) the body's dressing is not worked out.
	constexpr double SeenWithin = 6000.0;
	constexpr double HeardWithin = 1800.0;

	// The rig's space (metres; Y up, the face toward +Z, the left at +X) and the meshes' (cm; Z up, the
	// face toward -Y, the left at -X); a thing's own space (Y up) and its mesh's (Z up).
	FVector InCm(const Vec3& V) { return FVector(-V.X, -V.Z, V.Y) * 100.0; }
	FVector Along(const Vec3& V) { return FVector(-V.X, -V.Z, V.Y); }
	Vec3 ToRules(const FVector& V) { return {-V.X, V.Z, -V.Y}; }

	FTransform ToMesh(const Place& P, const FVector& Size = FVector::OneVector)
	{
		const FMatrix M(Along(P.By * Vec3{1.0, 0.0, 0.0}), Along(P.By * Vec3{0.0, 0.0, 1.0}), Along(P.By * Vec3{0.0, 1.0, 0.0}), FVector::ZeroVector);
		return FTransform(FQuat(M).GetNormalized(), InCm(P.At), Size);
	}
	Place ToRig(const FTransform& T)
	{
		const Vec3 Y = ToRules(T.GetUnitAxis(EAxis::Z)), Z = ToRules(T.GetUnitAxis(EAxis::Y));
		return {ToRules(T.GetTranslation()) * 0.01, Wow::Medic::Turn::Facing(Y, Z)};
	}

	// The bone a wrap hangs from as the forearm has it: the first figures of each arm in
	// Tools/kit/forearms.txt, which the wraps are made by.
	struct FSleeve
	{
		double Long;
		Place Bone;
	};
	FSleeve SleeveOf(bool bBody)
	{
		static const FSleeve Arms{0.295128, {{0.002687, 0.165998, 0.001670}, Wow::Medic::Turn::Facing({-0.020801, 0.999700, -0.012933}, {-0.004983, 0.012832, 0.999905})}};
		static const FSleeve Body{0.206422, {{0.0, 0.0, 0.0}, Wow::Medic::Turn::Facing({-0.000001, 1.0, 0.000001}, {-0.184443, 0.000001, -0.982843})}};
		return bBody ? Body : Arms;
	}
	Place SleeveAt(const Rig::Arm& Arm, bool bBody) { return Arm.Forearm * SleeveOf(bBody).Bone; }

	// Knocked down, and Use held, where the game has them (AWowCharacter::IsKnocked).
	template <typename SoldierType>
	const SoldierType* MateDressedBy(const SoldierType* S)
	{
		if constexpr (requires { S->IsKnocked(); S->GetWeapon()->GetHeldButtons(); })
		{
			const auto* W = S->GetWeapon();
			// (His own player's buttons at once; a bot's, and everybody's on the server, as they were taken.)
			const bool bUse = W && ((S->IsLocallyControlled() && (W->GetHeldButtons() & Wow::Input::Use) != 0) || W->IsUseHeld());
			if (!bUse || S->IsKnocked() || !S->GetPlayerState())
			{
				return nullptr;
			}
			const auto TeamOf = [](const SoldierType* Of)
			{
				const AWowPlayerState* PS = Of->template GetPlayerState<AWowPlayerState>();
				return PS ? static_cast<int32>(PS->Team) : -1;
			};
			const SoldierType* Best = nullptr;
			double Near = FMath::Square(160.0);
			for (TActorIterator<SoldierType> It(S->GetWorld()); It; ++It)
			{
				const double D = *It == S || !It->IsAlive() || !It->IsKnocked() || TeamOf(*It) != TeamOf(S)
					? Near : FVector::DistSquared(It->FeetLocation(), S->FeetLocation());
				if (D < Near)
				{
					Near = D;
					Best = *It;
				}
			}
			return Best;
		}
		else
		{
			return nullptr;
		}
	}
}

// ---------------------------------------------------------------- the body's pose

void FWowMedPose::Lay(FCompactPose& Pose)
{
	if (!Rig || Act == EWork::None || Weight <= 0.0)
	{
		return;
	}
	const FBoneContainer& Bones = Pose.GetBoneContainer();
	const auto Compact = [&Bones](int32 Bone) { return Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(Bone)); };
	const auto Whole_ = [&Pose, &Bones](FCompactPoseBoneIndex I)
	{
		FTransform Out = FTransform::Identity;
		for (; I.IsValid(); I = Bones.GetParentBoneIndex(I))
		{
			Out = Out * Pose[I];
		}
		return Out;
	};
	const FCompactPoseBoneIndex L = Compact(Rig->UpperBone(Wow::Medic::Rig::Left)), R = Compact(Rig->UpperBone(Wow::Medic::Rig::Right));
	if (!L.IsValid() || !R.IsValid())
	{
		return;  // (too far for his arms to have bones)
	}
	const Vec3 ShoulderL = ToRules(Whole_(L).GetTranslation()) * 0.01, ShoulderR = ToRules(Whole_(R).GetTranslation()) * 0.01;
	Chest = (ShoulderL + ShoulderR) * 0.5;
	Wow::Medic::Stage On = Wow::Medic::Seen(*Rig, ShoulderL, ShoulderR);
	On.Hurt = Hurt;
	On.Thing = On.Eye.Inverse() * Thing * (1.0 / On.Size);
	Scene = Wow::Medic::Perform(Act, T, Whole, On);

	// He looks down at what his hands do.
	const FCompactPoseBoneIndex Head = HeadBone != INDEX_NONE ? Compact(HeadBone) : FCompactPoseBoneIndex(INDEX_NONE);
	if (Head.IsValid())
	{
		const double Bow = FMath::DegreesToRadians(24.0) * Weight * FMath::Max(Scene.Held[0], Scene.Held[1]);
		const FQuat Turn = FQuat::FindBetweenNormals(FVector(0.0, -1.0, 0.0), FVector(0.0, -FMath::Cos(Bow), -FMath::Sin(Bow)));
		const FTransform Above = Whole_(Bones.GetParentBoneIndex(Head));
		FTransform Now = Pose[Head] * Above;
		Now.SetRotation((Turn * Now.GetRotation()).GetNormalized());
		Pose[Head] = Now.GetRelativeTransform(Above);
	}
	for (size_t Side = 0; Side < 2; ++Side)
	{
		const float By = static_cast<float>(Scene.Held[Side] * Weight);
		if (By <= 0.f)
		{
			continue;
		}
		// (Parents come before their children, each put where it belongs under the ones already put.)
		TArray<FTransform, TInlineAllocator<32>> Was;
		for (const Rig::Posed& B : Scene.Arms[Side].Bones)
		{
			const FCompactPoseBoneIndex I = Compact(B.Bone);
			Was.Add(I.IsValid() ? Pose[I] : FTransform::Identity);
			if (I.IsValid())
			{
				FTransform Now = ToMesh(B.At).GetRelativeTransform(Whole_(Bones.GetParentBoneIndex(I)));
				Now.SetScale3D(Pose[I].GetScale3D());
				Pose[I] = Now;
			}
		}
		if (By < 0.999f)
		{
			int32 K = 0;
			for (const Rig::Posed& B : Scene.Arms[Side].Bones)
			{
				if (const FCompactPoseBoneIndex I = Compact(B.Bone); I.IsValid())
				{
					FTransform Mid;
					Mid.Blend(Was[K], Pose[I], By);
					Pose[I] = Mid;
				}
				++K;
			}
		}
	}
	bLaid = true;
}

void FWowMedProxy::PreUpdate(UAnimInstance* In, float DeltaSeconds)
{
	FAnimInstanceProxy::PreUpdate(In, DeltaSeconds);
	Locals = CastChecked<UWowMedAnim>(In)->Locals;
}

bool FWowMedProxy::Evaluate(FPoseContext& Output)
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

// ---------------------------------------------------------------- the component

UWowMedView::UWowMedView()
{
	PrimaryComponentTick.bCanEverTick = true;
	PrimaryComponentTick.TickGroup = TG_PrePhysics;
	SetIsReplicatedByDefault(true);
}

AWowCharacter* UWowMedView::Soldier() const
{
	return Cast<AWowCharacter>(GetOwner());
}

void UWowMedView::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(UWowMedView, Told);
}

void UWowMedView::BeginPlay()
{
	Super::BeginPlay();
	PrimaryComponentTick.AddPrerequisite(GetOwner(), GetOwner()->PrimaryActorTick);
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	Set = UWowKitSettings::Load();
	Heard = GetDefault<UWowAudioSettings>()->SoundSet.LoadSynchronous();
	Seen = MakeShared<FWowMedPose>();
	if (AWowCharacter* S = Soldier(); S && S->GetMesh())
	{
		S->GetMesh()->PrimaryComponentTick.AddPrerequisite(this, PrimaryComponentTick);
	}
}

void UWowMedView::EndPlay(const EEndPlayReason::Type Reason)
{
	if (const AWowCharacter* S = Soldier(); S && S->GetMesh() && BonesDone.IsValid())
	{
		S->GetMesh()->UnregisterOnBoneTransformsFinalizedDelegate(BonesDone);
	}
	Super::EndPlay(Reason);
}

TSharedPtr<const Rig> UWowMedView::Learn(const USkeletalMesh* Mesh, int32& OutHead)
{
	struct FKnown
	{
		TSharedPtr<const Rig> Rig;
		int32 Head = INDEX_NONE;
	};
	static TMap<TWeakObjectPtr<const USkeletalMesh>, FKnown> Known;
	if (const FKnown* K = Known.Find(Mesh))
	{
		OutHead = K->Head;
		return K->Rig;
	}
	FKnown New;
	const FReferenceSkeleton& Names = Mesh->GetRefSkeleton();
	std::vector<Wow::Medic::RigBone> Bones;
	TArray<FTransform> At;
	for (int32 I = 0; I < Names.GetNum(); ++I)
	{
		const int32 Parent = Names.GetParentIndex(I);
		At.Add(Parent >= 0 ? Names.GetRefBonePose()[I] * At[Parent] : Names.GetRefBonePose()[I]);
		const FString Name = Names.GetBoneName(I).ToString();
		Bones.push_back({TCHAR_TO_UTF8(*Name), Parent, ToRig(At[I])});
		if (New.Head == INDEX_NONE && (Name.EndsWith(TEXT("_Head")) || Name.Equals(TEXT("head"), ESearchCase::IgnoreCase)))
		{
			New.Head = I;
		}
	}
	const TSharedRef<Rig> Made = MakeShared<Rig>();
	if (Made->Learn(Bones))
	{
		New.Rig = Made;
	}
	Known.Add(Mesh, New);
	OutHead = New.Head;
	return New.Rig;
}

const AWowCharacter* UWowMedView::MateOf(const AWowCharacter* S)
{
	return S && S->IsAlive() ? MateDressedBy(S) : nullptr;
}

FVector UWowMedView::WoundOf(const AWowCharacter* Mate)
{
	// (In the side, as his own hand has it; where no body is drawn, the middle of him.)
	static const FName Waist(TEXT("CC_Base_Waist"));
	const USkeletalMeshComponent* Body = Mate->GetMesh();
	return Body && Mate->GetNetMode() != NM_DedicatedServer && Body->GetBoneIndex(Waist) != INDEX_NONE ? Body->GetBoneLocation(Waist) + FVector(0.0, 0.0, 9.0) : Mate->GetActorLocation();
}

FVector UWowMedView::SideOf(const AWowCharacter* Mate, const FVector& From)
{
	const FVector Wound = WoundOf(Mate), Feet = Mate->FeetLocation(), Side = Mate->GetActorRightVector().GetSafeNormal2D();
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowSideOf), false, Mate);
	const FCollisionObjectQueryParams Walls(FCollisionObjectQueryParams::AllStaticObjects);
	FVector Best = Feet;
	double Near = TNumericLimits<double>::Max();
	for (const double Way : {1.0, -1.0})
	{
		const FVector At(FVector2D(Wound) + FVector2D(Side) * Way * BesideHim, Feet.Z);
		const double D = FVector::DistSquared2D(At, From);
		FHitResult Hit;
		if (D < Near && !Mate->GetWorld()->SweepSingleByObjectType(Hit, Feet + FVector(0.0, 0.0, 55.0), At + FVector(0.0, 0.0, 55.0), FQuat::Identity, Walls, FCollisionShape::MakeSphere(24.f), Params))
		{
			Near = D;
			Best = At;
		}
	}
	return Best;
}

const AWowCharacter* UWowMedView::HelperOf(const AWowCharacter* Mate)
{
	const AWowCharacter* Best = nullptr;
	double Near = FMath::Square(200.0);
	for (TActorIterator<AWowCharacter> It(Mate->GetWorld()); It; ++It)
	{
		const double D = *It != Mate && It->IsAlive() && It->GetMed() && It->GetMed()->Doing() == EWork::Revive ? FVector::DistSquared(It->FeetLocation(), Mate->FeetLocation()) : Near;
		if (D < Near)
		{
			Near = D;
			Best = *It;
		}
	}
	return Best;
}

void UWowMedView::Begin(EWork What, double Of, const FVector& At)
{
	Act = What;
	Whole = Of;
	T = 0.0;
	Where = At;
	bLeaving = false;
	NextCue = 0;
	if (What == EWork::Bandage || What == EWork::Kit)
	{
		// (The old one comes off as the new one goes on.)
		WornFor = 0.0;
	}
}

void UWowMedView::Leave()
{
	bLeaving = Act != EWork::None;
	LeftFor = 0.0;
}

void UWowMedView::Took(const FVector& At, bool bReach)
{
	if (!GetOwner()->HasAuthority())
	{
		return;
	}
	if (bReach && (Act == EWork::None || bLeaving))
	{
		++Told.Count;
		Told.Act = static_cast<uint8>(EWork::Take);
		Told.Where = At;
	}
	else
	{
		++Told.Took;
	}
	OnRep_Told();
}

void UWowMedView::OnRep_Told()
{
	const bool bNew = Told.Count != SeenCount;
	SeenCount = Told.Count;
	const EWork What = static_cast<EWork>(Told.Act);
	if (Told.Took != SeenTook)
	{
		SeenTook = Told.Took;
		if (GetNetMode() != NM_DedicatedServer)
		{
			Sound("med_take");
		}
	}
	if (What == EWork::Take)
	{
		if (bNew && (Act == EWork::None || Act == EWork::Take || bLeaving))
		{
			Begin(What, Wow::Medic::TimeOf(What), Told.Where);
		}
		return;
	}
	// (Its player sees his own at once, by his own copy of the rules.)
	const AWowCharacter* S = Soldier();
	if (GetOwner()->HasAuthority() || (S && S->IsLocallyControlled()))
	{
		return;
	}
	if (What == EWork::None)
	{
		if (T < Whole - 0.2)
		{
			Leave();
		}
	}
	else if (bNew)
	{
		Begin(What, What == EWork::Revive ? 60.0 : Wow::Medic::TimeOf(What), Told.Where);
	}
}

void UWowMedView::Follow(float DeltaTime)
{
	const AWowCharacter* S = Soldier();
	const bool bMine = S->IsLocallyControlled(), bServer = GetOwner()->HasAuthority();
	if (Act != EWork::None)
	{
		T += DeltaTime;
	}
	const UWowWeaponComponent* W = S->GetWeapon();
	const Wow::Loadout* Kit = W ? W->GetLoadout() : nullptr;
	if (!S->IsAlive())
	{
		Act = EWork::None;
		bLeaving = false;
	}
	else if ((bMine || bServer) && Kit)
	{
		// What the rules say of it.
		EWork What = Kit->HealLeft > 0.0 ? Wow::Medic::ActOf(Kit->HealKind) : EWork::None;
		double Of = What != EWork::None ? Wow::Loadout::UseTime(Kit->HealKind) : 0.0;
		const AWowCharacter* Mate = What == EWork::None ? MateDressedBy(S) : nullptr;
		if (Mate)
		{
			What = EWork::Revive;
			Of = 60.0;
			Where = WoundOf(Mate);
		}
		if (What != EWork::None)
		{
			const double Now = What == EWork::Revive ? T : FMath::Clamp(Of - Kit->HealLeft, 0.0, Of);
			if (Act != What || bLeaving || (What != EWork::Revive && Now < T - 0.5))
			{
				Begin(What, Of, Where);
			}
			T = What == EWork::Revive ? T : Now;
		}
		else if (Act != EWork::None && Act != EWork::Take && !bLeaving)
		{
			// Done (the last of it plays out), or broken off.
			if (Act == EWork::Revive || T < Whole - 0.12)
			{
				Leave();
			}
		}
		if (bServer)
		{
			const uint8 Say = static_cast<uint8>(bLeaving ? EWork::None : Act);
			if (Say != Told.Act && !(Told.Act == static_cast<uint8>(EWork::Take) && Say == 0 && Act == EWork::Take))
			{
				Told.Act = Say;
				Told.Count += Say != 0 ? 1 : 0;
				Told.Where = Where;
				SeenCount = Told.Count;
			}
		}
	}
	if (Act == EWork::Revive && !bMine && !bServer)
	{
		// (Another's machine is told where it began: the hands stay on him as he stirs.)
		const AWowCharacter* Nearest = nullptr;
		double Best = FMath::Square(160.0);
		for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
		{
			const double D = It->IsKnocked() && *It != S ? FVector::DistSquared(It->GetActorLocation(), Where) : Best;
			if (D < Best)
			{
				Best = D;
				Nearest = *It;
			}
		}
		Where = Nearest ? WoundOf(Nearest) : Where;
	}
	if (Act != EWork::None && !bLeaving && T >= Whole)
	{
		Act = EWork::None;
	}
	if (bLeaving)
	{
		LeftFor += DeltaTime;
		if (LeftFor >= LeaveTime)
		{
			Act = EWork::None;
			bLeaving = false;
		}
	}
}

void UWowMedView::TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction)
{
	Super::TickComponent(DeltaTime, TickType, TickFunction);
	const AWowCharacter* S = Soldier();
	if (!S)
	{
		return;
	}
	const EWork Before = Act;
	const double TimeWas = T;
	Follow(DeltaTime);
	const bool bBusy = Act != EWork::None && !bLeaving;
	const double Clear = Act == EWork::Take ? 0.18 : WeaponTime;
	Down = FMath::FInterpConstantTo(Down, bBusy && T < Whole - Clear ? 1.0 : 0.0, static_cast<double>(DeltaTime), 1.0 / Clear);
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}

	// What is heard of it.
	const std::vector<Wow::Medic::Cue>& Cues = Wow::Medic::Cues(Act);
	const double Long = Act == EWork::Revive ? 5.0 : TNumericLimits<double>::Max();   // (it goes round again)
	if (bBusy && FMath::Fmod(T, Long) < FMath::Fmod(TimeWas, Long))
	{
		NextCue = 0;
	}
	for (; bBusy && NextCue < Cues.size() && Cues[NextCue].At <= FMath::Fmod(T, Long); ++NextCue)
	{
		Sound(Cues[NextCue].Sound);
	}

	// What stays on the sleeve.
	WornFor = FMath::Max(0.0, WornFor - DeltaTime);
	if ((Before == EWork::Bandage || Before == EWork::Kit) && Act == EWork::None && T >= Whole - 0.2)
	{
		WornFor = WornTime;
		WornWrap = Before == EWork::Kit ? 0.75 : 1.0;
		bWornPad = bWornStrap = Before == EWork::Kit;
		WornRod = Wow::Math::Tau * 2.0;
		Blood = 0.0;
	}
	if (WornFor > 0.0)
	{
		// (It soaks through a little, and the bleeding is stopped.)
		Blood = FMath::FInterpTo(Blood, 0.5, static_cast<double>(DeltaTime), 0.12);
	}

	DressBody();
	if (Seen)
	{
		const APlayerController* Eye = GetWorld()->GetFirstPlayerController();
		const bool bNear = Eye && Eye->PlayerCameraManager && FVector::DistSquared(Eye->PlayerCameraManager->GetCameraLocation(), S->GetActorLocation()) < FMath::Square(SeenWithin);
		BodyIn = FMath::FInterpConstantTo(BodyIn, bBusy ? 1.0 : 0.0, static_cast<double>(DeltaTime), 5.0);
		if (Act != EWork::None && bNear)
		{
			Seen->Act = Act;
			Seen->T = T;
			Seen->Whole = Whole;
			Seen->Weight = FMath::SmoothStep(0.0, 1.0, BodyIn);
			const UWowVitalsComponent* V = S->GetVitals();
			Seen->Hurt = V && V->GetMaxHealth() > 0.f ? FMath::Clamp(1.0 - V->GetHealth() / V->GetMaxHealth(), 0.0, 1.0) : 0.0;
			Seen->Thing = ToRules(S->GetMesh()->GetComponentTransform().InverseTransformPosition(Where)) * 0.01;
		}
		else
		{
			Seen->Act = EWork::None;
			Seen->bLaid = false;
			if (!Body.Shown.IsEmpty())
			{
				for (const FName& P : Body.Shown)
				{
					Body.Pieces[P]->SetVisibility(false);
				}
				Body.Shown.Reset();
			}
			SlingWeapon();
		}
		LayWorn(Body);
	}
	if (S->IsLocallyControlled() && S->IsPlayerControlled())
	{
		ShowOwn(DeltaTime);
		FeelWounds(DeltaTime);
		LowerUsual();
	}
}

// ---------------------------------------------------------------- the own arms

bool UWowMedView::DressOwn()
{
	if (Hands || bTriedOwn)
	{
		return Hands != nullptr;
	}
	AWowCharacter* S = Soldier();
	USkeletalMeshComponent* Usual = S->GetArms();
	USkeletalMesh* Mesh = Usual ? Usual->GetSkeletalMeshAsset() : nullptr;
	if (!Mesh || !S->GetCamera())
	{
		return false;  // (not dressed yet)
	}
	bTriedOwn = true;
	int32 NoHead = INDEX_NONE;
	OwnRig = Learn(Mesh, NoHead);
	if (!OwnRig)
	{
		return false;
	}
	const FReferenceSkeleton& Names = Mesh->GetRefSkeleton();
	RestLocal = TArray<FTransform>(Names.GetRefBonePose());
	for (int32 I = 0; I < Names.GetNum(); ++I)
	{
		ParentOf.Add(Names.GetParentIndex(I));
	}
	Hands = NewObject<USkeletalMeshComponent>(S);
	Hands->SetupAttachment(S->GetCamera());
	Hands->SetRelativeRotation(FRotator(0.0, 90.0, 0.0));
	Hands->SetSkeletalMesh(Mesh);
	for (int32 I = 0; I < Usual->GetNumMaterials(); ++I)
	{
		Hands->SetMaterial(I, Usual->GetMaterial(I));
	}
	Hands->SetAnimInstanceClass(UWowMedAnim::StaticClass());
	Hands->SetOnlyOwnerSee(true);
	Hands->SetCastShadow(false);
	Hands->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Hands->SetCanEverAffectNavigation(false);
	Hands->SetFirstPersonPrimitiveType(Usual->FirstPersonPrimitiveType);
	// (Its bounds are its rest pose's, behind the eye: never culled for them.)
	Hands->SetBoundsScale(6.f);
	Hands->SetVisibility(false);
	Hands->RegisterComponent();
	Hands->PrimaryComponentTick.AddPrerequisite(this, PrimaryComponentTick);
	Own.On = Hands;
	Own.bOwn = true;
	Own.Arm = FName("arms");
	return true;
}

void UWowMedView::LowerUsual()
{
	USkeletalMeshComponent* Usual = Soldier()->GetArms();
	if (!Hands || !Usual)
	{
		return;
	}
	const FTransform Now = Usual->GetRelativeTransform();
	if (!bUsualMoved || !Now.Equals(UsualPut))
	{
		UsualAt = Now;  // (put there by whoever moves them)
	}
	if (Down > 0.0 || Shake > 0.001 || bUsualMoved)
	{
		const double By = FMath::SmoothStep(0.0, 1.0, Down), Now_ = GetWorld()->GetTimeSeconds();
		bUsualMoved = By > 0.0 || Shake > 0.001;
		// (The shake of a hurt arm: quick and small, and it comes in fits.)
		const double Fit = Shake * (0.6 + 0.4 * FMath::Sin(Now_ * 1.3)), A = FMath::Sin(Now_ * 41.0) + 0.7 * FMath::Sin(Now_ * 67.0 + 1.0), B = FMath::Sin(Now_ * 37.0 + 2.0) + 0.7 * FMath::Sin(Now_ * 59.0);
		UsualPut = UsualAt * FTransform(FRotator(-34.0 * By + 0.16 * Fit * A, 0.13 * Fit * B, 0.0), FVector(-6.0, 4.0, -26.0) * By + FVector(0.0, 0.045 * B, 0.055 * A) * Fit);
		Usual->SetRelativeTransform(UsualPut);
	}
	if (HidesArms() || Usual->bHiddenInGame)
	{
		// (With all they hold; what is worn on the sleeve has its own word: LayWorn.)
		Usual->SetHiddenInGame(HidesArms(), true);
		LayWorn(Own);
	}
}

void UWowMedView::FeelWounds(float DeltaTime)
{
	const AWowCharacter* S = Soldier();
	const UWowVitalsComponent* V = S->GetVitals();
	const double Pace = S->GetVelocity().Size2D() / 100.0;
	const bool bWalks = S->IsAlive() && !S->GetCharacterMovement()->IsFalling() && S->Stance() != Wow::Movement::Prone && Pace > 0.4;
	Limp = FMath::FInterpTo(Limp, V && V->GetProgress().bLegWound && bWalks ? 1.0 : 0.0, static_cast<double>(DeltaTime), 5.0);
	Shake = FMath::FInterpTo(Shake, V && V->GetProgress().bArmWound && S->IsAlive() ? 1.0 : 0.0, static_cast<double>(DeltaTime), 3.0);
	if (Limp < 0.001)
	{
		return;
	}
	// The body drops onto the good leg and is dragged over the hurt one: a dip and a lean at every other step.
	LimpStep = FMath::Fmod(LimpStep + DeltaTime * (3.2 + 0.9 * FMath::Min(Pace, 4.0)), UE_DOUBLE_TWO_PI);
	const double Drop = FMath::Square(FMath::Max(0.0, FMath::Sin(LimpStep))), Pull = FMath::Square(FMath::Max(0.0, FMath::Sin(LimpStep + 2.4)));
	UCameraComponent* Eye = S->GetCamera();
	Eye->AddRelativeLocation(FVector(0.0, 0.0, -3.4 * Drop * Limp));
	Eye->SetWorldRotation(Eye->GetComponentRotation() + FRotator(-0.55 * Drop + 0.25 * Pull, 0.0, 1.5 * Drop - 0.7 * Pull) * Limp);
}

void UWowMedView::ShowOwn(float DeltaTime)
{
	if (!DressOwn())
	{
		return;
	}
	AWowCharacter* S = Soldier();
	if (Act == EWork::None)
	{
		if (Hands->IsVisible())
		{
			Hands->SetVisibility(false);
			for (const FName& P : Own.Shown)
			{
				Own.Pieces[P]->SetVisibility(false);
			}
			Own.Shown.Reset();
		}
		LayWorn(Own);
		bHasLook = false;
		return;
	}
	if (Act == EWork::Revive)
	{
		// He bends down over him: as far as his arms are short of him, and no farther than a back bends.
		UCameraComponent* Over = S->GetCamera();
		const FVector To = Where - Over->GetComponentLocation();
		const double Bent = bLeaving ? 1.0 - FMath::SmoothStep(0.0, 1.0, LeftFor / LeaveTime) : FMath::SmoothStep(0.0, 0.6, T);
		Over->AddWorldOffset(To.GetSafeNormal() * FMath::Clamp(To.Size() - 84.0, 0.0, 42.0) * Bent);
		// (And looks a little over his own hands: at the man, and at what may come behind him.)
		Over->SetWorldRotation(Over->GetComponentRotation() + FRotator(LooksOver * Bent, 0.0, 0.0));
	}
	Wow::Medic::Stage On = Act == EWork::Revive ? Wow::Medic::OwnArmsOver(*OwnRig) : Wow::Medic::OwnArms(*OwnRig);
	const UWowVitalsComponent* V = S->GetVitals();
	On.Hurt = V && V->GetMaxHealth() > 0.f ? FMath::Clamp(1.0 - V->GetHealth() / V->GetMaxHealth(), 0.0, 1.0) : 0.0;
	if (Act == EWork::Take || Act == EWork::Revive)
	{
		const FVector Own_ = S->GetCamera()->GetComponentTransform().InverseTransformPositionNoScale(Where) / 100.0;
		On.Thing = {Own_.Y, Own_.Z, -FMath::Max(Own_.X, 0.15)};
	}
	const Wow::Medic::Scene Now = Wow::Medic::Perform(Act, T, Whole, On);

	TArray<FTransform> At = RestLocal;
	TArray<bool, TInlineAllocator<96>> bMoved;
	bMoved.SetNumZeroed(At.Num());
	for (const Rig::Arm& A : Now.Arms)
	{
		for (const Rig::Posed& B : A.Bones)
		{
			if (At.IsValidIndex(B.Bone))
			{
				At[B.Bone] = ToMesh(B.At);
				bMoved[B.Bone] = true;
			}
		}
	}
	UWowMedAnim* Anim = Cast<UWowMedAnim>(Hands->GetAnimInstance());
	if (!Anim)
	{
		return;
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

	// The hands trail the look a little, step with the walk, and go down as they are when it is broken off.
	const FRotator Look = S->GetControlRotation();
	if (bHasLook)
	{
		const FVector2D Turned(FRotator::NormalizeAxis(Look.Yaw - LastLook.Yaw), FRotator::NormalizeAxis(Look.Pitch - LastLook.Pitch));
		if (Turned.GetAbsMax() < 30.0)
		{
			Lag -= Turned * 0.10;
		}
	}
	LastLook = Look;
	bHasLook = true;
	Lag = FMath::Vector2DInterpTo(Lag, FVector2D::ZeroVector, DeltaTime, 9.f).ClampAxes(-3.0, 3.0);
	const double Pace = S->GetVelocity().Size2D() / 100.0;
	Step += DeltaTime * FMath::Min(Pace, 5.0) * 2.4;
	const double Bob = FMath::Min(Pace / 4.0, 1.0);
	const double Gone = bLeaving ? FMath::SmoothStep(0.0, 1.0, LeftFor / LeaveTime) : 0.0;
	Hands->SetRelativeLocation(FVector(0.0, Lag.X + Bob * 0.7 * FMath::Sin(Step), Lag.Y - Bob * 0.6 * FMath::Abs(FMath::Cos(Step)) - 42.0 * Gone));
	Hands->SetVisibility(true);
	const double Eased = bLeaving ? 1.0 - Gone : 1.0;
	// The head follows the work (the view is set anew each frame by the soldier, before this).
	UCameraComponent* Eye = S->GetCamera();
	Eye->SetWorldRotation(Eye->GetComponentRotation() + FRotator(Now.Nod.X, -Now.Nod.Y, Now.Nod.Z) * Eased);
	Lay(Own, Now);
	LayWorn(Own);
}

// ---------------------------------------------------------------- the body others see

void UWowMedView::DressBody()
{
	AWowCharacter* S = Soldier();
	USkeletalMeshComponent* Mesh = S->GetMesh();
	const USkeletalMesh* Now = Mesh ? Mesh->GetSkeletalMeshAsset() : nullptr;
	if (UWowLookAnim* Anim = Seen && Mesh ? Cast<UWowLookAnim>(Mesh->GetAnimInstance()) : nullptr)
	{
		Anim->Med = Seen;
	}
	if (!Seen || Now == BodyKnown || !Now)
	{
		return;
	}
	BodyKnown = Now;
	Seen->Rig = Learn(Now, Seen->HeadBone);
	Body.On = Mesh;
	Body.Arm = FName("body");
	if (Seen->Rig && !BonesDone.IsValid())
	{
		BonesDone = Mesh->RegisterOnBoneTransformsFinalizedDelegate(FOnBoneTransformsFinalizedMultiCast::FDelegate::CreateUObject(this, &UWowMedView::BodyDone));
	}
}

void UWowMedView::BodyDone()
{
	if (!Seen || !Seen->bLaid || Act == EWork::None)
	{
		return;
	}
	Lay(Body, Seen->Scene);
	SlingWeapon();
}

void UWowMedView::SlingWeapon()
{
	// The weapon hangs before him on its sling while his hands are at work.
	const UWowLookComponent* Look = Soldier()->GetLook();
	UStaticMeshComponent* Gun = Look ? Look->GetBodyGun() : nullptr;
	const USkeletalMeshComponent* Mesh = Soldier()->GetMesh();
	if (!Gun || !Gun->GetStaticMesh() || Gun->GetAttachParent() != Mesh)
	{
		return;
	}
	const double By = Seen && Seen->bLaid ? FMath::SmoothStep(0.0, 1.0, Down) : 0.0;
	if (By <= 0.0)
	{
		if (bSlung)
		{
			bSlung = false;
			Gun->SetRelativeTransform(GunRest);
			if (UStaticMeshComponent* Mag = Look->GetBodyMag())
			{
				Mag->SetRelativeTransform(MagRest);
			}
		}
		return;
	}
	UStaticMeshComponent* Mag = Look->GetBodyMag();
	if (!bSlung)
	{
		bSlung = true;
		GunRest = Gun->GetRelativeTransform();
		MagRest = Mag ? Mag->GetRelativeTransform() : FTransform::Identity;
	}
	// Which way it is long, and which end its grip is nearer to: the muzzle is the other.
	const FBoxSphereBounds Size = Gun->GetStaticMesh()->GetBounds();
	const bool bAlongX = Size.BoxExtent.X > Size.BoxExtent.Y;
	const double Sign = (bAlongX ? Size.Origin.X : Size.Origin.Y) < 0.0 ? -1.0 : 1.0;
	const FVector Barrel = (bAlongX ? FVector(1.0, 0.0, 0.0) : FVector(0.0, 1.0, 0.0)) * Sign;
	const bool bShort = FMath::Max(Size.BoxExtent.X, Size.BoxExtent.Y) < 18.0;
	// Across the belly, the muzzle low at his left; a pistol at the hip.
	const FVector Middle = InCm(Seen->Chest + (bShort ? Vec3{-0.17, -0.46, 0.04} : Vec3{0.02, -0.40, 0.175}));
	const FVector To = Along(bShort ? Vec3{0.02, -1.0, 0.05} : Vec3{0.62, -0.77, 0.06}).GetSafeNormal();
	const FVector Top = Along(bShort ? Vec3{0.0, 0.05, -1.0} : Vec3{0.74, 0.60, 0.25}).GetSafeNormal();
	const FQuat Held = FRotationMatrix::MakeFromXZ(Barrel, FVector::UpVector).ToQuat(), Hung = FRotationMatrix::MakeFromXZ(To, Top).ToQuat();
	const FTransform Bone = Mesh->GetSocketTransform(Gun->GetAttachSocketName(), RTS_Component);
	FTransform Hang(Hung * Held.Inverse(), FVector::ZeroVector, GunRest.GetScale3D() * Bone.GetScale3D());
	Hang.SetTranslation(Middle - Hang.TransformVector(Size.Origin));
	const FTransform Was = GunRest * Bone;
	FTransform Now;
	Now.Blend(Was, Hang, static_cast<float>(By));
	Gun->SetRelativeTransform(Now.GetRelativeTransform(Bone));
	if (Mag)
	{
		const FTransform MagBone = Mesh->GetSocketTransform(Mag->GetAttachSocketName(), RTS_Component);
		Mag->SetRelativeTransform(((MagRest * MagBone).GetRelativeTransform(Was) * Now).GetRelativeTransform(MagBone));
	}
}

// ---------------------------------------------------------------- the things

UStaticMeshComponent* UWowMedView::Piece(FThings& On, const TCHAR* Name)
{
	const FName Key(Name);
	if (UStaticMeshComponent** Known = On.Pieces.Find(Key))
	{
		return *Known;
	}
	FString Mesh = Key.ToString();
	Mesh.RemoveFromStart(TEXT("worn_"));
	if (Mesh.EndsWith(TEXT("#2")))
	{
		Mesh.LeftChopInline(2);
	}
	UStaticMesh* Model = Set ? Set->Thing(FName(*Mesh)) : nullptr;
	UStaticMeshComponent* New = nullptr;
	if (Model && On.On)
	{
		const bool bWorn = Key.ToString().StartsWith(TEXT("worn_"));
		USkeletalMeshComponent* Holder = bWorn && On.bOwn ? Soldier()->GetArms() : On.On;
		New = NewObject<UStaticMeshComponent>(GetOwner());
		New->SetupAttachment(Holder, bWorn && WornBone(On) != NAME_None ? WornBone(On) : NAME_None);
		New->SetStaticMesh(Model);
		New->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		New->SetCanEverAffectNavigation(false);
		if (On.bOwn)
		{
			New->SetOnlyOwnerSee(true);
			New->SetCastShadow(false);
			New->SetFirstPersonPrimitiveType(Holder->FirstPersonPrimitiveType);
			New->SetBoundsScale(3.f);
		}
		else
		{
			New->SetOwnerNoSee(true);
			// (A band of gauze throws none: his own, unseen on his body, would lie across the one in his hands.)
			const bool bGauze = Mesh == TEXT("strip") || Mesh == TEXT("roll");
			New->bCastHiddenShadow = !bGauze;
			New->SetCastShadow(!bGauze);
			New->SetFirstPersonPrimitiveType(Holder->FirstPersonPrimitiveType);
			// (A roll of gauze is nothing from across a street.)
			New->SetCachedMaxDrawDistance(5000.f);
		}
		if (Mesh.Contains(TEXT("wrap_")) || Mesh == TEXT("strip"))
		{
			On.Looks.Add(Key, New->CreateDynamicMaterialInstance(0));
			Kept.Add(On.Looks[Key]);
		}
		// (What is worn hangs on arms shown and hidden with all they carry: it has a flag of its own.)
		New->SetVisibility(bWorn);
		New->SetHiddenInGame(bWorn);
		New->RegisterComponent();
		Kept.Add(New);
	}
	On.Pieces.Add(Key, New);
	return New;
}

void UWowMedView::Put(FThings& On, const TCHAR* Name, const Place& At, const FVector& Size)
{
	if (UStaticMeshComponent* P = Piece(On, Name))
	{
		P->SetRelativeTransform(ToMesh(At, Size));
		P->SetVisibility(true);
		On.Shown.Add(FName(Name));
	}
}

void UWowMedView::Lay(FThings& On, const Wow::Medic::Scene& S)
{
	On.Shown.Reset();
	const Wow::Medic::Turn Flat{};
	if (S.Roll.bSeen)
	{
		Put(On, TEXT("roll"), S.Roll.At, FVector(S.Roll.Size, S.Roll.Size, 1.0));
	}
	if (S.Strip.bSeen && S.StripLength > 0.004)
	{
		Put(On, TEXT("strip"), S.Strip.At, FVector(1.0, 1.0, S.StripLength));
	}
	if (S.Pouch.bSeen)
	{
		Put(On, TEXT("pouch"), S.Pouch.At);
		Put(On, TEXT("pouch_flap"), S.Pouch.At * Place{{0.0, 0.094, -0.026}, Wow::Medic::Turn::About({1.0, 0.0, 0.0}, -S.Flap)} * Place{{0.0, -0.094, 0.026}, Flat});
	}
	if (S.Injector.bSeen)
	{
		const double Full = FMath::Max(1.0 - S.Pushed, 0.02);
		Put(On, TEXT("injector"), S.Injector.At);
		Put(On, TEXT("injector_needle"), S.Injector.At);
		Put(On, TEXT("injector_fluid"), S.Injector.At * Place{{0.0, -0.041 * S.Pushed, 0.0}, Flat}, FVector(1.0, 1.0, Full));
		Put(On, TEXT("injector_stopper"), S.Injector.At * Place{{0.0, -0.044 * S.Pushed, 0.0}, Flat});
	}
	if (S.Cap.bSeen)
	{
		Put(On, TEXT("injector_cap"), S.Cap.At);
	}
	if (S.Bottle.bSeen)
	{
		Put(On, TEXT("bottle"), S.Bottle.At);
	}
	if (S.Lid.bSeen)
	{
		Put(On, TEXT("bottle_cap"), S.Lid.At);
	}
	for (size_t K = 0; K < 2; ++K)
	{
		if (S.Pill[K].bSeen)
		{
			Put(On, K == 0 ? TEXT("pill") : TEXT("pill#2"), S.Pill[K].At);
		}
	}
	// On the sleeve: the wound, the dressing, the bandage as far as it is wound, the strap.
	const Rig::Arm& Arm = S.Arms[Rig::Left];
	const FString Sleeve = On.Arm.ToString();
	const Place At = SleeveAt(Arm, !On.bOwn);
	const double Long = Arm.ForearmLength / SleeveOf(!On.bOwn).Long;
	const FVector Size(1.0, 1.0, FMath::Clamp(Long, 0.7, 1.4));
	const bool bWinds = Act == EWork::Bandage || Act == EWork::Kit;
	const double Wrapped = bWinds ? S.Wrapped : (WornFor > 0.0 ? WornWrap : 0.0);
	const bool bPad = bWinds ? S.bPad : WornFor > 0.0 && bWornPad, bStrap = bWinds ? S.bStrap : WornFor > 0.0 && bWornStrap;
	const auto Named = [&Sleeve](const TCHAR* What, const TCHAR* Part) { return FString::Printf(TEXT("%s_%s%s"), What, *Sleeve, Part); };
	if (Act == EWork::Take || Act == EWork::Revive)
	{
		// (Only what he wears already.)
	}
	else if (S.Stain > 0.0 && WornFor <= 0.0)
	{
		const FString Name = Named(TEXT("wrap"), TEXT("_stain"));
		Put(On, *Name, At, Size);
		if (UMaterialInstanceDynamic** Look = On.Looks.Find(FName(*Name)))
		{
			(*Look)->SetScalarParameterValue(TEXT("Blood"), static_cast<float>(S.Stain));
		}
	}
	if (Wrapped > 0.001)
	{
		const FString Name = Named(TEXT("wrap"), TEXT(""));
		Put(On, *Name, At, Size);
		if (UMaterialInstanceDynamic** Look = On.Looks.Find(FName(*Name)))
		{
			(*Look)->SetScalarParameterValue(TEXT("Done"), static_cast<float>(Wrapped));
			(*Look)->SetScalarParameterValue(TEXT("Blood"), static_cast<float>(bWinds ? 0.0 : Blood));
		}
	}
	if (bPad)
	{
		Put(On, *Named(TEXT("wrap"), TEXT("_pad")), At, Size);
	}
	if (bStrap)
	{
		Place Strap = At;
		Strap.At = Strap.At + (bWinds ? S.StrapOff : Vec3{});
		Put(On, *Named(TEXT("strap"), TEXT("")), Strap);
		const FString Rod = Named(TEXT("strap"), TEXT("_rod"));
		if (UStaticMeshComponent* P = Piece(On, *Rod))
		{
			const FTransform* Pivot = Set->Pivots.Find(FName(*Named(TEXT("strap"), TEXT(""))));
			const FTransform Turned = Pivot ? Pivot->Inverse() * FTransform(FQuat(FVector::XAxisVector, bWinds ? S.RodTurn : WornRod)) * *Pivot : FTransform::Identity;
			P->SetRelativeTransform(Turned * ToMesh(Strap));
			P->SetVisibility(true);
			On.Shown.Add(FName(*Rod));
		}
	}
	for (const TPair<FName, UStaticMeshComponent*>& P : On.Pieces)
	{
		if (P.Value && !On.Shown.Contains(P.Key) && !P.Key.ToString().StartsWith(TEXT("worn_")) && P.Value->IsVisible())
		{
			P.Value->SetVisibility(false);
		}
	}
}

FName UWowMedView::WornBone(const FThings& On) const
{
	const TSharedPtr<const Rig> R = On.bOwn ? OwnRig : Seen ? Seen->Rig : nullptr;
	const USkeletalMesh* Mesh = On.On ? On.On->GetSkeletalMeshAsset() : nullptr;
	return R && Mesh ? Mesh->GetRefSkeleton().GetBoneName(R->ForearmBone(Rig::Left)) : NAME_None;
}

void UWowMedView::LayWorn(FThings& On)
{
	// Between dressings: what is on the sleeve hangs from the forearm's bone and goes where it goes.
	const AWowCharacter* S = Soldier();
	const TSharedPtr<const Rig> R = On.bOwn ? OwnRig : Seen ? Seen->Rig : nullptr;
	if (!R || !On.On)
	{
		return;
	}
	const UWowVitalsComponent* V = S->GetVitals();
	const bool bWork = On.bOwn ? Act != EWork::None && Hands->IsVisible() && HidesArms() : Seen->bLaid;
	const bool bWrap = WornFor > 0.0 && !bWork;
	const bool bStain = !bWork && WornFor <= 0.0 && V && S->IsAlive() && (V->GetProgress().bArmWound || V->GetProgress().bBleeding);
	if (!bWrap && !bStain && !On.bWorn)
	{
		return;  // (most soldiers, most of the time)
	}
	On.bWorn = bWrap || bStain;
	const FString Sleeve = On.Arm.ToString();
	const FString Names[] = {FString::Printf(TEXT("worn_wrap_%s"), *Sleeve), FString::Printf(TEXT("worn_wrap_%s_pad"), *Sleeve), FString::Printf(TEXT("worn_strap_%s"), *Sleeve),
		FString::Printf(TEXT("worn_strap_%s_rod"), *Sleeve), FString::Printf(TEXT("worn_wrap_%s_stain"), *Sleeve)};
	const bool bSee[] = {bWrap, bWrap && bWornPad, bWrap && bWornStrap, bWrap && bWornStrap, bStain};
	for (int32 I = 0; I < 5; ++I)
	{
		const FName Key(*Names[I]);
		UStaticMeshComponent* const* Known = On.Pieces.Find(Key);
		if (!bSee[I] && (!Known || !*Known))
		{
			continue;
		}
		UStaticMeshComponent* P = Piece(On, *Names[I]);
		if (!P)
		{
			continue;
		}
		if (!Known)
		{
			// (Where it is on that bone: from any moment of a dressing, always the same.)
			const Rig::Arm Arm = R->Reach(Rig::Left, R->RestShoulder(Rig::Left), {R->RestShoulder(Rig::Left) + Vec3{0.0, -0.2, 0.3}, {0.0, 0.0, 1.0}, {0.0, -1.0, 0.0}, {0.0, -1.0, 0.0}, {}});
			FTransform Bone;
			for (const Rig::Posed& B : Arm.Bones)
			{
				Bone = B.Bone == R->ForearmBone(Rig::Left) ? ToMesh(B.At) : Bone;
			}
			const bool bStrapPart = I == 2 || I == 3;
			const double Long = FMath::Clamp(Arm.ForearmLength / SleeveOf(!On.bOwn).Long, 0.7, 1.4);
			P->SetRelativeTransform(ToMesh(SleeveAt(Arm, !On.bOwn), FVector(1.0, 1.0, bStrapPart ? 1.0 : Long)).GetRelativeTransform(Bone));
		}
		const bool bHide = !bSee[I] || (On.bOwn && S->GetArms() && (!S->GetArms()->IsVisible() || S->GetArms()->bHiddenInGame));
		if (P->bHiddenInGame != bHide)
		{
			P->SetHiddenInGame(bHide);
		}
		if (UMaterialInstanceDynamic** Look = bSee[I] ? On.Looks.Find(Key) : nullptr)
		{
			(*Look)->SetScalarParameterValue(TEXT("Done"), static_cast<float>(WornWrap));
			(*Look)->SetScalarParameterValue(TEXT("Blood"), I == 4 ? 0.85f : static_cast<float>(Blood));
		}
	}
}

void UWowMedView::Sound(const char* Name) const
{
	const AWowCharacter* S = Soldier();
	const APlayerController* Ear = GetWorld()->GetFirstPlayerController();
	const UWowSoundSubsystem* Sounds = GetWorld()->GetSubsystem<UWowSoundSubsystem>();
	const FName Key(UTF8_TO_TCHAR(Name));
	USoundBase* const* Mine = Set ? Set->Sounds.Find(Key) : nullptr;
	USoundBase* What = Mine ? *Mine : nullptr;
	if (!What)
	{
		What = Heard ? Heard->Find(Key) : nullptr;
	}
	if (!What || !Ear)
	{
		return;
	}
	if (S->IsLocallyControlled() && S->IsPlayerControlled())
	{
		UGameplayStatics::PlaySound2D(this, What, 0.75f);
	}
	else if (Ear->PlayerCameraManager && Sounds && FVector::DistSquared(Ear->PlayerCameraManager->GetCameraLocation(), S->GetActorLocation()) < FMath::Square(HeardWithin))
	{
		UGameplayStatics::PlaySoundAtLocation(this, What, S->GetActorLocation(), 0.55f, 1.f, 0.f, Sounds->NearFade());
	}
}
