// The heads-up display: what is painted over the match (SWowGlass, UI/WowHudGlass.h), the sheet and the
// talk window that are pressed, and what covers the eyes: a scope's rim, sleep, a stun grenade's white.
// Built in Slate, every word from the WowStrings string table (PROJECT_NOTES.md rule 6: no strings in code).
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
