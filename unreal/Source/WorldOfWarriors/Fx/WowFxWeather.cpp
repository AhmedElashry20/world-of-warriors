// The weather as it is seen and heard: the air, the sun and the night, rain, lightning, and the dust
// storm. What the weather is comes from the clock alone (Wow::Weather): here it is only shown.
#include "Fx/WowFxSubsystem.h"

#include "Audio/WowSoundSubsystem.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/AudioComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/LightComponent.h"
#include "Components/PostProcessComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/VolumetricCloudComponent.h"
#include "Core/WowConvert.h"
#include "Engine/DirectionalLight.h"
#include "Engine/ExponentialHeightFog.h"
#include "Engine/Texture2D.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Fx/WowFxCards.h"
#include "Fx/WowFxSet.h"
#include "Fx/WowPicture.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Kismet/KismetMaterialLibrary.h"
#include "Materials/Material.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Materials/MaterialParameterCollection.h"
#include "Player/WowCharacter.h"
#include "Rules/WowLife.h"
#include "TimerManager.h"
#include "UObject/UObjectIterator.h"

namespace
{
	constexpr double DustNear = 2.0 * 0.6931472;
	const FColor StormDust(204, 142, 88);  // the volumetric fog's own colour in a storm

	double Volume(double Db)
	{
		return FMath::Pow(10.0, Db / 20.0);
	}
}

void UWowFxSubsystem::StepAir(float DeltaTime)
{
	UWorld* World = GetWorld();
	const AWowGameState* GS = World ? World->GetGameState<AWowGameState>() : nullptr;
	if (!GS)
	{
		return;
	}
	StepPicture();
	const Wow::Balance& B = Numbers();
	const Wow::Vec2 W = AWowGameState::WindIn(World, B);
	Wind = WowConvert::DirToUnreal(Wow::Vec3{W.X, 0.0, W.Y});
	// The dust and the rain as shown, eased toward the sky's (a forced change or a late join does
	// not snap the view).
	const Wow::Weather::Sky Sky = AWowGameState::SkyIn(World, B);
	const auto Ease = [DeltaTime](double Shown, double To, double PerSec) {
		return Shown < 0.0 || FMath::Abs(To - Shown) < 0.002 ? To : FMath::FInterpConstantTo(Shown, To, static_cast<double>(DeltaTime), PerSec);
	};
	ShownDust = Ease(ShownDust, Sky.Dust, 0.2);
	ShownRain = Ease(ShownRain, Sky.Rain, 0.2);
	ShownWet = Ease(ShownWet, Sky.Wet, 0.05);
	Wow::Weather::Sky Shown = Sky;
	Shown.Dust = ShownDust;
	Shown.Rain = ShownRain;
	Shown.Wet = ShownWet;
	StepRain(DeltaTime, Shown);
	StepStorm(DeltaTime, Shown, B);
	StepLightning(DeltaTime, Shown);
	StepClouded(Shown);
	StepPalms(DeltaTime);
	if (GS->HourNow(B) >= 0.0 || SunLight.IsValid() || ShownRain > 0.001 || ShownDust > 0.001 || GetDefault<UWowPictureSettings>()->Sun != 1.f)
	{
		// Rain clouds dim the sun as dust does.
		StepSun(GS->HourNow(B), B, FMath::Max(ShownDust, 0.8 * ShownRain));
	}
	// The map's fog: found once (looked for again every few seconds while there is none).
	if (!Fog.IsValid())
	{
		FogLookLeft -= DeltaTime;
		if (FogLookLeft > 0.0)
		{
			return;
		}
		FogLookLeft = 5.0;
		for (TActorIterator<AExponentialHeightFog> It(World); It; ++It)
		{
			if (UExponentialHeightFogComponent* F = It->GetComponent())
			{
				Fog = F;
				ClearFog = F->FogDensity;
				ClearBeams = F->VolumetricFogExtinctionScale;
				ClearFogColour = F->FogInscatteringLuminance;
				ClearFogWhite = F->VolumetricFogAlbedo;
				ShownFog = -1.0;
				break;
			}
		}
		if (!Fog.IsValid())
		{
			return;
		}
	}
	// The dust's own thickness (as far as the bots see in it, so far do we), with the gusts in it.
	// (The engine's density: a loss of 2^(-0.1 x density) a metre.)
	const double Gust = 1.0 + 0.22 * FMath::PerlinNoise1D(static_cast<float>(World->GetTimeSeconds() * 0.21));
	const double Haze = Wow::Weather::DustHaze(ShownDust, B) * Gust / (0.1 * 0.6931472);
	const double Clear = ClearFog * GetDefault<UWowPictureSettings>()->StreetFog;
	const double Density = FMath::Max(Wow::Weather::FogIn(Shown, Clear, B), Clear + Haze);
	if (FMath::Abs(Density - ShownFog) > 0.002 * FMath::Max(Density, 0.01))
	{
		ShownFog = Density;
		Fog->SetFogDensity(static_cast<float>(Density));
		// The maps' thin air is made thicker near by, for the sun's beams to stand in it. The dust is not: it
		// would leave him a third of the sight it leaves the bots. (At DustNear the near fog loses what the far
		// one does: VolumetricFog.usf takes half the density, HeightFogCommon.ush two to its power.)
		const double Dusty = Density > 0.0 ? FMath::Clamp(Haze / Density, 0.0, 1.0) : 0.0;
		Fog->SetVolumetricFogExtinctionScale(static_cast<float>(FMath::Lerp<double>(ClearBeams, DustNear, Dusty)));
		const float D = static_cast<float>(FMath::Clamp(ShownDust * 1.6, 0.0, 1.0));
		Fog->SetVolumetricFogAlbedo(FMath::Lerp(FLinearColor(ClearFogWhite), FLinearColor(StormDust), D).ToFColor(true));
		Fog->SetSkyAtmosphereAmbientContributionColorScale(FMath::Lerp(FLinearColor::White, FLinearColor(1.f, 0.62f, 0.36f), D));
	}
}

