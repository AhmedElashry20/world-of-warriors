#include "UI/WowUiSet.h"

#include "Engine/Texture2D.h"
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

UTexture2D* UWowUiSet::PictureNamed(FName Name) const
{
	if (UTexture2D* const* Found = Pictures.Find(Name))
	{
		return *Found;
	}
	const TSoftObjectPtr<UTexture2D>* Map = Maps.Find(Name);
	UTexture2D* Its = Map ? Map->LoadSynchronous() : nullptr;
	if (Its)
	{
		Read.AddUnique(Its);
	}
	return Its;
}

void UWowUiSet::LetGoOfArt() const
{
	Read.RemoveAll([](const TObjectPtr<UTexture2D>& T) { return !T || IsArt(T->GetFName()); });
}
