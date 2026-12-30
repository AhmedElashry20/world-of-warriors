// A player's way through the online part, played by a real client against a real backend and two real
// dedicated servers on this Mac (Tools/online_test.sh starts them all): the device's account opened,
// a match found, the ticket taken by the server, an enemy shot, the match's experience given, the
// server left as it drains, and another server found where the soldier has what it earned.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Dom/JsonObject.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Framework/Application/SlateApplication.h"
#include "Game/WowDiary.h"
#include "Game/WowGameState.h"
#include "Game/WowServerLink.h"
#include "GameFramework/PlayerController.h"
#include "HAL/FileManager.h"
#include "HAL/PlatformMisc.h"
#include "HttpModule.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Interfaces/IHttpResponse.h"
#include "Misc/CommandLine.h"
#include "Misc/FileHelper.h"
#include "Misc/Parse.h"
#include "Online/WowAccountSubsystem.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "UI/WowAccountPage.h"
#include "Player/WowPlayerController.h"
#include "UI/WowShell.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Input/SEditableTextBox.h"
#include "Widgets/SViewport.h"
#include "Widgets/Text/STextBlock.h"
#include "Player/WowCharacter.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"

namespace
{
	UWorld* OnlineWorld()
	{
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			if (Context.WorldType == EWorldType::Game && Context.World())
			{
				return Context.World();
			}
		}
		return nullptr;
	}

	// Somebody playing by simulated keys, as well as a machine does.
	struct FSimulatedPlayer
	{
		static void Key(APlayerController* PC, const FKey& K, bool bDown)
		{
			PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
		}

		// The nearest enemy in sight is turned to and shot at; none in sight: walk towards one.
		void Shoot(APlayerController* PC, const AWowCharacter* Me, UWorld* World)
		{
			const AWowPlayerState* Own = PC->GetPlayerState<AWowPlayerState>();
			const AWowCharacter* Best = nullptr;
			bool bSeen = false;
			double Near = 1e12;
			for (TActorIterator<AWowCharacter> It(World); It && Me && Me->IsAlive() && Own; ++It)
			{
				const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
				if (*It == Me || !PS || PS->Team == Own->Team || !It->IsAlive())
				{
					continue;
				}
				FCollisionQueryParams Q;
				Q.AddIgnoredActor(Me);
				Q.AddIgnoredActor(*It);
				FHitResult Block;
				const bool bClear = !World->LineTraceSingleByChannel(Block, Me->GetPawnViewLocation(), It->GetActorLocation(), ECC_Visibility, Q);
				const double Far = FVector::Dist(It->GetActorLocation(), Me->GetActorLocation());
				if ((bClear && !bSeen) || (bClear == bSeen && Far < Near))
				{
					bSeen = bClear;
					Near = Far;
					Best = *It;
				}
			}
			if (Best)
			{
				PC->SetControlRotation((Best->GetActorLocation() + FVector(0, 0, 25) - Me->GetPawnViewLocation()).Rotation());
			}
			// (Through the sights, in short bursts: the kick settles in between.)
			const bool bAim = Best && bSeen;
			if (bAim != bAiming)
			{
				Key(PC, EKeys::RightMouseButton, bAim);
				bAiming = bAim;
				AimedAt = World->GetTimeSeconds();
			}
			const double Aimed = World->GetTimeSeconds() - AimedAt;
			const bool bFire = bAim && Aimed > 0.35 && FMath::Fmod(Aimed, 0.7) < 0.3;
			if (bFire != bFiring)
			{
				Key(PC, EKeys::LeftMouseButton, bFire);
				bFiring = bFire;
			}
			const bool bWalk = Best && !bSeen;
			if (bWalk != bWalking)
			{
				Key(PC, EKeys::W, bWalk);
				bWalking = bWalk;
			}
		}

		void Let(APlayerController* PC)
		{
			Key(PC, EKeys::LeftMouseButton, false);
			bFiring = false;
		}

		bool bFiring = false;
		bool bAiming = false;
		bool bWalking = false;
		double AimedAt = 0.0;
	};

	enum class EOnlineStep : uint8 { SignIn, Search, Wait, Join, Fight, Results, Earned, Refused, Second, Done };
}

