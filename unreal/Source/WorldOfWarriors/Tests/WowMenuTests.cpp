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
#include "Game/WowMenuMode.h"
#include "Game/WowUserSettings.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "ShaderCompiler.h"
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
		for (const FShown& S : TArray<FShown>{{TEXT("home"), EWowPage::Home}, {TEXT("play"), EWowPage::Play}, {TEXT("weapons"), EWowPage::Weapons, 0, 3}, {TEXT("weapons_sniper"), EWowPage::Weapons, 4, 2},
				 {TEXT("soldier"), EWowPage::Soldier}, {TEXT("settings_graphics"), EWowPage::Settings}, {TEXT("settings_graphics_down"), EWowPage::Settings, 0, 12},
				 {TEXT("settings_sound"), EWowPage::Settings, 1, 1}, {TEXT("settings_controls"), EWowPage::Settings, 2}, {TEXT("settings_keys"), EWowPage::Settings, 2, 16},
				 {TEXT("settings_game"), EWowPage::Settings, 3, 1}, {TEXT("settings_game_down"), EWowPage::Settings, 3, 9}, {TEXT("credits"), EWowPage::Credits}, {TEXT("quit"), EWowPage::Home, 0, 0, true}})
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
			// The first of its items has the hand, whatever ran before.
			for (int32 I = 0; I < S.Tab; ++I)
			{
				Tap(EKeys::Gamepad_RightShoulder);
			}
			for (int32 I = 0; I < S.Down; ++I)
			{
				Tap(EKeys::Down);
			}
			if (S.bQuestion)
			{
				Tap(EKeys::Up);
				for (int32 I = 0; I < 5; ++I)
				{
					Tap(EKeys::Down);
				}
				Tap(EKeys::Enter);
				Test->TestTrue(TEXT("Leaving asks first"), Shell->IsAsking());
			}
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
	bool bPictured = false;
	bool bKeys = false;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowMenuTest, "WorldOfWarriors.Menu.Pages", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowMenuTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowMenuCommand(this));
	return true;
}

#endif
