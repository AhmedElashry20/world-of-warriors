// The side's radio (see FWowRadioCall): what the squads, the places held and the match itself say, as data.
#pragma once

#include "CoreMinimal.h"
#include "Engine/NetSerialization.h"
#include "GameFramework/PlayerState.h"

#include "WowRadio.generated.h"

// Something said on a side's radio, as data: the HUD writes it and the sound speaks it, each in the
// player's language, by its key (localization: radio.*). It comes to those of the side it is meant for.
USTRUCT(BlueprintType)
struct FWowRadioCall
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	FName Key;

	// The place it is about (a flag's number, a hardpoint's, the front's; -1 none) and where that is.
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	int32 Place = -1;

	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	FVector_NetQuantize At = FVector::ZeroVector;

	// Who says it (null: headquarters).
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	TObjectPtr<APlayerState> By = nullptr;

	// 0 plain, 1 good for the listener's side, 2 bad for it.
	UPROPERTY(BlueprintReadOnly, Category = "Wow")
	uint8 Tone = 0;
};

DECLARE_MULTICAST_DELEGATE_OneParam(FOnWowRadio, const FWowRadioCall&);
