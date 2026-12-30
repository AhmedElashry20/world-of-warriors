// The picture as a whole: what the air, the sky's light and the film do to every level alike, over what each
// level has of its own (Tools/city_looks.py: Cairo's dust, Beirut's clear air). Shares: 1 leaves the level's.
// Read from Config/DefaultGame.ini; while tuning, "wow.Picture Haze 0.5" changes one at once.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DeveloperSettings.h"

#include "WowPicture.generated.h"

UCLASS(Config = Game, DefaultConfig, meta = (DisplayName = "World of Warriors Picture"))
class WORLDOFWARRIORS_API UWowPictureSettings : public UDeveloperSettings
{
	GENERATED_BODY()

public:
	// ---- The air and the light
	// The dust in the air: less of it, and the sky is blue again behind it.
	UPROPERTY(Config, EditAnywhere, Category = "Air")
	float Haze = 1.f;
	// The sun, and all the rest of the sky: the shade's own light.
	UPROPERTY(Config, EditAnywhere, Category = "Air")
	float Sun = 1.f;
	UPROPERTY(Config, EditAnywhere, Category = "Air")
	float SkyLight = 1.f;
	// How the sunbeams stand in the street's dust.
	UPROPERTY(Config, EditAnywhere, Category = "Air")
	float Beams = 1.f;
	UPROPERTY(Config, EditAnywhere, Category = "Air")
	float StreetFog = 1.f;
	// Added to the clouds' cover (-1 .. 1), and how dark their shadows lie on the ground (0: none).
	UPROPERTY(Config, EditAnywhere, Category = "Air")
	float CloudCover = 0.f;
	UPROPERTY(Config, EditAnywhere, Category = "Air")
	float CloudShadows = 0.f;

	// ---- The film
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Contrast = 1.f;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Saturation = 1.f;
	// Stops, over the level's own.
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Exposure = 0.f;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Toe = 0.55f;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Slope = 0.9f;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Shoulder = 0.26f;
	// The shade's tint and the light's.
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	FLinearColor ShadeTint = FLinearColor::White;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	FLinearColor LightTint = FLinearColor::White;
	// How far the bright and the dark parts are brought together, as an eye does (1: not at all), and how much
	// of the fine detail in them is kept or brought out.
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float LocalLights = 0.7f;
	// (The bright ones at night, when a lamp's pool lies beside the dark: else the ground under it burns out.)
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float NightLights = 0.55f;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float LocalShades = 0.72f;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float LocalDetail = 1.f;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Bloom = 0.4f;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Vignette = 0.22f;
	// The most of the player's own sharpness slider, and the grain when it is on.
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Sharpest = 1.6f;
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Grain = 0.18f;
	// The dark where things meet (Lumen's short reach).
	UPROPERTY(Config, EditAnywhere, Category = "Film")
	float Corners = 1.f;

	// Counts the changes made while tuning.
	static inline uint32 Edition = 1;
};