// ---- Rain

void UWowFxSubsystem::StepRoofs(const FVector& Eye)
{
	// The height under the open sky of each half metre of ground about the eye: some of them looked at
	// each frame, first those not known yet (Roofs holds them by the world's own squares, wrapped, so
	// that what is known stays known as he walks).
	if (Roofs.Num() != RoofCells * RoofCells)
	{
		Roofs.Init(-1.e6f, RoofCells * RoofCells);
		RoofOf.Init(FIntPoint(MAX_int32, MAX_int32), RoofCells * RoofCells);
		RoofsUnknown = RoofCells * RoofCells;
	}
	const FIntPoint Mid(FMath::FloorToInt32(Eye.X / RoofCell), FMath::FloorToInt32(Eye.Y / RoofCell));
	const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowRoofs), false);
	int32 Traces = 0;
	bool bNew = false;
	for (int32 Seen = 0; Seen < RoofCells * RoofCells && Traces < 170; ++Seen)
	{
		const int32 I = RoofNext;
		RoofNext = (RoofNext + 1) % (RoofCells * RoofCells);
		// The square of the world this one stands for now.
		const auto Of = [](int32 At, int32 Middle) {
			const int32 Low = Middle - RoofCells / 2;
			const int32 In = ((At - Low) % RoofCells + RoofCells) % RoofCells;
			return Low + In;
		};
		const FIntPoint Cell(Of(I % RoofCells, Mid.X), Of(I / RoofCells, Mid.Y));
		if (RoofOf[I] == Cell)
		{
			continue;
		}
		RoofOf[I] = Cell;
		++Traces;
		bNew = true;
		const FVector At((Cell.X + 0.5) * RoofCell, (Cell.Y + 0.5) * RoofCell, 0.0);
		FHitResult Hit;
		Roofs[I] = GetWorld()->LineTraceSingleByObjectType(Hit, FVector(At.X, At.Y, Eye.Z + 6000.0), FVector(At.X, At.Y, Eye.Z - 3000.0), Statics, Params)
			? static_cast<float>(Hit.ImpactPoint.Z) : static_cast<float>(Eye.Z - 3000.0);
	}
	if (bNew)
	{
		if (!RoofMap)
		{
			RoofMap = UTexture2D::CreateTransient(RoofCells, RoofCells, PF_R32_FLOAT);
			RoofMap->Filter = TF_Nearest;
			RoofMap->SRGB = false;
			RoofMap->AddressX = RoofMap->AddressY = TA_Wrap;
			RoofMap->UpdateResource();
			if (RainLook)
			{
				RainLook->SetTextureParameterValue(TEXT("Roof"), RoofMap);
			}
		}
		// (The render thread reads its own copy.)
		const SIZE_T Bytes = Roofs.Num() * sizeof(float);
		uint8* Copy = static_cast<uint8*>(FMemory::Malloc(Bytes));
		FMemory::Memcpy(Copy, Roofs.GetData(), Bytes);
		FUpdateTextureRegion2D* Region = new FUpdateTextureRegion2D(0, 0, 0, 0, RoofCells, RoofCells);
		RoofMap->UpdateTextureRegions(0, 1, Region, RoofCells * sizeof(float), sizeof(float), Copy, [](uint8* Data, const FUpdateTextureRegion2D* R) {
			FMemory::Free(Data);
			delete R;
		});
	}
}

float UWowFxSubsystem::RoofAt(const FVector& At) const
{
	if (Roofs.IsEmpty())
	{
		return -1.e6f;
	}
	const auto In = [](double V) { const int32 C = FMath::FloorToInt32(V / RoofCell); return ((C % RoofCells) + RoofCells) % RoofCells; };
	return Roofs[In(At.Y) * RoofCells + In(At.X)];
}

