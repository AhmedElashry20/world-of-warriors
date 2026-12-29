// Pictures of what the modes put into a city, taken from where a player stands, found out of the level's
// own data so that any city will do (Tools/mode_look.sh):
//   start   the squad standing ready, and the briefing as the player sees it (with ?warmup=120)
//   posts   every place fought for, its flag up, half way or down
//   storm   the closing circle far off, near, at arm's length and from within, with the frame rate
//   drop    a supply drop on its way, landing, smoking
// -WowModeLook=start,posts,storm,drop. The pictures are Saved/Screenshots/*/Mode_<map>_<name>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Core/WowConvert.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "ShaderCompiler.h"
#include "UnrealClient.h"
#include "World/WowPlayArea.h"
#include "World/WowStrongpoint.h"
#include "World/WowSupplyDrop.h"

class FWowModeLookCommand : public IAutomationLatentCommand
{
public:
	explicit FWowModeLookCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Line = TEXT("posts,storm,drop");
		FParse::Value(FCommandLine::Get(), TEXT("WowModeLook="), Line, false);
		Line.TrimQuotes().ParseIntoArray(What, TEXT(","));
		FParse::Value(FCommandLine::Get(), TEXT("WowHour="), Hour);
	}

	virtual bool Update() override
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		AWowGameMode* Mode = World ? World->GetAuthGameMode<AWowGameMode>() : nullptr;
		if (!PC || !GS || !Mode || !World->HasBegunPlay())
		{
			return false;
		}
		const double Now = FPlatformTime::Seconds();
		if (!Camera.IsValid())
		{
			Camera = World->SpawnActor<ACameraActor>();
			Camera->GetCameraComponent()->bConstrainAspectRatio = false;
			Camera->GetCameraComponent()->SetFieldOfView(80.f);
			Since = Now;
		}
		if (GShaderCompilingManager && GShaderCompilingManager->IsCompiling())
		{
			Since = Now;
			return false;
		}
		if (!bPlanned)
		{
			// (The squads are there a moment after the world is.)
			if (Now - Since < 3.0)
			{
				return false;
			}
			bPlanned = true;
			if (Hour >= 0.f)
			{
				GS->MatchHour = Hour;
			}
			Plan(*World, *GS, *Mode);
			Test->TestTrue(TEXT("There is something to picture"), Shots.Num() > 0);
			Since = -1.0;
		}
		if (Index >= Shots.Num())
		{
			return !FScreenshotRequest::IsScreenshotRequested();
		}
		const FShot& Shot = Shots[Index];
		AActor* View = Shot.bOwnEyes && PC->GetPawn() ? static_cast<AActor*>(PC->GetPawn()) : Camera.Get();
		if (PC->GetViewTarget() != View)
		{
			PC->SetViewTarget(View);
		}
		if (Since < 0.0)
		{
			Camera->SetActorLocationAndRotation(Shot.Eye, (Shot.At - Shot.Eye).Rotation());
			if (Shot.Set)
			{
				Shot.Set();
			}
			Since = Now;
			Counted = 0;
			return false;
		}
		if (Now - Since < Shot.Settle - 1.5)
		{
			Counted = GFrameCounter;
			CountFrom = Now;
			return false;
		}
		if (Now - Since < Shot.Settle)
		{
			return false;
		}
		Test->AddInfo(FString::Printf(TEXT("SHOT %s: %.1f frames a second"), *Shot.Name, static_cast<double>(GFrameCounter - Counted) / FMath::Max(Now - CountFrom, 0.001)));
		if (Shot.bPicture)
		{
			FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Mode_%s_%s"), *UWorld::RemovePIEPrefix(World->GetMapName()), *Shot.Name), Shot.bOwnEyes, false);
		}
		++Index;
		Since = -1.0;
		return false;
	}

