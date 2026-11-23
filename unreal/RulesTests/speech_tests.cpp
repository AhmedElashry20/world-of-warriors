// The game speaks Arabic: the text starts in Arabic unless English was chosen, each soldier shouts
// in their own voice, once every ShoutGapMs at most (tests/unit/test_save_and_localization.gd's
// test_arabic_first, test_voice_lines.gd, the NET suite's grenade shout).
#include "../Source/WorldOfWarriors/Rules/WowSpeech.h"
#include "harness.h"

#include <set>

using namespace Wow::Speech;

TEST(speech_arabic_first)
{
	const std::vector<std::string> Langs = {"ar", "en"};
	const std::string En = "en";
	const std::string Fr = "fr";
	Check(StartingLanguage(nullptr, false, Langs) == "ar", "no file: Arabic");
	Check(StartingLanguage(&En, false, Langs) == "ar", "English saved but not chosen (an English phone's first run): Arabic");
	Check(StartingLanguage(&En, true, Langs) == "en", "English chosen in the settings: English");
	Check(StartingLanguage(&Fr, true, Langs) == "ar", "a language the game has not: Arabic");
}

TEST(speech_soldier_voices)
{
	const std::vector<std::string> Soldiers = {"soldier_1", "soldier_2", "soldier_3", "soldier_4"};
	std::set<std::string> Heard;
	for (const std::int64_t Id : {-7LL, -1LL, 0LL, 1LL, 2LL, 3LL, 4LL, 1001LL, 1553102748LL})
	{
		Heard.insert(SoldierVoice(Id, Soldiers));
	}
	Check(Heard.size() == 4 && Heard.count("") == 0, "every id has one of the four voices, the bots' negative ids too");
	Check(SoldierVoice(5, Soldiers) == SoldierVoice(5, Soldiers) && SoldierVoice(5, Soldiers) == "soldier_2", "by the id, the same on every machine");
	Check(SoldierVoice(-1, Soldiers) == "soldier_4", "as Godot's posmod: -1 is the last");
	Check(SoldierVoice(3, {}).empty(), "no voices: none");
}

TEST(speech_shout_gap)
{
	ShoutGap Gap;
	Check(Gap.Allow(7, 1000), "a first shout");
	Check(!Gap.Allow(7, 1000 + ShoutGapMs - 1), "not again within the gap (the predicted throw and the server's)");
	Check(Gap.Allow(8, 1001), "another soldier meanwhile");
	Check(Gap.Allow(7, 1000 + ShoutGapMs), "again once the gap is over");
}