void UWowFxSubsystem::StepRain(float DeltaTime, const Wow::Weather::Sky& Sky)
{
	UWorld* World = GetWorld();
	// A full storm covers everything in three quarters of a minute, half a minute's hard rain has it clean again, and
	// feet and brooms see to the rest in a quarter of an hour. (Whoever joins in a storm finds it lying already.)
	Laid = Laid < 0.0 ? 0.6 * Sky.Dust : FMath::Clamp(Laid + DeltaTime * (Sky.Dust / 45.0 - Sky.Rain / 30.0 - 1.0 / 900.0), 0.0, 1.0);
	if (Set && Set->Weather)
	{
		UKismetMaterialLibrary::SetScalarParameterValue(World, Set->Weather, TEXT("Laid"), static_cast<float>(Laid));
		UKismetMaterialLibrary::SetScalarParameterValue(World, Set->Weather, TEXT("Wet"), static_cast<float>(Sky.Wet));
		UKismetMaterialLibrary::SetScalarParameterValue(World, Set->Weather, TEXT("Rain"), static_cast<float>(Sky.Rain));
		UKismetMaterialLibrary::SetScalarParameterValue(World, Set->Weather, TEXT("Dust"), static_cast<float>(Sky.Dust));
		// (Down between the houses a fair day's wind has lost much of its strength; a storm's has not.)
		UKismetMaterialLibrary::SetVectorParameterValue(World, Set->Weather, TEXT("Wind"), FLinearColor(Wind * FMath::Lerp(0.55, 1.0, FMath::Clamp(FMath::Max(Sky.Dust, 0.5 * Sky.Rain), 0.0, 1.0))));
	}
	FVector Eye0;
	if (!Set || !Ear(Eye0))
	{
		return;
	}
	const bool bWet = Sky.Wet > 0.02 || Sky.Rain > 0.01;
	if (bWet)
	{
		StepRoofs(Eye0);
		// How much of the sky is open over him: the squares within a metre and a half.
		int32 Open = 0;
		for (int32 X = -2; X <= 2; ++X)
		{
			for (int32 Y = -2; Y <= 2; ++Y)
			{
				Open += RoofAt(Eye0 + FVector(X * 70.0, Y * 70.0, 0.0)) < Eye0.Z + 15.0 ? 1 : 0;
			}
		}
		EyeOpen = FMath::FInterpTo(EyeOpen, Open / 25.f, DeltaTime, 4.f);
	}
	Loop(RainLoop, "rain", static_cast<float>(FMath::Min(Sky.Rain, 1.0) * FMath::Lerp(0.3, 1.0, EyeOpen) * Volume(-3.0)));
	Loop(DripLoop, "drips", static_cast<float>(FMath::Clamp(Sky.Wet * 1.4 - Sky.Rain * 0.7, 0.0, 1.0) * FMath::Lerp(1.0, 0.5, EyeOpen) * Volume(-12.0)));
	UStaticMesh* Drops = Set->Shape("Rain");
	UMaterialInterface* Look = Set->Look("Rain");
	if (Sky.Rain < 0.01 || !Drops || !Look)
	{
		if (RainBody)
		{
			RainBody->SetVisibility(false);
		}
	}
	else
	{
		if (!RainBody)
		{
			RainBody = NewObject<UStaticMeshComponent>(Host);
			RainBody->SetupAttachment(Host->GetRootComponent());
			RainBody->SetMobility(EComponentMobility::Movable);
			RainBody->SetCollisionEnabled(ECollisionEnabled::NoCollision);
			RainBody->SetCastShadow(false);
			RainBody->SetStaticMesh(Drops);
			// (The material carries each drop to its place, tens of metres from the mesh.)
			RainBody->SetBoundsScale(5.f);
			RainBody->SetTranslucentSortPriority(4);
			RainBody->RegisterComponent();
			RainLook = RainBody->CreateDynamicMaterialInstance(0, Look);
			if (RainLook && RoofMap)
			{
				RainLook->SetTextureParameterValue(TEXT("Roof"), RoofMap);
			}
		}
		// Falling at a big drop's own pace, slanted by the wind (the test bed's numbers).
		const FVector Fall = Wind * 100.0 * 0.45 + FVector(0.0, 0.0, -950.0);
		RainFallen += Fall * DeltaTime;
		// (The two boxes' common measures, Shaders/WowFx.ush FxRain.)
		RainFallen = FVector(FMath::Fmod(RainFallen.X, 26400.0), FMath::Fmod(RainFallen.Y, 26400.0), FMath::Fmod(RainFallen.Z, 3200.0));
		RainBody->SetWorldLocation(Eye0);
		RainBody->SetVisibility(true);
		if (RainLook)
		{
			RainLook->SetVectorParameterValue(TEXT("Fallen"), FLinearColor(RainFallen));
			RainLook->SetVectorParameterValue(TEXT("Fall"), FLinearColor(Fall));
			RainLook->SetScalarParameterValue(TEXT("Amount"), static_cast<float>(FMath::Clamp(Sky.Rain, 0.0, 1.0)));
		}
	}
	if (!bWet || !Cards || Roofs.IsEmpty())
	{
		return;
	}
	// Drops breaking on whatever lies under the sky, near him.
	SplashDue = FMath::Min(SplashDue + DeltaTime * 850.0 * Sky.Rain, 40.0);
	for (; SplashDue >= 1.0; SplashDue -= 1.0)
	{
		const double R = 90.0 + 1150.0 * FMath::Square(Rng.Unit()), A = Rng.Unit() * 2.0 * UE_DOUBLE_PI;
		FVector At = Eye0 + FVector(FMath::Cos(A) * R, FMath::Sin(A) * R, 0.0);
		At.Z = RoofAt(At);
		if (At.Z > Eye0.Z + 80.0 || At.Z < Eye0.Z - 700.0)
		{
			continue;
		}
		FWowCard S;
		S.Kind = EWowCard::Splash;
		S.Facing = EWowFacing::Stand;
		S.At = At;
		S.Life = static_cast<float>(Between(0.16, 0.26));
		S.Wide = S.WideTo = static_cast<float>(Between(5.0, 10.5));
		S.Tall = 0.62f;
		S.From = S.To = FLinearColor(1.f, 1.f, 1.f, 0.5f);
		S.FadeOut = 0.5f;
		S.Soft = 1.f;
		Cards->Add(S);
	}
	// What the roofs let go at their edges, in the rain and for a while after.
	for (int32 K = 0; K < 10; ++K)
	{
		if (Rng.Unit() > DeltaTime * 60.0 * (0.12 + 0.5 * Sky.Rain) * Sky.Wet)
		{
			continue;
		}
		const double R = 150.0 + 1000.0 * Rng.Unit(), A = Rng.Unit() * 2.0 * UE_DOUBLE_PI;
		const FVector Out = Eye0 + FVector(FMath::Cos(A) * R, FMath::Sin(A) * R, 0.0);
		const float Here = RoofAt(Out);
		for (const FVector& Way : {FVector(1, 0, 0), FVector(-1, 0, 0), FVector(0, 1, 0), FVector(0, -1, 0)})
		{
			const float There = RoofAt(Out + Way * RoofCell);
			if (There > Here + 180.f && There > Eye0.Z && There < Eye0.Z + 1100.0)
			{
				FWowCard D;
				D.Kind = EWowCard::Bits;
				D.Facing = EWowFacing::Flown;
				D.Cell = 14;
				D.At = FVector(Out.X, Out.Y, There - 8.0) + Way * Between(-6.0, 12.0) + FVector(-Way.Y, Way.X, 0.0) * Between(-25.0, 25.0);
				D.Velocity = FVector(0.0, 0.0, -80.0);
				D.Gravity = 981.f;
				D.Life = static_cast<float>(FMath::Sqrt(FMath::Max(0.01, 2.0 * (There - Here) / 981.0)));
				D.Wide = D.WideTo = static_cast<float>(Between(0.5, 0.9));
				D.Tall = 6.f;
				D.From = D.To = FLinearColor(0.5f, 0.53f, 0.56f, 0.75f);
				D.FadeOut = 0.f;
				D.Gain = D.GainTo = 1.f;
				D.Soft = 1.f;
				Cards->Add(D);
				break;
			}
		}
	}
}

