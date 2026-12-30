#include "Player/WowHands.h"

#include "Combat/WowLootSubsystem.h"
#include "Combat/WowPickup.h"
#include "Combat/WowSmokeSubsystem.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/GameViewportClient.h"
#include "Engine/LocalPlayer.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "EnhancedInputSubsystems.h"
#include "EnhancedPlayerInput.h"
#include "Framework/Application/IInputProcessor.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowGameState.h"
#include "Game/WowHandSettings.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/InputDeviceProperties.h"
#include "GameFramework/PlayerInput.h"
#include "GenericPlatform/IInputInterface.h"
#include "HAL/PlatformMisc.h"
#include "InputAction.h"
#include "InputMappingContext.h"
#include "GenericPlatform/InputDeviceRegistry.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowAimHelp.h"
#include "Rules/WowCombat.h"
#include "Rules/WowLoot.h"
#include "Survival/WowVitalsComponent.h"
#include "UI/WowTouchLayer.h"

namespace
{
	using Wow::Pads::Act;
	using Wow::Touch::Btn;
	constexpr uint32 GunBits = Wow::Input::Secondary | Wow::Input::Weapon2;
	constexpr double SteadyFor = 0.1;     // seconds on an enemy before the weapon fires by itself
	constexpr double AroundEvery = 0.2;   // seconds between looks at what lies in reach
	constexpr double BlastFelt = 25.0;    // metres
	constexpr int32 NearMost = 4;

	// Sees every event before the screens do and says which hand made it. It takes none of them.
	class FWowHandWatch : public IInputProcessor
	{
	public:
		explicit FWowHandWatch(UWowHands* InHands) : Hands(InHands) {}
		virtual void Tick(const float, FSlateApplication&, TSharedRef<ICursor>) override {}
		virtual bool HandleKeyDownEvent(FSlateApplication&, const FKeyEvent& E) override
		{
			E.GetKey().IsGamepadKey() ? Pad(E.GetInputDeviceId()) : Say(EWowDevice::Keys);
			return false;
		}
		virtual bool HandleAnalogInputEvent(FSlateApplication&, const FAnalogInputEvent& E) override
		{
			// (A stick lying by itself drifts a little: that is nobody's hand.)
			if (E.GetKey().IsGamepadKey() && FMath::Abs(E.GetAnalogValue()) > 0.4f)
			{
				Pad(E.GetInputDeviceId());
			}
			return false;
		}
		virtual bool HandleMouseMoveEvent(FSlateApplication& App, const FPointerEvent& E) override
		{
			if (E.IsTouchEvent())
			{
				Say(EWowDevice::Glass);
			}
			else if (!App.IsFakingTouchEvents() && E.GetCursorDelta().SizeSquared() > 9.f)
			{
				Say(EWowDevice::Keys);
			}
			return false;
		}
		virtual bool HandleMouseButtonDownEvent(FSlateApplication& App, const FPointerEvent& E) override
		{
			Say(E.IsTouchEvent() || App.IsFakingTouchEvents() ? EWowDevice::Glass : EWowDevice::Keys);
			return false;
		}
		virtual const TCHAR* GetDebugName() const override { return TEXT("WowHands"); }

	private:
		void Say(EWowDevice D) const
		{
			if (UWowHands* H = Hands.Get())
			{
				H->Note(D);
			}
		}
		void Pad(FInputDeviceId Id) const
		{
			// (What the engine wrote down when the pad was plugged in: its name tells whose pictures its buttons bear.)
			const TOptional<FInputDeviceDescriptor> Known = FInputDeviceRegistry::FindDescriptor(Id);
			if (UWowHands* H = Hands.Get())
			{
				H->Note(EWowDevice::Pad, Known ? Known->InputDeviceName.ToString() + TEXT(" ") + Known->HardwareDeviceIdentifier.ToString() : FString());
			}
		}
		TWeakObjectPtr<UWowHands> Hands;
	};

	// The controller's action each act is, where it is one of its named ones.
	FName ActionOf(Act A)
	{
		switch (A)
		{
		case Act::Eat: return FName("Eat");
		case Act::Drink: return FName("Drink");
		case Act::Sheet: return FName("Sheet");
		case Act::Map: return FName("Map");
		case Act::View: return FName("ThirdPerson");
		case Act::Goggles: return FName("NightVision");
		default: return NAME_None;
		}
	}

	Act ActOf(const FString& Action)
	{
		struct FPair
		{
			const TCHAR* Name;
			Act Does;
		};
		static const FPair Named[] = {{TEXT("Pistol"), Act::Swap}, {TEXT("Primary"), Act::Swap}, {TEXT("NextGun"), Act::Swap}, {TEXT("Eat"), Act::Eat},
			{TEXT("Drink"), Act::Drink}, {TEXT("Sheet"), Act::Sheet}, {TEXT("SheetOnly"), Act::Sheet}, {TEXT("Map"), Act::Map}, {TEXT("ThirdPerson"), Act::View},
			{TEXT("NightVision"), Act::Goggles}, {TEXT("GrenadeKind"), Act::Kind}};
		for (const FPair& P : Named)
		{
			if (Action == P.Name)
			{
				return P.Does;
			}
		}
		FString Bit;
		if (!Action.Split(TEXT("Button"), nullptr, &Bit) || !Bit.IsNumeric())
		{
			return Act::None;
		}
		switch (static_cast<uint32>(FCString::Atoi(*Bit)))
		{
		case Wow::Input::Jump: return Act::Jump;
		case Wow::Input::Sprint: return Act::Sprint;
		case Wow::Input::Crouch: return Act::Crouch;
		case Wow::Input::Prone: return Act::Prone;
		case Wow::Input::Fire: return Act::Fire;
		case Wow::Input::Aim: return Act::Aim;
		case Wow::Input::Reload: return Act::Reload;
		case Wow::Input::LeanLeft: return Act::LeanLeft;
		case Wow::Input::LeanRight: return Act::LeanRight;
		case Wow::Input::Grenade: return Act::Grenade;
		case Wow::Input::Use: return Act::Use;
		case Wow::Input::Heal: return Act::Heal;
		case Wow::Input::Boost: return Act::Boost;
		case Wow::Input::Melee: return Act::Melee;
		default: return Act::None;
		}
	}

