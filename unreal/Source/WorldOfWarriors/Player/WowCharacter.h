// A soldier: first-person camera, the rules' movement (UWowMovementComponent), the body's state
// (UWowVitalsComponent) and the weapons (UWowWeaponComponent). Everything that matters is decided
// on the server; the owning client predicts movement and shots and is corrected.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Character.h"
#include "Rules/WowCombat.h"
#include "Rules/WowRules.h"
#include "Rules/WowDrop.h"
#include "Rules/WowView.h"

#include "WowCharacter.generated.h"

class APlayerController;
class UCameraComponent;
class USkeletalMeshComponent;
class UWowBalanceAsset;
class UWowLookComponent;
class UWowVitalsComponent;
class UWowWeaponComponent;
struct FWowInputFrame;

UCLASS()
class WORLDOFWARRIORS_API AWowCharacter : public ACharacter
{
	GENERATED_BODY()

public:
	explicit AWowCharacter(const FObjectInitializer& ObjectInitializer);

	// The rules' numbers (the balance data asset, or the rules' defaults without one).
	const Wow::Balance& Rules() const { return CachedRules; }

	// The aimed breath now: 0 breathing, 1 held, 2 gasping (for the HUD's line in a scope).
	int32 GetBreathState() const { return BreathState; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	UWowVitalsComponent* GetVitals() const { return Vitals; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	UWowWeaponComponent* GetWeapon() const { return Weapon; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	UCameraComponent* GetCamera() const { return Camera; }

	USkeletalMeshComponent* GetArms() const { return Arms; }
	UWowLookComponent* GetLook() const { return LookOf; }

	// The night-vision goggles: worn now (as the server says), and the owner's request to put them
	// down or up (the server refuses without them or when dead).
	bool IsNightVisionOn() const { return bNightVision; }
	UFUNCTION(Server, Reliable)
	void ServerNightVision(bool bOn);

	// The combat operation's drop: aboard the plane, falling free, under the parachute, or Ground.
	Wow::Drop::Phase DropPhase() const;
	// No weapon in the hands: from the plane to the ground, in deep water, asleep.
	bool HandsBusy() const;
	bool IsAsleep() const;
	// No jump while asleep (on the server too, whatever a client's move says).
	virtual bool CanJumpInternal_Implementation() const override;
	// A jump trains fitness a little (the server's body; the owner's prediction of it does not).
	virtual void OnJumped_Implementation() override;
	// A landing: a hard one hurts, a fall from about 5 m breaks a leg (Wow::Wounds::Fall; the server's).
	virtual void Landed(const FHitResult& Hit) override;

	// The body's speed factor (fatigue, injury, age, load), from the server.
	float GetSpeedFactor() const { return SpeedFactor; }

	// One tick of input where the pawn is controlled (the player's machine, or the server for a
	// bot): movement through the movement component, weapons through the weapon component (which
	// predicts on the client and sends the same frame to the server).
	void ApplyInput(const FWowInputFrame& Frame, float DeltaSeconds);
	// One weapon tick (a fixed 1/60 s for players): predicted on the client and sent on, or
	// decided at once where this machine is the server.
	void StepWeapon(const FWowInputFrame& Frame, float DeltaSeconds);

	// Leans towards what the input holds (Q / E), not while sprinting.
	void StepLean(const Wow::Input& In, float DeltaSeconds);

	// The rules' pose now (for lag compensation and the AI's senses).
	Wow::Pose CurrentPose() const;
	// The rules' stance: Movement::Stand / Crouch / Prone.
	int32 Stance() const;
	// Where the eyes are, in the world.
	FVector EyeLocation() const;

	// Lag compensation (server): where this character was at a past tick.
	const Wow::PoseHistory& History() const { return PoseLog; }

	UFUNCTION(BlueprintPure, Category = "Wow")
	bool IsAlive() const;

	// Server: died (ragdoll, input off); the game mode respawns a new body.
	void Die();

	virtual void BeginPlay() override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Ticks per second of the pose log (and of the server's simulation clock).
	static constexpr double PoseRate = 60.0;

protected:
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	UCameraComponent* Camera = nullptr;

	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	UWowVitalsComponent* Vitals = nullptr;

	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	UWowWeaponComponent* Weapon = nullptr;

	// What is seen of it: the body, the weapon, the arms (drawing only).
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	UWowLookComponent* LookOf = nullptr;

	// The first-person arms and weapon (the art sets the mesh: licensed arms, docs/ASSETS.md): on
	// the camera, seen only by the owner, moved each frame by the view's feel (Wow::View::Hands).
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	USkeletalMeshComponent* Arms = nullptr;

	// Where the arms rest in front of the eye (cm, degrees), before the feel moves them.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	FVector ArmsRest = FVector::ZeroVector;
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	FRotator ArmsRestRotation = FRotator(0.f, 90.f, 0.f);  // (the clips are in the eye's own space, looking along -Y)

	// The tuning; none: the rules' defaults.
	UPROPERTY(EditDefaultsOnly, Category = "Wow")
	UWowBalanceAsset* Balance = nullptr;

	UPROPERTY(Replicated)
	float SpeedFactor = 1.f;

	UPROPERTY(Replicated)
	float Lean = 0.f;

	// The stance, for the other machines (prone travels only in the owner's moves to the server).
	UPROPERTY(Replicated)
	uint8 RepStance = 0;

	UPROPERTY(ReplicatedUsing = OnRep_Dead)
	bool bDead = false;

	// When the replicated place was moved to (the server's milliseconds, their low 16 bits) and, above
	// them, half the capsule's height in half centimetres: the feet's place, whatever the stance is by now.
	UPROPERTY(ReplicatedUsing = OnRep_Moved)
	uint32 Moved = 0;
	UFUNCTION()
	void OnRep_Moved();
	virtual void PreReplication(class IRepChangedPropertyTracker& ChangedPropertyTracker) override;

	// Night-vision goggles worn down over the eyes (Wow::NightVision): set by the server only while
	// the body is alive and carries the goggles; every machine knows (others could see them worn).
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "Wow")
	bool bNightVision = false;

	UFUNCTION()
	void OnRep_Dead();

private:
	Wow::Balance CachedRules;
	Wow::PoseHistory PoseLog;
	double LastLogged = -1.0;
	// Server: this tick's pose at the time its move was made (Player/WowCharacterNet.cpp).
	void LogPose();
	// A host's guest (and its bots) as drawn on the host's own screen: at the moment everybody is drawn
	// at, from the pose log.
	void DrawGuest();
	FVector ToldAt = FVector::ZeroVector;
	FVector ToldSpeed = FVector::ZeroVector;
	float ToldYaw = 0.f;
	void GoLimp();
	// The camera: the lean's side step everywhere (the eye shots leave from), and on the player's
	// own machine the look + recoil + the shots' punch + the lean's roll + the ADS zoom.
	void UpdateView(float DeltaSeconds);
	Wow::View::Kick ViewKick;
	uint32 SeenShots = 0;
	// The feel: the hands' sway, bob and sprint pose, the camera's roll, the aimed breath.
	Wow::View::Hands ViewHands;
	FRotator LastLook = FRotator::ZeroRotator;
	bool bHasLastLook = false;
	FVector2D LastBreath = FVector2D::ZeroVector;  // the breath's sway already in the look
	// The aimed breath: 0 breathing, 1 held, 2 gasping (Wow::View::HandsOut::BreathState), for the HUD.
	int32 BreathState = 0;
	void StepFeel(APlayerController* PC, float DeltaSeconds, double Ads, double& OutRoll);
	// The owner's view through the goggles (the camera's post-process): the exposure for the
	// scene's light, green, grain, bloom; cleared when they come off.
	void StepNightVision();
	bool bNightVisionShown = false;
	static constexpr float BaseFov = 90.f;
	static constexpr float EyeHeight = 72.f;  // cm over the capsule's centre: 1.62 m over the feet
};
