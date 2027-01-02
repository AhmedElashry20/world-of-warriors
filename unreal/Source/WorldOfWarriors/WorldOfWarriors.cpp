#include "WorldOfWarriors.h"

#include "CoreGlobals.h"
#include "Engine/World.h"
#include "Internationalization/StringTableRegistry.h"
#include "Misc/CoreDelegates.h"
#include "Modules/ModuleManager.h"
#include "UObject/UObjectHash.h"

DEFINE_LOG_CATEGORY(LogWow);

// The game's words: the WowStrings string table (Content/Localization/WowStrings.csv, English
// source; the Arabic from Content/Localization/ar/WowStrings.po through the Localization
// Dashboard). Made from the test bed's localization/strings.csv by unreal/Tools/make_data.py.
class FWorldOfWarriorsModule : public FDefaultGameModuleImpl
{
public:
	virtual void StartupModule() override
	{
		// The engine's own notes to who builds the game are kept off the players' screen (they are in the log).
		// (The engine switches them on again as it starts.)
		FCoreDelegates::OnFEngineLoopInitComplete.AddLambda([]() { GAreScreenMessagesEnabled = GIsEditor; });
		LOCTABLE_FROMFILE_GAME("WowStrings", "WowStrings", "Localization/WowStrings.csv");
		// What is kept for ever must not belong to a map: the engine ends the game when such a map closes. Said by name, and let go.
		FWorldDelegates::OnPostWorldCleanup.AddLambda([](UWorld* World, bool, bool)
		{
			ForEachObjectWithOuter(World, [World](UObject* Object)
			{
				if (Object->IsRooted())
				{
					UE_LOG(LogWow, Warning, TEXT("%s belongs to %s, which closes, and was to be kept for ever: let go"), *Object->GetFullName(), *World->GetName());
					Object->RemoveFromRoot();
				}
			}, EGetObjectsFlags::IncludeNestedObjects);
		});
	}
};

IMPLEMENT_PRIMARY_GAME_MODULE(FWorldOfWarriorsModule, WorldOfWarriors, "WorldOfWarriors");