	bool HasGlass()
	{
		return PLATFORM_ANDROID != 0 || PLATFORM_IOS != 0;
	}

	// What a thing on the ground is called: by itself where it knows its name, else by its kind.
	template <typename T>
	FText NameOf(const T& Thing)
	{
		if constexpr (requires { Thing.Label(); })
		{
			return Thing.Label();
		}
		else
		{
			const FWowLootItem& It = Thing.GetItem();
			static const TCHAR* const Keys[] = {TEXT("item.weapon"), TEXT("item.ammo"), TEXT("item.vest"), TEXT("item.helmet"), TEXT("item.bandages"), TEXT("item.medkit"),
				TEXT("item.frag"), TEXT("item.smoke"), TEXT("item.flash"), TEXT("item.backpack"), TEXT("item.syringe"), TEXT("item.pills")};
			const bool bGun = It.Kind == static_cast<int32>(Wow::Loot::Kind::Gun);
			return FText::FromStringTable(FName("WowStrings"), bGun ? TEXT("weapon.") + It.Weapon.ToString() : FString(Keys[FMath::Clamp(It.Kind, 0, static_cast<int32>(UE_ARRAY_COUNT(Keys)) - 1)]));
		}
	}
}

UWowHands* UWowHands::Of(const APlayerController* PC)
{
	return PC ? ULocalPlayer::GetSubsystem<UWowHands>(PC->GetLocalPlayer()) : nullptr;
}

UWowHands* UWowHands::First(const UObject* WorldContext)
{
	const UWorld* World = WorldContext ? WorldContext->GetWorld() : nullptr;
	return Of(World ? World->GetFirstPlayerController() : nullptr);
}

void UWowHands::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	Reload();
	SettingsHandle = UWowHandSettings::Get().OnChanged.AddUObject(this, &UWowHands::Reload);
	Now = HasGlass() ? EWowDevice::Glass : EWowDevice::Keys;
#if !UE_BUILD_SHIPPING
	bMouseIsFinger = !HasGlass() && FParse::Param(FCommandLine::Get(), TEXT("WowTouch"));
#endif
	if (FSlateApplication::IsInitialized())
	{
		Watcher = MakeShared<FWowHandWatch>(this);
		FSlateApplication::Get().RegisterInputPreProcessor(Watcher);
		if (bMouseIsFinger)
		{
			Now = EWowDevice::Glass;
			FSlateApplication::Get().SetIsFakeTouch(true);
		}
	}
}

void UWowHands::Deinitialize()
{
	UWowHandSettings::Get().OnChanged.Remove(SettingsHandle);
	if (Watcher && FSlateApplication::IsInitialized())
	{
		FSlateApplication::Get().UnregisterInputPreProcessor(Watcher);
	}
	Watcher.Reset();
	Layer.Reset();
	Super::Deinitialize();
}

void UWowHands::Reload()
{
	const UWowHandSettings& S = UWowHandSettings::Get();
	Fingers.Set = S.Touch();
	Buttons.Set = S.Pad();
	// (Which pictures the buttons have may be another now.)
	OnDeviceChanged.Broadcast();
}

// ---------------------------------------------------------------- Which hand

void UWowHands::Note(EWowDevice What, const FString& Name)
{
	Wow::Pads::Kind Kind = Held;
	if (What == EWowDevice::Pad && !Name.IsEmpty())
	{
		Kind = Wow::Pads::KindOf(TCHAR_TO_UTF8(*Name));
	}
	if (What == Now && Kind == Held)
	{
		return;
	}
	if (What != Now)
	{
		LetGo();
	}
	Now = What;
	Held = Kind;
	OnDeviceChanged.Broadcast();
}

Wow::Pads::Kind UWowHands::PadKind() const
{
	const int32 Own = UWowHandSettings::Get().PadPictures;
	return Own == 1 ? Wow::Pads::Kind::Letters : Own == 2 ? Wow::Pads::Kind::Shapes : Own == 3 ? Wow::Pads::Kind::Plain : Held;
}

FKey UWowHands::PadKeyFor(FName Action)
{
	const Wow::Pads::Options O = UWowHandSettings::Get().Pad();
	const Wow::Pads::Key Logical = Wow::Pads::KeyFor(ActOf(Action.ToString()), O.Layout);
	return Logical == Wow::Pads::Key::None ? FKey(EKeys::Invalid)
		: FKey(UTF8_TO_TCHAR(Wow::Pads::EngineName(static_cast<Wow::Pads::Key>(O.Swapped[static_cast<size_t>(Logical)]))));
}