private:
	struct FShot
	{
		FString Name;
		FVector Eye = FVector::ZeroVector;
		FVector At = FVector::ZeroVector;
		TFunction<void()> Set;
		double Settle = 5.0;
		bool bOwnEyes = false;
		bool bPicture = true;
	};

	static bool Sees(const UWorld& World, const FVector& A, const FVector& B, double* Far = nullptr)
	{
		FHitResult Hit;
		const FCollisionQueryParams Params(SCENE_QUERY_STAT(WowModeLook), false);
		const bool bHit = World.LineTraceSingleByObjectType(Hit, A, B, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), Params);
		if (Far)
		{
			*Far = bHit ? Hit.Distance : FVector::Dist(A, B);
		}
		return !bHit;
	}

	// The clearest way to look at `At` from about `Off` cm, `From` degrees the first asked.
	static FVector Stand(const UWorld& World, const FVector& At, double Off, double From, double High = 165.0)
	{
		FVector Best = At + FRotator(0.0, From, 0.0).Vector() * Off * 0.5 + FVector(0.0, 0.0, High);
		double Worth = -1.0;
		for (int32 K = 0; K < 24; ++K)
		{
			const FVector Dir = FRotator(0.0, From + 15.0 * ((K + 1) / 2) * (K % 2 ? 1.0 : -1.0), 0.0).Vector();
			const FVector Breast = At + FVector(0.0, 0.0, 190.0);
			double Free = 0.0;
			Sees(World, Breast, Breast + Dir * (Off + 60.0), &Free);
			const double W = FMath::Min(Free - 60.0, Off) - 6.0 * K;
			if (W > Worth)
			{
				Worth = W;
				Best = At + Dir * FMath::Clamp(Free - 60.0, 150.0, Off) + FVector(0.0, 0.0, High);
			}
		}
		return Best;
	}

	void Plan(UWorld& World, AWowGameState& GS, AWowGameMode& Mode)
	{
		const AWowPlayArea* Place = AWowPlayArea::In(&World);
		const FVector Mark = Place ? Place->Landmark : FVector::ZeroVector;
		if (What.Contains(TEXT("start")))
		{
			PlanStart(World, Mode);
		}
		if (What.Contains(TEXT("posts")))
		{
			int32 I = 0;
			for (AWowStrongpoint* P : AWowStrongpoint::All(&World))
			{
				// Its flag: ours up, theirs up, one half way down, in turns.
				FWowFlagState F;
				F.Position = P->GetActorLocation();
				F.Owner = I % 2;
				F.Progress = (I % 2 ? 1.f : -1.f) * (I % 3 == 2 ? 0.55f : 1.f);
				GS.Flags.Add(F);
				const FVector At = P->GetActorLocation();
				const double From = P->Ways.Num() > 0 ? (P->Ways[0] - At).Rotation().Yaw : 0.0;
				Shots.Add({FString::Printf(TEXT("post%d_a"), I), Stand(World, At, 1050.0, From), At + FVector(0.0, 0.0, 230.0), nullptr, 6.0});
				if (I < 4)
				{
					Shots.Add({FString::Printf(TEXT("post%d_b"), I), Stand(World, At, 820.0, From + 140.0), At + FVector(0.0, 0.0, 150.0), nullptr, 5.0});
				}
				++I;
			}
		}
		// The longest street there is to look down near the landmark.
		FVector Eye = Mark + FVector(0.0, 0.0, 170.0);
		FVector Down = FVector::ForwardVector;
		double Long = 0.0;
		for (const FVector& P : Place ? Place->Streets : TArray<FVector>())
		{
			if (FVector::Dist2D(P, Mark) > 13000.0)
			{
				continue;
			}
			const FVector From = P + FVector(0.0, 0.0, 150.0);
			for (int32 K = 0; K < 16; ++K)
			{
				double Free = 0.0;
				const FVector Dir = FRotator(0.0, 22.5 * K, 0.0).Vector();
				Sees(World, From, From + Dir * 16000.0, &Free);
				if (Free > Long)
				{
					Long = Free;
					Eye = From;
					Down = Dir;
				}
			}
		}
		if (What.Contains(TEXT("storm")))
		{
			const FVector Look = Eye + Down * 3000.0 + FVector(0.0, 0.0, 420.0);
			Shots.Add({TEXT("storm_none"), Eye, Look, nullptr, 7.0, false, false});
			struct FStage
			{
				const TCHAR* Name;
				double Radius, Before;   // m: the circle, and how far before its face he stands
			};
			AWowGameState* State = &GS;
			for (const FStage& S : {FStage{TEXT("storm_far"), 250.0, 200.0}, FStage{TEXT("storm_comes"), 200.0, 110.0}, FStage{TEXT("storm_near"), 150.0, 45.0}, FStage{TEXT("storm_here"), 110.0, 14.0}, FStage{TEXT("storm_in"), 100.0, -14.0}})
			{
				const FVector Middle = Eye - Down * (S.Radius - S.Before) * 100.0;
				const float Radius = static_cast<float>(S.Radius * 100.0);
				Shots.Add({S.Name, Eye, Look, [State, Middle, Radius]() {
					State->ZoneCentre = Middle;
					State->ZoneRadius = Radius;
					State->ZoneState = 1;
				}, 9.0});
			}
			Shots.Add({TEXT("storm_up"), Mark + FVector(0.0, 0.0, 14000.0) - Down * 21000.0, Mark, [State, Mark]() {
				State->ZoneCentre = Mark;
				State->ZoneRadius = 13000.f;
			}, 8.0});
			Shots.Add({TEXT("storm_gone"), Eye, Look, [State]() { State->ZoneRadius = 0.f; }, 9.0, false, false});
		}
		if (What.Contains(TEXT("drop")))
		{
			UWowSupplySubsystem* Supply = World.GetSubsystem<UWowSupplySubsystem>();
			FVector At;
			const bool bAt = Supply && Supply->FindMark(FVector2D(Eye + Down * FMath::Min(Long * 0.5, 2500.0)), 1800.0, At);
			Test->TestTrue(TEXT("There is somewhere for a supply drop to land"), bAt);
			if (bAt)
			{
				const double Way = (Eye - At).Rotation().Yaw;
				const double Falls = Wow::Supply::Down();
				const auto Let = [this, Supply, At](double Ago) {
					return [this, Supply, At, Ago]() {
						if (Drop.IsValid())
						{
							Drop->Destroy();
						}
						Drop = Supply->LetGo(At, Ago);
					};
				};
				const FVector Near = Stand(World, At, 1500.0, Way);
				Shots.Add({TEXT("drop_high"), Near, At + FVector(0.0, 0.0, 6500.0), Let(Falls - 13.5), 5.0});
				Shots.Add({TEXT("drop_low"), Near, At + FVector(0.0, 0.0, 1100.0), Let(Falls - 6.0), 5.0});
				Shots.Add({TEXT("drop_falls"), Near, At + FVector(0.0, 0.0, 350.0), Let(Falls - 3.4), 4.6});
				Shots.Add({TEXT("drop_down"), Near, At + FVector(0.0, 0.0, 350.0), Let(Falls + 6.0), 5.0});
				Shots.Add({TEXT("drop_close"), Stand(World, At, 420.0, Way + 40.0), At + FVector(0.0, 0.0, 60.0), nullptr, 5.0});
				Shots.Add({TEXT("drop_smoke"), Eye, At + FVector(0.0, 0.0, 900.0), nullptr, 5.0});
			}
		}
	}

	void PlanStart(UWorld& World, AWowGameMode& Mode)
	{
		TArray<AWowCharacter*> Squad;
		FVector Sum = FVector::ZeroVector;
		for (TActorIterator<AWowCharacter> It(&World); It; ++It)
		{
			const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
			if (PS && PS->Team == 0 && It->IsAlive())
			{
				Squad.Add(*It);
				Sum += It->GetActorLocation();
			}
		}
		if (Squad.IsEmpty())
		{
			return;
		}
		const FVector Middle = Sum / Squad.Num() - FVector(0.0, 0.0, 88.0);
		const double Front = Squad.Last()->GetActorRotation().Yaw;
		AWowGameMode* M = &Mode;
		AWowCharacter* One = Squad.Last();
		Shots.Add({TEXT("start_brief"), Middle, Middle, [M, One]() {
			M->Radio(0, TEXT("radio.moving"), -1, One->GetActorLocation(), One->GetController());
			M->Radio(-1, TEXT("radio.zone_next"), 0, One->GetActorLocation());
			M->Radio(0, TEXT("radio.contact"), -1, One->GetActorLocation(), One->GetController());
		}, 4.0, true});
		Shots.Add({TEXT("start_front"), Stand(World, Middle, 620.0, Front + 20.0), Middle + FVector(0.0, 0.0, 95.0), nullptr, 5.0});
		Shots.Add({TEXT("start_side"), Stand(World, Middle, 620.0, Front + 100.0), Middle + FVector(0.0, 0.0, 95.0), nullptr, 5.0});
		Shots.Add({TEXT("start_behind"), Stand(World, Middle, 700.0, Front + 175.0), Middle + FVector(0.0, 0.0, 110.0), nullptr, 5.0});
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FString> What;
	TArray<FShot> Shots;
	TWeakObjectPtr<ACameraActor> Camera;
	TWeakObjectPtr<AWowSupplyDrop> Drop;
	float Hour = -1.f;
	bool bPlanned = false;
	int32 Index = 0;
	double Since = -1.0;
	double CountFrom = 0.0;
	uint64 Counted = 0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowModeLookTest, "WorldOfWarriors.ModeLook.Map",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowModeLookTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowModeLookCommand(this));
	return true;
}

#endif
