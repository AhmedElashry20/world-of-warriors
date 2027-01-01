#include "Player/WowFaceComponent.h"

#include "AnimationRuntime.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Game/WowGameState.h"
#include "Player/WowCharacter.h"
#include "Player/WowOutfit.h"
#include "Rendering/SkeletalMeshRenderData.h"
#include "Survival/WowVitalsComponent.h"

namespace
{
	const FName Skull(TEXT("CC_Base_Head"));

	const FName BlinkL(TEXT("BlinkL"));
	const FName BlinkR(TEXT("BlinkR"));
	const FName Squint(TEXT("Squint"));
	const FName Wide(TEXT("Wide"));
	const FName BrowDown(TEXT("BrowDown"));
	const FName LookUp(TEXT("LookUp"));
	const FName LookDown(TEXT("LookDown"));
	const FName Jaw(TEXT("Jaw"));
	const FName Press(TEXT("Press"));
	const FName Hurts(TEXT("Pain"));

	// A blink: the lids fall fast, stay a moment and rise slower (seconds).
	constexpr float Falls = 0.075f;
	constexpr float Stays = 0.04f;
	constexpr float Rises = 0.16f;

	// How far the eyes turn in the head before the head would (degrees).
	constexpr float Aside = 32.f;
	constexpr float Upward = 24.f;

	// A head this coarse is too small for its face to be read: it only follows the neck.
	constexpr int32 FarLevel = 2;
}

void FWowFaceProxy::PreUpdate(UAnimInstance* In, float DeltaSeconds)
{
	FAnimInstanceProxy::PreUpdate(In, DeltaSeconds);
	if (const UWowFaceComponent* C = Cast<UWowFaceComponent>(In->GetSkelMeshComponent()))
	{
		C->Place(Bones);
	}
}

bool FWowFaceProxy::Evaluate(FPoseContext& Output)
{
	const FBoneContainer& Has = Output.Pose.GetBoneContainer();
	Output.ResetToRefPose();
	for (const FCompactPoseBoneIndex I : Output.Pose.ForEachBoneIndex())
	{
		const int32 Bone = Has.MakeMeshPoseIndex(I).GetInt();
		const FCompactPoseBoneIndex Parent = Has.GetParentBoneIndex(I);
		const int32 Over = Parent.IsValid() ? Has.MakeMeshPoseIndex(Parent).GetInt() : INDEX_NONE;
		if (Bones.IsValidIndex(Bone))
		{
			Output.Pose[I] = Bones.IsValidIndex(Over) ? Bones[Bone].GetRelativeTransform(Bones[Over]) : Bones[Bone];
		}
	}
	Output.Pose.NormalizeRotations();
	return true;
}

UWowFaceComponent::UWowFaceComponent()
{
	PrimaryComponentTick.bCanEverTick = true;
	// (After the body's own pose, and after the physics that has it when he is dead.)
	PrimaryComponentTick.TickGroup = TG_PostPhysics;
	SetCollisionEnabled(ECollisionEnabled::NoCollision);
	SetCanEverAffectNavigation(false);
	SetGenerateOverlapEvents(false);
	VisibilityBasedAnimTickOption = EVisibilityBasedAnimTickOption::OnlyTickPoseWhenRendered;
	bUseAttachParentBound = false;
}

AWowCharacter* UWowFaceComponent::Soldier() const
{
	return Cast<AWowCharacter>(GetOwner());
}

USkeletalMeshComponent* UWowFaceComponent::Body() const
{
	return Cast<USkeletalMeshComponent>(GetAttachParent());
}