void UWowHands::TakePad(UInputMappingContext* Context)
{
	if (!Context)
	{
		return;
	}
	UWowHands* H = Of(Context->GetTypedOuter<APlayerController>());
	if (H)
	{
		H->Actions.Reset();
	}
	TArray<TPair<const UInputAction*, FKey>> Pads;
	for (const FEnhancedActionKeyMapping& M : Context->GetMappings())
	{
		if (H && M.Action)
		{
			H->Actions.Add(M.Action->GetFName(), M.Action.Get());
		}
		// (The menu's button stays the controller's, wherever it is bound.)
		if (M.Key.IsGamepadKey() && M.Key != EKeys::Gamepad_Special_Right)
		{
			Pads.Emplace(M.Action, M.Key);
		}
	}
	for (const TPair<const UInputAction*, FKey>& P : Pads)
	{
		Context->UnmapKey(P.Key, P.Value);
	}
}

// ---------------------------------------------------------------- One frame

void UWowHands::LetGo()
{
	Buttons.ReleaseAll();
	Turner.Reset();
	Fingers.ReleaseAll();
	Walk = Turn = {};
	PadDown = PadBefore = 0;
	Aside = FRotator::ZeroRotator;
	bAimed = false;
}

void UWowHands::ReadPad(const APlayerController& PC, float DeltaTime)
{
	const UPlayerInput* In = PC.PlayerInput;
	if (!In)
	{
		return;
	}
	PadBefore = PadDown;
	PadDown = 0;
	for (int32 I = 0; I < Wow::Pads::Keys; ++I)
	{
		const Wow::Pads::Key K = static_cast<Wow::Pads::Key>(I);
		bool bDown = false;
		if (K == Wow::Pads::Key::L2 || K == Wow::Pads::Key::R2)
		{
			// A trigger counts from as far as the player set; a pad without its reading gives the press alone.
			const float Pull = In->GetRawKeyValue(K == Wow::Pads::Key::L2 ? EKeys::Gamepad_LeftTriggerAxis : EKeys::Gamepad_RightTriggerAxis);
			bDown = Pull > 0.01f ? Pull >= Buttons.Set.TriggerAt : In->IsPressed(FKey(UTF8_TO_TCHAR(Wow::Pads::EngineName(K))));
		}
		else
		{
			bDown = In->IsPressed(FKey(UTF8_TO_TCHAR(Wow::Pads::EngineName(K))));
		}
		PadDown |= bDown ? 1u << I : 0u;
	}
	Wow::Pads::Push L{In->GetRawKeyValue(EKeys::Gamepad_LeftX), In->GetRawKeyValue(EKeys::Gamepad_LeftY)};
	Wow::Pads::Push R{In->GetRawKeyValue(EKeys::Gamepad_RightX), In->GetRawKeyValue(EKeys::Gamepad_RightY)};
	if (Buttons.Set.bSticksSwapped)
	{
		Swap(L, R);
	}
	Walk = Wow::Pads::Shape(L, Buttons.Set.Move);
	Turn = Wow::Pads::Shape(R, Buttons.Set.Look);
	// (Keys that came by another way than the window's events: a test, a remote hand.)
	if (PadDown != 0 || FMath::Abs(Walk.X) + FMath::Abs(Walk.Y) > 0.3 || FMath::Abs(Turn.X) + FMath::Abs(Turn.Y) > 0.3)
	{
		Note(EWowDevice::Pad);
	}
	(void)DeltaTime;
}

