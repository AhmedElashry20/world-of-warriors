// How the wounded are raised (the combat operation's squads), played and pictured: a mate is shot and
// falls, crawls to his own, the player kneels to him and holds Use until he is up; another is raised
// seen from outside; then the player is down himself and a mate comes for him. Tools/revive.sh runs it.
// The pictures are Saved/Screenshots/*/Revive_<name>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowMedView.h"
#include "Combat/WowWeaponComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Fx/WowFxSubsystem.h"
#include "Game/WowGameState.h"
#include "Game/WowModes.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Player/WowCharacter.h"
#include "Player/WowFaceComponent.h"
#include "Player/WowLookComponent.h"
#include "Rules/WowCombat.h"
#include "Rules/WowMove.h"
#include "ShaderCompiler.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"
#include "World/WowPlayArea.h"

class FWowReviveCommand : public IAutomationLatentCommand
{
public:
	explicit FWowReviveCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		PC = World ? World->GetFirstPlayerController() : nullptr;
		if (!PC || !World->HasBegunPlay() || FScreenshotRequest::IsScreenshotRequested() || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			return false;
		}
		if (!First.IsValid() && !bAgain)
		{
			// The round anew, its soldiers on the ground at once.
			bAgain = true;
			First = World;
			// (Told before anybody is given a body: the class's own numbers are set by its constructor.)
			Opened = FGameModeEvents::OnGameModeInitializedEvent().AddLambda([](AGameModeBase* Mode) {
				if (AWowCombatOpGameMode* Kind = Cast<AWowCombatOpGameMode>(Mode))
				{
					Kind->bDropFromPlane = false;
					Kind->Warmup = 3.f;
				}
			});
			World->ServerTravel(TEXT("?Restart"));
			return false;
		}
		const AWowGameState* GS = World->GetGameState<AWowGameState>();
		Me = PC->GetPawn<AWowCharacter>();
		if (First.Get() == World || !GS || GS->Phase != EWowMatchPhase::Playing || !Me)
		{
			return false;
		}
		const double Now = World->GetTimeSeconds();
		if (Beats.IsEmpty())
		{
			if (!Gather(*World) || !FindGround(*World))
			{
				return Over();
			}
			Plan();
			At = Now;
		}
		for (TActorIterator<AWowBotController> It(World); It; ++It)
		{
			const bool bActs = Acts.Contains(*It);
			It->SetActorTickEnabled(bActs);
			if (!bActs && It->GetPawn())
			{
				It->GetPawn()->ConsumeMovementInputVector();
			}
		}
		if (Index >= Beats.Num())
		{
			return Over();
		}
		const FBeat& B = Beats[Index];
		if (B.Until ? !B.Until() && Now - At < B.After : Now - At < B.After)
		{
			return false;
		}
		if (B.Do)
		{
			B.Do();
		}
		if (!B.Picture.IsEmpty())
		{
			FScreenshotRequest::RequestScreenshot(TEXT("Revive_") + B.Picture, PC->GetViewTarget() == Me, false);
		}
		At = Now;
		++Index;
		return false;
	}

