#include "Player/WowLookAnim.h"

#include "Animation/AnimSequence.h"
#include "Animation/AttributesRuntime.h"
#include "AnimationRuntime.h"
#include "Combat/WowMedView.h"

void FWowLookProxy::PreUpdate(UAnimInstance* In, float DeltaSeconds)
{
	FAnimInstanceProxy::PreUpdate(In, DeltaSeconds);
	Play = CastChecked<UWowLookAnim>(In)->Play;
	Med = CastChecked<UWowLookAnim>(In)->Med;
}

bool FWowLookProxy::Evaluate_WithRoot(FPoseContext& Output, FAnimNode_Base* InRootNode)
{
	const bool bDone = FAnimInstanceProxy::Evaluate_WithRoot(Output, InRootNode);
	if (bDone && Med)
	{
		Med->Lay(Output.Pose);
	}
	return bDone;
}

namespace
{
	void Pose(const UAnimSequence& Clip, float Time, FCompactPose& Bones, FBlendedCurve& Curve, UE::Anim::FStackAttributeContainer& Attributes)
	{
		FAnimationPoseData Data(Bones, Curve, Attributes);
		Clip.GetAnimationPose(Data, FAnimExtractContext(static_cast<double>(Time), false));
	}
}

bool FWowLookProxy::Evaluate(FPoseContext& Output)
{
	const FBoneContainer& Bones = Output.Pose.GetBoneContainer();
	TArray<FCompactPose, TInlineAllocator<12>> Poses;
	TArray<FBlendedCurve, TInlineAllocator<12>> Curves;
	TArray<UE::Anim::FStackAttributeContainer, TInlineAllocator<12>> Attributes;
	TArray<float, TInlineAllocator<12>> Weights;
	float Sum = 0.f;
	for (const FWowClip& C : Play.Clips)
	{
		Sum += C.Clip ? C.Weight : 0.f;
	}
	if (Sum <= UE_KINDA_SMALL_NUMBER)
	{
		Output.ResetToRefPose();
		return true;
	}
	for (const FWowClip& C : Play.Clips)
	{
		if (!C.Clip || C.Weight <= 0.f)
		{
			continue;
		}
		FCompactPose& P = Poses.AddDefaulted_GetRef();
		P.SetBoneContainer(&Bones);
		FBlendedCurve& Curve = Curves.AddDefaulted_GetRef();
		Curve.InitFrom(Bones);
		Pose(*C.Clip, C.Time, P, Curve, Attributes.AddDefaulted_GetRef());
		Weights.Add(C.Weight / Sum);
	}
	FAnimationPoseData Out(Output);
	FAnimationRuntime::BlendPosesTogether(Poses, Curves, Attributes, Weights, Out);
	if (!Play.Whole.Equals(FTransform::Identity))
	{
		FTransform& Root = Output.Pose[FCompactPoseBoneIndex(0)];
		Root = Root * Play.Whole;
	}

	const bool bAim = Play.Level && Play.Aimed && Play.AimBy > 0.001f;
	const bool bOver = Play.Over.Clip && Play.Over.Weight > 0.001f;
	if (!bAim && !bOver)
	{
		return true;
	}
	FCompactPose A, B;
	FBlendedCurve Curve;
	A.SetBoneContainer(&Bones);
	B.SetBoneContainer(&Bones);
	Curve.InitFrom(Bones);
	UE::Anim::FStackAttributeContainer None;
	// Which bones are the upper body's: the one it begins at and all under it (parents come first).
	TArray<bool, TInlineAllocator<160>> Upper;
	Upper.SetNumZeroed(Output.Pose.GetNumBones());
	const FReferenceSkeleton& Names = Bones.GetReferenceSkeleton();
	for (const FCompactPoseBoneIndex I : Output.Pose.ForEachBoneIndex())
	{
		const FCompactPoseBoneIndex Parent = Bones.GetParentBoneIndex(I);
		Upper[I.GetInt()] = Play.UpperFrom.IsNone() || (Parent.IsValid() && Upper[Parent.GetInt()])
			|| Names.GetBoneName(Bones.MakeMeshPoseIndex(I).GetInt()) == Play.UpperFrom;
	}
	if (bOver)
	{
		Pose(*Play.Over.Clip, Play.Over.Time, A, Curve, None);
		for (const FCompactPoseBoneIndex I : Output.Pose.ForEachBoneIndex())
		{
			if (Upper[I.GetInt()])
			{
				Output.Pose[I].BlendWith(A[I], Play.Over.Weight);
			}
		}
	}
	if (bAim)
	{
		Pose(*Play.Level, 0.f, A, Curve, None);
		Pose(*Play.Aimed, 0.f, B, Curve, None);
		for (const FCompactPoseBoneIndex I : Output.Pose.ForEachBoneIndex())
		{
			if (Upper[I.GetInt()])
			{
				const FQuat Turn = FQuat::Slerp(FQuat::Identity, B[I].GetRotation() * A[I].GetRotation().Inverse(), Play.AimBy);
				Output.Pose[I].SetRotation((Turn * Output.Pose[I].GetRotation()).GetNormalized());
				Output.Pose[I].AddToTranslation((B[I].GetTranslation() - A[I].GetTranslation()) * Play.AimBy);
			}
		}
	}
	return true;
}