void UWowHands::Step(AWowPlayerController& PC, float DeltaTime)
{
	AWowCharacter* Me = PC.GetPawn<AWowCharacter>();
	const bool bAlive = Me && Me->IsAlive();
	ShowGlass(PC);
	// A window of the game's own over the match: the hands are its.
	bCovered = PC.IsTalkOpen() || (PC.bShowMouseCursor && !PC.IsSheetOpen() && !(bMouseIsFinger && CursorFor == &PC)) || PC.IsPaused();
	if (bCovered)
	{
		LetGo();
		return;
	}
	const uint32 Was = PadDown;
	ReadPad(PC, DeltaTime);
	if (bAlive != bWasAlive)
	{
		// Another body (or none): what was held in the last one is let go. (The gun wanted stays.)
		const uint32 Down = PadDown;
		LetGo();
		PadDown = PadBefore = Down;
		Buttons.Follow(false, false, Gun == 1);
		Fingers.Follow(false, false, Gun == 1);
		bWasAlive = bAlive;
		bSeenShots = false;
		SeenHealth = -1.f;
		SeenAmmo = -1;
	}
	const FWowWeaponState* State = Me && Me->GetWeapon() ? &Me->GetWeapon()->GetState() : nullptr;
	const bool bAir = Me && Wow::Drop::InAir(Me->DropPhase());
	if (Now == EWowDevice::Pad)
	{
		Buttons.bSecondGun = State && State->Primary2 >= 0;
		Buttons.bInAir = bAir;
		Buttons.HoldGun(Gun);
		if (PC.IsSheetOpen())
		{
			// The sheet: the directions choose, right (or the lower button) spends, the right button closes.
			const uint32 Fresh = PadDown & ~Was;
			const auto On = [Fresh](Wow::Pads::Key K) { return (Fresh & (1u << static_cast<uint32>(K))) != 0; };
			if (On(Wow::Pads::Key::PadUp)) Inject(PC, FName("SheetUp"));
			if (On(Wow::Pads::Key::PadDown)) Inject(PC, FName("SheetDown"));
			if (On(Wow::Pads::Key::PadRight) || On(Wow::Pads::Key::Down)) Inject(PC, FName("SheetSpend"));
			if (On(Wow::Pads::Key::Right) || On(Wow::Pads::Key::View)) Inject(PC, FName("Sheet"));
			Buttons.ReleaseAll();
		}
		else
		{
			Buttons.Step(PadDown, Walk.Y, DeltaTime);
			Gun = Buttons.Gun();
		}
	}
	if (Now == EWowDevice::Glass)
	{
		TellGlass(PC, Me);
		// (A finger's choice came with its event, before this: it counts, and is not told over with the old one.)
		Gun = Fingers.Gun() != GlassGun ? Fingers.Gun() : Gun;
		Fingers.HoldGun(Gun);
		GlassGun = Fingers.Gun();
	}
	Presses(PC);
	if (Me && bAlive)
	{
		LookFor(PC, *Me, DeltaTime);
		if (Now != EWowDevice::Keys && !PC.IsLookInputIgnored() && !PC.IsSheetOpen())
		{
			// ---- The view turns ----
			const UWowWeaponComponent* W = Me->GetWeapon();
			const bool bScoped = W && W->IsScoped();
			const double Ads = W ? W->AdsAmount() : 0.0;
			const bool bAiming = Now == EWowDevice::Pad ? Buttons.Aiming() : Fingers.Aiming();
			FVector2D By = FVector2D::ZeroVector;  // degrees: right, up
			bool bHand = false;
			if (Now == EWowDevice::Pad)
			{
				const Wow::Pads::Push P = Turner.Step(Turn, Buttons.Set.Turn, Ads, bScoped, DeltaTime);
				By = FVector2D(P.X, P.Y);
				bHand = By.SizeSquared() > 0.0 || FMath::Abs(Walk.X) + FMath::Abs(Walk.Y) > 0.0;
			}
			else
			{
				const Wow::Touch::Vec P = Fingers.TakeLook();
				By = FVector2D(P.X, P.Y);
				bHand = Fingers.Fingers() > 0;
				const Wow::Touch::Vec Free = Fingers.TakeFreeLook();
				Aside.Yaw = Fingers.IsFreeLooking() ? FMath::Clamp(Aside.Yaw + Free.X, -120.0, 120.0) : FMath::FInterpTo(Aside.Yaw, 0.0, DeltaTime, 12.0);
				Aside.Pitch = Fingers.IsFreeLooking() ? FMath::Clamp(Aside.Pitch + Free.Y, -60.0, 60.0) : FMath::FInterpTo(Aside.Pitch, 0.0, DeltaTime, 12.0);
			}
			// The phone (or the pad) turned in the hands.
			FVector Tilt, Spin, Gravity, Push;
			PC.GetInputMotionState(Tilt, Spin, Gravity, Push);
			const double Way = PLATFORM_ANDROID ? -1.0 : 1.0;  // (the engine gives the two phones' turning the other way round)
			const UWowHandSettings& S = UWowHandSettings::Get();
			const Wow::Touch::Vec G = Wow::Touch::GyroTurn(FMath::RadiansToDegrees(Spin.Y) * Way * (S.bGyroFlipY ? -1.0 : 1.0),
				FMath::RadiansToDegrees(Spin.Z) * Way * (S.bGyroFlipX ? -1.0 : 1.0), DeltaTime, Fingers.Set, bAiming);
			By += FVector2D(G.X, G.Y);
			// The help: never for a mouse, and only towards one the eye can see.
			if (S.bAimHelp && Seen.IsValid())
			{
				const Wow::AimHelp::Numbers N = GetDefault<UWowAimHelpSettings>()->Numbers();
				By *= Wow::AimHelp::Slow(Off.Size(), Metres, N);
				const Wow::AimHelp::Turn T = Wow::AimHelp::Pull({Off.X, Off.Y}, Metres, bAiming && !bAimed, bAiming, bHand, DeltaTime, N);
				By += FVector2D(T.Yaw, T.Pitch);
			}
			bAimed = bAiming;
			PC.RotationInput.Yaw += By.X;
			PC.RotationInput.Pitch += By.Y;
		}
	}
	else
	{
		Fingers.TakeLook();
		Seen = nullptr;
		OnFor = 0.0;
	}
	if (Now == EWowDevice::Glass && Me && bAlive)
	{
		LookAround(*Me);
	}
	else
	{
		Around.Reset();
	}
	Feel(PC, Me);
	Play(PC);
}

