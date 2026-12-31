// The people of the cities, seen and counted (Tools/people.sh runs these):
//   WorldOfWarriors.People.Lineup    those of each city side by side, whole and close, to judge clothes and
//                                    faces by:  -WowPeople="cairo,dubai"
//   WorldOfWarriors.People.Street    a city's own level: pictures at a man's eye level from where most of
//                                    them are in sight, what they cost (frames a second with and without
//                                    them), and whether a shot empties the street.
// The pictures are Saved/Screenshots/*/People_<city>_<n>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "CollisionQueryParams.h"
#include "Components/SceneComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "ShaderCompiler.h"
#include "UnrealClient.h"
#include "World/WowCrowd.h"
#include "World/WowPigeons.h"
#include "World/WowShutters.h"
#include "World/WowTownsfolk.h"

namespace
{
	UWorld* GameWorld()
	{
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			if (Context.WorldType == EWorldType::Game)
			{
				return Context.World();
			}
		}
		return nullptr;
	}

	bool Busy()
	{
		return GShaderCompilingManager && GShaderCompilingManager->IsCompiling();
	}

	struct FShot
	{
		FString Name;
		FVector Eye;
		FVector At;
		float Angle = 60.f;
	};

	// A camera of the test's own, and whether its picture has settled.
	class FEye
	{
	public:
		bool Look(UWorld* World, const FShot& Shot, double Settle)
		{
			APlayerController* PC = World->GetFirstPlayerController();
			if (!PC)
			{
				return false;
			}
			if (!Camera.IsValid())
			{
				Camera = World->SpawnActor<ACameraActor>();
				Camera->GetCameraComponent()->bConstrainAspectRatio = false;
			}
			if (PC->GetViewTarget() != Camera.Get())
			{
				PC->SetViewTarget(Camera.Get());
			}
			if (Name != Shot.Name)
			{
				Name = Shot.Name;
				Camera->SetActorLocationAndRotation(Shot.Eye, (Shot.At - Shot.Eye).Rotation());
				Camera->GetCameraComponent()->SetFieldOfView(Shot.Angle);
				Since = FPlatformTime::Seconds();
				return false;
			}
			if (Busy())
			{
				Since = FPlatformTime::Seconds();
				return false;
			}
			return FPlatformTime::Seconds() - Since > Settle;
		}

	private:
		TWeakObjectPtr<ACameraActor> Camera;
		FString Name;
		double Since = 0.0;
	};
}

// ---- Side by side ------------------------------------------------------------------------------

class FWowPeopleLineup : public IAutomationLatentCommand
{
public:
	explicit FWowPeopleLineup(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Line = TEXT("cairo");
		FParse::Value(FCommandLine::Get(), TEXT("WowPeople="), Line, false);
		Line.TrimQuotes().ParseIntoArray(Cities, TEXT(","));
	}

