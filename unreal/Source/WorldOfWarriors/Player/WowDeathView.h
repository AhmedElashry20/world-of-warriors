// What a player sees after dying, on his own machine (nothing of it is the server's): first his
// soldier falling; then the last moments again over his killer's shoulder; then, where nobody comes
// back until the match is over (the combat operation), a mate still in the fight, the next one with
// each press of fire (the other side once no mate stands).
// The moments are kept as they were drawn: twenty times a second the pose of every soldier near, for
// the last few seconds (the Godot test bed's Killcam). They are played on stand-ins, copies of the
// soldiers' own pieces, while the living ones are hidden from this player alone.
#pragma once

#include "CoreMinimal.h"
#include "Components/ActorComponent.h"

#include "WowDeathView.generated.h"

class ACameraActor;
class AWowCharacter;
class UPoseableMeshComponent;
class USkeletalMeshComponent;

UCLASS()
class WORLDOFWARRIORS_API UWowDeathView : public UActorComponent
{
	GENERATED_BODY()

public:
	UWowDeathView();

	// The player's soldier `Me` died, by `By` (may be null) with `With`.
	void Died(AWowCharacter* Me, AWowCharacter* By, FName With, bool bHead);

	enum class EStage : uint8 { None, Falling, Replay, Watching };
	EStage Stage() const { return Now; }
	// Who did it and with what, while it is shown (for the HUD's card).
	AWowCharacter* Killer() const { return KilledBy.Get(); }
	FName KilledWith() const { return Weapon; }
	bool WasHead() const { return bHeadshot; }
	// The soldier watched over the shoulder (none: not watching).
	AWowCharacter* Watched() const { return Now == EStage::Watching ? Target.Get() : nullptr; }

	// A shot seen, kept to be fired again in the replay.
	static void NoteShots(const UWorld* World, const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends);

	virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* ThisTickFunction) override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

	// The replay: from this long before the death to this long after it, seen this long after it.
	static constexpr double Before = 2.0;
	static constexpr double After = 0.3;
	static constexpr double FallTime = 0.55;
	static constexpr double Every = 0.05;
	static constexpr double Keep = 4.5;
	// The camera this far out of the eye (cm) is clear of the head it left.
	static constexpr double Clearance = 70.0;
	// Soldiers further than this from the player (cm) are not kept.
	static constexpr double Near = 16000.0;

private:
	// One soldier at one moment: where the body is, each bone against its parent, the eye.
	struct FMoment
	{
		double Time = 0.0;
		FTransform Mesh;
		TArray<FTransform3f> Bones;
		FVector Eye = FVector::ZeroVector;
		FRotator Look = FRotator::ZeroRotator;
		bool bAlive = true;
	};
	struct FTrack
	{
		TArray<FMoment> Moments;   // oldest first
	};
	struct FShots
	{
		double Time = 0.0;
		TWeakObjectPtr<const AWowCharacter> Shooter;
		FVector From;
		TArray<FVector> Ends;
	};
	struct FStandIn
	{
		TWeakObjectPtr<AActor> Actor;
		TWeakObjectPtr<UPoseableMeshComponent> Body;
	};
	TMap<TWeakObjectPtr<AWowCharacter>, FTrack> Tracks;
	TArray<FShots> Shots;
	TMap<TWeakObjectPtr<AWowCharacter>, FStandIn> StandIns;

	class APlayerController* Owner() const;
	void Record();
	void StartReplay();
	void StepReplay(double Clock);
	void EndReplay();
	void StepWatching(float DeltaTime);
	AWowCharacter* NextToWatch(const AWowCharacter* From) const;
	bool MakeStandIn(AWowCharacter* Of);
	void LookFrom(const FVector& Eye, const FRotator& Look, const FVector& Offset, float Fov, float DeltaTime, double Ease);
	void Camera(const FVector& At, const FRotator& Turn, float Fov);
	void Leave();

	EStage Now = EStage::None;
	double DiedAt = 0.0;
	double RecordAt = 0.0;
	double PlayedTo = 0.0;    // the replay's own clock, so far
	double StageAt = 0.0;
	FVector FellAt = FVector::ZeroVector;
	FRotator FellLook = FRotator::ZeroRotator;
	bool bHeadshot = false;
	FName Weapon;
	TWeakObjectPtr<AWowCharacter> Mine;
	TWeakObjectPtr<AWowCharacter> KilledBy;
	TWeakObjectPtr<AWowCharacter> Target;
	bool bFireWas = false;
	double AloneSince = -1.0;
	FVector CameraAt = FVector::ZeroVector;
	bool bCameraSet = false;
	UPROPERTY()
	ACameraActor* View = nullptr;
};