uint32 UWowHands::Finish(const AWowPlayerController& PC, uint32 KeysHeld, FVector2D& Move)
{
	// The keyboard's gun, when that is what changed.
	if ((KeysHeld & GunBits) != KeysGun)
	{
		KeysGun = KeysHeld & GunBits;
		Gun = (KeysGun & Wow::Input::Secondary) != 0 ? 1 : ((KeysGun & Wow::Input::Weapon2) != 0 ? 2 : 0);
	}
	uint32 Out = KeysHeld & ~GunBits;
	if (!bCovered && !PC.IsSheetOpen())
	{
		if (Now == EWowDevice::Pad)
		{
			Out |= Buttons.Bits() & ~GunBits;
		}
		else if (Now == EWowDevice::Glass)
		{
			Out |= Fingers.TakeButtons() & ~GunBits;
			Gun = Fingers.Gun();
		}
	}
	if (!bCovered)
	{
		if (Now == EWowDevice::Pad && (Walk.X != 0.0 || Walk.Y != 0.0))
		{
			Move = FVector2D(Walk.X, -Walk.Y);
		}
		else if (Now == EWowDevice::Glass && !PC.IsSheetOpen())
		{
			const Wow::Touch::Vec P = Fingers.Stick();
			Move = P.Length() > 0.0 ? FVector2D(P.X, P.Y) : Move;
		}
	}
	return Out | (Gun == 1 ? Wow::Input::Secondary : (Gun == 2 ? Wow::Input::Weapon2 : 0u));
}

// ---------------------------------------------------------------- The buttons that are no part of the fight

void UWowHands::Inject(const APlayerController& PC, FName Action) const
{
	UEnhancedInputLocalPlayerSubsystem* Sub = ULocalPlayer::GetSubsystem<UEnhancedInputLocalPlayerSubsystem>(PC.GetLocalPlayer());
	const TWeakObjectPtr<const UInputAction>* Named = Actions.Find(Action);
	// (An action this build's controller has not is no action: nothing happens.)
	if (Sub && Named && Named->IsValid())
	{
		Sub->InjectInputForAction(Named->Get(), FInputActionValue(true), {}, {});
	}
}

void UWowHands::Presses(AWowPlayerController& PC)
{
	if (Now == EWowDevice::Pad && !PC.IsSheetOpen())
	{
		for (const Act A : {Act::Eat, Act::Drink, Act::Map, Act::View, Act::Goggles})
		{
			if (Buttons.Take(A))
			{
				Inject(PC, ActionOf(A));
			}
		}
		// (Held up: the score table; a tap in Life mode's world: the sheet.)
		if (Buttons.Holds(Act::Sheet) || Buttons.Take(Act::Sheet))
		{
			Buttons.Take(Act::Sheet);
			Inject(PC, ActionOf(Act::Sheet));
		}
	}
	if (Now == EWowDevice::Glass)
	{
		struct FPair
		{
			Btn On;
			Act Does;
		};
		for (const FPair& P : {FPair{Btn::Eat, Act::Eat}, FPair{Btn::Drink, Act::Drink}, FPair{Btn::Map, Act::Map}, FPair{Btn::View, Act::View},
			FPair{Btn::NightVision, Act::Goggles}})
		{
			if (Fingers.TakePress(P.On))
			{
				Inject(PC, ActionOf(P.Does));
			}
		}
		if (Fingers.TakePress(Btn::Bag) || Fingers.IsDown(Btn::Bag))
		{
			Inject(PC, ActionOf(Act::Sheet));
		}
		if (Fingers.TakePress(Btn::Pause))
		{
			// As the keyboard's way out, wherever it is bound.
			PC.InputKey(FInputKeyEventArgs::CreateSimulated(EKeys::Escape, IE_Pressed, 1.f));
			PC.InputKey(FInputKeyEventArgs::CreateSimulated(EKeys::Escape, IE_Released, 0.f));
		}
	}
}

// ---------------------------------------------------------------- The glass

void UWowHands::ShowGlass(AWowPlayerController& PC)
{
	UWorld* World = PC.GetWorld();
	UGameViewportClient* View = World ? World->GetGameViewport() : nullptr;
	if (!View || (Now != EWowDevice::Glass && !Layer))
	{
		return;
	}
	if (!Layer || LayerIn != World)
	{
		// (A map's end takes every widget off the screen.)
		Layer = SNew(SWowTouchLayer).Hands(this);
		LayerIn = World;
		View->AddViewportWidgetForPlayer(PC.GetLocalPlayer(), Layer.ToSharedRef(), 12);
	}
	if (bMouseIsFinger && CursorFor != &PC)
	{
		CursorFor = &PC;
		PC.SetShowMouseCursor(true);
		FInputModeGameAndUI Mode;
		Mode.SetHideCursorDuringCapture(false);
		Mode.SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock);
		PC.SetInputMode(Mode);
	}
}

void UWowHands::TellGlass(const AWowPlayerController& PC, const AWowCharacter* Me)
{
	Wow::Touch::Now& Is = Fingers.Is;
	Is = {};
	Is.bOut = !Me || !Me->IsAlive();
	const AWowGameState* GS = PC.GetWorld()->GetGameState<AWowGameState>();
	Is.bLife = GS && GS->bWorld;
	if (Is.bOut)
	{
		return;
	}
	const Wow::Drop::Phase Phase = Me->DropPhase();
	Is.Drop = static_cast<int>(Phase);
	Is.bCanLeave = Phase == Wow::Drop::Phase::Plane || Phase == Wow::Drop::Phase::FreeFall;
	Is.bUse = !PC.PromptText().IsEmpty() || Around.Num() > 0;
	const UWowVitalsComponent* V = Me->GetVitals();
	if (const UWowWeaponComponent* W = Me->GetWeapon())
	{
		const FWowWeaponState& St = W->GetState();
		const bool bHurt = V && (V->GetHealth() < V->GetMaxHealth() - 0.5f || V->GetProgress().bBleeding || V->GetProgress().bLegWound || V->GetProgress().bArmWound);
		Is.bCanHeal = bHurt && St.Bandages + St.Kits > 0;
		Is.bCanBoost = St.Syringes + St.Pills > 0;
		Is.bSecondGun = St.Primary2 >= 0;
		Is.bScoped = W->IsScoped();
	}
	if (V && V->bNeedsEnabled)
	{
		Is.bEat = V->GetHunger() < 90.f && V->GetSupplies().Num() > 0;
		Is.bDrink = V->GetThirst() < 90.f && V->GetFlaskMl() > 0.f;
		Is.bGoggles = V->GetSupplies().ContainsByPredicate([](const FWowSupply& S) { return S.Item == FName("nvg") && S.Count > 0; });
	}
	Is.bOnEnemy = Seen.IsValid() && OnFor >= SteadyFor;
}

