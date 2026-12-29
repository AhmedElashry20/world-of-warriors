// Wounds dressed and things lying about, pictured to judge the look by: each dressing at its moments by
// the player's own eyes and by another's; one of every thing there is to take, laid out; what a round
// leaves about the city, where it lies; and what all of it costs to draw. Tools/kit_look.sh runs it:
//   -WowKit=Fp_kit   only the pictures whose names hold this
// The pictures are Saved/Screenshots/*/Kit_<name>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowLootSubsystem.h"
#include "Combat/WowMedView.h"
#include "Combat/WowPickup.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"
#include "ShaderCompiler.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"
#include "World/WowPlayArea.h"

namespace
{
	using Wow::Loot::Kind;

	struct FKitShot
	{
		FString Name;
		FString Act;          // a kind of healing, "take", "worn", "hurt"; empty: things on the ground
		double At = 0.0;      // the moment of it
		bool bSeen = false;   // by another
		bool bCrouched = false;
		int32 Lying = -1;     // the round's: which of them
	};
}

class FWowKitCommand : public IAutomationLatentCommand
{
public:
	explicit FWowKitCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Only;
		FParse::Value(FCommandLine::Get(), TEXT("WowKit="), Only);
		TArray<FString> Words;
		Only.ParseIntoArray(Words, TEXT("+"));
		const auto Add = [this, &Words](const FKitShot& S)
		{
			if (Words.IsEmpty() || Words.ContainsByPredicate([&S](const FString& W) { return S.Name.Contains(W); }))
			{
				Shots.Add(S);
			}
		};
		const auto Work = [&Add](const TCHAR* Act, std::initializer_list<double> Times, bool bSeen, bool bCrouched = false)
		{
			for (const double T : Times)
			{
				Add({FString::Printf(TEXT("%s_%s_%03d%s"), bSeen ? TEXT("Tp") : TEXT("Fp"), Act, FMath::RoundToInt32(T * 100.0), bCrouched ? TEXT("_low") : TEXT("")), Act, T, bSeen, bCrouched});
			}
		};
		Work(TEXT("bandage"), {0.15, 0.9, 1.7, 2.6, 3.5}, false);
		Work(TEXT("kit"), {0.78, 1.7, 2.5, 4.2, 5.45}, false);
		Work(TEXT("syringe"), {0.45, 1.5, 3.0}, false);
		Work(TEXT("pills"), {0.45, 0.95, 1.25}, false);
		Add({TEXT("Fp_take"), TEXT("take"), 0.24});
		Add({TEXT("Fp_worn"), TEXT("worn"), 0.6});
		Add({TEXT("Fp_hurt"), TEXT("hurt"), 0.6});
		Work(TEXT("bandage"), {1.7}, true);
		Work(TEXT("bandage"), {2.6}, true, true);
		Work(TEXT("kit"), {2.5, 4.2}, true);
		Work(TEXT("syringe"), {2.0}, true);
		Work(TEXT("pills"), {0.6, 1.25}, true);
		Add({TEXT("Tp_worn"), TEXT("worn"), 0.6, true});
		Add({TEXT("Loot_all"), TEXT("")});
		Add({TEXT("Loot_near"), TEXT("")});
		for (int32 I = 0; I < 10; ++I)
		{
			FKitShot S;
			S.Name = FString::Printf(TEXT("Loot_city_%d"), I);
			S.Lying = I;
			Add(S);
		}
		Add({TEXT("Loot_cost"), TEXT("")});
	}

	virtual bool Update() override
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		AWowCharacter* Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		if (FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		if (Index >= Shots.Num())
		{
			return true;
		}
		for (TActorIterator<AWowBotController> It(World); World && It; ++It)
		{
			It->SetActorTickEnabled(false);
			if (APawn* Bot = It->GetPawn())
			{
				Bot->ConsumeMovementInputVector();
				Bot->SetActorHiddenInGame(true);
				Bot->SetActorEnableCollision(false);
				Bot->SetActorTickEnabled(false);
			}
		}
		Wow::Loadout* L = Me && Me->IsAlive() && Me->GetWeapon() ? Me->GetWeapon()->GetLoadout() : nullptr;
		UWowLootSubsystem* Loot = World ? World->GetSubsystem<UWowLootSubsystem>() : nullptr;
		if (!L || !Loot || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			return false;
		}
		const FKitShot& S = Shots[Index];
		const double Now = World->GetTimeSeconds();
		if (Since < 0.0)
		{
			Since = Now;
			bActed = false;
			if (Home.IsZero())
			{
				Home = Me->GetActorLocation();
				Ahead = PC->GetControlRotation();
			}
			if (S.Act.IsEmpty())
			{
				Lay(World, Loot, Me, S);
			}
			else
			{
				if (S.Name.Contains(TEXT("take")))
				{
					Loot->Clear();
					FWowLootItem Box;
					Box.Kind = static_cast<int32>(Kind::Kit);
					Loot->Spawn(Box, Home + FRotator(0.0, Ahead.Yaw, 0.0).RotateVector(FVector(70.0, 6.0, 0.0)));
				}
				Me->TeleportTo(Home, FRotator(0.0, Ahead.Yaw, 0.0));
			}
			PC->SetControlRotation(FRotator(S.Name.Contains(TEXT("take")) ? -42.0 : -4.0, Ahead.Yaw, 0.0));
			if (S.bCrouched)
			{
				Press(PC, EKeys::C, true);
			}
			return false;
		}
		const double For = Now - Since;
		if (S.Act.IsEmpty())
		{
			return Things(World, PC, Loot, S, For);
		}
		// The dressing, from its beginning to the moment asked for.
		constexpr double Settle = 0.8;
		if (For < Settle)
		{
			return false;
		}
		const std::string What = TCHAR_TO_UTF8(*S.Act);
		if (!bActed)
		{
			bActed = true;
			ActAt = Now;
			UWowVitalsComponent* V = Me->GetVitals();
			if (S.Act == TEXT("take"))
			{
				Press(PC, EKeys::F, true);
			}
			else if (S.Act == TEXT("hurt"))
			{
				V->ApplyDamage(30.f, false, false, nullptr, TEXT("test"));
			}
			else
			{
				L->Bandages = L->Kits = L->Syringes = L->Pills = 5;
				L->HealKind = S.Act == TEXT("worn") ? "bandage" : What;
				L->HealLeft = Wow::Loadout::UseTime(L->HealKind);
			}
		}
		if (S.bSeen)
		{
			if (!Camera.IsValid())
			{
				Camera = World->SpawnActor<ACameraActor>();
				Camera->GetCameraComponent()->bConstrainAspectRatio = false;
				Camera->GetCameraComponent()->SetFieldOfView(38.f);
			}
			const FVector At = Me->GetActorLocation() + FVector(0, 0, S.bCrouched ? 5.0 : 22.0);
			Camera->SetActorLocation(At + FRotator(0.0, Ahead.Yaw, 0.0).RotateVector(FVector(205.0, -120.0, 28.0)));
			Camera->SetActorRotation((At - Camera->GetActorLocation()).Rotation());
			PC->SetViewTarget(Camera.Get());
		}
		else if (PC->GetViewTarget() != Me)
		{
			PC->SetViewTarget(Me);
		}
		const double Worked = Now - ActAt;
		const double Until = S.Act == TEXT("worn") ? Wow::Loadout::UseTime("bandage") + 0.8 : S.At;
		if (Worked < Until)
		{
			return false;
		}
		if (!bPictured)
		{
			bPictured = true;
			const UWowMedView* Med = Me->GetMed();
			if (S.Act != TEXT("worn") && S.Act != TEXT("hurt"))
			{
				Test->TestTrue(FString::Printf(TEXT("%s: it is being done"), *S.Name), Med && Med->Doing() != Wow::Medic::Act::None);
			}
			Test->AddInfo(FString::Printf(TEXT("KIT %s: act %d, %.2f of it done, the weapon down by %.2f"), *S.Name, Med ? static_cast<int32>(Med->Doing()) : -1, Med ? Med->Share() : 0.f, Med ? Med->WeaponDown() : 0.f));
			FScreenshotRequest::RequestScreenshot(TEXT("Kit_") + S.Name, false, false);
			return false;
		}
		// Left off (as a sprint does): the hands must be gone soon.
		L->HealLeft = 0.0;
		L->HealKind.clear();
		Press(PC, EKeys::F, false);
		if (S.bCrouched)
		{
			Press(PC, EKeys::C, false);
		}
		Next();
		return false;
	}

