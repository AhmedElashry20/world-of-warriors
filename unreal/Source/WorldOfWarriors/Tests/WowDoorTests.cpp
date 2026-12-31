// A house's door under the player's own hand: shut, it stops him and his bullet; Use opens it and he walks in; it is
// not shut on him in the doorway; from inside he shuts it behind him. Then one of the machine's soldiers is sent in
// at another, and opens it himself. Tools/door_test.sh runs it.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/WorldSettings.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "NavigationPath.h"
#include "NavigationSystem.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"
#include "UnrealClient.h"
#include "World/WowDoors.h"

class FWowDoorCommand : public IAutomationLatentCommand
{
public:
	explicit FWowDoorCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		UWorld* World = GameWorld();
		AWowPlayerController* PC = World ? World->GetFirstPlayerController<AWowPlayerController>() : nullptr;
		AWowCharacter* Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		const double Now = FPlatformTime::Seconds();
		Began = Began < 0.0 ? Now : Began;
		if (Now - Began > 180.0)
		{
			Test->AddError(FString::Printf(TEXT("Timed out in step %d"), Step));
			return true;
		}
		if (!Me || !Me->IsAlive() || !GS || GS->bHeld)
		{
			return false;
		}
		const double Time = World->GetTimeSeconds();
		if (Time < Wait)
		{
			return false;
		}
		AWowDoors* Doors = AWowDoors::Of(World);
		switch (Step)
		{
		case 0:
			for (int32 I = 0; Doors && Doors->bOpenAtFirst && I < Doors->Num(); ++I)
			{
				Doors->SetOpen(I, false);   // (the walled town's stand open)
			}
			if (!Test->TestTrue(TEXT("The map has doors"), Doors && Doors->Num() > 0) || !Choose(World, Me, Doors))
			{
				Test->AddError(TEXT("No door to try"));
				return true;
			}
			Stand(PC, Me, Outside);
			return Next(Time + 0.8);
		case 1:
		{
			Test->TestFalse(TEXT("It is shut"), Doors->IsOpen(Door));
			Test->TestTrue(TEXT("The bullet's way is stopped by it"), Blocked(World, Me));
			Test->TestFalse(TEXT("He is told what Use does"), PC->PromptText().IsEmpty());
			Told = PC->PromptText().ToString();
			Key(PC, EKeys::W, true);
			return Next(Time + 1.2);
		}
		case 2:
			Key(PC, EKeys::W, false);
			Test->TestTrue(FString::Printf(TEXT("He does not get through it shut (%.0f cm short)"), Past(Me)), Past(Me) < 0.0);
			Stand(PC, Me, Outside);
			Pushes = Me->GetDoorPushes();
			return Next(Time + 0.3);
		case 3:
			Key(PC, EKeys::F, true);
			return Next(Time + 0.15);
		case 4:
			Key(PC, EKeys::F, false);
			return Next(Time + 0.6);
		case 5:
			Test->TestTrue(TEXT("Use opens it"), Doors->IsOpen(Door));
			Test->TestFalse(TEXT("And the way is clear"), Blocked(World, Me));
			Test->TestTrue(TEXT("His hand went to it"), Me->GetDoorPushes() == Pushes + 1);
			Test->TestTrue(TEXT("Now Use would shut it"), PC->PromptText().ToString() != Told && !PC->PromptText().IsEmpty());
			Key(PC, EKeys::W, true);
			return Next(Time);
		case 6:
			// (Into the doorway, and there he tries to shut it on himself.)
			if (Past(Me) < -10.0 && Time < Wait + 4.0)
			{
				return false;
			}
			Key(PC, EKeys::W, false);
			Test->TestFalse(TEXT("It is not shut on who stands in it"), Doors->Use(Me));
			Key(PC, EKeys::W, true);
			return Next(Time);
		case 7:
		{
			// (In, and no further than he can reach it from.)
			if (Past(Me) < 75.0 && Time < Wait + 4.0)
			{
				return false;
			}
			Key(PC, EKeys::W, false);
			Test->TestTrue(FString::Printf(TEXT("He walks in (%.0f cm past it)"), Past(Me)), Past(Me) > 60.0);
			FHitResult Roof;
			const FVector Head = Me->FeetLocation() + FVector(0.0, 0.0, 190.0);
			Test->TestTrue(TEXT("He is under a roof"), World->LineTraceSingleByObjectType(Roof, Head + FVector(0.0, 0.0, 4000.0), Head, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)));
			return Next(Time + 0.4);
		}
		case 8:
			Test->TestTrue(FString::Printf(TEXT("And shuts it behind him (%.0f cm in)"), Past(Me)), Doors->Use(Me) && !Doors->IsOpen(Door));
			Test->AddInfo(FString::Printf(TEXT("DOOR %d of %d; '%s' then '%s'"), Door, Doors->Num(), *Told, *PC->PromptText().ToString()));
			return Next(Time + 0.5);
		case 9:
		{
			// One of the street's people on his way in: it opens before him and falls shut behind.
			Stand(PC, Me, Outside - Way * 600.0);
			Test->TestTrue(TEXT("It opens before one of the street's people"), Doors->LetIn(Outside, Way) && Doors->IsOpen(Door));
			return Next(Time + Wow::Door::Behind + 0.5);
		}
		case 10:
			Test->TestFalse(TEXT("And falls shut behind him"), Doors->IsOpen(Door));
			Test->TestFalse(TEXT("It does not open to who only passes by"), Doors->WalkInto(Outside, FVector::CrossProduct(Way, FVector::UpVector)));
			Test->TestTrue(TEXT("It opens to a soldier on his way in"), Doors->WalkInto(Outside, Way) && Doors->IsOpen(Door));
			Ways(World, Doors);
			return true;
		default:
			return true;
		}
	}

