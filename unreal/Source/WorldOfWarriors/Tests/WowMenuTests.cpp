// The menus driven and pictured: every page of the main menu over its scene, and in a match the pause
// menu and its settings; the arrow keys, the accept key and Escape do what they say on the way.
// Tools/menu_test.sh runs it:
//   -WowPages=play,settings   only the pages named
// The pictures are Saved/Screenshots/*/Menu_<page>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Engine/Engine.h"
#include "Engine/World.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowGameState.h"
#include "Game/WowMenuMode.h"
#include "Game/WowUserSettings.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "ShaderCompiler.h"
#include "Online/WowOnline.h"
#include "UI/WowShell.h"
#include "UI/WowUiSubsystem.h"
#include "UnrealClient.h"

namespace
{
	void Tap(const FKey& K)
	{
		const uint32* Code = nullptr;
		const uint32* Letter = nullptr;
		FInputKeyManager::Get().GetCodesFromKey(K, Code, Letter);
		const FKeyEvent E(K, FModifierKeysState(), FSlateApplication::Get().GetUserIndexForKeyboard(), false, Letter ? *Letter : 0, Code ? *Code : 0);
		FSlateApplication::Get().ProcessKeyDownEvent(E);
		FSlateApplication::Get().ProcessKeyUpEvent(E);
	}

	struct FShown
	{
		FString Name;
		EWowPage Page;
		int32 Tab = 0;       // how many tabs on
		int32 Down = 0;      // how far down
		bool bQuestion = false;
		bool bStarts = false; // the match itself: the loading screen, then the ground under his feet
	};
}

class FWowMenuCommand : public IAutomationLatentCommand
{
public:
	explicit FWowMenuCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Only;
		FParse::Value(FCommandLine::Get(), TEXT("WowPages="), Only, false);
		TArray<FString> Names;
		Only.ParseIntoArray(Names, TEXT(","));
		for (const FShown& S : TArray<FShown>{{TEXT("home"), EWowPage::Home}, {TEXT("play"), EWowPage::Play}, {TEXT("cities"), EWowPage::Maps}, {TEXT("together"), EWowPage::Together}, {TEXT("together_squad"), EWowPage::Together}, {TEXT("weapons"), EWowPage::Weapons, 0, 3}, {TEXT("weapons_sniper"), EWowPage::Weapons, 4, 2},
				 {TEXT("soldier"), EWowPage::Soldier}, {TEXT("settings_graphics"), EWowPage::Settings}, {TEXT("settings_graphics_down"), EWowPage::Settings, 0, 12},
				 {TEXT("settings_sound"), EWowPage::Settings, 1, 1}, {TEXT("settings_controls"), EWowPage::Settings, 2}, {TEXT("settings_keys"), EWowPage::Settings, 2, 16},
				 {TEXT("settings_game"), EWowPage::Settings, 3, 1}, {TEXT("settings_game_down"), EWowPage::Settings, 3, 9}, {TEXT("credits"), EWowPage::Credits}, {TEXT("quit"), EWowPage::Home, 0, 0, true},
				 {TEXT("loading"), EWowPage::Home, 0, 0, false, true}})
		{
			if (Names.IsEmpty() || Names.ContainsByPredicate([&S](const FString& N) { return S.Name.StartsWith(N); }))
			{
				All.Add(S);
			}
		}
	}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Now : Began;
		if (Now - Began > 420.0)
		{
			Test->AddError(TEXT("Timed out"));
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
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		if (Left >= 0.0)
		{
			return Arrived(World, Now);
		}
		AWowMenuController* PC = World ? Cast<AWowMenuController>(World->GetFirstPlayerController()) : nullptr;
		const TSharedPtr<SWowShell> Shell = PC ? PC->GetShell() : nullptr;
		UWowUiSubsystem* Ui = UWowUiSubsystem::Get(World);
		if (!Shell || !Ui || Ui->IsTravelling() || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			ReadyAt = Now;
			return false;
		}
		if (Now - ReadyAt < 6.0)
		{
			return false;  // (the light and the textures settle)
		}
		if (!bKeys)
		{
			bKeys = true;
			Keys(*Shell);
		}
		const FShown& S = All[Index];
		if (Since < 0.0)
		{
			Since = Now;
			Shell->Go(S.Page);
			if (S.bStarts)
			{
				FWowMatchChoice Choice;
				Choice.Map = UWowUiSubsystem::Maps().Last().Id;  // (the range: the quickest to load)
				Choice.Squad = 2;
				Ui->StartMatch(Choice);
				Left = Now;
				return false;
			}
			// The first of its items has the hand, whatever ran before.
			for (int32 I = 0; I < S.Tab; ++I)
			{
				Tap(EKeys::Gamepad_RightShoulder);
			}
			Downs = S.Down;  // (as a hand would: once the page is drawn, one in a frame)
			if (S.Name == TEXT("together_squad"))
			{
				UWowOnline* Online = UWowOnline::Get(World);
				Online->MakeSquad();
				Online->UseCode(TEXT("?"));  // (not a code: said on the page)
				Test->TestEqual(TEXT("What is not a code is told"), Online->Trouble(), FString(TEXT("online.err_code_typed")));
				Test->TestTrue(TEXT("... and the squad stays"), Online->Squad().bIn);
				Test->TestEqual(TEXT("A squad has a code to read out"), Online->Squad().Code.Len(), Wow::Online::CodeLength);
			}
			if (S.bQuestion)
			{
				Tap(EKeys::Up);
				for (int32 I = 0; I < 7; ++I)
				{
					Tap(EKeys::Down);
				}
				Tap(EKeys::Enter);
				Test->TestTrue(TEXT("Leaving asks first"), Shell->IsAsking());
			}
			return false;
		}
		if (Downs > 0 && Now - Since > 0.4)
		{
			--Downs;
			Tap(EKeys::Down);
			return false;
		}
		if (Now - Since < 2.2)
		{
			return false;
		}
		if (!bPictured)
		{
			bPictured = true;
			FScreenshotRequest::RequestScreenshot(TEXT("Menu_") + S.Name, true, false);
			return false;
		}
		if (S.bQuestion)
		{
			Tap(EKeys::Escape);
			Test->TestFalse(TEXT("Escape answers no"), Shell->IsAsking());
		}
		if (S.Name == TEXT("together_squad"))
		{
			UWowOnline::Get(World)->LeaveSquad();
			Test->TestFalse(TEXT("The squad is left"), UWowOnline::Get(World)->Squad().bIn);
		}
		if (S.Page == EWowPage::Maps)
		{
			Tap(EKeys::Escape);
			Test->TestTrue(TEXT("Escape leads from the cities to the match's page"), Shell->Where() == EWowPage::Play);
		}
		if (S.Page != EWowPage::Home)
		{
			Tap(EKeys::Escape);
			Test->TestTrue(FString::Printf(TEXT("%s: Escape goes back"), *S.Name), Shell->Where() == EWowPage::Home);
		}
		bPictured = false;
		Since = -1.0;
		++Index;
		return false;
	}