class FWowOnlineCommand : public IAutomationLatentCommand
{
public:
	explicit FWowOnlineCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		Began = Began > 0.0 ? Began : Now;
		StepBegan = StepBegan > 0.0 ? StepBegan : Now;
		if (Now - Began > 420.0 || bFailed)
		{
			Test->AddError(FString::Printf(TEXT("Stopped in step %d after %.0f s"), static_cast<int32>(Step), Now - Began));
			return true;
		}
		UWorld* World = OnlineWorld();
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		UWowAccountSubsystem* Mine = UWowAccountSubsystem::Of(World);
		if (!PC || !Mine)
		{
			return false;
		}
		AWowCharacter* Me = PC->GetPawn<AWowCharacter>();
		const AWowGameState* GS = World->GetGameState<AWowGameState>();
		switch (Step)
		{
		case EOnlineStep::SignIn:
			if (!bAsked)
			{
				bAsked = true;
				Test->TestTrue(TEXT("There is a client API to talk to"), Mine->IsOn());
				Mine->SignIn(FWowAccountDone::CreateLambda([this, Mine](const FString& Error) {
					Need(Error.IsEmpty() && Mine->Account().Soldiers.Num() == 1, TEXT("Signing in: ") + Error);
					if (!bFailed)
					{
						Soldier = Mine->Account().Soldiers[0];
						Test->AddInfo(FString::Printf(TEXT("ACCOUNT made with no form; soldier %s, level %d"), *Soldier.Name, Soldier.Level));
						Next(EOnlineStep::Search);
					}
				}));
			}
			return false;
		case EOnlineStep::Search:
			if (!bAsked && Now - StepBegan > 0.5)
			{
				bAsked = true;
				const TSharedRef<FJsonObject> B = MakeShared<FJsonObject>();
				B->SetStringField(TEXT("mode"), TEXT("tdm"));
				B->SetStringField(TEXT("city"), TEXT("any"));
				B->SetStringField(TEXT("version"), UWowServerLink::Version());
				B->SetStringField(TEXT("control"), TEXT("mouse"));
				const TSharedRef<FJsonObject> Pings = MakeShared<FJsonObject>();
				Pings->SetNumberField(TEXT("local"), 5);
				B->SetObjectField(TEXT("pings"), Pings);
				Mine->Call(TEXT("POST"), TEXT("/match/search"), B, FWowFrontAnswer::CreateRaw(this, &FWowOnlineCommand::Found));
			}
			return false;
		case EOnlineStep::Wait:
			if (!bAsked && Now - StepBegan > 1.0)
			{
				bAsked = true;
				Mine->Call(TEXT("GET"), TEXT("/match/search/") + Search, nullptr, FWowFrontAnswer::CreateRaw(this, &FWowOnlineCommand::Found));
			}
			return false;
		case EOnlineStep::Join:
			if (World->GetNetMode() != NM_Client || !Me || !GS)
			{
				Need(Now - StepBegan < 90.0, TEXT("Not on the server a minute and a half after the ticket"));
				return false;
			}
			if (PC->PlayerState && PC->PlayerState->GetPlayerName() == Soldier.Name)
			{
				Test->AddInfo(FString::Printf(TEXT("JOINED %s on %s, called %s there, %.1f s after the ticket"), *Server, *World->GetMapName(), *Soldier.Name, Now - StepBegan));
				if (!FirstServer.IsEmpty())
				{
					Test->TestNotEqual(TEXT("Another server this time"), Server, FirstServer);
					Next(EOnlineStep::Second);
					return false;
				}
				FirstServer = Server;
				// (Tools/online_test.sh waits for this line, then tells this server to drain.)
				UE_LOG(LogTemp, Display, TEXT("ONLINE_TEST first server %s"), *Server);
				Next(EOnlineStep::Fight);
			}
			return false;
		case EOnlineStep::Fight:
			if (GS->Phase == EWowMatchPhase::Results)
			{
				Hand.Let(PC);
				const AWowPlayerState* PS = PC->GetPlayerState<AWowPlayerState>();
				Test->AddInfo(FString::Printf(TEXT("PLAYED a match: %d kills, %d deaths, %d points"), PS ? PS->Kills : -1, PS ? PS->Deaths : -1, PS ? PS->MatchScore : -1));
				FScreenshotRequest::RequestScreenshot(TEXT("WowOnlineResults"), true, false);
				Next(EOnlineStep::Results);
				return false;
			}
			Hand.Shoot(PC, Me, World);
			return false;
		case EOnlineStep::Results:
			// The experience reaches the account while the results are shown.
			if (!bAsked && Now - StepBegan > 2.0 && Now >= AskAgain)
			{
				bAsked = true;
				Mine->Refresh(FWowAccountDone::CreateLambda([this, Mine](const FString& Error) {
					const double Waited = FPlatformTime::Seconds() - StepBegan;
					Need(Error.IsEmpty(), TEXT("Reading the account: ") + Error);
					if (!bFailed && Mine->Account().Soldiers.Num() == 1)
					{
						Mine->Call(TEXT("GET"), TEXT("/account"), nullptr, FWowFrontAnswer::CreateLambda([this, Waited](int32, const TSharedPtr<FJsonObject>& A, const FString&) {
							const TArray<TSharedPtr<FJsonValue>>* List = nullptr;
							if (!A.IsValid() || !A->TryGetArrayField(TEXT("characters"), List) || List->Num() != 1)
							{
								Need(false, TEXT("The account's soldier"));
								return;
							}
							const TSharedPtr<FJsonObject> C = (*List)[0]->AsObject();
							Level = C->GetIntegerField(TEXT("level"));
							Xp = C->GetNumberField(TEXT("xp"));
							Money = C->GetNumberField(TEXT("money"));
							if (Level > 1 || Xp > 0.0)
							{
								Test->AddInfo(FString::Printf(TEXT("EARNED: level %d, %.0f experience, %.0f money in the account, %.1f s after the match"), Level, Xp, Money, Waited));
								Next(EOnlineStep::Earned);
								return;
							}
							Need(Waited < 30.0, TEXT("No experience half a minute after the match"));
							bAsked = false;
							AskAgain = FPlatformTime::Seconds() + 1.0;
						}));
					}
				}));
			}
			return false;
		case EOnlineStep::Earned:
			// The server was told to drain: when the results have been shown it ends, and says so.
			if (World->GetNetMode() == NM_Standalone)
			{
				Test->AddInfo(FString::Printf(TEXT("LEFT %s: it drained after the match, %.1f s later"), *FirstServer, Now - StepBegan));
				Next(EOnlineStep::Refused);
				return false;
			}
			Need(Now - StepBegan < 60.0, TEXT("The drained server never ended"));
			return false;
		case EOnlineStep::Refused:
		{
			// (With a machine that starts a server when one is asked for there is no other to knock at.)
			if (FParse::Param(FCommandLine::Get(), TEXT("WowMachine")))
			{
				Next(EOnlineStep::Search);
				return false;
			}
			// The other server, asked for a place by its address alone, then with the ticket used before.
			if (!Failing.IsValid())
			{
				Failing = GEngine->OnNetworkFailure().AddLambda([this](UWorld*, UNetDriver*, ENetworkFailure::Type, const FString& Why) { Failure = Why; });
			}
			const TCHAR* const With[] = {TEXT("no ticket"), TEXT("a used ticket"), TEXT("a made-up ticket")};
			if (!bAsked && Now - StepBegan > 1.0 && World->GetNetMode() == NM_Standalone)
			{
				bAsked = true;
				Failure.Reset();
				const FString Tail = Tried == 0 ? FString() : TEXT("?ticket=") + (Tried == 1 ? Ticket : FString(TEXT("ticket.eyJwIjoieCJ9.c2ln")));
				PC->ClientTravel(FString::Printf(TEXT("127.0.0.1:%d%s?wow_char=%s"), 7787 + 7788 - Port, *Tail, *Soldier.Id), TRAVEL_Absolute);
				return false;
			}
			if (bAsked && !Failure.IsEmpty())
			{
				Test->TestEqual(FString::Printf(TEXT("What a server says to %s"), With[Tried]), Failure, FString(TEXT("online.err_ticket")));
				Test->AddInfo(FString::Printf(TEXT("REFUSED with %s: %s"), With[Tried], *Failure));
				if (++Tried == UE_ARRAY_COUNT(With))
				{
					GEngine->OnNetworkFailure().Remove(Failing);
					Next(EOnlineStep::Search);
					return false;
				}
				Next(EOnlineStep::Refused);
				return false;
			}
			// (While it knocks the world already calls itself a client; let in is a connection of its own.)
			Need(World->GetNetDriver() == nullptr, FString::Printf(TEXT("Let in with %s"), With[Tried]));
			Need(Now - StepBegan < 40.0, FString::Printf(TEXT("No answer to %s"), With[Tried]));
			return false;
		}
		case EOnlineStep::Second:
		{
			// (What it learned in the match is sent some seconds after the match's own pay: the account is read
			// again here, and has no less than it had.)
			if (!bAsked && Now >= AskAgain)
			{
				bAsked = true;
				Mine->Call(TEXT("GET"), TEXT("/account"), nullptr, FWowFrontAnswer::CreateLambda([this](int32, const TSharedPtr<FJsonObject>& A, const FString&) {
					const TArray<TSharedPtr<FJsonValue>>* List = nullptr;
					if (A.IsValid() && A->TryGetArrayField(TEXT("characters"), List) && List->Num() == 1)
					{
						const TSharedPtr<FJsonObject> C = (*List)[0]->AsObject();
						const int32 NewLevel = C->GetIntegerField(TEXT("level"));
						const double NewXp = C->GetNumberField(TEXT("xp"));
						Need(NewLevel > Level || (NewLevel == Level && NewXp >= Xp), TEXT("The account has less than after the match"));
						Level = NewLevel;
						Xp = NewXp;
					}
					bAsked = false;
					AskAgain = FPlatformTime::Seconds() + 1.0;
				}));
			}
			const UWowVitalsComponent* V = Me ? Me->GetVitals() : nullptr;
			if (V && V->GetProgress().Level == Level && FMath::Abs(V->GetProgress().Xp - Xp) < 1.0)
			{
				Test->AddInfo(FString::Printf(TEXT("KEPT: %s has it too: level %d, %.0f experience on the body"), *Server, V->GetProgress().Level, V->GetProgress().Xp));
				FScreenshotRequest::RequestScreenshot(TEXT("WowOnlineSecond"), true, false);
				Next(EOnlineStep::Done);
				return false;
			}
			Need(Now - StepBegan < 20.0, FString::Printf(TEXT("On the second server the soldier has level %d and %.0f experience, not %d and %.0f"),
				V ? V->GetProgress().Level : -1, V ? V->GetProgress().Xp : -1.f, Level, Xp));
			return false;
		}
		case EOnlineStep::Done:
			if (Now - StepBegan < 3.0)
			{
				return false;
			}
			Diary(World);
			return true;
		default:
			return true;
		}
	}

