#include "WowSoldierLibrary.h"

#include "Engine/SkeletalMesh.h"
#include "PhysicsEngine/PhysicsAsset.h"
#include "PhysicsEngine/PhysicsConstraintTemplate.h"
#include "PhysicsEngine/SkeletalBodySetup.h"

namespace
{
	// A limb: from one bone's joint to another's (or `End` off it, cm), so thick, so heavy.
	struct FLimb
	{
		const TCHAR* Bone;
		const TCHAR* To;
		FVector End;
		float Thick;
		float Kg;
	};
	// A joint: the limb and what it hangs on; the way it runs straight and the way it bends (the mesh's
	// axes), how far it is bent in the middle of its range, how far from there it goes (degrees).
	struct FJoint
	{
		const TCHAR* Bone;
		const TCHAR* On;
		const TCHAR* At;
		FVector Straight;
		FVector Bends;
		float Middle;
		float Bend;
		float Aside;
		float Twist;
	};
	const FVector Up(0, 0, 1), Down(0, 0, -1), Ahead(0, -1, 0), Behind(0, 1, 0), Right(1, 0, 0), Left(-1, 0, 0);
}

bool UWowSoldierLibrary::MakeLimbs(UPhysicsAsset* Asset, USkeletalMesh* Mesh)
{
	if (!Asset || !Mesh)
	{
		return false;
	}
	const FReferenceSkeleton& Bones = Mesh->GetRefSkeleton();
	TArray<FTransform> In = Bones.GetRefBonePose();
	for (int32 I = 1; I < In.Num(); ++I)
	{
		In[I] = In[I] * In[Bones.GetParentIndex(I)];
	}
	const auto Place = [&](const FString& Bone) { return In[Bones.FindBoneIndex(FName(*Bone))]; };

	TArray<FLimb> Limbs = {
		{TEXT("CC_Base_Hip"), nullptr, FVector(0, 0, 9), 12.5f, 14.f},
		{TEXT("CC_Base_Spine01"), nullptr, FVector(0, 0, 14), 12.5f, 11.f},
		{TEXT("CC_Base_Spine02"), nullptr, FVector(0, 0, 20), 14.f, 22.f},
		{TEXT("CC_Base_Head"), nullptr, FVector(0, -2, 13), 10.5f, 6.f},
		{TEXT("CC_Base_L_Upperarm"), TEXT("CC_Base_L_Forearm"), FVector::ZeroVector, 5.2f, 3.f},
		{TEXT("CC_Base_R_Upperarm"), TEXT("CC_Base_R_Forearm"), FVector::ZeroVector, 5.2f, 3.f},
		{TEXT("CC_Base_L_Forearm"), TEXT("CC_Base_L_Hand"), FVector::ZeroVector, 4.2f, 2.f},
		{TEXT("CC_Base_R_Forearm"), TEXT("CC_Base_R_Hand"), FVector::ZeroVector, 4.2f, 2.f},
		{TEXT("CC_Base_L_Hand"), TEXT("CC_Base_L_Mid2"), FVector::ZeroVector, 3.4f, 0.8f},
		{TEXT("CC_Base_R_Hand"), TEXT("CC_Base_R_Mid2"), FVector::ZeroVector, 3.4f, 0.8f},
		{TEXT("CC_Base_L_Thigh"), TEXT("CC_Base_L_Calf"), FVector::ZeroVector, 7.8f, 10.f},
		{TEXT("CC_Base_R_Thigh"), TEXT("CC_Base_R_Calf"), FVector::ZeroVector, 7.8f, 10.f},
		{TEXT("CC_Base_L_Calf"), TEXT("CC_Base_L_Foot"), FVector::ZeroVector, 5.8f, 4.5f},
		{TEXT("CC_Base_R_Calf"), TEXT("CC_Base_R_Foot"), FVector::ZeroVector, 5.8f, 4.5f},
		{TEXT("CC_Base_L_Foot"), TEXT("CC_Base_L_ToeBase"), FVector::ZeroVector, 4.4f, 1.5f},
		{TEXT("CC_Base_R_Foot"), TEXT("CC_Base_R_ToeBase"), FVector::ZeroVector, 4.4f, 1.5f},
	};
	const TArray<FJoint> Joints = {
		{TEXT("CC_Base_Spine01"), TEXT("CC_Base_Hip"), TEXT("CC_Base_Waist"), Up, Ahead, 8.f, 20.f, 14.f, 14.f},
		{TEXT("CC_Base_Spine02"), TEXT("CC_Base_Spine01"), nullptr, Up, Ahead, 8.f, 20.f, 14.f, 14.f},
		{TEXT("CC_Base_Head"), TEXT("CC_Base_Spine02"), TEXT("CC_Base_NeckTwist01"), Up, Ahead, 5.f, 42.f, 30.f, 45.f},
		{TEXT("CC_Base_L_Upperarm"), TEXT("CC_Base_Spine02"), nullptr, Right, Down, 45.f, 62.f, 75.f, 45.f},
		{TEXT("CC_Base_R_Upperarm"), TEXT("CC_Base_Spine02"), nullptr, Left, Down, 45.f, 62.f, 75.f, 45.f},
		{TEXT("CC_Base_L_Forearm"), TEXT("CC_Base_L_Upperarm"), nullptr, Right, Ahead, 68.f, 66.f, 4.f, 40.f},
		{TEXT("CC_Base_R_Forearm"), TEXT("CC_Base_R_Upperarm"), nullptr, Left, Ahead, 68.f, 66.f, 4.f, 40.f},
		{TEXT("CC_Base_L_Hand"), TEXT("CC_Base_L_Forearm"), nullptr, Right, Down, 10.f, 45.f, 20.f, 12.f},
		{TEXT("CC_Base_R_Hand"), TEXT("CC_Base_R_Forearm"), nullptr, Left, Down, 10.f, 45.f, 20.f, 12.f},
		{TEXT("CC_Base_L_Thigh"), TEXT("CC_Base_Hip"), nullptr, Down, Ahead, 42.f, 58.f, 30.f, 22.f},
		{TEXT("CC_Base_R_Thigh"), TEXT("CC_Base_Hip"), nullptr, Down, Ahead, 42.f, 58.f, 30.f, 22.f},
		{TEXT("CC_Base_L_Calf"), TEXT("CC_Base_L_Thigh"), nullptr, Down, Behind, 66.f, 66.f, 3.f, 6.f},
		{TEXT("CC_Base_R_Calf"), TEXT("CC_Base_R_Thigh"), nullptr, Down, Behind, 66.f, 66.f, 3.f, 6.f},
		{TEXT("CC_Base_L_Foot"), TEXT("CC_Base_L_Calf"), nullptr, Down, Behind, 12.f, 32.f, 12.f, 14.f},
		{TEXT("CC_Base_R_Foot"), TEXT("CC_Base_R_Calf"), nullptr, Down, Behind, 12.f, 32.f, 12.f, 14.f},
	};
	for (const FLimb& L : Limbs)
	{
		if (Bones.FindBoneIndex(FName(L.Bone)) == INDEX_NONE || (L.To && Bones.FindBoneIndex(FName(L.To)) == INDEX_NONE))
		{
			UE_LOG(LogTemp, Error, TEXT("[limbs] no bone %s"), L.Bone);
			return false;
		}
	}

	Asset->Modify();
	Asset->SkeletalBodySetups.Empty();
	Asset->ConstraintSetup.Empty();
	Asset->CollisionDisableTable.Empty();
	for (const FLimb& L : Limbs)
	{
		USkeletalBodySetup* Body = NewObject<USkeletalBodySetup>(Asset, NAME_None, RF_Transactional);
		Body->BoneName = FName(L.Bone);
		Body->PhysicsType = PhysType_Default;
		Body->CollisionTraceFlag = CTF_UseSimpleAsComplex;
		Body->CollisionReponse = EBodyCollisionResponse::BodyCollision_Enabled;
		const FTransform Bone = Place(L.Bone);
		const FVector A = Bone.GetLocation(), B = L.To ? Place(L.To).GetLocation() : A + L.End;
		FKSphylElem Rod;
		Rod.Radius = L.Thick;
		// (Its round ends reach a little past the joints.)
		Rod.Length = FMath::Max(1.f, static_cast<float>((B - A).Size()) - L.Thick * 0.9f);
		if (FString(L.Bone).EndsWith(TEXT("Spine02")) || FString(L.Bone).EndsWith(TEXT("Hip")))
		{
			// The chest and the hips are wide, not deep: a rod across them.
			Rod.Length = FString(L.Bone).EndsWith(TEXT("Hip")) ? 10.f : 16.f;
			Rod.Center = Bone.InverseTransformPosition((A + B) * 0.5);
			Rod.Rotation = FQuat::FindBetweenNormals(Up, Bone.InverseTransformVectorNoScale(Right)).Rotator();
		}
		else
		{
			Rod.Center = Bone.InverseTransformPosition((A + B) * 0.5);
			Rod.Rotation = FQuat::FindBetweenNormals(Up, Bone.InverseTransformVectorNoScale((B - A).GetSafeNormal())).Rotator();
		}
		Body->AggGeom.SphylElems.Add(Rod);
		Body->DefaultInstance.SetMassOverride(L.Kg);
		Body->DefaultInstance.LinearDamping = 0.08f;
		Body->DefaultInstance.AngularDamping = 1.6f;
		Body->DefaultInstance.PositionSolverIterationCount = 12;
		Body->DefaultInstance.VelocitySolverIterationCount = 4;
		Body->CreatePhysicsMeshes();
		Asset->SkeletalBodySetups.Add(Body);
	}
	Asset->UpdateBodySetupIndexMap();
	for (const FJoint& J : Joints)
	{
		UPhysicsConstraintTemplate* Joint = NewObject<UPhysicsConstraintTemplate>(Asset, NAME_None, RF_Transactional);
		FConstraintInstance& C = Joint->DefaultInstance;
		C.JointName = FName(J.Bone);
		C.ConstraintBone1 = FName(J.Bone);
		C.ConstraintBone2 = FName(J.On);
		const FTransform Own = Place(J.Bone), Other = Place(J.On);
		const FVector At = Place(J.At ? J.At : J.Bone).GetLocation();
		// X along the limb, bending turns it about Z toward `Bends`.
		const FVector Hinge = FVector::CrossProduct(J.Straight, J.Bends);
		const auto Axes = [&](const FTransform& Of, float Bent, FVector& Pri, FVector& Sec)
		{
			const FQuat Turn(Hinge, FMath::DegreesToRadians(Bent));
			Pri = Of.InverseTransformVectorNoScale(Turn.RotateVector(J.Straight));
			Sec = Of.InverseTransformVectorNoScale(Turn.RotateVector(J.Bends));
		};
		C.Pos1 = Own.InverseTransformPosition(At);
		C.Pos2 = Other.InverseTransformPosition(At);
		Axes(Own, 0.f, C.PriAxis1, C.SecAxis1);
		Axes(Other, J.Middle, C.PriAxis2, C.SecAxis2);
		C.SetLinearXMotion(LCM_Locked);
		C.SetLinearYMotion(LCM_Locked);
		C.SetLinearZMotion(LCM_Locked);
		C.SetAngularSwing1Limit(ACM_Limited, J.Bend);
		C.SetAngularSwing2Limit(ACM_Limited, J.Aside);
		C.SetAngularTwistLimit(ACM_Limited, J.Twist);
		C.ProfileInstance.ConeLimit.bSoftConstraint = false;
		C.ProfileInstance.TwistLimit.bSoftConstraint = false;
		C.SetDisableCollision(true);
		C.EnableProjection();
		Joint->SetDefaultProfile(C);
		Asset->ConstraintSetup.Add(Joint);
	}
	// What lies against each other in any pose does not push apart.
	const auto Apart = [Asset](const TCHAR* A, const TCHAR* B) { Asset->DisableCollision(Asset->FindBodyIndex(FName(A)), Asset->FindBodyIndex(FName(B))); };
	for (const FJoint& J : Joints)
	{
		Apart(J.Bone, J.On);
	}
	Apart(TEXT("CC_Base_L_Thigh"), TEXT("CC_Base_R_Thigh"));
	Apart(TEXT("CC_Base_Hip"), TEXT("CC_Base_Spine02"));
	for (const TCHAR* Arm : {TEXT("CC_Base_L_Upperarm"), TEXT("CC_Base_R_Upperarm")})
	{
		Apart(Arm, TEXT("CC_Base_Spine01"));
		Apart(Arm, TEXT("CC_Base_Head"));
	}
	Apart(TEXT("CC_Base_L_Thigh"), TEXT("CC_Base_Spine01"));
	Apart(TEXT("CC_Base_R_Thigh"), TEXT("CC_Base_Spine01"));
	Asset->UpdateBoundsBodiesArray();
	Asset->SetPreviewMesh(Mesh, false);
	Asset->MarkPackageDirty();
	return true;
}