protected:
	static UWorld* GameWorld()
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		return World;
	}
	bool Next(double Until)
	{
		Wait = Until;
		++Step;
		return false;
	}
	static void Key(APlayerController* PC, const FKey& K, bool bPress)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bPress ? IE_Pressed : IE_Released, bPress ? 1.f : 0.f));
	}
	// How far he is past the doorway's middle, on his way in (cm).
	double Past(const AWowCharacter* Me) const { return (Me->FeetLocation() - Middle) | Way; }
	bool Blocked(const UWorld* World, const AWowCharacter* Me) const
	{
		FHitResult Hit;
		const FVector Up(0.0, 0.0, 130.0);
		return World->LineTraceSingleByObjectType(Hit, Middle - Way * 60.0 + Up, Middle + Way * 60.0 + Up, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), FCollisionQueryParams(NAME_None, false, Me));
	}
	void Stand(APlayerController* PC, AWowCharacter* Me, const FVector& Feet) const
	{
		Me->TeleportTo(Feet + FVector(0.0, 0.0, Me->GetSimpleCollisionHalfHeight() + 4.0), Way.Rotation(), false, true);
		PC->SetControlRotation(Way.Rotation());
	}
	// The door nearest him with clear ground on both sides of it: in under a roof, out under the sky.
	bool Choose(UWorld* World, const AWowCharacter* Me, const AWowDoors* Doors)
	{
		double Best = 1e30;
		int32 Only = -1;
		FParse::Value(FCommandLine::Get(), TEXT("-WowDoor="), Only);
		const FCollisionObjectQueryParams Solid(FCollisionObjectQueryParams::AllStaticObjects);
		const FCollisionShape Body = FCollisionShape::MakeCapsule(36.f, 85.f);
		for (int32 I = 0; I < Doors->Num(); ++I)
		{
			const FVector Mid = Doors->Middle(I), Along = Doors->Hinges[I].GetRotation().GetForwardVector();
			for (const double Sign : {1.0, -1.0})
			{
				const FVector In = Along * Sign, Up(0.0, 0.0, 95.0);
				FHitResult Hit;
				const FVector Sky(0.0, 0.0, 4000.0), Head(0.0, 0.0, 200.0);
				const bool bIn = World->LineTraceSingleByObjectType(Hit, Mid + In * 130.0 + Sky, Mid + In * 130.0 + Head, Solid);
				const bool bOut = !World->LineTraceSingleByObjectType(Hit, Mid - In * 140.0 + Sky, Mid - In * 140.0 + Head, Solid);
				const bool bRoom = !World->SweepSingleByObjectType(Hit, Mid + In * 60.0 + Up, Mid + In * 200.0 + Up, FQuat::Identity, Solid, Body)
					&& !World->SweepSingleByObjectType(Hit, Mid - In * 60.0 + Up, Mid - In * 150.0 + Up, FQuat::Identity, Solid, Body);
				const double D = FVector::Dist2D(Mid, Me->GetActorLocation());
				if (bIn && bOut && bRoom && D < Best && (Only < 0 || I == Only))
				{
					Best = D;
					Door = I;
					Middle = Mid;
					Way = In;
					Outside = Mid - In * 115.0;
				}
			}
		}
		return Door >= 0;
	}
	// How many of the houses the ground one walks on leads into; and of the others, what is in the way.
	void Ways(UWorld* World, const AWowDoors* Doors) const
	{
		const UNavigationSystemV1* Nav = FNavigationSystem::GetCurrent<UNavigationSystemV1>(World);
		const FVector Near(60.0, 60.0, 90.0), Up(0.0, 0.0, 100.0);
		int32 Through = 0, Beyond = 0;
		TMap<FString, int32> Why;
		FString Some;
		for (int32 I = 0; I < Doors->Num(); ++I)
		{
			const FVector Mid = Doors->Middle(I), In = Doors->Hinges[I].GetRotation().GetForwardVector() * 110.0;
			const UNavigationPath* Path = UNavigationSystemV1::FindPathToLocationSynchronously(World, Mid - In, Mid + In);
			if (Path && Path->IsValid() && !Path->IsPartial() && Path->GetPathLength() < 450.0)
			{
				++Through;
				continue;
			}
			FNavLocation On;
			const bool bOne = Nav && Nav->ProjectPointToNavigation(Mid - In, On, Near), bOther = Nav && Nav->ProjectPointToNavigation(Mid + In, On, Near);
			if (!bOne && !bOther && Nav && !Nav->ProjectPointToNavigation(Mid, On, FVector(600.0, 600.0, 200.0)))
			{
				++Beyond;   // (out of the ground that is fought over: nobody walks there)
				continue;
			}
			FHitResult Hit;
			const bool bHit = World->SweepSingleByObjectType(Hit, Mid - In + Up, Mid + In + Up, FQuat::Identity, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects), FCollisionShape::MakeCapsule(32.f, 70.f), FCollisionQueryParams(NAME_None, false, Doors));
			const UStaticMeshComponent* What = bHit ? Cast<UStaticMeshComponent>(Hit.GetComponent()) : nullptr;
			const FString Said = FString::Printf(TEXT("%s, %s"), !bOne && !bOther ? TEXT("no ground on either side") : !bOne || !bOther ? TEXT("no ground on one side") : TEXT("no way between"),
				!bHit ? TEXT("nothing in it") : What && What->GetStaticMesh() ? *What->GetStaticMesh()->GetName().Left(18) : *GetNameSafe(Hit.GetActor()));
			Why.FindOrAdd(Said)++;
			if (Some.Len() < 500)
			{
				Some += FString::Printf(TEXT(" %d (%.0f, %.0f, %.0f)"), I, Mid.X, Mid.Y, Mid.Z);
			}
		}
		Why.ValueSort([](int32 A, int32 B) { return A > B; });
		FString All;
		int32 Lines = 0;
		for (const TPair<FString, int32>& W : Why)
		{
			All += Lines++ < 14 ? FString::Printf(TEXT(" [%d: %s]"), W.Value, *W.Key) : FString();
		}
		Test->AddInfo(FString::Printf(TEXT("DOORWAYS %d of %d can be walked through by the machine's soldiers, %d are out of the ground that is fought over"), Through, Doors->Num(), Beyond));
		Test->AddInfo(TEXT("DOORWAYS shut to them:") + All + TEXT(" such as") + Some);
		Test->TestTrue(TEXT("Nine in ten of the doorways lead somewhere"), Through * 10 >= (Doors->Num() - Beyond) * 9);
	}

	FAutomationTestBase* Test;
	double Began = -1.0;
	double Wait = 0.0;
	int32 Step = 0;
	int32 Door = -1;
	uint32 Pushes = 0;
	FString Told;
	FVector Middle = FVector::ZeroVector;
	FVector Outside = FVector::ZeroVector;
	FVector Way = FVector::ForwardVector;
};

