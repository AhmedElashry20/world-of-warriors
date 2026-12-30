// The phone's glass and the gamepad, played in the open map by what they really send: fingers put on the
// screen, moved and lifted (several at once), sticks pushed and buttons pressed, all through the window's
// own events as the machine's would come. The soldier must walk, run, look, aim, fire, reload, change his
// weapon and throw by them; the aim's help must see an enemy and not one behind a wall or smoke; and a
// stick must turn the view as far at 30 frames a second as at the most. Tools/pads_test.sh runs it:
//   UnrealEditor WorldOfWarriors.uproject /Game/Maps/Test -game -ExecCmds="Automation RunTests WorldOfWarriors.Hands; Quit"

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Combat/WowSmokeSubsystem.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowGameState.h"
#include "Game/WowHandSettings.h"
#include "GameFramework/PlayerInput.h"
#include "GenericPlatform/InputDeviceRegistry.h"
#include "Player/WowCharacter.h"
#include "Player/WowHands.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowCombat.h"
#include "Survival/WowVitalsComponent.h"
#include "UI/WowGlass.h"
#include "UnrealClient.h"
#include "Widgets/SViewport.h"

// (All of it in one named place: the module's files are built joined together.)
namespace WowPadTest
{

namespace
{
	using Wow::Touch::Btn;

	// What a step may touch: the player, his gun, his hands.
	struct FHandScene
	{
		UWorld* World = nullptr;
		AWowPlayerController* PC = nullptr;
		AWowCharacter* Me = nullptr;
		UWowWeaponComponent* Gun = nullptr;
		UWowHands* Hands = nullptr;
	};

	struct FHandStep
	{
		const TCHAR* Name;
		double Seconds;                              // how long it lasts
		TFunction<void(FHandScene&)> Begin;
		TFunction<void(FHandScene&, double)> During;     // every frame, with the step's share gone by (0..1)
		TFunction<void(FHandScene&, FAutomationTestBase&)> End;
	};

	UWorld* HandsWorld()
	{
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			if ((Context.WorldType == EWorldType::Game || Context.WorldType == EWorldType::PIE) && Context.World())
			{
				return Context.World();
			}
		}
		return nullptr;
	}

	// ---- Fingers ---- (the glass's units: 720 from top to bottom)
	class FFingers
	{
	public:
		void Down(int32 Id, FVector2f At)
		{
			Last.Add(Id, Screen(At));
			FSlateApplication& App = FSlateApplication::Get();
			App.ProcessTouchStartedEvent(nullptr, Event(Id, Last[Id], Last[Id]));
		}
		void Move(int32 Id, FVector2f At)
		{
			const FVector2D To = Screen(At);
			FSlateApplication::Get().ProcessTouchMovedEvent(Event(Id, To, Last.FindRef(Id)));
			Last.Add(Id, To);
		}
		void Up(int32 Id)
		{
			FSlateApplication::Get().ProcessTouchEndedEvent(Event(Id, Last.FindRef(Id), Last.FindRef(Id)));
			Last.Remove(Id);
		}
		void Tap(int32 Id, FVector2f At)
		{
			Down(Id, At);
			Up(Id);
		}

	private:
		static FPointerEvent Event(int32 Id, FVector2D At, FVector2D Before)
		{
			return FPointerEvent(0, static_cast<uint32>(Id), At, Before, 1.f, true);
		}
		static FVector2D Screen(FVector2f At)
		{
			const FGeometry& Geo = GEngine->GameViewport->GetGameViewportWidget()->GetTickSpaceGeometry();
			const WowGlass::FFrame F = WowGlass::FrameOf(Geo);
			return FVector2D(Geo.LocalToAbsolute(F.From + At * F.Unit));
		}
		TMap<int32, FVector2D> Last;
	};
	FFingers Finger;

	FVector2f On(const FHandScene& S, Btn B)
	{
		const Wow::Touch::Vec V = S.Hands->Glass().Where(B);
		return FVector2f(static_cast<float>(V.X), static_cast<float>(V.Y));
	}
	FVector2f Stick(const FHandScene& S, float Up = 0.f)
	{
		return FVector2f(static_cast<float>(S.Hands->Glass().Width() * Wow::Touch::StickX), 720.f * static_cast<float>(Wow::Touch::StickY) - Up);
	}
	// Bare glass, where only the view is turned.
	FVector2f Open(const FHandScene& S, float X = 0.f, float Y = 0.f)
	{
		return FVector2f(static_cast<float>(S.Hands->Glass().Width()) * 0.62f + X, 250.f + Y);
	}