UWowFaceComponent* UWowFaceComponent::PutOn(USkeletalMeshComponent* Body)
{
	if (!Body || !Body->GetSkeletalMeshAsset() || !Body->GetWorld() || Body->GetNetMode() == NM_DedicatedServer)
	{
		return nullptr;
	}
	UWowFaceSet* Set = GetDefault<UWowFaceSettings>()->FaceSet.LoadSynchronous();
	// (A body with no such head to take off is some other art's: left as it is.)
	if (!Set || Set->Heads.IsEmpty() || Body->GetMaterialIndex(Set->Hides) == INDEX_NONE || Body->GetBoneIndex(Skull) == INDEX_NONE)
	{
		return nullptr;
	}
	// (The bare body has the same bones and clips; only the mask and its glasses are gone from it.)
	const bool bBare = Set->Bare && Set->BareOf == Body->GetSkeletalMeshAsset();
	UWowFaceComponent* C = NewObject<UWowFaceComponent>(Body->GetOwner());
	C->Faces = Set;
	C->SetupAttachment(Body);
	// (The body's own bounds: its pose is followed only while drawn, so a head's own would stay where he last was
	// seen, and a man who had stood up out of sight would come back without one.)
	C->bUseAttachParentBound = true;
	C->SetOwnerNoSee(Body->bOwnerNoSee);
	C->bCastHiddenShadow = Body->bCastHiddenShadow;
	C->PrimaryComponentTick.AddPrerequisite(Body, Body->PrimaryComponentTick);
	C->RegisterComponent();
	C->Wear(C->FaceOf());
	if (!C->GetSkeletalMeshAsset())
	{
		C->DestroyComponent();
		return nullptr;
	}
	if (bBare)
	{
		Body->SetSkeletalMesh(Set->Bare);
		return C;
	}
	// The masked head is not drawn, at any level of detail.
	const int32 Slot = Body->GetMaterialIndex(Set->Hides);
	if (const FSkeletalMeshRenderData* Data = Body->GetSkeletalMeshAsset()->GetResourceForRendering())
	{
		for (int32 L = 0; L < Data->LODRenderData.Num(); ++L)
		{
			for (int32 K = 0; K < Data->LODRenderData[L].RenderSections.Num(); ++K)
			{
				if (Data->LODRenderData[L].RenderSections[K].MaterialIndex == Slot)
				{
					Body->ShowMaterialSection(Slot, K, false, L);
				}
			}
		}
	}
	return C;
}

// The same face for the same man on every machine and in every match: by his name (a bot's too).
int32 UWowFaceComponent::FaceOf() const
{
	const APawn* P = Cast<APawn>(GetOwner());
	const APlayerState* PS = P ? P->GetPlayerState() : nullptr;
	if (!PS || PS->GetPlayerName().IsEmpty() || !Faces || Faces->Heads.IsEmpty())
	{
		return 0;
	}
	return static_cast<int32>(FCrc::StrCrc32(*PS->GetPlayerName()) % Faces->Heads.Num());
}

// His face and his shemagh once his name and team are known (they come a moment after the soldier), and again
// when they change.
void UWowFaceComponent::DressByName()
{
	const APawn* P = Cast<APawn>(GetOwner());
	const AWowPlayerState* PS = P ? P->GetPlayerState<AWowPlayerState>() : nullptr;
	if (!PS || (PS->GetPlayerName() == SeenName && PS->Team == SeenTeam))
	{
		return;
	}
	SeenName = PS->GetPlayerName();
	SeenTeam = PS->Team;
	if (!bChosen)
	{
		Wear(FaceOf());
	}
	if (!bClothChosen)
	{
		// (Of five men two have none, two wear it round the neck and one over his face.)
		const uint32 Told = FCrc::StrCrc32(*SeenName) / 31;
		const uint32 Fifth = Told % 5;
		Wrap(Fifth < 2 ? EWowShemagh::None : Fifth < 4 ? EWowShemagh::Neck : EWowShemagh::Veil, SeenTeam == 0 || SeenTeam == 1 ? SeenTeam : static_cast<int32>(Told / 5 % 2));
	}
}

void UWowFaceComponent::ChooseShemagh(EWowShemagh What, int32 Colour)
{
	bClothChosen = true;
	Wrap(What, Colour);
}

void UWowFaceComponent::Cover(const Wow::Store::Wardrobe::Choice* With)
{
	if (!With)
	{
		if (bClothChosen)
		{
			bClothChosen = false;
			SeenName.Reset();   // (looked at again in the next frame)
			SeenTeam = INDEX_NONE;
			ClothColour = INDEX_NONE;
		}
		return;
	}
	ClothColour = INDEX_NONE;   // (the set's own look first, this one's made of it)
	ChooseShemagh(EWowShemagh::Veil, 1);
	for (int32 I = 0; Cloth && I < Cloth->GetNumMaterials(); ++I)
	{
		Cloth->SetMaterial(I, WowOutfit::Shemagh(Cloth->GetMaterial(I), *With));
	}
}

