// Plays a mix of clips at once, each with its own time and weight, and over them a look up or down
// and a reload on the upper body alone. UWowLookComponent says what to play; there is no animation
// graph to keep in step with the code.
#pragma once

#include "Animation/AnimInstance.h"
#include "Animation/AnimInstanceProxy.h"
#include "CoreMinimal.h"

#include "WowLookAnim.generated.h"

class UAnimSequence;

struct FWowClip
{
	const UAnimSequence* Clip = nullptr;
	float Time = 0.f;
	float Weight = 0.f;
};

struct FWowPlay
{
	TArray<FWowClip, TInlineAllocator<12>> Clips;
	// The upper body turned from Level's pose toward Aimed's by AimBy (a look up or down).
	const UAnimSequence* Level = nullptr;
	const UAnimSequence* Aimed = nullptr;
	float AimBy = 0.f;
	// Laid over the upper body.
	FWowClip Over;
	// Where the upper body begins (none: Over is for the whole).
	FName UpperFrom;
	// The whole body turned and moved, in the mesh's own space (falling, hanging: UWowChute).
	FTransform Whole = FTransform::Identity;
};

struct FWowLookProxy : public FAnimInstanceProxy
{
	FWowLookProxy() = default;
	explicit FWowLookProxy(UAnimInstance* In) : FAnimInstanceProxy(In) {}

	virtual void PreUpdate(UAnimInstance* In, float DeltaSeconds) override;
	virtual bool Evaluate(FPoseContext& Output) override;
	// (After the last word on his pose, whoever has it.)
	virtual bool Evaluate_WithRoot(FPoseContext& Output, FAnimNode_Base* InRootNode) override;

	FWowPlay Play;
	TSharedPtr<struct FWowMedPose> Med;
};

UCLASS(Transient, NotBlueprintable)
class UWowLookAnim : public UAnimInstance
{
	GENERATED_BODY()

public:
	FWowPlay Play;
	// A wound being dressed, laid over it all (UWowMedView sets it).
	TSharedPtr<struct FWowMedPose> Med;

protected:
	virtual FAnimInstanceProxy* CreateAnimInstanceProxy() override { return new FWowLookProxy(this); }
};