// ---- The dust storm

void UWowFxSubsystem::StepStorm(float DeltaTime, const Wow::Weather::Sky& Sky, const Wow::Balance& B)
{
	UWorld* World = GetWorld();
	FVector Eye0;
	if (!Set || !Ear(Eye0))
	{
		return;
	}
	const double Front = HeldFront < 1.0e11 ? HeldFront : Wow::Weather::StormFront(Sky, B);
	Loop(StormLoop, "sandstorm", static_cast<float>(FMath::Clamp(FMath::Max(Sky.Dust * 1.2 - 0.2, Front > 0.0 ? 0.55 * FMath::Exp(-Front / 420.0) : 0.0), 0.0, 1.0) * Volume(-5.0)));
	UStaticMesh* Box = Set->Shape("Box");
	UMaterialInterface* Look = Set->Look("Haboob");
	const bool bWall = Front < 4200.0 && Front > -900.0 && Box && Look;
	if (!bWall)
	{
		if (WallBody)
		{
			WallBody->SetVisibility(false);
		}
		WallWay = FVector2D::ZeroVector;
	}
	else
	{
		if (!WallBody)
		{
			WallBody = NewObject<UStaticMeshComponent>(Host);
			WallBody->SetupAttachment(Host->GetRootComponent());
			WallBody->SetMobility(EComponentMobility::Movable);
			WallBody->SetCollisionEnabled(ECollisionEnabled::NoCollision);
			WallBody->SetCastShadow(false);
			WallBody->SetStaticMesh(Box);
			WallBody->SetTranslucentSortPriority(-10);
			WallBody->SetWorldScale3D(FVector(14000.0));
			WallBody->RegisterComponent();
			WallLook = WallBody->CreateDynamicMaterialInstance(0, Look);
		}
		if (WallWay.IsZero())
		{
			// It runs down the wind that blows when it arrives: the same for everyone who sees it, early
			// or late (the clock's own wind).
			const AWowGameState* GS = World->GetGameState<AWowGameState>();
			const double Arrives = GS ? GS->CalendarNow() + Front / Wow::Weather::FrontSpeed : 0.0;
			const Wow::Vec2 W = GS ? GS->WindAt(FMath::RoundToDouble(Arrives / 4.0) * 4.0, B) : Wow::Vec2{};
			const FVector Way = WowConvert::DirToUnreal(Wow::Vec3{W.X, 0.0, W.Y}).GetSafeNormal2D();
			WallWay = Way.IsNearlyZero() ? FVector2D(0.0, 1.0) : FVector2D(Way.X, Way.Y);
		}
		// The dust boils up its face and over.
		WallRoll += FVector(-0.010, 0.002, -0.016) * DeltaTime;
		WallBody->SetWorldLocation(Eye0);
		WallBody->SetVisibility(true);
		if (WallLook)
		{
			WallLook->SetVectorParameterValue(TEXT("Way"), FLinearColor(static_cast<float>(WallWay.X), static_cast<float>(WallWay.Y), static_cast<float>(Front), 0.f));
			WallLook->SetVectorParameterValue(TEXT("Roll"), FLinearColor(WallRoll));
			// It rises out of the horizon's haze, and once we are in it the storm's own fog takes over.
			const double Here = FMath::Clamp((4000.0 - Front) / 900.0, 0.0, 1.0) * FMath::Clamp((Front + 150.0) / 170.0, 0.0, 1.0);
			WallLook->SetScalarParameterValue(TEXT("Amount"), static_cast<float>(Here));
		}
	}
	// Sand streaming low over the ground, the faster the harder it blows.
	const double Blow = FMath::Clamp((Wind.Size() - 5.0) / 9.0, 0.0, 1.0) * FMath::Clamp(FMath::Max(Sky.Dust, Front < 260.0 && Front > -900.0 ? 1.0 - FMath::Max(0.0, Front) / 260.0 : 0.0), 0.0, 1.0)
		* (1.0 - FMath::Clamp(Sky.Wet, 0.0, 1.0));
	if (!Cards || Blow < 0.05)
	{
		return;
	}
	const FVector Down = Wind.GetSafeNormal2D();
	const FVector Across(-Down.Y, Down.X, 0.0);
	SandDue = FMath::Min(SandDue + DeltaTime * 64.0 * Blow, 12.0);
	const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
	FCollisionQueryParams Params(SCENE_QUERY_STAT(WowSand), false);
	for (; SandDue >= 1.0; SandDue -= 1.0)
	{
		const FVector Out = Eye0 - Down * Between(200.0, 1700.0) + Across * Between(-1100.0, 1100.0) + Down * Between(0.0, 1200.0);
		FHitResult Hit;
		if (!World->LineTraceSingleByObjectType(Hit, Out + FVector(0.0, 0.0, 120.0), Out - FVector(0.0, 0.0, 700.0), Statics, Params) || Hit.ImpactNormal.Z < 0.7)
		{
			continue;
		}
		const bool bGrain = Rng.Unit() < 0.55;
		FWowCard S;
		S.Kind = EWowCard::Puff;
		S.Facing = EWowFacing::Along;
		S.Axis = FVector::VectorPlaneProject(Down, Hit.ImpactNormal).GetSafeNormal(1e-6, Down);
		S.At = Hit.ImpactPoint + FVector(0.0, 0.0, bGrain ? Between(5.0, 30.0) : Between(20.0, 70.0));
		S.Velocity = S.Axis * (Wind.Size() * 100.0 * Between(0.75, 1.15));
		S.Life = static_cast<float>(Between(0.7, 1.3));
		// (Torn and thin, late in the film: a round billow drawn out long would look like a sausage.)
		S.Wide = S.WideTo = static_cast<float>(bGrain ? Between(40.0, 90.0) : Between(110.0, 260.0));
		S.Tall = static_cast<float>(bGrain ? Between(5.0, 9.0) : Between(2.6, 4.2));
		S.From = S.To = FLinearColor(0.68f, 0.47f, 0.28f, static_cast<float>((bGrain ? 0.30 : 0.22) * Blow));
		S.FadeIn = 0.4f;
		S.FadeOut = 0.5f;
		S.FilmFrom = static_cast<float>(Between(0.5, 0.7));
		S.FilmTo = S.FilmFrom + 0.22f;
		S.Soft = 45.f;
		Cards->Add(S);
	}
}

