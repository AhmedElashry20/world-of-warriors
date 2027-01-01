// A soldier: first-person camera, the rules' movement (UWowMovementComponent), the body's state
// (UWowVitalsComponent) and the weapons (UWowWeaponComponent). Everything that matters is decided
// on the server; the owning client predicts movement and shots and is corrected.
#pragma once

#include "CoreMinimal.h"
#include "Combat/WowHit.h"
#include "GameFramework/Character.h"
#include "Rules/WowCamera.h"
#include "Rules/WowCombat.h"
#include "Rules/WowRules.h"
#include "Rules/WowDrop.h"
#include "Rules/WowMove.h"
#include "Rules/WowView.h"

#include "WowCharacter.generated.h"

class APlayerController;
class UCameraComponent;
class UPrimitiveComponent;
class USkeletalMeshComponent;
class UWowBalanceAsset;
class UWowChute;
class UWowLookComponent;
class UWowMedView;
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
	UWowChute* GetChute() const { return Chute; }
	class UWowArmsComponent* GetHands() const { return HandsOf; }
	UWowMedView* GetMed() const { return MedOf; }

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

	// ---- Being hit ----
	// On every machine: this soldier was struck (blood, a flinch, the way it falls).
	FOnWowHit OnWowHit;
	// Server: tells everyone (`Part`: Wow::Wounds::Zone).
	UFUNCTION(NetMulticast, Unreliable)
	void MulticastHit(FVector_NetQuantize10 Where, FVector_NetQuantizeNormal Normal, FVector_NetQuantizeNormal Direction, uint8 Part, float Amount, bool bKilled);
	// The hurt player's own machine: from where and how hard (the view is thrown; the screen's red).
	UFUNCTION(Client, Unreliable)
	void ClientHurt(FVector_NetQuantize From, float Amount, bool bHead);
	FOnWowHurt OnWowHurt;
	// The shock of a blast or of a round passing close, on the machine of whoever is near.
	static void FeelBlast(const UWorld* World, const FVector& Where);
	static void FeelShots(const UWorld* World, const AWowCharacter* Shooter, const FVector& From, const TArray<FVector>& Ends);

	// ---- His hand on a door (every machine: World/WowDoors.h) ----
	void PushDoor(const FVector& Spot)
	{
		++DoorPushes;
		DoorSpot = Spot;
	}
	uint32 GetDoorPushes() const { return DoorPushes; }
	const FVector& GetDoorSpot() const { return DoorSpot; }

	// ---- Knocked down (a squad's soldier: Wow::Downed) ----
	bool HasCanopy() const { return bCanopy; }
	void GiveCanopy() { bCanopy = true; }
	bool IsKnocked() const { return bKnocked; }
	// How far a mate has got with raising it, 0 .. 1.
	float ReviveShare() const { return Reviving / 255.f; }
	void SetKnocked(bool bNow);
	void SetReviveShare(float Share) { Reviving = static_cast<uint8>(FMath::RoundToInt(FMath::Clamp(Share, 0.f, 1.f) * 255.f)); }

	// ---- The body's moves, for whoever draws it (every machine) ----
	// Over, onto or through what, and how far into it (0 .. 1).
	Wow::Movement::Traverse TraverseKind() const;
	float TraverseShare() const;
	bool IsSliding() const;
	// On its way down to the ground or up from it (0 off the ground .. 1 lying), and crouched (0 .. 1).
	const Wow::Movement::Posture& Posture() const;
	FVector FeetLocation() const;
	// -1 left .. 1 right.
	float GetLean() const { return Lean; }

	// ---- The view from behind (its player's machine) ----
	// Drawn over the shoulder now, the body seen and the arms not (V; back to the eye through a
	// scope, or with no room behind).
	bool IsSeenFromBehind() const { return bFromBehind; }
	// The look a shot must have to land where the crosshair of that view is (the recoil taken out:
	// the weapon adds it).
	FRotator ShoulderAim() const;
	// The player's own settings of his view (this machine's): how much of the shaking and the head's
	// bobbing he is shown, 0 .. 1.
	static inline float ViewShake = 1.f;
	virtual void CalcCamera(float DeltaTime, struct FMinimalViewInfo& OutResult) override;

	virtual void CheckJumpInput(float DeltaTime) override;

	// The body's speed factor (fatigue, injury, age, load), from the server.
	float GetSpeedFactor() const { return SpeedFactor; }

	// One tick of input where the pawn is controlled (the player's machine, or the server for a
	// bot): movement through the movement component, weapons through the weapon component (which
	// predicts on the client and sends the same frame to the server).
	void ApplyInput(const FWowInputFrame& Frame, float DeltaSeconds);
	// One weapon tick (a fixed 1/60 s for players): predicted on the client and sent on, or
	// decided at once where this machine is the server.
	void StepWeapon(const FWowInputFrame& Frame, float DeltaSeconds);

	// The weapon is in the hands but cannot be used: over a wall, going down to the ground or up.
	bool IsWeaponAway() const;
	// Leans towards what the input holds (Q / E), not while sprinting, nor into a wall.
	void StepLean(const Wow::Input& In, float DeltaSeconds);

	// The rules' pose now (for lag compensation and the AI's senses).
	Wow::Pose CurrentPose() const;
	// The rules' stance: Movement::Stand / Crouch / Prone / Slide.
	int32 Stance() const;
	// Where the eyes are, in the world.
	FVector EyeLocation() const;
	// How far the sights are to the eye (0 .. 1), as any machine sees it.
	float SeenAds() const;
	// What the hands do besides, as any machine sees it: one of these, and above it the blows struck (6 bits).
	enum EHandsDo : uint8 { HandsIdle, HandsCook, HandsTreat, HandsThrew };
	uint8 SeenHands() const;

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

	// From the plane to the ground: the body in the air, its parachute, the view from behind it.
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	UWowChute* Chute = nullptr;

	// A wound being dressed, seen and heard (drawing only).
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	UWowMedView* MedOf = nullptr;

	// The first-person arms: on the camera, seen only by the owner; what they and the weapon in them
	// do is the arms component's (Player/WowArmsComponent.h).
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	USkeletalMeshComponent* Arms = nullptr;
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	class UWowArmsComponent* HandsOf = nullptr;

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

	// What it is climbing over (Wow::Movement::Traverse), for the other machines.
	UPROPERTY(Replicated)
	uint8 RepTraverse = 0;

	UPROPERTY(Replicated)
	bool bKnocked = false;

	// The canopy on his back, packed again after each landing (Wow::Drop::OpensAgain): his who came by the plane.
	UPROPERTY(Replicated)
	bool bCanopy = false;

	UPROPERTY(Replicated)
	uint8 Reviving = 0;
	// The aimed weapon, for the other machines (0 .. 255: SeenAds).
	UPROPERTY(Replicated)
	uint8 RepAds = 0;
	// ... and what the hands do (SeenHands).
	UPROPERTY(Replicated)
	uint8 RepHands = 0;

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
	uint32 DoorPushes = 0;
	FVector DoorSpot = FVector::ZeroVector;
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
	// Where the eye is: over the feet by the posture, aside by the lean, ahead lying down, stopped short
	// of walls; the camera sits there (with the head's small movements on the player's own machine).
	void PlaceEye();
	FVector EyeOffset = FVector(0.0, 0.0, 72.0);  // from the capsule's centre, turned with the body
	// Aside and ahead of the body's middle as far as nothing solid is in the way.
	double Clear(const FVector& From, const FVector& Way) const;
	// What the head does (Wow::View::Head), and the last frame's look for its turning.
	Wow::View::Head HeadFeel;
	float LastYaw = 0.f;
	bool bJumpWasDown = false;
	double TraverseAt = 0.0;     // when this machine saw it begin
	uint8 SeenTraverse = 0;
	// From behind: how far out of the eye the view is (0 .. 1), the room the camera has.
	float BehindShare = 0.f;
	float HelpShare = 0.f;       // out of the eye, over his own body at the mate who dresses him
	FVector HelpAt = FVector::ZeroVector, HelpTo = FVector::ZeroVector;   // (from the body: where from, and at what)
	bool bFromBehind = false;
	bool bBoomClose = false;
	double BoomLong = 1.0;
	// Over which shoulder, 1 right .. -1 left: the one he last leaned to.
	double Shoulder = 1.0;
	double WantShoulder = 1.0;
	bool bBodyShown = false;
	FVector ShoulderAt = FVector::ZeroVector;
	void StepShoulder(float DeltaSeconds, double Ads);
	void StepHelped(float DeltaSeconds);
	void CalcOwnCamera(float DeltaTime, struct FMinimalViewInfo& OutResult);
	// The body and what it holds shown to its own player (and the arms not), or the other way round.
	void ShowBody(bool bShow);
	// The parts that are there for their shadow alone when the player sees with his own eyes.
	TSet<TWeakObjectPtr<UPrimitiveComponent>> ShadowOnly;
};
