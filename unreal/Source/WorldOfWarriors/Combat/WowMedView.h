// A wound being dressed, as it is seen and heard: the player's own hands doing it before his eyes, the
// same work done by the body others see, the things in the hands, their sounds, the bandage and the
// blood that stay on the sleeve. The rules say what is done and how long it takes (Wow::Loadout,
// Wow::Downed); the moves are Wow::Medic's (Rules/WowMedic.h). Drawing only: nothing here heals.
//   It takes the usual arms out of the way by itself, nods the view, and lays its work over the body's
//   pose (UWowLookAnim::Med). The arms may ask it whether it is at work (Doing), to do nothing of their own.
//   The HUD asks it: what is being done and how far it is (Doing, Share, Left).
#pragma once

#include "Animation/AnimInstance.h"
#include "Animation/AnimInstanceProxy.h"
#include "Components/ActorComponent.h"
#include "CoreMinimal.h"
#include "Rules/WowMedic.h"
#include "Templates/SharedPointer.h"

#include "WowMedView.generated.h"

class AWowCharacter;
class UMaterialInstanceDynamic;
class USkeletalMesh;
class USkeletalMeshComponent;
class UStaticMeshComponent;
class UWowKitSet;
class UWowSoundSet;
struct FCompactPose;

// The dressing laid over the body's own pose: written where the game is played, worked out where the
// pose is, and what it says of the things read when the bones are done.
struct WORLDOFWARRIORS_API FWowMedPose
{
	TSharedPtr<const Wow::Medic::Rig> Rig;
	int32 HeadBone = INDEX_NONE;
	Wow::Medic::Act Act = Wow::Medic::Act::None;
	double T = 0.0;
	double Whole = 0.0;
	double Weight = 0.0;   // 0: his own pose .. 1
	double Hurt = 0.0;
	Wow::Vec3 Thing;       // in the mesh's own space, as the rig's: what is reached for

	// What came of it.
	Wow::Medic::Scene Scene;
	Wow::Vec3 Chest;       // between his shoulders, in the rig's space
	bool bLaid = false;

	// At the end of whatever works the pose out (FWowLookProxy).
	void Lay(FCompactPose& Pose);
};

struct FWowMedProxy : public FAnimInstanceProxy
{
	FWowMedProxy() = default;
	explicit FWowMedProxy(UAnimInstance* In) : FAnimInstanceProxy(In) {}

	virtual void PreUpdate(UAnimInstance* In, float DeltaSeconds) override;
	virtual bool Evaluate(FPoseContext& Output) override;

	TArray<FTransform> Locals;  // by the mesh's bones
};

// The own arms' bones as they are said to be.
UCLASS(Transient, NotBlueprintable)
class UWowMedAnim : public UAnimInstance
{
	GENERATED_BODY()

public:
	TArray<FTransform> Locals;

protected:
	virtual FAnimInstanceProxy* CreateAnimInstanceProxy() override { return new FWowMedProxy(this); }
};

// What the server tells the other machines: what he is at, and since which count of doing it.
USTRUCT()
struct FWowMedState
{
	GENERATED_BODY()

	UPROPERTY()
	uint8 Act = 0;       // Wow::Medic::Act

	UPROPERTY()
	uint8 Count = 0;

	UPROPERTY()
	uint8 Took = 0;      // the things taken without a look, underfoot

	UPROPERTY()
	FVector_NetQuantize Where = FVector::ZeroVector;   // (a thing taken, a mate dressed)
};

UCLASS(ClassGroup = (Wow))
class WORLDOFWARRIORS_API UWowMedView : public UActorComponent
{
	GENERATED_BODY()

public:
	UWowMedView();

	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
	virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// What the soldier is at now (None: nothing), how much of it is done (0 .. 1), what is left (seconds).
	Wow::Medic::Act Doing() const { return bLeaving ? Wow::Medic::Act::None : Act; }
	float Share() const { return Whole > 0.0 && !bLeaving ? static_cast<float>(FMath::Clamp(T / Whole, 0.0, 1.0)) : 0.f; }
	float Left() const { return bLeaving ? 0.f : static_cast<float>(FMath::Max(0.0, Whole - T)); }
	// How far the weapon is out of the hands (0 in them .. 1 out of sight), and whether the usual arms
	// give way to these.
	float WeaponDown() const { return static_cast<float>(Down); }
	bool HidesArms() const { return Down > 0.96; }

	// Server: he has taken what lay at `Where`: it is heard, and (`bReach`) seen: the hand goes there.
	void Took(const FVector& Where, bool bReach = true);

