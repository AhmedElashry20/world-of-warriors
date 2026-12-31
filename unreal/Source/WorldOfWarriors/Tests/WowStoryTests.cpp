// The story's missions played from the briefing to the car, in their own cities, by somebody who has only
// what a player has: the marker on the screen, the streets, his rifle and the use key. He walks the way
// the bots' map of the ground gives him, turns to whoever he sees and shoots, waits where he is told to
// hold, and says how long every step took, where he fell and where he found no way. Where he is to stay
// unseen he holds his fire, keeps low and goes by what the sentries cannot see, and gets behind something
// when the mark on the screen says that one of them is making him out.
// Tools/story_test.sh runs them:
//   UnrealEditor WorldOfWarriors.uproject "/Game/Maps/Riyadh?game=story?mission=m1_dirah_sunset" -game
//     -ExecCmds="Automation RunTests WorldOfWarriors.Story.Mission; Quit"
#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Misc/App.h"
#include "NavigationPath.h"
#include "NavigationSystem.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "Rules/WowAi.h"
#include "Rules/WowStory.h"
#include "ShaderCompiler.h"
#include "Survival/WowVitalsComponent.h"

class FWowStoryCommand : public IAutomationLatentCommand
{
public:
	explicit FWowStoryCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		const double Real = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Real : Began;
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		AWowPlayerController* PC = World ? Cast<AWowPlayerController>(World->GetFirstPlayerController()) : nullptr;
		const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		if (Real - Began > 900.0)
		{
			Test->AddError(FString::Printf(TEXT("Out of time in step %d (%s), %.0f m from its place"), Step + 1, *Objective.ToString(), Away));
			return Done(PC);
		}
		if (!PC || !GS || GS->StoryState < 0 || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			return false;
		}
		FApp::SetUseFixedTimeStep(true);
		FApp::SetFixedDeltaTime(1.0 / 30.0);
		const double Now = World->GetTimeSeconds();
		const Wow::Story::State State = static_cast<Wow::Story::State>(GS->StoryState);
		if (State == Wow::Story::State::Won)
		{
			Leave(Now);
			Test->AddInfo(FString::Printf(TEXT("WON after %.0f s: fell %d times, brought down %d, tries %d"), Now - PlayBegan, Falls, Downed, Tries));
			return Done(PC);
		}
		if (State == Wow::Story::State::Failed)
		{
			if (!bFailed)
			{
				bFailed = true;
				Leave(Now);
				Test->AddInfo(FString::Printf(TEXT("LOST in step %d (%s): %s"), Step + 1, *Objective.ToString(), *GS->StoryEnd.ToString()));
				Free(PC);
				if (++Tries > 3)
				{
					Test->AddError(TEXT("Three times lost"));
					return Done(PC);
				}
			}
			return false;  // (the game begins it again by itself)
		}
		if (State != Wow::Story::State::Playing)
		{
			bFailed = false;
			Step = -1;
			return false;
		}
		if (GS->StoryStep != Step)
		{
			if (Step < 0)
			{
				PlayBegan = Now;
			}
			else
			{
				Leave(Now);
			}
			Step = GS->StoryStep;
			Objective = GS->StoryObjective;
			StepBegan = Now;
			Way.Reset();
			WayAt = -1.0;
			bHides = false;
			MostNoticed = 0.f;
		}
		AWowCharacter* Me = PC->GetPawn<AWowCharacter>();
		// (Each quarter of the way to being seen: by whom, from how far, and what he was at.)
		if (Me && FMath::FloorToInt(GS->StoryNotice * 4.f) > FMath::FloorToInt(MostNoticed * 4.f))
		{
			const FVector Off = GS->StoryNoticeFrom - Me->GetActorLocation();
			Test->AddInfo(FString::Printf(TEXT("EYES %.0f%% at %.1f s: from %.0f m (%.0f m up), stance %d, going %.1f m/s, shown %.2f, %s, %.0f m from the place"),
				GS->StoryNotice * 100.f, Now - StepBegan, Off.Size2D() / 100.0, Off.Z / 100.0, Me->CurrentPose().Stance, Me->GetVelocity().Size2D() / 100.0,
				Shown(World, Me->FeetLocation()), bHides ? TEXT("hiding") : TEXT("going on"), Away));
		}
		MostNoticed = FMath::Max(MostNoticed, GS->StoryNotice);
		if (!Me || !Me->IsAlive())
		{
			if (bUp)
			{
				bUp = false;
				++Falls;
				Free(PC);
			}
			WayAt = -1.0;
			return false;
		}
		bUp = true;
		Away = FVector::Dist2D(Me->GetActorLocation(), GS->StoryTarget) / 100.0;
		const double Dt = World->GetDeltaSeconds();
		AWowCharacter* Foe = Seen(World, PC, Me);
		Press(PC, EKeys::C, bLow, GS->bStoryUnseen);
		if (GS->bStoryUnseen)
		{
			Press(PC, EKeys::LeftMouseButton, bFire, false);
			Press(PC, EKeys::RightMouseButton, bAim, false);
			Sneak(World, PC, Me, *GS, Now, Dt);
		}
		else if (Foe)
		{
			Fight(PC, Me, Foe, Now, Dt);
		}
		else
		{
			Press(PC, EKeys::LeftMouseButton, bFire, false);
			Press(PC, EKeys::RightMouseButton, bAim, false);
			const UWowWeaponComponent* W = Me->GetWeapon();
			Press(PC, EKeys::R, bReload, W && W->GetState().Ammo < 12 && FMath::Fmod(Now, 1.0) < 0.2);
			Walk(World, PC, Me, GS->StoryTarget, Now, Dt);
		}
		return false;
	}

