#include "Fx/WowPicture.h"

#include "Components/DirectionalLightComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Components/SkyAtmosphereComponent.h"
#include "Components/SkyLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/DirectionalLight.h"
#include "Engine/ExponentialHeightFog.h"
#include "Engine/PostProcessVolume.h"
#include "Engine/SkyLight.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Fx/WowFxSubsystem.h"
#include "Game/WowUserSettings.h"
#include "HAL/IConsoleManager.h"

namespace
{
	FAutoConsoleCommand PictureCommand(TEXT("wow.Picture"), TEXT("wow.Picture <name> <value>: one of the picture's numbers (Fx/WowPicture.h), at once and not kept"),
		FConsoleCommandWithArgsDelegate::CreateLambda([](const TArray<FString>& Args) {
			UWowPictureSettings* Q = GetMutableDefault<UWowPictureSettings>();
			FProperty* P = Args.Num() > 1 ? UWowPictureSettings::StaticClass()->FindPropertyByName(FName(*Args[0])) : nullptr;
			if (!P || !P->ImportText_InContainer(*Args[1], Q, Q, PPF_None))
			{
				UE_LOG(LogTemp, Warning, TEXT("wow.Picture: nothing called %s"), Args.IsEmpty() ? TEXT("?") : *Args[0]);
				return;
			}
			++UWowPictureSettings::Edition;
		}));

	template <typename T>
	void Put(FPostProcessSettings& P, bool& bTold, T& To, const T& Value)
	{
		bTold = true;
		To = Value;
	}

	void Film(FPostProcessSettings& P, const FPostProcessSettings& Own, const UWowPictureSettings& Q, const UWowUserSettings& Mine)
	{
		P = Own;
		const auto Four = [](const FVector4& V, float Share) { return FVector4(V.X, V.Y, V.Z, V.W * Share); };
		P.bOverride_ColorContrast = P.bOverride_ColorSaturation = true;
		P.ColorContrast = Four(Own.ColorContrast, Q.Contrast);
		P.ColorSaturation = Four(Own.ColorSaturation, Q.Saturation);
		P.bOverride_ColorGainShadows = P.bOverride_ColorGainHighlights = true;
		P.ColorGainShadows = FVector4(Q.ShadeTint.R, Q.ShadeTint.G, Q.ShadeTint.B, 1.0);
		P.ColorGainHighlights = FVector4(Q.LightTint.R, Q.LightTint.G, Q.LightTint.B, 1.0);
		P.bOverride_AutoExposureBias = true;
		P.AutoExposureBias = Own.AutoExposureBias + Q.Exposure;
		P.bOverride_FilmToe = P.bOverride_FilmSlope = P.bOverride_FilmShoulder = true;
		P.FilmToe = Q.Toe;
		P.FilmSlope = Q.Slope;
		P.FilmShoulder = Q.Shoulder;
		P.bOverride_LocalExposureHighlightContrastScale = P.bOverride_LocalExposureShadowContrastScale = P.bOverride_LocalExposureDetailStrength = true;
		P.LocalExposureHighlightContrastScale = Q.LocalLights;
		P.LocalExposureShadowContrastScale = Q.LocalShades;
		P.LocalExposureDetailStrength = Q.LocalDetail;
		P.bOverride_BloomIntensity = P.bOverride_VignetteIntensity = true;
		P.BloomIntensity = Q.Bloom;
		P.VignetteIntensity = Q.Vignette;
		P.bOverride_Sharpen = true;
		P.Sharpen = Q.Sharpest * FMath::Clamp(Mine.Sharpness, 0.f, 1.f);
		P.bOverride_FilmGrainIntensity = true;
		P.FilmGrainIntensity = Mine.bFilmGrain ? Q.Grain : 0.f;
		P.bOverride_LumenAmbientOcclusionIntensity = true;
		P.LumenAmbientOcclusionIntensity = Q.Corners;
	}
}

