// A whole round of the combat operation played by simulated keys, with pictures all the way: out of the
// hall, the commander's words, up the ramp, the seat, the roll, the flight, the ramp opening, the leap, the fall, the dive, the canopy, the
// flare, the landing; then a gun found, the closing circle, and the bots' fight to its end. What
// happened is written to the log (OP lines). Tools/op_test.sh runs it:
//   -WowOp=leap,canopy   pictures only of the steps named so (the round is played all the same)
//   -WowOpFast           the player is sat down at once, and stops after the landing
// The pictures are Saved/Screenshots/*/Op_<step>_<n>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowLootSubsystem.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "Player/WowMovementComponent.h"
#include "ShaderCompiler.h"
#include "UnrealClient.h"
#include "World/WowOpSet.h"
#include "World/WowPlane.h"

using namespace Wow::Drop;

namespace
{
	const TCHAR* PhaseName(Phase P)
	{
		return P == Phase::Plane ? TEXT("aboard") : (P == Phase::FreeFall ? TEXT("falling") : (P == Phase::Chute ? TEXT("under canopy") : TEXT("on the ground")));
	}
}

class FWowOpCommand : public IAutomationLatentCommand
{
public:
	explicit FWowOpCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Named;
		if (FParse::Value(FCommandLine::Get(), TEXT("WowOp="), Named, false))
		{
			Named.ParseIntoArray(Only, TEXT(","));
		}
		bFast = FParse::Param(FCommandLine::Get(), TEXT("WowOpFast"));
	}

	virtual ~FWowOpCommand() override = default;

	virtual bool Update() override
	{
		World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		PC = World ? World->GetFirstPlayerController() : nullptr;
		Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		if (!Me || !GS)
		{
			return false;
		}
		// (The match has run on while the engine found its pace: once more from the start, with all of it
		// loaded already.)
		if (!bAgain)
		{
			bAgain = true;
			First = World;
			World->ServerTravel(TEXT("?Restart"));
			return false;
		}
		if (First == World || !World->HasBegunPlay())
		{
			return false;
		}
		// Nothing happens until everything can be drawn.
		if (!bReady)
		{
			if (!bPaused)
			{
				bPaused = true;
				UWowOpSet::Get();
				UGameplayStatics::SetGamePaused(World, true);
			}
			Warm = GShaderCompilingManager && GShaderCompilingManager->IsCompiling() ? 0 : Warm + 1;
			if (Warm < 60)
			{
				return false;
			}
			UGameplayStatics::SetGamePaused(World, false);
			bReady = true;
			Began = World->GetTimeSeconds();
		}
		if (FScreenshotRequest::IsScreenshotRequested())
		{
			bPictured = true;
			return false;
		}
		Plane = AWowPlane::In(World);
		Move = Cast<UWowMovementComponent>(Me->GetCharacterMovement());
		Now = World->GetTimeSeconds();
		if (Me->DropPhase() != Was)
		{
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  player %s -> %s, %.1f m up, plane at %.2f of its line"), Now - Began, PhaseName(Was), PhaseName(Me->DropPhase()), Move->HeightOverGround(), Plane ? Plane->Share() : -1.0);
			Was = Me->DropPhase();
			PhaseAt = Now;
		}
		// (What a frame really took, whatever the test's own even clock says; those with a picture left out.)
		const double Real = FPlatformTime::Seconds();
		if (LastReal > 0.0 && !bPictured)
		{
			Took.Add(static_cast<float>((Real - LastReal) * 1000.0));
		}
		LastReal = Real;
		bPictured = false;
		Census();
		Ground();
		// Whoever is aboard stays aboard, however the plane goes.
		if (Plane && Me->DropPhase() == Phase::Plane && Plane->Leg() == AWowPlane::ELeg::Fly)
		{
			const Wow::Vec3 At = Plane->ToHold(Me->GetActorLocation());
			const double Off = FMath::Max(FMath::Abs(At.X) - Hold::Half, FMath::Max(Hold::Front - At.Z, At.Z - Hold::Hinge - Hold::RampLong));
			if (Off > 0.3 && Off > Farthest)
			{
				Farthest = FMath::Max(Off * 2.0, 1.0);
				Test->AddError(FString::Printf(TEXT("The player is %.1f m outside the hold (at %.1f %.1f %.1f, plane second %.2f)"), Off, At.X, At.Y, At.Z, Plane->Seconds()));
			}
		}
		if (Step != Told)
		{
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  step %d"), Now - Began, Step);
			Told = Step;
		}
		return Direct();
	}

