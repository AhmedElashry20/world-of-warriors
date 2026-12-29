// The soldiers' faces pictured close: each man's in the sun and in his own shade, from the front and from
// the side, with the shemagh round the neck and over the face, and what one face does (a blink, a look aside,
// aiming, wincing, spent, dead). Tools/faces.sh runs it; by night with "?time=night" after the map.
// WorldOfWarriors.Faces.Cost measures ten of them near by, with their faces and without (Tools/faces.sh map cost).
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
#include "RHI.h"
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
		bool bHolds = false;         // as he stands in a match, his weapon in his hands; otherwise at rest, nothing before his face
		float Below = 2.5f;          // cm under his eyes that the camera looks at
		EWowShemagh Cloth = EWowShemagh::None;
		int32 Colour = 0;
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
			// (At rest the arms hang: held up to a rifle they hide his face.)
			if (!Moves)
			{
				Moves = Body->GetAnimClass();
			}
			UClass* Wants = P.bHolds || P.bDead ? Moves.Get() : nullptr;
			if (Body->GetAnimClass() != Wants)
			{
				Body->SetAnimInstanceClass(Wants);
			}
			Face->ChooseFace(P.Face);
			Face->ChooseShemagh(P.Cloth, P.Colour);
			Face->Hold(NAME_None, 0.f);
			for (const TPair<FName, float>& M : P.Moves)
			{
				Face->Hold(M.Key, M.Value);
			}
			TArray<USkeletalMeshComponent*> Worn = {Body, Face};
			for (USceneComponent* On : Face->GetAttachChildren())
			{
				if (USkeletalMeshComponent* Cloth = Cast<USkeletalMeshComponent>(On))
				{
					Worn.Add(Cloth);
				}
			}
			for (USkeletalMeshComponent* C : Worn)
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
					Holds->SetHiddenInGame(!P.bHolds);
					Cast<UStaticMeshComponent>(Holds)->SetOwnerNoSee(false);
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
		const FVector Up = P.bHolds ? FVector::ZAxisVector : Head.RotateVector(FVector::ZAxisVector), At = Eyes - Up * P.Below;
		const FVector Way = (P.bHolds ? Me->GetActorForwardVector() : Head.RotateVector(FVector::YAxisVector)).RotateAngleAxis(P.Aside, Up);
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
			FFacePicture Held;
			Held.Name = Man + TEXT("_held");
			Held.Face = K;
			Held.Aside = K % 2 ? 40.f : -40.f;
			Held.Far = 210.f;
			Held.Below = 22.f;
			Held.bHolds = true;
			Held.Cloth = static_cast<EWowShemagh>(K % 3);
			Held.Colour = K / 3 % 2;
			Add(Held);
		}
		for (const EWowShemagh Cloth : {EWowShemagh::Neck, EWowShemagh::Veil})
		{
			for (const float Aside : {0.f, 40.f, 100.f, 180.f})
			{
				FFacePicture P;
				P.Name = FString::Printf(TEXT("Shemagh_%s_%d"), Cloth == EWowShemagh::Neck ? TEXT("neck") : TEXT("veil"), FMath::RoundToInt32(Aside));
				P.Face = Cloth == EWowShemagh::Neck ? 0 : 1;
				P.Aside = Aside;
				P.Far = 95.f;
				P.Below = 14.f;
				P.Cloth = Cloth;
				P.Colour = Aside == 40.f ? 1 : 0;
				P.Moves = {{TEXT("Squint"), 0.12f}};
				Add(P);
			}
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
	TSubclassOf<UAnimInstance> Moves;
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

// Ten soldiers before the camera, two to nine metres off: what a frame takes with their faces on and with none,
// turn about, so that whatever else the machine does falls on both alike.
class FWowFaceCostCommand : public IAutomationLatentCommand
{
public:
	explicit FWowFaceCostCommand(FAutomationTestBase* InTest) : Test(InTest) {}

	virtual bool Update() override
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		AWowCharacter* Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		if (!Me || (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()))
		{
			return false;
		}
		const double Now = FPlatformTime::Seconds();
		if (Men.IsEmpty())
		{
			for (TActorIterator<AWowBotController> It(World); It; ++It)
			{
				It->SetActorTickEnabled(false);
				if (It->GetPawn())
				{
					It->GetPawn()->SetActorHiddenInGame(true);
				}
			}
			GEngine->Exec(World, TEXT("t.MaxFPS 0"));
			const FVector From = Me->GetActorLocation(), Ahead = Me->GetActorForwardVector(), Right = Me->GetActorRightVector();
			for (int32 K = 0; K < 10; ++K)
			{
				FActorSpawnParameters How;
				How.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
				const float Away = 200.f + 75.f * K;
				AWowCharacter* Man = World->SpawnActor<AWowCharacter>(Me->GetClass(), From + Ahead * Away + Right * ((K % 2 ? 0.28f : -0.28f) * Away), (-Ahead).Rotation(), How);
				UWowFaceComponent* Face = Man ? Man->FindComponentByClass<UWowFaceComponent>() : nullptr;
				if (!Face)
				{
					Test->AddInfo(TEXT("FACE no heads on this machine (Tools/import_faces.py)"));
					return true;
				}
				Face->ChooseFace(K % 6);
				Face->ChooseShemagh(static_cast<EWowShemagh>(K % 3), K % 2);
				Men.Add(Man);
			}
			Camera = World->SpawnActor<ACameraActor>(From + FVector(0, 0, 60), Ahead.Rotation());
			Camera->GetCameraComponent()->bConstrainAspectRatio = false;
			Camera->GetCameraComponent()->SetFieldOfView(80.f);
			PC->SetViewTarget(Camera.Get());
			Since = Now;
			return false;
		}
		if (Now - Since > (Turn == 0 ? 8.0 : 3.0))
		{
			if (Turn > 0 && Frames > 0)
			{
				Sum[Turn % 2] += (Now - Began) / Frames;
				Gpu[Turn % 2] += Drawn / Frames;
				++Times[Turn % 2];
			}
			if (++Turn > 8)
			{
				FScreenshotRequest::RequestScreenshot(TEXT("Face_Ten"), false, false);
				Test->AddInfo(FString::Printf(TEXT("FACE cost of ten: with faces %.2f ms a frame (GPU %.2f), without %.2f ms (GPU %.2f)"), Sum[0] / Times[0] * 1000.0, Gpu[0] / Times[0],
					Sum[1] / Times[1] * 1000.0, Gpu[1] / Times[1]));
				return true;
			}
			for (const TWeakObjectPtr<AWowCharacter>& Man : Men)
			{
				if (UWowFaceComponent* Face = Man.IsValid() ? Man->FindComponentByClass<UWowFaceComponent>() : nullptr)
				{
					Face->SetHiddenInGame(Turn % 2 == 1, true);
					Face->SetComponentTickEnabled(Turn % 2 == 0);
				}
			}
			Since = Now;
			Began = 0.0;
			Frames = 0;
			Drawn = 0.0;
		}
		else if (Now - Since > 1.0)
		{
			// (The first second of a turn is not counted: it brings its own hitches.)
			if (Began <= 0.0)
			{
				Began = Now;
				return false;
			}
			++Frames;
			Drawn += FPlatformTime::ToMilliseconds(RHIGetGPUFrameCycles());
		}
		return false;
	}

private:
	FAutomationTestBase* Test = nullptr;
	TArray<TWeakObjectPtr<AWowCharacter>> Men;
	TWeakObjectPtr<ACameraActor> Camera;
	double Since = 0.0;
	double Began = 0.0;
	double Drawn = 0.0;
	double Sum[2] = {};
	double Gpu[2] = {};
	int32 Times[2] = {};
	int32 Frames = 0;
	int32 Turn = 0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowFaceCostTest, "WorldOfWarriors.Faces.Cost",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowFaceCostTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowFaceCostCommand(this));
	return true;
}

#endif
