// The body as others see it: the clips its Mover asks for (Rules/WowBody.h) laid over each other as
// UWowLookAnim does, then its bones set by the Mover: the hands on the weapon, the feet on the ground.
#pragma once

#include "CoreMinimal.h"
#include "Player/WowLookAnim.h"
#include "Rules/WowBody.h"

#include "WowBodyAnim.generated.h"

class USkeletalMesh;

// One soldier's body: stepped on the game thread, its bones set on whichever thread draws it. (The
// mesh ticks after the component that steps it, and is done before the next frame's step.)
struct FWowBody
{
	Wow::Body::Mover Mover;
	TSharedPtr<const Wow::Body::Rig> Rig;

	// The skeleton as the rules know it, made once for each mesh. Null: not a skeleton it knows.
	static TSharedPtr<const Wow::Body::Rig> Learn(const USkeletalMesh* Mesh);
};

struct FWowBodyProxy : public FWowLookProxy
{
	FWowBodyProxy() = default;
	explicit FWowBodyProxy(UAnimInstance* In) : FWowLookProxy(In) {}

	virtual void PreUpdate(UAnimInstance* In, float DeltaSeconds) override;
	virtual bool Evaluate(FPoseContext& Output) override;

	TSharedPtr<FWowBody> Body;
	FWowClip Fall;
	bool bTurned = false;
};

UCLASS(Transient, NotBlueprintable)
class UWowBodyAnim : public UWowLookAnim
{
	GENERATED_BODY()

public:
	// What sets the bones after the clips; null: the clips alone (dead, falling from the plane).
	TSharedPtr<FWowBody> Body;
	// A clip laid over the whole of him by its weight, after his bones are set: the way he falls.
	FWowClip Fall;
	// The clips look the other way than the body does (UWowMotionSet).
	bool bTurned = false;

protected:
	virtual FAnimInstanceProxy* CreateAnimInstanceProxy() override { return new FWowBodyProxy(this); }
};