private:
	// The file a player may send us: where they were, and nothing about who or where they are.
	void Diary(UWorld* World)
	{
		const UWowDiary* D = World->GetGameInstance()->GetSubsystem<UWowDiary>();
		FString Text;
		if (!D || !FFileHelper::LoadFileToString(Text, *D->File()))
		{
			Test->AddError(TEXT("There is no diary file"));
			return;
		}
		Test->TestTrue(TEXT("The diary says what was played"), Text.Contains(TEXT("(online), loaded in")) && Text.Contains(TEXT("pictures a second")));
		for (const FString& Never : {FString(TEXT("127.0.0.1")), Soldier.Name, Soldier.Id, Ticket, FString(TEXT("ticket="))})
		{
			Test->TestFalse(TEXT("The diary has nothing about the player"), Text.Contains(Never));
		}
		Test->AddInfo(FString::Printf(TEXT("DIARY %s"), *D->File()));
	}

	void Need(bool bTrue, const FString& What)
	{
		if (!bTrue && !bFailed)
		{
			bFailed = true;
			Test->AddError(What);
		}
	}

	void Next(EOnlineStep To)
	{
		Step = To;
		StepBegan = FPlatformTime::Seconds();
		bAsked = false;
	}

	// A search's answer: ready (go there), or asked about again.
	void Found(int32 Code, const TSharedPtr<FJsonObject>& A, const FString& Error)
	{
		Need(Error.IsEmpty() && A.IsValid(), FString::Printf(TEXT("Finding a match: %d %s"), Code, *Error));
		if (bFailed)
		{
			return;
		}
		FString State;
		A->TryGetStringField(TEXT("state"), State);
		A->TryGetStringField(TEXT("search"), Search);
		if (State != TEXT("ready"))
		{
			Need(State != TEXT("gone"), TEXT("The search was dropped"));
			Next(EOnlineStep::Wait);
			return;
		}
		A->TryGetStringField(TEXT("server"), Server);
		Port = A->GetIntegerField(TEXT("port"));
		Ticket = A->GetStringField(TEXT("ticket"));
		const FString Url = FString::Printf(TEXT("%s:%d?ticket=%s"), *A->GetStringField(TEXT("address")), Port, *Ticket);
		if (APlayerController* PC = OnlineWorld() ? OnlineWorld()->GetFirstPlayerController() : nullptr)
		{
			PC->ClientTravel(Url, TRAVEL_Absolute);
		}
		Next(EOnlineStep::Join);
	}

	FAutomationTestBase* Test;
	EOnlineStep Step = EOnlineStep::SignIn;
	double Began = 0.0;
	double AskAgain = 0.0;
	double StepBegan = 0.0;
	bool bAsked = false;
	bool bFailed = false;
	FSimulatedPlayer Hand;
	FWowSoldier Soldier;
	FString Search;
	FString Server;
	FString FirstServer;
	FString Ticket;
	FString Failure;
	FDelegateHandle Failing;
	int32 Port = 0;
	int32 Tried = 0;
	int32 Level = 0;
	double Xp = 0.0;
	double Money = 0.0;
};

