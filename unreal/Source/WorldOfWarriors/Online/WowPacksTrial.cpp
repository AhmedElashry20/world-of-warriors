// A city fetched from inside the game, in a packed build that was made without it (Tools/packs_test.sh):
// the cities' page before, while it comes, stopped and gone on with, and in place; then a match in it.
//   -WowPack=Cairo   the city (default: the first of those left out)
// In the editor, and in a build with every city, there is nothing to fetch and the test says so.
// (Here and not in Tests: what is in a folder of that name is left out of a game's own build, and this is for one.)
// The pictures are Saved/Screenshots/*/Packs_<step>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Engine/Engine.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "Game/WowMenuMode.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/PackageName.h"
#include "Misc/Parse.h"
#include "Online/WowPacks.h"
#include "UI/WowShell.h"
#include "UI/WowUiSubsystem.h"
#include "UnrealClient.h"

class FWowPacksCommand : public IAutomationLatentCommand
{
public:
	explicit FWowPacksCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Now : Began;
		if (Now - Began > 900.0)
		{
			Test->AddError(FString::Printf(TEXT("Timed out at step %d"), Step));
			return true;
		}
		if (FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		UWowPacks* Packs = UWowPacks::Of(World);
		UWowUiSubsystem* Ui = UWowUiSubsystem::Get(World);
		if (!Packs || !Ui || Now < Next)
		{
			return false;
		}
		if (UWowPacks::LeftOut().IsEmpty())
		{
			Test->AddInfo(TEXT("Every city is in this build: nothing to fetch"));
			return true;
		}
		const AWowMenuController* PC = Cast<AWowMenuController>(World->GetFirstPlayerController());
		const TSharedPtr<SWowShell> Shell = PC ? PC->GetShell() : nullptr;
		const float Share = Packs->ShareOf(City);
		switch (Step)
		{
		case 0:
			if (!Shell || Ui->IsTravelling())
			{
				Next = Now + 6.0;
				return false;
			}
			FParse::Value(FCommandLine::Get(), TEXT("WowPack="), Named);
			City = Named.IsEmpty() ? UWowPacks::LeftOut().Array()[0] : FName(*Named);
			Test->TestFalse(TEXT("The city is not here at first"), Packs->IsHere(City));
			Test->TestFalse(TEXT("... nor its level"), FPackageName::DoesPackageExist(TEXT("/Game/Maps/") + City.ToString()));
			Test->TestTrue(TEXT("... and yet it is offered"), UWowUiSubsystem::Maps().ContainsByPredicate([this](const FWowOffer& M) { return M.Id == City; }));
			Shell->Go(EWowPage::Maps);
			return On(Now, 2.5);
		case 1:
			Test->TestTrue(TEXT("The server's list says how large it is"), Packs->BytesOf(City) > 0);
			return Shoot(TEXT("0_absent"), Now);
		case 2:
			From = Now;
			Packs->Fetch(City);
			return On(Now, 0.0);
		case 3:
			if (Share < 0.3f)
			{
				return Packs->StateOf(City) == EWowPack::Failed ? Fail(Packs) : false;
			}
			return Shoot(TEXT("1_coming"), Now);
		case 4:
			Packs->Pause(City);
			return On(Now, 1.0);
		case 5:
			Held = Share;
			Test->TestTrue(TEXT("Stopped"), Packs->StateOf(City) == EWowPack::Paused);
			return On(Now, 1.5);
		case 6:
			Test->TestEqual(TEXT("Nothing comes while it is stopped"), Share, Held);
			return Shoot(TEXT("2_stopped"), Now);
		case 7:
			Packs->Fetch(City);
			return On(Now, 0.3);
		case 8:
			Test->TestTrue(TEXT("It goes on where it was"), Share >= Held);
			return On(Now, 0.0);
		case 9:
			if (!Packs->IsHere(City))
			{
				return Packs->StateOf(City) == EWowPack::Failed ? Fail(Packs) : false;
			}
			UE_LOG(LogTemp, Display, TEXT("Packs: %s came in %.1f s"), *City.ToString(), Now - From);
			Test->TestTrue(TEXT("Its level is known now"), FPackageName::DoesPackageExist(TEXT("/Game/Maps/") + City.ToString()));
			return On(Now, 1.0);
		case 10:
			return Shoot(TEXT("3_here"), Now);
		case 11:
		{
			FWowMatchChoice Choice;
			Choice.Map = City;
			Choice.Squad = 2;
			Ui->StartMatch(Choice);
			From = Now;
			return On(Now, 1.0);
		}
		case 12:
		{
			const APlayerController* Mine = World->GetFirstPlayerController();
			if (Ui->IsTravelling() || !World->GetGameState<AWowGameState>() || !Mine || !Mine->GetPawn() || PC)
			{
				if (Now - From > 180.0)
				{
					Test->AddError(TEXT("The match in it never began"));
					return true;
				}
				return false;
			}
			Test->TestTrue(TEXT("The match is in the city that was fetched"), World->GetMapName().EndsWith(City.ToString()));
			return On(Now, 8.0);
		}
		case 13:
			return Shoot(TEXT("4_city"), Now);
		default:
			return true;
		}
	}

private:
	bool On(double Now, double Rest)
	{
		++Step;
		Next = Now + Rest;
		return false;
	}
	bool Shoot(const TCHAR* Name, double Now)
	{
		FScreenshotRequest::RequestScreenshot(FString(TEXT("Packs_")) + Name, true, false);
		return On(Now, 0.3);
	}
	bool Fail(const UWowPacks* Packs)
	{
		Test->AddError(FString::Printf(TEXT("It was not fetched: %s"), *Packs->WordsOf(City).ToString()));
		return true;
	}

	FAutomationTestBase* Test = nullptr;
	FString Named;
	FName City;
	int32 Step = 0;
	double Began = -1.0;
	double Next = 0.0;
	double From = 0.0;
	float Held = 0.f;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowPacksTest, "WorldOfWarriors.Packs.Fetch", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EditorContext | EAutomationTestFlags::ProductFilter)
bool FWowPacksTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowPacksCommand(this));
	return true;
}

#endif