void UWowHands::LookAround(const AWowCharacter& Me)
{
	const double T = Me.GetWorld()->GetRealTimeSeconds();
	if (T - AroundAt < AroundEvery)
	{
		return;
	}
	AroundAt = T;
	Around.Reset();
	if (Me.HandsBusy())
	{
		return;
	}
	const FVector Feet = Me.GetActorLocation() - FVector(0.0, 0.0, Me.GetSimpleCollisionHalfHeight());
	TArray<TPair<double, AWowPickup*>> Here;
	for (TActorIterator<AWowPickup> It(Me.GetWorld()); It; ++It)
	{
		// (The server's own reach: UWowLootSubsystem.)
		const FVector At = It->GetActorLocation();
		if (FVector::Dist2D(Feet, At) < Wow::Loot::Reach * 100.0 && FMath::Abs(Feet.Z - At.Z) < 150.0)
		{
			Here.Emplace(FVector::DistSquared(Feet, At), *It);
		}
	}
	Here.Sort([](const TPair<double, AWowPickup*>& A, const TPair<double, AWowPickup*>& B) { return A.Key < B.Key; });
	for (int32 I = 0; I < Here.Num() && I < NearMost; ++I)
	{
		const FWowLootItem& It = Here[I].Value->GetItem();
		const int32 N = It.Kind == static_cast<int32>(Wow::Loot::Kind::Gun) ? It.Ammo + It.Reserve : It.Count;
		Around.Add({Here[I].Value, NameOf(*Here[I].Value), N > 1 ? FText::AsNumber(N) : FText::GetEmpty()});
	}
}

void UWowHands::TakeThing(int32 Index)
{
	const ULocalPlayer* Player = GetLocalPlayer();
	AWowPlayerController* PC = Player && Player->GetWorld() ? Cast<AWowPlayerController>(Player->GetPlayerController(Player->GetWorld())) : nullptr;
	if (PC && Around.IsValidIndex(Index) && Around[Index].Thing.IsValid())
	{
		PC->ServerTake(Around[Index].Thing.Get());
		Felt(Wow::Feel::What::Tap);
	}
}

FRotator UWowHands::FreeLookOf(const APlayerController* PC)
{
	const UWowHands* H = Of(PC);
	return H ? H->Aside : FRotator::ZeroRotator;
}

// ---------------------------------------------------------------- Whom the crosshair is near

