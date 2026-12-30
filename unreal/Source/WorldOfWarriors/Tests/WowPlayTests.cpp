// The open map (Maps/Test, Maps/Riyadh) played by simulated keys: who comes in where, looking which way; walking, running,
// aiming, hitting an enemy, dying and coming back; then a stretch of the bots' own match, with the
// frame rate measured. Run in the game itself, with a picture written to
// Saved/Screenshots (Tools/play_test.sh):
//   UnrealEditor WorldOfWarriors.uproject /Game/Maps/Test -game -ExecCmds="Automation RunTests WorldOfWarriors.Play; Quit"

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Combat/WowWeaponComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "Player/WowMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerStart.h"
#include "InputKeyEventArgs.h"
#include "Kismet/GameplayStatics.h"
#include "InputCoreTypes.h"
#include "Player/WowCharacter.h"
#include "Player/WowLookComponent.h"
#include "Camera/CameraActor.h"
#include "Misc/App.h"
#include "Camera/CameraComponent.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"

namespace
{
	UWorld* PlayedWorld()
	{
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			if ((Context.WorldType == EWorldType::Game || Context.WorldType == EWorldType::PIE) && Context.World())
			{
				return Context.World();
			}
		}
		return nullptr;
	}

	void Key(APlayerController* PC, const FKey& K, bool bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}

	enum class EPlayStep : uint8 { Arrive, Walk, Run, Settle, Fire, Aim, Hunt, Shoot, Fall, Return, Battle };

	constexpr double BattleSeconds = 60.0;
	constexpr double BattleLongest = 150.0;   // (for the bots' first kill: the sides may start far apart)
}