	// The mate who is down and whom `S` raises now, Use held beside him (none: null).
	static const AWowCharacter* MateOf(const AWowCharacter* S);
	// Where his wound is: what the hands go to.
	static FVector WoundOf(const AWowCharacter* Mate);
	// Where one kneels to dress it: beside him, on the side nearer to `From` with room for it (his own
	// place: no room on either).
	static FVector SideOf(const AWowCharacter* Mate, const FVector& From);
	static constexpr double BesideHim = 78.0;
	// Who is at it (nobody: null).
	static const AWowCharacter* HelperOf(const AWowCharacter* Mate);

private:
	// The things of a dressing, on the own arms or on the body.
	struct FThings
	{
		USkeletalMeshComponent* On = nullptr;
		bool bOwn = false;
		FName Arm;                 // "arms", "body": whose sleeve the wrap was made for
		TMap<FName, UStaticMeshComponent*> Pieces;
		TMap<FName, UMaterialInstanceDynamic*> Looks;
		TSet<FName> Shown;
		bool bWorn = false;        // something was on the sleeve when last looked
	};
	AWowCharacter* Soldier() const;
	void Follow(float DeltaTime);          // what is done now, by the rules
	void Begin(Wow::Medic::Act What, double Of, const FVector& At);
	void Leave();
	bool DressOwn();
	void DressBody();
	void ShowOwn(float DeltaTime);
	void LowerUsual();                     // the arms with the weapon, down and out of sight
	void FeelWounds(float DeltaTime);      // a limp, hands that shake
	void BodyDone();                       // (the body's bones are where they will be drawn)
	void Lay(FThings& On, const Wow::Medic::Scene& S);
	void LayWorn(FThings& On);             // what stays on the sleeve
	void SlingWeapon();
	FName WornBone(const FThings& On) const;
	UStaticMeshComponent* Piece(FThings& On, const TCHAR* Name);
	void Put(FThings& On, const TCHAR* Name, const Wow::Medic::Place& At, const FVector& Size = FVector::OneVector);
	void Sound(const char* Name) const;
	static TSharedPtr<const Wow::Medic::Rig> Learn(const USkeletalMesh* Mesh, int32& OutHead);

	UPROPERTY(ReplicatedUsing = OnRep_Told)
	FWowMedState Told;
	UFUNCTION()
	void OnRep_Told();

	UPROPERTY(Transient)
	UWowKitSet* Set = nullptr;
	UPROPERTY(Transient)
	UWowSoundSet* Heard = nullptr;
	// The arms that do it, seen by their owner alone.
	UPROPERTY(Transient)
	USkeletalMeshComponent* Hands = nullptr;
	UPROPERTY(Transient)
	TArray<UObject*> Kept;   // (what FThings holds)
	FThings Own;
	FThings Body;
	TSharedPtr<const Wow::Medic::Rig> OwnRig;
	TArray<FTransform> RestLocal;
	TArray<int32> ParentOf;
	TSharedPtr<FWowMedPose> Seen;
	FDelegateHandle BonesDone;
	const USkeletalMesh* BodyKnown = nullptr;
	bool bTriedOwn = false;

	Wow::Medic::Act Act = Wow::Medic::Act::None;
	double T = 0.0;
	double Whole = 0.0;
	FVector Where = FVector::ZeroVector;
	// Broken off: the hands go as they are.
	bool bLeaving = false;
	double LeftFor = 0.0;
	double Down = 0.0;
	double BodyIn = 0.0;
	size_t NextCue = 0;
	// The bandage stays on the arm a while (seconds left), so much of it, with the dressing or the strap.
	double WornFor = 0.0;
	double WornWrap = 0.0;
	bool bWornPad = false;
	bool bWornStrap = false;
	double WornRod = 0.0;
	double Blood = 0.0;      // through it, 0 .. 1
	uint8 SeenCount = 0;
	uint8 SeenTook = 0;
	// The body's weapon on its sling, and how it was held.
	bool bSlung = false;
	FTransform GunRest;
	FTransform MagRest;
	// Where the usual arms are when nothing is dressed, and where they were put.
	FTransform UsualAt;
	FTransform UsualPut;
	bool bUsualMoved = false;
	FRotator LastLook = FRotator::ZeroRotator;
	bool bHasLook = false;
	FVector2D Lag = FVector2D::ZeroVector;
	double Step = 0.0;
	// A hurt leg's limp and a hurt arm's shake, eased in and out.
	double Limp = 0.0;
	double LimpStep = 0.0;
	double Shake = 0.0;
};