	virtual bool Update() override
	{
		UWorld* World = GameWorld();
		if (!World || !World->GetFirstPlayerController())
		{
			return false;
		}
		if (Shots.IsEmpty())
		{
			Stand(World);
		}
		if (At >= Shots.Num())
		{
			return !FScreenshotRequest::IsScreenshotRequested();
		}
		if (Eye.Look(World, Shots[At], At == 0 ? 6.0 : 2.5) && !FScreenshotRequest::IsScreenshotRequested())
		{
			FScreenshotRequest::RequestScreenshot(TEXT("People_") + Shots[At].Name, false, false);
			++At;
		}
		return false;
	}

private:
	void Stand(UWorld* World)
	{
		using Wow::People::Work;
		using Wow::Town::Doing;
		static const std::vector<Work> Works = {Work::Passing, Work::Passing, Work::Seller, Work::Passing, Work::Elder, Work::Passing, Work::Passing, Work::Waiter,
			Work::Passing, Work::Passing, Work::Sweeper, Work::Passing, Work::Sitter, Work::Passing, Work::Baker, Work::Passing};
		static const Doing Doings[] = {Doing::Idle, Doing::Talk, Doing::Sell, Doing::Look, Doing::Chat, Doing::Listen, Doing::Idle, Doing::Walk,
			Doing::Wait, Doing::Shop, Doing::Sweep, Doing::Walk, Doing::Tea, Doing::Idle, Doing::Walk, Doing::Talk};
		for (int32 C = 0; C < Cities.Num(); ++C)
		{
			AActor* Stage = World->SpawnActor<AActor>();
			USceneComponent* Root = NewObject<USceneComponent>(Stage);
			Stage->SetRootComponent(Root);
			Root->RegisterComponent();
			UWowCrowd* Crowd = NewObject<UWowCrowd>(Stage);
			Crowd->RegisterComponent();
			const FVector Mid(0.0, C * 2600.0, Floor(World, FVector(0.0, C * 2600.0, 3000.0)));
			if (!Crowd->Dress(Wow::People::Dress(Wow::People::CityOf(TCHAR_TO_UTF8(*Cities[C])), Works, 5), Works))
			{
				Test->AddError(TEXT("no people to draw with"));
			}
			const int32 Half = static_cast<int32>(Works.size()) / 2;
			for (int32 I = 0; I < Crowd->Num(); ++I)
			{
				const bool bBack = I >= Half;
				const FVector Where = Mid + FVector(bBack ? -160.0 : 0.0, (I % Half - (Half - 1) * 0.5) * 95.0 + (bBack ? 45.0 : 0.0), 0.0);
				Crowd->Place(I, Where, static_cast<float>((I * 37) % 40 - 20), Doings[I] == Doing::Walk ? 118.f : 0.f, Doings[I]);
			}
			Crowds.Add(Crowd);
			const FString& N = Cities[C];
			Shots.Add({N + TEXT("_all"), Mid + FVector(620.0, 0.0, 165.0), Mid + FVector(0.0, 0.0, 95.0), 62.f});
			Shots.Add({N + TEXT("_left"), Mid + FVector(215.0, -235.0, 160.0), Mid + FVector(0.0, -235.0, 128.0), 62.f});
			Shots.Add({N + TEXT("_right"), Mid + FVector(215.0, 235.0, 160.0), Mid + FVector(0.0, 235.0, 128.0), 62.f});
		}
	}

	static double Floor(UWorld* World, const FVector& From)
	{
		FHitResult Hit;
		return World->LineTraceSingleByChannel(Hit, From, From - FVector(0.0, 0.0, 6000.0), ECC_Visibility) ? Hit.Location.Z : 0.0;
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FString> Cities;
	TArray<TWeakObjectPtr<UWowCrowd>> Crowds;
	TArray<FShot> Shots;
	FEye Eye;
	int32 At = 0;
};

// ---- In their streets --------------------------------------------------------------------------

class FWowPeopleStreet : public IAutomationLatentCommand
{
public:
	explicit FWowPeopleStreet(FAutomationTestBase* InTest) : Test(InTest)
	{
		FParse::Value(FCommandLine::Get(), TEXT("WowPeopleViews="), Wanted);
		FParse::Value(FCommandLine::Get(), TEXT("WowHour="), Hour);
	}

