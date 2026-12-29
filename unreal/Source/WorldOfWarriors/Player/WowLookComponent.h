// How a soldier looks: the body and the weapon in its hands as others see them, and the arms and
// weapon the player sees. Drawing only: nothing here decides a hit or a move, and a dedicated server
// has none of it. The models and clips are the look set's (UWowLookSet); a Blueprint child of
// AWowCharacter that sets a mesh keeps it.
#pragma once

#include "Components/ActorComponent.h"
#include "CoreMinimal.h"

#include "WowLookComponent.generated.h"

class AWowCharacter;
class UAnimSequence;
class UMaterialInstanceDynamic;
class UStaticMeshComponent;
class UWowLookSet;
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

private:
	AWowCharacter* Soldier() const;
	void Dress();
	void HoldWeapon(FName NewHold);
	void ShowTeam(int32 Team);
	void MoveBody(float DeltaTime);   // (WowLookBody.cpp)
	void MoveArms(float DeltaTime);   // (WowLookArms.cpp)
	// The reload's clip at the share of the weapon's own time that has gone.
	void LayReload(FWowPlay& Play, const UAnimSequence* Clip) const;
	const UAnimSequence* Clip(bool bBody, const TCHAR* Name) const;
	// A clip's weight led toward `To`; every one not asked for this frame falls away.
	void Lead(TMap<const UAnimSequence*, float>& Weights, const TMap<const UAnimSequence*, float>& To, float DeltaTime, float Rate) const;

	UPROPERTY(Transient)
	UWowLookSet* Set = nullptr;
	// The weapon and its magazine in the body's hand, and in the player's view.
	UPROPERTY(Transient)
	UStaticMeshComponent* BodyGun = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* BodyMag = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* ViewGun = nullptr;
	UPROPERTY(Transient)
	UStaticMeshComponent* ViewMag = nullptr;
	// The ring and dot in the aimed sight's window.
	UPROPERTY(Transient)
	UStaticMeshComponent* ViewRing = nullptr;
	UPROPERTY(Transient)
	UMaterialInstanceDynamic* RingLook = nullptr;

	// (The clips are kept by Set.)
	TMap<const UAnimSequence*, float> BodyWeights;
	// Where in its steps the body is (whole cycles), and seconds for what does not step.
	float Step = 0.f;
	float Clock = 0.f;
	float ReloadFor = -1.f;
	float ReloadBy = 0.f;
	float PitchSeen = 0.f;
	float Sprint = 0.f;
	FName Hold;
	bool bDressed = false;
	int32 ShownTeam = -2;
};
