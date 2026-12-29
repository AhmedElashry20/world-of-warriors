#include "Player/WowDeathView.h"

#include "Audio/WowSoundSubsystem.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Fx/WowFxSubsystem.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"

namespace
{
	// How far from `From` towards `To` the camera may go before something solid.
	FVector Reach(const UWorld* World, const FVector& From, const FVector& To)
	{
		FHitResult Hit;
		FCollisionQueryParams Params(SCENE_QUERY_STAT(WowDeathCamera), false);
		if (World->SweepSingleByObjectType(Hit, From, To, FQuat::Identity, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects),
				FCollisionShape::MakeSphere(14.f), Params))
		{
			return Hit.bStartPenetrating ? From : FVector(Hit.Location);
		}
		return To;
	}

	int32 TeamOf(const AWowCharacter* C)
	{
		const AWowPlayerState* PS = C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
		return PS ? PS->Team : -1;
	}
}

UWowDeathView::UWowDeathView()
{
	PrimaryComponentTick.bCanEverTick = true;
	// After the bodies have moved this frame.
	PrimaryComponentTick.TickGroup = TG_PostPhysics;
}

APlayerController* UWowDeathView::Owner() const
{
	APlayerController* PC = Cast<APlayerController>(GetOwner());
	return PC && PC->IsLocalController() ? PC : nullptr;
}

void UWowDeathView::EndPlay(const EEndPlayReason::Type Reason)
{
	EndReplay();
	Super::EndPlay(Reason);
}

void UWowDeathView::NoteShots(const UWorld* World, const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends)
{
	const AWowPlayerController* PC = World && World->GetNetMode() != NM_DedicatedServer ? Cast<AWowPlayerController>(World->GetFirstPlayerController()) : nullptr;
	if (UWowDeathView* Me = PC && PC->IsLocalController() ? PC->GetDeathView() : nullptr)
	{
		Me->Shots.Add({World->GetTimeSeconds(), Shooter, From, Ends});
	}
}

void UWowDeathView::Died(AWowCharacter* Me, AWowCharacter* By, FName With, bool bHead)
{
	if (!Owner() || !Me)
	{
		return;
	}
	Now = EStage::Falling;
	DiedAt = StageAt = GetWorld()->GetTimeSeconds();
	Mine = Me;
	KilledBy = By != Me ? By : nullptr;
	Weapon = With;
	bHeadshot = bHead;
	FellAt = Me->EyeLocation();
	FellLook = Owner()->GetControlRotation();
	bCameraSet = false;
	AloneSince = -1.0;
}

