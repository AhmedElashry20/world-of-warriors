// The heads-up display: health, armour, ammo, the match's score and clock. Built in Slate (text
// shaping for Arabic, right to left), every word from the WowStrings string table (CLAUDE.md
// rule 6: no strings in code). A designer's UMG HUD can replace it later; it reads the same data.
#pragma once

#include "CoreMinimal.h"
#include "GameFramework/HUD.h"

#include "WowHUD.generated.h"

class SWidget;

UCLASS()
class WORLDOFWARRIORS_API AWowHUD : public AHUD
{
	GENERATED_BODY()

protected:
	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type EndPlayReason) override;

private:
	TSharedPtr<SWidget> Root;
};
