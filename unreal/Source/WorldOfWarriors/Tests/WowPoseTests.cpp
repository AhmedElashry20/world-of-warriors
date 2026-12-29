// The soldier pictured holding each kind of weapon, by the player's own eyes (at the hip, aimed,
// reloading, running) and by another's (standing, crouched, prone, reloading, running, dead): to judge
// the look by. The bots stand still meanwhile. Tools/poses.sh runs it:
//   -WowPoses=Fp_rifle   only the pictures whose names hold this
// The pictures are Saved/Screenshots/*/Pose_<name>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowWeaponComponent.h"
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

namespace
{
	enum class EPose : uint8 { Stand, Aim, Reload, Run, Crouch, Prone, Crawl, Dead };

	struct FPose
	{
		FString Name;
		FName Row;
		EPose Pose = EPose::Stand;
		bool bSeen = false;   // by another, from its front and side
	};

	void Press(APlayerController* PC, const FKey& K, bool bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}
}

class FWowPoseCommand : public IAutomationLatentCommand
{
public:
	explicit FWowPoseCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Only;
		FParse::Value(FCommandLine::Get(), TEXT("WowPoses="), Only);
		const auto Add = [this, &Only](const TCHAR* Row, EPose Pose, const TCHAR* Word, bool bSeen)
		{
			const FString Name = FString::Printf(TEXT("%s_%s_%s"), bSeen ? TEXT("Tp") : TEXT("Fp"), Row, Word);
			if (Only.IsEmpty() || Name.Contains(Only))
			{
				Poses.Add({Name, FName(Row), Pose, bSeen});
			}
		};
		for (const TCHAR* Row : {TEXT("rifle"), TEXT("dmr"), TEXT("shotgun"), TEXT("pistol")})
		{
			Add(Row, EPose::Stand, TEXT("hip"), false);
			Add(Row, EPose::Aim, TEXT("aim"), false);
			Add(Row, EPose::Reload, TEXT("reload"), false);
			Add(Row, EPose::Run, TEXT("run"), false);
			Add(Row, EPose::Stand, TEXT("stand"), true);
			Add(Row, EPose::Reload, TEXT("reload"), true);
			Add(Row, EPose::Run, TEXT("run"), true);
			Add(Row, EPose::Crouch, TEXT("crouch"), true);
			Add(Row, EPose::Prone, TEXT("prone"), true);
		}
		Add(TEXT("rifle"), EPose::Crawl, TEXT("crawl"), true);
		Add(TEXT("rifle"), EPose::Dead, TEXT("dead"), true);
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
		if (Index >= Poses.Num())
		{
			return !FScreenshotRequest::IsScreenshotRequested();
		}
		if (FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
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
		const FPose& P = Poses[Index];
		if (!Me || (!Me->IsAlive() && P.Pose != EPose::Dead) || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			return false;
		}
		UWowWeaponComponent* Gun = Me->GetWeapon();
		Wow::Loadout* L = Gun ? Gun->GetLoadout() : nullptr;
		if (!L)
		{
			return false;
		}
		const double Now = World->GetTimeSeconds();
		if (Since < 0.0)
		{
			if (Home.IsZero())
			{
				Home = Me->GetActorLocation();
				Ahead = PC->GetControlRotation();
			}
			Me->TeleportTo(Home, FRotator(0.0, Ahead.Yaw, 0.0));
			PC->SetControlRotation(FRotator(0.0, Ahead.Yaw, 0.0));
			const int32 I = Gun->IndexOf(P.Row);
			if (!Test->TestTrue(FString::Printf(TEXT("There is a %s"), *P.Row.ToString()), I >= 0))
			{
				return true;
			}
			L->Slot = P.Row == FName("pistol") ? 1 : 0;
			L->ChoosePrimary(I);   // (the pistol is no primary: that leaves it as it was)
			L->Refill();
			if (P.Pose == EPose::Reload)
			{
				L->Current().Ammo = FMath::Max(1, L->Current().Ammo / 2);
			}
			Gun->Changed();
			Since = Now;
			bActed = false;
			return false;
		}
		const double For = Now - Since;
		if (For < 0.9)
		{
			return false;   // (the new weapon settles in the hands)
		}
		if (!bActed)
		{
			bActed = true;
			Act(PC, Me, P.Pose, true);
		}
		if (P.bSeen)
		{
			if (!Camera.IsValid())
			{
				Camera = World->SpawnActor<ACameraActor>();
				Camera->GetCameraComponent()->bConstrainAspectRatio = false;
				Camera->GetCameraComponent()->SetFieldOfView(55.f);
			}
			const FVector At = Me->GetActorLocation() + FVector(0, 0, P.Pose == EPose::Prone || P.Pose == EPose::Crawl || P.Pose == EPose::Dead ? -40.0 : 0.0);
			const FRotator Way(0.0, Ahead.Yaw, 0.0);
			Camera->SetActorLocation(At + Way.RotateVector(FVector(230.0, 170.0, 40.0)));
			Camera->SetActorRotation((At - Camera->GetActorLocation()).Rotation());
			PC->SetViewTarget(Camera.Get());
		}
		else if (PC->GetViewTarget() != Me)
		{
			PC->SetViewTarget(Me);
		}
		const Wow::WeaponData* Data = Gun->HeldData();
		const double Until = 0.9 + (P.Pose == EPose::Reload && Data ? Data->ReloadTime * 0.45 : P.Pose == EPose::Prone || P.Pose == EPose::Crawl || P.Pose == EPose::Dead ? 2.0 : 1.0);
		if (For < Until)
		{
			return false;
		}
		if (!bPictured)
		{
			bPictured = true;
			Test->TestTrue(FString::Printf(TEXT("%s: the view stays level"), *P.Name), P.bSeen || FMath::Abs(FRotator::NormalizeAxis(PC->GetControlRotation().Pitch)) < 3.0);
			const FRotator Sees = PC->PlayerCameraManager->GetCameraRotation();
			Test->AddInfo(FString::Printf(TEXT("POSE %s: looks %.1f up (asked %.1f), recoil %.1f, field of view %.0f"), *P.Name, FRotator::NormalizeAxis(Sees.Pitch),
				FRotator::NormalizeAxis(PC->GetControlRotation().Pitch), Gun->RecoilDegrees().X, PC->PlayerCameraManager->GetFOVAngle()));
			FScreenshotRequest::RequestScreenshot(TEXT("Pose_") + P.Name, !P.bSeen, false);
			return false;
		}
		bPictured = false;
		Act(PC, Me, P.Pose, false);
		++Index;
		Since = -1.0;
		return false;
	}

private:
	void Act(APlayerController* PC, AWowCharacter* Me, EPose Pose, bool bBegin)
	{
		switch (Pose)
		{
		case EPose::Aim:
			Press(PC, EKeys::RightMouseButton, bBegin);
			break;
		case EPose::Reload:
			Press(PC, EKeys::R, bBegin);
			break;
		case EPose::Run:
			Press(PC, EKeys::W, bBegin);
			Press(PC, EKeys::LeftShift, bBegin);
			break;
		case EPose::Crouch:
			Press(PC, EKeys::C, bBegin);
			break;
		case EPose::Crawl:
			Press(PC, EKeys::W, bBegin);
			Press(PC, EKeys::Z, bBegin);
			break;
		case EPose::Prone:
			Press(PC, EKeys::Z, bBegin);
			break;
		case EPose::Dead:
			if (bBegin)
			{
				Me->FindComponentByClass<UWowVitalsComponent>()->ApplyDamage(1000.f, true, true, nullptr, TEXT("test"));
			}
			break;
		default:
			break;
		}
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FPose> Poses;
	int32 Index = 0;
	double Since = -1.0;
	bool bActed = false;
	bool bPictured = false;
	FVector Home = FVector::ZeroVector;
	FRotator Ahead = FRotator::ZeroRotator;
	TWeakObjectPtr<ACameraActor> Camera;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowPoseTest, "WorldOfWarriors.Pose.Soldier",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowPoseTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowPoseCommand(this));
	return true;
}

#endif
