// The soldier's own moves, by simulated keys in the real game, on a small stage put up over the map
// (so on any map alike): gathering and losing pace, the slide, the ground and up again, over a wall,
// up a ledge, through a window, leaning, the view from behind and where its shots land, being hit,
// a fall, dying and the killer's view of it. The bots stand still but where one is wanted.
// Tools/play_test.sh runs it after the map's own test. For pictures of each move, eight moments of it
// from the side and by the soldier's own eyes (Saved/Screenshots/*/Move_<name>_<n>.png), Tools/moves.sh:
//   -WowMoves=slide,vault   only these    -WowStrips   with the pictures
// On a client of a dedicated server (Tools/net_moves.sh) the server puts the stage up and the soldier in
// his place through the commands below, and how often it had to put the client's moves right is said.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Core/WowConvert.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerStart.h"
#include "HAL/IConsoleManager.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "Player/WowDeathView.h"
#include "Player/WowMovementComponent.h"
#include "Player/WowPlayerController.h"
#include "ShaderCompiler.h"
#include "TimerManager.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"

namespace
{
	enum class EMove : uint8 { Pace, Slide, Prone, Vault, Climb, Over, Window, Lean, Roof, Behind, Hit, Down, Drop, Death };
	const TCHAR* const MoveNames[] = {TEXT("pace"), TEXT("slide"), TEXT("prone"), TEXT("vault"), TEXT("climb"), TEXT("over"), TEXT("window"), TEXT("lean"), TEXT("roof"),
		TEXT("behind"), TEXT("hit"), TEXT("down"), TEXT("drop"), TEXT("death")};

	void Hold(APlayerController* PC, const FKey& K, bool bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}

	// ---- The stage, over the map's middle ----
	// How high over the map's first start (cm), at least: clear of any house of an old town.
	constexpr double StageHigh = 6000.0;
	const FName StageTag(TEXT("WowMoveStage"));

