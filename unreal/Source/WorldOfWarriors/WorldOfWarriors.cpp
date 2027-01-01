#include "WorldOfWarriors.h"

#include "CoreGlobals.h"
#include "Internationalization/StringTableRegistry.h"
#include "Modules/ModuleManager.h"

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
		GAreScreenMessagesEnabled = GIsEditor;
		LOCTABLE_FROMFILE_GAME("WowStrings", "WowStrings", "Localization/WowStrings.csv");
	}
};

IMPLEMENT_PRIMARY_GAME_MODULE(FWorldOfWarriorsModule, WorldOfWarriors, "WorldOfWarriors");