void UWowFaceComponent::Wrap(EWowShemagh What, int32 Colour)
{
	USkeletalMesh* Mesh = !Faces || What == EWowShemagh::None ? nullptr : What == EWowShemagh::Veil ? Faces->Veil : Faces->Neckcloth;
	if (What == Wrapped && Colour == ClothColour)
	{
		return;
	}
	Wrapped = What;
	ClothColour = Colour;
	if (!Mesh)
	{
		if (Cloth)
		{
			Cloth->SetVisibility(false);
		}
	}
	else
	{
		if (!Cloth)
		{
			Cloth = NewObject<USkeletalMeshComponent>(GetOwner());
			Cloth->SetupAttachment(this);
			Cloth->SetCollisionEnabled(ECollisionEnabled::NoCollision);
			Cloth->SetCanEverAffectNavigation(false);
			Cloth->SetGenerateOverlapEvents(false);
			Cloth->bUseAttachParentBound = true;
			Cloth->bCastHiddenShadow = bCastHiddenShadow;
			Cloth->bUseAttachParentBound = true;
			Cloth->SetOwnerNoSee(bOwnerNoSee);
			Cloth->RegisterComponent();
			// (It has the head's own bones and goes where they go.)
			Cloth->SetLeaderPoseComponent(this);
		}
		Cloth->SetSkeletalMesh(Mesh);
		Cloth->SetVisibility(IsVisible());
		const int32 Look = Mesh->GetMaterials().IndexOfByPredicate([](const FSkeletalMaterial& M) { return M.MaterialSlotName == TEXT("Cloth"); });
		const int32 Edge = Mesh->GetMaterials().IndexOfByPredicate([](const FSkeletalMaterial& M) { return M.MaterialSlotName == TEXT("Fringe"); });
		if (Look != INDEX_NONE && Faces->ClothLooks.IsValidIndex(Colour))
		{
			Cloth->SetMaterial(Look, Faces->ClothLooks[Colour]);
		}
		if (Edge != INDEX_NONE && Faces->FringeLooks.IsValidIndex(Colour))
		{
			Cloth->SetMaterial(Edge, Faces->FringeLooks[Colour]);
		}
	}
	// A beard would stand through the cloth that is drawn over it.
	const int32 Beard = GetMaterialIndex(TEXT("Beard"));
	if (Beard != INDEX_NONE && GetSkeletalMeshAsset())
	{
		if (const FSkeletalMeshRenderData* Data = GetSkeletalMeshAsset()->GetResourceForRendering())
		{
			for (int32 L = 0; L < Data->LODRenderData.Num(); ++L)
			{
				for (int32 K = 0; K < Data->LODRenderData[L].RenderSections.Num(); ++K)
				{
					if (Data->LODRenderData[L].RenderSections[K].MaterialIndex == Beard)
					{
						ShowMaterialSection(Beard, K, What != EWowShemagh::Veil || !Mesh, L);
					}
				}
			}
		}
	}
}

void UWowFaceComponent::ChooseFace(int32 Index)
{
	bChosen = true;
	Wear(Index);
}

void UWowFaceComponent::Wear(int32 Index)
{
	if (!Faces || !Faces->Heads.IsValidIndex(Index) || !Faces->Heads[Index] || !Body() || Index == Face)
	{
		return;
	}
	Face = Index;
	Chance.Initialize(GetTypeHash(GetOwner()->GetFName()) + Index);
	NextBlink = Chance.FRandRange(0.5f, 4.f);
	Now.Reset();
	SetSkeletalMesh(Faces->Heads[Index]);
	SetAnimInstanceClass(UWowFaceAnim::StaticClass());
	const FReferenceSkeleton& Mine = GetSkeletalMeshAsset()->GetRefSkeleton();
	From.Reset();
	for (int32 K = 0; K < Mine.GetNum(); ++K)
	{
		// (The body has eyes of its own, but these are set in this head.)
		const FName Name = Mine.GetBoneName(K);
		From.Add(Name.ToString().Contains(TEXT("Eye")) ? INDEX_NONE : Body()->GetBoneIndex(Name));
	}
	HeadBone = Mine.FindBoneIndex(Skull);
	HeadRest = HeadBone == INDEX_NONE ? FTransform::Identity : FAnimationRuntime::GetComponentSpaceTransformRefPose(Mine, HeadBone);
	// (Another head's beard: hidden or shown anew.)
	const EWowShemagh Has = Wrapped;
	const int32 Colour = ClothColour;
	ClothColour = INDEX_NONE;
	if (Has != EWowShemagh::None)
	{
		Wrap(Has, Colour);
	}
}

