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
	double ViewTick = 0.0;

	// As it travels: the stick in 127ths, the look in 65536ths of a turn, the tick in 16ths. The owner
	// steps its own copy with these same numbers, so both ends fire along the same line.
	void Round();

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

// The newest frame and the few before it: a word lost on the way loses nothing, the next has it too
// (the server steps each frame once, by its number).
USTRUCT()
struct WORLDOFWARRIORS_API FWowInputBurst
{
	GENERATED_BODY()

	static constexpr int32 Most = 4;

	TArray<FWowInputFrame, TInlineAllocator<Most>> Frames;  // oldest first, their numbers in a row
	// What the player plays with now (Wow::Online::Hand).
	uint8 Hand = 2;

	bool NetSerialize(FArchive& Ar, class UPackageMap* Map, bool& bOutSuccess);
};

template <>
struct TStructOpsTypeTraits<FWowInputBurst> : public TStructOpsTypeTraitsBase2<FWowInputBurst>
{
	enum
	{
		WithNetSerializer = true
	};
};
