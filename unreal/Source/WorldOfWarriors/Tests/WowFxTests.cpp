// The effects pictured as they happen, in strips of moments (to judge the look by): shots, what a bullet
// strikes, blood, a hurt man's view, grenades, rain, a storm's wall. The clock runs by fixed steps, so
// that each picture is of the moment it is named for however long it takes to write. Tools/fx.sh runs it:
//   -WowFx=frag,smoke        only the scenes whose names hold one of these
//   -WowFxAt="x,y,z,tx,ty,tz" where they are played and looked at from, in the map's metres (default:
//                            before the player's start)
//   -WowHour=20              the hour of the day (default: the map's own light)
// The pictures are Saved/Screenshots/*/Fx_<scene>_<moment>.png.

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "AI/WowBotController.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Combat/WowWeaponComponent.h"
#include "Core/WowConvert.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Fx/WowFxCards.h"
#include "Fx/WowFxSubsystem.h"
#include "Game/WowGameState.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"
#include "ShaderCompiler.h"
#include "Survival/WowVitalsComponent.h"
#include "UnrealClient.h"
#include "World/WowStreetHarm.h"

namespace
{
	void PressKey(APlayerController* PC, const FKey& K, bool bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(K, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
	}
}

class FWowFxCommand : public IAutomationLatentCommand
{
public:
	explicit FWowFxCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Line;
		FParse::Value(FCommandLine::Get(), TEXT("WowFx="), Line, false);
		Line.TrimQuotes().ParseIntoArray(Only, TEXT(","));
		FString Spot;
		if (FParse::Value(FCommandLine::Get(), TEXT("WowFxAt="), Spot, false))
		{
			TArray<FString> P;
			Spot.TrimQuotes().ParseIntoArray(P, TEXT(","));
			if (P.Num() == 6)
			{
				double N[6];
				for (int32 I = 0; I < 6; ++I)
				{
					N[I] = FCString::Atod(*P[I]);
				}
				bPlaced = true;
				Home = WowConvert::ToUnreal(Wow::Vec3{N[0], N[1], N[2]});
				Ahead = (WowConvert::ToUnreal(Wow::Vec3{N[3], N[4], N[5]}) - Home).GetSafeNormal2D();
			}
		}
		MakeScenes();
		Test->TestTrue(TEXT("There are scenes to play (-WowFx)"), Scenes.Num() > 0);
	}

	virtual bool Update() override
	{
		World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		PC = World ? World->GetFirstPlayerController() : nullptr;
		Me = PC ? PC->GetPawn<AWowCharacter>() : nullptr;
		Fx = World ? World->GetSubsystem<UWowFxSubsystem>() : nullptr;
		if (Index >= Scenes.Num())
		{
			if (FScreenshotRequest::IsScreenshotRequested())
			{
				return false;
			}
			FApp::SetUseFixedTimeStep(false);
			return true;
		}
		if (!Fx || !PC)
		{
			return false;
		}
		if (GShaderCompilingManager && GShaderCompilingManager->IsCompiling())
		{
			return false;
		}
		FScene& S = Scenes[Index];
		if (Since < 0.0)
		{
			if (!Me || (!Me->IsAlive() && !bDied))
			{
				return false;
			}
			if (!Me->IsAlive())
			{
				return false;  // (he comes back by himself)
			}
			bDied = false;
			Ready();
			Clock = 0.0;
			Since = 0.0;
			Shot = 0;
			bBegun = false;
			FApp::SetUseFixedTimeStep(true);
			FApp::SetFixedDeltaTime(1.0 / 60.0);
			return false;
		}
		Clock += FApp::GetDeltaTime();
		Still();
		if (!bBegun)
		{
			Look(S);
			// (What it costs: the real time of the last two seconds' frames before its pictures.)
			if (Clock < S.Settle - 2.0 || CostFrames == 0)
			{
				CostFrom = FPlatformTime::Seconds();
				CostFrames = 0;
			}
			++CostFrames;
			if (Clock > S.Settle)
			{
				CostMs = CostFrames > 1 ? (FPlatformTime::Seconds() - CostFrom) * 1000.0 / (CostFrames - 1) : 0.0;
				CostFrames = 0;
				bBegun = true;
				Clock = 0.0;
				S.Begin();
			}
			return false;
		}
		Look(S);
		if (S.Each)
		{
			S.Each(Clock);
		}
		if (Shot < S.At.Num())
		{
			// (And what it costs while it is seen: from half a second after a picture to the next, where that is long enough.)
			if (Shot > 0 && S.At[Shot] - S.At[Shot - 1] > 2.0 && Clock > S.At[Shot - 1] + 0.5)
			{
				if (CostFrames == 0)
				{
					CostFrom = FPlatformTime::Seconds();
				}
				++CostFrames;
				if (Clock + 1e-4 >= S.At[Shot] && CostFrames > 1 && !FScreenshotRequest::IsScreenshotRequested())
				{
					Test->AddInfo(FString::Printf(TEXT("FX %s at %.1f s: %d cards, %.1f ms a frame"), *S.Name, S.At[Shot], Fx->GetCards() ? Fx->GetCards()->Num() : -1,
						(FPlatformTime::Seconds() - CostFrom) * 1000.0 / (CostFrames - 1)));
					CostFrames = 0;
				}
			}
			if (Clock + 1e-4 >= S.At[Shot] && !FScreenshotRequest::IsScreenshotRequested())
			{
				if (Shot == 0)
				{
					Test->AddInfo(FString::Printf(TEXT("FX %s: %d cards in the air, %.1f ms a frame before it"), *S.Name, Fx->GetCards() ? Fx->GetCards()->Num() : -1, CostMs));
				}
				FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Fx_%s_%d"), *S.Name, Shot), S.bOwn, false);
				++Shot;
			}
			return false;
		}
		if (FScreenshotRequest::IsScreenshotRequested())
		{
			return false;
		}
		if (S.End)
		{
			S.End();
		}
		bDied = Me && !Me->IsAlive();
		++Index;
		Since = -1.0;
		return false;
	}

private:
	struct FScene
	{
		FString Name;
		TFunction<void()> Begin;
		TArray<double> At;          // seconds after it begins
		FVector Eye;                // from Home: ahead, right, up (cm)
		FVector Sees;
		float Fov = 60.f;
		bool bOwn = false;          // through the player's own eyes (with what is on his screen)
		double Settle = 1.2;
		TFunction<void()> Ready;    // when he is set down, before it settles
		TFunction<void(double)> Each;
		TFunction<void()> End;
		bool bWallEye = false;      // close to the wall ahead
		double Aside = 0.0;         // (how far along it)
		bool bWallHim = false;      // the other soldier before that wall
		bool bHimAhead = false;     // the other soldier in the player's sight
		bool bHimSide = false;      // the other soldier faces the way the player does
		bool bFollow = false;       // the camera turns after the other soldier, wherever he falls
	};

