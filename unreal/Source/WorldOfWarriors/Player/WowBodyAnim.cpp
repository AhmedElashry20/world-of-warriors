#include "Player/WowBodyAnim.h"

#include "Animation/AnimSequence.h"
#include "Animation/AttributesRuntime.h"
#include "Engine/SkeletalMesh.h"

namespace
{
	using Wow::Place;
	using Wow::Quat;

	// A bone's place in the mesh's own space, or in its parent's, and the rules' (metres, Y up, he looks
	// along -Z as the mesh does along -Y): the same mirroring for every bone, so it can be done in place.
	Place ToRules(const FTransform& T)
	{
		const FVector P = T.GetTranslation();
		const FQuat Q = T.GetRotation();
		return {Quat{-Q.X, -Q.Z, -Q.Y, Q.W}, {P.X / 100.0, P.Z / 100.0, P.Y / 100.0}};
	}
	FTransform ToUnreal(const Place& P, double Size = 1.0)
	{
		return FTransform(FQuat(-P.Q.X, -P.Q.Z, -P.Q.Y, P.Q.W), FVector(P.P.X, P.P.Z, P.P.Y) * 100.0, FVector(Size));
	}
}

TSharedPtr<const Wow::Body::Rig> FWowBody::Learn(const USkeletalMesh* Mesh)
{
	check(IsInGameThread());
	static TMap<TWeakObjectPtr<const USkeletalMesh>, TSharedPtr<const Wow::Body::Rig>> Known;
	if (const TSharedPtr<const Wow::Body::Rig>* K = Known.Find(Mesh))
	{
		return *K;
	}
	const FReferenceSkeleton& Bones = Mesh->GetRefSkeleton();
	std::vector<std::string> Names;
	std::vector<int> Parents;
	std::vector<Place> Rest;
	for (int32 I = 0; I < Bones.GetRawBoneNum(); ++I)
	{
		Names.push_back(TCHAR_TO_UTF8(*Bones.GetBoneName(I).ToString()));
		Parents.push_back(Bones.GetParentIndex(I));
		Rest.push_back(ToRules(Bones.GetRefBonePose()[I]));
	}
	const TSharedRef<Wow::Body::Rig> Rig = MakeShared<Wow::Body::Rig>();
	return Known.Add(Mesh, Rig->Learn(Names, Parents, Rest) ? TSharedPtr<const Wow::Body::Rig>(Rig) : nullptr);
}

void FWowBodyProxy::PreUpdate(UAnimInstance* In, float DeltaSeconds)
{
	FWowLookProxy::PreUpdate(In, DeltaSeconds);
	const UWowBodyAnim* A = CastChecked<UWowBodyAnim>(In);
	Body = A->Body;
	Fall = A->Fall;
	bTurned = A->bTurned;
}

bool FWowBodyProxy::Evaluate(FPoseContext& Output)
{
	if (!FWowLookProxy::Evaluate(Output))
	{
		return false;
	}
	const FBoneContainer& Bones = Output.Pose.GetBoneContainer();
	const auto Straighten = [this](Place& Root)
	{
		if (bTurned)
		{
			Root = {Quat{0.0, 1.0, 0.0, 0.0} * Root.Q, {}};
		}
	};
	if (!Body || !Body->Rig)
	{
		FTransform& Root = Output.Pose[FCompactPoseBoneIndex(0)];
		Place P = ToRules(Root);
		Straighten(P);
		Root = ToUnreal(P);
		return true;
	}
	// Every bone of the mesh, those this level of detail leaves out at rest.
	const Wow::Body::Rig& Rig = *Body->Rig;
	std::vector<Place> Pose = Rig.Rest;
	for (const FCompactPoseBoneIndex I : Output.Pose.ForEachBoneIndex())
	{
		Pose[static_cast<size_t>(Bones.MakeMeshPoseIndex(I).GetInt())] = ToRules(Output.Pose[I]);
	}
	Straighten(Pose[0]);
	Body->Mover.Solve(Rig, Pose);
	if (Fall.Clip && Fall.Weight > 0.f)
	{
		FCompactPose Falling;
		Falling.SetBoneContainer(&Bones);
		FBlendedCurve Curve;
		Curve.InitFrom(Bones);
		UE::Anim::FStackAttributeContainer None;
		FAnimationPoseData Data(Falling, Curve, None);
		Fall.Clip->GetAnimationPose(Data, FAnimExtractContext(static_cast<double>(Fall.Time), false));
		for (const FCompactPoseBoneIndex I : Falling.ForEachBoneIndex())
		{
			Place P = ToRules(Falling[I]);
			if (I.GetInt() == 0 && bTurned)
			{
				// (Here its root's way goes with it: he staggers as he falls.)
				P = Place{Quat{0.0, 1.0, 0.0, 0.0}, {}} * P;
			}
			Place& Own = Pose[static_cast<size_t>(Bones.MakeMeshPoseIndex(I).GetInt())];
			Own = Own.Toward(P, Fall.Weight);
		}
	}
	for (const FCompactPoseBoneIndex I : Output.Pose.ForEachBoneIndex())
	{
		const int32 B = Bones.MakeMeshPoseIndex(I).GetInt();
		// (The weapon hangs on its bone, and is drawn at the size its bone says.)
		Output.Pose[I] = ToUnreal(Pose[static_cast<size_t>(B)], B == Rig.Weapon ? Body->Mover.WeaponSize : 1.0);
	}
	return true;
}
