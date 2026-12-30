// The HUD in a match, state by state: the crosshair at the hip and aimed, a scope, a kill, a hurt and where
// it came from, reloading, a grenade near, the score table, the map, the sheet, the pause menu, falling, the
// match's end. The state is brought about, checked in the game's own words, and pictured.
// Tools/hud_test.sh runs it:
//   -WowHud=hip,aim   only the states named
// The pictures are Saved/Screenshots/*/Hud_<state>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Combat/WowThrowable.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowGameState.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "ShaderCompiler.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"

class FWowHudCommand : public IAutomationLatentCommand
{
public:
	explicit FWowHudCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Only;
		FParse::Value(FCommandLine::Get(), TEXT("WowHud="), Only, false);
		TArray<FString> Names;
		Only.ParseIntoArray(Names, TEXT(","));
		for (const TCHAR* Name : {TEXT("start"), TEXT("hip"), TEXT("feed"), TEXT("aim"), TEXT("kill"), TEXT("scope"), TEXT("hurt"), TEXT("wounded"), TEXT("reload"), TEXT("grenade"), TEXT("goal"),
				 TEXT("board"), TEXT("map"), TEXT("sheet"), TEXT("pause"), TEXT("dead"), TEXT("results")})
		{
			if (Names.IsEmpty() || Names.Contains(Name))
			{
				All.Add(Name);
			}
		}
	}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Now : Began;
		if (Now - Began > 420.0)
		{
			Test->AddError(FString::Printf(TEXT("Timed out at %s"), Index < All.Num() ? *All[Index] : TEXT("the end")));
			return true;
		}
		if (FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		if (Index >= All.Num())
		{
			return true;
		}
		World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		PC = World ? Cast<AWowPlayerController>(World->GetFirstPlayerController()) : nullptr;
		Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		if (!PC || !GS || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			ReadyAt = Now;
			return false;
		}
		const FString& Name = All[Index];
		if (Since < 0.0)
		{
			// The start is pictured as it comes; everything else once the match is on and the player stands.
			if (Now - ReadyAt < 1.5 || (Name != TEXT("start") && (GS->Phase != EWowMatchPhase::Playing || !Me || !Me->IsAlive() || Now - ReadyAt < 9.0)))
			{
				return false;
			}
			// (The keys come up a frame before the next go down: pressed and let go in one frame, a key
			// counts as never pressed.)
			if (Me && !bRested)
			{
				Rest();
				bRested = true;
				return false;
			}
			bRested = false;
			Since = Now;
			bPictured = false;
			Begin(Name);
			return false;
		}
		if (Name != TEXT("dead") && Name != TEXT("results") && Name != TEXT("hurt") && Name != TEXT("wounded") && Me && Me->IsAlive())
		{
			Me->GetVitals()->HealTo(100.f);  // (the bots go on fighting)
		}
		if (!bPictured)
		{
			if (Name == TEXT("results") && GS->Phase != EWowMatchPhase::Results)
			{
				Win();
				Since = Now;
				return false;
			}
			During(Name, Now - Since);
			if (Now - Since >= Wait(Name))
			{
				Check(Name);
				bPictured = true;
				FScreenshotRequest::RequestScreenshot(TEXT("Hud_") + Name, true, false);
			}
			return false;
		}
		End(Name);
		Since = -1.0;
		++Index;
		return false;
	}