private:
	struct FBeat
	{
		double After = 0.0;          // seconds after the one before (with `Until`, the longest it waits)
		FString Picture;
		TFunction<void()> Do;
		TFunction<bool()> Until;
	};

	bool Over()
	{
		FGameModeEvents::OnGameModeInitializedEvent().Remove(Opened);
		return true;
	}

	static void Press(APlayerController* Who, const FKey& K, bool bDown)
	{
		Who->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}

	// Two of the player's own, a rifle in everybody's hands, the rest out of the way.
	bool Gather(UWorld& World)
	{
		const AWowPlayerState* Mine = Me->GetPlayerState<AWowPlayerState>();
		for (TActorIterator<AWowCharacter> It(&World); It; ++It)
		{
			const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
			if (!PS)
			{
				continue;
			}
			const bool bMine = Mine && PS->Team == Mine->Team;
			if (bMine && *It != Me && !Mates[1])
			{
				(Mates[0] ? Mates[1] : Mates[0]) = *It;
			}
			else if (*It != Me)
			{
				Foe = bMine ? Foe : It->GetController();
				It->SetActorHiddenInGame(true);
				It->SetActorEnableCollision(false);
				It->SetActorTickEnabled(false);
				continue;
			}
			UWowWeaponComponent* Gun = It->GetWeapon();
			if (Wow::Loadout* L = Gun ? Gun->GetLoadout() : nullptr)
			{
				L->Slot = 0;
				L->ChoosePrimary(Gun->IndexOf(FName("rifle")));
				L->Refill();
				Gun->Changed();
			}
		}
		return Test->TestTrue(TEXT("The player has two of his own, and an enemy"), Mates[0] && Mates[1] && Foe);
	}

	// Open ground near the landmark, and the way it is longest.
	bool FindGround(UWorld& World)
	{
		const AWowPlayArea* Place = AWowPlayArea::In(&World);
		double Worth = -1.0;
		for (const FVector& P : Place ? Place->Streets : TArray<FVector>{Me->FeetLocation()})
		{
			if (Place && FVector::Dist2D(P, Place->Landmark) > 9000.0)
			{
				continue;
			}
			const FVector Breast = P + FVector(0.0, 0.0, 110.0);
			double Least = 900.0, Most = 0.0;
			FVector Long = FVector::ForwardVector;
			for (int32 K = 0; K < 16; ++K)
			{
				const FVector Way = FRotator(0.0, 22.5 * K, 0.0).Vector();
				FHitResult Hit;
				const bool bHit = World.LineTraceSingleByChannel(Hit, Breast, Breast + Way * 6000.0, ECC_Visibility);
				const double Free = bHit ? Hit.Distance : 6000.0;
				Least = FMath::Min(Least, Free);
				if (Free > Most)
				{
					Most = Free;
					Long = Way;
				}
			}
			if (const double W = Least * 4.0 + Most * 0.3; W > Worth)
			{
				FHitResult Down;
				if (World.LineTraceSingleByChannel(Down, Breast, Breast - FVector(0.0, 0.0, 400.0), ECC_Visibility))
				{
					Worth = W;
					Spot = Down.ImpactPoint;
					// (What lies behind is the street's length: it is seen from his side.)
					Ahead = Long.Rotation().Yaw + 90.0;
				}
			}
		}
		return Test->TestTrue(TEXT("There is open ground to do it on"), Worth > 0.0);
	}

	void Stand(AWowCharacter* Who, const FVector& Feet, double Yaw, double Pitch = 0.0) const
	{
		Who->TeleportTo(Feet + FVector(0.0, 0.0, Who->GetSimpleCollisionHalfHeight() + 4.0), FRotator(0.0, Yaw, 0.0), false, true);
		if (Who->GetController())
		{
			Who->GetController()->SetControlRotation(FRotator(Pitch, Yaw, 0.0));
		}
	}

	// Seen from `Side` degrees about the scene (0: from where the one on the ground looks).
	void See(const FVector& Middle, double Side, double Far, double High)
	{
		if (!Camera.IsValid())
		{
			Camera = PC->GetWorld()->SpawnActor<ACameraActor>();
			Camera->GetCameraComponent()->bConstrainAspectRatio = false;
			Camera->GetCameraComponent()->SetFieldOfView(50.f);
		}
		const FVector Eye = Middle + FRotator(0.0, Ahead + Side, 0.0).Vector() * Far + FVector(0.0, 0.0, High);
		Camera->SetActorLocationAndRotation(Eye, (Middle - Eye).Rotation());
		PC->SetViewTarget(Camera.Get());
	}
	void OwnEyes() { PC->SetViewTarget(Me); }

	// Shot down by an enemy in front of him.
	void Shot(AWowCharacter* Who)
	{
		const FRotator Turn = Who->GetActorRotation();
		const FVector Where = Who->FeetLocation() + Turn.RotateVector(FVector(15.0, 8.0, 125.0));
		if (Who->GetLook())
		{
			Who->GetLook()->Struck(Where, Turn.RotateVector(FVector(-1.0, 0.0, 0.0)), 60.f);
		}
		if (UWowFxSubsystem* Fx = Who->GetWorld()->GetSubsystem<UWowFxSubsystem>())
		{
			Fx->Hit(Who, Where, Turn.RotateVector(FVector(-1.0, 0.0, 0.0)), 60.f, false);
		}
		Who->GetVitals()->ApplyDamage(1000.f, false, true, Foe, FName("rifle"));
		Test->TestTrue(TEXT("Shot with a mate standing he falls, and lives"), Who->IsAlive() && Who->IsKnocked());
	}

	void Raised(AWowCharacter* Who, const TCHAR* Whom) const
	{
		Test->TestTrue(FString::Printf(TEXT("%s is up again"), Whom), Who->IsAlive() && !Who->IsKnocked());
		Test->TestTrue(FString::Printf(TEXT("%s has little health (%.0f)"), Whom, Who->GetVitals()->GetHealth()), FMath::Abs(Who->GetVitals()->GetHealth() - Wow::Downed::RevivedHp) < 8.0);
	}

	FVector On(double Forward, double Right) const { return Spot + FRotator(0.0, Ahead, 0.0).RotateVector(FVector(Forward, Right, 0.0)); }

	void Plan()
	{
		const auto Say = [this](double After, const TCHAR* Picture) { Beats.Add({After, Picture}); };
		const auto Then = [this](double After, TFunction<void()> Do) { Beats.Add({After, FString(), MoveTemp(Do)}); };
		const auto Once = [this](double Longest, TFunction<bool()> Until, TFunction<void()> Do = nullptr) { Beats.Add({Longest, FString(), MoveTemp(Do), MoveTemp(Until)}); };
		const FVector Low(0.0, 0.0, 45.0), Mid(0.0, 0.0, 75.0);

		// 1. A mate falls.
		Then(0.5, [this, Mid]() {
			Stand(Me, On(330.0, 30.0), Ahead + 180.0);
			Stand(Mates[0], On(0.0, 0.0), Ahead);
			Stand(Mates[1], On(-900.0, 300.0), Ahead);
			See(Spot + Mid, 62.0, 430.0, 45.0);
		});
		for (int32 I = 0; I < 6; ++I)
		{
			Then(I == 0 ? 0.1 : 0.5, [this, I]() {
				const UWowFaceComponent* F = Mates[0]->FindComponentByClass<UWowFaceComponent>();
				UE_LOG(LogTemp, Display, TEXT("FACE %d: %s, made %d, drawn %d, seen %d, lately %d, waits for its shaders %d, skull at %s, body's %s"), I, F && F->GetSkeletalMeshAsset() ? *F->GetSkeletalMeshAsset()->GetName() : TEXT("none"),
					F && F->IsRenderStateCreated(), F && F->SceneProxy != nullptr, F && F->IsVisible(), F && F->WasRecentlyRendered(0.25f), F && F->IsPSOPrecaching(),
					F ? *F->GetBoneLocation(FName("CC_Base_Head")).ToCompactString() : TEXT("-"), *Mates[0]->GetMesh()->GetBoneLocation(FName("CC_Base_Head")).ToCompactString());
			});
		}
		Say(0.4, TEXT("fall_0"));
		Then(0.1, [this]() { Shot(Mates[0]); });
		for (int32 I = 1; I <= 5; ++I)
		{
			Say(I == 1 ? 0.12 : 0.26, *FString::Printf(TEXT("fall_%d"), I));
		}
		// 2. He crawls to the nearest of his own.
		Then(0.9, [this]() { Acts.Add(Mates[0]->GetController()); });
		for (int32 I = 0; I < 3; ++I)
		{
			Then(0.7, [this, Low]() { See(Mates[0]->FeetLocation() + Low * 0.6, 50.0, 300.0, 55.0); });
			Say(0.25, *FString::Printf(TEXT("crawl_%d"), I));
		}
		// 3. The player comes to him, kneels, and holds Use until he is up: by his own eyes.
		Then(0.1, [this]() {
			Acts.Reset();
			const FVector Him = Mates[0]->FeetLocation();
			const FRotator Side(0.0, Ahead + 55.0, 0.0);
			Stand(Me, Him + Side.Vector() * 105.0, Side.Yaw + 180.0, -42.0);
			OwnEyes();
		});
		Say(1.2, TEXT("eyes_0_ask"));
		Then(0.1, [this]() {
			Press(PC, EKeys::F, true);
			Began = PC->GetWorld()->GetTimeSeconds();
		});
		for (int32 I = 1; I <= 5; ++I)
		{
			Say(I == 1 ? 0.8 : 0.85, *FString::Printf(TEXT("eyes_%d"), I));
		}
		Once(4.0, [this]() { return !Mates[0]->IsKnocked(); }, [this]() {
			const double For = PC->GetWorld()->GetTimeSeconds() - Began;
			Raised(Mates[0], TEXT("The mate"));
			Test->TestTrue(FString::Printf(TEXT("It took five seconds (%.2f)"), For), FMath::Abs(For - Wow::Downed::ReviveTime) < 0.4);
			Press(PC, EKeys::F, false);
			Acts.Add(Mates[0]->GetController());
			PC->SetControlRotation(FRotator(-14.0, PC->GetControlRotation().Yaw, 0.0));
		});
		Say(0.45, TEXT("eyes_6_up"));
		Say(0.6, TEXT("eyes_7_up"));
		Say(1.2, TEXT("eyes_8_up"));

		// 4. The other mate, seen from outside.
		Then(0.2, [this, Low]() {
			Acts.Reset();
			Stand(Mates[0], On(-900.0, 300.0), Ahead);
			Stand(Mates[1], On(0.0, 0.0), Ahead);
			Stand(Me, On(330.0, 30.0), Ahead + 180.0);
			See(Spot + Low, 62.0, 330.0, 50.0);
		});
		Then(1.0, [this]() { Shot(Mates[1]); });
		Then(2.2, [this, Low]() {
			const FVector Him = Mates[1]->FeetLocation();
			const FRotator Side(0.0, Ahead - 75.0, 0.0);
			Stand(Me, Him + Side.Vector() * 140.0, Side.Yaw + 180.0, -42.0);
			See(Him + Low, 70.0, 300.0, 40.0);
		});
		Say(0.6, TEXT("seen_0"));
		Then(0.1, [this]() { Press(PC, EKeys::F, true); });
		Say(0.9, TEXT("seen_1"));
		Say(0.8, TEXT("seen_2"));
		Then(0.05, [this, Low]() { See(Mates[1]->FeetLocation() + Low * 0.9, 15.0, 260.0, 60.0); });
		Say(0.45, TEXT("seen_3"));
		Then(0.05, [this, Low]() { See(Mates[1]->FeetLocation() + Low * 0.7, 120.0, 170.0, 45.0); });
		Say(0.45, TEXT("seen_4_close"));
		Say(0.5, TEXT("seen_5_close"));
		Then(0.05, [this, Low]() { See(Mates[1]->FeetLocation() + Low, 70.0, 340.0, 45.0); });
		Once(4.0, [this]() { return !Mates[1]->IsKnocked(); }, [this]() {
			Raised(Mates[1], TEXT("The second"));
			Acts.Add(Mates[1]->GetController());
			Press(PC, EKeys::F, false);
		});
		for (int32 I = 0; I < 5; ++I)
		{
			Say(I == 0 ? 0.15 : 0.3, *FString::Printf(TEXT("seen_up_%d"), I));
		}

		// 5. The player down, and a mate comes for him.
		Then(0.3, [this]() {
			Acts.Reset();
			Stand(Me, On(0.0, 0.0), Ahead, -4.0);
			Stand(Mates[0], On(620.0, 60.0), Ahead + 180.0);
			Stand(Mates[1], On(-900.0, 300.0), Ahead);
			OwnEyes();
		});
		Then(1.0, [this]() { Shot(Me); });
		Say(0.35, TEXT("me_0"));
		Say(1.2, TEXT("me_1_down"));
		Then(0.1, [this]() { Acts.Add(Mates[0]->GetController()); });
		Once(20.0, [this]() { return Me->ReviveShare() > 0.22f; }, [this]() {
			Test->TestTrue(TEXT("A mate comes for the player"), Me->ReviveShare() > 0.2f);
			const UWowMedView* Med = Mates[0]->GetMed();
			Test->TestTrue(TEXT("He is seen dressing the wound"), Med && Med->Doing() == Wow::Medic::Act::Revive);
			const double Along = FMath::Abs(FVector::DotProduct(Mates[0]->FeetLocation() - UWowMedView::WoundOf(Me), Me->GetActorForwardVector()));
			Test->TestTrue(FString::Printf(TEXT("He kneels beside him, not over his head (%.0f cm along him)"), Along), Along < 60.0);
		});
		Say(0.3, TEXT("me_2_helped"));
		Say(0.7, TEXT("me_3_helped"));
		Then(0.05, [this, Low]() { See(Me->FeetLocation() + Low, 70.0, 320.0, 45.0); });
		Say(0.5, TEXT("me_4_seen"));
		Once(8.0, [this]() { return !Me->IsKnocked(); }, [this]() {
			Raised(Me, TEXT("The player"));
			Acts.Reset();
			OwnEyes();
		});
		Say(0.9, TEXT("me_5_up"));
	}

	FAutomationTestBase* Test = nullptr;
	TWeakObjectPtr<UWorld> First;
	bool bAgain = false;
	FDelegateHandle Opened;
	APlayerController* PC = nullptr;
	AWowCharacter* Me = nullptr;
	AWowCharacter* Mates[2] = {};
	AController* Foe = nullptr;
	TSet<const AActor*> Acts;      // the bots that act for themselves now
	TWeakObjectPtr<ACameraActor> Camera;
	FVector Spot = FVector::ZeroVector;
	double Ahead = 0.0;
	double Began = 0.0;
	TArray<FBeat> Beats;
	int32 Index = 0;
	double At = 0.0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowReviveTest, "WorldOfWarriors.Revive.Squad",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowReviveTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowReviveCommand(this));
	return true;
}

#endif