// ---- The account's page, pressed button by button ----

class FWowAccountCommand : public IAutomationLatentCommand
{
public:
	explicit FWowAccountCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		StepBegan = StepBegan > 0.0 ? StepBegan : Now;
		UWorld* World = OnlineWorld();
		UWowAccountSubsystem* A = UWowAccountSubsystem::Of(World);
		if (!A || !World->GetFirstPlayerController())
		{
			return false;
		}
		if (Now - StepBegan > 30.0)
		{
			Test->AddError(FString::Printf(TEXT("The account's page: nothing came of step %d"), Step));
			SWowAccountPage::Toggle(World);
			return true;
		}
		if (Now - StepBegan < 1.0 || FScreenshotRequest::IsScreenshotRequested())
		{
			return false;  // (time for the page to be drawn anew)
		}
		switch (Step)
		{
		case 0:
		{
			// In the menu first, as a player finds it.
			AWowPlayerController* Player = Cast<AWowPlayerController>(World->GetFirstPlayerController());
			if (!bMenu)
			{
				bMenu = true;
				Player->OpenPause();
				if (Player->GetPause())
				{
					Player->GetPause()->Go(EWowPage::Account);
				}
				StepBegan = Now;
				return false;
			}
			if (!bMenuSeen)
			{
				if (A->HasPass() && Find(TEXT("account.code.make")))
				{
					bMenuSeen = true;
					Test->TestTrue(TEXT("The account's page is in the menu"), Player->GetPause() && Player->GetPause()->Where() == EWowPage::Account);
					FScreenshotRequest::RequestScreenshot(TEXT("WowAccountMenu"), true, false);
				}
				return false;
			}
			Player->ClosePause();
			SWowAccountPage::Toggle(World);
			return Next();
		}
		case 1:
			if (A->HasPass() && Find(TEXT("account.code.make")))
			{
				First = A->Account();
				Test->TestTrue(TEXT("A guest at first"), First.bGuest && First.Links.IsEmpty() && First.Age.IsEmpty());
				Test->TestEqual(TEXT("No sign-in is offered before its product is made"), UWowAccountSubsystem::Providers().Num(), 0);
				FScreenshotRequest::RequestScreenshot(TEXT("WowAccountPage"), true, false);
				return Next();
			}
			return false;
		case 2:
			return Press(TEXT("account.code.make"));
		case 3:
			// The code as the page shows it, used once from another device (a request as one would send it).
			Code = Shown([](const FString& T) { return T.Len() == 11 && T[5] == TEXT('-'); });
			if (Code.IsEmpty())
			{
				return false;
			}
			FScreenshotRequest::RequestScreenshot(TEXT("WowAccountCode"), true, false);
			OtherDevice(Code);
			return Next();
		case 4:
			if (OtherId.IsEmpty())
			{
				return false;
			}
			Test->TestEqual(TEXT("The other device opens the same account"), OtherId, First.Id);
			Test->AddInfo(TEXT("MOVED: the code from the page opened the same account from another device's key"));
			return Next();
		case 5:
			if (const TSharedPtr<SWidget> Box = FindType(TEXT("SEditableTextBox")))
			{
				Renamed = FString::Printf(TEXT("صقر %d"), FMath::RandRange(10000, 99999));
				StaticCastSharedPtr<SEditableTextBox>(Box)->SetText(FText::FromString(Renamed));
				return Press(TEXT("account.name.save"));
			}
			return false;
		case 6:
			if (A->Account().Soldiers[0].Name != Renamed)
			{
				return false;
			}
			Test->AddInfo(FString::Printf(TEXT("NAMED %s"), *Renamed));
			return Press(TEXT("account.age.teen"));
		case 7:
			return A->Account().Age == TEXT("teen") ? Press(TEXT("account.copy")) : false;
		case 8:
		{
			const FString File = Shown([](const FString& T) { return T.Contains(TEXT("WorldOfWarriors-my-data")); });
			if (File.IsEmpty())
			{
				return false;
			}
			const FString Path = File.Mid(File.Find(TEXT("/")));
			FString Kept;
			Test->TestTrue(TEXT("The copy is a file with the soldier in it"), FFileHelper::LoadFileToString(Kept, *Path) && Kept.Contains(Renamed));
			IFileManager::Get().Delete(*Path);
			Test->AddInfo(FString::Printf(TEXT("COPIED: %d letters of JSON"), Kept.Len()));
			return Press(TEXT("account.delete"));
		}
		case 9:
			if (!Find(TEXT("account.yes")))
			{
				return false;
			}
			FScreenshotRequest::RequestScreenshot(TEXT("WowAccountDelete"), true, false);
			return Next();
		case 10:
			return Press(TEXT("account.yes"));
		case 11:
			if (Shown([](const FString& T) { return T == FText::FromStringTable(FName(TEXT("WowStrings")), TEXT("account.delete.done")).ToString(); }).IsEmpty())
			{
				return false;
			}
			Test->TestFalse(TEXT("Signed out by the erasing"), A->HasPass());
			FScreenshotRequest::RequestScreenshot(TEXT("WowAccountErased"), true, false);
			return Next();
		case 12:
			SWowAccountPage::Toggle(World);
			A->SignIn(FWowAccountDone::CreateLambda([this](const FString& Error) { Test->TestTrue(TEXT("Signing in afresh"), Error.IsEmpty()); }));
			return Next();
		case 13:
			if (!A->HasPass())
			{
				return false;
			}
			Test->TestNotEqual(TEXT("A new account, nothing left of the old one"), A->Account().Id, First.Id);
			Test->AddInfo(TEXT("ERASED: the same device now opens a new account"));
			return true;
		default:
			return true;
		}
	}