void UWowDeathView::TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* ThisTickFunction)
{
	Super::TickComponent(DeltaTime, TickType, ThisTickFunction);
	APlayerController* PC = Owner();
	if (!PC || GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	const double Clock = GetWorld()->GetTimeSeconds();
	if (Clock >= RecordAt)
	{
		RecordAt = Clock + Every;
		Record();
	}
	if (Now == EStage::None)
	{
		return;
	}
	// Back in the fight: the eyes are the new soldier's.
	const AWowCharacter* Body = PC->GetPawn<AWowCharacter>();
	if (Body && Body->IsAlive() && Body != Mine.Get())
	{
		Leave();
		return;
	}
	const double Since = Clock - DiedAt;
	if (Now == EStage::Falling)
	{
		// Out of the eye, back and up: the soldier is seen going down.
		const AWowCharacter* Fallen = Mine.Get();
		const USkeletalMeshComponent* Mesh = Fallen ? Fallen->GetMesh() : nullptr;
		const FVector Lies = Mesh && Mesh->GetSkeletalMeshAsset() ? FVector(Mesh->Bounds.Origin) : FellAt - FVector(0.0, 0.0, 120.0);
		const FRotator Level(0.0, FellLook.Yaw + 9.0 * FMath::Max(0.0, Since - FallTime), 0.0);
		const FVector Out = Reach(GetWorld(), FellAt, FellAt + Level.RotateVector(FVector(-210.0, 70.0, 45.0)));
		const double K = FMath::SmoothStep(0.0, 1.0, FMath::Clamp(Since / 0.5, 0.0, 1.0));
		const FVector At = FMath::Lerp(FellAt, Out, K);
		const FQuat Turn = FQuat::Slerp(FellLook.Quaternion(), (Lies - At).Rotation().Quaternion(), K);
		Camera(At, Turn.Rotator(), 80.f);
		// (Not from inside his own helmet: he is seen once the camera is clear of him.)
		if (AWowCharacter* Own = Mine.Get())
		{
			if (FVector::Dist(At, FellAt) < Clearance)
			{
				PC->HiddenActors.AddUnique(Own);
			}
			else
			{
				PC->HiddenActors.Remove(Own);
			}
		}
		if (Since >= FallTime && Since < FallTime + 0.5 && KilledBy.IsValid() && Tracks.Contains(KilledBy) && Tracks.Contains(Mine))
		{
			StartReplay();
		}
		else if (Since > 4.0)
		{
			Target = NextToWatch(nullptr);
			Now = Target.IsValid() ? EStage::Watching : Now;
			bCameraSet = false;
		}
		return;
	}
	if (Now == EStage::Replay)
	{
		const double Was = PlayedTo;
		PlayedTo = DiedAt - Before + (Clock - StageAt);
		if (PlayedTo > DiedAt + After || !KilledBy.IsValid())
		{
			EndReplay();
			Now = EStage::Falling;
			return;
		}
		// The shots of those moments again.
		for (const FShots& S : Shots)
		{
			const AWowCharacter* Shooter = S.Shooter.Get();
			if (S.Time > Was && S.Time <= PlayedTo && Shooter)
			{
				if (UWowFxSubsystem* Fx = GetWorld()->GetSubsystem<UWowFxSubsystem>())
				{
					Fx->Volley(Shooter, S.From, S.Ends);
				}
				const Wow::WeaponData* Data = Shooter->GetWeapon() ? Shooter->GetWeapon()->HeldData() : nullptr;
				if (UWowSoundSubsystem* Sounds = Data ? GetWorld()->GetSubsystem<UWowSoundSubsystem>() : nullptr)
				{
					Sounds->Volley(Shooter, S.From, S.Ends, *Data);
				}
			}
		}
		StepReplay(PlayedTo);
		return;
	}
	StepWatching(DeltaTime);
}

void UWowDeathView::Record()
{
	const double Clock = GetWorld()->GetTimeSeconds();
	const APlayerController* PC = Owner();
	const FVector Here = PC->PlayerCameraManager ? PC->PlayerCameraManager->GetCameraLocation() : FVector::ZeroVector;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		AWowCharacter* C = *It;
		USkeletalMeshComponent* Mesh = C->GetMesh();
		const USkeletalMesh* Asset = Mesh ? Mesh->GetSkeletalMeshAsset() : nullptr;
		if (!Asset || FVector::DistSquared(C->GetActorLocation(), Here) > FMath::Square(Near) || C->DropPhase() != Wow::Drop::Phase::Ground)
		{
			continue;
		}
		// Posed though this player is not looking at it: its killer is mostly behind him.
		Mesh->VisibilityBasedAnimTickOption = EVisibilityBasedAnimTickOption::AlwaysTickPoseAndRefreshBones;
		const TArray<FTransform>& Pose = Mesh->GetComponentSpaceTransforms();
		const FReferenceSkeleton& Bones = Asset->GetRefSkeleton();
		if (Pose.Num() == 0 || Pose.Num() != Bones.GetNum())
		{
			continue;
		}
		FMoment M;
		M.Time = Clock;
		M.Mesh = Mesh->GetComponentTransform();
		M.Bones.SetNumUninitialized(Pose.Num());
		for (int32 I = 0; I < Pose.Num(); ++I)
		{
			const int32 Up = Bones.GetParentIndex(I);
			M.Bones[I] = FTransform3f(Up >= 0 ? Pose[I].GetRelativeTransform(Pose[Up]) : Pose[I]);
		}
		M.Eye = C->EyeLocation();
		M.Look = C->GetBaseAimRotation();
		M.bAlive = C->IsAlive();
		Tracks.FindOrAdd(C).Moments.Add(MoveTemp(M));
	}
	for (auto It = Tracks.CreateIterator(); It; ++It)
	{
		TArray<FMoment>& All = It->Value.Moments;
		int32 Old = 0;
		while (Old < All.Num() && Clock - All[Old].Time > Keep)
		{
			++Old;
		}
		All.RemoveAt(0, Old);
		if (All.IsEmpty() || !It->Key.IsValid())
		{
			It.RemoveCurrent();
		}
	}
	Shots.RemoveAll([Clock](const FShots& S) { return Clock - S.Time > Keep; });
}

