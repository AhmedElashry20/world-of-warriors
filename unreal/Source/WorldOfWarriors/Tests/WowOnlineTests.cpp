// A player's way through the online part, played by a real client against a real backend and two real
// dedicated servers on this Mac (Tools/online_test.sh starts them all): the device's account opened,
// a match found, the ticket taken by the server, an enemy shot, the match's experience given, the
// server left as it drains, and another server found where the soldier has what it earned.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Dom/JsonObject.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "Game/WowServerLink.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Kismet/GameplayStatics.h"
#include "Online/WowAccountSubsystem.h"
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

	enum class EOnlineStep : uint8 { SignIn, Search, Wait, Join, Fight, Results, Earned, Again, Second, Done };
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
				Key(PC, EKeys::LeftMouseButton, false);
				const AWowPlayerState* PS = PC->GetPlayerState<AWowPlayerState>();
				Test->AddInfo(FString::Printf(TEXT("PLAYED a match: %d kills, %d deaths, %d points"), PS ? PS->Kills : -1, PS ? PS->Deaths : -1, PS ? PS->MatchScore : -1));
				FScreenshotRequest::RequestScreenshot(TEXT("WowOnlineResults"), true, false);
				Next(EOnlineStep::Results);
				return false;
			}
			Shoot(PC, Me, World);
			return false;
		case EOnlineStep::Results:
			// The experience reaches the account while the results are shown.
			if (!bAsked && Now - StepBegan > 2.0)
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
							StepBegan = StepBegan - 0.01;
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
				Next(EOnlineStep::Search);
				return false;
			}
			Need(Now - StepBegan < 60.0, TEXT("The drained server never ended"));
			return false;
		case EOnlineStep::Second:
		{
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
			return true;
		default:
			return true;
		}
	}

private:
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

	static void Key(APlayerController* PC, const FKey& K, bool bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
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
		const FString Url = FString::Printf(TEXT("%s:%d?ticket=%s"), *A->GetStringField(TEXT("address")), A->GetIntegerField(TEXT("port")), *A->GetStringField(TEXT("ticket")));
		if (APlayerController* PC = OnlineWorld() ? OnlineWorld()->GetFirstPlayerController() : nullptr)
		{
			PC->ClientTravel(Url, TRAVEL_Absolute);
		}
		Next(EOnlineStep::Join);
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
		// (Short bursts: the kick settles in between.)
		const bool bFire = Best && bSeen && FMath::Fmod(World->GetTimeSeconds(), 0.6) < 0.35;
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

	FAutomationTestBase* Test;
	EOnlineStep Step = EOnlineStep::SignIn;
	double Began = 0.0;
	double StepBegan = 0.0;
	bool bAsked = false;
	bool bFailed = false;
	bool bFiring = false;
	bool bWalking = false;
	FWowSoldier Soldier;
	FString Search;
	FString Server;
	FString FirstServer;
	int32 Level = 0;
	double Xp = 0.0;
	double Money = 0.0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowOnlineTest, "WorldOfWarriors.Online.Journey",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)

bool FWowOnlineTest::RunTest(const FString& /*Parameters*/)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowOnlineCommand(this));
	return true;
}

#endif