void UWowFaceComponent::Place(TArray<FTransform, TInlineAllocator<8>>& Out) const
{
	Out.Reset();
	const USkeletalMeshComponent* B = Body();
	const USkeletalMesh* Mesh = GetSkeletalMeshAsset();
	if (!B || !Mesh || From.Num() != Mesh->GetRefSkeleton().GetNum())
	{
		return;
	}
	const TArray<FTransform>& His = B->GetComponentSpaceTransforms();
	const FReferenceSkeleton& Mine = Mesh->GetRefSkeleton();
	// (The gaze is about the head's own axes: right about up, up about right.)
	const FQuat Turn = FQuat(FVector::ZAxisVector, FMath::DegreesToRadians(-Gaze.X)) * FQuat(FVector::XAxisVector, FMath::DegreesToRadians(Gaze.Y));
	for (int32 K = 0; K < From.Num(); ++K)
	{
		const int32 Parent = Mine.GetParentIndex(K);
		if (His.IsValidIndex(From[K]))
		{
			Out.Add(His[From[K]]);
			continue;
		}
		FTransform T = Mine.GetRefBonePose()[K];
		if (Out.IsValidIndex(Parent))
		{
			// An eye: in its place, turned in the head from where it looked at rest (straight ahead).
			const FTransform Rest = T * HeadRest;
			T = T * Out[Parent];
			T.SetRotation((Out[Parent].GetRotation() * HeadRest.GetRotation().Inverse() * Turn * Rest.GetRotation()).GetNormalized());
		}
		Out.Add(T);
	}
}

FQuat UWowFaceComponent::FacingOf() const
{
	const USkeletalMeshComponent* B = Body();
	const int32 Bone = From.IsValidIndex(HeadBone) ? From[HeadBone] : INDEX_NONE;
	if (!B || !B->GetComponentSpaceTransforms().IsValidIndex(Bone))
	{
		return GetComponentQuat();
	}
	return B->GetComponentQuat() * B->GetComponentSpaceTransforms()[Bone].GetRotation() * HeadRest.GetRotation().Inverse();
}

void UWowFaceComponent::Wince(float Much)
{
	Pain = FMath::Max(Pain, FMath::Clamp(Much, 0.f, 1.f));
}

void UWowFaceComponent::Hold(FName Move, float Much)
{
	if (Move.IsNone())
	{
		Held.Reset();
	}
	else
	{
		Held.Add(Move, Much);
	}
}

void UWowFaceComponent::Set(FName Move, float To, float DeltaTime, float Rate)
{
	if (const float* H = Held.Find(Move))
	{
		To = *H;
		Rate = 0.f;
	}
	else if (!Held.IsEmpty())
	{
		To = 0.f;
	}
	float& V = Now.FindOrAdd(Move, 0.f);
	const float Was = V;
	V = Rate > 0.f ? FMath::FInterpTo(V, To, DeltaTime, Rate) : To;
	V = FMath::Abs(V) < 0.004f ? 0.f : V;
	if (V != Was)
	{
		SetMorphTarget(Move, V);
	}
}

void UWowFaceComponent::TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction)
{
	const USkeletalMeshComponent* B = Body();
	if (B && Faces)
	{
		if (B->IsVisible() != IsVisible())
		{
			SetVisibility(B->IsVisible());
			if (Cloth)
			{
				Cloth->SetVisibility(B->IsVisible() && Wrapped != EWowShemagh::None);
			}
		}
		// (The body's bounds are its own before they are this head's: set down somewhere at a stroke and standing
		// still there, the head would be looked for where he was, and not drawn.)
		if (!Bounds.Origin.Equals(B->Bounds.Origin, 12.0))
		{
			UpdateBounds();
			MarkRenderTransformDirty();
		}
		DressByName();
		if (WasRecentlyRendered(0.25f) || !Held.IsEmpty())
		{
			Live(DeltaTime);
		}
	}
	Super::TickComponent(DeltaTime, TickType, TickFunction);
}