// The same door in pictures (Saved/Screenshots/*/Door_<map>_<n>.png): shut, under his hand, open, from the room, and
// himself pushing it, seen from beside. `Tools/door_test.sh look <map>`; -WowDoor=<n> for one of one's own choosing.
class FWowDoorLook : public FWowDoorCommand
{
public:
	explicit FWowDoorLook(FAutomationTestBase* InTest) : FWowDoorCommand(InTest) {}

	virtual bool Update() override
	{
		UWorld* World = GameWorld();
		AWowPlayerController* PC = World ? World->GetFirstPlayerController<AWowPlayerController>() : nullptr;
		AWowCharacter* Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		AWowDoors* Doors = World ? AWowDoors::Of(World) : nullptr;
		if (!Me || !Me->IsAlive() || !GS || GS->bHeld || !Doors || FScreenshotRequest::IsScreenshotRequested() || World->GetTimeSeconds() < Wait)
		{
			return false;
		}
		const double Time = World->GetTimeSeconds();
		// (Slowly while the hand is out: it is there for half a second.)
		World->GetWorldSettings()->SetTimeDilation(Step == 3 || Step == 4 || Step == 8 || Step == 9 ? 0.1f : 1.f);
		const auto Snap = [&](const TCHAR* Name) { FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Door_%s_%s"), *World->GetMapName(), Name), false, false); };
		switch (Step)
		{
		case 0:
			if (!Choose(World, Me, Doors))
			{
				Test->AddError(TEXT("No door to look at"));
				return true;
			}
			if (float Hour = -1.f; FParse::Value(FCommandLine::Get(), TEXT("WowHour="), Hour) && Hour >= 0.f)
			{
				GS->MatchHour = Hour;
			}
			Stand(PC, Me, Outside - Way * 60.0);
			return Next(Time + 12.0);
		case 1:
			Snap(TEXT("1_shut"));
			return Next(Time + 0.1);
		case 2:
			Stand(PC, Me, Outside + Way * 15.0);
			return Next(Time + 1.0);
		case 3:
			Doors->Use(Me);
			return Next(Time + 0.2);
		case 4:
			Snap(TEXT("2_hand"));
			return Next(Time + 0.02);
		case 5:
			return Next(Time + 1.0);
		case 6:
			Snap(TEXT("3_open"));
			return Next(Time + 0.1);
		case 7:
		{
			Doors->SetOpen(Door, false);
			ACameraActor* Eye = World->SpawnActor<ACameraActor>();
			const FVector Beside = FVector::CrossProduct(Way, FVector::UpVector);
			const FVector From = Outside - Way * 120.0 + Beside * 190.0 + FVector(0.0, 0.0, 165.0);
			Eye->SetActorLocationAndRotation(From, (Outside + Way * 40.0 + FVector(0.0, 0.0, 120.0) - From).Rotation());
			Eye->GetCameraComponent()->SetFieldOfView(62.f);
			Eye->GetCameraComponent()->bConstrainAspectRatio = false;
			PC->SetViewTarget(Eye);
			// (His clothes come in at their full size only once he is looked at.)
			return Next(Time + 8.0);
		}
		case 8:
			Doors->Use(Me);
			return Next(Time + 0.2);
		case 9:
			Snap(TEXT("4_beside"));
			return Next(Time + 0.02);
		case 10:
			PC->SetViewTarget(Me);
			Stand(PC, Me, Middle + Way * 190.0);
			PC->SetControlRotation((-Way).Rotation());
			return Next(Time + 5.0);
		case 11:
			Snap(TEXT("5_room"));
			return Next(Time + 0.1);
		case 12:
			PC->SetControlRotation(Way.Rotation());
			return Next(Time + 3.0);
		case 13:
			Snap(TEXT("6_inside"));
			return Next(Time + 0.5);
		default:
			return true;
		}
	}
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowDoorLookTest, "WorldOfWarriors.DoorLook.Pictures",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowDoorLookTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowDoorLook(this));
	return true;
}

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowDoorTest, "WorldOfWarriors.Doors.Use",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowDoorTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowDoorCommand(this));
	return true;
}

#endif