void UWowFxSubsystem::StepPalms(float DeltaTime)
{
	// The fronds give to a strong wind only: moving, they cost their shadows every frame.
	PalmsLeft -= DeltaTime;
	if (PalmsLeft > 0.0)
	{
		return;
	}
	PalmsLeft = 1.5;
	const bool bBlows = Wind.Size() > (bPalmsBlow ? 6.0 : 7.5);
	const bool bNew = Palms.IsEmpty();
	if (bNew)
	{
		for (TObjectIterator<UInstancedStaticMeshComponent> It; It; ++It)
		{
			const UMaterialInterface* M = It->GetWorld() == GetWorld() && It->GetStaticMesh() ? It->GetMaterial(0) : nullptr;
			for (int32 I = 0; M && I < It->GetNumMaterials(); ++I)
			{
				const UMaterialInterface* Has = It->GetMaterial(I);
				if (Has && Has->GetMaterial() && Has->GetMaterial()->GetFName() == FName("M_CityLeaf"))
				{
					Palms.Add(*It);
					It->SetWorldPositionOffsetDisableDistance(7000);
					break;
				}
			}
		}
		// (None here: looked for again now and then, as a level streams in.)
		PalmsLeft = Palms.IsEmpty() ? 20.0 : PalmsLeft;
	}
	if (bBlows != bPalmsBlow || bNew)
	{
		bPalmsBlow = bBlows;
		for (const TWeakObjectPtr<UInstancedStaticMeshComponent>& P : Palms)
		{
			if (P.IsValid())
			{
				P->SetEvaluateWorldPositionOffset(bBlows);
			}
		}
	}
}

// ---- Lightning

void UWowFxSubsystem::StrikeNow(double Bearing, double Distance)
{
	FBoltNow N;
	N.At = GetWorld()->GetTimeSeconds();
	N.Bearing = Bearing;
	N.Distance = Distance;
	N.Seed = static_cast<uint32>(Rng.Next());
	Draw(N);
	Bolts.Add(MoveTemp(N));
}