void UWowHands::LookFor(const AWowPlayerController& PC, const AWowCharacter& Me, float DeltaTime)
{
	const AWowCharacter* Before = Seen.Get();
	const bool bWas = Before && OnFor > 0.0;
	Seen = nullptr;
	if (Now == EWowDevice::Keys || Me.HandsBusy())
	{
		OnFor = 0.0;
		return;
	}
	UWorld* World = Me.GetWorld();
	const UWowWeaponComponent* W = Me.GetWeapon();
	const Wow::WeaponData* Data = W ? W->HeldData() : nullptr;
	FVector Eye;
	FRotator View;
	PC.GetPlayerViewPoint(Eye, View);
	View = PC.GetControlRotation();
	const Wow::AimHelp::Numbers N = GetDefault<UWowAimHelpSettings>()->Numbers();
	const AWowPlayerState* Mine = Me.GetPlayerState<AWowPlayerState>();
	// The nearest to the crosshair by its angle, then whether the eye can see it.
	struct FOne
	{
		const AWowCharacter* Who;
		FVector At;
		FVector2D Off;
		double Metres;
		double Size;
	};
	TArray<FOne, TInlineAllocator<8>> Close;
	const FVector Ahead = View.Vector();
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		const AWowPlayerState* Theirs = It->GetPlayerState<AWowPlayerState>();
		if (*It == &Me || !It->IsAlive() || (Mine && Theirs && Mine->Team == Theirs->Team) || Wow::Drop::InAir(It->DropPhase()))
		{
			continue;
		}
		// The chest: a little over the middle of the body.
		const FVector At = It->GetActorLocation() + FVector(0.0, 0.0, It->GetSimpleCollisionHalfHeight() * 0.35);
		const FVector To = At - Eye;
		const double Far = To.Size() / 100.0;
		if (Far > N.Reach || Far < 0.5 || (To | Ahead) <= 0.0)
		{
			continue;
		}
		const FRotator Way = To.Rotation();
		const FVector2D Away(FRotator::NormalizeAxis(Way.Yaw - View.Yaw) * FMath::Cos(FMath::DegreesToRadians(Way.Pitch)), FRotator::NormalizeAxis(Way.Pitch - View.Pitch));
		if (Away.Size() < FMath::Max(Wow::AimHelp::Ring(Far, N) * 2.0, N.SnapDegrees))
		{
			Close.Add({*It, At, Away, Far, Away.Size()});
		}
	}
	Close.Sort([](const FOne& A, const FOne& B) { return A.Size < B.Size; });
	UWowSmokeSubsystem* Smoke = World->GetSubsystem<UWowSmokeSubsystem>();
	for (int32 I = 0; I < Close.Num() && I < 3; ++I)
	{
		const FOne& One = Close[I];
		// Through no wall and no smoke: the ray a bot's own eye would take.
		FCollisionQueryParams Params(FName("WowAimHelp"), false, &Me);
		Params.AddIgnoredActor(One.Who);
		if (World->LineTraceTestByObjectType(Eye, One.At, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params)
			|| (Smoke && Smoke->Blocks(Eye, One.At)))
		{
			continue;
		}
		Seen = One.Who;
		Off = One.Off;
		Metres = One.Metres;
		break;
	}
	// On them: the gun's own line passes through the body, near enough for it to matter.
	bool bOn = false;
	if (Seen.IsValid() && Data)
	{
		const FVector2D Recoil = W->RecoilDegrees();
		FRotator Bore = View;
		Bore.Pitch += Recoil.X;
		Bore.Yaw -= Recoil.Y;
		const double Half = Seen->GetSimpleCollisionHalfHeight();
		const FVector Middle = Seen->GetActorLocation();
		const double Range = FMath::Min(Data->Pellets > 1 ? Data->FalloffEnd : Data->MaxRange, N.Reach) * 100.0;
		FVector A, B;
		FMath::SegmentDistToSegmentSafe(Eye, Eye + Bore.Vector() * Range, Middle - FVector(0.0, 0.0, Half - 20.0), Middle + FVector(0.0, 0.0, Half - 15.0), A, B);
		bOn = FVector::Dist(A, B) < 26.0;
	}
	OnFor = bOn ? (bWas && Before == Seen.Get() ? OnFor : 0.0) + DeltaTime : 0.0;
}

// ---------------------------------------------------------------- What the hands feel

void UWowHands::Felt(Wow::Feel::What What, double Strength)
{
	const UWorld* World = GetLocalPlayer() ? GetLocalPlayer()->GetWorld() : nullptr;
	const Wow::Feel::Level L = static_cast<Wow::Feel::Level>(FMath::Clamp(UWowHandSettings::Get().Vibration, 0, 2));
	if (!World || Now == EWowDevice::Keys)
	{
		return;
	}
	const double T = World->GetRealTimeSeconds();
	if (!Knocks.Take(What, L, T))
	{
		return;
	}
	++Counts[static_cast<int32>(What)];
	Beats.Reset();
	for (const Wow::Feel::Pulse& P : Wow::Feel::Plan(What, L, Strength))
	{
		Beats.Add({T + P.At, P});
	}
}

void UWowHands::Blast(const UWorld* World, const FVector& Where)
{
	const APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
	UWowHands* H = Of(PC);
	const APawn* Me = PC ? PC->GetPawn() : nullptr;
	if (H && Me)
	{
		const double Far = FVector::Dist(Me->GetActorLocation(), Where) / 100.0;
		if (Far < BlastFelt)
		{
			H->Felt(Wow::Feel::What::Blast, FMath::Clamp(1.2 - Far / BlastFelt, 0.2, 1.0));
		}
	}
}

void UWowHands::Feel(AWowPlayerController& PC, const AWowCharacter* Me)
{
	const UWowWeaponComponent* W = Me ? Me->GetWeapon() : nullptr;
	const Wow::Loadout* L = W ? const_cast<UWowWeaponComponent*>(W)->GetLoadout() : nullptr;
	Wow::Feel::Trigger Fire, Aim;
	if (L && Me->IsAlive())
	{
		const Wow::WeaponSim& Held1 = L->Current();
		const std::string Hold = TCHAR_TO_UTF8(*W->HeldHold().ToString());
		if (bSeenShots && W->GetLocalShots() != SeenShots)
		{
			Felt(Wow::Feel::ShotOf(Hold, Held1.Data.RecoilUp), Wow::Feel::ShotStrength(Held1.Data.RecoilUp, false));
		}
		const uint32 Bits = Now == EWowDevice::Pad ? Buttons.Bits() : 0u;
		const bool bDry = Held1.Ammo == 0 && (Bits & Wow::Input::Fire) != 0;
		if (bDry && !bSeenDry)
		{
			Felt(Wow::Feel::What::Dry);
		}
		bSeenDry = bDry;
		const bool bReload = Held1.IsReloading();
		if (bReload && !bSeenReload)
		{
			Felt(Wow::Feel::What::MagOut);
		}
		else if ((!bReload && bSeenReload && Held1.Ammo > SeenAmmo) || (bReload && SeenAmmo >= 0 && Held1.Ammo > SeenAmmo))
		{
			Felt(Wow::Feel::What::MagIn);  // (a shell at a time, or the magazine seated)
		}
		bSeenReload = bReload;
		SeenAmmo = Held1.Ammo;
		SeenShots = W->GetLocalShots();
		bSeenShots = true;
		if (!Me->HandsBusy())
		{
			Fire = Wow::Feel::FireTrigger(Hold, Held1.Ammo > 0);
			Aim = Wow::Feel::AimTrigger(Hold);
		}
		if (const UWowVitalsComponent* V = Me->GetVitals())
		{
			if (SeenHealth >= 0.f && V->GetHealth() < SeenHealth - 0.9f)
			{
				Felt(Wow::Feel::What::Hurt, FMath::Clamp((SeenHealth - V->GetHealth()) / 40.0, 0.35, 1.0));
			}
			SeenHealth = V->GetHealth();
		}
		if (const UCharacterMovementComponent* M = Me->GetCharacterMovement())
		{
			if (M->IsFalling())
			{
				FallSpeed = static_cast<float>(FMath::Min(FallSpeed, M->Velocity.Z));
			}
			else
			{
				if (FallSpeed < -250.f)
				{
					Felt(Wow::Feel::What::Land, FMath::Clamp(FallSpeed / -900.0, 0.3, 1.0));
				}
				FallSpeed = 0.f;
			}
		}
	}
	if (Now != EWowDevice::Pad || !UWowHandSettings::Get().bTriggers)
	{
		Fire = Aim = {};
	}
	if (!(Fire == FireNow) || !(Aim == AimNow))
	{
		SetTriggers(PC, Fire, Aim);
	}
}

