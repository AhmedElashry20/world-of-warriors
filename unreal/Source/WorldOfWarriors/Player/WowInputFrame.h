// One tick of a player's input as it travels to the server (the rules' Wow::Input). The server
// cleans every frame (Sanitize) before using it, so a modified client cannot move faster, look
// further or press buttons that do not exist.
#pragma once

#include "CoreMinimal.h"
#include "Core/WowConvert.h"
#include "Rules/WowCombat.h"

#include "WowInputFrame.generated.h"

USTRUCT()
struct WORLDOFWARRIORS_API FWowInputFrame
{
	GENERATED_BODY()

	UPROPERTY()
	uint32 Seq = 0;

	// Rules' convention: X right, Y back (-1 forward).
	UPROPERTY()
	FVector2D Move = FVector2D::ZeroVector;

	// Unreal degrees (the control rotation).
	UPROPERTY()
	float Yaw = 0.f;

	UPROPERTY()
	float Pitch = 0.f;

	UPROPERTY()
	uint32 Buttons = 0;

	// The server tick the client was drawing others at (lag compensation).
	UPROPERTY()
	float ViewTick = 0.f;

	// The rules' frame, cleaned; false when it must be dropped (NaN, infinity).
	bool ToRules(Wow::Input& Out) const
	{
		Out.Seq = Seq;
		Out.Move = {Move.X, Move.Y};
		Out.Yaw = WowConvert::YawToRules(Yaw);
		Out.Pitch = WowConvert::PitchToRules(Pitch);
		Out.Buttons = Buttons;
		Out.ViewTick = ViewTick;
		return Out.Sanitize();
	}
};
