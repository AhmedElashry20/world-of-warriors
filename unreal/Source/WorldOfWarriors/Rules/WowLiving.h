// World of Warriors: the Living World mode's rules in the game server (docs/LIVING_WORLD.md),
// standard C++. The backend's language model writes what a person says and may propose a mission;
// the backend checks the proposal and gives back a mission card: a title, a brief, and 1 to 5 steps
// built from the pieces the game already runs, each with a line of the story. Here the game server
// decides:
// - when a character may talk to a person: near enough, not fighting, not faster than a line every
//   few seconds, and what part of its line is sent (cut to a number of characters, never inside one);
// - how the card's steps are played, one after another: a delivery (taken at one job point, handed
//   over at another), an escort (the caravan arrives), a hunt (so many of an animal), a clear (so
//   many raiders down near a place), going to a place, talking to a person. One mission at a time,
//   with a deadline in in-game hours (the steps' hours added up).
// The money and the experience are the backend's to pay, once, under the card's id, when told the
// mission is done (POST /v1/living/missions/{id}); nothing here pays.
#pragma once

#include "WowRules.h"

#include <cstdint>
#include <string>
#include <vector>

namespace Wow::Living
{

enum class Kind
{
	None,
	Delivery,
	Escort,
	Hunt,
	Clear,
	Goto,
	Talk,
};

// "delivery", "escort", "hunt", "clear", "goto", "talk" (anything else: None).
Kind KindOf(const std::string& Key);
const char* KindKey(Kind K);

// One step of a mission.
struct Step
{
	Kind K = Kind::None;
	std::string From, To;   // delivery: job points
	std::string Escort;     // escort: its id (the escorts' table)
	std::string Animal;     // hunt: its id (the animals' table)
	std::string Place;      // clear, goto: a job point
	std::string Npc;        // talk: a person's id
	int Count = 0;          // hunt: animals; clear: raiders
	std::string Line;       // the story's line for it, in the player's language (not saved)
};

// A step the game can play: the fields its kind needs (two different places for a delivery;
// 1..20 for a count).
bool Valid(const Step& S);

// A mission card as the backend offers it.
struct Card
{
	std::string Id;     // "living:<uuid>"
	std::string Npc;    // who offered it
	std::string Title;  // (not saved)
	std::string Brief;  // one sentence, in the player's language (not saved)
	std::vector<Step> Steps;
	std::int64_t Money = 0;
	double Xp = 0.0;
};
constexpr size_t MaxSteps = 5;

// A card the game can play: an id of the backend's form, a person, 1..MaxSteps steps all valid,
// at most one escort, money and xp >= 0 (and none NaN).
bool Valid(const Card& C);

// The in-game hours a step is given (the mission's deadline is them added up).
double HoursFor(Kind K, const Balance& B);

// Whether a character may say a line to a person now; nullptr when it may, else the toast's key:
// living.err_far (beyond LivingTalkRange m), living.err_fighting (hurt or fired within
// LivingCalmSeconds), living.err_wait (a line within LivingTalkCooldown s).
const char* CanTalk(double DistanceM, double SinceCombatS, double SinceLastLineS, const Balance& B);

// The player's line as sent: control characters out, runs of spaces as one, trimmed, at most
// `MaxChars` characters (UTF-8 code points: a character is never cut in two; a malformed byte is
// dropped).
std::string ClampLine(const std::string& Utf8, int MaxChars);

enum class Result
{
	None,
	Accepted,   // the card is the character's mission now
	Busy,       // one at a time
	Invalid,    // not a card the game can play
	Picked,     // delivery: the parcel taken at From
	Progress,   // hunt / clear: one more (Got of Need)
	StepDone,   // a step done, the next one begins (Step of Steps)
	Done,       // the last step done: tell the backend, it pays
	Failed,     // tell the backend: nothing paid
};

struct Outcome
{
	Result R = Result::None;
	std::string Key;      // the toast
	std::string Mission;  // the card's id
	int Got = 0;
	int Need = 0;
	int Step = 0;         // the step now (0 ..), of Steps
	int Steps = 0;
};

// One character's mission from a conversation.
class Run
{
public:
	bool Active() const { return !Mission.Id.empty(); }
	const Card& Current() const { return Mission; }
	// The step being played now (an empty step when none).
	const Step& Now() const;
	int StepIndex() const { return Index; }
	bool HasParcel() const { return bPicked; }
	int Got() const { return Count; }
	double Deadline() const { return Until; }
	// Where to head for now: a job point (delivery: From, then To; clear, goto: Place), an escort's
	// id (its post), a person's id (talk); empty for a hunt.
	std::string Target() const;

	// Takes `C` at `NowHours` (absolute in-game hours): its deadline is the steps' hours added up.
	Outcome Accept(const Card& C, double NowHours, const Balance& B);
	// At job point `Point` (F there): a delivery's parcel taken at From or handed over at To; a goto
	// step reached.
	Outcome Arrive(const std::string& Point);
	// The character talked to person `Npc` (F at them).
	Outcome Talked(const std::string& Npc);
	// The character killed one of `Animal`.
	Outcome Killed(const std::string& Animal);
	// The character brought down a raider `DistanceM` from the clear's place.
	Outcome RaiderDown(double DistanceM, const Balance& B);
	// An escort the character took ended (arrived or lost).
	Outcome EscortEnded(const std::string& EscortId, bool bArrived);
	// Each tick: failed once `NowHours` passes the deadline.
	Outcome Check(double NowHours);
	// The body died: a carried parcel is lost (the mission fails); the other steps go on.
	Outcome Lose();
	// The player gave it up.
	Outcome Abandon();

	// Everything of it, to save with the character.
	struct Saved
	{
		Card Mission;
		double Until = -1.0;
		int Index = 0;
		bool bPicked = false;
		int Count = 0;
	};
	Saved Save() const { return {Mission, Until, Index, bPicked, Count}; }
	// (An invalid saved card restores nothing.)
	void Restore(const Saved& S);

private:
	// The current step is done: the next one, or the mission.
	Outcome Advance();
	Outcome End(Result R, const char* Key);
	Outcome Here(Result R, const char* Key) const;
	Card Mission;
	double Until = -1.0;  // < 0: no deadline
	int Index = 0;
	bool bPicked = false;
	int Count = 0;
};

} // namespace Wow::Living