	// ---- The gamepad ----
	const TCHAR* PadName = TEXT("Xbox Wireless Controller");
	// The engine's list says the pad in the hands is this one.
	void Plug(FInputDeviceId Id)
	{
		FInputDeviceDescriptor D;
		D.HardwareDeviceHandle = Id;
		D.InputDeviceName = FName("GameController");
		D.HardwareDeviceIdentifier = FName(PadName);
		FInputDeviceRegistry::SetSimulatedDescriptor(Id, D);
	}
	void PadButton(const FKey& K, bool bDown)
	{
		const FKeyEvent E(K, FModifierKeysState(), 0, false, 0, 0);
		Plug(E.GetInputDeviceId());
		bDown ? FSlateApplication::Get().ProcessKeyDownEvent(E) : FSlateApplication::Get().ProcessKeyUpEvent(E);
	}
	void PadAxis(const FKey& K, float Value)
	{
		const FAnalogInputEvent E(K, FModifierKeysState(), 0, false, 0, 0, Value);
		Plug(E.GetInputDeviceId());
		FSlateApplication::Get().ProcessAnalogInputEvent(E);
	}

	// Remembered from one step to the next.
	FVector From;
	double Walked = 0.0;
	double Yaw0 = 0.0, Pitch0 = 0.0, Turned = 0.0, TurnedFor = 0.0;
	int32 Ammo = 0;
	int32 Thrown = 0;
	TWeakObjectPtr<AWowCharacter> Foe;
	TWeakObjectPtr<AActor> Wall;

	double Yaw(const FHandScene& S) { return S.PC->GetControlRotation().Yaw; }
	double Pitch(const FHandScene& S) { return FRotator::NormalizeAxis(S.PC->GetControlRotation().Pitch); }
	double Ahead(const FHandScene& S) { return FVector::DotProduct(S.Me->GetActorLocation() - From, FRotator(0.0, Yaw(S), 0.0).Vector()); }

	int32 TeamOf(const AWowCharacter* C)
	{
		const AWowPlayerState* PS = C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
		return PS ? PS->Team : -1;
	}

	// An enemy stood still, so many metres ahead and so many degrees to the right of the crosshair.
	void PlaceFoe(FHandScene& S, double Metres, double Degrees)
	{
		for (TActorIterator<AWowCharacter> It(S.World); It && !Foe.IsValid(); ++It)
		{
			if (It->IsAlive() && TeamOf(*It) != TeamOf(S.Me))
			{
				Foe = *It;
			}
		}
		if (Foe.IsValid())
		{
			const FVector Way = FRotator(0.0, Yaw(S) + Degrees, 0.0).Vector();
			Foe->TeleportTo(S.Me->GetActorLocation() + Way * Metres * 100.0, FRotator(0.0, Yaw(S) + 180.0, 0.0), false, true);
		}
		S.PC->SetControlRotation(FRotator(0.0, Yaw(S), 0.0));
	}

	void Shoot(const TCHAR* Name) { FScreenshotRequest::RequestScreenshot(Name, true, false); }
}

