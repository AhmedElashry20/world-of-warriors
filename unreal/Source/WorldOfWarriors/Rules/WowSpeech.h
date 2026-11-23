// World of Warriors: the game speaks Arabic (the owner, 2026-11-23), standard C++. The text starts
// in Arabic whatever the device's language, English only when the player chose it; the soldiers'
// shouts in the fight (reloading, a frag thrown, hit, an enemy down) are each soldier's own voice,
// by their id, and a soldier shouts once every ShoutGapMs at most. The Godot test bed's
// Settings.starting_language, VoiceLines.soldier and Range.shout.
#pragma once

#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace Wow::Speech
{

// The language a saved settings file starts the game in: its own when the player chose it and the
// game has it, else "ar". `Saved` null: no file, or none saved.
std::string StartingLanguage(const std::string* Saved, bool bChosen, const std::vector<std::string>& Languages);

// The voice a soldier shouts in: one of `Soldiers`, by their id (negative ids too: the bots'),
// the same on every machine; "" when there are none.
std::string SoldierVoice(std::int64_t Id, const std::vector<std::string>& Soldiers);

constexpr std::int64_t ShoutGapMs = 3500;

// Who may shout now: one shout per soldier every ShoutGapMs.
class ShoutGap
{
public:
	// True (and noted) when `Id` has not shouted within ShoutGapMs before `NowMs`.
	bool Allow(std::int64_t Id, std::int64_t NowMs);

private:
	std::map<std::int64_t, std::int64_t> Last;
};

} // namespace Wow::Speech
