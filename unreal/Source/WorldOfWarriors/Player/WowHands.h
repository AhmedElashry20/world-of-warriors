// The hands of the player at this machine, whatever they hold: a gamepad (its sticks, its buttons in the
// layout he chose), a phone's glass, the phone's own turning; the little help the aim gets from those two
// and never from a mouse; what the motors and the triggers answer; and which of them is in use now, so the
// prompts on the screen change the moment he picks up another one. What comes out is the same turn of the
// view and the same buttons a keyboard and a mouse make: the server is asked nothing new.
//
// The controller calls Step after its input is read and Finish as it fills the frame; the touch screen's
// widget (UI/WowTouchLayer.h) gives it the fingers.
#pragma once

#include "CoreMinimal.h"
#include "InputCoreTypes.h"
#include "Rules/WowFeel.h"
#include "Rules/WowPad.h"
#include "Rules/WowTouch.h"
#include "Subsystems/LocalPlayerSubsystem.h"

#include "WowHands.generated.h"

class AWowCharacter;
class AWowPickup;
class AWowPlayerController;
class IInputProcessor;
class SWowTouchLayer;
class UInputAction;
class UInputMappingContext;

UENUM()
enum class EWowDevice : uint8
{
	Keys,
	Pad,
	Glass,
};

UCLASS()
class WORLDOFWARRIORS_API UWowHands : public ULocalPlayerSubsystem
{
	GENERATED_BODY()

public:
	// The hands of this controller's player; of the first player here (for whom only the world is known).
	static UWowHands* Of(const APlayerController* PC);
	static UWowHands* First(const UObject* WorldContext);

	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;

	// ---- What the controller calls ----
	// The gamepad's buttons are this class's: taken out of the context the controller built (its keyboard's
	// and mouse's stay).
	static void TakePad(UInputMappingContext* Context);
	// After the input of this frame is read, before the view turns.
	void Step(AWowPlayerController& PC, float DeltaTime);
	// The frame's buttons: `Held` (the keyboard's) with this class's added; and its stick, when one is pushed.
	uint32 Finish(const AWowPlayerController& PC, uint32 Held, FVector2D& Move);

	// ---- Which is in use ----
	EWowDevice Device() const { return Now; }
	bool OnGlass() const { return Now == EWowDevice::Glass; }
	bool OnPad() const { return Now == EWowDevice::Pad; }
	// Which pictures its buttons have (the player's own choice first).
	Wow::Pads::Kind PadKind() const;
	// The gamepad's button that does what this action of the controller's does ("Button256", "Sheet" ...).
	static FKey PadKeyFor(FName Action);
	void Note(EWowDevice What, const FString& Name = FString());
	FSimpleMulticastDelegate OnDeviceChanged;

	// ---- What the hands feel ----
	void Felt(Wow::Feel::What What, double Strength = 1.0);
	// A blast at `Where`: felt by whoever here is near it.
	static void Blast(const UWorld* World, const FVector& Where);
	int32 FeltCount(Wow::Feel::What What) const { return Counts[static_cast<int32>(What)]; }

	// ---- The glass ----
	Wow::Touch::Pad& Glass() { return Fingers; }
	const Wow::Touch::Pad& Glass() const { return Fingers; }
	// The screens lie over it (a menu, the sheet): no buttons, no fingers.
	bool IsCovered() const { return bCovered; }
	// Turned aside from the soldier's own look while a finger is on the free-look button.
	FRotator FreeLook() const { return Aside; }
	static FRotator FreeLookOf(const APlayerController* PC);
	// What lies in reach, the nearest first.
	struct FNear
	{
		TWeakObjectPtr<AWowPickup> Thing;
		FText Name;
		FText Amount;
	};
	const TArray<FNear>& Near() const { return Around; }
	void TakeThing(int32 Index);

	// ---- The aim's help ---- (for tests: whom it sees, how far off the crosshair)
	const AWowCharacter* Target() const { return Seen.Get(); }
	double TargetOff() const { return Off.Size(); }

	// The settings changed: read again.
	void Reload();

private:
	void ReadPad(const APlayerController& PC, float DeltaTime);
	void ShowGlass(AWowPlayerController& PC);
	void TellGlass(const AWowPlayerController& PC, const AWowCharacter* Me);
	void Presses(AWowPlayerController& PC);
	void Inject(const APlayerController& PC, FName Action) const;
	void LookFor(const AWowPlayerController& PC, const AWowCharacter& Me, float DeltaTime);
	void LookAround(const AWowCharacter& Me);
	void Feel(AWowPlayerController& PC, const AWowCharacter* Me);
	void Play(AWowPlayerController& PC);
	void SetTriggers(const APlayerController& PC, const Wow::Feel::Trigger& Fire, const Wow::Feel::Trigger& Aim);
	void LetGo();

	// The controller's actions by their names (what TakePad saw in its context).
	TMap<FName, TWeakObjectPtr<const UInputAction>> Actions;

	EWowDevice Now = EWowDevice::Keys;
	Wow::Pads::Kind Held = Wow::Pads::Kind::Plain;
	TSharedPtr<IInputProcessor> Watcher;
	TSharedPtr<SWowTouchLayer> Layer;
	TWeakObjectPtr<UWorld> LayerIn;
	FDelegateHandle SettingsHandle;
	bool bMouseIsFinger = false;  // (-WowTouch: this machine's mouse as a finger)
	TWeakObjectPtr<APlayerController> CursorFor;
	bool bCovered = false;

	Wow::Pads::Buttons Buttons;
	Wow::Pads::Looker Turner;
	Wow::Pads::Push Walk, Turn;  // the sticks, shaped
	uint32 PadDown = 0;
	uint32 PadBefore = 0;
	Wow::Touch::Pad Fingers;
	// The gun wanted, whichever hand last changed it: 0 the long one, 1 the pistol, 2 the second.
	int32 Gun = 0;
	int32 GlassGun = 0;     // the one the fingers were last told they hold
	uint32 KeysGun = 0;
	bool bWasAlive = false;

	FRotator Aside = FRotator::ZeroRotator;
	TArray<FNear> Around;
	double AroundAt = -1.0;

	TWeakObjectPtr<const AWowCharacter> Seen;
	FVector2D Off = FVector2D::ZeroVector;  // degrees to them: right, up
	double Metres = 0.0;
	double OnFor = 0.0;                     // seconds the crosshair has been on them
	bool bAimed = false;

	Wow::Feel::Hands Knocks;
	struct FBeat
	{
		double At;
		Wow::Feel::Pulse Pulse;
	};
	TArray<FBeat> Beats;
	int32 Counts[static_cast<int32>(Wow::Feel::What::Count)] = {};
	uint32 SeenShots = 0;
	bool bSeenShots = false;
	float SeenHealth = -1.f;
	int32 SeenAmmo = -1;
	bool bSeenReload = false;
	bool bSeenDry = false;
	float FallSpeed = 0.f;
	Wow::Feel::Trigger FireNow, AimNow;
};