bool UWowDeathView::MakeStandIn(AWowCharacter* Of)
{
	USkeletalMeshComponent* From = Of->GetMesh();
	FActorSpawnParameters Params;
	Params.ObjectFlags |= RF_Transient;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	AActor* Actor = GetWorld()->SpawnActor<AActor>(AActor::StaticClass(), From->GetComponentTransform(), Params);
	if (!Actor)
	{
		return false;
	}
	UPoseableMeshComponent* Body = NewObject<UPoseableMeshComponent>(Actor);
	Actor->SetRootComponent(Body);
	Body->SetSkinnedAssetAndUpdate(From->GetSkeletalMeshAsset());
	for (int32 I = 0; I < From->GetNumMaterials(); ++I)
	{
		Body->SetMaterial(I, From->GetMaterial(I));
	}
	Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Body->RegisterComponent();
	// What hangs on it: the weapon, the helmet, whatever the look has put there.
	TArray<USceneComponent*> Parts;
	From->GetChildrenComponents(true, Parts);
	TMap<const USceneComponent*, USceneComponent*> Copies;
	Copies.Add(From, Body);
	for (USceneComponent* Part : Parts)
	{
		USceneComponent* const* Holder = Copies.Find(Part->GetAttachParent());
		if (!Holder || Part->IsEditorOnly())
		{
			continue;
		}
		USceneComponent* Copy = nullptr;
		if (const USkeletalMeshComponent* Skinned = Cast<USkeletalMeshComponent>(Part))
		{
			USkeletalMeshComponent* S = NewObject<USkeletalMeshComponent>(Actor);
			S->SetSkeletalMeshAsset(Skinned->GetSkeletalMeshAsset());
			for (int32 I = 0; I < Skinned->GetNumMaterials(); ++I)
			{
				S->SetMaterial(I, Skinned->GetMaterial(I));
			}
			// (A piece worn on the same bones moves with them; one hung on a socket keeps its own shape.)
			if (Skinned->LeaderPoseComponent.IsValid() || Part->GetAttachSocketName().IsNone())
			{
				S->SetLeaderPoseComponent(Body);
			}
			S->SetCollisionEnabled(ECollisionEnabled::NoCollision);
			S->SetRelativeTransform(Part->GetRelativeTransform());
			Copy = S;
		}
		else
		{
			Copy = DuplicateObject<USceneComponent>(Part, Actor);
		}
		Copy->SetupAttachment(*Holder, Part->GetAttachSocketName());
		Copy->SetVisibility(Part->GetVisibleFlag());
		if (UPrimitiveComponent* P = Cast<UPrimitiveComponent>(Copy))
		{
			P->SetOwnerNoSee(false);
			P->SetOnlyOwnerSee(false);
			P->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::None);
		}
		Copy->RegisterComponent();
		Copies.Add(Part, Copy);
	}
	StandIns.Add(Of, {Actor, Body});
	return true;
}

void UWowDeathView::StartReplay()
{
	APlayerController* PC = Owner();
	Now = EStage::Replay;
	StageAt = GetWorld()->GetTimeSeconds();
	PlayedTo = DiedAt - Before;
	bCameraSet = false;
	for (const TPair<TWeakObjectPtr<AWowCharacter>, FTrack>& T : Tracks)
	{
		AWowCharacter* C = T.Key.Get();
		if (C && C->GetMesh() && C->GetMesh()->GetSkeletalMeshAsset())
		{
			MakeStandIn(C);
		}
	}
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		PC->HiddenActors.AddUnique(*It);
	}
	StepReplay(PlayedTo);
}

