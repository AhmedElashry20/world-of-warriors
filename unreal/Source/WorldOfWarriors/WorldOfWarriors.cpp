#include "WorldOfWarriors.h"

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
		LOCTABLE_FROMFILE_GAME("WowStrings", "WowStrings", "Localization/WowStrings.csv");
	}
};

IMPLEMENT_PRIMARY_GAME_MODULE(FWorldOfWarriorsModule, WorldOfWarriors, "WorldOfWarriors");