void UWowFaceComponent::Live(float DeltaTime)
{
	const AWowCharacter* S = Soldier();
	if (!S || bStill)
	{
		return;
	}
	Clock += DeltaTime;
	if (!S->IsAlive())
	{
		// The face lets go: the lids half down, the jaw loose, the eyes where they were left.
		Dart = Wander = FVector2f::ZeroVector;
		Gaze = FVector2f(FMath::Vector2DInterpTo(FVector2D(Gaze), FVector2D(2.0, 6.0), DeltaTime, 2.f));
		float Slack = 0.f;
		for (const TPair<FName, float>& M : TMap<FName, float>{{BlinkL, 0.52f}, {BlinkR, 0.46f}, {Jaw, 0.34f}, {Hurts, 0.f}, {Squint, 0.f}, {Wide, 0.f}, {BrowDown, 0.f}, {Press, 0.f}, {LookUp, 0.f}, {LookDown, 0.f}})
		{
			Set(M.Key, M.Value, DeltaTime, 3.5f);
			Slack = FMath::Max(Slack, FMath::Abs(Now[M.Key] - M.Value));
		}
		bStill = Slack < 0.01f && Held.IsEmpty();
		return;
	}
	const UWowVitalsComponent* V = S->GetVitals();
	const float Health = V ? V->GetHealth() : 100.f, Whole = V ? FMath::Max(1.f, V->GetMaxHealth()) : 100.f;
	if (SeenHealth >= 0.f && Health < SeenHealth - 0.5f)
	{
		Wince(0.55f + 2.f * (SeenHealth - Health) / Whole);
	}
	SeenHealth = Health;
	Pain = FMath::Max(0.f, Pain - DeltaTime * 0.9f);
	if (GetPredictedLODLevel() > FarLevel && Held.IsEmpty())
	{
		Gaze = FVector2f::ZeroVector;
		return;
	}
	Look(DeltaTime);

	const UWowWeaponComponent* W = S->GetWeapon();
	const bool bPlayerHere = S->IsLocallyControlled();
	const float Aims = W && (bPlayerHere || S->HasAuthority()) ? W->AdsAmount() : 0.f;
	const float Low = 1.f - FMath::SmoothStep(0.15f, 0.5f, Health / Whole);
	const float Pace = static_cast<float>(S->GetVelocity().Size2D());
	Spent = FMath::FInterpTo(Spent, FMath::SmoothStep(380.f, 560.f, Pace), DeltaTime, Pace > 380.f ? 0.35f : 0.15f);

	// The lids.
	if (Blinking < 0.f)
	{
		NextBlink -= DeltaTime;
		if (NextBlink <= 0.f)
		{
			Blinking = 0.f;
			// (Seldomer down the sights; sometimes twice at once.)
			NextBlink = Chance.FRand() < 0.14f ? 0.12f : Chance.FRandRange(2.2f, 5.5f) * (1.f + Aims);
		}
	}
	float Lids = 0.f;
	if (Blinking >= 0.f)
	{
		Blinking += DeltaTime;
		const float Up = Blinking - Falls - Stays;
		Lids = Blinking < Falls ? FMath::SmoothStep(0.f, 1.f, Blinking / Falls) : Up < 0.f ? 1.f : 1.f - FMath::SmoothStep(0.f, 1.f, Up / Rises);
		Blinking = Up > Rises ? -1.f : Blinking;
	}
	const float Hurt = FMath::Max(Pain, Low * (0.32f + 0.14f * FMath::Sin(Clock * 1.7f)));
	const float Shut = FMath::SmoothStep(0.55f, 1.f, Pain) * 0.75f;
	// (A pose already narrows the lids: together never past closed.)
	Set(BlinkL, FMath::Clamp(FMath::Max3(Lids, Shut, Aims * 0.62f), 0.f, 1.f - 0.25f * Hurt), DeltaTime, 0.f);
	Set(BlinkR, FMath::Clamp(FMath::Max(Lids, Shut), 0.f, 1.f - 0.25f * Hurt), DeltaTime, 0.f);
	Set(Squint, FMath::Max(Aims * 0.55f, 0.12f) * (1.f - Hurt), DeltaTime, 9.f);
	Set(BrowDown, FMath::Max(Aims * 0.5f, 0.15f) * (1.f - Hurt), DeltaTime, 9.f);
	Set(LookUp, FMath::Clamp(Gaze.Y / Upward, 0.f, 1.f), DeltaTime, 0.f);
	Set(LookDown, FMath::Clamp(-Gaze.Y / Upward, 0.f, 1.f), DeltaTime, 0.f);
	Set(Hurts, Hurt, DeltaTime, Hurt > Now.FindRef(Hurts) ? 26.f : 6.f);
	// Breath through the mouth after a run; lips set when he aims.
	const float Breath = 0.5f + 0.5f * FMath::Sin(Clock * FMath::Lerp(1.5f, 6.5f, Spent));
	float Open = Spent * (0.14f + 0.2f * Breath) * (1.f - Aims) * (1.f - Hurt);
	if (bSpeaks)
	{
		// (Some five syllables a second, never two alike, a breath between the phrases.)
		const float Phrase = FMath::SmoothStep(-0.75f, -0.45f, FMath::Sin(Clock * 1.9f) + 0.35f * FMath::Sin(Clock * 0.83f));
		Open = FMath::Max(Open, Phrase * (0.06f + 0.30f * FMath::Square(FMath::Sin(Clock * 15.3f + 1.4f * FMath::Sin(Clock * 6.1f))) * (0.65f + 0.35f * FMath::Sin(Clock * 4.7f))));
	}
	Set(Jaw, Open, DeltaTime, bSpeaks ? 24.f : 12.f);
	Set(Press, bSpeaks ? 0.f : FMath::Max(Aims * 0.5f, 0.12f) * (1.f - Spent) * (1.f - Hurt), DeltaTime, 7.f);
	Set(Wide, 0.f, DeltaTime, 6.f);
}