private:
	// The match asked for in the lobby: loaded, and the player standing in it on his side.
	bool Arrived(const UWorld* World, double Now)
	{
		const APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		const UWowUiSubsystem* Ui = UWowUiSubsystem::Get(World);
		if (!bPictured && Now - Left > 0.5)
		{
			bPictured = true;
			FScreenshotRequest::RequestScreenshot(TEXT("Menu_") + All[Index].Name, true, false);  // (the loading screen, come in)
			return false;
		}
		if (GS && PC && PC->GetPawn() && Ui && !Ui->IsTravelling())
		{
			const FWowOffer* Mode = UWowUiSubsystem::ModeOf(GS);
			Test->TestTrue(TEXT("The mode is the one asked for"), Mode && Mode->Id == FName("tdm"));
			Test->TestTrue(TEXT("... and so is the place"), World->GetMapName().EndsWith(UWowUiSubsystem::Maps().Last().Id.ToString()));
			UE_LOG(LogTemp, Display, TEXT("The lobby's match began after %.1f s"), Now - Left);
			return true;
		}
		if (Now - Left > 90.0)
		{
			Test->AddError(TEXT("The match of the lobby never began"));
			return true;
		}
		return false;
	}

	void Keys(SWowShell& Shell)
	{
		// Down moves on, the accept key opens, the tabs turn, Escape comes back.
		TSharedPtr<SWidget> First = FSlateApplication::Get().GetUserFocusedWidget(0);
		Test->TestTrue(TEXT("The menu has the hand"), First && First->SupportsKeyboardFocus());
		Tap(EKeys::Down);
		Test->TestTrue(TEXT("Down moves to the next"), FSlateApplication::Get().GetUserFocusedWidget(0) != First);
		Tap(EKeys::Up);
		Test->TestTrue(TEXT("Up comes back"), FSlateApplication::Get().GetUserFocusedWidget(0) == First);
		Tap(EKeys::Gamepad_FaceButton_Bottom);
		Test->TestTrue(TEXT("The gamepad's accept opens the first page"), Shell.Where() == EWowPage::Play);
		Tap(EKeys::Gamepad_FaceButton_Right);
		Test->TestTrue(TEXT("The gamepad's back closes it"), Shell.Where() == EWowPage::Home);
		// A key given to an action, and the one that loses it.
		if (UWowUiSubsystem* Ui = UWowUiSubsystem::Get(Shell.Owner()))
		{
			const TMap<FString, FString> Kept = UWowUserSettings::Get().KeyChanges;
			Ui->ResetKeys();
			const FKey Was = Ui->KeyFor("Eat", false);
			Ui->Rebind(TEXT("Eat:X"), EKeys::H);
			Test->TestTrue(TEXT("The new key is the action's"), Ui->KeyFor("Eat", false) == EKeys::H && Was == EKeys::X);
			Test->TestEqual(TEXT("... taken from the one that had it"), Ui->LastLosers().Num(), 1);
			Test->TestFalse(TEXT("... which has none now"), Ui->KeyFor("Drink", false).IsValid());
			Ui->ResetKeys();
			Test->TestTrue(TEXT("The defaults come back"), Ui->KeyFor("Drink", false) == EKeys::H && Ui->KeyFor("Eat", false) == EKeys::X);
			for (const TPair<FString, FString>& K : Kept)
			{
				Ui->Rebind(K.Key, K.Value == TEXT("None") ? EKeys::Invalid : FKey(*K.Value));
			}
		}
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FShown> All;
	int32 Index = 0;
	double Began = -1.0;
	double ReadyAt = 0.0;
	double Since = -1.0;
	double Left = -1.0;   // when the match was asked for
	bool bPictured = false;
	int32 Downs = 0;
	bool bKeys = false;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowMenuTest, "WorldOfWarriors.Menu.Pages", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowMenuTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowMenuCommand(this));
	return true;
}

#endif
