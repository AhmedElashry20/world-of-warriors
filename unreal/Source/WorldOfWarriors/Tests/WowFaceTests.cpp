// The soldiers' faces pictured close: each man's in the sun and in his own shade, from the front and from
// the side, and what one face does (a blink, a look aside, aiming, wincing, spent, dead). Tools/faces.sh
// runs it; by night with "?time=night" after the map.
//   -WowFaces=Salem_  only the pictures whose names hold this
// The pictures are Saved/Screenshots/*/Face_<name>.png. With no heads made (Tools/import_faces.py) there
// is nothing to picture, and the soldier must still be dressed.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/DirectionalLight.h"
#include "Engine/Engine.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "Player/WowFaceComponent.h"
#include "Player/WowLookComponent.h"
#include "ShaderCompiler.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"

namespace
{
	struct FFacePicture
	{
		FString Name;
		int32 Face = 0;
		bool bSun = true;            // his face to the sun, or his back
		float Aside = 0.f;           // the camera's degrees round him from the front
		float Far = 62.f;            // cm from his eyes
		TMap<FName, float> Moves;    // what the face is held at
		bool bDead = false;
	};
}

class FWowFaceCommand : public IAutomationLatentCommand
{
public:
	explicit FWowFaceCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		AWowCharacter* Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		if (!Me || !Me->GetLook() || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()) || FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		for (TActorIterator<AWowBotController> It(World); It; ++It)
		{
			It->SetActorTickEnabled(false);
			if (It->GetPawn())
			{
				It->GetPawn()->ConsumeMovementInputVector();
				It->GetPawn()->SetActorHiddenInGame(true);
			}
		}
		UWowFaceComponent* Face = Me->FindComponentByClass<UWowFaceComponent>();
		if (!bListed)
		{
			bListed = true;
			Test->TestTrue(TEXT("The soldier is dressed"), Me->GetLook()->IsDressed());
			const UWowFaceSet* Set = GetDefault<UWowFaceSettings>()->FaceSet.LoadSynchronous();
			if (!Set || Set->Heads.IsEmpty())
			{
				Test->AddInfo(TEXT("FACE no heads on this machine (Tools/import_faces.py)"));
				return true;
			}
			if (!Test->TestNotNull(TEXT("He has a face"), Face))
			{
				return true;
			}
			List(*Set);
		}
		if (Index >= Pictures.Num())
		{
			return true;
		}
		const FFacePicture& P = Pictures[Index];
		const double Now = World->GetTimeSeconds();
		USkeletalMeshComponent* Body = Me->GetMesh();
		if (Since < 0.0)
		{
			Since = Now;
			// The sun, or the moon: the strongest that shines straight.
			float Best = -1.f;
			for (TActorIterator<ADirectionalLight> It(World); It; ++It)
			{
				if (It->GetLightComponent()->IsVisible() && It->GetLightComponent()->Intensity > Best)
				{
					Best = It->GetLightComponent()->Intensity;
					Sun = It->GetActorForwardVector();
				}
			}
			// (A little aside from the sun: light from straight ahead shows no shape.)
			const float Yaw = static_cast<float>((P.bSun ? -Sun : Sun).Rotation().Yaw) + 38.f;
			Me->SetActorRotation(FRotator(0.0, Yaw, 0.0));
			PC->SetControlRotation(FRotator(0.0, Yaw, 0.0));
			Face->ChooseFace(P.Face);
			Face->Hold(NAME_None, 0.f);
			for (const TPair<FName, float>& M : P.Moves)
			{
				Face->Hold(M.Key, M.Value);
			}
			for (USkeletalMeshComponent* C : {Body, static_cast<USkeletalMeshComponent*>(Face)})
			{
				// (The camera is not the player's own eyes, though the view is his.)
				C->SetOwnerNoSee(false);
				C->SetForcedLOD(1);
			}
			// (Nothing held between the camera and him.)
			for (USceneComponent* Holds : Body->GetAttachChildren())
			{
				if (Holds && Holds->IsA<UStaticMeshComponent>())
				{
					Holds->SetHiddenInGame(true);
				}
			}
			if (P.bDead && Me->IsAlive())
			{
				Me->GetVitals()->ApplyDamage(1000.f, true, true, nullptr, TEXT("test"));
			}
			return false;
		}
		if (!Camera.IsValid())
		{
			Camera = World->SpawnActor<ACameraActor>();
			Camera->GetCameraComponent()->bConstrainAspectRatio = false;
			Camera->GetCameraComponent()->SetFieldOfView(35.f);
		}
		const FVector Eyes = Face->GetSocketLocation(TEXT("CC_Base_L_Eye")) * 0.5 + Face->GetSocketLocation(TEXT("CC_Base_R_Eye")) * 0.5;
		// (By the head's own axes, not the soldier's: a rifle's hold bends the neck.)
		const FQuat Head = Face->FacingOf();
		const FVector Up = Head.RotateVector(FVector::ZAxisVector), At = Eyes - Up * 2.5;
		const FVector Way = Head.RotateVector(FVector::YAxisVector).RotateAngleAxis(P.Aside, Up);
		Camera->SetActorLocation(At + Way * P.Far);
		Camera->SetActorRotation(FRotationMatrix::MakeFromXZ(-Way, Up).ToQuat());
		PC->SetViewTarget(Camera.Get());
		// (Long enough for the eye's exposure, the textures and the shadows to settle.)
		if (Now - Since < (P.bDead ? 5.0 : Index == 0 ? 5.0 : 1.6))
		{
			return false;
		}
		FScreenshotRequest::RequestScreenshot(TEXT("Face_") + P.Name, false, false);
		Test->AddInfo(FString::Printf(TEXT("FACE %s: %s"), *P.Name, *Face->GetSkeletalMeshAsset()->GetName()));
		++Index;
		Since = -1.0;
		return false;
	}

