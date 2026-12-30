// Two copies of the game on one machine, through the menu's own pages: one opens a room, the other finds
// it on its page, goes in by pressing it, looks at who plays, leaves, comes back to the seat kept for it,
// and is told when whoever opened the room goes. Tools/together_test.sh starts both:
//   -WowRole=host | guest   -WowTogetherOut=<folder>: where each says how far it is.
#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Engine/Engine.h"
#include "Engine/World.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowGameState.h"
#include "Game/WowMenuMode.h"
#include "HAL/FileManager.h"
#include "InputCoreTypes.h"
#include "Misc/CommandLine.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Online/WowOnline.h"
#include "Player/WowPlayerController.h"
#include "ShaderCompiler.h"
#include "UI/WowShell.h"
#include "UI/WowUiSubsystem.h"
#include "UnrealClient.h"

class FWowTogetherCommand : public IAutomationLatentCommand
{
public:
	explicit FWowTogetherCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Role;
		FParse::Value(FCommandLine::Get(), TEXT("WowRole="), Role);
		FParse::Value(FCommandLine::Get(), TEXT("WowTogetherOut="), Out);
		bHost = Role == TEXT("host");
		if (Out.IsEmpty())
		{
			Step = 100;  // (nobody to play with: Tools/together_test.sh starts two)
			Test->AddInfo(TEXT("Not run: one copy alone"));
		}
	}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		At = At < 0.0 ? Now : At;
		if (Step >= 100)
		{
			return true;
		}
		if (Now - At > 150.0)
		{
			Test->AddError(FString::Printf(TEXT("%s stood at step %d for too long"), bHost ? TEXT("The host") : TEXT("The guest"), Step));
			Tell(TEXT("over"));
			return true;
		}
		if (FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		Online = UWowOnline::Get(World);
		Ui = UWowUiSubsystem::Get(World);
		if (!World || !Online || !Ui || Ui->IsTravelling() || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			return false;
		}
		AWowMenuController* Menu = Cast<AWowMenuController>(World->GetFirstPlayerController());
		Shell = Menu ? Menu->GetShell() : nullptr;
		if (bHost)
		{
			Host(Now);
		}
		else
		{
			Guest(Now);
		}
		return Step >= 100;
	}