private:
	static double Wait(const FString& Name)
	{
		return Name == TEXT("kill") ? 0.22 : Name == TEXT("hurt") ? 0.35 : Name == TEXT("grenade") ? 0.7 : Name == TEXT("scope") ? 2.2 : Name == TEXT("start") ? 0.5
			: Name == TEXT("results") ? 2.5 : Name == TEXT("dead") ? 1.6 : Name == TEXT("reload") ? 0.8 : 1.2;
	}

	void Key(const FKey& K, bool bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}
	void Tap(const FKey& K)
	{
		Key(K, true);
		Key(K, false);
	}

	int32 TeamOf(const AWowCharacter* C) const
	{
		const AWowPlayerState* PS = C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
		return PS ? PS->Team : -1;
	}

	AWowCharacter* Someone(bool bOurs, const AWowCharacter* Not = nullptr) const
	{
		for (TActorIterator<AWowCharacter> It(World); It; ++It)
		{
			if (*It != Me && *It != Not && It->IsAlive() && (TeamOf(*It) == TeamOf(Me)) == bOurs)
			{
				return *It;
			}
		}
		return nullptr;
	}

	void Fell(AWowCharacter* Victim, AController* By, bool bHead, FName With)
	{
		if (Victim)
		{
			Victim->GetVitals()->ApplyDamage(1000.f, bHead, true, By, With);
		}
	}

	// Whole, armoured, his rifle full, nothing held down.
	void Rest()
	{
		for (const FKey& K : {EKeys::RightMouseButton, EKeys::LeftMouseButton, EKeys::Tab})
		{
			Key(K, false);
		}
		if (Me->IsAlive())
		{
			Me->GetVitals()->HealTo(100.f);
			Me->GetVitals()->SetArmour(84.f, 60.f);
			Arm("ar_04");
		}
	}

	void Arm(FName Row)
	{
		UWowWeaponComponent* Gun = Me->GetWeapon();
		if (Gun->GetLoadout() && Gun->IndexOf(Row) != INDEX_NONE)
		{
			Gun->GetLoadout()->ChoosePrimary(Gun->IndexOf(Row));
			Gun->GetLoadout()->Refill();
			Gun->Changed();
		}
	}

	// The other side's soldiers fall until the match is won.
	void Win()
	{
		if (Me && Me->IsAlive())
		{
			Fell(Someone(false), PC, false, "ar_04");
		}
	}

	// Turned the way that is open furthest: a long gun is not brought to the eye against a wall.
	void FaceTheOpen()
	{
		FCollisionQueryParams Not(NAME_None, false, Me);
		double Best = 0.0, Yaw = PC->GetControlRotation().Yaw;
		const FVector Eye = Me->GetPawnViewLocation();
		for (double Way = 0.0; Way < 360.0; Way += 15.0)
		{
			FHitResult Hit;
			const FVector To = Eye + FRotator(0.0, Way, 0.0).Vector() * 8000.0;
			const double Far = World->LineTraceSingleByChannel(Hit, Eye, To, ECC_Visibility, Not) ? Hit.Distance : 8000.0;
			if (Far > Best)
			{
				Best = Far;
				Yaw = Way;
			}
		}
		PC->SetControlRotation(FRotator(0.0, Yaw, 0.0));
	}

	void Begin(const FString& Name)
	{
		if (bLetGo)
		{
			Test->TestFalse(TEXT("Tab let go closes the table"), PC->IsBoardOpen());
			bLetGo = false;
		}
		if (Name == TEXT("feed"))
		{
			AWowCharacter* Foe = Someone(false);
			AWowCharacter* Friend = Someone(true);
			Fell(Someone(false, Foe), Friend ? Friend->GetController() : nullptr, true, "snp_03");
			Fell(Friend, Foe ? Foe->GetController() : nullptr, false, "smg_02");
			Fell(Someone(true), Foe ? Foe->GetController() : nullptr, false, "frag");
		}
		else if (Name == TEXT("aim"))
		{
			Key(EKeys::RightMouseButton, true);
		}
		else if (Name == TEXT("kill"))
		{
			if (AWowCharacter* Foe = Someone(false))
			{
				Fell(Foe, PC, true, "ar_04");
				PC->ClientHitConfirm(true, true);
			}
		}
		else if (Name == TEXT("scope"))
		{
			FaceTheOpen();
			Arm("snp_03");
			Key(EKeys::RightMouseButton, true);
		}
		else if (Name == TEXT("hurt") || Name == TEXT("wounded"))
		{
			AWowCharacter* Foe = Someone(false);
			const FVector Here = Me->GetActorLocation();
			UWowVitalsComponent* Body = Me->GetVitals();
			for (const FVector& Way : {Me->GetActorRightVector() * 1500.0, Me->GetActorForwardVector() * -2200.0 - Me->GetActorRightVector() * 600.0})
			{
				Body->CameFrom(Here + Way);
				Body->ApplyDamage(Name == TEXT("hurt") ? 24.f : 36.f, false, true, Foe ? Foe->GetController() : nullptr, "ar_04", false);
			}
			if (Name == TEXT("wounded"))
			{
				Body->Wound(Wow::Wounds::Zone::Leg, 60.0);
				Body->Wound(Wow::Wounds::Zone::Arm, 60.0);
			}
		}
		else if (Name == TEXT("reload"))
		{
			Key(EKeys::LeftMouseButton, true);
		}
		else if (Name == TEXT("grenade"))
		{
			AWowCharacter* Foe = Someone(false);
			const FVector At = Me->GetActorLocation() + Me->GetActorForwardVector() * 380.0 + Me->GetActorRightVector() * 160.0;
			if (AWowThrowable* T = World->SpawnActor<AWowThrowable>(At, FRotator::ZeroRotator))
			{
				T->Launch(Wow::Throwables::Frag, FVector(0, 0, 60), 3.0, Foe ? Foe->GetController() : nullptr);
				Thrown = T;
			}
		}
		else if (Name == TEXT("goal") && !GS->Flags.IsEmpty())
		{
			Me->TeleportTo(GS->Flags[0].Position + FVector(150.0, 0.0, 120.0), Me->GetActorRotation());
		}
		else if (Name == TEXT("goal") && GS->HardpointRadius > 0.f)
		{
			Me->TeleportTo(GS->HardpointCentre + FVector(0.0, 0.0, 120.0), Me->GetActorRotation());
		}
		else if (Name == TEXT("board"))
		{
			Key(EKeys::Tab, true);
		}
		else if (Name == TEXT("map"))
		{
			Tap(EKeys::M);
		}
		else if (Name == TEXT("sheet"))
		{
			Tap(EKeys::I);
		}
		else if (Name == TEXT("pause"))
		{
			Tap(EKeys::Escape);
		}
		else if (Name == TEXT("dead"))
		{
			AWowCharacter* Foe = Someone(false);
			Fell(Me, Foe ? Foe->GetController() : nullptr, false, "ar_02");
		}
	}

	void During(const FString& Name, double For)
	{
		if (Name == TEXT("reload") && For > 0.3 && bTriggered == false)
		{
			bTriggered = true;
			Key(EKeys::LeftMouseButton, false);
			Tap(EKeys::R);
			Since = FPlatformTime::Seconds() - 0.31;
		}
	}

	void Check(const FString& Name)
	{
		if (Name == TEXT("board"))
		{
			Test->TestTrue(TEXT("Tab, held, opens the score table"), PC->IsBoardOpen());
		}
		else if (Name == TEXT("map"))
		{
			Test->TestTrue(TEXT("M opens the map"), PC->IsMapOpen());
		}
		else if (Name == TEXT("sheet"))
		{
			Test->TestTrue(TEXT("I opens the sheet"), PC->IsSheetOpen());
		}
		else if (Name == TEXT("pause"))
		{
			Test->TestTrue(TEXT("Escape opens the menu over the match"), PC->IsPauseOpen());
			Test->TestTrue(TEXT("The match waits behind it"), World->IsPaused());
		}
		else if (Name == TEXT("hurt"))
		{
			Test->TestTrue(FString::Printf(TEXT("The screen knows where a hurt came from (%d)"), PC->Hurts().Num()), PC->Hurts().Num() >= 2);
		}
		else if (Name == TEXT("feed"))
		{
			Test->TestTrue(FString::Printf(TEXT("The fallen are told (%d)"), GS->Fallen().Num()), GS->Fallen().Num() >= 2);
		}
		else if (Name == TEXT("scope"))
		{
			Test->TestTrue(TEXT("The scope is at the eye"), Me && Me->GetWeapon()->IsScoped());
		}
		else if (Name == TEXT("reload"))
		{
			Test->TestTrue(TEXT("R reloads"), Me && Me->GetWeapon()->GetState().bReloading);
		}
	}

	void End(const FString& Name)
	{
		Key(EKeys::RightMouseButton, false);
		Key(EKeys::Tab, false);
		if (Name == TEXT("board"))
		{
			bLetGo = true;      // (the key is only heard the frame after)
		}
		else if (Name == TEXT("map"))
		{
			Tap(EKeys::M);
		}
		else if (Name == TEXT("sheet"))
		{
			Tap(EKeys::I);
		}
		else if (Name == TEXT("pause"))
		{
			// (By the key, as the player does: the menu has the hand now.)
			FSlateApplication& App = FSlateApplication::Get();
			App.ProcessKeyDownEvent(FKeyEvent(EKeys::Escape, FModifierKeysState(), App.GetUserIndexForKeyboard(), false, 0, 0));
			App.ProcessKeyUpEvent(FKeyEvent(EKeys::Escape, FModifierKeysState(), App.GetUserIndexForKeyboard(), false, 0, 0));
			Test->TestFalse(TEXT("Escape goes back to the match"), PC->IsPauseOpen());
			Test->TestFalse(TEXT("... which goes on"), World->IsPaused());
		}
		else if (Name == TEXT("grenade") && Thrown.IsValid())
		{
			Thrown->Destroy();
		}
		bTriggered = false;
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FString> All;
	UWorld* World = nullptr;
	AWowPlayerController* PC = nullptr;
	AWowCharacter* Me = nullptr;
	AWowGameState* GS = nullptr;
	TWeakObjectPtr<AWowThrowable> Thrown;
	int32 Index = 0;
	double Began = -1.0;
	double ReadyAt = 0.0;
	double Since = -1.0;
	bool bPictured = false;
	bool bRested = false;
	bool bLetGo = false;
	bool bTriggered = false;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowHudTest, "WorldOfWarriors.Hud.Match", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowHudTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowHudCommand(this));
	return true;
}

#endif