void UWowDeathView::StepReplay(double Clock)
{
	for (const TPair<TWeakObjectPtr<AWowCharacter>, FStandIn>& S : StandIns)
	{
		UPoseableMeshComponent* Body = S.Value.Body.Get();
		const FTrack* T = Tracks.Find(S.Key);
		if (!Body)
		{
			continue;
		}
		int32 Next = 0;
		while (T && Next < T->Moments.Num() && T->Moments[Next].Time < Clock)
		{
			++Next;
		}
		const bool bThere = T && T->Moments.Num() > 0 && Next < T->Moments.Num() && T->Moments[FMath::Max(0, Next - 1)].Time - Clock < 0.2;
		S.Value.Actor->SetActorHiddenInGame(!bThere);
		if (!bThere)
		{
			continue;
		}
		const FMoment& B = T->Moments[Next];
		const FMoment& A = T->Moments[FMath::Max(0, Next - 1)];
		const double K = B.Time > A.Time ? FMath::Clamp((Clock - A.Time) / (B.Time - A.Time), 0.0, 1.0) : 1.0;
		// (Back at a start between two moments: not flown across the map.)
		const bool bFar = FVector::DistSquared(A.Mesh.GetLocation(), B.Mesh.GetLocation()) > FMath::Square(300.0);
		FTransform Mesh;
		Mesh.Blend(A.Mesh, B.Mesh, bFar ? 1.0 : K);
		Body->SetWorldTransform(Mesh);
		if (A.Bones.Num() == B.Bones.Num() && Body->BoneSpaceTransforms.Num() == B.Bones.Num())
		{
			for (int32 I = 0; I < B.Bones.Num(); ++I)
			{
				FTransform3f Bone;
				Bone.Blend(A.Bones[I], B.Bones[I], static_cast<float>(K));
				Body->BoneSpaceTransforms[I] = FTransform(Bone);
			}
			Body->RefreshBoneTransforms();
			Body->UpdateComponentToWorld();
		}
		if (S.Key == KilledBy)
		{
			// Where the killer aims, but the one he kills is never out of the picture: he may have
			// turned to him only at the last moment.
			const FVector Eye = FMath::Lerp(A.Eye, B.Eye, K);
			FRotator Look = FQuat::Slerp(A.Look.Quaternion(), B.Look.Quaternion(), K).Rotator();
			if (const FStandIn* Him = StandIns.Find(Mine); Him && Him->Body.IsValid())
			{
				const FRotator To = (Him->Body->GetComponentLocation() + FVector(0.0, 0.0, 90.0) - Eye).Rotation();
				Look.Yaw = To.Yaw + FMath::Clamp(FRotator::NormalizeAxis(Look.Yaw - To.Yaw), -9.0, 9.0);
				Look.Pitch = To.Pitch + FMath::Clamp(FRotator::NormalizeAxis(Look.Pitch - To.Pitch), -7.0, 7.0);
			}
			LookFrom(Eye, Look, FVector(-190.0, 78.0, 38.0), 72.f, GetWorld()->GetDeltaSeconds(), 14.0);
		}
	}
}

void UWowDeathView::EndReplay()
{
	for (const TPair<TWeakObjectPtr<AWowCharacter>, FStandIn>& S : StandIns)
	{
		if (AActor* A = S.Value.Actor.Get())
		{
			A->Destroy();
		}
	}
	StandIns.Reset();
	if (APlayerController* PC = Cast<APlayerController>(GetOwner()))
	{
		PC->HiddenActors.RemoveAll([](const AActor* A) { return !A || A->IsA<AWowCharacter>(); });
	}
}