	FVector Of(const FVector& In) const { return Home + Ahead * In.X + FVector(-Ahead.Y, Ahead.X, 0.0) * In.Y + FVector(0.0, 0.0, In.Z); }
	FVector WayOf(const FVector& In) const { return Of(In) - Home; }

	void Add(FScene&& S)
	{
		bool bWanted = Only.IsEmpty();
		for (const FString& O : Only)
		{
			bWanted |= S.Name.Contains(O);
		}
		if (bWanted)
		{
			Scenes.Add(MoveTemp(S));
		}
	}

	void MakeScenes()
	{
		const TArray<double> Quick = {0.0, 0.034, 0.067, 0.117, 0.2, 0.35, 0.6, 1.1};
		const TArray<double> Slow = {0.0, 0.05, 0.12, 0.25, 0.5, 1.0, 2.0, 4.0};
		// What each wall gives. The camera a metre and a half off, along the wall.
		static const TPair<const TCHAR*, Wow::Fx::Surface> Stuffs[] = {{TEXT("sand"), Wow::Fx::Surface::Sand}, {TEXT("plaster"), Wow::Fx::Surface::Plaster},
			{TEXT("limestone"), Wow::Fx::Surface::Limestone}, {TEXT("mud"), Wow::Fx::Surface::Mud}, {TEXT("asphalt"), Wow::Fx::Surface::Asphalt},
			{TEXT("metal"), Wow::Fx::Surface::Metal}, {TEXT("wood"), Wow::Fx::Surface::Wood}, {TEXT("glass"), Wow::Fx::Surface::Glass},
			{TEXT("water"), Wow::Fx::Surface::Water}, {TEXT("cloth"), Wow::Fx::Surface::Cloth}, {TEXT("tile"), Wow::Fx::Surface::Tile}, {TEXT("concrete"), Wow::Fx::Surface::Concrete}};
		int32 Placed = 0;
		for (const auto& St : Stuffs)
		{
			const Wow::Fx::Surface What = St.Value;
			// (Each in a place of its own: their holes stay.)
			const double Along = (Placed++ - 6) * 34.0;
			const bool bGround = What == Wow::Fx::Surface::Sand || What == Wow::Fx::Surface::Asphalt || What == Wow::Fx::Surface::Water || What == Wow::Fx::Surface::Tile;
			FScene S;
			S.Name = FString(TEXT("hit_")) + St.Key;
			S.At = Quick;
			S.Fov = 45.f;
			S.Settle = 0.4;
			S.Eye = bGround ? FVector(60.0, Along + 40.0, 60.0) : FVector(0.0, 0.0, 0.0);
			S.Sees = FVector(265.0, Along, bGround ? -72.0 : 0.0);
			S.Aside = Along;
			S.Begin = [this, What, bGround, Along]() {
				FVector At, N;
				if (bGround ? Ground(FVector(260.0, Along, 0.0), At, N) : Wall(At, N))
				{
					At += bGround ? FVector::ZeroVector : FVector::CrossProduct(FVector::UpVector, N).GetSafeNormal() * Along;
					Fx->Struck(What, At, N, bGround ? (WayOf(FVector(1.0, 0.0, 0.0)) * 0.9 - FVector(0, 0, 0.6)).GetSafeNormal() : (-N + FVector::CrossProduct(N, FVector::UpVector) * 0.25).GetSafeNormal());
				}
			};
			S.bWallEye = !bGround;
			Add(MoveTemp(S));
		}
		{
			// All the holes on one wall, close to.
			FScene S;
			S.Name = TEXT("holes");
			S.At = {2.6};
			S.Fov = 40.f;
			S.bWallEye = true;
			S.Begin = [this]() {
				FVector At, N;
				if (!Wall(At, N))
				{
					return;
				}
				const FVector Side = FVector::CrossProduct(FVector::UpVector, N).GetSafeNormal();
				const Wow::Fx::Surface Row[] = {Wow::Fx::Surface::Plaster, Wow::Fx::Surface::Limestone, Wow::Fx::Surface::Mud, Wow::Fx::Surface::Concrete, Wow::Fx::Surface::Metal, Wow::Fx::Surface::Wood, Wow::Fx::Surface::Glass, Wow::Fx::Surface::Tile, Wow::Fx::Surface::Cloth, Wow::Fx::Surface::Sand};
				for (int32 K = 0; K < 10; ++K)
				{
					const FVector To = At + Side * ((K % 5) * 22.0 - 44.0) + FVector(0, 0, K < 5 ? 12.0 : -12.0);
					Fx->Struck(Row[K], To, N, -N);
				}
				Fx->Struck(Wow::Fx::Surface::Plaster, At + FVector(0, 0, -36.0), N, (Side * 0.98 - N * 0.18).GetSafeNormal());
				Fx->Struck(Wow::Fx::Surface::Limestone, At + Side * 40.0 + FVector(0, 0, -36.0), N, (Side * 0.98 - N * 0.18).GetSafeNormal());
			};
			Add(MoveTemp(S));
		}
		// A soldier struck, from the side.
		for (const bool bWall : {false, true})
		{
			FScene S;
			S.Name = bWall ? TEXT("wound_wall") : TEXT("wound");
			S.At = {0.017, 0.05, 0.1, 0.17, 0.3, 0.6, 1.2, 4.0};
			S.Fov = 42.f;
			S.Eye = FVector(300.0, 330.0, 30.0);
			S.Sees = FVector(bWall ? 380.0 : 330.0, 0.0, 0.0);
			S.bWallHim = bWall;
			S.Begin = [this]() {
				if (AWowCharacter* H = Him())
				{
					Fx->Hit(H, H->GetActorLocation() + FVector(0, 0, 32.0) - WayOf(FVector(12.0, 0.0, 0.0)), WayOf(FVector(1.0, 0.05, -0.02)).GetSafeNormal(), 42.f, false);
				}
			};
			Add(MoveTemp(S));
		}
		{
			FScene S;
			S.Name = TEXT("clothes");
			S.At = {0.6, 8.0};
			S.Fov = 26.f;
			S.Eye = FVector(60.0, 160.0, 30.0);
			S.Sees = FVector(300.0, 0.0, 10.0);
			S.Begin = [this]() {
				if (AWowCharacter* H = Him())
				{
					const FVector Way = WayOf(FVector(1.0, -0.4, 0.0)).GetSafeNormal();
					Fx->Hit(H, H->GetActorLocation() + FVector(0, 0, 28.0) - Way * 12.0, Way, 34.f, false);
					Later = [this, Way]() {
						if (AWowCharacter* B = Him())
						{
							Fx->Hit(B, B->GetActorLocation() + FVector(0, 0, -38.0) - Way * 9.0 + WayOf(FVector(0.0, 9.0, 0.0)), Way, 26.f, false);
						}
					};
				}
			};
			S.Each = [this](double T) { if (T > 0.4 && Later) { Later(); Later = nullptr; } };
			Add(MoveTemp(S));
		}
		{
			FScene S;
			S.Name = TEXT("dies");
			S.At = {0.05, 0.4, 1.0, 2.5, 5.0, 10.0, 20.0, 60.0};
			S.Fov = 45.f;
			S.Eye = FVector(210.0, 330.0, 110.0);
			S.Sees = FVector(330.0, 0.0, -60.0);
			S.bFollow = true;
			S.Begin = [this]() {
				if (AWowCharacter* H = Him())
				{
					Fx->Hit(H, H->GetActorLocation() + FVector(0, 0, 32.0) - WayOf(FVector(12.0, 0.0, 0.0)), WayOf(FVector(1.0, 0.05, -0.02)).GetSafeNormal(), 60.f, true);
					H->GetVitals()->ApplyDamage(1000.f, false, true, nullptr, TEXT("test"));
				}
			};
			S.End = [this]() { Victim = nullptr; };
			Add(MoveTemp(S));
		}
		// The player's own gun, through his eyes and from beside him.
		for (const TCHAR* Row : {TEXT("rifle"), TEXT("dmr"), TEXT("shotgun"), TEXT("pistol")})
		{
			for (const bool bOwn : {true, false})
			{
				FScene S;
				S.Name = FString::Printf(TEXT("fire_%s_%s"), Row, bOwn ? TEXT("own") : TEXT("side"));
				S.At = {0.0, 0.017, 0.034, 0.05, 0.1, 0.2, 0.6, 1.4};
				S.bOwn = bOwn;
				S.Fov = 45.f;
				S.Eye = FVector(430.0, 250.0, 55.0);
				S.Sees = FVector(395.0, 0.0, 35.0);
				const FName Name(Row);
				S.Settle = 1.6;
				if (bOwn)
				{
					S.Ready = [this, Name]() { Hold(Me, Name); };
					S.Begin = [this]() { PressKey(PC, EKeys::LeftMouseButton, true); };
					S.Each = [this](double T) { if (T > 0.75) { PressKey(PC, EKeys::LeftMouseButton, false); } };
					S.End = [this]() { PressKey(PC, EKeys::LeftMouseButton, false); };
				}
				else
				{
					// (Another man, as the body holds the weapon: the player's own is in his arms.)
					S.bHimSide = true;
					S.Ready = [this, Name]() { Hold(Him(), Name); };
					S.Begin = [this]() { NextShot = 0.0; };
					S.Each = [this](double T) {
						AWowCharacter* H = Him();
						const UWowWeaponComponent* Gun = H ? H->GetWeapon() : nullptr;
						const Wow::WeaponData* Data = Gun ? Gun->HeldData() : nullptr;
						if (Data && T >= NextShot && T < (Data->bAutomatic ? 0.75 : 0.1))
						{
							NextShot += FMath::Max(0.05, Data->FireInterval());
							const FVector From = H->EyeLocation();
							TArray<FVector> Ends;
							for (int32 K = 0; K < FMath::Max(1, Data->Pellets); ++K)
							{
								Ends.Add(From + (Ahead + FVector(0.0, 0.0, 0.01 * K)) * 9000.0);
							}
							Fx->Volley(H, From, Ends, 0, Data);
						}
					};
				}
				Add(MoveTemp(S));
			}
		}
		{
			// Rounds passing, as another sees them.
			FScene S;
			S.Name = TEXT("tracer");
			S.At = {0.017, 0.034, 0.05, 0.067};
			S.Eye = FVector(0.0, 0.0, 60.0);
			S.Sees = FVector(3000.0, 0.0, 100.0);
			S.Begin = [this]() { Fx->Volley(nullptr, Of(FVector(200.0, 300.0, 40.0)), {Of(FVector(9000.0, 100.0, 150.0))}); };
			// (Every fourth round is one.)
			S.Ready = [this]() { for (int32 K = 0; K < 3; ++K) { Fx->Volley(nullptr, Of(FVector(200.0, 300.0, -400.0)), {Of(FVector(260.0, 300.0, -400.0))}); } };
			Add(MoveTemp(S));
		}
		{
			// The real thing: he fires, the server says whom he hit.
			FScene S;
			S.Name = TEXT("shoots");
			S.At = {0.05, 0.1, 0.2, 0.4, 0.8, 1.6, 3.0, 6.0};
			S.bOwn = true;
			S.Settle = 1.8;
			S.Ready = [this]() { Hold(Me, FName("rifle")); };
			S.Begin = [this]() { PressKey(PC, EKeys::LeftMouseButton, true); };
			S.Each = [this](double T) {
				if (T > 1.0) { PressKey(PC, EKeys::LeftMouseButton, false); }
			};
			S.End = [this]() { PressKey(PC, EKeys::LeftMouseButton, false); Victim = nullptr; };
			S.bHimAhead = true;
			Add(MoveTemp(S));
		}
		// Hurt: from the right, from the left behind, near death, dead.
		{
			FScene S;
			S.Name = TEXT("hurt");
			S.At = {0.034, 0.1, 0.25, 0.6, 1.4, 3.0};
			S.bOwn = true;
			S.Begin = [this]() { Fx->Hit(Me, Me->GetActorLocation(), WayOf(FVector(0.1, -1.0, 0.0)).GetSafeNormal(), 34.f, false); };
			Add(MoveTemp(S));
			FScene L;
			L.Name = TEXT("low");
			L.At = {0.5, 2.0, 2.1, 2.2, 2.35, 2.5};
			L.bOwn = true;
			L.Begin = [this]() { Me->GetVitals()->ApplyDamage(Me->GetVitals()->GetHealth() - 0.14f * Me->GetVitals()->GetMaxHealth(), false, true, nullptr, TEXT("test")); };
			L.End = [this]() { Me->GetVitals()->ApplyDamage(1000.f, false, true, nullptr, TEXT("test")); };
			Add(MoveTemp(L));
			FScene D;
			D.Name = TEXT("ownend");
			D.At = {0.05, 0.3, 0.6, 1.0, 1.6, 2.6, 3.5};
			D.bOwn = true;
			D.Begin = [this]() {
				Fx->Hit(Me, Me->GetActorLocation(), WayOf(FVector(-1.0, 0.2, 0.0)).GetSafeNormal(), 60.f, true);
				Me->GetVitals()->ApplyDamage(1000.f, false, true, nullptr, TEXT("test"));
			};
			Add(MoveTemp(D));
		}
		{
			FScene S;
			S.Name = TEXT("frag");
			S.At = {0.017, 0.05, 0.1, 0.2, 0.4, 0.9, 2.0, 5.0};
			S.Fov = 70.f;
			S.Eye = FVector(0.0, 0.0, 30.0);
			S.Sees = FVector(1200.0, 0.0, 180.0);
			S.Begin = [this]() { FVector At, N; Ground(FVector(1200.0, 0.0, 0.0), At, N); Fx->Burst(Wow::Throwables::Frag, At + FVector(0, 0, 5.0)); };
			S.End = [this]() {};
			Add(MoveTemp(S));
			FScene A;
			A.Name = TEXT("after");
			A.At = {0.0};
			A.Fov = 60.f;
			A.Settle = 12.0;
			A.Eye = FVector(700.0, 0.0, 90.0);
			A.Sees = FVector(1200.0, 0.0, -80.0);
			A.Ready = [this]() { FVector At, N; Ground(FVector(1200.0, 0.0, 0.0), At, N); Fx->Burst(Wow::Throwables::Frag, At + FVector(0, 0, 5.0)); };
			A.Begin = []() {};
			Add(MoveTemp(A));
			FScene C;
			C.Name = TEXT("smoke");
			C.At = {0.2, 0.7, 1.5, 3.0, 8.0, 20.0, 25.8, 27.2};
			C.Fov = 60.f;
			C.Eye = FVector(-200.0, 0.0, 30.0);
			C.Sees = FVector(1200.0, 0.0, 80.0);
			C.Begin = [this]() { FVector At, N; Ground(FVector(1200.0, 0.0, 0.0), At, N); Fx->Burst(Wow::Throwables::Smoke, At + FVector(0, 0, 5.0)); };
			Add(MoveTemp(C));
			FScene I;
			I.Name = TEXT("insmoke");
			I.At = {6.0};
			I.Fov = 80.f;
			I.Eye = FVector(1200.0, 0.0, 60.0);
			I.Sees = FVector(2400.0, 0.0, 80.0);
			I.Begin = [this]() { FVector At, N; Ground(FVector(1200.0, 0.0, 0.0), At, N); Fx->Burst(Wow::Throwables::Smoke, At + FVector(0, 0, 5.0)); };
			I.End = [this]() { };
			Add(MoveTemp(I));
			FScene F;
			F.Name = TEXT("stun");
			F.At = {0.017, 0.05, 0.1, 0.2, 0.6, 1.5};
			F.Fov = 60.f;
			F.Eye = FVector(0.0, 0.0, 30.0);
			F.Sees = FVector(900.0, 0.0, 50.0);
			F.Begin = [this]() { FVector At, N; Ground(FVector(900.0, 0.0, 0.0), At, N); Fx->Burst(Wow::Throwables::Flash, At + FVector(0, 0, 5.0)); };
			Add(MoveTemp(F));
		}
		for (const bool bNear : {false, true})
		{
			// The nearest parked car goes up, and burns.
			FScene S;
			S.Name = bNear ? TEXT("carnear") : TEXT("carfire");
			S.At = {0.05, 0.15, 0.4, 1.0, 2.5, 6.0, 14.0, 32.0};
			S.Fov = 62.f;
			S.Settle = 3.0;
			S.Begin = [this, bNear]() {
				UWowStreetHarm* Harm = World->GetSubsystem<UWowStreetHarm>();
				FVector Car;
				if (!Harm || !Harm->NearestCar(Home, Car))
				{
					Test->AddError(TEXT("no car stands here"));
					return;
				}
				Harm->Burnt(Car, true);
				// From where nothing stands between: the clearest of sixteen ways.
				double Best = -1.0;
				for (int32 I = 0; I < 16; ++I)
				{
					const FVector Way = FRotator(0.0, I * 22.5, 0.0).Vector();
					FHitResult Hit;
					FCollisionQueryParams Params(SCENE_QUERY_STAT(WowFxCarView), false);
					const FVector From = Car + FVector(0.0, 0.0, 210.0) + Way * 230.0;
					const double Clear = World->LineTraceSingleByChannel(Hit, From, From + Way * 900.0, ECC_Visibility, Params) ? Hit.Distance : 900.0;
					if (Clear > Best)
					{
						Best = Clear;
						CarEye = Car + Way * (bNear ? 420.0 : FMath::Clamp(Clear + 180.0, 420.0, 1000.0)) + FVector(0.0, 0.0, 170.0);
					}
				}
				CarSees = Car + FVector(0.0, 0.0, bNear ? 110.0 : 190.0);
			};
			S.End = [this]() { CarEye = FVector::ZeroVector; };
			Add(MoveTemp(S));
		}
		for (const bool bOwn : {false, true})
		{
			// Somebody stood in the fuel that burns beside it, and then out of it: seen from the road, or through his own eyes.
			FScene S;
			S.Name = bOwn ? TEXT("carown") : TEXT("carman");
			S.At = {1.9, 2.3, 3.0, 4.0, 4.6, 5.4, 6.6, 9.0};
			S.Fov = 55.f;
			S.bOwn = bOwn;
			S.Settle = 3.0;
			S.Ready = [this, bOwn]() { if (bOwn) { Hold(Me, FName("rifle")); } };
			S.Begin = [this]() {
				UWowStreetHarm* Harm = World->GetSubsystem<UWowStreetHarm>();
				FVector Car;
				if (!Harm || !Harm->NearestCar(Home + Ahead * 3000.0, Car))
				{
					Test->AddError(TEXT("no car stands here"));
					return;
				}
				Harm->Blasted(Car, nullptr);
				CarSees = Car;
				FireSpot = FVector::ZeroVector;
			};
			S.Each = [this, bOwn](double T) {
				UWowStreetHarm* Harm = World->GetSubsystem<UWowStreetHarm>();
				AWowCharacter* Who = bOwn ? Me : Him();
				if (!Harm || !Who || T < 1.3)
				{
					return;
				}
				if (FireSpot.IsZero())
				{
					if (!Harm->NearestFire(CarSees, FireSpot))
					{
						Test->AddError(TEXT("no fuel burns by it"));
						FireSpot = FVector(1.0, 0.0, 0.0);
						return;
					}
					FireOut = (FireSpot - CarSees).GetSafeNormal2D();
					// Seen from the side nothing stands in the way of: along the car if it can be.
					const FVector Side(-FireOut.Y, FireOut.X, 0.0);
					CarSees = FireSpot + FVector(0.0, 0.0, 92.0);
					double Best = -1.0;
					for (const FVector& Way : {Side, Side * -1.0, (Side + FireOut).GetSafeNormal(), (FireOut - Side).GetSafeNormal()})
					{
						FHitResult Hit;
						FCollisionQueryParams Skip;
						Skip.AddIgnoredActor(Who);
						const bool bHit = World->LineTraceSingleByChannel(Hit, CarSees, CarSees + Way * 520.0, ECC_Visibility, Skip);
						const double Clear = (bHit ? Hit.Distance : 520.0) - 40.0;
						if (Clear > Best + 30.0)
						{
							Best = Clear;
							CarEye = CarSees + Way * FMath::Min(Clear, 330.0) + FVector(0.0, 0.0, 40.0);
							FireSide = FVector::DotProduct(Way, Side) > 0.0 ? 1.0 : -1.0;
						}
					}
				}
				// (Out of the fire he goes the other way, and clear of the rest of it.)
				const FVector Along = FVector(-FireOut.Y, FireOut.X, 0.0) * FireSide;
				FVector Out = Along * -150.0 + FireOut * 40.0;
				for (int32 K = 0; K < 12 && Harm->InFire(FireSpot + Out); ++K)
				{
					Out += FireOut * 40.0;
				}
				const FVector At = FireSpot + (T < 4.1 ? FVector::ZeroVector : Out) + FVector(0.0, 0.0, Who->GetSimpleCollisionHalfHeight() + 3.0);
				if (FVector::Dist2D(Who->GetActorLocation(), At) > 20.0)
				{
					Who->SetActorLocationAndRotation(At, (bOwn ? FireOut + Along * 0.4 : Along + FireOut * 0.5).Rotation(), false, nullptr, ETeleportType::TeleportPhysics);
				}
				if (bOwn)
				{
					PC->SetControlRotation((FireOut + Along * 0.3).Rotation() + FRotator(-9.0, 0.0, 0.0));
				}
			};
			S.End = [this]() { CarEye = FVector::ZeroVector; Victim = nullptr; };
			Add(MoveTemp(S));
		}
		// The weather, held (the map's own is put back after).
		const auto Sky = [this](const TCHAR* Name, int32 Kind, TArray<double> At, double Front, FVector Eye, FVector Sees, float Fov) {
			FScene S;
			S.Name = Name;
			S.At = MoveTemp(At);
			S.Fov = Fov;
			S.Eye = Eye;
			S.Sees = Sees;
			S.Settle = 9.0;
			S.Ready = [this, Kind, Front]() {
				if (AWowGameState* GS = World->GetGameState<AWowGameState>())
				{
					WasForced = GS->WeatherForce;
					GS->WeatherForce = Kind;
				}
				Fx->HoldFront(Front);
			};
			S.Begin = []() {};
			S.End = [this]() {
				Fx->HoldFront(1.0e12);
				if (AWowGameState* GS = World->GetGameState<AWowGameState>())
				{
					GS->WeatherForce = WasForced;
				}
			};
			Add(MoveTemp(S));
		};
		Sky(TEXT("rain"), 3, {15.0, 15.1}, 1.0e12, FVector(0.0, 0.0, 60.0), FVector(1500.0, 0.0, 20.0), 75.f);
		Sky(TEXT("rainsky"), 3, {12.0}, 1.0e12, FVector(0.0, 0.0, 60.0), FVector(1500.0, 0.0, 420.0), 85.f);
		Sky(TEXT("wetground"), 3, {0.0}, 1.0e12, FVector(0.0, 0.0, 10.0), FVector(330.0, 0.0, -100.0), 60.f);
		Sky(TEXT("storm"), 2, {0.0, 0.5}, 1.0e12, FVector(0.0, 0.0, 60.0), FVector(1500.0, 0.0, 20.0), 75.f);
		{
			FScene S;
			S.Name = TEXT("bolt");
			S.At = {0.017, 0.067, 0.117, 0.2, 0.3};
			S.Fov = 80.f;
			S.Eye = FVector(0.0, 0.0, 60.0);
			S.Sees = FVector(1000.0, 0.0, 330.0);
			S.Settle = 9.0;
			S.Ready = [this]() {
				if (AWowGameState* GS = World->GetGameState<AWowGameState>())
				{
					WasForced = GS->WeatherForce;
					GS->WeatherForce = 3;
				}
			};
			S.Begin = [this]() { Fx->StrikeNow(FMath::Atan2(Ahead.Y, Ahead.X) + 0.12, 1300.0); };
			S.End = [this]() {
				if (AWowGameState* GS = World->GetGameState<AWowGameState>())
				{
					GS->WeatherForce = WasForced;
				}
			};
			Add(MoveTemp(S));
		}
		for (const double Off : {2400.0, 900.0, 300.0, 60.0, -120.0})
		{
			Sky(*FString::Printf(TEXT("front_%d"), static_cast<int32>(Off)), Off < 0.0 ? 2 : Off < 100.0 ? 1 : 0, {0.0}, Off, FVector(0.0, 0.0, 260.0), FVector(1500.0, 0.0, 420.0), 85.f);
		}
	}