// Steps through the play, one phase after another; true when finished.
class FWowPlayCommand : public IAutomationLatentCommand
{
public:
	explicit FWowPlayCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		const double Now = FPlatformTime::Seconds();
		if (Began < 0.0)
		{
			Began = Now;
		}
		if (Now - Began > 270.0)
		{
			Test->AddError(FString::Printf(TEXT("Timed out in step %d"), static_cast<int32>(Step)));
			return true;
		}
		UWorld* World = PlayedWorld();
		// The map opened afresh: by the time the tests are found the bots have walked off their starts.
		if (!bReopened)
		{
			if (World && World->GetFirstPlayerController())
			{
				bReopened = true;
				Before = World;
				// (With its options: ?game=, ?time=.)
				FString Options;
				for (const FString& Op : World->URL.Op)
				{
					Options += TEXT("?") + Op;
				}
				UGameplayStatics::OpenLevel(World, FName(*UWorld::RemovePIEPrefix(World->GetOutermost()->GetName())), true, Options.RightChop(1));
			}
			return false;
		}
		if (World == Before.Get())
		{
			return false;
		}
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		AWowCharacter* Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		// From here on the player may well be dead.
		if (Step == EPlayStep::Return)
		{
			return Return(World, Me);
		}
		if (Step == EPlayStep::Battle)
		{
			return Battle(World);
		}
		if (!Me)
		{
			return false;  // still loading
		}
		if (!Me->IsAlive())
		{
			// (Nothing left held for the next test.)
			for (const FKey& K : {EKeys::W, EKeys::LeftShift, EKeys::LeftMouseButton, EKeys::RightMouseButton})
			{
				Key(PC, K, false);
			}
			Test->AddError(FString::Printf(TEXT("The player died in step %d, before the test was through"), static_cast<int32>(Step)));
			return true;
		}
		UWowWeaponComponent* Gun = Me->FindComponentByClass<UWowWeaponComponent>();
		if (!Gun)
		{
			Test->AddError(TEXT("The soldier has no weapon component"));
			return true;
		}
		switch (Step)
		{
		case EPlayStep::Arrive:
		{
			TArray<AWowCharacter*> Soldiers;
			for (TActorIterator<AWowCharacter> It(World); It; ++It)
			{
				Soldiers.Add(*It);
			}
			// (Everyone stands ready at his start until the count is over.)
			const AWowGameState* State = World->GetGameState<AWowGameState>();
			if (Soldiers.Num() < 8 || !State || State->bHeld)
			{
				return false;
			}
			for (int32 I = 0; I < Soldiers.Num(); ++I)
			{
				for (int32 J = I + 1; J < Soldiers.Num(); ++J)
				{
					const double Apart = FVector::Dist2D(Soldiers[I]->GetActorLocation(), Soldiers[J]->GetActorLocation());
					Test->TestTrue(FString::Printf(TEXT("Soldiers %d and %d come in apart (%.0f cm)"), I, J, Apart), Apart > 120.0);
				}
			}
			for (const AWowCharacter* S : Soldiers)
			{
				Test->TestTrue(FString::Printf(TEXT("%s has a body to be seen"), *S->GetName()), S->GetLook() && S->GetLook()->IsDressed());
			}
			const APlayerStart* Start = nullptr;
			for (TActorIterator<APlayerStart> It(World); It; ++It)
			{
				if (!Start || It->GetDistanceTo(Me) < Start->GetDistanceTo(Me))
				{
					Start = *It;
				}
			}
			if (Test->TestNotNull(TEXT("The map has player starts"), Start))
			{
				const double Off = FMath::Abs(FRotator::NormalizeAxis(PC->GetControlRotation().Yaw - Start->GetActorRotation().Yaw));
				// (Where a wall is right before a start, he comes in looking down the open way instead.)
				const auto Far = [&](double Yaw) {
					FHitResult Hit;
					FCollisionQueryParams Not(NAME_None, false, Me);
					const FVector Eye = Me->GetActorLocation() + FVector(0.0, 0.0, 70.0);
					return World->LineTraceSingleByChannel(Hit, Eye, Eye + FRotator(0.0, Yaw, 0.0).Vector() * 4000.0, ECC_Visibility, Not) ? static_cast<double>(Hit.Distance) : 4000.0;
				};
				const double There = Far(Start->GetActorRotation().Yaw), Here = Far(PC->GetControlRotation().Yaw);
				Test->TestTrue(FString::Printf(TEXT("The player looks the way the start faces, or down the open way (%.0f degrees off; %.0f m open there, %.0f m here)"), Off, There / 100.0, Here / 100.0),
					Off < 20.0 || Here > FMath::Max(900.0, There - 100.0));
			}
			Test->TestTrue(FString::Printf(TEXT("The weapon table is loaded (%d weapons)"), Gun->GetRowNames().Num()), Gun->GetRowNames().Num() >= 80);
			// Off the way with the most room: his squad stands all round him.
			{
				double Best = -1.0, Turn = PC->GetControlRotation().Yaw;
				for (int32 K = 0; K < 16; ++K)
				{
					const double Yaw = PC->GetControlRotation().Yaw + K * 22.5;
					FHitResult Hit;
					FCollisionQueryParams Mine(SCENE_QUERY_STAT(WowPlayRoom), false, Me);
					const FVector Here = Me->GetActorLocation() + FVector(0.0, 0.0, 10.0);
					const bool bHit = World->SweepSingleByChannel(Hit, Here, Here + FRotator(0.0, Yaw, 0.0).Vector() * 1500.0, FQuat::Identity, ECC_Pawn, FCollisionShape::MakeCapsule(38.f, 80.f), Mine);
					if (const double Room = bHit ? Hit.Time : 1.0; Room > Best + 0.01)
					{
						Best = Room;
						Turn = Yaw;
					}
				}
				PC->SetControlRotation(FRotator(0.0, Turn, 0.0));
			}
			From = Me->GetActorLocation();
			Key(PC, EKeys::W, true);
			Next(EPlayStep::Walk, World);
			return false;
		}
		case EPlayStep::Walk:
		{
			if (World->GetTimeSeconds() - StepAt < 1.0)
			{
				return false;
			}
			Key(PC, EKeys::W, false);
			const double Walked = FVector::DotProduct(Me->GetActorLocation() - From, FRotator(0.0, PC->GetControlRotation().Yaw, 0.0).Vector());
			const UWowMovementComponent* Legs = Cast<UWowMovementComponent>(Me->GetCharacterMovement());
			Test->TestTrue(FString::Printf(TEXT("W walks forward (%.0f cm in a second; at most %.0f cm/s, pushed %.0f, mode %d, now %.0f cm/s, at %s)"), Walked, Legs->GetMaxSpeed(),
				Legs->GetCurrentAcceleration().Size(), static_cast<int32>(Legs->MovementMode.GetValue()), Me->GetVelocity().Size(), *Me->GetActorLocation().ToCompactString()), Walked > 100.0);
			WalkSpeed = Walked;
			From = Me->GetActorLocation();
			Key(PC, EKeys::W, true);
			Key(PC, EKeys::LeftShift, true);
			Next(EPlayStep::Run, World);
			return false;
		}
		case EPlayStep::Run:
		{
			if (World->GetTimeSeconds() - StepAt < 1.0)
			{
				return false;
			}
			Key(PC, EKeys::W, false);
			Key(PC, EKeys::LeftShift, false);
			const double Ran = FVector::Dist2D(Me->GetActorLocation(), From);
			Test->TestTrue(FString::Printf(TEXT("Shift runs faster than walking (%.0f cm in a second against %.0f)"), Ran, WalkSpeed), Ran > WalkSpeed * 1.1);
			Next(EPlayStep::Settle, World);
			return false;
		}
		case EPlayStep::Settle:
			if (World->GetTimeSeconds() - StepAt < 0.7 || Gun->GetState().bEquipping)
			{
				return false;
			}
			// (Taken before the trigger: the picture is of the end of this frame, lit by a flash if there is one.)
			if (!bHipPictured)
			{
				bHipPictured = true;
				FScreenshotRequest::RequestScreenshot(TEXT("WowPlayHip"), true, false);
				return false;
			}
			if (FScreenshotRequest::IsScreenshotRequested())
			{
				return false;
			}
			Ammo = Gun->GetState().Ammo;
			Fov = PC->PlayerCameraManager->GetFOVAngle();
			Key(PC, EKeys::LeftMouseButton, true);
			Next(EPlayStep::Fire, World);
			return false;
		case EPlayStep::Fire:
			if (World->GetTimeSeconds() - StepAt < 0.4)
			{
				return false;
			}
			Key(PC, EKeys::LeftMouseButton, false);
			Test->TestTrue(FString::Printf(TEXT("The trigger fires (%d rounds, then %d)"), Ammo, Gun->GetState().Ammo), Gun->GetState().Ammo < Ammo);
			Key(PC, EKeys::RightMouseButton, true);
			Next(EPlayStep::Aim, World);
			return false;
		case EPlayStep::Aim:
			if (World->GetTimeSeconds() - StepAt < 0.9)
			{
				return false;
			}
			Test->TestTrue(FString::Printf(TEXT("The right button aims (field of view %.0f, then %.0f)"), Fov, PC->PlayerCameraManager->GetFOVAngle()), PC->PlayerCameraManager->GetFOVAngle() < Fov - 2.f);
			FScreenshotRequest::RequestScreenshot(TEXT("WowPlayAim"), true, false);
			Next(EPlayStep::Hunt, World);
			return false;
		case EPlayStep::Hunt:
		{
			// Once the match is on: the player is put ten metres from an enemy it can see (only the walk
			// there is skipped; the shots below go the whole way, from the trigger to the server's hit).
			const AWowGameState* GS = World->GetGameState<AWowGameState>();
			if (!GS || GS->Phase != EWowMatchPhase::Playing || World->GetTimeSeconds() - StepAt < 0.6)
			{
				return false;
			}
			for (TActorIterator<AWowCharacter> It(World); It; ++It)
			{
				if (!It->IsAlive() || TeamOf(*It) == TeamOf(Me))
				{
					continue;
				}
				const FVector There = It->GetActorLocation() - It->GetActorForwardVector() * 1000.0;
				FHitResult Block;
				FCollisionQueryParams Q;
				Q.AddIgnoredActor(Me);
				Q.AddIgnoredActor(*It);
				if (!World->LineTraceSingleByChannel(Block, There + FVector(0, 0, 60), It->GetActorLocation(), ECC_Visibility, Q) && Me->TeleportTo(There, FRotator::ZeroRotator))
				{
					Foe = *It;
					FoeHealth = It->FindComponentByClass<UWowVitalsComponent>()->GetHealth();
					Look(PC, Me);
					Next(EPlayStep::Shoot, World);
					break;
				}
			}
			return false;
		}
		case EPlayStep::Shoot:
		{
			if (!Foe.IsValid())
			{
				Next(EPlayStep::Hunt, World);
				return false;
			}
			Look(PC, Me);
			// (He shoots back, and well: whether the player's shots count is what is asked here, not who wins.)
			Me->FindComponentByClass<UWowVitalsComponent>()->HealTo(100.f);
			const double For = World->GetTimeSeconds() - StepAt;
			Key(PC, EKeys::LeftMouseButton, For > 0.3);
			const float Left = Foe->FindComponentByClass<UWowVitalsComponent>()->GetHealth();
			if (Foe->IsAlive() && For < 12.0)      // (he does not stand still for it: he may have a wall between them a while)
			{
				return false;
			}
			Key(PC, EKeys::LeftMouseButton, false);
			Key(PC, EKeys::RightMouseButton, false);
			Test->TestTrue(FString::Printf(TEXT("Shots hurt an enemy (health %.0f, then %.0f)"), FoeHealth, Left), Left < FoeHealth);
			Test->TestFalse(TEXT("The enemy dies of them"), Foe->IsAlive());
			Next(EPlayStep::Fall, World);
			return false;
		}
		case EPlayStep::Fall:
			// The player's own death, by the same way in as any weapon's.
			Me->FindComponentByClass<UWowVitalsComponent>()->ApplyDamage(1000.f, true, true, nullptr, TEXT("test"));
			Test->TestFalse(TEXT("The player dies at no health"), Me->IsAlive());
			Next(EPlayStep::Return, World);
			return false;
		default:
			return true;
		}
	}