	virtual bool Update() override
	{
		UWorld* World = GameWorld();
		AWowGameState* State = World ? World->GetGameState<AWowGameState>() : nullptr;
		if (!State || !World->GetFirstPlayerController())
		{
			return false;
		}
		const double Now = FPlatformTime::Seconds();
		if (Phase == 0)
		{
			for (TActorIterator<AWowTownsfolk> It(World); It; ++It)
			{
				Town = *It;
			}
			if (!Test->TestTrue(TEXT("The city has its people (Tools/import_people.py)"), Town.IsValid()))
			{
				return true;
			}
			if (Hour >= 0.f)
			{
				State->MatchHour = Hour;
			}
			Since = Since > 0.0 ? Since : Now;
			if (Now - Since < 4.0)
			{
				return false;    // (they set out)
			}
			Choose(World);
			if (!Test->TestTrue(TEXT("Some of them are in sight from somewhere"), Shots.Num() > 0))
			{
				return true;
			}
			Before = Town->Outside();
			Phase = 1;
		}
		if (Phase == 1)
		{
			// Each view: once it has settled a picture, then the frames counted with them and without.
			if (At >= Shots.Num())
			{
				Phase = 4;
				return false;
			}
			if (Eye.Look(World, Shots[At], At == 0 ? 8.0 : 5.0) && !FScreenshotRequest::IsScreenshotRequested())
			{
				FScreenshotRequest::RequestScreenshot(TEXT("People_") + Shots[At].Name, false, false);
				Phase = 2;
				Count(Now);
			}
			return false;
		}
		if (Phase == 2 || Phase == 3)
		{
			if (Now - CountFrom < 0.7)
			{
				Frames = GFrameCounter;     // (the picture's own hitch, and the change, left out)
				Counted = Now;
				return false;
			}
			if (Now - Counted < 3.0)
			{
				return false;
			}
			const double Rate = static_cast<double>(GFrameCounter - Frames) / (Now - Counted);
			IConsoleVariable* Shown = IConsoleManager::Get().FindConsoleVariable(TEXT("wow.People"));
			if (Phase == 2)
			{
				With = Rate;
				Shown->Set(0);
				Phase = 3;
				Count(Now);
				return false;
			}
			Shown->Set(1);
			if (!bAgain)
			{
				// (Once more with them: the first count of a view may have its loading in it.)
				bAgain = true;
				First = With;
				Without = Rate;
				Phase = 2;
				Count(Now);
				return false;
			}
			bAgain = false;
			Test->AddInfo(FString::Printf(TEXT("VIEW %s: %d in sight, %.1f frames a second with them (%.1f at first), %.1f without; eye %s"), *Shots[At].Name, InSight[At], With, First, Without, *Shots[At].Eye.ToCompactString()));
			++At;
			Phase = 1;
			return false;
		}
		if (Phase == 4)
		{
			// A shot where the most of them are: they run, and the street is left empty.
			ShotAt = Shots[0].At;
			AWowTownsfolk::HeardShot(World, ShotAt);
			Since = Now;
			Near = Close(ShotAt);
			Test->AddInfo(TEXT("SHOT: before it ") + Town->About(ShotAt, 4000.0));
			Phase = 5;
			return false;
		}
		if (Phase == 5)
		{
			const FShot Same = Shots[0];
			Eye.Look(World, Same, 0.0);
			if (Now - Since > 2.2 && !bRunning)
			{
				bRunning = true;
				FScreenshotRequest::RequestScreenshot(TEXT("People_") + Shots[0].Name + TEXT("_shot"), false, false);
			}
			if (Now - Since < 24.0)
			{
				if (Now - Heard > 3.0)
				{
					Heard = Now;
					AWowTownsfolk::HeardShot(World, ShotAt);
				}
				return false;
			}
			FScreenshotRequest::RequestScreenshot(TEXT("People_") + Shots[0].Name + TEXT("_empty"), false, false);
			const int32 Left = Close(ShotAt), Out = Town->Outside();
			Test->AddInfo(FString::Printf(TEXT("SHOT: %d of them within 40 m before it, %d after twenty-four seconds; %d out in the whole city before, %d now"), Near, Left, Before, Out));
			Test->AddInfo(TEXT("SHOT: after it ") + Town->About(ShotAt, 4000.0));
			Test->TestTrue(TEXT("The street empties when there is shooting"), Left * 3 <= Near);
			for (TActorIterator<AWowPigeons> It(World); It; ++It)
			{
				Test->AddInfo(FString::Printf(TEXT("SHOT: %d of %d flocks went up"), It->Risen(), It->Places.Num()));
			}
			for (TActorIterator<AWowShutters> It(World); It; ++It)
			{
				Test->AddInfo(FString::Printf(TEXT("SHOT: %d of %d shutters came down"), It->Down(), It->Fronts.Num()));
			}
			Phase = 6;
			return false;
		}
		return !FScreenshotRequest::IsScreenshotRequested();
	}

private:
	void Count(double Now)
	{
		CountFrom = Now;
		Frames = GFrameCounter;
		Counted = Now;
	}