namespace
{
	/**
	 * The maps' plain goes on past the eye's own horizon, which from the plane is farther than the 60 km it has; and
	 * as tall as it is wide, flat as it is. The card keeps a shape's three scales in so few bits that one of 1 beside
	 * 120000 came out as nothing, and the plain was not drawn: the sky's dark underside showed there like a sea.
	 */
	void StretchPlain(UWorld* World)
	{
		constexpr double Enough = 6.0e7;  // cm from its middle
		UStaticMeshComponent* Plain = nullptr;
		double Widest = 5.0e5, Lowest = TNumericLimits<double>::Max();
		for (TActorIterator<AStaticMeshActor> It(World); It; ++It)
		{
			UStaticMeshComponent* C = It->GetStaticMeshComponent();
			const UStaticMesh* Mesh = C ? C->GetStaticMesh() : nullptr;
			if (Mesh && Mesh->GetFName() == TEXT("Plane") && C->Bounds.BoxExtent.X > 5.0e5)
			{
				Lowest = FMath::Min(Lowest, C->GetComponentLocation().Z);
				if (C->Bounds.BoxExtent.X > Widest)
				{
					Widest = C->Bounds.BoxExtent.X;
					Plain = C;
				}
			}
		}
		if (Plain)
		{
			// A harbour's bed lies lower than the wide plain, and the near one under it: not through the water, then. (A
			// town on hills has the near one far down in its valleys: there the wide one stays where it is.)
			FVector At = Plain->GetComponentLocation();
			if (Lowest < At.Z && At.Z - Lowest < 1000.0)
			{
				At.Z = Lowest - 5.0;
			}
			Plain->SetMobility(EComponentMobility::Movable);
			Plain->SetWorldLocation(At);
			Plain->SetWorldScale3D(FVector(Plain->GetComponentScale().X * FMath::Max(Enough / Widest, 1.0)));
		}
	}
}

void UWowFxSubsystem::StepPicture()
{
	const UWowUserSettings& Mine = UWowUserSettings::Get();
	const uint32 Want = HashCombine(HashCombine(UWowPictureSettings::Edition, GetTypeHash(Mine.Sharpness)), GetTypeHash(Mine.bFilmGrain) + 2u * GetTypeHash(Mine.bSunbeams));
	if (Want == PictureShown)
	{
		return;
	}
	const bool bFirst = PictureShown == 0;
	if (bFirst)
	{
		StretchPlain(GetWorld());
	}
	PictureShown = Want;
	const UWowPictureSettings& Q = *GetDefault<UWowPictureSettings>();
	UWorld* World = GetWorld();
	for (TActorIterator<APostProcessVolume> It(World); It; ++It)
	{
		if (It->bUnbound)
		{
			OwnFilm = bFirst ? It->Settings : OwnFilm;
			Film(It->Settings, OwnFilm, Q, Mine);
			break;
		}
	}
	for (TActorIterator<ASkyAtmosphere> It(World); It; ++It)
	{
		USkyAtmosphereComponent* C = It->FindComponentByClass<USkyAtmosphereComponent>();
		if (C)
		{
			OwnHaze = bFirst ? FVector2f(C->MieScatteringScale, C->MieAbsorptionScale) : OwnHaze;
			C->SetMieScatteringScale(OwnHaze.X * Q.Haze);
			C->SetMieAbsorptionScale(OwnHaze.Y * Q.Haze);
			break;
		}
	}
	for (TActorIterator<ASkyLight> It(World); It; ++It)
	{
		if (USkyLightComponent* C = It->GetLightComponent())
		{
			OwnSkyLight = bFirst ? C->Intensity : OwnSkyLight;
			C->SetIntensity(OwnSkyLight * Q.SkyLight);
			break;
		}
	}
	for (TActorIterator<ADirectionalLight> It(World); It; ++It)
	{
		if (UDirectionalLightComponent* C = Cast<UDirectionalLightComponent>(It->GetLightComponent()))
		{
			OwnBeams = bFirst ? C->VolumetricScatteringIntensity : OwnBeams;
			C->SetVolumetricScatteringIntensity(Mine.bSunbeams ? OwnBeams * Q.Beams : 0.f);
			C->bCastCloudShadows = Q.CloudShadows > 0.f;
			C->CloudShadowOnSurfaceStrength = Q.CloudShadows;
			C->CloudShadowOnAtmosphereStrength = Q.CloudShadows;
			C->CloudShadowExtent = 12.f;  // km
			C->MarkRenderStateDirty();
			break;
		}
	}
	// (The fog, the sun and the clouds are moved by the weather each tick: they take their shares there.)
	ShownFog = -1.0;
	ShownCloud = -1.0;
}
