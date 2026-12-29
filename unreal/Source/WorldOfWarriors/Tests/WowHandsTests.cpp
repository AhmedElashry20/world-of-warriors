// What the player's own hands do, moment by moment: each scene (aiming, a burst, a reload, a run, a draw,
// a throw ...) pictured several times on its way, with each weapon, to judge the motion by. The clock
// goes a sixtieth of a second a frame however long a picture takes. Tools/hands.sh runs it:
//   -WowHands=rifle_reload,shotgun_fire   only the scenes whose names begin with one of these
// The pictures are Saved/Screenshots/*/Hands_<weapon>_<scene>_<number>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowArmsComponent.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"
#include "ShaderCompiler.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"

namespace
{
	struct FTouch
	{
		double At;
		FKey Key;
		bool bDown;
	};

	struct FHandsScene
	{
		FString Name;
		FName Row;
		TArray<FTouch> Touches;
		TArray<double> At;    // when it is pictured, seconds from its beginning
		int32 Ammo = -1;      // in the weapon when it begins (-1: full)
		bool bHurt = false;   // with a wound to dress, a syringe and pills to take
		bool bWall = false;   // facing a wall at arm's length
	};

	constexpr double Settle = 1.4;  // before a scene begins

	void Touch(APlayerController* PC, const FKey& K, bool bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}
}

class FWowHandsCommand : public IAutomationLatentCommand
{
public:
	explicit FWowHandsCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Asked;
		FParse::Value(FCommandLine::Get(), TEXT("WowHands="), Asked, false);
		Asked.ParseIntoArray(Only, TEXT(","));
		const FKey Fire = EKeys::LeftMouseButton, Aim = EKeys::RightMouseButton;
		for (const TCHAR* Row : {TEXT("rifle"), TEXT("ar_01"), TEXT("ar_04"), TEXT("dmr"), TEXT("shotgun"), TEXT("pistol"), TEXT("lmg_01"), TEXT("smg_01"), TEXT("smg_02"), TEXT("pst_05"), TEXT("snp_01")})
		{
			Add(Row, TEXT("hold"), {}, {0.0});
			Add(Row, TEXT("aim"), {{0.0, Aim, true}, {0.8, Aim, false}}, {0.03, 0.08, 0.13, 0.2, 0.6, 0.9});
			Add(Row, TEXT("fire"), {{0.0, Fire, true}, {0.5, Fire, false}}, {0.02, 0.05, 0.085, 0.15, 0.3, 0.55, 0.7});
			Add(Row, TEXT("aimfire"), {{0.0, Aim, true}, {0.5, Fire, true}, {0.9, Fire, false}, {1.2, Aim, false}}, {0.45, 0.52, 0.55, 0.60, 0.75, 1.0});
			Add(Row, TEXT("reload"), {{0.0, EKeys::R, true}, {0.1, EKeys::R, false}}, {0.2, 0.42, 0.62, 0.9, 1.2, 1.5, 1.75, 2.0}).Ammo = 5;
			Add(Row, TEXT("empty"), {{0.0, EKeys::R, true}, {0.1, EKeys::R, false}}, {0.2, 0.4, 0.7, 1.1, 1.45, 1.7, 1.95, 2.15, 2.4}).Ammo = 0;
			Add(Row, TEXT("sprint"), {{0.0, EKeys::W, true}, {0.0, EKeys::LeftShift, true}, {2.6, EKeys::LeftShift, false}, {2.6, EKeys::W, false}}, {0.15, 0.3, 0.7, 0.85, 1.0, 2.2, 2.5, 2.75});
			Add(Row, TEXT("draw"), {{0.0, EKeys::Two, true}, {0.05, EKeys::Two, false}, {0.8, EKeys::One, true}, {0.85, EKeys::One, false}}, {0.05, 0.12, 0.2, 0.3, 0.6, 0.95, 1.1, 1.3});
			Add(Row, TEXT("throw"), {{0.0, EKeys::G, true}, {1.0, EKeys::G, false}}, {0.15, 0.32, 0.42, 0.5, 0.65, 0.95, 1.1, 1.2, 1.35, 1.6});
			Add(Row, TEXT("bandage"), {{0.0, EKeys::H, true}, {0.1, EKeys::H, false}}, {0.3, 0.8, 1.5, 2.2, 3.0, 3.8, 4.3}).bHurt = true;
			Add(Row, TEXT("pills"), {{0.0, EKeys::J, true}, {0.1, EKeys::J, false}}, {0.3, 0.7, 1.1, 1.5, 1.9}).bHurt = true;
			Add(Row, TEXT("blow"), {{0.0, EKeys::MiddleMouseButton, true}, {0.1, EKeys::MiddleMouseButton, false}}, {0.05, 0.1, 0.17, 0.24, 0.35});
			Add(Row, TEXT("fists"), {{0.0, EKeys::Four, true}, {0.05, EKeys::Four, false}, {0.9, Fire, true}, {0.95, Fire, false}, {1.8, EKeys::Four, true}, {1.85, EKeys::Four, false}}, {0.2, 0.7, 0.98, 1.05, 1.15, 2.1});
			Add(Row, TEXT("look"), {{0.0, EKeys::I, true}, {0.05, EKeys::I, false}}, {0.4, 0.9, 1.5, 2.1, 2.7, 3.2});
			Add(Row, TEXT("crouch"), {{0.0, EKeys::C, true}, {0.8, EKeys::C, false}}, {0.7});
			Add(Row, TEXT("prone"), {{0.0, EKeys::Z, true}, {1.4, EKeys::Z, false}}, {1.3});
			Add(Row, TEXT("wall"), {}, {0.5}).bWall = true;
		}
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
		if (Index >= Scenes.Num())
		{
			FApp::SetUseFixedTimeStep(false);
			return true;
		}
		for (TActorIterator<AWowBotController> It(World); World && It; ++It)
		{
			It->SetActorTickEnabled(false);
			if (It->GetPawn())
			{
				It->GetPawn()->ConsumeMovementInputVector();
				It->GetPawn()->SetActorHiddenInGame(true);
				It->GetPawn()->SetActorEnableCollision(false);
				It->GetPawn()->SetActorTickEnabled(false);
			}
		}
		UWowWeaponComponent* Gun = Me ? Me->GetWeapon() : nullptr;
		Wow::Loadout* L = Gun ? Gun->GetLoadout() : nullptr;
		if (!L || !Me->IsAlive() || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			return false;
		}
		FApp::SetUseFixedTimeStep(true);
		FApp::SetFixedDeltaTime(1.0 / 60.0);
		const FHandsScene& S = Scenes[Index];
		const double Now = World->GetTimeSeconds();
		if (Since < 0.0)
		{
			if (Home.IsZero())
			{
				Home = Me->GetActorLocation();
				Ahead = PC->GetControlRotation();
			}
			Me->TeleportTo(Home, FRotator(0.0, Ahead.Yaw, 0.0));
			PC->SetControlRotation(FRotator(-4.0, Ahead.Yaw, 0.0));
			const int32 I = Gun->IndexOf(S.Row);
			if (!Test->TestTrue(FString::Printf(TEXT("There is a %s"), *S.Row.ToString()), I >= 0))
			{
				++Index;
				return false;
			}
			L->ChoosePrimary(I);  // (the pistol is no primary: that leaves it as it was)
			L->Refill();
			Touch(PC, S.Row == FName("pistol") ? EKeys::Two : EKeys::One, true);
			if (S.Ammo >= 0)
			{
				L->Weapons[static_cast<size_t>(I)].Ammo = S.Ammo;
			}
			if (S.bHurt)
			{
				Me->GetVitals()->HealTo(100.f);
				Me->GetVitals()->ApplyDamage(40.f, false, false, nullptr, TEXT("test"));
				L->Pills = 2;
			}
			Gun->Changed();
			Since = Now;
			NextTouch = NextShot = 0;
			return false;
		}
		const double For = Now - Since - Settle;
		if (For < 0.0)
		{
			if (For > -1.2)
			{
				Touch(PC, S.Row == FName("pistol") ? EKeys::Two : EKeys::One, false);
			}
			if (S.bWall && For > -0.9)
			{
				Face(World, PC, Me);
			}
			return false;
		}
		while (NextTouch < S.Touches.Num() && For >= S.Touches[NextTouch].At)
		{
			Touch(PC, S.Touches[NextTouch].Key, S.Touches[NextTouch].bDown);
			++NextTouch;
		}
		if (NextShot < S.At.Num())
		{
			if (For >= S.At[NextShot])
			{
				const bool bSeen = Me->GetHands() && ((Me->GetHands()->IsSeen() && Me->GetArms()->WasRecentlyRendered(0.1f)) || Gun->IsScoped());
				Test->TestTrue(FString::Printf(TEXT("%s: the hands are seen at %.2f"), *S.Name, S.At[NextShot]), bSeen);
				FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Hands_%s_%02d"), *S.Name, NextShot), false, false);
				++NextShot;
			}
			return false;
		}
		if (NextTouch < S.Touches.Num())
		{
			return false;
		}
		++Index;
		Since = -1.0;
		return false;
	}