private:
	bool Next()
	{
		++Step;
		StepBegan = FPlatformTime::Seconds();
		return false;
	}

	static FString TextOf(const TSharedRef<SWidget>& W)
	{
		return W->GetType() == TEXT("STextBlock") ? StaticCastSharedRef<STextBlock>(W)->GetText().ToString() : FString();
	}

	// The first widget `Is` says yes to, under `From`.
	static TSharedPtr<SWidget> Under(const TSharedRef<SWidget>& From, TFunctionRef<bool(const TSharedRef<SWidget>&)> Is)
	{
		if (Is(From))
		{
			return From;
		}
		FChildren* Children = From->GetChildren();
		for (int32 I = 0; Children && I < Children->Num(); ++I)
		{
			if (const TSharedPtr<SWidget> Found = Under(Children->GetChildAt(I), Is))
			{
				return Found;
			}
		}
		return nullptr;
	}

	static TSharedPtr<SWidget> Page()
	{
		const TSharedPtr<SViewport> View = FSlateApplication::Get().GetGameViewport();
		TSharedPtr<SWidget> Top = View;
		while (Top.IsValid() && Top->GetParentWidget().IsValid())
		{
			Top = Top->GetParentWidget();
		}
		return Top ? Under(Top.ToSharedRef(), [](const TSharedRef<SWidget>& W) { return W->GetType() == TEXT("SWowAccountPage"); }) : nullptr;
	}

	static TSharedPtr<SWidget> FindType(const TCHAR* Type)
	{
		const TSharedPtr<SWidget> P = Page();
		return P ? Under(P.ToSharedRef(), [Type](const TSharedRef<SWidget>& W) { return W->GetType() == FName(Type); }) : nullptr;
	}

	static FString Shown(TFunctionRef<bool(const FString&)> Is)
	{
		const TSharedPtr<SWidget> P = Page();
		const TSharedPtr<SWidget> W = P ? Under(P.ToSharedRef(), [&Is](const TSharedRef<SWidget>& One) { return Is(TextOf(One)); }) : nullptr;
		return W ? TextOf(W.ToSharedRef()) : FString();
	}

	// The button with these words.
	static TSharedPtr<SWidget> Find(const TCHAR* Key)
	{
		const FString Want = FText::FromStringTable(FName(TEXT("WowStrings")), Key).ToString();
		const TSharedPtr<SWidget> P = Page();
		return P ? Under(P.ToSharedRef(), [&Want](const TSharedRef<SWidget>& W) {
			return W->GetType() == TEXT("SButton") && Under(W, [&Want](const TSharedRef<SWidget>& T) { return TextOf(T) == Want; }).IsValid();
		}) : nullptr;
	}

	// Presses it when it is there (and goes on to the next step); always false, for Update to return.
	bool Press(const TCHAR* Key)
	{
		if (const TSharedPtr<SWidget> B = Find(Key); B && B->IsEnabled())
		{
			StaticCastSharedPtr<SButton>(B)->SimulateClick();
			Next();
		}
		return false;
	}

	void OtherDevice(const FString& Typed)
	{
		const TSharedRef<IHttpRequest, ESPMode::ThreadSafe> R = FHttpModule::Get().CreateRequest();
		R->SetVerb(TEXT("POST"));
		R->SetURL(FPlatformMisc::GetEnvironmentVariable(TEXT("WOW_FRONT_URL")) / TEXT("auth/move"));
		R->SetHeader(TEXT("Content-Type"), TEXT("application/json"));
		FString Secret = FGuid::NewGuid().ToString(EGuidFormats::Digits) + FGuid::NewGuid().ToString(EGuidFormats::Digits);
		// (Typed as a person does: small letters, no dash.)
		R->SetContentAsString(FString::Printf(TEXT("{\"code\": \"%s\", \"secret\": \"%s\", \"platform\": \"android\"}"),
			*Typed.ToLower().Replace(TEXT("-"), TEXT(" ")), *Secret.Left(43)));
		R->OnProcessRequestComplete().BindLambda([this](FHttpRequestPtr, FHttpResponsePtr Reply, bool) {
			TSharedPtr<FJsonObject> J;
			const TSharedPtr<FJsonObject>* Account = nullptr;
			OtherId = TEXT("no answer");
			if (Reply.IsValid() && FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Reply->GetContentAsString()), J) && J->TryGetObjectField(TEXT("account"), Account))
			{
				(*Account)->TryGetStringField(TEXT("id"), OtherId);
			}
		});
		R->ProcessRequest();
	}

	bool bMenu = false;
	bool bMenuSeen = false;
	FAutomationTestBase* Test;
	int32 Step = 0;
	double StepBegan = 0.0;
	FWowAccount First;
	FString Code;
	FString OtherId;
	FString Renamed;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowAccountTest, "WorldOfWarriors.Online.Account",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)

