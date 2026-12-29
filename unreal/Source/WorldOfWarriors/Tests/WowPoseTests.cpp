// The soldier pictured holding each kind of weapon, by the player's own eyes (at the hip, aimed,
// reloading, running) and by another's: every stance from the front, both sides and behind, and strips
// of him in motion (a step cycle, going down, a hit, a death ...): to judge the look by. The bots stand
// still meanwhile. Tools/poses.sh runs it:
//   -WowPoses=Fp_rifle,Strip_walk   only the pictures whose names hold one of these
// The pictures are Saved/Screenshots/*/Pose_<name>.png (Tools/pose/sheet.py lays them side by side).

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
#include "Player/WowLookComponent.h"
#include "Rules/WowCombat.h"
#include "ShaderCompiler.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"

namespace
{
	enum class EPose : uint8
	{
		Stand, Aim, Reload, Run, Crouch, Prone, Crawl, Dead,
		// Seen by others only.
		Ready, Walk, Jog, Back, Left, Diagonal, Sneak, AimCrouch, AimProne, LeanLeft, LeanRight, Up, Down, Fire, Turn, GetUp, Jump, HitChest, HitBack, HitHead, HitLeg, DeadBack, DeadLeft, DeadHead, DeadRun
	};

	struct FPose
	{
		FString Name;
		FName Row;
		EPose Pose = EPose::Stand;
		bool bSeen = false;       // by another
		// Where from (degrees about him: 0 his front, 90 his right), one picture each; or, with `Count`,
		// that many from the first, `Every` seconds apart.
		TArray<float> Sides = {40.f};
		int32 Count = 0;
		float Every = 0.f;
		float After = -1.f;       // the first, this long after it begins
		float Far = 370.f;
	};