private:
	FHandsScene& Add(const TCHAR* Row, const TCHAR* Word, TArray<FTouch> Touches, TArray<double> At)
	{
		static FHandsScene None;
		const FString Name = FString::Printf(TEXT("%s_%s"), Row, Word);
		bool bAsked = Only.IsEmpty() ? FCString::Strcmp(Row, TEXT("rifle")) == 0 : false;
		for (const FString& O : Only)
		{
			bAsked |= Name.StartsWith(O) || (O.StartsWith(TEXT("*")) && Name.EndsWith(O.Mid(1)));
		}
		if (!bAsked)
		{
			return None;
		}
		return Scenes.Add_GetRef({Name, FName(Row), MoveTemp(Touches), MoveTemp(At)});
	}

	// Up against the nearest wall there is.
	void Face(UWorld* World, APlayerController* PC, AWowCharacter* Me)
	{
		FHitResult Best;
		Best.Distance = 1.0e9f;
		const FVector Eye = Me->GetActorLocation() + FVector(0.0, 0.0, 60.0);
		for (int32 Way = 0; Way < 32; ++Way)
		{
			FHitResult Hit;
			const FVector To = Eye + FRotator(0.0, Way * 11.25, 0.0).Vector() * 6000.0;
			if (World->LineTraceSingleByObjectType(Hit, Eye, To, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)) && Hit.Distance < Best.Distance)
			{
				Best = Hit;
			}
		}
		if (Best.bBlockingHit)
		{
			const FVector Out = FVector(Best.ImpactNormal.X, Best.ImpactNormal.Y, 0.0).GetSafeNormal();
			Me->TeleportTo(FVector(Best.ImpactPoint.X, Best.ImpactPoint.Y, Me->GetActorLocation().Z) + Out * 45.0, (-Out).Rotation());
			PC->SetControlRotation((-Out).Rotation());
		}
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FString> Only;
	TArray<FHandsScene> Scenes;
	int32 Index = 0;
	int32 NextTouch = 0;
	int32 NextShot = 0;
	double Since = -1.0;
	FVector Home = FVector::ZeroVector;
	FRotator Ahead = FRotator::ZeroRotator;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowHandsTest, "WorldOfWarriors.Hands.Scenes",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowHandsTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowHandsCommand(this));
	return true;
}

#endif