void UWowHands::Play(AWowPlayerController& PC)
{
	const double T = PC.GetWorld()->GetRealTimeSeconds();
	for (int32 I = 0; I < Beats.Num(); ++I)
	{
		if (Beats[I].At > T)
		{
			continue;
		}
		const Wow::Feel::Pulse P = Beats[I].Pulse;
		Beats.RemoveAt(I--);
		if (Now == EWowDevice::Pad)
		{
			// (A pad's motors need a moment to turn at all: never shorter than they can feel.)
			const float For = static_cast<float>(FMath::Max(P.For, 0.045));
			if (P.Deep > 0.0)
			{
				PC.PlayDynamicForceFeedback(static_cast<float>(P.Deep), For, true, false, false, false);
			}
			PC.PlayDynamicForceFeedback(static_cast<float>(P.Sharp), For, false, false, false, true);
		}
		else if (HasGlass())
		{
			FPlatformMisc::PrepareMobileHaptics(P.Sharp > 0.75 ? EMobileHapticsType::ImpactHeavy : P.Sharp > 0.4 ? EMobileHapticsType::ImpactMedium : EMobileHapticsType::ImpactLight);
			FPlatformMisc::TriggerMobileHaptics();
			FPlatformMisc::ReleaseMobileHaptics();
		}
	}
}

void UWowHands::SetTriggers(const APlayerController& PC, const Wow::Feel::Trigger& Fire, const Wow::Feel::Trigger& Aim)
{
	FireNow = Fire;
	AimNow = Aim;
	IInputInterface* In = FSlateApplication::IsInitialized() ? FSlateApplication::Get().GetInputInterface() : nullptr;
	const ULocalPlayer* Player = PC.GetLocalPlayer();
	if (!In || !Player)
	{
		return;
	}
	const int32 Pad = Player->GetControllerId();
	const auto Tell = [In, Pad](const Wow::Feel::Trigger& T, EInputDeviceTriggerMask Which) {
		if (T == Wow::Feel::Trigger{})
		{
			FInputDeviceTriggerResetProperty Off;
			Off.AffectedTriggers = Which;
			In->SetDeviceProperty(Pad, &Off);
			return;
		}
		// The engine passes these on as the platform wants them: nine places and eight strengths on the console
		// and the PC, shares of 255 on Apple's machines.
		constexpr int32 Place = PLATFORM_APPLE ? 28 : 1, Strong = PLATFORM_APPLE ? 31 : 1;
		FInputDeviceTriggerResistanceProperty R;
		R.AffectedTriggers = Which;
		R.StartPosition = T.Start * Place;
		R.StartStrengh = T.From * Strong;
		R.EndPosition = T.End * Place;
		R.EndStrengh = T.To * Strong;
		In->SetDeviceProperty(Pad, &R);
	};
	Tell(Fire, EInputDeviceTriggerMask::Right);
	Tell(Aim, EInputDeviceTriggerMask::Left);
}

// ---------------------------------------------------------------- The controller's part of it

void AWowPlayerController::PostProcessInput(const float DeltaTime, const bool bGamePaused)
{
	Super::PostProcessInput(DeltaTime, bGamePaused);
	UWowHands* Hands = IsLocalController() && !bGamePaused ? UWowHands::Of(this) : nullptr;
	if (Hands)
	{
		Hands->Step(*this, DeltaTime);
	}
}

void AWowPlayerController::ServerTake_Implementation(AWowPickup* Thing)
{
	AWowCharacter* Me = GetPawn<AWowCharacter>();
	UWowLootSubsystem* Loot = GetWorld()->GetSubsystem<UWowLootSubsystem>();
	const double T = GetWorld()->GetTimeSeconds();
	// (A few a second: as fast as fingers go. Reach, life and what fits are the pick-up's own to judge.)
	if (Thing && Me && Loot && !Me->HandsBusy() && T - TookAt >= 0.12)
	{
		TookAt = T;
		Loot->PickUp(Me, true, Thing);
	}
}