	bool Lies(EPose P)
	{
		return P == EPose::Prone || P == EPose::Crawl || P == EPose::AimProne || P == EPose::GetUp;
	}
	bool Dies(EPose P)
	{
		return P == EPose::Dead || P == EPose::DeadBack || P == EPose::DeadLeft || P == EPose::DeadHead || P == EPose::DeadRun;
	}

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
		FString Words;
		FParse::Value(FCommandLine::Get(), TEXT("WowPoses="), Words, false);
		TArray<FString> Only;
		Words.ParseIntoArray(Only, TEXT(","));
		const auto Wanted = [Only](const FString& Name)
		{
			return Only.IsEmpty() || Only.ContainsByPredicate([&Name](const FString& W) { return Name.Contains(W); });
		};
		const auto Add = [this, &Wanted](const TCHAR* Row, EPose Pose, const TCHAR* Word, bool bSeen)
		{
			const FString Name = FString::Printf(TEXT("%s_%s_%s"), bSeen ? TEXT("Tp") : TEXT("Fp"), Row, Word);
			if (Wanted(Name))
			{
				FPose& P = Poses.AddDefaulted_GetRef();
				P.Name = Name;
				P.Row = FName(Row);
				P.Pose = Pose;
				P.bSeen = bSeen;
				P.Sides = bSeen ? TArray<float>{0.f, 90.f, 180.f, 270.f, 40.f} : TArray<float>{0.f};
			}
		};
		const auto Strip = [this, &Wanted](EPose Pose, const TCHAR* Word, float Side, int32 Count, float Every, float After, const TCHAR* Row = TEXT("rifle"))
		{
			const FString Name = FString::Printf(TEXT("Strip_%s"), Word);
			if (Wanted(Name))
			{
				Poses.Add({Name, FName(Row), Pose, true, {Side}, Count, Every, After, Dies(Pose) ? 480.f : 400.f});
			}
		};
		for (const TCHAR* Row : {TEXT("rifle"), TEXT("dmr"), TEXT("shotgun"), TEXT("pistol")})
		{
			Add(Row, EPose::Stand, TEXT("hip"), false);
			Add(Row, EPose::Aim, TEXT("aim"), false);
			Add(Row, EPose::Reload, TEXT("reload"), false);
			Add(Row, EPose::Run, TEXT("run"), false);
			Add(Row, EPose::Stand, TEXT("stand"), true);
			Add(Row, EPose::Ready, TEXT("ready"), true);
			Add(Row, EPose::Aim, TEXT("aim"), true);
			Add(Row, EPose::Walk, TEXT("walk"), true);
			Add(Row, EPose::Jog, TEXT("jog"), true);
			Add(Row, EPose::Run, TEXT("run"), true);
			Add(Row, EPose::Crouch, TEXT("crouch"), true);
			Add(Row, EPose::AimCrouch, TEXT("aimcrouch"), true);
			Add(Row, EPose::Prone, TEXT("prone"), true);
			Add(Row, EPose::AimProne, TEXT("aimprone"), true);
			Add(Row, EPose::Crawl, TEXT("crawl"), true);
		}
		for (const TPair<EPose, const TCHAR*>& P : {TPair<EPose, const TCHAR*>{EPose::LeanLeft, TEXT("leanleft")}, {EPose::LeanRight, TEXT("leanright")}, {EPose::Up, TEXT("up")}, {EPose::Down, TEXT("down")}, {EPose::Sneak, TEXT("sneak")}})
		{
			Add(TEXT("rifle"), P.Key, P.Value, true);
		}
		Strip(EPose::Walk, TEXT("walk"), 90.f, 8, 0.13f, 1.2f);
		Strip(EPose::Jog, TEXT("jog"), 90.f, 8, 0.1f, 1.2f);
		Strip(EPose::Run, TEXT("run"), 90.f, 8, 0.08f, 1.6f);
		Strip(EPose::Run, TEXT("runfront"), 20.f, 8, 0.08f, 1.6f);
		Strip(EPose::Back, TEXT("back"), 90.f, 8, 0.1f, 1.2f);
		Strip(EPose::Left, TEXT("left"), 0.f, 8, 0.1f, 1.2f);
		Strip(EPose::Diagonal, TEXT("diagonal"), 40.f, 8, 0.1f, 1.2f);
		Strip(EPose::Sneak, TEXT("sneak"), 90.f, 8, 0.13f, 1.4f);
		Strip(EPose::Crawl, TEXT("crawl"), 60.f, 8, 0.15f, 2.6f);
		Strip(EPose::Prone, TEXT("down"), 90.f, 8, 0.13f, 0.05f);
		Strip(EPose::GetUp, TEXT("getup"), 90.f, 8, 0.13f, 0.05f);
		Strip(EPose::Jump, TEXT("jump"), 90.f, 8, 0.13f, 0.05f);
		Strip(EPose::Turn, TEXT("turn"), 20.f, 8, 0.12f, 0.2f);
		Strip(EPose::Fire, TEXT("fire"), 60.f, 8, 0.05f, 0.1f);
		Strip(EPose::Reload, TEXT("reload"), 330.f, 8, 0.27f, 0.1f);
		Strip(EPose::Reload, TEXT("pistolreload"), 330.f, 8, 0.2f, 0.1f, TEXT("pistol"));
		Strip(EPose::HitChest, TEXT("hitchest"), 60.f, 8, 0.05f, 0.02f);
		Strip(EPose::HitBack, TEXT("hitback"), 60.f, 8, 0.05f, 0.02f);
		Strip(EPose::HitHead, TEXT("hithead"), 60.f, 8, 0.05f, 0.02f);
		Strip(EPose::HitLeg, TEXT("hitleg"), 60.f, 8, 0.05f, 0.02f);
		Strip(EPose::Dead, TEXT("deadfront"), 70.f, 8, 0.16f, 0.03f);
		Strip(EPose::DeadBack, TEXT("deadback"), 70.f, 8, 0.16f, 0.03f);
		Strip(EPose::DeadLeft, TEXT("deadleft"), 20.f, 8, 0.16f, 0.03f);
		Strip(EPose::DeadHead, TEXT("deadhead"), 70.f, 8, 0.16f, 0.03f, TEXT("pistol"));
		Strip(EPose::DeadRun, TEXT("deadrun"), 90.f, 8, 0.16f, 0.03f);
		// How he comes to lie, and that he lies still.
		Strip(EPose::Dead, TEXT("restfront"), 70.f, 2, 1.5f, 3.f);
		Strip(EPose::DeadBack, TEXT("restback"), 70.f, 2, 1.5f, 3.f);
		Strip(EPose::DeadLeft, TEXT("restleft"), 20.f, 2, 1.5f, 3.f);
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
		if (!Me || (!Me->IsAlive() && !(Dies(P.Pose) && bActed)) || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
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
		const double Settled = P.Pose == EPose::GetUp ? 2.6 : P.Pose == EPose::DeadRun ? 2.0 : 0.9;
		if (For < Settled)
		{
			if (!bBegun)
			{
				// What comes before what is pictured: lying before getting up, running before being shot.
				bBegun = true;
				Before(PC, P.Pose, true);
			}
			return false;   // (the new weapon settles in the hands)
		}
		if (!bActed)
		{
			bActed = true;
			Before(PC, P.Pose, false);
			Act(PC, Me, P.Pose, true);
		}
		if (P.bSeen && P.Pose != EPose::Stand && Me->GetLook())
		{
			Me->GetLook()->Alert();
		}
		if (P.Pose == EPose::Turn)
		{
			PC->SetControlRotation(FRotator(0.0, Ahead.Yaw + 110.0 * (For - Settled), 0.0));
		}
		if (P.bSeen)
		{
			if (!Camera.IsValid())
			{
				Camera = World->SpawnActor<ACameraActor>();
				Camera->GetCameraComponent()->bConstrainAspectRatio = false;
				Camera->GetCameraComponent()->SetFieldOfView(55.f);
			}
			// (A death began where the capsule stays.)
			FVector At = Me->GetActorLocation() - FVector(0.0, 0.0, Me->GetSimpleCollisionHalfHeight() - (Lies(P.Pose) && P.Count == 0 ? 35.0 : 85.0));
			if (Dies(P.Pose) && Me->GetMesh()->GetBoneIndex(FName("CC_Base_Hip")) != INDEX_NONE)
			{
				// (Between there and where he has fallen to.)
				const FVector Off = Me->GetMesh()->GetBoneLocation(FName("CC_Base_Hip")) - At;
				At += FVector(Off.X, Off.Y, 0.0) * 0.6;
			}
			const FRotator Way(0.0, Ahead.Yaw + P.Sides[FMath::Min(Taken, P.Sides.Num() - 1)], 0.0);
			Camera->SetActorLocation(At + Way.RotateVector(FVector(P.Far, 0.0, 35.0)));
			Camera->SetActorRotation((At - Camera->GetActorLocation()).Rotation());
			PC->SetViewTarget(Camera.Get());
		}
		else if (PC->GetViewTarget() != Me)
		{
			PC->SetViewTarget(Me);
		}
		const Wow::WeaponData* Data = Gun->HeldData();
		// (At ease the weapon comes down only when all has been quiet for a while.)
		const double First = P.After >= 0.f ? P.After : P.Pose == EPose::Reload && Data ? Data->ReloadTime * 0.45 : P.bSeen && P.Pose == EPose::Stand ? 7.0 : Lies(P.Pose) || Dies(P.Pose) ? 2.0 : 1.0;
		// (From another side: a moment for the picture to settle.)
		if (For < Settled + First + Taken * (P.Count > 0 ? P.Every : 0.3f))
		{
			return false;
		}
		if (!bPictured)
		{
			bPictured = true;
			Test->TestTrue(FString::Printf(TEXT("%s: the view stays level"), *P.Name), P.bSeen || FMath::Abs(FRotator::NormalizeAxis(PC->GetControlRotation().Pitch)) < 3.0);
			const FRotator Sees = PC->PlayerCameraManager->GetCameraRotation();
			const int32 Of = FMath::Max(P.Count, P.Sides.Num());
			const FString File = Of > 1 ? FString::Printf(TEXT("%s_%d"), *P.Name, Taken) : P.Name;
			Test->AddInfo(FString::Printf(TEXT("POSE %s: looks %.1f up (asked %.1f), recoil %.1f, field of view %.0f"), *P.Name, FRotator::NormalizeAxis(Sees.Pitch),
				FRotator::NormalizeAxis(PC->GetControlRotation().Pitch), Gun->RecoilDegrees().X, PC->PlayerCameraManager->GetFOVAngle()));
			FScreenshotRequest::RequestScreenshot(TEXT("Pose_") + File, !P.bSeen, false);
			return false;
		}
		bPictured = false;
		if (++Taken < FMath::Max(P.Count, P.Sides.Num()))
		{
			return false;
		}
		Taken = 0;
		bBegun = false;
		bActed = false;   // (else the next one's clock would start on this one's body)
		Act(PC, Me, P.Pose, false);
		++Index;
		Since = -1.0;
		return false;
	}

private:
	void Before(APlayerController* PC, EPose Pose, bool bBegin)
	{
		if (Pose == EPose::GetUp)
		{
			Press(PC, EKeys::Z, bBegin);
		}
		else if (Pose == EPose::DeadRun)
		{
			Press(PC, EKeys::W, bBegin);
		}
	}