private:
	void List(const UWowFaceSet& Set)
	{
		FString Only;
		FParse::Value(FCommandLine::Get(), TEXT("WowFaces="), Only);
		const auto Add = [this, &Only](const FFacePicture& P)
		{
			if (Only.IsEmpty() || P.Name.Contains(Only))
			{
				Pictures.Add(P);
			}
		};
		for (int32 K = 0; K < Set.Heads.Num(); ++K)
		{
			const FString Man = Set.Heads[K] ? Set.Heads[K]->GetName().Replace(TEXT("SK_Head_"), TEXT("")) : FString(TEXT("None"));
			const TMap<FName, float> Rest = {{TEXT("Squint"), 0.12f}};
			Add({Man + TEXT("_sun"), K, true, 0.f, 62.f, Rest});
			Add({Man + TEXT("_shade"), K, false, 0.f, 62.f, Rest});
			Add({Man + TEXT("_side"), K, true, 62.f, 62.f, Rest});
		}
		for (const TPair<FName, float>& M : TMap<FName, float>{{TEXT("BlinkL"), 1.f}, {TEXT("Squint"), 1.f}, {TEXT("Wide"), 1.f}, {TEXT("BrowDown"), 1.f}, {TEXT("LookUp"), 1.f},
			{TEXT("LookDown"), 1.f}, {TEXT("Jaw"), 1.f}, {TEXT("Press"), 1.f}, {TEXT("Pain"), 1.f}})
		{
			Add({TEXT("Move_") + M.Key.ToString(), 0, true, 20.f, 50.f, {{M.Key, M.Value}}});
		}
		Add({TEXT("Move_Shut"), 0, true, 20.f, 50.f, {{TEXT("BlinkL"), 1.f}, {TEXT("BlinkR"), 1.f}}});
		Add({TEXT("Move_Alive"), 0, true, 20.f, 50.f});
		Add({TEXT("Dead"), 0, true, 0.f, 90.f, {}, true});
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FFacePicture> Pictures;
	TWeakObjectPtr<ACameraActor> Camera;
	FVector Sun = FVector(0.0, 0.0, -1.0);
	int32 Index = 0;
	double Since = -1.0;
	bool bListed = false;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowFaceTest, "WorldOfWarriors.Faces.Close",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowFaceTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowFaceCommand(this));
	return true;
}

#endif
