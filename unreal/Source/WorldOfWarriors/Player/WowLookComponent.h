// How a soldier looks: the body and the weapon in its hands as others see them (what the player sees of
// his own is UWowArmsComponent's). Drawing only: nothing here decides a hit or a move, and a dedicated server
// has none of it. The models and clips are the look set's (UWowLookSet); a Blueprint child of
// AWowCharacter that sets a mesh keeps it.
#pragma once

#include "Components/ActorComponent.h"
#include "CoreMinimal.h"
#include "Rules/WowWardrobe.h"
#include "Templates/SharedPointer.h"

#include "WowLookComponent.generated.h"

class AWowCharacter;
class UAnimSequence;
class UMaterialInstanceDynamic;
class UBoxComponent;
class UStaticMeshComponent;
class UWowLookSet;
class UWowMotionSet;
struct FWowBody;
struct FWowPlay;

UCLASS(ClassGroup = (Wow))
class WORLDOFWARRIORS_API UWowLookComponent : public UActorComponent
{
	GENERATED_BODY()

public:
	UWowLookComponent();

	virtual void BeginPlay() override;
	virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* TickFunction) override;

	// Whether the body has a mesh to be seen by.
	bool IsDressed() const;
	// The weapon in the body's hands and its magazine (null: none), for what else moves them (UWowMedView).
	UStaticMeshComponent* GetBodyGun() const { return BodyGun; }
	UStaticMeshComponent* GetBodyMag() const { return BodyMag; }

	// Standing with the weapon lowered, whatever goes on (the menu's soldier).
	bool bAtEase = false;
	// The body was struck at `Where` by what was going along `Direction`, `Amount` of its health gone:
	// it gives way there, and falls that way if it was the last. (AWowCharacter::OnWowHit where there is one.)
	void Struck(const FVector& Where, const FVector& Direction, float Amount);
	// The soldier has died: he falls, then lies limp, his weapon beside him. False: nothing here to do it.
	bool FallDown();
	// Something to be ready for (a shot near by, a hit): the weapon comes up and stays up a while.
	void Alert();
	// Dressed in this whatever his player's state says (the menu's soldier before the mirror).
	void TryOn(const Wow::Store::Outfit& O);
	const Wow::Store::Outfit& Wears() const { return Worn; }

private:
	AWowCharacter* Soldier() const;
	void Dress();
	// How it is held, and which model it is (none: its kind's own).
	void HoldWeapon(FName NewHold, FName NewModel);
	// His team's cloth, and over it what he wears of the wardrobe.
	void ShowClothes(int32 Team, const TArray<uint8>& Wire);
	void PaintGuns();
	void MoveBody(float DeltaTime);   // (WowLookBody.cpp)
	void MoveFall(float DeltaTime);
	void LieStill(float DeltaTime);
	void DropWeapon(const FVector& Push);
	void FeelGround(double (&Floor)[2], FVector (&Up)[2]) const;
	// A body clip by its name, from the motion set or the look set.
	const UAnimSequence* Motion(const FName& Name) const;
	UFUNCTION()
	void HeardShot(FVector From, FVector To);
	// The reload's clip at the share of the weapon's own time that has gone.
	void LayReload(FWowPlay& Play, const UAnimSequence* Clip) const;
	float ReloadShare() const;
	const UAnimSequence* Clip(bool bBody, const TCHAR* Name) const;

	UPROPERTY(Transient)
	UWowLookSet* Set = nullptr;
	// The weapon and its magazine in the body's hand.
	UPROPERTY(Transient)
	UStaticMeshComponent* BodyGun = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* BodyMag = nullptr;

	UPROPERTY(Transient)
	UWowMotionSet* Moves = nullptr;
	// The weapon let go of: a box that falls, the weapon in it.
	UPROPERTY(Transient)
	UBoxComponent* Dropped = nullptr;

	// (The clips are kept by Set and Moves.)
	TSharedPtr<FWowBody> Frame;
	TMap<const UAnimSequence*, float> AirWeights;
	uint32 Shots = 0;
	uint32 SeenOwnShots = 0;
	// What his hands did last (AWowCharacter::SeenHands), and the throws and blows counted from it.
	uint8 HandsWere = 0;
	uint32 Throws = 0;
	uint32 Strikes = 0;
	double AlertAt = -100.0;
	FVector WasAt = FVector::ZeroVector;
	bool bSeenBefore = false;
	// The last blow: where and which way (the world's), how hard, when.
	FVector BlowAt = FVector::ZeroVector;
	FVector BlowWay = FVector::ZeroVector;
	float BlowHard = 0.f;
	double BlowWhen = -100.0;
	// Since he died (-1: alive), and the clip he falls by.
	float FallenFor = -1.f;
	bool bFalls = false;
	bool bHeadShot = false;
	const UAnimSequence* Falls = nullptr;
	// Since his weight took him.
	bool bLimp = false;
	float LimpFor = 0.f;
	float ReloadFor = -1.f;
	float ReloadBy = 0.f;
	FName Hold;
	FName Model;
	bool bOwnModel = false;
	bool bDressed = false;
	int32 ShownTeam = -2;
	TArray<uint8> ShownOutfit;
	Wow::Store::Outfit Worn;
	bool bTrying = false;
};