	// A bullet that strikes him at `Local` (cm from his feet, his front +X), going `Way`.
	void Shoot(AWowCharacter* Me, const FVector& Local, const FVector& Way, bool bKill)
	{
		const FRotator Turn = Me->GetActorRotation();
		const FVector Where = Me->GetActorLocation() - FVector(0.0, 0.0, Me->GetSimpleCollisionHalfHeight()) + Turn.RotateVector(Local);
		if (Me->GetLook())
		{
			Me->GetLook()->Struck(Where, Turn.RotateVector(Way), 40.f);
		}
		if (bKill)
		{
			Me->FindComponentByClass<UWowVitalsComponent>()->ApplyDamage(1000.f, Local.Z > 150.0, true, nullptr, TEXT("test"));
		}
	}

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
		case EPose::Walk:
			Press(PC, EKeys::W, bBegin);
			Press(PC, EKeys::LeftAlt, bBegin);
			break;
		case EPose::Jog:
			Press(PC, EKeys::W, bBegin);
			break;
		case EPose::Back:
			Press(PC, EKeys::S, bBegin);
			break;
		case EPose::Left:
			Press(PC, EKeys::A, bBegin);
			break;
		case EPose::Diagonal:
			Press(PC, EKeys::W, bBegin);
			Press(PC, EKeys::D, bBegin);
			break;
		case EPose::Sneak:
			Press(PC, EKeys::W, bBegin);
			Press(PC, EKeys::C, bBegin);
			break;
		case EPose::AimCrouch:
			Press(PC, EKeys::C, bBegin);
			Press(PC, EKeys::RightMouseButton, bBegin);
			break;
		case EPose::AimProne:
			Press(PC, EKeys::Z, bBegin);
			Press(PC, EKeys::RightMouseButton, bBegin);
			break;
		case EPose::LeanLeft:
			Press(PC, EKeys::Q, bBegin);
			break;
		case EPose::LeanRight:
			Press(PC, EKeys::E, bBegin);
			break;
		case EPose::Up:
		case EPose::Down:
			Press(PC, EKeys::RightMouseButton, bBegin);
			PC->SetControlRotation(FRotator(bBegin ? (Pose == EPose::Up ? 40.0 : -40.0) : 0.0, Ahead.Yaw, 0.0));
			break;
		case EPose::Fire:
			Press(PC, EKeys::LeftMouseButton, bBegin);
			break;
		case EPose::Jump:
			Press(PC, EKeys::SpaceBar, bBegin);
			break;
		case EPose::HitChest:
		case EPose::Dead:
			if (bBegin)
			{
				Shoot(Me, FVector(15.0, 8.0, 130.0), FVector(-1.0, 0.0, 0.0), Pose == EPose::Dead);
			}
			break;
		case EPose::HitBack:
		case EPose::DeadBack:
			if (bBegin)
			{
				Shoot(Me, FVector(-15.0, -8.0, 130.0), FVector(1.0, 0.0, 0.0), Pose == EPose::DeadBack);
			}
			break;
		case EPose::HitHead:
		case EPose::DeadHead:
			if (bBegin)
			{
				Shoot(Me, FVector(12.0, 0.0, 166.0), FVector(-1.0, 0.0, -0.1), Pose == EPose::DeadHead);
			}
			break;
		case EPose::HitLeg:
			if (bBegin)
			{
				Shoot(Me, FVector(10.0, 12.0, 55.0), FVector(-1.0, 0.0, 0.0), false);
			}
			break;
		case EPose::DeadLeft:
			if (bBegin)
			{
				Shoot(Me, FVector(0.0, -20.0, 125.0), FVector(0.0, 1.0, 0.0), true);
			}
			break;
		case EPose::DeadRun:
			if (bBegin)
			{
				Shoot(Me, FVector(15.0, 0.0, 120.0), FVector(-1.0, 0.0, 0.0), true);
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
	bool bBegun = false;
	bool bPictured = false;
	int32 Taken = 0;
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
