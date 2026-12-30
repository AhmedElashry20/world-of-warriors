// Pictures of the open map from chosen places at a chosen hour, with the frame rate at each: to judge
// the look by, and to lay beside the Godot version's (docs/review). Tools/look.sh runs it:
//   -WowViews="name,x,y,z,tx,ty,tz;..."  the eye and what it looks at, in the map's own metres
//   -WowHour=16.5                        the hour of the day (default: the map's own light)
//   -WowTries="name:command|command;..." every view again for each, after its console commands
//                                        (set SkyAtmosphereComponent MieAnisotropy 0.6): to tune a map's air by;
//                                        "name@0.4:command" is taken so many seconds after them (something going up)
// The pictures are Saved/Screenshots/*/Look_<name>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Core/WowConvert.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "Game/WowGameState.h"
#include "Components/StaticMeshComponent.h"
#include "DynamicRHI.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInterface.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "ShaderCompiler.h"
#include "UnrealClient.h"

namespace
{
	constexpr double SettleSeconds = 6.0;   // (the light gathers, the textures and streets stream in)
	constexpr double CountSeconds = 4.0;

	struct FView
	{
		FString Name;
		FVector Eye;
		FVector At;
		TArray<FString> Before;             // commands to give first
		double Settles = SettleSeconds;
	};
}

class FWowLookCommand : public IAutomationLatentCommand
{
public:
	explicit FWowLookCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Line;
		FParse::Value(FCommandLine::Get(), TEXT("WowViews="), Line, false);
		TArray<FString> Each;
		Line.TrimQuotes().ParseIntoArray(Each, TEXT(";"));
		for (const FString& One : Each)
		{
			TArray<FString> P;
			One.ParseIntoArray(P, TEXT(","));
			if (P.Num() != 7)
			{
				Test->AddError(FString::Printf(TEXT("Not a view: %s"), *One));
				continue;
			}
			double N[6];
			for (int32 I = 0; I < 6; ++I)
			{
				N[I] = FCString::Atod(*P[I + 1]);
			}
			Views.Add({P[0], Place(N[0], N[1], N[2]), Place(N[3], N[4], N[5]), {}, SettleSeconds});
		}
		FString Tries;
		if (FParse::Value(FCommandLine::Get(), TEXT("WowTries="), Tries, false))
		{
			const TArray<FView> Plain = MoveTemp(Views);
			Views.Reset();
			Tries.TrimQuotes().ParseIntoArray(Each, TEXT(";"));
			for (const FString& One : Each)
			{
				FString Name, Commands;
				if (!One.Split(TEXT(":"), &Name, &Commands))
				{
					Test->AddError(FString::Printf(TEXT("Not a try: %s"), *One));
					continue;
				}
				double Settles = SettleSeconds;
				FString Bare, After;
				if (Name.Split(TEXT("@"), &Bare, &After))
				{
					Name = Bare;
					Settles = FCString::Atod(*After);
				}
				for (FView V : Plain)
				{
					V.Settles = Settles;
					V.Name += TEXT("_") + Name;
					Commands.ParseIntoArray(V.Before, TEXT("|"));
					Views.Add(MoveTemp(V));
				}
			}
		}
		Test->TestTrue(TEXT("There are views to take (-WowViews)"), Views.Num() > 0);
	}

	virtual bool Update() override
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
		if (Index >= Views.Num())
		{
			return !FScreenshotRequest::IsScreenshotRequested();
		}
		if (!PC || !GS)
		{
			return false;
		}
		const double Now = FPlatformTime::Seconds();
		if (!Camera.IsValid())
		{
			Camera = World->SpawnActor<ACameraActor>();
			Camera->GetCameraComponent()->bConstrainAspectRatio = false;
			Camera->GetCameraComponent()->SetFieldOfView(90.f);
			SetHour(*GS);
			Since = -1.0;
		}
		// (A respawn takes the view back to the soldier.)
		if (PC->GetViewTarget() != Camera.Get())
		{
			PC->SetViewTarget(Camera.Get());
		}
		if (Since < 0.0)
		{
			for (const FString& Command : Views[Index].Before)
			{
				GEngine->Exec(World, *Command);
			}
			Camera->SetActorLocationAndRotation(Views[Index].Eye, (Views[Index].At - Views[Index].Eye).Rotation());
			Since = Now;
			Frames = 0;
			return false;
		}
		// Not before the shaders are there: the default grey would be pictured.
		if (GShaderCompilingManager && GShaderCompilingManager->IsCompiling())
		{
			Since = Now;
			return false;
		}
		const double Settles = Views[Index].Settles;
		if (Now - Since < Settles)
		{
			Frames = GFrameCounter;
			CountFrom = Now;
			GpuMs = 0.0;
			return false;
		}
		GpuMs += FPlatformTime::ToMilliseconds(RHIGetGPUFrameCycles());
		if (Now - CountFrom < (Settles < SettleSeconds ? 0.0 : CountSeconds))
		{
			return false;
		}
		Test->AddInfo(FString::Printf(TEXT("VIEW %s: %.1f frames a second, the GPU %.1f ms"), *Views[Index].Name, static_cast<double>(GFrameCounter - Frames) / FMath::Max(Now - CountFrom, 0.001),
			GpuMs / FMath::Max<double>(static_cast<double>(GFrameCounter - Frames), 1.0)));
		// What the middle of the picture is of: the piece and its material.
		FHitResult Hit;
		FCollisionQueryParams Query(NAME_None, true);
		Query.bReturnFaceIndex = true;
		const FVector Eye = Camera->GetActorLocation();
		if (World->LineTraceSingleByChannel(Hit, Eye, Eye + Camera->GetActorForwardVector() * 30000.0, ECC_Visibility, Query) && Hit.GetComponent())
		{
			int32 Section = INDEX_NONE;
			const UMaterialInterface* Look = Hit.GetComponent()->GetMaterialFromCollisionFaceIndex(Hit.FaceIndex, Section);
			const UStaticMeshComponent* Piece = Cast<UStaticMeshComponent>(Hit.GetComponent());
			FString Looks = Look ? Look->GetName() : FString();
			for (int32 M = 0; !Look && M < FMath::Min(Hit.GetComponent()->GetNumMaterials(), 12); ++M)
			{
				Looks += (M ? TEXT(" ") : TEXT("")) + GetNameSafe(Hit.GetComponent()->GetMaterial(M));
			}
			Test->AddInfo(FString::Printf(TEXT("SEES %s: %s, mesh %s, %.1f m, of %s"), *Views[Index].Name, *GetNameSafe(Hit.GetActor()), *GetNameSafe(Piece ? Piece->GetStaticMesh().Get() : nullptr),
				Hit.Distance * 0.01, *Looks));
		}
		FScreenshotRequest::RequestScreenshot(TEXT("Look_") + Views[Index].Name, false, false);
		++Index;
		Since = -1.0;
		return false;
	}

private:
	static FVector Place(double X, double Y, double Z) { return WowConvert::ToUnreal(Wow::Vec3{X, Y, Z}); }

	static void SetHour(AWowGameState& GS)
	{
		float Hour = -1.f;
		if (!FParse::Value(FCommandLine::Get(), TEXT("WowHour="), Hour) || Hour < 0.f)
		{
			return;
		}
		GS.MatchHour = Hour;
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FView> Views;
	int32 Index = 0;
	TWeakObjectPtr<ACameraActor> Camera;
	double Since = -1.0;
	double CountFrom = 0.0;
	uint64 Frames = 0;
	double GpuMs = 0.0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowLookTest, "WorldOfWarriors.Look.Map",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowLookTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowLookCommand(this));
	return true;
}

#endif