// Plays the steps one after another; true when finished.
class FWowPadCommand : public IAutomationLatentCommand
{
public:
	FWowPadCommand(FAutomationTestBase* InTest, TArray<FHandStep>&& InSteps) : Test(InTest), Steps(MoveTemp(InSteps)) {}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Now : Began;
		if (Now - Began > 240.0)
		{
			Test->AddError(FString::Printf(TEXT("Timed out at step %s"), Steps.IsValidIndex(At) ? Steps[At].Name : TEXT("-")));
			return Finish();
		}
		FHandScene S;
		S.World = HandsWorld();
		S.PC = S.World ? Cast<AWowPlayerController>(S.World->GetFirstPlayerController()) : nullptr;
		S.Me = S.PC ? S.PC->GetPawn<AWowCharacter>() : nullptr;
		S.Gun = S.Me ? S.Me->GetWeapon() : nullptr;
		S.Hands = UWowHands::Of(S.PC);
		if (!S.Me || !S.Gun || !S.Hands || !S.Me->IsAlive())
		{
			Alone = 0;
			return false;  // still coming in
		}
		// The bots stand still: what happens here is by the hands alone.
		for (TActorIterator<AWowBotController> It(S.World); It; ++It)
		{
			It->SetActorTickEnabled(false);
			if (AWowCharacter* Body = It->GetPawn<AWowCharacter>())
			{
				Body->ApplyInput(FWowInputFrame(), 0.f);
			}
		}
		S.Me->GetVitals()->HealTo(100.f);
		if (++Alone < 90)
		{
			return false;
		}
		if (At < 0)
		{
			// (Until the count at the start is over nobody moves.)
			if (const AWowGameState* State = S.World->GetGameState<AWowGameState>(); !State || State->bHeld)
			{
				return false;
			}
			FaceTheOpen(S);
			FSlateApplication::Get().SetAllUserFocusToGameViewport();
			return Next(S);
		}
		const double Share = FMath::Clamp((S.World->GetTimeSeconds() - StepAt) / FMath::Max(Steps[At].Seconds, 0.001), 0.0, 1.0);
		// (Not in the frame it ends in: what is let go there would be added to what is still pushed.)
		if (Steps[At].During && Share < 1.0)
		{
			Steps[At].During(S, Share);
		}
		if (Share < 1.0 || FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		if (const UPlayerInput* In = S.PC->PlayerInput)
		{
			const FWowWeaponState& St = S.Gun->GetState();
			UE_LOG(LogTemp, Display, TEXT("Hands: after '%s': hand %d, left %.2f %.2f, right %.2f, triggers %.2f %.2f, stance %d, slot %d (second %d, reloading %d, %d rounds)"), Steps[At].Name, static_cast<int32>(S.Hands->Device()),
				In->GetRawKeyValue(EKeys::Gamepad_LeftX), In->GetRawKeyValue(EKeys::Gamepad_LeftY), In->GetRawKeyValue(EKeys::Gamepad_RightX), In->GetRawKeyValue(EKeys::Gamepad_LeftTriggerAxis),
				In->GetRawKeyValue(EKeys::Gamepad_RightTriggerAxis), S.Me->Stance(), St.Slot, St.Primary2, St.bReloading, St.Ammo);
		}
		if (Steps[At].End)
		{
			Steps[At].End(S, *Test);
		}
		return Next(S);
	}

private:
	// Turned the way that is open furthest: he starts wherever the match put him, before a wall too.
	static void FaceTheOpen(FHandScene& S)
	{
		FCollisionQueryParams Not(NAME_None, false, S.Me);
		double Best = 0.0, Yaw = S.PC->GetControlRotation().Yaw;
		const FVector Eye = S.Me->GetPawnViewLocation();
		for (double Way = 0.0; Way < 360.0; Way += 10.0)
		{
			const FVector Ahead = FRotator(0.0, Way, 0.0).Vector(), Side = FVector::CrossProduct(FVector::UpVector, Ahead);
			// (As wide as a man, and at his knees and his eyes: he is to walk there.)
			double Far = 6000.0;
			for (const FVector& Off : {FVector::ZeroVector, Side * 40.0, Side * -40.0, FVector(0.0, 0.0, -110.0)})
			{
				FHitResult Hit;
				if (S.World->LineTraceSingleByChannel(Hit, Eye + Off, Eye + Off + Ahead * 6000.0, ECC_Visibility, Not))
				{
					Far = FMath::Min<double>(Far, Hit.Distance);
				}
			}
			if (Far > Best)
			{
				Best = Far;
				Yaw = Way;
			}
		}
		S.PC->SetControlRotation(FRotator(0.0, Yaw, 0.0));
		UE_LOG(LogTemp, Display, TEXT("Hands: at %s, open for %.0f cm at %.0f degrees"), *Eye.ToCompactString(), Best, Yaw);
	}
	bool Next(FHandScene& S)
	{
		if (++At >= Steps.Num())
		{
			return Finish();
		}
		StepAt = S.World->GetTimeSeconds();
		if (Steps[At].Begin)
		{
			Steps[At].Begin(S);
		}
		return false;
	}
	bool Finish()
	{
		// (What a test changed of the settings was never written down: put back.)
		UWowHandSettings::Get().ReloadConfig();
		UWowHandSettings::Get().Changed(false);
		Foe = nullptr;
		return true;
	}

