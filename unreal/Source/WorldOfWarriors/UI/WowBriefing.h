// What is said to a soldier in words as a match goes: the briefing while the squads stand ready (what the
// operation is, the place by its real name, the city and the hour, what is to be done), at the side the
// language is read from, a line at a time; and the radio of his side (FWowRadioCall) as it speaks, a few
// lines, each gone after a while; and what the commander says before the plane (AWowPlane::Says), under
// the picture as in a film. The scores, the count and the marks are the HUD's.
#pragma once

#include "CoreMinimal.h"
#include "Game/WowRadio.h"
#include "Subsystems/WorldSubsystem.h"

#include "WowBriefing.generated.h"

class AWowGameState;
class SWowBriefing;

UCLASS()
class WORLDOFWARRIORS_API UWowBriefingSubsystem : public UTickableWorldSubsystem
{
	GENERATED_BODY()

public:
	virtual bool ShouldCreateSubsystem(UObject* Outer) const override;
	virtual void Deinitialize() override;
	virtual void Tick(float DeltaTime) override;
	virtual TStatId GetStatId() const override;

	// A call in the player's language, with who says it before it; empty: the table has no words for it.
	FText Words(const FWowRadioCall& Call, const AWowGameState& GS);

private:
	void Say(const FWowRadioCall& Call);
	void Brief(const AWowGameState& GS);
	// The hour of the match (below nought: nobody named one).
	double Hour(const AWowGameState& GS) const;
	// The commander's words now (empty: he is quiet).
	FText Command(const AWowGameState& GS) const;

	TSharedPtr<SWowBriefing> Page;
	TWeakObjectPtr<AWowGameState> Heard;
	FDelegateHandle Ear;
	bool bToldBefore = false;
	int32 ToldRound = -1;
};