bool FWowAccountTest::RunTest(const FString& /*Parameters*/)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowAccountCommand(this));
	return true;
}

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowOnlineTest, "WorldOfWarriors.Online.Journey",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)

bool FWowOnlineTest::RunTest(const FString& /*Parameters*/)
{
	// (The engine writes each refusal down as an error; here they are what is asked for.)
	// (With a game machine there is no second server standing ready to be refused by.)
	if (!FParse::Param(FCommandLine::Get(), TEXT("WowMachine")))
	{
		AddExpectedError(TEXT("online.err_ticket"), EAutomationExpectedErrorFlags::Contains, 0);
	}
	ADD_LATENT_AUTOMATION_COMMAND(FWowOnlineCommand(this));
	return true;
}

// ---- Players by the dozen (Tools/load_test.sh) ----

// One client among many: it plays on the server it was started on until it is stopped.
class FWowLoadCommand : public IAutomationLatentCommand
{
public:
	virtual bool Update() override
	{
		UWorld* World = OnlineWorld();
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		Began = Began > 0.0 ? Began : FPlatformTime::Seconds();
		if (PC && World->GetNetMode() == NM_Client)
		{
			Hand.Shoot(PC, PC->GetPawn<AWowCharacter>(), World);
		}
		return FPlatformTime::Seconds() - Began > 1200.0;
	}

private:
	FSimulatedPlayer Hand;
	double Began = 0.0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowLoadTest, "WorldOfWarriors.Load.Player",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)

bool FWowLoadTest::RunTest(const FString& /*Parameters*/)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowLoadCommand());
	return true;
}

#endif