	FAutomationTestBase* Test;
	TArray<FHandStep> Steps;
	int32 At = -1;
	int32 Alone = 0;
	double Began = -1.0;
	double StepAt = 0.0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowGlassTest, "WorldOfWarriors.Pads.Glass", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowGlassTest::RunTest(const FString&)
{
	TArray<FHandStep> Steps;
	Steps.Add({TEXT("the first touch"), 0.4, [](FHandScene& S) { Finger.Tap(1, Open(S)); }, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("A touch brings the buttons"), S.Hands->OnGlass());
		Shoot(TEXT("Hands_Glass"));
	}});
	Steps.Add({TEXT("walk"), 1.0, [](FHandScene& S) {
		From = S.Me->GetActorLocation();
		Finger.Down(1, Stick(S));
		Finger.Move(1, Stick(S, 92.f));
	}, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		Walked = Ahead(S);
		T.TestTrue(FString::Printf(TEXT("The stick walks forward (%.0f cm in a second)"), Walked), Walked > 100.0);
	}});
	Steps.Add({TEXT("run"), 1.0, [](FHandScene& S) {
		From = S.Me->GetActorLocation();
		Finger.Move(1, Stick(S, 150.f));
		Shoot(TEXT("Hands_Run"));
	}, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		const double Ran = FVector::Dist2D(S.Me->GetActorLocation(), From);
		T.TestTrue(FString::Printf(TEXT("Pushed past its ring it runs (%.0f cm against %.0f)"), Ran, Walked), Ran > Walked * 1.1);
		Yaw0 = Yaw(S);
	}});
	Steps.Add({TEXT("look"), 0.4, [](FHandScene& S) { Finger.Down(2, Open(S)); }, [](FHandScene& S, double K) { Finger.Move(2, Open(S, 160.f * static_cast<float>(K))); },
		[](FHandScene& S, FAutomationTestBase& T) {
			Turned = FRotator::NormalizeAxis(Yaw(S) - Yaw0);
			T.TestTrue(FString::Printf(TEXT("A second finger turns the view to the right while the first runs (%.1f degrees)"), Turned), Turned > 10.0 && S.Hands->Glass().IsRunning());
			Finger.Up(2);
			Finger.Move(1, Stick(S, 260.f));
		}});
	Steps.Add({TEXT("the lock"), 0.6, [](FHandScene& S) {
		Finger.Up(1);
		From = S.Me->GetActorLocation();
	}, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("Let go over the lock he runs on by himself"), S.Hands->Glass().IsLocked() && FVector::Dist2D(S.Me->GetActorLocation(), From) > 100.0);
		Finger.Tap(1, Stick(S));
		T.TestFalse(TEXT("and stops when the stick is touched"), S.Hands->Glass().IsLocked());
	}});
	Steps.Add({TEXT("aim"), 0.8, [](FHandScene& S) { Finger.Tap(3, On(S, Btn::Aim)); }, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(FString::Printf(TEXT("A tap brings the sights up (%.2f)"), S.Gun->AdsAmount()), S.Gun->AdsAmount() > 0.95f);
		Shoot(TEXT("Hands_Aim"));
	}});
	Steps.Add({TEXT("fire"), 0.6, [](FHandScene& S) {
		Ammo = S.Gun->GetState().Ammo;
		Pitch0 = Pitch(S);
		Finger.Down(4, On(S, Btn::Fire));
	}, [](FHandScene& S, double K) { Finger.Move(4, On(S, Btn::Fire) + FVector2f(0.f, 40.f * static_cast<float>(K))); }, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(FString::Printf(TEXT("The fire button fires (%d rounds, then %d)"), Ammo, S.Gun->GetState().Ammo), S.Gun->GetState().Ammo < Ammo - 2);
		T.TestTrue(FString::Printf(TEXT("and the same thumb holds the recoil down (%.1f degrees)"), Pitch(S) - Pitch0), Pitch(S) < Pitch0 - 2.0);
		Finger.Up(4);
		Finger.Tap(3, On(S, Btn::Aim));
	}});
	Steps.Add({TEXT("reload"), 0.3, [](FHandScene& S) { Finger.Tap(3, On(S, Btn::Reload)); }, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("Reload reloads"), S.Gun->GetState().bReloading);
	}});
	Steps.Add({TEXT("the reload done"), 4.2, nullptr, nullptr, nullptr});
	Steps.Add({TEXT("the pistol"), 1.0, [](FHandScene& S) { Finger.Tap(3, On(S, Btn::Swap)); }, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestEqual(TEXT("Swap takes the pistol out"), S.Gun->GetState().Slot, 1);
		Shoot(TEXT("Hands_Pistol"));
		Finger.Tap(3, On(S, Btn::Swap));
	}});
	Steps.Add({TEXT("the rifle again"), 1.0, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestEqual(TEXT("and the long gun again"), S.Gun->GetState().Slot, 0);
		Finger.Tap(3, On(S, Btn::Crouch));
	}});
	Steps.Add({TEXT("crouch"), 0.4, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestEqual(TEXT("Crouched"), S.Me->Stance(), 1);
		Finger.Tap(3, On(S, Btn::Prone));
	}});
	Steps.Add({TEXT("prone"), 0.5, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestEqual(TEXT("Lying"), S.Me->Stance(), 2);
		Finger.Tap(3, On(S, Btn::Prone));
	}});
	Steps.Add({TEXT("four fingers"), 0.7, [](FHandScene& S) {
		Ammo = S.Gun->GetState().Ammo;
		From = S.Me->GetActorLocation();
		Yaw0 = Yaw(S);
		Finger.Down(1, Stick(S));
		Finger.Move(1, Stick(S, 92.f));
		Finger.Down(2, Open(S));
		Finger.Down(3, On(S, Btn::FireLeft));
		Finger.Down(4, On(S, Btn::Aim));
	}, [](FHandScene& S, double K) { Finger.Move(2, Open(S, -120.f * static_cast<float>(K))); }, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestEqual(TEXT("Four fingers at once"), S.Hands->Glass().Fingers(), 4);
		T.TestTrue(TEXT("walk, turn, fire and aim together"), FVector::Dist2D(S.Me->GetActorLocation(), From) > 40.0 && FRotator::NormalizeAxis(Yaw(S) - Yaw0) < -4.0
			&& S.Gun->GetState().Ammo < Ammo && S.Gun->AdsAmount() > 0.9f);
		for (int32 I = 1; I <= 4; ++I)
		{
			Finger.Up(I);
		}
		Finger.Tap(4, On(S, Btn::Aim));
	}});
	Steps.Add({TEXT("a grenade"), 0.5, [](FHandScene& S) {
		Thrown = S.Gun->GrenadesLeft();
		Finger.Tap(3, On(S, Btn::Grenade));
	}, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("A grenade in hand"), S.Hands->Glass().GrenadeReady());
		Finger.Down(3, On(S, Btn::Fire));
	}});
	Steps.Add({TEXT("cooked"), 0.6, nullptr, nullptr, [](FHandScene&, FAutomationTestBase&) { Finger.Up(3); }});
	Steps.Add({TEXT("thrown"), 4.5, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(FString::Printf(TEXT("and thrown as the finger lifts (%d, then %d)"), Thrown, S.Gun->GrenadesLeft()), S.Gun->GrenadesLeft() == Thrown - 1);
	}});
	// ---- The aim's help ----
	Steps.Add({TEXT("an enemy near the crosshair"), 0.4, [](FHandScene& S) { PlaceFoe(S, 14.0, 3.0); }, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(FString::Printf(TEXT("An enemy in sight near the crosshair is seen (%.1f degrees off)"), S.Hands->TargetOff()), Foe.IsValid() && S.Hands->Target() == Foe.Get());
		Yaw0 = Yaw(S);
		Finger.Tap(3, On(S, Btn::Aim));
	}});
	Steps.Add({TEXT("the pull"), 0.4, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		const double By = FRotator::NormalizeAxis(Yaw(S) - Yaw0);
		T.TestTrue(FString::Printf(TEXT("The sights coming up are drawn part of the way to him (%.2f of 3 degrees)"), By), By > 0.8 && By < 2.6);
		Shoot(TEXT("Hands_Help"));
	}});
	Steps.Add({TEXT("smoke between"), 4.0, [](FHandScene& S) {
		const FVector Mid = (S.Me->GetActorLocation() + Foe->GetActorLocation()) * 0.5;
		S.World->GetSubsystem<UWowSmokeSubsystem>()->AddCloud(Mid);
	}, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("Behind smoke he is not"), S.Hands->Target() == nullptr);
		PlaceFoe(S, 9.0, 70.0);
		S.PC->SetControlRotation(FRotator(0.0, Yaw(S) + 68.0, 0.0));
	}});
	Steps.Add({TEXT("beside the smoke"), 0.3, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("Beside it he is again"), S.Hands->Target() == Foe.Get());
		AStaticMeshActor* W = S.World->SpawnActorDeferred<AStaticMeshActor>(AStaticMeshActor::StaticClass(),
			FTransform((Foe->GetActorLocation() - S.Me->GetActorLocation()).Rotation(), (S.Me->GetActorLocation() + Foe->GetActorLocation()) * 0.5, FVector(0.3, 4.0, 5.0)));
		W->SetMobility(EComponentMobility::Movable);
		W->GetStaticMeshComponent()->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube")));
		W->GetStaticMeshComponent()->SetCollisionProfileName(TEXT("BlockAll"));
		W->GetStaticMeshComponent()->SetCollisionObjectType(ECC_WorldStatic);
		W->FinishSpawning(FTransform::Identity, true);
		Wall = W;
	}});
	Steps.Add({TEXT("a wall between"), 0.3, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("Behind a wall he is not"), S.Hands->Target() == nullptr);
		if (Wall.IsValid())
		{
			Wall->Destroy();
		}
		UWowHandSettings::Get().TouchFire = 1;
		UWowHandSettings::Get().Changed(false);
		S.PC->SetControlRotation((Foe->GetActorLocation() - S.Me->EyeLocation()).Rotation());
		Ammo = S.Gun->GetState().Ammo;
	}});
	Steps.Add({TEXT("fire by itself"), 0.6, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(FString::Printf(TEXT("With automatic fire on, the weapon fires while the crosshair is on him (%d, then %d)"), Ammo, S.Gun->GetState().Ammo), S.Gun->GetState().Ammo < Ammo);
		UWowHandSettings::Get().TouchFire = 0;
		UWowHandSettings::Get().Changed(false);
		Finger.Tap(3, On(S, Btn::Aim));
	}});
	// ---- Left-handed, and another hand taking over ----
	Steps.Add({TEXT("left-handed"), 0.4, [](FHandScene& S) {
		UWowHandSettings::Get().bLeftHanded = true;
		UWowHandSettings::Get().bMoreButtons = true;
		UWowHandSettings::Get().Changed(false);
		Shoot(TEXT("Hands_LeftHanded"));
	}, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("Left-handed, the fire button is on the left"), On(S, Btn::Fire).X < S.Hands->Glass().Width() * 0.3);
		FSlateApplication::Get().ProcessKeyDownEvent(FKeyEvent(EKeys::W, FModifierKeysState(), 0, false, 0, 0));
		FSlateApplication::Get().ProcessKeyUpEvent(FKeyEvent(EKeys::W, FModifierKeysState(), 0, false, 0, 0));
		T.TestTrue(TEXT("A key pressed puts the buttons away at once"), S.Hands->Device() == EWowDevice::Keys);
	}});
	ADD_LATENT_AUTOMATION_COMMAND(FWowPadCommand(this, MoveTemp(Steps)));
	return true;
}

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowGamepadTest, "WorldOfWarriors.Pads.Pad", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowGamepadTest::RunTest(const FString&)
{
	// How far half a push turns in a second and a half, at one frame rate and another.
	const auto TurnAt = [](const TCHAR* Limit, const TCHAR* Name) {
		return FHandStep{Name, 1.5, [Limit](FHandScene& S) {
			GEngine->Exec(S.World, Limit);
			S.PC->SetControlRotation(FRotator(0.0, Yaw(S), 0.0));
			Turned = TurnedFor = 0.0;
			Yaw0 = Yaw(S);
			PadAxis(EKeys::Gamepad_RightX, 0.6f);
		}, [](FHandScene& S, double) {
			PadAxis(EKeys::Gamepad_RightX, 0.6f);
			Turned += FRotator::NormalizeAxis(Yaw(S) - Yaw0);
			Yaw0 = Yaw(S);
			// (A frame longer than a tenth of a second turns for a tenth: a hitch is not to throw him round.)
			TurnedFor += FMath::Min(S.World->GetDeltaSeconds(), 0.1f);
		}, nullptr};
	};
	TArray<FHandStep> Steps;
	Steps.Add({TEXT("walk"), 1.0, [](FHandScene& S) {
		From = S.Me->GetActorLocation();
		PadAxis(EKeys::Gamepad_LeftY, 1.f);
	}, [](FHandScene&, double) { PadAxis(EKeys::Gamepad_LeftY, 1.f); }, [](FHandScene& S, FAutomationTestBase& T) {
		Walked = Ahead(S);
		T.TestTrue(FString::Printf(TEXT("The left stick walks forward (%.0f cm in a second)"), Walked), Walked > 100.0);
		T.TestTrue(FString::Printf(TEXT("The prompts are the gamepad's, with letters (hand %d, pictures %d, own %d)"), static_cast<int32>(S.Hands->Device()), static_cast<int32>(S.Hands->PadKind()), UWowHandSettings::Get().PadPictures), S.Hands->OnPad() && S.Hands->PadKind() == Wow::Pads::Kind::Letters);
		From = S.Me->GetActorLocation();
		PadButton(EKeys::Gamepad_LeftThumbstick, true);
		PadButton(EKeys::Gamepad_LeftThumbstick, false);
	}});
	Steps.Add({TEXT("run"), 1.0, nullptr, [](FHandScene&, double) { PadAxis(EKeys::Gamepad_LeftY, 1.f); }, [](FHandScene& S, FAutomationTestBase& T) {
		const double Ran = FVector::Dist2D(S.Me->GetActorLocation(), From);
		T.TestTrue(FString::Printf(TEXT("The stick clicked once runs (%.0f cm against %.0f)"), Ran, Walked), Ran > Walked * 1.1);
		PadAxis(EKeys::Gamepad_LeftY, 0.f);
	}});
	FHandStep Slow = TurnAt(TEXT("t.MaxFPS 30"), TEXT("turn at 30 frames"));
	Slow.End = [](FHandScene& S, FAutomationTestBase&) {
		PadAxis(EKeys::Gamepad_RightX, 0.f);
		Walked = Turned / FMath::Max(TurnedFor, 0.01);
		(void)S;
	};
	// (The engine needs a moment to settle on another frame rate.)
	const auto Settle = [](const TCHAR* Limit) { return FHandStep{TEXT("another frame rate"), 2.0, [Limit](FHandScene& S) { GEngine->Exec(S.World, Limit); }, nullptr, nullptr}; };
	Steps.Add(Settle(TEXT("t.MaxFPS 30")));
	Steps.Add(MoveTemp(Slow));
	FHandStep Fast = TurnAt(TEXT("t.MaxFPS 0"), TEXT("turn at the most"));
	Fast.End = [](FHandScene&, FAutomationTestBase& T) {
		PadAxis(EKeys::Gamepad_RightX, 0.f);
		const double Most = Turned / FMath::Max(TurnedFor, 0.01);
		T.TestTrue(FString::Printf(TEXT("A stick turns as fast at 30 frames as at the most (%.1f and %.1f degrees a second)"), Walked, Most), FMath::Abs(Walked - Most) < 0.08 * Most && Most > 40.0);
	};
	Steps.Add(Settle(TEXT("t.MaxFPS 0")));
	Steps.Add(MoveTemp(Fast));
	Steps.Add({TEXT("aim"), 0.8, [](FHandScene& S) {
		S.PC->SetControlRotation(FRotator(0.0, Yaw(S), 0.0));
		PadAxis(EKeys::Gamepad_LeftTriggerAxis, 0.9f);
	}, [](FHandScene&, double) { PadAxis(EKeys::Gamepad_LeftTriggerAxis, 0.9f); }, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("The left trigger aims"), S.Gun->AdsAmount() > 0.95f);
		Ammo = S.Gun->GetState().Ammo;
	}});
	Steps.Add({TEXT("fire"), 0.5, nullptr, [](FHandScene&, double) {
		PadAxis(EKeys::Gamepad_LeftTriggerAxis, 0.9f);
		PadAxis(EKeys::Gamepad_RightTriggerAxis, 0.9f);
	}, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(FString::Printf(TEXT("The right one fires (%d rounds, then %d)"), Ammo, S.Gun->GetState().Ammo), S.Gun->GetState().Ammo < Ammo - 2);
		T.TestTrue(FString::Printf(TEXT("and each shot is felt (%d)"), S.Hands->FeltCount(Wow::Feel::What::ShotRifle)), S.Hands->FeltCount(Wow::Feel::What::ShotRifle) > 2);
		PadAxis(EKeys::Gamepad_LeftTriggerAxis, 0.f);
		PadAxis(EKeys::Gamepad_RightTriggerAxis, 0.f);
		PadButton(EKeys::Gamepad_FaceButton_Left, true);
	}});
	Steps.Add({TEXT("reload, tapped"), 0.1, nullptr, nullptr, [](FHandScene&, FAutomationTestBase&) { PadButton(EKeys::Gamepad_FaceButton_Left, false); }});
	Steps.Add({TEXT("reloading"), 4.2, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("The left button tapped reloads, and the magazine is felt going in"), S.Gun->GetState().Ammo >= Ammo && S.Hands->FeltCount(Wow::Feel::What::MagIn) > 0);
		PadButton(EKeys::Gamepad_FaceButton_Top, true);
	}});
	Steps.Add({TEXT("the pistol"), 0.1, nullptr, nullptr, [](FHandScene&, FAutomationTestBase&) { PadButton(EKeys::Gamepad_FaceButton_Top, false); }});
	Steps.Add({TEXT("the pistol out"), 1.0, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestEqual(TEXT("The upper button takes the pistol out"), S.Gun->GetState().Slot, 1);
		PadButton(EKeys::Gamepad_FaceButton_Top, true);
	}});
	Steps.Add({TEXT("the rifle"), 0.1, nullptr, nullptr, [](FHandScene&, FAutomationTestBase&) {
		PadButton(EKeys::Gamepad_FaceButton_Top, false);
		PadButton(EKeys::Gamepad_FaceButton_Right, true);
	}});
	Steps.Add({TEXT("down, held"), 1.4, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestEqual(TEXT("The right button held lies down"), S.Me->Stance(), 2);
		PadButton(EKeys::Gamepad_FaceButton_Right, false);
		PadButton(EKeys::Gamepad_FaceButton_Bottom, true);
	}});
	Steps.Add({TEXT("up"), 0.6, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestEqual(TEXT("and the lower one gets up"), S.Me->Stance(), 0);
		PadButton(EKeys::Gamepad_FaceButton_Bottom, false);
		T.TestEqual(TEXT("The prompts name the layout's own buttons"), UWowHands::PadKeyFor(FName("Button64")).GetFName(), EKeys::Gamepad_FaceButton_Left.GetFName());
		UWowHandSettings::Get().PadLayout = 1;
		UWowHandSettings::Get().Changed(false);
		T.TestEqual(TEXT("and follow it when another is chosen"), UWowHands::PadKeyFor(FName("Button131072")).GetFName(), EKeys::Gamepad_FaceButton_Right.GetFName());
		UWowHandSettings::Get().PadLayout = 0;
		UWowHandSettings::Get().Changed(false);
		PadName = TEXT("PS5 Wireless Controller");
		PadButton(EKeys::Gamepad_DPad_Left, true);
		PadButton(EKeys::Gamepad_DPad_Left, false);
		T.TestTrue(FString::Printf(TEXT("Another gamepad picked up: its own pictures at once (%d)"), static_cast<int32>(S.Hands->PadKind())), S.Hands->PadKind() == Wow::Pads::Kind::Shapes);
		PadName = TEXT("Xbox Wireless Controller");
	}});
	// ---- The help is the pad's too, and never the mouse's ----
	Steps.Add({TEXT("an enemy"), 0.8, [](FHandScene& S) { PlaceFoe(S, 14.0, 2.5); }, [](FHandScene&, double) { PadAxis(EKeys::Gamepad_LeftX, 0.0f); }, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(TEXT("The gamepad's aim sees an enemy near the crosshair"), Foe.IsValid() && S.Hands->Target() == Foe.Get());
		FSlateApplication::Get().ProcessKeyDownEvent(FKeyEvent(EKeys::W, FModifierKeysState(), 0, false, 0, 0));
		FSlateApplication::Get().ProcessKeyUpEvent(FKeyEvent(EKeys::W, FModifierKeysState(), 0, false, 0, 0));
	}});
	Steps.Add({TEXT("the keyboard"), 0.3, nullptr, nullptr, [](FHandScene& S, FAutomationTestBase& T) {
		T.TestTrue(FString::Printf(TEXT("With a keyboard and a mouse in the hands there is no help at all (hand %d, somebody %d)"), static_cast<int32>(S.Hands->Device()), S.Hands->Target() != nullptr), S.Hands->Device() == EWowDevice::Keys && S.Hands->Target() == nullptr);
	}});
	ADD_LATENT_AUTOMATION_COMMAND(FWowPadCommand(this, MoveTemp(Steps)));
	return true;
}

}  // namespace WowPadTest

#endif