private:
	static int32 TeamOf(const AWowCharacter* C)
	{
		const AWowPlayerState* PS = C ? C->GetPlayerState<AWowPlayerState>() : nullptr;
		return PS ? PS->Team : -1;
	}

	void Look(APlayerController* PC, const AWowCharacter* Me) const
	{
		PC->SetControlRotation((Foe->GetActorLocation() + FVector(0, 0, 25) - Me->GetPawnViewLocation()).Rotation());
	}

	// The body comes back, alive and whole: at a start of its own team, or beside cover with no enemy near
	// (Rules/WowReturns.h: never within 32 m of one; a little less here, for the steps he has taken since).
	bool Return(const UWorld* World, const AWowCharacter* Me)
	{
		const double For = World->GetTimeSeconds() - StepAt;
		if (Me && Me->IsAlive())
		{
			Test->TestTrue(FString::Printf(TEXT("The player comes back after %.1f s"), For), For > 2.0 && For < 6.0);
			Test->TestTrue(TEXT("with full health"), Me->FindComponentByClass<UWowVitalsComponent>()->GetHealth() >= 99.f);
			const FName Tag(*FString::Printf(TEXT("Team%d"), TeamOf(Me)));
			double Near = 1e12;
			for (TActorIterator<APlayerStart> It(World); It; ++It)
			{
				Near = It->PlayerStartTag == Tag ? FMath::Min(Near, FVector::Dist2D(It->GetActorLocation(), Me->GetActorLocation())) : Near;
			}
			double Enemy = 1e12;
			for (TActorIterator<AWowCharacter> It(World); It; ++It)
			{
				Enemy = It->IsAlive() && TeamOf(*It) != TeamOf(Me) ? FMath::Min(Enemy, FVector::Dist2D(It->GetActorLocation(), Me->GetActorLocation())) : Enemy;
			}
			Test->TestTrue(FString::Printf(TEXT("at a start of its own team (%.0f cm off), or far from any enemy (%.0f cm)"), Near, Enemy), Near < 1200.0 || Enemy > 2800.0);
			BattleFrom = GFrameCounter;
			BattleAt = FPlatformTime::Seconds();
			Step = EPlayStep::Battle;
			return false;
		}
		if (For > 10.0)
		{
			Test->AddError(TEXT("The player never came back"));
			return true;
		}
		return false;
	}

	// The bots left to it: they walk, shoot, and die on both sides, and the frames are counted.
	bool Battle(UWorld* World)
	{
		for (TActorIterator<AWowCharacter> It(World); It; ++It)
		{
			if (It->IsPlayerControlled() || !It->IsAlive())
			{
				continue;
			}
			FVector& Last = LastAt.FindOrAdd(*It, It->GetActorLocation());
			const double Stepped = FVector::Dist2D(Last, It->GetActorLocation());
			BotsWalked += Stepped < 500.0 ? Stepped : 0.0;
			Last = It->GetActorLocation();
		}
		Slowest = FMath::Max(Slowest, FApp::GetDeltaTime());
		const double For = FPlatformTime::Seconds() - BattleAt;
		// A bot followed for a few seconds in the middle: a body as others see it, from its front and side.
		APlayerController* PC = World->GetFirstPlayerController();
		if (For > 15.0 && For < 25.0 && PC)
		{
			if (!Watched.IsValid() || !Watched->IsAlive())
			{
				Watched = nullptr;
				for (TActorIterator<AWowCharacter> It(World); It; ++It)
				{
					if (It->IsAlive() && !It->IsPlayerControlled() && It->GetVelocity().Size2D() > 100.0)
					{
						Watched = *It;
						break;
					}
				}
			}
			if (Watched.IsValid())
			{
				if (!Watcher.IsValid())
				{
					Watcher = PC->GetWorld()->SpawnActor<ACameraActor>();
					Watcher->GetCameraComponent()->SetFieldOfView(60.f);
				}
				const FVector At = Watched->GetActorLocation();
				Watcher->SetActorLocation(At + Watched->GetActorForwardVector() * 260.0 + Watched->GetActorRightVector() * 150.0 + FVector(0, 0, 40));
				Watcher->SetActorRotation((At - Watcher->GetActorLocation()).Rotation());
				PC->SetViewTarget(Watcher.Get());
				if (Pictures < 4 && For > 16.0 + Pictures * 2.0)
				{
					FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("WowPlayBody%d"), Pictures++), false, false);
				}
			}
		}
		else if (Watcher.IsValid() && PC)
		{
			PC->SetViewTarget(PC->GetPawn());
			Watcher->Destroy();
		}
		if (!bPictured && For > BattleSeconds * 0.5)
		{
			bPictured = true;
			FScreenshotRequest::RequestScreenshot(TEXT("WowPlayTest"), true, false);
		}
		if (For < BattleSeconds)
		{
			return false;
		}
		int32 BotKills = 0;
		for (TActorIterator<AWowPlayerState> It(World); It; ++It)
		{
			BotKills += It->IsABot() ? It->Kills : 0;
		}
		if (BotKills == 0 && For < BattleLongest)
		{
			return false;
		}
		const double Fps = static_cast<double>(GFrameCounter - BattleFrom) / For;
		Test->AddInfo(FString::Printf(TEXT("FRAMES %.1f a second over %.0f s, the slowest %.1f ms"), Fps, For, Slowest * 1000.0));
		Test->AddInfo(FString::Printf(TEXT("BOTS walked %.0f m together and made %d kills"), BotsWalked / 100.0, BotKills));
		Test->TestTrue(TEXT("The bots walk about"), BotsWalked > 5000.0);
		Test->TestTrue(TEXT("The bots kill"), BotKills > 0);
		return true;
	}

	void Next(EPlayStep To, const UWorld* World)
	{
		Step = To;
		StepAt = World->GetTimeSeconds();
	}

	FAutomationTestBase* Test = nullptr;
	EPlayStep Step = EPlayStep::Arrive;
	double Began = -1.0;
	bool bReopened = false;
	TWeakObjectPtr<UWorld> Before;
	double StepAt = 0.0;
	FVector From = FVector::ZeroVector;
	int32 Ammo = 0;
	double WalkSpeed = 0.0;
	float Fov = 0.f;
	TWeakObjectPtr<AWowCharacter> Foe;
	float FoeHealth = 0.f;
	TMap<TWeakObjectPtr<AWowCharacter>, FVector> LastAt;
	double BotsWalked = 0.0;
	double Slowest = 0.0;
	double BattleAt = 0.0;
	uint64 BattleFrom = 0;
	bool bPictured = false;
	bool bHipPictured = false;
	TWeakObjectPtr<AWowCharacter> Watched;
	TWeakObjectPtr<ACameraActor> Watcher;
	int32 Pictures = 0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowPlayTest, "WorldOfWarriors.Play.Map",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowPlayTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowPlayCommand(this));
	return true;
}