private:
	static void Press(APlayerController* PC, const FKey& K, bool bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}

	void Next()
	{
		bPictured = false;
		++Index;
		Since = -1.0;
	}

	void Lay(UWorld* World, UWowLootSubsystem* Loot, AWowCharacter* Me, const FKitShot& S)
	{
		if (S.Name == TEXT("Loot_all") || S.Name == TEXT("Loot_near"))
		{
			Loot->Clear();
			TArray<FWowLootItem> Things;
			const auto Thing = [&Things](Kind K, int32 Level = 2, FName Gun = NAME_None)
			{
				FWowLootItem I;
				I.Kind = static_cast<int32>(K);
				I.Level = Level;
				I.Weapon = Gun;
				Things.Add(I);
			};
			for (const TCHAR* Gun : {TEXT("rifle"), TEXT("dmr"), TEXT("shotgun"), TEXT("pistol")})
			{
				Thing(Kind::Gun, 2, Gun);
			}
			for (int32 L = 1; L <= 3; ++L)
			{
				Thing(Kind::Vest, L);
				Thing(Kind::Helmet, L);
				Thing(Kind::Backpack, L);
			}
			for (const Kind K : {Kind::Bandage, Kind::Kit, Kind::Syringe, Kind::Pills, Kind::Grenade, Kind::Smoke, Kind::Flash})
			{
				Thing(K);
			}
			for (int32 B = 0; B < 4; ++B)
			{
				Thing(Kind::Ammo);
			}
			const FVector Feet = Home - FVector(0, 0, Me->GetSimpleCollisionHalfHeight());
			const FRotator Way(0.0, Ahead.Yaw, 0.0);
			for (int32 I = 0; I < Things.Num(); ++I)
			{
				// (Rows of six; the small things in front.)
				const int32 K = Things.Num() - 1 - I;
				Loot->Spawn(Things[I], Feet + Way.RotateVector(FVector(130.0 + 62.0 * (K / 6), -150.0 + 60.0 * (K % 6), 0.0)));
			}
			return;
		}
		if (Loot->Lying().Num() < 50 || S.Name.EndsWith(TEXT("_0")))
		{
			Loot->Clear();
			const AWowPlayArea* Place = AWowPlayArea::In(World);
			TArray<FName> Guns = Me->GetWeapon()->GetRowNames();
			TArray<FVector> Spots = Place ? Place->Loot : TArray<FVector>();
			FRandomStream Deal(7920);
			for (int32 I = Spots.Num() - 1; I > 0; --I)
			{
				Spots.Swap(I, Deal.RandRange(0, I));
			}
			const double T0 = FPlatformTime::Seconds();
			Loot->FillSpots(Spots, 7920u, Guns, Me);
			const double Took = FPlatformTime::Seconds() - T0;
			int32 High = 0, Lean = 0;
			for (const TWeakObjectPtr<AWowPickup>& P : Loot->Lying())
			{
				FHitResult Hit;
				const FVector At = P->GetActorLocation();
				Lean += P->Leans() ? 1 : 0;
				// (Set on something: the street or the floor is a hand's height or more below, beside it.)
				High += World->LineTraceSingleByObjectType(Hit, At + P->GetActorForwardVector() * 70.0 + FVector(0, 0, 10.0), At + P->GetActorForwardVector() * 70.0 - FVector(0, 0, 25.0), FCollisionObjectQueryParams(ECC_WorldStatic)) ? 0 : 1;
			}
			Test->AddInfo(FString::Printf(TEXT("KIT loot: %d places, %d filled in %.1f ms, %d on something high, %d guns leant"), Spots.Num(), Loot->Lying().Num(), Took * 1000.0, High, Lean));
		}
	}

	bool Things(UWorld* World, APlayerController* PC, UWowLootSubsystem* Loot, const FKitShot& S, double For)
	{
		if (!Camera.IsValid())
		{
			Camera = World->SpawnActor<ACameraActor>();
			Camera->GetCameraComponent()->bConstrainAspectRatio = false;
		}
		Camera->GetCameraComponent()->SetFieldOfView(S.Name == TEXT("Loot_near") ? 40.f : 60.f);
		const FRotator Way(0.0, Ahead.Yaw, 0.0);
		if (S.Lying < 0)
		{
			const FVector Eye = Home + FVector(0, 0, 75.0);
			const FVector To = Home + Way.RotateVector(FVector(S.Name == TEXT("Loot_near") ? 170.0 : 250.0, 0.0, -90.0));
			Camera->SetActorLocation(Eye);
			Camera->SetActorRotation((To - Eye).Rotation());
		}
		else if (Loot->Lying().Num() > 0)
		{
			const AWowPickup* P = Loot->Lying()[(S.Lying * 37 + 5) % Loot->Lying().Num()].Get();
			const FVector At = P ? P->GetActorLocation() : Home;
			// (From the side that is open: a man's height, two steps off.)
			FVector Best = At + FVector(150.0, 0.0, 130.0);
			double Far = -1.0;
			for (int32 I = 0; I < 12; ++I)
			{
				const FVector Off = FRotator(0.0, 30.0 * I, 0.0).Vector() * 190.0 + FVector(0, 0, 125.0);
				FHitResult Hit;
				const double D = World->LineTraceSingleByObjectType(Hit, At + FVector(0, 0, 12.0), At + Off, FCollisionObjectQueryParams(ECC_WorldStatic)) ? Hit.Distance - 15.0 : Off.Size();
				if (D > Far)
				{
					Far = D;
					Best = At + FVector(0, 0, 12.0) + Off.GetSafeNormal() * D;
				}
			}
			Camera->SetActorLocation(Best);
			Camera->SetActorRotation((At + FVector(0, 0, 10.0) - Best).Rotation());
		}
		PC->SetViewTarget(Camera.Get());
		if (S.Name == TEXT("Loot_near") && Loot->Lying().Num() > 0)
		{
			for (int32 I = 0; I < Loot->Lying().Num(); I += 3)
			{
				Loot->Lying()[I]->SetNear(true);
			}
		}
		if (S.Name == TEXT("Loot_cost"))
		{
			return Cost(Loot, For);
		}
		if (For < 2.2)
		{
			return false;
		}
		if (!bPictured)
		{
			bPictured = true;
			FScreenshotRequest::RequestScreenshot(TEXT("Kit_") + S.Name, false, false);
			return false;
		}
		Next();
		return false;
	}

	// The same view with the things and without, by turns: what they cost.
	bool Cost(UWowLootSubsystem* Loot, double For)
	{
		constexpr double Turn = 2.0;
		constexpr int32 Turns = 6;
		const int32 Now = static_cast<int32>(For / Turn);
		if (Now >= Turns)
		{
			Test->AddInfo(FString::Printf(TEXT("KIT cost of %d things: %.2f ms a frame with them (%d frames), %.2f without (%d)"), Loot->Lying().Num(),
				Spent[0] / FMath::Max(1, Frames[0]) * 1000.0, Frames[0], Spent[1] / FMath::Max(1, Frames[1]) * 1000.0, Frames[1]));
			Next();
			return false;
		}
		const int32 Off = Now % 2;
		for (const TWeakObjectPtr<AWowPickup>& P : Loot->Lying())
		{
			if (P->IsHidden() != (Off == 1))
			{
				P->SetActorHiddenInGame(Off == 1);
			}
		}
		// (The first of each turn is the change's own.)
		if (For - Now * Turn > 0.5)
		{
			Spent[Off] += FApp::GetDeltaTime();
			++Frames[Off];
		}
		return false;
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FKitShot> Shots;
	int32 Index = 0;
	double Since = -1.0;
	double ActAt = 0.0;
	bool bActed = false;
	bool bPictured = false;
	double Spent[2] = {0.0, 0.0};
	int32 Frames[2] = {0, 0};
	FVector Home = FVector::ZeroVector;
	FRotator Ahead = FRotator::ZeroRotator;
	TWeakObjectPtr<ACameraActor> Camera;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowKitTest, "WorldOfWarriors.Kit.Look",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowKitTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowKitCommand(this));
	return true;
}

#endif