private:
	void Press(const FKey& K, bool bDown)
	{
		if (bDown == Held.Contains(K))
		{
			return;
		}
		if (bDown) { Held.Add(K); } else { Held.Remove(K); }
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}

	void Free()
	{
		for (const FKey& K : TArray<FKey>(Held.Array()))
		{
			Press(K, false);
		}
	}

	void Next()
	{
		++Step;
		StepAt = Now;
		Shots = 0;
		ShotAt = -1e9;
		bDid = false;
	}

	void Go(int32 To)
	{
		Next();
		Step = To;
	}

	double T() const { return Now - StepAt; }

	// A picture of the step every `Each` seconds, `Most` of them.
	void Strip(const TCHAR* Name, double Each, int32 Most)
	{
		if (Shots >= Most || Now - ShotAt < Each - 1e-3 || (!Only.IsEmpty() && !Only.ContainsByPredicate([Name](const FString& O) { return FString(Name).Contains(O); })))
		{
			return;
		}
		ShotAt = Now;
		FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Op_%s_%02d"), Name, Shots++), true, false);
	}

	// The view from a camera of our own (cm), or from the player's again.
	void Watch(const FVector& From, const FVector& To, float Wide = 60.f)
	{
		if (!Eye.IsValid())
		{
			Eye = World->SpawnActor<ACameraActor>();
			Eye->GetCameraComponent()->bConstrainAspectRatio = false;
		}
		Eye->SetActorLocationAndRotation(From, (To - From).Rotation());
		Eye->GetCameraComponent()->SetFieldOfView(Wide);
		if (PC->GetViewTarget() != Eye.Get())
		{
			PC->SetViewTarget(Eye.Get());
		}
	}

	void Back()
	{
		if (PC->GetViewTarget() != Me)
		{
			PC->SetViewTarget(Me);
		}
	}

	FVector Of(double Ahead, double Right, double Up) const
	{
		return Plane->GetActorTransform().TransformPositionNoScale(FVector(Ahead, Right, Up));
	}

	// Every five seconds: how many are where, how many live, who has a long gun.
	void Census()
	{
		if (Now - ToldAt < 5.0)
		{
			return;
		}
		ToldAt = Now;
		if (Took.Num() > 10)
		{
			Took.Sort();
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  FRAMES %d: half under %.1f ms, nine in ten under %.1f ms"), Now - Began, Took.Num(), Took[Took.Num() / 2], Took[Took.Num() * 9 / 10]);
			Took.Reset();
		}
		int32 In[4] = {0, 0, 0, 0};
		int32 Alive[2] = {0, 0};
		int32 Guns = 0;
		for (TActorIterator<AWowCharacter> It(World); It; ++It)
		{
			const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
			if (!It->IsAlive() || !It->GetController() || !PS)
			{
				continue;
			}
			++In[static_cast<int32>(It->DropPhase())];
			++Alive[FMath::Clamp(PS->Team, 0, 1)];
			const Wow::Loadout* L = It->GetWeapon() ? It->GetWeapon()->GetLoadout() : nullptr;
			Guns += L && !L->PrimaryEmpty() ? 1 : 0;
		}
		int32 Things = 0;
		for (TActorIterator<AWowPickup> It(World); It; ++It)
		{
			++Things;
		}
		MostGuns = FMath::Max(MostGuns, Guns);
		UE_LOG(LogTemp, Display, TEXT("OP %6.2f  phase %d clock %.0f; ground %d, aboard %d, falling %d, canopy %d; alive %d v %d; long guns %d; lying about %d; circle %.0f m state %d %.0f s%s"), Now - Began,
			static_cast<int32>(GS->Phase), GS->Clock, In[0], In[1], In[2], In[3], Alive[0], Alive[1], Guns, Things, GS->ZoneRadius / 100.f, GS->ZoneState, GS->ZoneClock, GS->bZoneHeld ? TEXT(" (held)") : TEXT(""));
		if (Plane && Me->DropPhase() == Phase::Plane)
		{
			const Wow::Vec3 At = Plane->ToHold(Me->GetActorLocation());
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  in the plane at %.2f %.2f %.2f, on %s; plane second %.2f at %s"), Now - Began, At.X, At.Y, At.Z, *GetNameSafe(Me->GetMovementBaseObject()), Plane->Seconds(), *Plane->GetActorLocation().ToCompactString());
		}
	}

	// The small test map ends fifty metres out: a plain under it for those who come down beside it.
	void Ground()
	{
		if (bPlain || Now - Began < 1.0)
		{
			return;
		}
		bPlain = true;
		FHitResult Hit;
		const FVector Out(16000.0, 16000.0, 30000.0);
		if (World->LineTraceSingleByObjectType(Hit, Out, Out - FVector(0.0, 0.0, 60000.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
		{
			return;
		}
		if (AStaticMeshActor* Plain = World->SpawnActorDeferred<AStaticMeshActor>(AStaticMeshActor::StaticClass(), FTransform(FRotator::ZeroRotator, FVector(0.0, 0.0, -56.0), FVector(4000.0, 4000.0, 1.0))))
		{
			Plain->SetMobility(EComponentMobility::Movable);
			Plain->GetStaticMeshComponent()->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube")));
			if (UMaterialInterface* Sand = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/Op/Materials/MI_Op_sand.MI_Op_sand")))
			{
				Plain->GetStaticMeshComponent()->SetMaterial(0, Sand);
			}
			Plain->GetStaticMeshComponent()->SetCollisionProfileName(TEXT("BlockAll"));
			Plain->GetStaticMeshComponent()->SetCollisionObjectType(ECC_WorldStatic);
			Plain->FinishSpawning(FTransform(FRotator::ZeroRotator, FVector(0.0, 0.0, -56.0), FVector(4000.0, 4000.0, 1.0)));
		}
	}

	bool Direct();

	FAutomationTestBase* Test = nullptr;
	TArray<FString> Only;
	bool bFast = false;
	bool bPaused = false;
	bool bReady = false;
	bool bAgain = false;
	TWeakObjectPtr<UWorld> First;
	int32 Warm = 0;
	UWorld* World = nullptr;
	APlayerController* PC = nullptr;
	AWowCharacter* Me = nullptr;
	AWowGameState* GS = nullptr;
	AWowPlane* Plane = nullptr;
	UWowMovementComponent* Move = nullptr;
	TWeakObjectPtr<ACameraActor> Eye;
	TSet<FKey> Held;
	double Began = 0.0;
	double Now = 0.0;
	double StepAt = 0.0;
	double ShotAt = -1e9;
	double PhaseAt = 0.0;
	double ToldAt = -1e9;
	int32 Shots = 0;
	int32 Step = 0;
	int32 Told = -1;
	int32 MostGuns = 0;
	int32 Heard = 0;           // the commander's lines, a bit each
	Talk::Line LineWas = Talk::Nothing;
	double LastReal = 0.0;
	bool bPictured = false;
	TArray<float> Took;
	bool bDid = false;
	bool bPlain = false;
	double Farthest = 0.0;
	Phase Was = Phase::Ground;
	FVector Spot = FVector::ZeroVector;
	FVector Mark = FVector::ZeroVector;
};

bool FWowOpCommand::Direct()
{
	switch (Step)
	{
	case 0:   // In the hall, its door thrown open.
		StepAt = StepAt == 0.0 ? Now : StepAt;
		if (!Plane)
		{
			return T() > 20.0 && !Test->TestTrue(TEXT("There is a plane"), false);
		}
		Strip(TEXT("hall"), 0.55, 4);
		if (T() > 1.9)
		{
			Test->TestTrue(TEXT("The player stands ready in the hall"), Me->DropPhase() == Phase::Plane && Plane->Leg() == AWowPlane::ELeg::Board && Plane->ToHold(Me->GetActorLocation()).Z > Hold::HallFront);
			Go(bFast ? 2 : 20);
		}
		return false;
	case 20:  // Out to the commander, and what he says; he and they from all round.
	{
		double Into = 0.0;
		const Talk::Line Says = Plane->Says(Into);
		const Wow::Vec3 At = Plane->ToHold(Me->GetActorLocation());
		const double Ahead = Plane->GetActorRotation().Yaw;
		if (Says != LineWas)
		{
			LineWas = Says;
			Heard |= Says == Talk::Nothing ? 0 : 1 << Says;
			Shots = 0;
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  the commander's line %d, the player at %.1f %.1f"), Now - Began, static_cast<int32>(Says), At.X, At.Z);
			if (Says == Talk::Where)
			{
				int32 Chiefs = 0;
				for (TActorIterator<AWowCharacter> It(World); It; ++It)
				{
					Chiefs += It->ActorHasTag(AWowPlane::ChiefTag) ? 1 : 0;
				}
				Test->TestEqual(TEXT("One commander stands before them"), Chiefs, 1);
			}
			if (Says == Talk::Job)
			{
				for (TActorIterator<AWowCharacter> It(World); It; ++It)
				{
					if (It->GetController() && *It != Me && It->DropPhase() == Phase::Plane)
					{
						const Wow::Vec3 His = Plane->ToHold(It->GetActorLocation()), Place = Hold::Muster(Plane->OrderOf(*It));
						Test->TestTrue(FString::Printf(TEXT("A soldier hears him from his own place (at %.1f %.1f, his %.1f %.1f)"), His.X, His.Z, Place.X, Place.Z), FMath::Abs(His.X - Place.X) < 0.6 && FMath::Abs(His.Z - Place.Z) < 0.6);
					}
				}
			}
		}
		Press(EKeys::W, At.Z > 20.4);
		PC->SetControlRotation(FRotator(-3.0, Ahead + (At.Z > 24.0 ? 0.0 : FMath::RadiansToDegrees(FMath::Atan2(-At.X, At.Z - Hold::Chief().Z))), 0.0));
		switch (Says)
		{
		case Talk::Where:
			if (Into < 0.8) { Back(); Strip(TEXT("chief_heard"), 0.5, 1); }
			else { Watch(Of(-1925, 75, 62), Of(-1700, 0, 48), 40.f); Strip(TEXT("chief_where"), 0.9, 3); }
			break;
		case Talk::Ground:
			Watch(Of(-1530, 95, 85), Of(-2250, -10, 15), 62.f);
			Strip(TEXT("chief_ground"), 1.6, 3);
			break;
		case Talk::Job:
			if (Into < 3.0) { Watch(Of(-1950, 620, 60), Of(-1900, 0, 5), 62.f); Strip(TEXT("chief_job"), 1.3, 2); }
			else { Back(); Strip(TEXT("chief_job_eye"), 1.2, 4); }
			break;
		case Talk::Storm:
			if (Into < 1.4) { Watch(Of(-2520, -170, 95), Of(-1600, 20, 60), 58.f); Strip(TEXT("chief_storm"), 0.6, 2); }
			else { Go(1); }
			break;
		default:
			Back();
			Strip(TEXT("out"), 0.6, 4);
			break;
		}
		return T() > 40.0 && !Test->TestTrue(TEXT("The commander came to his end"), false);
	}
	case 1:   // The plane from outside: the quarter, the side, behind the ramp.
	{
		const FVector From[] = {Of(2900, 2300, 260), Of(300, 3600, 330), Of(-2100, 700, 190), Of(-1500, -150, 160), Of(1100, 900, 220)};
		const FVector To[] = {Of(0, 0, 330), Of(0, 0, 330), Of(-600, 0, 150), Of(0, 0, 130), Of(420, 480, 330)};
		const int32 I = Shots;
		if (I >= UE_ARRAY_COUNT(From) || T() > 4.0)
		{
			Back();
			Next();
			return false;
		}
		Watch(From[I], To[I], 62.f);
		if (bDid)
		{
			Strip(TEXT("strip"), 0.0, UE_ARRAY_COUNT(From));
			bDid = false;
			Shots = FMath::Max(Shots, I + 1);
		}
		else
		{
			bDid = true;   // (a frame for the view to come)
		}
		return false;
	}
	case 2:   // Round him and up the ramp on foot, once he sends them.
	{
		if (bFast)
		{
			Press(EKeys::F, !bDid);
			bDid = true;
			if (T() > 0.3)
			{
				Test->TestTrue(TEXT("In his seat at once, and the commander sends the others after him"), Plane->ToHold(Me->GetActorLocation()).Z < Hold::Hinge && Plane->IsTold());
				Free();
				Next();
			}
			return false;
		}
		double Into = 0.0;
		const Talk::Line Says = Plane->Says(Into);
		Heard |= Says == Talk::Nothing ? 0 : 1 << Says;
		if (!Plane->IsTold())
		{
			StepAt = Now;
			return false;
		}
		if (!bDid)
		{
			bDid = true;
			Test->TestEqual(TEXT("All six of the commander's lines were said"), Heard, 63);
		}
		const Wow::Vec3 At = Plane->ToHold(Me->GetActorLocation());
		const FRotator Facing = Plane->GetActorRotation();
		// Past him, to the ramp's middle, then straight up it.
		const double Way = At.Z > Hold::Chief().Z - 0.7 ? FMath::RadiansToDegrees(FMath::Atan2(1.5 - At.X, At.Z - Hold::Chief().Z + 1.0)) : At.Z > Hold::Hinge + Hold::RampLong ? FMath::RadiansToDegrees(FMath::Atan2(0.1 - At.X, At.Z - Hold::Hinge - Hold::RampLong + 0.8)) : FMath::Clamp(-At.X * 40.0, -30.0, 30.0);
		PC->SetControlRotation(FRotator(-4.0, Facing.Yaw + Way, 0.0));
		Press(EKeys::W, true);
		Strip(TEXT("walk"), 0.7, 8);
		if (At.Z < 3.2 || T() > 20.0)
		{
			Test->TestTrue(TEXT("The player walked up into the hold"), At.Z < 3.6);
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  in the hold at x %.2f z %.2f after %.1f s"), Now - Began, At.X, At.Z, T());
			Free();
			Next();
		}
		return false;
	}
	case 3:   // To the nearest seat.
	{
		if (bFast)
		{
			Next();
			return false;
		}
		const FRotator Facing = Plane->GetActorRotation();
		PC->SetControlRotation(FRotator(-6.0, Facing.Yaw, 0.0));
		Press(EKeys::D, T() < 1.2);
		Strip(TEXT("seat"), 0.45, 6);
		if (T() > 3.0)
		{
			Free();
			Next();
		}
		return false;
	}
	case 4:   // The hold from inside, everyone on their seats; and then the roll.
	{
		const double Rolling = Plane->Seconds() + RollTime + Approach;
		if (Plane->Leg() == AWowPlane::ELeg::Board)
		{
			if (T() < 6.0)
			{
				Watch(Of(-440, 60, 175), Of(200, -30, 110), 78.f);
				Strip(TEXT("hold"), 1.2, 3);
			}
			else
			{
				Back();
			}
			return T() > 60.0 && !Test->TestTrue(TEXT("The plane left"), false);
		}
		if (Rolling < 1.2)
		{
			Back();
		}
		else if (Rolling < RollTime - 0.4)
		{
			Watch(Spot.IsZero() ? (Spot = Of(5200, 3000, 240)) : Spot, Of(200, 0, 300), Rolling < 5.0 ? 44.f : 40.f);
			Strip(TEXT("roll"), 1.0, 7);
		}
		else
		{
			Back();
			Next();
		}
		return false;
	}
	case 5:   // In the air: from the player's seat, from outside all round, the banked turn onto the line.
	{
		const double S = Plane->Seconds();
		if (S < -Approach + 1.5)
		{
			return false;
		}
		if (S < -Approach + 5.0)
		{
			Back();
			Strip(TEXT("ride"), 1.2, 3);
			Mark.X = 0.0;
			return false;
		}
		if (S < -DoorLead - 1.0)
		{
			if (Mark.X == 0.0) { Shots = 0; Mark.X = 1.0; }
			const int32 K = static_cast<int32>((S + Approach - 5.0) / 2.0);
			const FVector Round[] = {Of(3300, 2600, 420), Of(300, -4300, 900), Of(-3600, 1700, 700), Of(900, 2300, 420), Of(2600, -1500, -700), Of(-500, 3300, 2100)};
			Watch(Round[K % UE_ARRAY_COUNT(Round)], Of(K == 3 ? 400 : 0, K == 3 ? 700 : 0, 300), 58.f);
			Strip(TEXT("fly"), 0.65, 16);
			return false;
		}
		Next();
		return false;
	}
	case 6:   // The ramp opens; the player gets up and walks to it.
	{
		const double S = Plane->Seconds();
		const Wow::Vec3 At = Plane->ToHold(Me->GetActorLocation());
		Back();
		PC->SetControlRotation(FRotator(-7.0, Plane->GetActorRotation().Yaw + 180.0 + FMath::Clamp(At.X * 30.0, -40.0, 40.0), 0.0));
		Press(EKeys::W, S > -DoorLead + 1.0 && At.Z < Hold::Hinge - 0.3);
		Strip(TEXT("ramp"), 0.8, 9);
		if (S >= 0.0)
		{
			Free();
			Test->TestTrue(TEXT("Still aboard at the green light"), Me->DropPhase() == Phase::Plane);
			Next();
		}
		return false;
	}
	case 7:   // The green light: a look down, then the leap, by the key.
		Strip(TEXT("green"), 0.4, 3);
		if (Plane->Share() > (bFast ? 0.12 : 0.16))
		{
			Press(EKeys::F, true);
		}
		if (Me->DropPhase() == Phase::FreeFall)
		{
			Free();
			Next();
		}
		return T() > 25.0 && !Test->TestTrue(TEXT("The player jumped"), false);
	case 8:   // The leap by the player's own view.
		Strip(TEXT("leap"), 0.16, 9);
		if (T() > 1.7)
		{
			Next();
		}
		return false;
	case 9:   // Falling: flat, then a dive, then steering; seen from beside once.
	{
		const double H = Move->HeightOverGround();
		const FVector Side = Me->GetActorRotation().RotateVector(FVector(120.0, 330.0, 40.0));
		PC->SetControlRotation(FRotator(-28.0, PC->GetControlRotation().Yaw, 0.0));
		if (T() < 1.6)
		{
			Watch(Me->GetActorLocation() + Side, Me->GetActorLocation(), 60.f);
			Strip(TEXT("fall_flat"), 0.25, 6);
		}
		else if (T() < 3.6)
		{
			if (!bDid) { Shots = 0; bDid = true; }
			Press(EKeys::W, true);
			if (T() > 2.6) { Back(); } else { Watch(Me->GetActorLocation() + Side, Me->GetActorLocation(), 60.f); }
			Strip(TEXT("fall_dive"), 0.28, 7);
		}
		else
		{
			Press(EKeys::W, false);
			Press(EKeys::D, T() < 4.6);
			Back();
			if (bDid) { Shots = 0; bDid = false; }
			Strip(TEXT("fall_steer"), 0.4, 5);
		}
		if (Me->DropPhase() != Phase::FreeFall)
		{
			Free();
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  opened at %.0f m"), Now - Began, H);
			Next();
		}
		return false;
	}
	case 10:  // The canopy opening, from the player's view and then beside.
		Back();
		Strip(TEXT("canopy"), 0.2, 11);
		if (T() > 2.4)
		{
			Next();
		}
		return false;
	case 11:  // Under it: hanging, a turn each way, from all round.
	{
		const FVector Mid = Me->GetActorLocation() + FVector(0.0, 0.0, 260.0);
		const FRotator Yaw(0.0, Me->GetActorRotation().Yaw, 0.0);
		Press(EKeys::A, T() > 1.0 && T() < 3.0);
		Press(EKeys::D, T() > 3.2 && T() < 5.2);
		if (T() < 6.4)
		{
			const int32 K = static_cast<int32>(T() / 1.05) % 6;
			const FVector Round[] = {FVector(700, 900, 100), FVector(-900, 300, 500), FVector(-850, -350, 250), FVector(200, 60, -380), FVector(-900, 200, 700), FVector(560, -420, -90)};
			Watch(Mid + Yaw.RotateVector(Round[K]), K == 5 ? Me->GetActorLocation() + FVector(0, 0, 60) : Mid + FVector(0.0, 0.0, 90.0), 62.f);
			Strip(TEXT("hang"), 0.52, 12);
		}
		else
		{
			Back();
			PC->SetControlRotation(FRotator(-14.0, PC->GetControlRotation().Yaw, 0.0));
		}
		if (Move->HeightOverGround() < 13.0 || Me->DropPhase() != Phase::Chute)
		{
			Free();
			Next();
		}
		return false;
	}
	case 12:  // The flare and the landing.
	{
		Back();
		const double H = Move->HeightOverGround();
		Press(EKeys::S, H < 7.0 && Me->DropPhase() == Phase::Chute);
		Strip(TEXT("land"), 0.22, 14);
		if (Me->DropPhase() == Phase::Ground && Now - PhaseAt > 1.6)
		{
			Free();
			Test->TestTrue(TEXT("Landed alive"), Me->IsAlive());
			const FVector V = Me->GetVelocity();
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  landed at %s, moving %.1f m/s"), Now - Began, *Me->GetActorLocation().ToString(), V.Size() / 100.0);
			Next();
		}
		return T() > 40.0 && !Test->TestTrue(TEXT("Landed"), false);
	}
	case 13:  // The canopy sinking behind; others still coming down.
	{
		const FVector Behind = Me->GetActorRotation().RotateVector(FVector(-500.0, 760.0, 210.0));
		Watch(Me->GetActorLocation() + Behind, Me->GetActorLocation() + Me->GetActorRotation().RotateVector(FVector(-260.0, 0.0, 60.0)), 70.f);
		Strip(TEXT("shroud"), 0.6, 9);
		if (T() > 5.6)
		{
			Back();
			Step = bFast ? 29 : Step;
			Next();
		}
		return false;
	}
	case 30:  // His own three have come down after him, and come to him.
	{
		TArray<double> Off;
		FVector Sum = Me->GetActorLocation();
		for (TActorIterator<AWowCharacter> It(World); It; ++It)
		{
			if (*It == Me || !It->IsAlive() || It->IsPlayerControlled() || !It->GetController())
			{
				continue;
			}
			const AWowGameMode* Mode = World->GetAuthGameMode<AWowGameMode>();
			if (Mode && Mode->BotLead(It->GetController()) == Me)
			{
				Off.Add(FVector::Dist(It->GetActorLocation(), Me->GetActorLocation()) / 100.0);
				Sum += It->GetActorLocation();
			}
		}
		const FVector Mid = Sum / (Off.Num() + 1);
		Watch(Mid + Me->GetActorRotation().RotateVector(FVector(-620.0, 420.0, 420.0)), Mid, 74.f);
		Strip(TEXT("mates"), 5.0, 6);
		if (T() < 30.0 && Me->IsAlive())
		{
			return false;
		}
		Back();
		Off.Sort();
		FString All;
		for (const double D : Off)
		{
			All += FString::Printf(TEXT(" %.0f"), D);
		}
		UE_LOG(LogTemp, Display, TEXT("OP %6.2f  %d of his own are about, metres off:%s%s"), Now - Began, Off.Num(), *All, Me->IsAlive() ? TEXT("") : TEXT("  (he fell)"));
		if (Me->IsAlive() && Off.Num() > 0)
		{
			Test->TestTrue(TEXT("His own keep near him"), Off[0] < 30.0);
		}
		return true;
	}
	case 14:  // Things on the ground: a picture of the first of each kind, close by.
	{
		static TArray<AWowPickup*> Kinds;
		if (!bDid && Shots == 0)
		{
			Kinds.Reset();
			TSet<int32> Had;
			int32 All = 0, Guns = 0;
			for (TActorIterator<AWowPickup> It(World); It; ++It)
			{
				++All;
				const FWowLootItem& I = It->GetItem();
				Guns += I.Kind == 0 ? 1 : 0;
				const int32 Key = I.Kind == 0 ? 100 + GetTypeHash(I.Weapon) % 1000 : I.Kind * 10 + (I.Kind == 2 || I.Kind == 3 || I.Kind == 9 ? I.Level : 0);
				if (!Had.Contains(Key))
				{
					Had.Add(Key);
					Kinds.Add(*It);
				}
			}
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  %d things lie about, %d of them guns, %d kinds"), Now - Began, All, Guns, Kinds.Num());
			Test->TestTrue(TEXT("Things lie about"), All > 20);
			Test->TestTrue(TEXT("Guns lie about"), Guns > 3);
		}
		if (Shots >= FMath::Min(Kinds.Num(), 14) || T() > 12.0)
		{
			Back();
			Next();
			return false;
		}
		if (AWowPickup* P = Kinds[Shots]; IsValid(P))
		{
			const FVector At = P->GetActorLocation();
			// (From whichever side is open.)
			FVector From = At + FVector(150.0, 60.0, 115.0);
			for (int32 K = 0; K < 8; ++K)
			{
				const FVector Try = At + FRotator(0.0, 45.0 * K, 0.0).RotateVector(FVector(165.0, 0.0, 120.0));
				FHitResult Hit;
				if (!World->LineTraceSingleByObjectType(Hit, At + FVector(0, 0, 20), Try, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
				{
					From = Try;
					break;
				}
			}
			Watch(From, At + FVector(0.0, 0.0, 12.0), 58.f);
			const int32 Before = Shots;
			if (bDid)
			{
				Strip(TEXT("loot"), 0.0, 14);
				Shots = Before + 1;
			}
			bDid = !bDid;
		}
		else
		{
			++Shots;
		}
		return false;
	}
	case 15:  // To the nearest gun, and it is taken by the key.
	{
		const Wow::Loadout* L = Me->GetWeapon() ? Me->GetWeapon()->GetLoadout() : nullptr;
		if (!Me->IsAlive() || !L)
		{
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  the player fell before finding a gun"), Now - Began);
			Step = 16;
			Next();
			return false;
		}
		if (!bDid)
		{
			bDid = true;
			const AWowPickup* Gun = World->GetSubsystem<UWowLootSubsystem>()->NearestGun(Me->GetActorLocation(), 1e6);
			if (!Test->TestTrue(TEXT("There is a gun to find"), Gun != nullptr))
			{
				Next();
				return false;
			}
			Spot = Gun->GetActorLocation();
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  the nearest gun, %s, lies %.0f m off"), Now - Began, *Gun->GetItem().Weapon.ToString(), FVector::Dist2D(Spot, Me->GetActorLocation()) / 100.0);
			// (Walked the last few metres only: the way there is the city's business.)
			const FVector Way = (Me->GetActorLocation() - Spot).GetSafeNormal2D();
			FHitResult Hit;
			FVector From = Spot + Way * 420.0;
			for (int32 K = 0; K < 8; ++K)
			{
				const FVector Try = Spot + FRotator(0.0, 45.0 * K, 0.0).RotateVector(Way) * 420.0;
				if (!World->LineTraceSingleByObjectType(Hit, Spot + FVector(0, 0, 60), Try + FVector(0, 0, 60), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
				{
					From = Try;
					break;
				}
			}
			Me->TeleportTo(From + FVector(0.0, 0.0, Me->GetSimpleCollisionHalfHeight() + 5.0), (Spot - From).Rotation());
		}
		const FVector To = Spot - Me->GetPawnViewLocation();
		PC->SetControlRotation(To.Rotation());
		const double Far = FVector::Dist2D(Spot, Me->GetActorLocation());
		Press(EKeys::W, Far > 95.0 && T() > 0.7);
		Strip(TEXT("gun"), 0.5, 7);
		Press(EKeys::F, Far <= 110.0 && T() > 1.6 && L->PrimaryEmpty());
		if (!L->PrimaryEmpty() || T() > 9.0)
		{
			Test->TestTrue(TEXT("The player picked up a long gun"), !L->PrimaryEmpty());
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  the player holds %s"), Now - Began, *Me->GetWeapon()->GetState().WeaponId.ToString());
			Free();
			Next();
		}
		return false;
	}
	case 16:  // The gun in the hands; then the circle's wall, from the street beside it and from above.
	{
		if (T() < 2.0)
		{
			Back();
			PC->SetControlRotation(FRotator(0.0, PC->GetControlRotation().Yaw, 0.0));
			Strip(TEXT("armed"), 0.9, 2);
			return false;
		}
		const FVector C = GS->ZoneCentre;
		const double R = GS->ZoneRadius;
		const double G = Me->GetActorLocation().Z;
		const int32 K = static_cast<int32>((T() - 2.0) / 0.5);
		const FVector2D Out = FRotator(0.0, 40.0, 0.0).RotateVector(FVector::ForwardVector).GetSafeNormal2D() * 1.0 == FVector::ZeroVector ? FVector2D(1, 0) : FVector2D(FRotator(0.0, 40.0, 0.0).Vector());
		const FVector Edge = FVector(FVector2D(C) + Out * R, G);
		const FVector Along(-Out.Y, Out.X, 0.0);
		if (K == 0) { Watch(Edge - FVector(Out, 0.0) * 1800.0 + Along * 1500.0 + FVector(0, 0, 120), Edge + FVector(0, 0, 500), 80.f); }
		else if (K == 1) { Watch(FVector(FVector2D(C), G + 16000.0) - FVector(Out, 0.0) * R * 1.9, FVector(FVector2D(C), G), 60.f); }
		else if (K == 2) { Watch(FVector(FVector2D(GS->ZoneNextCentre) + Out * GS->ZoneNextRadius, G + 170.0) - FVector(Out, 0.0) * 900.0 + Along * 700.0, FVector(FVector2D(GS->ZoneNextCentre) + Out * GS->ZoneNextRadius, G), 75.f); }
		else { Back(); Next(); return false; }
		if (!bDid)
		{
			bDid = true;
			Shots = 0;
			ShotAt = -1e9;
		}
		if (T() - 2.0 - K * 0.5 > 0.2)
		{
			Strip(TEXT("circle"), 0.5, 3);
		}
		return false;
	}
	case 17:  // The rest is theirs: to the round's end.
	{
		Back();
		Strip(TEXT("fight"), 12.0, 8);
		const bool bOver = GS->Phase == EWowMatchPhase::Results || GS->Phase == EWowMatchPhase::Warmup || Now - Began > 1290.0;     // (the operation itself ends at twenty minutes)
		if (bOver)
		{
			UE_LOG(LogTemp, Display, TEXT("OP %6.2f  the round is over: phase %d, winner %d, at most %d long guns in hands, player %s"), Now - Began, static_cast<int32>(GS->Phase), GS->Winner, MostGuns, Me->IsAlive() ? TEXT("alive") : TEXT("fallen"));
			Test->TestTrue(TEXT("The round came to its end"), GS->Phase != EWowMatchPhase::Playing);
			Test->TestTrue(TEXT("The bots found long guns"), MostGuns > 2);
			// (It once stood still for a whole round: one bot hung on a parapet by his canopy.)
			Test->TestFalse(TEXT("The circle still waits for somebody in the air"), GS->bZoneHeld);
			Test->TestTrue(TEXT("The circle went on"), Now - Began < 400.0 || GS->ZoneState != 0 || GS->ZoneClock < 170.0);
			Next();
		}
		return false;
	}
	default:
		Strip(TEXT("end"), 1.0, 2);
		return T() > 2.5;
	}
}

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowOpTest, "WorldOfWarriors.Op.Round",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowOpTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowOpCommand(this));
	return true;
}

#endif