// The player falls twenty times, wherever he has come back to, with the bots' match going on round him:
// every time he is back in a few seconds, on his feet, and nobody at all is left without a body.
class FWowReturnsCommand : public IAutomationLatentCommand
{
public:
	explicit FWowReturnsCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		const double Real = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Real : Began;
		UWorld* World = PlayedWorld();
		const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		if (Real - Began > 240.0)
		{
			Test->AddError(FString::Printf(TEXT("Out of time after %d returns"), Returns));
			return Done();
		}
		if (!GS || !PC || GS->Phase != EWowMatchPhase::Playing || GS->bHeld)
		{
			Gone.Reset();
			DownAt = -1.0;
			return false;
		}
		FApp::SetUseFixedTimeStep(true);
		FApp::SetFixedDeltaTime(1.0 / 30.0);
		const double Now = World->GetTimeSeconds();
		// Everybody in the match: how long he has been without a living body.
		for (TActorIterator<AWowPlayerState> It(World); It; ++It)
		{
			const AWowCharacter* Body = Cast<AWowCharacter>(It->GetPawn());
			if (Body && Body->IsAlive())
			{
				Gone.Remove(*It);
				continue;
			}
			const double Since = Gone.FindOrAdd(*It, Now);
			if (Now - Since > Longest)
			{
				Longest = Now - Since;
				Who = It->GetPlayerName();
			}
		}
		if (Longest > 20.0)
		{
			Test->AddError(FString::Printf(TEXT("%s has had no body for %.0f s (after %d returns of the player's)"), *Who, Longest, Returns));
			return Done();
		}
		AWowCharacter* Me = PC->GetPawn<AWowCharacter>();
		if (!Me || !Me->IsAlive())
		{
			DownAt = DownAt < 0.0 ? Now : DownAt;
			bWasDown = true;
			return false;
		}
		if (bWasDown)
		{
			bWasDown = false;
			UpAt = Now;
			++Returns;
			Slowest = FMath::Max(Slowest, Now - DownAt);
			DownAt = -1.0;
		}
		// (A moment to land; and nobody can be hurt in the first second and a half.)
		if (Now - UpAt < 2.0)
		{
			return false;
		}
		if (UpAt > 0.0 && !bLooked)
		{
			bLooked = true;
			OffFeet += Me->GetCharacterMovement()->IsMovingOnGround() ? 0 : 1;
		}
		if (Returns >= Wanted)
		{
			Test->AddInfo(FString::Printf(TEXT("RETURNED %d times, the slowest after %.1f s; nobody in the match without a body for longer than %.1f s"), Returns, Slowest, Longest));
			Test->TestTrue(TEXT("Never a long wait"), Slowest < 12.0);
			Test->TestEqual(TEXT("Always on his feet"), OffFeet, 0);
			return Done();
		}
		bLooked = false;
		Me->GetVitals()->ApplyDamage(500.f, true, true, nullptr, TEXT("test"));
		return false;
	}

private:
	bool Done()
	{
		FApp::SetUseFixedTimeStep(false);
		return true;
	}

	static constexpr int32 Wanted = 20;
	FAutomationTestBase* Test;
	double Began = -1.0;
	double DownAt = -1.0;
	double UpAt = 0.0;
	double Slowest = 0.0;
	double Longest = 0.0;
	FString Who;
	TMap<TWeakObjectPtr<AWowPlayerState>, double> Gone;
	bool bWasDown = false;
	bool bLooked = true;
	int32 Returns = 0;
	int32 OffFeet = 0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowReturnsTest, "WorldOfWarriors.Play.Returns",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowReturnsTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowReturnsCommand(this));
	return true;
}

#endif