AWowCharacter* UWowDeathView::NextToWatch(const AWowCharacter* From) const
{
	// Mates in the order the world has them, starting after the one watched; else the other side.
	const int32 Team = TeamOf(Mine.Get()) >= 0 ? TeamOf(Mine.Get()) : (Owner() && Owner()->PlayerState ? Cast<AWowPlayerState>(Owner()->PlayerState)->Team : -1);
	for (const bool bMates : {true, false})
	{
		if (!bMates && KilledBy.IsValid() && KilledBy->IsAlive() && From != KilledBy.Get())
		{
			return KilledBy.Get();
		}
		AWowCharacter* First = nullptr;
		bool bPast = From == nullptr;
		for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
		{
			if (*It == From)
			{
				bPast = true;
				continue;
			}
			if (!It->IsAlive() || *It == Mine.Get() || (TeamOf(*It) == Team) != bMates)
			{
				continue;
			}
			if (bPast)
			{
				return *It;
			}
			First = First ? First : *It;
		}
		if (First || (From && From->IsAlive() && (TeamOf(From) == Team) == bMates))
		{
			return First ? First : const_cast<AWowCharacter*>(From);
		}
	}
	return nullptr;
}

void UWowDeathView::StepWatching(float DeltaTime)
{
	APlayerController* PC = Owner();
	const bool bFire = PC->IsInputKeyDown(EKeys::LeftMouseButton) || PC->IsInputKeyDown(EKeys::Gamepad_RightTrigger);
	const bool bNext = bFire && !bFireWas;
	bFireWas = bFire;
	if (bNext || !Target.IsValid() || !Target->IsAlive())
	{
		// (A moment on the one who has just fallen before the next.)
		const double Clock = GetWorld()->GetTimeSeconds();
		AloneSince = AloneSince < 0.0 ? Clock : AloneSince;
		if (bNext || !Target.IsValid() || Clock - AloneSince > 1.5)
		{
			Target = NextToWatch(Target.Get());
			AloneSince = -1.0;
			bCameraSet = false;
		}
	}
	else
	{
		AloneSince = -1.0;
	}
	if (const AWowCharacter* C = Target.Get())
	{
		LookFrom(C->EyeLocation(), C->GetBaseAimRotation(), FVector(-240.0, 55.0, 35.0), 80.f, DeltaTime, 10.0);
	}
}

void UWowDeathView::LookFrom(const FVector& Eye, const FRotator& Look, const FVector& Offset, float Fov, float DeltaTime, double Ease)
{
	FRotator Turn(FMath::Clamp(FRotator::NormalizeAxis(Look.Pitch), -60.0, 45.0), Look.Yaw, 0.0);
	if (bCameraSet && View)
	{
		Turn = FMath::RInterpTo(View->GetActorRotation(), Turn, DeltaTime, static_cast<float>(Ease));
	}
	// Out to the shoulder first, then back: a wall behind does not put the head in the middle.
	const FVector Side = Reach(GetWorld(), Eye, Eye + FRotator(0.0, Turn.Yaw, 0.0).RotateVector(FVector(0.0, Offset.Y, Offset.Z)));
	const FVector At = Reach(GetWorld(), Side, Side + Turn.RotateVector(FVector(Offset.X, 0.0, 0.0)));
	Camera(At, Turn, Fov);
}

void UWowDeathView::Camera(const FVector& At, const FRotator& Turn, float Fov)
{
	if (!IsValid(View))
	{
		FActorSpawnParameters Params;
		Params.ObjectFlags |= RF_Transient;
		View = GetWorld()->SpawnActor<ACameraActor>(ACameraActor::StaticClass(), At, Turn, Params);
		if (!View)
		{
			return;
		}
		View->GetCameraComponent()->bConstrainAspectRatio = false;
	}
	View->SetActorLocationAndRotation(At, Turn);
	View->GetCameraComponent()->SetFieldOfView(Fov);
	bCameraSet = true;
	APlayerController* PC = Owner();
	if (PC && PC->GetViewTarget() != View)
	{
		PC->SetViewTarget(View);
	}
}

void UWowDeathView::Leave()
{
	EndReplay();
	Now = EStage::None;
	Mine.Reset();
	KilledBy.Reset();
	Target.Reset();
	bCameraSet = false;
	APlayerController* PC = Owner();
	if (PC && PC->GetPawn() && PC->GetViewTarget() != PC->GetPawn())
	{
		PC->SetViewTarget(PC->GetPawn());
	}
}