private:
	void Host(double Now)
	{
		switch (Step)
		{
		case 0:
			if (Shell && Now - At > 3.0)
			{
				Shell->Go(EWowPage::Together);
				FWowWish W;
				W.City = TEXT("Test");
				W.Size = 4;
				Online->OpenRoom(W);
				Next(Now);
			}
			break;
		case 1:
			if (Online->IsHosting() && Pawn())
			{
				Test->TestTrue(TEXT("The host plays in the city asked for"), World->GetMapName().EndsWith(TEXT("Test")));
				Tell(TEXT("open"));
				Next(Now);
			}
			break;
		case 2:  // (the guest comes, goes, comes back; then it asks to be left)
			if (Told(TEXT("leave_me")))
			{
				Online->LeaveMatch();
				Next(Now);
			}
			At = Now;
			if (Told(TEXT("over")))
			{
				Step = 100;
			}
			break;
		case 3:
			if (Shell && Now - At > 1.0)
			{
				Test->TestFalse(TEXT("The host is out of the match"), Online->IsPlaying());
				Tell(TEXT("host_done"));
				Step = 100;
			}
			break;
		default: break;
		}
	}

	void Guest(double Now)
	{
		switch (Step)
		{
		case 0:
			if (Shell && Told(TEXT("open")))
			{
				Shell->Go(EWowPage::Together);
				Next(Now);
			}
			break;
		case 1:
		{
			const TArray<FWowRoom> Rooms = Online->Rooms();
			if (Rooms.Num() > 0 && Now - At > 2.0)
			{
				Test->TestEqual(TEXT("One room is seen"), Rooms.Num(), 1);
				Test->TestEqual(TEXT("... with the host in it"), Rooms[0].Players, 1);
				Test->TestEqual(TEXT("... and room for four"), Rooms[0].Size, 4);
				Shot(TEXT("Together_rooms"));
				Next(Now);
			}
			break;
		}
		case 2:
			// The room is the item under the buttons: down from them, and the accept key.
			Tap(EKeys::Down);
			Tap(EKeys::Enter);
			Test->TestTrue(TEXT("Pressing the room goes there"), Online->Seek().State == FWowSeek::EState::Going);
			Next(Now);
			break;
		case 3:
			if (In() && Now - At > 3.0)
			{
				Test->AddInfo(FString::Printf(TEXT("In the room after %.1f s"), Now - At));
				Test->TestTrue(TEXT("On its own side, beside the host or against him"), People() == 2);
				Me = MyName();
				Test->TestFalse(TEXT("By a name of its own"), Me.IsEmpty() || Me == TEXT("WARRIOR"));
				Match()->OpenPause();
				Next(Now);
			}
			break;
		case 4:
			if (Now - At > 1.0 && Match())
			{
				const TSharedPtr<SWowShell> Over = Match()->GetPause();
				Test->TestTrue(TEXT("The menu is over the match"), Over.IsValid());
				if (Over)
				{
					Over->Go(EWowPage::Players);
				}
				Next(Now);
			}
			break;
		case 5:
			if (Now - At > 1.5)
			{
				Shot(TEXT("Together_players"));
				Next(Now);
			}
			break;
		case 6:
			Online->LeaveMatch();
			Next(Now);
			break;
		case 7:
			if (Shell && Now - At > 1.0)
			{
				Test->TestTrue(TEXT("The seat is kept for whoever left"), Online->CanReturn());
				Shell->Go(EWowPage::Together);
				Next(Now);
			}
			break;
		case 8:
			if (Now - At > 1.5)
			{
				Shot(TEXT("Together_kept"));
				Next(Now);
			}
			break;
		case 9:
			Online->Return();
			Next(Now);
			break;
		case 10:
			if (In() && Now - At > 2.0)
			{
				Test->TestEqual(TEXT("Back by the same name"), MyName(), Me);
				Test->TestEqual(TEXT("... and nobody is there twice"), People(), 2);
				Tell(TEXT("leave_me"));
				Next(Now);
			}
			break;
		case 11:
			if (Shell && !Online->IsPlaying() && Now - At > 2.0 && !Online->Trouble().IsEmpty())
			{
				Test->TestEqual(TEXT("Told that the host left"), Online->Trouble(), FString(TEXT("online.host_left")));
				Test->TestTrue(TEXT("... on the page of playing with others, by itself"), Shell->Where() == EWowPage::Together);
				Next(Now);
			}
			break;
		case 12:
			if (Now - At > 1.5)
			{
				Shot(TEXT("Together_host_left"));
				Tell(TEXT("over"));
				Step = 100;
			}
			break;
		default: break;
		}
	}

	void Next(double Now)
	{
		++Step;
		At = Now;
		UE_LOG(LogTemp, Display, TEXT("TOGETHER %s: step %d"), bHost ? TEXT("host") : TEXT("guest"), Step);
	}
	void Tell(const TCHAR* Word) const { FFileHelper::SaveStringToFile(FString(TEXT("1")), *(Out / Word)); }
	bool Told(const TCHAR* Word) const { return IFileManager::Get().FileExists(*(Out / Word)); }
	static void Shot(const TCHAR* Name) { FScreenshotRequest::RequestScreenshot(FString(Name), true, false); }

	static void Tap(const FKey& K)
	{
		const FKeyEvent E(K, FModifierKeysState(), FSlateApplication::Get().GetUserIndexForKeyboard(), false, 0, 0);
		FSlateApplication::Get().ProcessKeyDownEvent(E);
		FSlateApplication::Get().ProcessKeyUpEvent(E);
	}

	AWowPlayerController* Match() const { return Cast<AWowPlayerController>(World->GetFirstPlayerController()); }
	bool Pawn() const { return World->GetFirstPlayerController() && World->GetFirstPlayerController()->GetPawn(); }
	bool In() const { return World->GetNetMode() == NM_Client && Online->IsPlaying() && Pawn() && Match(); }
	int32 People() const
	{
		int32 N = 0;
		for (const FWowSomeone& S : Online->Players())
		{
			N += S.bBot ? 0 : 1;
		}
		return N;
	}
	FString MyName() const
	{
		for (const FWowSomeone& S : Online->Players())
		{
			if (S.bMe)
			{
				return S.Name;
			}
		}
		return FString();
	}

	FAutomationTestBase* Test;
	FString Out, Me;
	bool bHost = false;
	int32 Step = 0;
	double At = -1.0;
	UWorld* World = nullptr;
	UWowOnline* Online = nullptr;
	UWowUiSubsystem* Ui = nullptr;
	TSharedPtr<SWowShell> Shell;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowTogetherTest, "WorldOfWarriors.Together.Room", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)

bool FWowTogetherTest::RunTest(const FString&)
{
	// The host goes on purpose at the end: the engine writes the lost line down as an error, once or twice.
	if (FString(FCommandLine::Get()).Contains(TEXT("WowRole=guest")))
	{
		AddExpectedError(TEXT("BroadcastNetworkFailure: FailureType = (FailureReceived|ConnectionLost)"), EAutomationExpectedErrorFlags::Contains, 0);
	}
	ADD_LATENT_AUTOMATION_COMMAND(FWowTogetherCommand(this));
	return true;
}

#endif