void UWowFxSubsystem::Draw(FBoltNow& Bolt) const
{
	// From the cloud's foot to the ground, turning as it feels its way, with branches that die.
	FVector Eye0;
	if (!Ear(Eye0))
	{
		return;
	}
	Wow::Math::Random R(Bolt.Seed);
	const FVector Foot = FVector(Eye0.X + FMath::Cos(Bolt.Bearing) * Bolt.Distance * 100.0, Eye0.Y + FMath::Sin(Bolt.Bearing) * Bolt.Distance * 100.0, 0.0);
	const auto Path = [&Bolt, &R](FVector From, const FVector& To, int32 Steps, float Wide, auto&& Branch) -> void {
		FVector Lean = FVector::ZeroVector;
		const double Long = FVector::Dist(From, To) / Steps;
		FVector At = From;
		for (int32 I = 1; I <= Steps; ++I)
		{
			Lean = Lean * 0.72 + FVector(R.Range(-1.0, 1.0), R.Range(-1.0, 1.0), R.Range(-0.4, 0.4)) * Long * 0.62;
			const double T = static_cast<double>(I) / Steps;
			const FVector Next = FMath::Lerp(From, To, T) + Lean * FMath::Min(1.0, (1.0 - T) * 4.0);
			Bolt.Line.Emplace(At, Next);
			Bolt.Wide.Add(Wide * static_cast<float>(1.0 - 0.35 * T));
			if (Wide > 0.5f && I > 2 && I < Steps - 2 && R.Unit() < 0.24)
			{
				Branch(Next, Next + FVector(R.Range(-1.0, 1.0), R.Range(-1.0, 1.0), -R.Range(0.5, 1.1)) * Long * R.Range(4.0, 9.0), 6 + static_cast<int32>(R.Unit() * 5.0), Wide * 0.38f, Branch);
			}
			At = Next;
		}
	};
	Path(Foot + FVector(R.Range(-30000.0, 30000.0), R.Range(-30000.0, 30000.0), 130000.0), Foot, 34, 1.f, Path);
}

void UWowFxSubsystem::StepLightning(float DeltaTime, const Wow::Weather::Sky& Sky)
{
	UWorld* World = GetWorld();
	const AWowGameState* GS = World->GetGameState<AWowGameState>();
	const double Now = World->GetTimeSeconds();
	if (GS && Sky.Rain > 0.6)
	{
		// The same bolts for everyone: by the calendar.
		const double T = GS->CalendarNow();
		const Wow::Fx::Bolt B = Wow::Fx::BoltAt(T, static_cast<uint32>(FMath::Max(1, GS->WeatherSeed)));
		if (T >= B.At && T < B.At + 0.5 && B.At > LastBolt + 0.01)
		{
			LastBolt = B.At;
			FBoltNow N;
			N.At = Now;
			N.Bearing = B.Bearing;
			N.Distance = B.Distance;
			N.Seed = B.Seed;
			Draw(N);
			Bolts.Add(MoveTemp(N));
		}
	}
	double Brightest = 0.0;
	const FBoltNow* Of = nullptr;
	for (int32 I = Bolts.Num() - 1; I >= 0; --I)
	{
		FBoltNow& B = Bolts[I];
		const double Age = Now - B.At;
		// Heard when the sound has come the way.
		if (!B.bHeard && Age >= B.Distance / Wow::Fx::SoundSpeed)
		{
			B.bHeard = true;
			const int32 Take = B.Distance < 1300.0 ? 1 : B.Distance < 2900.0 ? 2 : 3;
			if (USoundBase* Roll = Set ? Set->Sound(FName(*FString::Printf(TEXT("thunder_%d"), Take))) : nullptr)
			{
				UGameplayStatics::PlaySound2D(World, Roll, static_cast<float>(FMath::GetMappedRangeValueClamped(FVector2D(500.0, 5000.0), FVector2D(1.0, 0.35), B.Distance) * FMath::Lerp(0.6, 1.0, EyeOpen)),
					static_cast<float>(FMath::FRandRange(0.9, 1.06)), 0.f, nullptr, nullptr, false);
			}
		}
		if (Age > 1.3 && B.bHeard)
		{
			Bolts.RemoveAt(I);
			continue;
		}
		const double L = Wow::Fx::BoltLight(Age, B.Seed);
		if (L <= 0.004)
		{
			continue;
		}
		if (L > Brightest)
		{
			Brightest = L;
			Of = &B;
		}
		FVector Eye0;
		if (!Cards || !Ear(Eye0))
		{
			continue;
		}
		for (int32 K = 0; K < B.Line.Num(); ++K)
		{
			const FVector A = B.Line[K].Key, E = B.Line[K].Value;
			const double Long = FVector::Dist(A, E);
			FWowCard S;
			S.Kind = EWowCard::Streak;
			S.Facing = EWowFacing::Along;
			S.Axis = (E - A) / FMath::Max(Long, 1.0);
			S.At = (A + E) * 0.5;
			// (A bolt is a hand wide, and looks a metre: it is that bright. Never under three pixels.)
			S.Wide = S.WideTo = static_cast<float>(FMath::Max(260.0, B.Distance * 100.0 * 0.0075) * B.Wide[K]);
			S.Tall = static_cast<float>(Long * 1.03 / S.Wide);
			S.From = S.To = FLinearColor(0.72f, 0.82f, 1.f, 1.f);
			S.FadeOut = 0.f;
			// (Less than none: a line lit evenly along, not a tracer with a head.)
			S.Gain = S.GainTo = -static_cast<float>(L * 700.0 * (0.35 + 0.65 * B.Wide[K]));
			S.Soft = 200.f;
			Cards->Now(S);
		}
	}
	// Its light on everything, from where it stands, and in the clouds.
	if (!Of || Brightest < 0.02)
	{
		if (BoltLamp && BoltLamp->IsVisible())
		{
			BoltLamp->SetVisibility(false);
		}
		return;
	}
	if (!BoltLamp)
	{
		BoltLamp = NewObject<UDirectionalLightComponent>(Host);
		BoltLamp->SetupAttachment(Host->GetRootComponent());
		BoltLamp->SetMobility(EComponentMobility::Movable);
		BoltLamp->SetLightColor(FLinearColor(0.68f, 0.8f, 1.f));
		BoltLamp->bAffectsWorld = true;
		BoltLamp->SetCastShadows(true);
		// (For a blink, and beside the sun's: as fine as those they would not both fit, and some would be missing.)
		BoltLamp->ShadowResolutionScale = 0.35f;
		BoltLamp->SetVisibility(false);
		BoltLamp->SetForwardShadingPriority(-1);
		// (On wet ground its mirrored light would blind; the ground's wet shine is the sky's.)
		BoltLamp->SetSpecularScale(0.2f);
		BoltLamp->RegisterComponent();
	}
	const double Near = FMath::Pow(FMath::Clamp(1.0 - Of->Distance / 7000.0, 0.05, 1.0), 2.0);
	BoltLamp->SetWorldRotation(FRotator(-FMath::RadiansToDegrees(FMath::Atan2(900.0, Of->Distance)), FMath::RadiansToDegrees(Of->Bearing) + 180.0, 0.0));
	BoltLamp->SetIntensity(static_cast<float>(Brightest * Near * FMath::Lerp(3.2, 1.7, NightShare())));
	BoltLamp->SetVisibility(true);
}