// The eyes go where he aims, whatever way the stock has his head; off the sights they stray and come back.
void UWowFaceComponent::Look(float DeltaTime)
{
	const AWowCharacter* S = Soldier();
	const USkeletalMeshComponent* B = Body();
	const int32 Bone = From.IsValidIndex(HeadBone) ? From[HeadBone] : INDEX_NONE;
	if (!B->GetComponentSpaceTransforms().IsValidIndex(Bone))
	{
		return;
	}
	const float Aims = S->GetWeapon() && (S->IsLocallyControlled() || S->HasAuthority()) ? S->GetWeapon()->AdsAmount() : 0.f;
	NextDart -= DeltaTime;
	NextWander -= DeltaTime;
	if (NextDart <= 0.f)
	{
		NextDart = Chance.FRandRange(0.25f, 1.3f);
		Dart = FVector2f(Chance.FRandRange(-1.8f, 1.8f), Chance.FRandRange(-1.f, 1.f));
	}
	if (NextWander <= 0.f)
	{
		const bool bAway = Wander.IsZero() && Chance.FRand() < 0.6f;
		NextWander = bAway ? Chance.FRandRange(0.5f, 1.6f) : Chance.FRandRange(1.2f, 4.f);
		Wander = bAway ? FVector2f(Chance.FRandRange(-20.f, 20.f), Chance.FRandRange(-6.f, 5.f)) : FVector2f::ZeroVector;
	}
	const FQuat Head = B->GetComponentSpaceTransforms()[Bone].GetRotation() * HeadRest.GetRotation().Inverse();
	const FVector Ahead = B->GetComponentTransform().InverseTransformVectorNoScale(S->GetBaseAimRotation().Vector());
	const FVector In = Head.UnrotateVector(Ahead);
	// (The face looks along +Y, and its left is +X.)
	FVector2f To(static_cast<float>(FMath::RadiansToDegrees(FMath::Atan2(-In.X, In.Y))), static_cast<float>(FMath::RadiansToDegrees(FMath::Asin(FMath::Clamp(In.Z, -1.0, 1.0)))));
	// (Far behind him he does not look at all: straight ahead.)
	To *= 1.f - FMath::SmoothStep(80.f, 120.f, FMath::Abs(To.X));
	To += (Dart + Wander) * (1.f - 0.85f * Aims);
	To = FVector2f(FMath::Clamp(To.X, -Aside, Aside), FMath::Clamp(To.Y, -Upward, Upward));
	// (An eye does not glide: it is there in a few hundredths of a second.)
	Gaze = FMath::Lerp(Gaze, To, 1.f - FMath::Exp(-38.f * DeltaTime));
}