	FVector StageMiddle(UWorld* World)
	{
		// (Asked again and again, and the same for a world: what stands on the ground is measured before the stage is there.)
		static TWeakObjectPtr<UWorld> Of;
		static FVector Middle;
		if (Of.Get() == World)
		{
			return Middle;
		}
		const TActorIterator<APlayerStart> Start(World);
		const FVector Foot = Start ? Start->GetActorLocation().GridSnap(100.0) : FVector::ZeroVector;
		// Among towers it goes over the highest of those that stand within its forty metres.
		double High = StageHigh;
		for (double X = -5000.0; X <= 5000.0; X += 500.0)
		{
			for (double Y = -5000.0; Y <= 5000.0; Y += 500.0)
			{
				FHitResult Roof;
				if (World->LineTraceSingleByObjectType(Roof, Foot + FVector(X, Y, 95000.0), Foot + FVector(X, Y, 0.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
				{
					High = FMath::Max(High, Roof.ImpactPoint.Z - Foot.Z + 2500.0);
				}
			}
		}
		Of = World;
		Middle = Foot + FVector(0.0, 0.0, FMath::GridSnap(High, 100.0));
		return Middle;
	}

	// A box on it: its middle's place ahead and to the right of the stage's own middle, its foot's
	// height, its size (metres).
	void Box(UWorld* World, double Ahead, double Right, double Foot, double Deep, double Wide, double High)
	{
		const FVector Where = StageMiddle(World) + FVector(Ahead, Right, Foot + High * 0.5) * 100.0;
		AStaticMeshActor* A = World->SpawnActor<AStaticMeshActor>(Where, FRotator::ZeroRotator);
		A->SetMobility(EComponentMobility::Movable);
		A->GetStaticMeshComponent()->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube")));
		A->GetStaticMeshComponent()->SetCollisionProfileName(TEXT("BlockAll"));
		A->SetActorScale3D(FVector(Deep, Wide, High));
		// (Not a thing that moves: a client is told where he is in the world, not on it.)
		A->SetMobility(EComponentMobility::Static);
		A->Tags.Add(StageTag);
	}

	void PutUp(UWorld* World)
	{
		Box(World, 0.0, 0.0, -1.0, 80.0, 80.0, 1.0);
		// Lanes, five metres apart, each looked along +X from its own spot at -6 m.
		Box(World, 1.5, -10.0, 0.0, 3.0, 3.0, 1.0);          // a crate
		Box(World, 1.5, -5.0, 0.0, 3.0, 3.0, 1.9);           // a ledge
		Box(World, 0.1, 5.0, 0.0, 0.2, 4.0, 0.95);           // a garden wall
		Box(World, 0.125, 10.0, 0.0, 0.25, 4.0, 0.9);        // a window: under it,
		Box(World, 0.125, 10.0, 2.1, 0.25, 4.0, 0.9);        // over it,
		Box(World, 0.125, 8.65, 0.9, 0.25, 1.3, 1.2);        // and either side
		Box(World, 0.125, 11.35, 0.9, 0.25, 1.3, 1.2);
		Box(World, -6.0, 16.0, 0.0, 6.0, 0.4, 3.0);          // a wall to lean into
		Box(World, -32.0, 32.0, 0.0, 6.0, 6.0, 15.0);        // a roof to leap off
	}

	// The bots out of it, but one that is wanted.
	void HoldStill(UWorld* World, const AActor* Wanted, bool bFights)
	{
		for (TActorIterator<AWowBotController> It(World); It; ++It)
		{
			APawn* P = It->GetPawn();
			const bool bWanted = P && P == Wanted;
			It->SetActorTickEnabled(bWanted && bFights);
			if (P)
			{
				P->SetActorHiddenInGame(!bWanted);
				P->SetActorEnableCollision(bWanted);
				P->GetMovementComponent()->SetComponentTickEnabled(bWanted);
			}
		}
	}

	void PutThere(APawn* Me, double Ahead, double Right, double Up)
	{
		Cast<ACharacter>(Me)->GetCharacterMovement()->StopMovementImmediately();
		Me->TeleportTo(StageMiddle(Me->GetWorld()) + FVector(Ahead, Right, Up + 0.92) * 100.0, FRotator::ZeroRotator, false, true);
		if (AWowCharacter* Him = Up > 10.0 ? Cast<AWowCharacter>(Me) : nullptr)
		{
			Him->GiveCanopy();  // (on the roof: as one who came by the plane)
		}
	}

	// Asked of the server by the test's client.
	FAutoConsoleCommandWithWorldAndArgs StageCommand(TEXT("wow.test.stage"), TEXT("Development: puts the moves test's stage up on this server and keeps its bots still"),
		FConsoleCommandWithWorldAndArgsDelegate::CreateLambda([](const TArray<FString>&, UWorld* World) {
			if (World && World->GetNetMode() == NM_DedicatedServer)
			{
				PutUp(World);
				FTimerHandle Handle;
				World->GetTimerManager().SetTimer(Handle, FTimerDelegate::CreateLambda([World]() { HoldStill(World, nullptr, false); }), 0.1f, true, 0.f);
			}
		}));
	FAutoConsoleCommandWithWorldAndArgs PlaceCommand(TEXT("wow.test.put"), TEXT("Development: puts the players on this server at a place on that stage (ahead, right, up in metres)"),
		FConsoleCommandWithWorldAndArgsDelegate::CreateLambda([](const TArray<FString>& Args, UWorld* World) {
			for (TActorIterator<APlayerController> It(World); It && World->GetNetMode() == NM_DedicatedServer && Args.Num() == 3; ++It)
			{
				if (APawn* P = It->GetPawn())
				{
					PutThere(P, FCString::Atod(*Args[0]), FCString::Atod(*Args[1]), FCString::Atod(*Args[2]));
				}
			}
		}));
}

class FWowMoveCommand : public IAutomationLatentCommand
{
public:
	explicit FWowMoveCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Only;
		FParse::Value(FCommandLine::Get(), TEXT("WowMoves="), Only, false);
		TArray<FString> Asked;
		Only.ParseIntoArray(Asked, TEXT(","));
		for (int32 I = 0; I < UE_ARRAY_COUNT(MoveNames); ++I)
		{
			if (Asked.IsEmpty() || Asked.Contains(MoveNames[I]))
			{
				Moves.Add(static_cast<EMove>(I));
			}
		}
		bStrips = FParse::Param(FCommandLine::Get(), TEXT("WowStrips"));
		bEyes = FParse::Param(FCommandLine::Get(), TEXT("WowEyes"));
	}

	virtual bool Update() override
	{
		const double Real = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Real : Began;
		if (Real - Began > 420.0)
		{
			Test->AddError(FString::Printf(TEXT("Timed out in the move %s"), Moves.IsValidIndex(Index) ? MoveNames[static_cast<int32>(Moves[Index])] : TEXT("-")));
			return Done();
		}
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		AWowPlayerController* PC = World ? Cast<AWowPlayerController>(World->GetFirstPlayerController()) : nullptr;
		AWowCharacter* Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		if (!Me || FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		if (Index >= Moves.Num())
		{
			return Done();
		}
		if (Floor.IsValid() && Moves[Index] != EMove::Death && !Me->IsAlive())
		{
			if (At < 0.0)
			{
				return false;  // (shot by the map's own fight before the move began: when he is back)
			}
			Test->AddError(FString::Printf(TEXT("The player died in the move %s"), MoveNames[static_cast<int32>(Moves[Index])]));
			return Done();
		}
		const AWowGameState* GS = World->GetGameState<AWowGameState>();
		if (!Floor.IsValid())
		{
			// (Shots count once the match is on.)
			if (!GS || GS->Phase != EWowMatchPhase::Playing || !Me->IsAlive() || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
			{
				return false;
			}
			Build(World, PC);
			if (World->GetNetMode() == NM_Standalone)
			{
				FApp::SetUseFixedTimeStep(true);
				FApp::SetFixedDeltaTime(1.0 / 60.0);
			}
			return false;
		}
		if (World->GetNetMode() != NM_Client)
		{
			HoldStill(World, Foe.Get(), bFoeFights);
		}
		const double Now = World->GetTimeSeconds();
		if (const AWowGameState* State = World->GetGameState<AWowGameState>(); !State || State->bHeld)
		{
			return false;      // (everyone stands ready until the count is over)
		}
		if (At < 0.0)
		{
			Start(PC, Me);
			At = Now;
			bThere = World->GetNetMode() != NM_Client;
			return false;
		}
		if (!bThere)
		{
			// Until the server's word that he stands there has come, and he stands still.
			bThere = Now - At > 1.5;
			At = bThere ? Now : At;
			Righted = Cast<UWowMovementComponent>(Me->GetCharacterMovement())->GetCorrections();
			return false;
		}
		const double T = Now - At;
		if (bStrips)
		{
			Picture(World, PC, Me, T);
		}
		const bool bThrough = Step(World, PC, Me, T);
		if (bThrough && World->GetNetMode() == NM_Client)
		{
			const int32 Now2 = Cast<UWowMovementComponent>(Me->GetCharacterMovement())->GetCorrections();
			Test->AddInfo(FString::Printf(TEXT("NET %s: put right %d times"), MoveNames[static_cast<int32>(Moves[Index])], Now2 - Righted));
			Test->TestTrue(FString::Printf(TEXT("%s: the server agrees with the client's moves"), MoveNames[static_cast<int32>(Moves[Index])]), Now2 - Righted <= 2);
		}
		if (bThrough)
		{
			for (const FKey& K : {EKeys::W, EKeys::A, EKeys::D, EKeys::LeftShift, EKeys::C, EKeys::Z, EKeys::SpaceBar, EKeys::Q, EKeys::E, EKeys::LeftMouseButton, EKeys::RightMouseButton})
			{
				Hold(PC, K, false);
			}
			PC->SetThirdPerson(false);
			++Index;
			At = -1.0;
			Shot = 0;
			Phase = 0;
			Foe = nullptr;
		}
		return false;
	}

private:
	bool Done()
	{
		FApp::SetUseFixedTimeStep(false);
		for (const TWeakObjectPtr<AActor>& A : Stage)
		{
			if (A.IsValid())
			{
				A->Destroy();
			}
		}
		return true;
	}

	void Build(UWorld* World, APlayerController* PC)
	{
		Base = StageMiddle(World);
		PutUp(World);
		for (TActorIterator<AActor> It(World); It; ++It)
		{
			if (It->ActorHasTag(StageTag))
			{
				Stage.Add(*It);
			}
		}
		Floor = Stage[0];
		if (World->GetNetMode() == NM_Client)
		{
			PC->ServerExec(TEXT("wow.test.stage"));
			// (Only what the player does by himself: nobody shoots or falls here.)
			Moves.RemoveAll([](EMove M) { return M >= EMove::Behind; });
		}
	}

	void Start(APlayerController* PC, AWowCharacter* Me)
	{
		double Right = 0.0;
		double Ahead = -6.0;
		switch (Moves[Index])
		{
		case EMove::Vault: Right = -10.0; Ahead = -3.0; break;
		case EMove::Climb: Right = -5.0; Ahead = -3.0; break;
		case EMove::Over: Right = 5.0; Ahead = -3.0; break;
		case EMove::Window: Right = 10.0; Ahead = -3.0; break;
		case EMove::Pace: case EMove::Slide: Right = -16.0; Ahead = -15.0; break;
		case EMove::Behind: case EMove::Hit: case EMove::Death: Right = -20.0; Ahead = -10.0; break;
		case EMove::Roof: Right = 32.0; Ahead = -32.0; break;
		default: Right = -16.0; break;
		}
		Put(PC, Me, Ahead, Right, Moves[Index] == EMove::Roof ? 15.0 : 0.0);
		if (UWowVitalsComponent* V = Me->GetVitals(); Me->HasAuthority() && V && V->HasSheet() && Me->IsAlive())
		{
			V->Treated(true);
			V->HealTo(100.f);
		}
		Hits = 0;
		Hurts = 0;
	}

	void Put(APlayerController* PC, AWowCharacter* Me, double Ahead, double Right, double Up)
	{
		if (Me->GetNetMode() == NM_Client)
		{
			PC->ServerExec(FString::Printf(TEXT("wow.test.put %.2f %.2f %.2f"), Ahead, Right, Up));
		}
		else
		{
			PutThere(Me, Ahead, Right, Up);
		}
		PC->SetControlRotation(FRotator::ZeroRotator);
	}

	AWowCharacter* Enemy(UWorld* World, const AWowCharacter* Me) const
	{
		const AWowPlayerState* Mine = Me->GetPlayerState<AWowPlayerState>();
		for (TActorIterator<AWowCharacter> It(World); It; ++It)
		{
			const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
			if (*It != Me && It->IsAlive() && PS && Mine && PS->Team != Mine->Team)
			{
				// (Whole again: the one shot in the move before would bleed to death in this one.)
				if (World->GetNetMode() != NM_Client)
				{
					It->GetVitals()->SetCharacter(Wow::NewCharacter(Wow::DefaultAttributes(It->Rules()), It->Rules()));
				}
				return *It;
			}
		}
		return nullptr;
	}

	double Height(const AWowCharacter* Me) const { return (Me->FeetLocation().Z - Base.Z) / 100.0; }
	double Eye(const AWowCharacter* Me) const { return (Me->EyeLocation().Z - Me->FeetLocation().Z) / 100.0; }

	// One frame of the move, `T` seconds into it; true when it is through.
	bool Step(UWorld* World, AWowPlayerController* PC, AWowCharacter* Me, double T)
	{
		UWowMovementComponent* Move = Cast<UWowMovementComponent>(Me->GetCharacterMovement());
		const double Speed = Me->GetVelocity().Size2D() / 100.0;
		const Wow::Balance& B = Me->Rules();
		switch (Moves[Index])
		{
		case EMove::Pace:
			if (Phase == 0 && T > 0.4)
			{
				Hold(PC, EKeys::W, true);
				Mark = T;
				Phase = 1;
			}
			else if (Phase == 1 && Speed > B.RunSpeed * 0.95)
			{
				Test->TestTrue(FString::Printf(TEXT("A run is gathered in %.2f s"), T - Mark), T - Mark > 0.12 && T - Mark < 0.45);
				Hold(PC, EKeys::LeftShift, true);
				Mark = T;
				Phase = 2;
			}
			else if (Phase == 2 && Speed > B.SprintSpeed * 0.95)
			{
				Test->TestTrue(FString::Printf(TEXT("a sprint in %.2f s more"), T - Mark), T - Mark > 0.15 && T - Mark < 0.8);
				Hold(PC, EKeys::W, false);
				Hold(PC, EKeys::LeftShift, false);
				Mark = T;
				Spot = Me->GetActorLocation();
				Phase = 3;
			}
			else if (Phase == 3 && Speed < 0.1)
			{
				const double Way = FVector::Dist2D(Spot, Me->GetActorLocation()) / 100.0;
				Test->TestTrue(FString::Printf(TEXT("let go of, it runs out in %.2f s over %.2f m"), T - Mark, Way), T - Mark > 0.2 && T - Mark < 0.6 && Way > 0.4 && Way < 1.8);
				return true;
			}
			return T > 6.0 && Fail(TEXT("the pace"));

		case EMove::Slide:
			if (Phase == 0)
			{
				Hold(PC, EKeys::W, true);
				Hold(PC, EKeys::LeftShift, true);
				Phase = 1;
			}
			else if (Phase == 1 && T > 1.3)
			{
				Spot = Me->GetActorLocation();
				Hold(PC, EKeys::C, true);
				Begin(T);
				Phase = 2;
			}
			else if (Phase == 2 && T - Mark > 0.15)
			{
				Test->TestTrue(TEXT("Crouching out of a sprint slides"), Me->IsSliding());
				Test->TestTrue(FString::Printf(TEXT("faster than it ran at first (%.1f m/s)"), Speed), Speed > B.RunSpeed);
				Test->TestEqual(TEXT("struck as a sliding body"), Me->Stance(), static_cast<int32>(Wow::Movement::Slide));
				Phase = 3;
			}
			else if (Phase == 3 && !Me->IsSliding())
			{
				const double Way = FVector::Dist2D(Spot, Me->GetActorLocation()) / 100.0;
				Test->TestTrue(FString::Printf(TEXT("The slide goes %.1f m and ends crouched, the eye at %.2f m"), Way, Eye(Me)), Way > 1.5 && Way < 5.0 && Eye(Me) < 1.2);
				Phase = 4;
			}
			else if (Phase == 4 && T - Mark > 1.3)
			{
				return true;
			}
			return T > 6.0 && Fail(TEXT("the slide"));

		case EMove::Prone:
			if (Phase == 0 && T > 0.4)
			{
				Hold(PC, EKeys::Z, true);
				Begin(T);
				Phase = 1;
			}
			else if (Phase == 1 && T - Mark > 0.25)
			{
				Test->TestTrue(FString::Printf(TEXT("Going down takes time (the eye at %.2f m)"), Eye(Me)), Eye(Me) > 0.6 && Eye(Me) < 1.6);
				Test->TestTrue(TEXT("the weapon out of use on the way"), Me->IsWeaponAway());
				Phase = 2;
			}
			else if (Phase == 2 && T - Mark > 1.0)
			{
				Test->TestEqual(TEXT("lying"), Me->Stance(), static_cast<int32>(Wow::Movement::Prone));
				Test->TestTrue(FString::Printf(TEXT("the eye near the ground (%.2f m)"), Eye(Me)), FMath::Abs(Eye(Me) - Wow::Movement::EyeProne) < 0.06);
				Test->TestTrue(TEXT("the body low"), Me->GetCapsuleComponent()->GetScaledCapsuleHalfHeight() < 35.f);
				Hold(PC, EKeys::W, true);
				Spot = Me->GetActorLocation();
				Phase = 3;
			}
			else if (Phase == 3 && T - Mark > 2.4)
			{
				const double Way = FVector::Dist2D(Spot, Me->GetActorLocation()) / 100.0;
				Test->TestTrue(FString::Printf(TEXT("It crawls (%.2f m in 1.4 s)"), Way), Way > 0.5 && Way < 1.4);
				Hold(PC, EKeys::W, false);
				Hold(PC, EKeys::Z, false);
				Phase = 4;
			}
			else if (Phase == 4 && T - Mark > 3.4)
			{
				Test->TestTrue(FString::Printf(TEXT("and gets up again (the eye at %.2f m)"), Eye(Me)), FMath::Abs(Eye(Me) - Wow::Movement::EyeStand) < 0.05);
				return true;
			}
			return T > 8.0 && Fail(TEXT("the ground"));

		case EMove::Vault:
		case EMove::Climb:
		case EMove::Over:
		case EMove::Window:
		{
			const EMove Which = Moves[Index];
			if (Phase == 0 && T > 0.2)
			{
				Hold(PC, EKeys::W, true);
				Phase = 1;
			}
			// The faces are at 0 m: the key goes down a step before.
			const double X = (Me->GetActorLocation().X - Base.X) / 100.0;
			if (Phase == 1 && X > -0.95)
			{
				Hold(PC, EKeys::SpaceBar, true);
				Begin(T);
				Phase = 2;
			}
			else if (Phase == 2 && T - Mark > 0.06)
			{
				const Wow::Movement::Traverse Want = Which == EMove::Vault ? Wow::Movement::Traverse::Vault
					: Which == EMove::Climb ? Wow::Movement::Traverse::Climb : Which == EMove::Over ? Wow::Movement::Traverse::Over : Wow::Movement::Traverse::Window;
				Test->TestTrue(FString::Printf(TEXT("%s: Space goes the right way (%d)"), MoveNames[static_cast<int32>(Which)], static_cast<int32>(Me->TraverseKind())), Me->TraverseKind() == Want);
				Test->TestTrue(TEXT("no weapon in use meanwhile"), Me->IsWeaponAway());
				Hold(PC, EKeys::SpaceBar, false);
				Phase = 3;
			}
			else if (Phase == 3 && Me->TraverseKind() == Wow::Movement::Traverse::None)
			{
				Test->AddInfo(FString::Printf(TEXT("%s took %.2f s, to %.2f m up, %.2f m on"), MoveNames[static_cast<int32>(Which)], T - Mark, Height(Me), X));
				Hold(PC, EKeys::W, false);
				Phase = 4;
				Spot = Me->GetActorLocation();
				Late = T;
			}
			else if (Phase == 4 && T - Late > 0.6)
			{
				const double Stands = Which == EMove::Vault ? 1.0 : Which == EMove::Climb ? 1.9 : 0.0;
				Test->TestTrue(FString::Printf(TEXT("%s: it stands at %.2f m"), MoveNames[static_cast<int32>(Which)], Height(Me)), FMath::Abs(Height(Me) - Stands) < 0.08);
				Test->TestTrue(FString::Printf(TEXT("past the edge (%.2f m)"), X), X > (Stands > 0.0 ? 0.1 : 0.4));
				Test->TestTrue(TEXT("on its feet"), Move->IsMovingOnGround() && !Me->IsWeaponAway());
				return true;
			}
			return T > 6.0 && Fail(MoveNames[static_cast<int32>(Which)]);
		}

		case EMove::Lean:
			if (Phase == 0 && T > 0.3)
			{
				Spot = Me->EyeLocation();
				Hold(PC, EKeys::E, true);
				Begin(T);
				Phase = 1;
			}
			else if (Phase == 1 && T - Mark > 0.5)
			{
				const double Out = (Me->EyeLocation().Y - Spot.Y) / 100.0;
				Test->TestTrue(FString::Printf(TEXT("E leans right (%.2f m)"), Out), FMath::Abs(Out - Wow::Movement::LeanOffset) < 0.04);
				Hold(PC, EKeys::E, false);
				Hold(PC, EKeys::Q, true);
				Phase = 2;
			}
			else if (Phase == 2 && T - Mark > 1.2)
			{
				const double Out = (Me->EyeLocation().Y - Spot.Y) / 100.0;
				Test->TestTrue(FString::Printf(TEXT("Q leans left (%.2f m)"), Out), FMath::Abs(Out + Wow::Movement::LeanOffset) < 0.04);
				Hold(PC, EKeys::Q, false);
				if (Me->GetNetMode() == NM_Client)
				{
					return true;  // (being put by the wall would itself count as put right)
				}
				// Beside a wall, 40 cm from the shoulder's side to its face.
				Put(PC, Me, -6.0, 15.45, 0.0);
				Hold(PC, EKeys::E, true);
				Phase = 3;
			}
			else if (Phase == 3 && T - Mark > 2.0)
			{
				const double Gap = (Base.Y + 1580.0 - Me->EyeLocation().Y) / 100.0;
				Test->TestTrue(FString::Printf(TEXT("Not into a wall (the eye %.2f m from it)"), Gap), Gap > 0.05 && Gap < 0.3);
				return true;
			}
			return T > 6.0 && Fail(TEXT("the lean"));

		case EMove::Behind:
			if (Phase == 0 && T > 0.3)
			{
				Foe = Enemy(World, Me);
				bFoeFights = false;
				if (!Foe.IsValid())
				{
					return T > 5.0 && Fail(TEXT("no enemy"));
				}
				Foe->TeleportTo(Base + FVector(6.0, -20.0, 0.92) * 100.0, FRotator(0.0, 180.0, 0.0), false, true);
				FoeHealth = Foe->GetVitals()->GetHealth();
				// (As first-person arms have it: the body there for its shadow alone.)
				Me->GetMesh()->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::WorldSpaceRepresentation);
				Hold(PC, EKeys::V, true);
				Hold(PC, EKeys::V, false);
				Begin(T);
				Phase = 1;
			}
			else if (Phase == 1 && T - Mark > 0.8)
			{
				const double Out = FVector::Dist(PC->PlayerCameraManager->GetCameraLocation(), Me->EyeLocation()) / 100.0;
				Test->TestTrue(FString::Printf(TEXT("V steps back behind the shoulder (%.2f m)"), Out), PC->IsThirdPerson() && Me->IsSeenFromBehind() && Out > 1.5);
				Test->TestTrue(TEXT("the body is seen"), !Me->GetMesh()->bOwnerNoSee && Me->GetMesh()->FirstPersonPrimitiveType == EFirstPersonPrimitiveType::None);
				Hold(PC, EKeys::RightMouseButton, true);
				Phase = 2;
			}
			else if (Phase == 2)
			{
				// The crosshair of that view put on the enemy's chest, and three shots.
				const FVector Chest = Foe->GetActorLocation() + FVector(0.0, 0.0, 15.0);
				PC->SetControlRotation((Chest - PC->PlayerCameraManager->GetCameraLocation()).Rotation());
				if (T - Mark > 1.5)
				{
					Hold(PC, EKeys::LeftMouseButton, true);
					Phase = 3;
				}
			}
			else if (Phase == 3 && T - Mark > 1.75)
			{
				Hold(PC, EKeys::LeftMouseButton, false);
				const float Left = Foe->GetVitals()->GetHealth();
				Test->TestTrue(FString::Printf(TEXT("Shots land where that view's crosshair is (health %.0f, then %.0f)"), FoeHealth, Left), Left < FoeHealth);
				Hold(PC, EKeys::RightMouseButton, false);
				Hold(PC, EKeys::Q, true);
				Phase = 4;
			}
			else if (Phase == 4 && T - Mark > 2.7)
			{
				const double Right = FVector::DotProduct(PC->PlayerCameraManager->GetCameraLocation() - Me->GetActorLocation(), Me->GetActorRightVector()) / 100.0;
				Test->TestTrue(FString::Printf(TEXT("Leaning left it goes over that shoulder (%.2f m)"), Right), Right < -0.4);
				Hold(PC, EKeys::Q, false);
				Hold(PC, EKeys::V, true);
				Hold(PC, EKeys::V, false);
				Phase = 5;
			}
			else if (Phase == 5 && T - Mark > 3.6)
			{
				Test->TestTrue(TEXT("V again: by the soldier's own eyes"), !Me->IsSeenFromBehind() && Me->GetMesh()->bOwnerNoSee && !Me->GetArms()->bOwnerNoSee);
				Test->TestTrue(TEXT("and the body is a shadow again"), Me->GetMesh()->FirstPersonPrimitiveType == EFirstPersonPrimitiveType::WorldSpaceRepresentation);
				Me->GetMesh()->SetFirstPersonPrimitiveType(EFirstPersonPrimitiveType::None);
				return true;
			}
			return T > 8.0 && Fail(TEXT("the view from behind"));

		case EMove::Hit:
			if (Phase == 0 && T > 0.3)
			{
				Foe = Enemy(World, Me);
				if (!Foe.IsValid())
				{
					return T > 5.0 && Fail(TEXT("no enemy"));
				}
				bFoeFights = true;
				Foe->TeleportTo(Base + FVector(-1.0, -20.0, 0.92) * 100.0, FRotator(0.0, 180.0, 0.0), false, true);
				Foe->GetController()->SetControlRotation(FRotator(0.0, 180.0, 0.0));
				Me->OnWowHit.AddLambda([this](const FWowHit& H) { ++Hits; LastHit = H; });
				Me->OnWowHurt.AddLambda([this](const FVector& From, float, bool) { ++Hurts; HurtFrom = From; });
				Mark = T;
				Phase = 1;
			}
			else if (Phase == 1 && Hits > 0 && Hurts > 0)
			{
				bFoeFights = false;
				Test->TestTrue(FString::Printf(TEXT("An enemy's shot is told to all: %.0f health at %.0f cm from the body"), LastHit.Amount, FVector::Dist(LastHit.Where, Me->GetActorLocation())),
					LastHit.Amount > 0.f && FVector::Dist(LastHit.Where, Me->GetActorLocation()) < 120.0);
				Test->TestTrue(TEXT("going away from the shooter"), FVector::DotProduct(LastHit.Direction, (Me->GetActorLocation() - Foe->GetActorLocation()).GetSafeNormal()) > 0.8);
				Test->TestTrue(TEXT("and to the hurt player, from where"), FVector::Dist(HurtFrom, Foe->EyeLocation()) < 150.0);
				Late = T;
				StripFrom = T;  // (the pictures are of the blow, not of the wait for it)
				Phase = 2;
			}
			else if (Phase == 2)
			{
				const FRotator Sees = PC->PlayerCameraManager->GetCameraRotation();
				Thrown = FMath::Max(Thrown, FMath::Abs(FRotator::NormalizeAxis(Sees.Pitch - PC->GetControlRotation().Pitch)));
				if (T - Late > 0.7)
				{
					Test->TestTrue(FString::Printf(TEXT("The view is thrown by it (%.1f degrees)"), Thrown), Thrown > 0.4 && Thrown < 12.0);
					Me->OnWowHit.Clear();
					Me->OnWowHurt.Clear();
					return true;
				}
			}
			if (Phase == 1 && Foe.IsValid() && FMath::Fmod(T, 2.0) < World->GetDeltaSeconds())
			{
				AWowBotController* Bot = Cast<AWowBotController>(Foe->GetController());
				if (Bot && Bot->GetBrain() && Bot->GetBrain()->QuietFor() > 2.0)
				{
					// (Off on his own errand with his back to the player: he hears him.)
					Bot->HearReport(Me->GetActorLocation());
				}
				UE_LOG(LogTemp, Display, TEXT("FOE at %s (the player %s) looks %.0f, mode %d, knows of %.1f m, quiet %.1f s, his way out %d, tick %d, hits %d, hurts %d"), *Foe->GetActorLocation().ToCompactString(), *Me->GetActorLocation().ToCompactString(),
					Foe->GetControlRotation().Yaw, Bot && Bot->GetBrain() ? static_cast<int32>(Bot->GetBrain()->Mode) : -1, Bot && Bot->GetBrain() ? (Bot->GetBrain()->LastKnown - WowConvert::ToRules(Me->GetActorLocation())).Length() : -1.0,
					Bot && Bot->GetBrain() ? Bot->GetBrain()->QuietFor() : -1.0, Bot && Bot->IsStray(), Bot && Bot->IsActorTickEnabled(), Hits, Hurts);
			}
			return T > 14.0 && Fail(TEXT("being hit"));

		case EMove::Down:
			// (A squad's soldier knocked down, as the combat operation does it: on this stage he has none.)
			if (Phase == 0 && T > 0.3)
			{
				Begin(T);
				Me->SetKnocked(true);
				Hold(PC, EKeys::W, true);
				Spot = Me->GetActorLocation();
				Phase = 1;
			}
			else if (Phase == 1 && T - Mark > 2.6)
			{
				const double Way = FVector::Dist2D(Spot, Me->GetActorLocation()) / 100.0;
				Test->TestEqual(TEXT("Knocked down he lies"), Me->Stance(), static_cast<int32>(Wow::Movement::Prone));
				Test->TestTrue(FString::Printf(TEXT("and crawls, slower than who lies down of himself (%.2f m)"), Way), Way > 0.3 && Way < 1.6);
				Test->TestTrue(TEXT("his hands empty"), Me->HandsBusy());
				Test->TestFalse(TEXT("and is told what he waits for"), PC->ToastText().IsEmpty());
				Me->SetKnocked(false);
				Hold(PC, EKeys::W, false);
				Phase = 2;
			}
			else if (Phase == 2 && T - Mark > 4.0)
			{
				Test->TestTrue(FString::Printf(TEXT("Raised he stands (the eye at %.2f m)"), Eye(Me)), FMath::Abs(Eye(Me) - Wow::Movement::EyeStand) < 0.05);
				Test->TestTrue(TEXT("and nothing more is said of it"), PC->ToastText().IsEmpty());
				return true;
			}
			return T > 6.0 && Fail(TEXT("being knocked down"));

		case EMove::Roof:
			if (Phase == 0 && T > 0.2)
			{
				Was = Me->GetVitals()->GetHealth();
				Hold(PC, EKeys::W, true);
				Phase = 1;
			}
			// Half a second over the edge: the key.
			else if (Phase == 1 && Me->GetVelocity().Z < -450.0)
			{
				Begin(T);
				Test->TestTrue(TEXT("falling off a roof, the canopy can be opened"), Move->CanOpenAgain());
				Hold(PC, EKeys::SpaceBar, true);
				Phase = 2;
			}
			else if (Phase == 2 && T - Mark > 0.25)
			{
				Hold(PC, EKeys::SpaceBar, false);
				Test->TestTrue(TEXT("and the jump key opens it"), Me->DropPhase() == Wow::Drop::Phase::Chute);
				Phase = 3;
			}
			else if (Phase == 3 && Move->IsMovingOnGround())
			{
				const float Left = Me->GetVitals()->GetHealth();
				Test->AddInfo(FString::Printf(TEXT("ROOF: fifteen metres down in %.1f s, %.1f m from the edge"), T - Mark, (Me->GetActorLocation().X - Base.X) / 100.0 + 29.0));
				Test->TestTrue(FString::Printf(TEXT("down unhurt (%.0f, then %.0f)"), Was, Left), Left >= Was - 0.5f && !Me->GetVitals()->GetSheet().bLegWound);
				return true;
			}
			return T > 14.0 && Fail(TEXT("the leap off a roof"));

		case EMove::Drop:
			if (Phase == 0 && T > 0.2)
			{
				Was = Me->GetVitals()->GetHealth();
				Put(PC, Me, -6.0, -16.0, 5.6);
				Begin(T);
				Phase = 1;
			}
			else if (Phase == 1 && Move->IsMovingOnGround() && T - Mark > 0.5)
			{
				const float Left = Me->GetVitals()->GetHealth();
				Test->TestTrue(FString::Printf(TEXT("A fall of five and a half metres hurts (%.0f, then %.0f)"), Was, Left), Left < Was - 10.f && Left > 0.f);
				Test->TestTrue(TEXT("and breaks a leg"), Me->GetVitals()->GetSheet().bLegWound);
				Hold(PC, EKeys::W, true);
				Hold(PC, EKeys::LeftShift, true);
				Late = T;
				Phase = 2;
			}
			else if (Phase == 2 && T - Late > 1.2)
			{
				Test->TestTrue(FString::Printf(TEXT("on which there is no sprint (%.1f m/s)"), Speed), Speed < B.RunSpeed && Speed > 1.0);
				return true;
			}
			return T > 6.0 && Fail(TEXT("the fall"));

		case EMove::Death:
			if (Phase == 0 && T > 0.3)
			{
				Foe = Enemy(World, Me);
				if (!Foe.IsValid())
				{
					return T > 5.0 && Fail(TEXT("no enemy"));
				}
				bFoeFights = false;
				Foe->TeleportTo(Base + FVector(0.0, -17.0, 0.92) * 100.0, FRotator(0.0, 205.0, 0.0), false, true);
				Foe->GetController()->SetControlRotation(FRotator(0.0, 197.0, 0.0));
				Hold(PC, EKeys::D, true);
				Phase = 1;
			}
			else if (Phase == 1 && T > 2.8)
			{
				Hold(PC, EKeys::D, false);
				Me->GetVitals()->ApplyDamage(500.f, true, true, Foe->GetController(), TEXT("rifle"));
				Test->TestFalse(TEXT("The player dies"), Me->IsAlive());
				Begin(T);
				Phase = 2;
			}
			else if (Phase == 2)
			{
				const UWowDeathView* V = PC->GetDeathView();
				bFell = bFell || V->Stage() == UWowDeathView::EStage::Falling;
				if (V->Stage() == UWowDeathView::EStage::Replay)
				{
					bReplayed = true;
					bOverShoulder = bOverShoulder || FVector::Dist(PC->PlayerCameraManager->GetCameraLocation(), Foe->EyeLocation()) < 260.0;
				}
				if (Me->IsAlive())
				{
					Test->TestTrue(TEXT("his fall is seen"), bFell);
					Test->TestTrue(TEXT("then the killer's view of it"), bReplayed && bOverShoulder);
					Test->TestTrue(FString::Printf(TEXT("and he is back after %.1f s"), T - Mark), T - Mark > 2.0 && T - Mark < 5.0);
					Late = T;
					Phase = 3;
				}
			}
			else if (Phase == 3 && T - Late > 0.3)
			{
				Test->TestTrue(TEXT("seeing with his own eyes"), PC->GetViewTarget() == Me && PC->GetDeathView()->Stage() == UWowDeathView::EStage::None);
				Test->TestTrue(TEXT("nobody left hidden from him"), PC->HiddenActors.IsEmpty());
				return true;
			}
			return T > 14.0 && Fail(TEXT("the death"));
		}
		return true;
	}

	bool Fail(const TCHAR* What)
	{
		Test->AddError(FString::Printf(TEXT("Never got through %s (phase %d)"), What, Phase));
		return true;
	}

	void Begin(double T)
	{
		Mark = T;
		StripFrom = T;
	}

	// Eight moments of the move since it began: from the side, or by the soldier's own eyes.
	void Picture(UWorld* World, APlayerController* PC, const AWowCharacter* Me, double T)
	{
		static const TMap<EMove, double> Long = {{EMove::Slide, 1.2}, {EMove::Prone, 2.0}, {EMove::Vault, 0.7}, {EMove::Climb, 1.1}, {EMove::Over, 1.0}, {EMove::Window, 1.0},
			{EMove::Lean, 1.0}, {EMove::Roof, 4.0}, {EMove::Behind, 2.6}, {EMove::Hit, 0.55}, {EMove::Down, 2.6}, {EMove::Drop, 1.6}, {EMove::Death, 3.1}};
		const double* Whole = Long.Find(Moves[Index]);
		const bool bOwn = bEyes || Moves[Index] == EMove::Behind || Moves[Index] == EMove::Death || Moves[Index] == EMove::Hit;
		if (!Whole)
		{
			return;
		}
		if (!bOwn)
		{
			if (!Side.IsValid())
			{
				Side = World->SpawnActor<ACameraActor>();
				Side->GetCameraComponent()->bConstrainAspectRatio = false;
				Side->GetCameraComponent()->SetFieldOfView(60.f);
			}
			const FVector Here(Me->GetActorLocation().X, Me->GetActorLocation().Y, Me->FeetLocation().Z);
			const bool bFixed = Moves[Index] == EMove::Vault || Moves[Index] == EMove::Climb || Moves[Index] == EMove::Over || Moves[Index] == EMove::Window;
			const double Up = Moves[Index] == EMove::Climb ? 190.0 : 130.0;
			const FVector Middle = bFixed ? FVector(Base.X, Here.Y, Base.Z + Up) : Here + FVector(0.0, 0.0, 80.0);
			// (What is climbed is looked at from the side he comes from.)
			Side->SetActorLocation(Middle + (bFixed ? FVector(-330.0 - (Up - 130.0), 300.0 + (Up - 130.0) * 1.5, 60.0) : FVector(110.0, 330.0, 40.0)));
			Side->SetActorRotation((Middle - Side->GetActorLocation()).Rotation());
			if (PC->GetViewTarget() != Side.Get())
			{
				PC->SetViewTarget(Side.Get());
			}
		}
		if (StripFrom >= 0.0 && Shot < 8 && T - StripFrom >= *Whole * Shot / 7.0)
		{
			FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Move_%s_%d"), MoveNames[static_cast<int32>(Moves[Index])], Shot), false, false);
			++Shot;
		}
		else if (Shot >= 8)
		{
			// (A frame later: the last picture is taken by now.)
			StripFrom = -1.0;
			if (!bOwn && PC->GetViewTarget() == Side.Get())
			{
				PC->SetViewTarget(PC->GetPawn());
			}
		}
	}

	FAutomationTestBase* Test = nullptr;
	TArray<EMove> Moves;
	int32 Index = 0;
	bool bThere = true;
	int32 Righted = 0;
	bool bStrips = false;
	bool bEyes = false;
	double Began = -1.0;
	TWeakObjectPtr<AActor> Floor;
	TArray<TWeakObjectPtr<AActor>> Stage;
	FVector Base = FVector::ZeroVector;
	double At = -1.0;
	int32 Phase = 0;
	double Mark = 0.0;
	double Late = 0.0;
	double StripFrom = -1.0;
	int32 Shot = 0;
	FVector Spot = FVector::ZeroVector;
	TWeakObjectPtr<AWowCharacter> Foe;
	bool bFoeFights = false;
	float FoeHealth = 0.f;
	float Was = 0.f;
	int32 Hits = 0;
	int32 Hurts = 0;
	FWowHit LastHit;
	FVector HurtFrom = FVector::ZeroVector;
	double Thrown = 0.0;
	bool bFell = false;
	bool bReplayed = false;
	bool bOverShoulder = false;
	TWeakObjectPtr<ACameraActor> Side;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowMoveTest, "WorldOfWarriors.Play.Moves",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowMoveTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowMoveCommand(this));
	return true;
}

#endif