// ---- The clouds: closed and dark for the rain

void UWowFxSubsystem::StepClouded(const Wow::Weather::Sky& Sky)
{
	const double Want = FMath::Clamp(Sky.Rain, 0.0, 1.0);
	if (Host && !RainEye && ShownRain > 0.01)
	{
		RainEye = NewObject<UPostProcessComponent>(Host);
		RainEye->SetupAttachment(Host->GetRootComponent());
		RainEye->bUnbound = true;
		RainEye->Priority = 0.5f;  // (over the level's own, under the night's)
		RainEye->Settings.bOverride_AutoExposureBias = RainEye->Settings.bOverride_AutoExposureMinBrightness = true;
		RainEye->Settings.AutoExposureBias = OwnFilm.AutoExposureBias + GetDefault<UWowPictureSettings>()->Exposure + RainOpens;
		RainEye->Settings.AutoExposureMinBrightness = RainDarkest;
		RainEye->Settings.bOverride_WhiteTemp = true;
		RainEye->Settings.WhiteTemp = FMath::Min(OwnFilm.WhiteTemp - 500.f, RainWarmest);  // (no gold of the sun under clouds)
		RainEye->RegisterComponent();
	}
	if (RainEye)
	{
		RainEye->BlendWeight = static_cast<float>(FMath::Clamp(ShownRain, 0.0, 1.0)) * (1.f - FMath::Clamp(ShownNight, 0.f, 1.f));
	}
	if (!Sky3d.IsValid())
	{
		if (Want < 0.01 && GetDefault<UWowPictureSettings>()->CloudCover == 0.f)
		{
			return;
		}
		SkyLookLeft -= GetWorld()->GetDeltaSeconds();
		if (SkyLookLeft > 0.0)
		{
			return;
		}
		SkyLookLeft = 5.0;
		for (TActorIterator<AVolumetricCloud> It(GetWorld()); It; ++It)
		{
			UVolumetricCloudComponent* C = It->FindComponentByClass<UVolumetricCloudComponent>();
			UMaterialInterface* Look = C ? C->GetMaterial() : nullptr;
			if (Look)
			{
				Sky3d = C;
				SkyLook = UMaterialInstanceDynamic::Create(Look, Host);
				Look->GetScalarParameterValue(FName("Cloud_GlobalCoverage"), ClearCover);
				Look->GetScalarParameterValue(FName("Cloud_GlobalDensity"), ClearThick);
				ClearFoot = C->LayerBottomAltitude;
				ClearHigh = C->LayerHeight;
				C->SetMaterial(SkyLook);
				ShownCloud = -1.0;
				break;
			}
		}
	}
	if (!SkyLook || !Sky3d.IsValid() || FMath::Abs(Want - ShownCloud) < 0.004)
	{
		return;
	}
	ShownCloud = Want;
	const float S = static_cast<float>(FMath::SmoothStep(0.0, 0.7, Want));
	SkyLook->SetScalarParameterValue(TEXT("Cloud_GlobalCoverage"), FMath::Lerp(ClearCover + GetDefault<UWowPictureSettings>()->CloudCover, 0.09f, S));
	SkyLook->SetScalarParameterValue(TEXT("Cloud_GlobalDensity"), FMath::Lerp(ClearThick, 0.05f, S));
	SkyLook->SetScalarParameterValue(TEXT("StormClouds"), 0.6f * S);
	SkyLook->SetVectorParameterValue(TEXT("Storm_AlbedoColor"), FLinearColor(0.43f, 0.44f, 0.46f, 0.333f));
	// (Rain clouds hang low, and their bellies show.)
	Sky3d->SetLayerBottomAltitude(FMath::Lerp(ClearFoot, 1.6f, S));
	Sky3d->SetLayerHeight(FMath::Lerp(ClearHigh, 5.f, S));
}