	// Everything still, and he where he is wanted.
	void Ready()
	{
		if (!bPlaced)
		{
			bPlaced = true;
			Home = Me->GetActorLocation();
			Ahead = PC->GetControlRotation().Vector().GetSafeNormal2D();
		}
		FVector WallAt, WallNormal;
		if (!Wall(WallAt, WallNormal) && !Stage.IsValid())
		{
			// No wall near before him: one is put there.
			FVector Foot, Up;
			Ground(FVector(560.0, 0.0, 0.0), Foot, Up);
			AStaticMeshActor* W = World->SpawnActor<AStaticMeshActor>(Foot + FVector(0.0, 0.0, 150.0), FRotator(0.0, Ahead.Rotation().Yaw, 0.0));
			UStaticMeshComponent* Body = W->GetStaticMeshComponent();
			Body->SetMobility(EComponentMobility::Movable);
			Body->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube")));
			UMaterialInstanceDynamic* Look = Body->CreateDynamicMaterialInstance(0, LoadObject<UMaterialInterface>(nullptr, TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial")));
			if (Look)
			{
				Look->SetVectorParameterValue(TEXT("Color"), FLinearColor(0.56f, 0.5f, 0.42f));
			}
			W->SetActorScale3D(FVector(0.3, 9.0, 3.4));
			Stage = W;
		}
		// (It stands there only in the scenes that use it.)
		if (Stage.IsValid())
		{
			Stage->SetActorLocation(Of(FVector(560.0, 0.0, UsesWall(Scenes[Index]) ? 60.0 : -5000.0)));
		}
		if (!Camera.IsValid())
		{
			Camera = World->SpawnActor<ACameraActor>();
			Camera->GetCameraComponent()->bConstrainAspectRatio = false;
			float Hour = -1.f;
			AWowGameState* GS = World->GetGameState<AWowGameState>();
			if (GS && FParse::Value(FCommandLine::Get(), TEXT("WowHour="), Hour) && Hour >= 0.f)
			{
				GS->MatchHour = Hour;
			}
		}
		FScene& S = Scenes[Index];
		Still();
		const FRotator Faces(0.0, Ahead.Rotation().Yaw, 0.0);
		FVector At, N;
		if (Ground(FVector::ZeroVector, At, N))
		{
			Me->TeleportTo(At + FVector(0, 0, 92.0), Faces, false, true);
		}
		PC->SetControlRotation(Faces);
		// (Out of the picture where he has no part in it.)
		Me->SetActorHiddenInGame(!S.bOwn);
		if (UWowVitalsComponent* V = Me->GetVitals(); V && Me->GetWeapon() && Me->GetWeapon()->GetLoadout())
		{
			Me->GetWeapon()->GetLoadout()->Refill();
			Me->GetWeapon()->Changed();
		}
		const bool bNeedsHim = S.Name.StartsWith(TEXT("wound")) || S.Name == TEXT("clothes") || S.Name == TEXT("dies") || S.bHimAhead || S.bHimSide;
		if (!bNeedsHim)
		{
			// (Hidden with the others: Still.)
			Victim = nullptr;
		}
		else if (AWowCharacter* H = Him())
		{
			H->SetActorHiddenInGame(false);
			FVector Stands(330.0, 0.0, 0.0);
			if (S.bHimAhead)
			{
				Stands.X = 700.0;
			}
			if (S.bWallHim)
			{
				// Before the wall ahead, a metre from it.
				FVector W, Wn;
				if (Wall(W, Wn))
				{
					Stands.X = FVector::DotProduct(W - Home, Ahead) - 90.0;
					S.Eye.X = Stands.X - 40.0;
					S.Sees.X = Stands.X + 20.0;
				}
			}
			if (Ground(Stands, At, N))
			{
				const FRotator Turned = (S.bHimSide ? Ahead : -Ahead).Rotation();
				H->TeleportTo(At + FVector(0, 0, 92.0), Turned, false, true);
				if (H->GetController())
				{
					H->GetController()->SetControlRotation(Turned);
				}
			}
		}
		if (S.bWallEye)
		{
			FVector W, Wn;
			if (Wall(W, Wn))
			{
				const FVector Side = FVector::CrossProduct(FVector::UpVector, Wn).GetSafeNormal();
				WallEye = W + Wn * 120.0 + Side * S.Aside + (S.Name == TEXT("holes") ? FVector::ZeroVector : Side * 75.0);
				WallSees = W + Side * S.Aside + (S.Name == TEXT("holes") ? FVector(0, 0, -6.0) : Wn * 22.0);
			}
		}
		if (S.Ready)
		{
			S.Ready();
		}
	}

	static bool UsesWall(const FScene& S) { return S.bWallEye || S.bWallHim || S.Name == TEXT("shoots"); }

	void Look(const FScene& S)
	{
		// (The storm is seen coming: looked at up the way it runs.)
		if (const FVector2D Runs = Fx->FrontWay(); S.Name.StartsWith(TEXT("front")) && !Runs.IsZero())
		{
			Camera->SetActorLocationAndRotation(Of(S.Eye), FRotator(FMath::RadiansToDegrees(FMath::Atan2(S.Sees.Z - S.Eye.Z, S.Sees.X)), FMath::RadiansToDegrees(FMath::Atan2(-Runs.Y, -Runs.X)), 0.0));
			Camera->GetCameraComponent()->SetFieldOfView(S.Fov);
			if (PC->GetViewTarget() != Camera.Get())
			{
				PC->SetViewTarget(Camera.Get());
			}
			return;
		}
		if (S.bOwn)
		{
			if (Me && PC->GetViewTarget() != Me)
			{
				PC->SetViewTarget(Me);
			}
			return;
		}
		if (PC->GetViewTarget() != Camera.Get())
		{
			PC->SetViewTarget(Camera.Get());
		}
		if (S.Name.StartsWith(TEXT("car")) && !CarEye.IsZero())
		{
			Camera->SetActorLocationAndRotation(CarEye, (CarSees - CarEye).Rotation());
			Camera->GetCameraComponent()->SetFieldOfView(S.Fov);
			return;
		}
		const FVector Eye = S.bWallEye ? WallEye : Of(S.Eye);
		if (!bBegun)
		{
			Followed = Of(S.Sees);
		}
		else if (S.bFollow && Victim.IsValid() && Victim->GetMesh() && Victim->GetMesh()->IsVisible())
		{
			const FVector Lies = Victim->GetMesh()->Bounds.Origin;
			Followed = FVector::Dist(Lies, Of(S.Sees)) < 600.0 ? Lies : Followed;
		}
		Camera->SetActorLocationAndRotation(Eye, ((S.bWallEye ? WallSees : Followed) - Eye).Rotation());
		Camera->GetCameraComponent()->SetFieldOfView(S.Fov);
	}

	void Still()
	{
		for (TActorIterator<AWowBotController> It(World); It; ++It)
		{
			It->SetActorTickEnabled(false);
			if (AWowCharacter* C = Cast<AWowCharacter>(It->GetPawn()))
			{
				C->ConsumeMovementInputVector();
				if (C != Victim.Get())
				{
					C->SetActorHiddenInGame(true);
					C->SetActorEnableCollision(false);
				}
			}
		}
	}

	AWowCharacter* Him()
	{
		if (!Victim.IsValid() || !Victim->IsAlive())
		{
			Victim = nullptr;
			for (TActorIterator<AWowBotController> It(World); It; ++It)
			{
				AWowCharacter* C = Cast<AWowCharacter>(It->GetPawn());
				if (C && C->IsAlive())
				{
					C->SetActorHiddenInGame(false);
					C->SetActorEnableCollision(true);
					Victim = C;
					break;
				}
			}
		}
		return Victim.Get();
	}

	static void Hold(AWowCharacter* Who, FName Row)
	{
		UWowWeaponComponent* Gun = Who ? Who->GetWeapon() : nullptr;
		Wow::Loadout* L = Gun ? Gun->GetLoadout() : nullptr;
		if (!L)
		{
			return;
		}
		L->Slot = Row == FName("pistol") ? 1 : 0;
		L->ChoosePrimary(Gun->IndexOf(Row));
		L->Refill();
		Gun->Changed();
	}

	bool Ground(const FVector& In, FVector& At, FVector& N) const
	{
		FHitResult Hit;
		const FVector From = Of(In);
		if (!World->LineTraceSingleByObjectType(Hit, From + FVector(0, 0, 60.0), From - FVector(0, 0, 900.0), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
		{
			At = From;
			N = FVector::UpVector;
			return false;
		}
		At = Hit.ImpactPoint;
		N = Hit.ImpactNormal;
		return true;
	}

	// The first wall ahead.
	bool Wall(FVector& At, FVector& N) const
	{
		FHitResult Hit;
		const FVector From = Of(FVector(0.0, 0.0, 20.0));
		if (!World->LineTraceSingleByObjectType(Hit, From, From + Ahead * 900.0, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)))
		{
			return false;
		}
		At = Hit.ImpactPoint;
		N = Hit.ImpactNormal;
		return true;
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FString> Only;
	TArray<FScene> Scenes;
	int32 Index = 0;
	int32 Shot = 0;
	double Since = -1.0;
	double NextShot = 0.0;
	double Clock = 0.0;
	double CostFrom = 0.0;
	double CostMs = 0.0;
	int32 CostFrames = 0;
	bool bBegun = false;
	bool bPlaced = false;
	bool bDied = false;
	int32 WasForced = -1;
	FVector Home = FVector::ZeroVector;
	FVector Ahead = FVector::ForwardVector;
	FVector WallEye = FVector::ZeroVector;
	FVector FireSpot = FVector::ZeroVector;
	FVector FireOut = FVector::ForwardVector;
	double FireSide = 1.0;
	FVector CarEye = FVector::ZeroVector;     // (where a burning car is looked at from, once one burns)
	FVector CarSees = FVector::ZeroVector;
	FVector WallSees = FVector::ForwardVector;
	FVector Followed = FVector::ZeroVector;
	TFunction<void()> Later;
	TWeakObjectPtr<ACameraActor> Camera;
	TWeakObjectPtr<AActor> Stage;
	TWeakObjectPtr<AWowCharacter> Victim;
	UWorld* World = nullptr;
	APlayerController* PC = nullptr;
	AWowCharacter* Me = nullptr;
	UWowFxSubsystem* Fx = nullptr;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowFxTest, "WorldOfWarriors.Fx.Strips",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowFxTest::RunTest(const FString&)
{
	ADD_LATENT_AUTOMATION_COMMAND(FWowFxCommand(this));
	return true;
}

#endif