	int32 Close(const FVector& To) const
	{
		int32 N = 0;
		for (const FVector& P : Town->Seen())
		{
			N += FVector::Dist2D(P, To) < 4000.0;
		}
		return N;
	}

	// The eye stands on a street, a man's height; the best few places are those with the most people before
	// them that nothing hides, near enough to be looked at, and no two views of the same corner.
	void Choose(UWorld* World)
	{
		const TArray<FVector> Folk = Town->Seen();
		struct FTry
		{
			double Score = 0.0;
			int32 Seen = 0;
			FVector Eye, At;
		};
		TArray<FTry> Tries;
		FCollisionQueryParams Q;
		for (const FVector& S : Town->Streets)
		{
			const FVector From = S + FVector(0.0, 0.0, 165.0);
			TArray<FVector> Here;
			for (const FVector& P : Folk)
			{
				const double D = FVector::Dist(P, S);
				if (D > 180.0 && D < 3200.0 && !World->LineTraceTestByChannel(From, P + FVector(0.0, 0.0, 130.0), ECC_Visibility, Q))
				{
					Here.Add(P);
				}
			}
			for (int32 K = 0; K < 24 && Here.Num() > 1; ++K)
			{
				const FVector Way = FRotator(0.0, K * 15.0, 0.0).Vector();
				FTry T;
				T.Eye = From;
				T.At = From + Way * 1000.0 - FVector(0.0, 0.0, 60.0);
				for (const FVector& P : Here)
				{
					const FVector To = (P - S).GetSafeNormal2D();
					if ((To | Way) > 0.80)
					{
						++T.Seen;
						T.Score += FMath::Min(1.0, 700.0 / FVector::Dist(P, S)) * 1.6 + 0.4;
					}
				}
				Tries.Add(T);
			}
		}
		Tries.Sort([](const FTry& A, const FTry& B) { return A.Score > B.Score; });
		for (const FTry& T : Tries)
		{
			if (Shots.Num() >= Wanted)
			{
				break;
			}
			if (Shots.ContainsByPredicate([&T](const FShot& S) { return FVector::Dist2D(S.Eye, T.Eye) < 900.0; }))
			{
				continue;
			}
			Shots.Add({FString::Printf(TEXT("%s_%d"), *Town->City.ToLower(), Shots.Num() + 1), T.Eye, T.At, 72.f});
			InSight.Add(T.Seen);
		}
	}

	FAutomationTestBase* Test = nullptr;
	TWeakObjectPtr<AWowTownsfolk> Town;
	TArray<FShot> Shots;
	TArray<int32> InSight;
	FEye Eye;
	FVector ShotAt = FVector::ZeroVector;
	float Hour = -1.f;
	double Since = -1.0, CountFrom = 0.0, Counted = 0.0, With = 0.0, First = 0.0, Without = 0.0, Heard = 0.0;
	bool bAgain = false;
	uint64 Frames = 0;
	int32 Wanted = 4, At = 0, Phase = 0, Before = 0, Near = 0;
	bool bRunning = false;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowPeopleLineupTest, "WorldOfWarriors.People.Lineup", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowPeopleLineupTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowPeopleLineup(this));
	return true;
}

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowPeopleStreetTest, "WorldOfWarriors.People.Street", EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowPeopleStreetTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowPeopleStreet(this));
	return true;
}

#endif
