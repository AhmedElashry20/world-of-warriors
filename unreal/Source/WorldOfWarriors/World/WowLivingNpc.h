// A person of the Living World mode (docs/LIVING_WORLD.md) standing in a Life level: Use (F) near
// them opens the talk window on the owner's screen. What they say comes from the backend (its
// language model, its people in data/living/npcs.json); the game server sends each line and turns a
// mission they offer into one of the game's own (Wow::Living). Place one per person; `Npc` is the
// person's id in the backend's data ("trader_saeed" ...), their name the string "living.npc.<Npc>".
// Their look (a MetaHuman, a Blueprint child) is the level's.
#pragma once

#include "CoreMinimal.h"
#include "Survival/WowInteractable.h"

#include "WowLivingNpc.generated.h"

class USkeletalMeshComponent;

UCLASS()
class WORLDOFWARRIORS_API AWowLivingNpc : public AWowInteractable
{
	GENERATED_BODY()

public:
	AWowLivingNpc();

	UPROPERTY(EditAnywhere, Category = "Wow")
	FName Npc;

	// The job point they live at ("village" ...): told to them as where they are.
	UPROPERTY(EditAnywhere, Category = "Wow")
	FName Home;

	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Wow")
	TObjectPtr<USkeletalMeshComponent> Body;

	virtual bool Interact(AWowCharacter* Who) override;
	virtual FText Prompt(const AWowCharacter* Who) const override;

	// The person `Id` in `World` (nullptr: none placed).
	static AWowLivingNpc* Find(const UWorld* World, FName Id);
	// Their name on screen.
	static FText NameOf(FName Id);
};
