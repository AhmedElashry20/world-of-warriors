// The player's own arms and the weapon in them, as he sees them. The motion is Wow::Arms::Motion's
// (standard C++): this component tells it each frame what the soldier does and puts what it answers
// on the screen: the arms' bones, the weapon in its moving parts, the grenade or the bandage in the
// hands, the ring in the aimed sight. Only the machine whose player it is has any of it.
// Drawn as Unreal's first person: its own field of view, never into a wall, lit and shaded by itself.
#pragma once

#include "Animation/AnimInstance.h"
#include "Animation/AnimInstanceProxy.h"
#include "Components/ActorComponent.h"
#include "CoreMinimal.h"
#include "Rules/WowArms.h"
#include "Rules/WowWardrobe.h"
#include "Templates/UniquePtr.h"

#include "WowArmsComponent.generated.h"

class AWowCharacter;
class UMaterialInstanceDynamic;
class UStaticMeshComponent;
class UWowGunSet;
class UWowWeaponComponent;

// The arms' bones as they are said to be, nothing blended.
struct FWowArmsProxy : public FAnimInstanceProxy
{
	FWowArmsProxy() = default;
	explicit FWowArmsProxy(UAnimInstance* In) : FAnimInstanceProxy(In) {}

	virtual void PreUpdate(UAnimInstance* In, float DeltaSeconds) override;
	virtual bool Evaluate(FPoseContext& Output) override;

	TArray<FTransform> Locals;  // by the mesh's bones
};

UCLASS(Transient, NotBlueprintable)
class UWowArmsAnim : public UAnimInstance
{
	GENERATED_BODY()

public:
	TArray<FTransform> Locals;

protected:
	virtual FAnimInstanceProxy* CreateAnimInstanceProxy() override { return new FWowArmsProxy(this); }
};

UCLASS(ClassGroup = (Wow))
class WORLDOFWARRIORS_API UWowArmsComponent : public UActorComponent
{
	GENERATED_BODY()

public:
	UWowArmsComponent();

	virtual void BeginPlay() override;
	virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction) override;

	// The arms are on the screen now (his own view, the weapon not put to a scope).
	bool IsSeen() const { return bSeen; }
	// Where on the screen's own world the muzzle and the port the cases leave by are (the first person's
	// field of view undone, so that a flash or a tracer begins at the barrel seen). False when
	// no weapon is seen; the turn's X looks along the barrel.
	bool MuzzleAt(FTransform& Out) const;
	bool EjectAt(FTransform& Out) const;
	// What the hands' work does to the head (degrees: pitch up, yaw right, roll).
	FRotator Head() const { return HeadTurn; }
	// How far the sights are to the eye, eased (0 .. 1).
	float Aim() const { return Shown.Aim > 0.0 ? static_cast<float>(Shown.Aim) : 0.f; }
	// His sleeves in his shirt's colour, his weapons in their paint.
	void Wear(const Wow::Store::Outfit& O);
	// The player asks to look the weapon over.
	void LookOver() { ++Looks; }

	// The set's facts, read once (none: no set, or the text is broken).
	static const Wow::Arms::Book* Facts();
	static UWowGunSet* GunSet();

private:
	AWowCharacter* Soldier() const;
	bool Dress();
	void Tell(Wow::Arms::In& In, float DeltaTime);
	void Pose();
	void Lay(const FString& Of, const std::vector<Wow::Arms::PartAt>& Parts);
	void Ring();
	double FreeAhead() const;
	UStaticMeshComponent* Piece(FName Of, FName Part);
	bool OnWeapon(const Wow::Vec3& At, FTransform& Out) const;

	UPROPERTY(Transient)
	UWowGunSet* Set = nullptr;
	// Every piece that has been in the hands, by "<weapon>/<part>"; hidden when it is not.
	UPROPERTY(Transient)
	TMap<FName, UStaticMeshComponent*> Pieces;
	TSet<FName> Laid;
	Wow::Store::Outfit Worn;
	UPROPERTY(Transient)
	UStaticMeshComponent* RingPiece = nullptr;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* RingLook = nullptr;

	TUniquePtr<Wow::Arms::Motion> Motion;
	Wow::Arms::Out Shown;
	// The rig's bones in the mesh, and the mesh's own at rest (its component's space).
	TArray<int32> BoneOf;
	TArray<FTransform> Rest;
	TArray<int32> ParentOf;
	TArray<FTransform> RestLocal;

	bool bDressed = false;
	bool bTried = false;
	bool bSeen = false;
	FRotator HeadTurn = FRotator::ZeroRotator;
	FRotator LastLook = FRotator::ZeroRotator;
	bool bHasLastLook = false;
	FName LastWeapon;
	uint32 Pull = 0;
	uint32 Looks = 0;
	bool bWasReloading = false;
	bool bEmptied = false;
	double Free = 10.0;
};