private:
	// The nearest enemy he can see, in front of him or close by.
	AWowCharacter* Seen(UWorld* World, const AWowPlayerController* PC, const AWowCharacter* Me)
	{
		const AWowPlayerState* Own = PC->GetPlayerState<AWowPlayerState>();
		AWowCharacter* Best = nullptr;
		double Near = FMath::Square(9000.0);
		int32 Living = 0;
		for (TActorIterator<AWowCharacter> It(World); It && Own; ++It)
		{
			const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
			if (*It == Me || !PS || PS->Team == Own->Team)
			{
				continue;
			}
			if (!It->IsAlive())
			{
				if (!Counted.Contains(*It))
				{
					Counted.Add(*It);
					++Downed;
				}
				continue;
			}
			++Living;
			const double D = FVector::DistSquared(It->GetActorLocation(), Me->GetActorLocation());
			if (D >= Near)
			{
				continue;
			}
			FCollisionQueryParams Q;
			Q.AddIgnoredActor(Me);
			Q.AddIgnoredActor(*It);
			FHitResult Block;
			if (!World->LineTraceSingleByChannel(Block, Me->EyeLocation(), It->EyeLocation(), ECC_Visibility, Q))
			{
				Near = D;
				Best = *It;
			}
		}
		return Best;
	}

	void Fight(AWowPlayerController* PC, const AWowCharacter* Me, const AWowCharacter* Foe, double Now, double Dt)
	{
		Press(PC, EKeys::W, bWalk, false);
		Press(PC, EKeys::LeftShift, bRun, false);
		Press(PC, EKeys::F, bUse, false);
		Press(PC, EKeys::RightMouseButton, bAim, true);
		const FRotator To = (Foe->GetActorLocation() + FVector(0.0, 0.0, 25.0) - Me->EyeLocation()).Rotation();
		Turn(PC, To, 320.0 * Dt);
		const FRotator Off = (To - PC->GetControlRotation()).GetNormalized();
		const bool bOn = FMath::Abs(Off.Yaw) < 1.0 && FMath::Abs(Off.Pitch) < 1.0;
		Press(PC, EKeys::LeftMouseButton, bFire, bOn && FMath::Fmod(Now, 0.6) < 0.3);
		const UWowWeaponComponent* W = Me->GetWeapon();
		Press(PC, EKeys::R, bReload, W && W->GetState().Ammo == 0 && FMath::Fmod(Now, 1.0) < 0.2);
		StillAt = Me->GetActorLocation();
		StillFrom = Now;
	}

	// How well the sentries would see somebody crouching at `At`: 0 not at all, 1 from right beside him.
	static double Shown(UWorld* World, const FVector& At)
	{
		double Most = 0.0;
		for (TActorIterator<AWowBotController> It(World); It; ++It)
		{
			const AWowCharacter* Body = Cast<AWowCharacter>(It->GetPawn());
			const AWowPlayerState* PS = Body ? Body->GetPlayerState<AWowPlayerState>() : nullptr;
			if (!Body || !Body->IsAlive() || !PS || PS->Team == 0 || !It->GetBrain())
			{
				continue;
			}
			Wow::Ai::Contact C;
			C.Stance = 1;
			const double Range = Wow::Ai::SightRangeFor(C, It->bNight, It->GetBrain()->SightScale) * 100.0;
			const double D = FVector::Dist(Body->EyeLocation(), At);
			if (D < Range && !World->LineTraceTestByObjectType(Body->EyeLocation(), At + FVector(0.0, 0.0, 100.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
			{
				// (Whoever sneaks sees which way they look: behind their backs little is lost.)
				const double Off = FMath::Abs(FRotator::NormalizeAxis((At - Body->EyeLocation()).Rotation().Yaw - It->GetControlRotation().Yaw));
				const double Cone = FMath::RadiansToDegrees(Wow::Ai::Senses::SightCone * (It->bNight ? Wow::Ai::Senses::NightCone : 1.0));
				const bool bLooks = Off < Cone + 12.0 || D < Wow::Ai::Senses::NoticeRange * 110.0;
				Most = FMath::Max(Most, (1.0 - 0.8 * D / Range) * (bLooks ? 1.0 : 0.25));
			}
		}
		return Most;
	}

	// The way to `To` by a net of spots 2.5 m apart that shows him least; without `To`, to the nearest spot
	// where none of them sees him.
	bool Plan(UWorld* World, const AWowCharacter* Me, const FVector* To, TArray<FVector>& Out) const
	{
		UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
		const ANavigationData* Ground = Nav ? Nav->GetNavDataForProps(Me->GetNavAgentPropertiesRef(), Me->GetNavAgentLocation()) : nullptr;
		if (!Ground)
		{
			return false;
		}
		constexpr double Gap = 250.0;
		const FVector From = Me->FeetLocation();
		const FVector Aim = To ? *To : From;
		const FVector Mid = (From + Aim) * 0.5;
		const int32 Half = FMath::Clamp(FMath::CeilToInt((FVector::Dist2D(From, Aim) * 0.5 + 3500.0) / Gap), 8, 40);
		const int32 Wide = Half * 2 + 1;
		struct FSpot
		{
			FVector At = FVector::ZeroVector;
			double Cost = TNumericLimits<double>::Max();
			double Seen = -1.0;
			int32 Before = -1;
			int8 Known = 0;  // 1 ground there, -1 none
			bool bDone = false;
		};
		TArray<FSpot> Net;
		Net.SetNum(Wide * Wide);
		const auto Look = [&](int32 I) -> FSpot& {
			FSpot& P = Net[I];
			if (P.Known == 0)
			{
				const FVector Want(Mid.X + (I % Wide - Half) * Gap, Mid.Y + (I / Wide - Half) * Gap, FMath::Lerp(From.Z, Aim.Z, 0.5));
				FNavLocation On;
				P.Known = Nav->ProjectPointToNavigation(Want, On, FVector(60.0, 60.0, 500.0), Ground) ? 1 : -1;
				P.At = On.Location;
				P.Seen = P.Known > 0 ? Shown(World, P.At) : 0.0;
			}
			return P;
		};
		typedef TPair<double, int32> FNext;
		const auto Sooner = [](const FNext& A, const FNext& B) { return A.Key < B.Key; };
		TArray<FNext> Open;
		// From the spots about him, those he can walk to straight.
		for (int32 I = 0; I < Net.Num(); ++I)
		{
			const FVector2D Off(Mid.X + (I % Wide - Half) * Gap - From.X, Mid.Y + (I / Wide - Half) * Gap - From.Y);
			FVector Hit;
			if (Off.Size() < Gap * 1.6 && Look(I).Known > 0 && !UNavigationSystemV1::NavigationRaycast(World, From, Net[I].At, Hit))
			{
				Net[I].Cost = Off.Size();
				Open.HeapPush({Net[I].Cost, I}, Sooner);
			}
		}
		int32 End = -1;
		while (!Open.IsEmpty() && End < 0)
		{
			FNext Now;
			Open.HeapPop(Now, Sooner);
			FSpot& P = Net[Now.Value];
			if (P.bDone)
			{
				continue;
			}
			P.bDone = true;
			if (To ? FVector::Dist2D(P.At, Aim) < Gap : P.Seen <= 0.0)
			{
				End = Now.Value;
				break;
			}
			for (int32 Dy = -1; Dy <= 1; ++Dy)
			{
				for (int32 Dx = -1; Dx <= 1; ++Dx)
				{
					const int32 X = Now.Value % Wide + Dx, Y = Now.Value / Wide + Dy;
					if ((!Dx && !Dy) || X < 0 || Y < 0 || X >= Wide || Y >= Wide)
					{
						continue;
					}
					FSpot& N = Look(Y * Wide + X);
					FVector Hit;
					if (N.Known < 0 || N.bDone || UNavigationSystemV1::NavigationRaycast(World, P.At, N.At, Hit))
					{
						continue;
					}
					const double Cost = P.Cost + FVector::Dist2D(P.At, N.At) * (1.0 + 12.0 * N.Seen);
					if (Cost < N.Cost)
					{
						N.Cost = Cost;
						N.Before = Now.Value;
						Open.HeapPush({Cost, Y * Wide + X}, Sooner);
					}
				}
			}
		}
		Out.Reset();
		for (int32 I = End; I >= 0; I = Net[I].Before)
		{
			Out.Insert(Net[I].At, 0);
		}
		return End >= 0;
	}

	// Low, by what they cannot see; behind something when one of them is making him out, until it has
	// lost interest.
	void Sneak(UWorld* World, AWowPlayerController* PC, AWowCharacter* Me, const AWowGameState& GS, double Now, double Dt)
	{
		if (!bHides && GS.StoryNotice > 0.45f && Now > HideAgain)
		{
			bHides = Plan(World, Me, nullptr, Quiet);
			QuietAt = 0;
			HideAgain = Now + 4.0;
		}
		else if (bHides && GS.StoryNotice < 0.05f)
		{
			bHides = false;
			Quiet.Reset();
			WayAt = -1.0;
		}
		if (!bHides && (WayAt < 0.0 || FVector::Dist2D(GS.StoryTarget, WayTo) > 300.0 || (Quiet.IsEmpty() && Now - WayAt > 3.0)))
		{
			WayAt = Now;
			WayTo = GS.StoryTarget;
			QuietAt = 0;
			Plan(World, Me, &GS.StoryTarget, Quiet);
		}
		const FVector Here = Me->GetActorLocation();
		while (Quiet.IsValidIndex(QuietAt) && FVector::Dist2D(Quiet[QuietAt], Here) < 70.0)
		{
			++QuietAt;
		}
		if (bHides && !Quiet.IsValidIndex(QuietAt))
		{
			Press(PC, EKeys::W, bWalk, false);
			StillAt = Here;
			StillFrom = Now;
			return;
		}
		if (!Quiet.IsValidIndex(QuietAt))
		{
			Walk(World, PC, Me, GS.StoryTarget, Now, Dt, true);
			return;
		}
		Press(PC, EKeys::F, bUse, false);
		// Out into somebody's eyes? He waits a while for them to turn.
		const double There = Shown(World, Quiet[QuietAt]);
		if (!bHides && There > 0.3 && There > Shown(World, Me->FeetLocation()) + 0.15)
		{
			WaitFrom = WaitFrom < 0.0 || Now - WaitFrom > 14.0 ? Now : WaitFrom;
			if (Now - WaitFrom < 10.0)
			{
				Press(PC, EKeys::W, bWalk, false);
				StillAt = Here;
				StillFrom = Now;
				return;
			}
		}
		else
		{
			WaitFrom = -1.0;
		}
		Onward(PC, Me, Quiet[QuietAt], false, Now, Dt);
	}

	void Walk(UWorld* World, AWowPlayerController* PC, AWowCharacter* Me, const FVector& To, double Now, double Dt, bool bQuiet = false)
	{
		const FVector Here = Me->GetActorLocation();
		// The use key at the place: planting, freeing the captive. (Held anywhere else it opens doors.)
		Press(PC, EKeys::F, bUse, Away < 3.0);
		if (Away < 1.2)
		{
			Press(PC, EKeys::W, bWalk, false);
			Press(PC, EKeys::LeftShift, bRun, false);
			Turn(PC, FRotator(0.0, PC->GetControlRotation().Yaw + 40.0 * Dt, 0.0), 40.0 * Dt);
			StillAt = Here;
			StillFrom = Now;
			return;
		}
		if (WayAt < 0.0 || Now - WayAt > 3.0 || FVector::Dist2D(To, WayTo) > 300.0)
		{
			WayAt = Now;
			WayTo = To;
			At = 1;
			Way.Reset();
			UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
			FNavLocation On;
			const FVector Goal = Nav && Nav->ProjectPointToNavigation(To, On, FVector(300.0, 300.0, 400.0)) ? On.Location : To;
			const UNavigationPath* Path = Nav ? Nav->FindPathToLocationSynchronously(World, Me->FeetLocation(), Goal, Me) : nullptr;
			if (Path && Path->IsValid())
			{
				Way = Path->PathPoints;
			}
			if ((!Path || !Path->IsValid() || Path->IsPartial()) && NoWay != Step)
			{
				NoWay = Step;
				Test->AddWarning(FString::Printf(TEXT("NO WAY all along to step %d (%s) from %s to %s: %.0f m"), Step + 1, *Objective.ToString(), *Here.ToCompactString(), *To.ToCompactString(), Away));
			}
		}
		while (Way.IsValidIndex(At) && FVector::Dist2D(Way[At], Here) < 70.0)
		{
			++At;
		}
		Onward(PC, Me, Way.IsValidIndex(At) ? Way[At] : To, Away > 12.0 && !bQuiet, Now, Dt);
	}

	// On to `Next`, and over what is in the way.
	void Onward(AWowPlayerController* PC, const AWowCharacter* Me, const FVector& Next, bool bHurry, double Now, double Dt)
	{
		const FVector Here = Me->GetActorLocation();
		Turn(PC, FRotator(0.0, (Next - Here).Rotation().Yaw, 0.0), 260.0 * Dt);
		const double Off = FMath::Abs(FRotator::NormalizeAxis((Next - Here).Rotation().Yaw - PC->GetControlRotation().Yaw));
		Press(PC, EKeys::W, bWalk, Off < 50.0);
		Press(PC, EKeys::LeftShift, bRun, Off < 20.0 && bHurry);
		if (FVector::Dist2D(Here, StillAt) > 60.0)
		{
			StillAt = Here;
			StillFrom = Now;
		}
		// Up against something: over it; and from then on another way.
		const double Still = Now - StillFrom;
		Press(PC, EKeys::SpaceBar, bJump, Still > 1.2 && FMath::Fmod(Still, 1.2) < 0.2);
		if (Still > 8.0 && StuckIn != Step)
		{
			StuckIn = Step;
			Test->AddWarning(FString::Printf(TEXT("STUCK in step %d at %s, %.0f m from its place"), Step + 1, *Here.ToCompactString(), Away));
		}
	}

	static void Turn(AWowPlayerController* PC, const FRotator& To, double Most)
	{
		FRotator Now = PC->GetControlRotation();
		const FRotator Off = (To - Now).GetNormalized();
		Now.Yaw += FMath::Clamp(Off.Yaw, -Most, Most);
		Now.Pitch += FMath::Clamp(Off.Pitch, -Most, Most);
		PC->SetControlRotation(Now);
	}

	static void Press(APlayerController* PC, const FKey& K, bool& bIs, bool bWant)
	{
		if (bIs != bWant)
		{
			bIs = bWant;
			PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bWant ? IE_Pressed : IE_Released, bWant ? 1.f : 0.f));
		}
	}

	void Free(APlayerController* PC)
	{
		Press(PC, EKeys::W, bWalk, false);
		Press(PC, EKeys::LeftShift, bRun, false);
		Press(PC, EKeys::C, bLow, false);
		Press(PC, EKeys::F, bUse, false);
		Press(PC, EKeys::R, bReload, false);
		Press(PC, EKeys::SpaceBar, bJump, false);
		Press(PC, EKeys::LeftMouseButton, bFire, false);
		Press(PC, EKeys::RightMouseButton, bAim, false);
	}

	void Leave(double Now) const
	{
		const FString Eyes = MostNoticed > 0.f ? FString::Printf(TEXT(", made out up to %.0f%%"), MostNoticed * 100.f) : FString();
		Test->AddInfo(FString::Printf(TEXT("STEP %d %s: %.0f s%s"), Step + 1, *Objective.ToString(), Now - StepBegan, *Eyes));
	}

	bool Done(APlayerController* PC)
	{
		if (PC)
		{
			Free(PC);
		}
		FApp::SetUseFixedTimeStep(false);
		return true;
	}

	FAutomationTestBase* Test;
	double Began = -1.0;
	double PlayBegan = 0.0;
	double StepBegan = 0.0;
	int32 Step = -1;
	int32 NoWay = -1;
	int32 StuckIn = -1;
	int32 Falls = 0;
	int32 Downed = 0;
	int32 Tries = 1;
	bool bUp = false;
	bool bFailed = false;
	FName Objective;
	double Away = 0.0;
	TArray<FVector> Way;
	FVector WayTo = FVector::ZeroVector;
	double WayAt = -1.0;
	int32 At = 1;
	FVector StillAt = FVector::ZeroVector;
	double StillFrom = 0.0;
	TSet<TWeakObjectPtr<AWowCharacter>> Counted;
	TArray<FVector> Quiet;
	int32 QuietAt = 0;
	bool bHides = false;
	double HideAgain = 0.0;
	double WaitFrom = -1.0;
	float MostNoticed = 0.f;
	bool bLow = false;
	bool bWalk = false, bRun = false, bUse = false, bReload = false, bJump = false, bFire = false, bAim = false;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowStoryTest, "WorldOfWarriors.Story.Mission",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowStoryTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowStoryCommand(this));
	return true;
}

#endif