// ---- The sun, the moon, the night

void UWowFxSubsystem::StepSun(double Hour, const Wow::Balance& B, double Dust)
{
	if (!SunLight.IsValid())
	{
		SunLookLeft -= GetWorld()->GetDeltaSeconds();
		if (SunLookLeft > 0.0)
		{
			return;
		}
		SunLookLeft = 5.0;
		for (TActorIterator<ADirectionalLight> It(GetWorld()); It; ++It)
		{
			if (It->GetLightComponent() && It->GetLightComponent()->Mobility == EComponentMobility::Movable)
			{
				SunLight = *It;
				SunIntensity = It->GetLightComponent()->Intensity;
				SunWarmth = It->GetLightComponent()->Temperature;
				// (A light that already stands at its true bearing: noon's is due south, Tools/import_look.py.)
				SunYaw = It->ActorHasTag(TEXT("TrueSun")) ? 0.0 : It->GetActorRotation().Yaw;
				break;
			}
		}
		if (!SunLight.IsValid())
		{
			return;
		}
	}
	// (A match in the map's own light has no hour: only the air dims its sun.)
	Wow::Weather::SunAt S;
	S.Light = 1.0 - 0.5 * FMath::Clamp(Dust, 0.0, 1.0);
	if (Hour >= 0.0)
	{
		S = Wow::Weather::Sun(Hour, Dust, B);
		StepNight(S);
	}
	// (Under rain clouds the light comes from all the sky: no sharp shadows.)
	const float Intensity = SunIntensity * GetDefault<UWowPictureSettings>()->Sun * static_cast<float>(S.Light * FMath::Lerp(1.0, 0.06, FMath::Clamp(ShownRain, 0.0, 1.0)));
	ULightComponent* L = SunLight->GetLightComponent();
	if ((Intensity == 0.f && L->Intensity != 0.f)
		|| !FMath::IsNearlyEqual(L->Intensity, Intensity, FMath::Max(0.001f, 0.02f * FMath::Max(Intensity, L->Intensity))))
	{
		L->SetIntensity(Intensity);
	}
	// (The rain clouds themselves are lit by the sun as it is, whatever little of it comes to the ground.)
	const float Lets = FMath::Lerp(1.f, 8.f, static_cast<float>(FMath::SmoothStep(0.0, 0.7, FMath::Clamp(ShownRain, 0.0, 1.0))));
	if (UDirectionalLightComponent* Sun = Cast<UDirectionalLightComponent>(L); Sun && !FMath::IsNearlyEqual(Sun->CloudScatteredLuminanceScale.R, Lets, 0.02f))
	{
		Sun->CloudScatteredLuminanceScale = FLinearColor(Lets, Lets, Lets);
		Sun->MarkRenderStateDirty();
	}
}

void UWowFxSubsystem::StepNight(const Wow::Weather::SunAt& S)
{
	// The windows' lamps come on as the sun goes under.
	const float Night = 1.f - FMath::SmoothStep(-5.f, 3.f, static_cast<float>(S.SunElevation));
	if (FMath::Abs(Night - ShownNight) > 0.004f)
	{
		City = City ? City : GetDefault<UWowFxSettings>()->City.LoadSynchronous();
		if (City)
		{
			UKismetMaterialLibrary::SetScalarParameterValue(this, City, TEXT("Night"), Night);
		}
		ShownNight = Night;
		// (The moon's light looks blue beside the lamps'.)
		SunLight->GetLightComponent()->SetTemperature(FMath::Lerp(SunWarmth, MoonWarmth, Night));
		// The eye opens to the night, but a night still looks like one.
		if (Host && !NightEye)
		{
			NightEye = NewObject<UPostProcessComponent>(Host);
			NightEye->SetupAttachment(Host->GetRootComponent());
			NightEye->bUnbound = true;
			NightEye->Priority = 1.f;
			NightEye->Settings.bOverride_AutoExposureBias = true;
			NightEye->Settings.AutoExposureBias = NightExposure;
			NightEye->Settings.bOverride_LocalExposureHighlightContrastScale = true;
			NightEye->Settings.LocalExposureHighlightContrastScale = GetDefault<UWowPictureSettings>()->NightLights;
			NightEye->RegisterComponent();
		}
		if (NightEye)
		{
			NightEye->BlendWeight = Night;
		}
	}
	// A directional light shines along its forward vector: pitched down by the light's height (the
	// sun's, or the moon's at night). Moved only when it has moved enough to see (a moved light
	// throws its cached shadows away).
	const FRotator Aim(-S.Elevation, SunYaw + S.Azimuth, 0.0);
	if (!Aim.Equals(SunLight->GetActorRotation(), 0.1f))
	{
		SunLight->SetActorRotation(Aim);
	}
}
