#include "UI/WowUiSet.h"

#include "UObject/StrongObjectPtr.h"
#include "WorldOfWarriors.h"

const UWowUiSet* UWowUiSet::Get()
{
	static TStrongObjectPtr<UWowUiSet> Held;
	static bool bAsked = false;
	if (!bAsked && !IsRunningDedicatedServer())
	{
		bAsked = true;
		Held.Reset(GetDefault<UWowUiSettings>()->UiSet.LoadSynchronous());
		if (!Held)
		{
			UE_LOG(LogWow, Warning, TEXT("No interface set (Tools/import_ui.py makes it): the menus are drawn plain"));
		}
	}
	return IsEngineExitRequested() ? nullptr : Held.Get();
}
