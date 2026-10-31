// World of Warriors: the Living World mode's rules in the game server (docs/LIVING_WORLD.md),
// standard C++. The backend's language model writes what a person says and may propose a mission;
// the backend checks the proposal and gives back a mission card (its id, kind, places, money, xp).
// Here the game server decides:
// - when a character may talk to a person: near enough, not fighting, not faster than a line every
//   few seconds, and what part of its line is sent (cut to a number of characters, never inside one);
// - how a card's mission is played out of the pieces the game already runs: a delivery (taken at one
//   job point, handed over at another), an escort (the caravan arrives), a hunt (so many of an animal),
//   a clear (so many raiders down near a place); one at a time, with a deadline in in-game hours.
// The money and the experience are the backend's to pay, once, under the card's id, when told the
// mission is done (POST /v1/living/missions/{id}); nothing here pays.
#pragma once

#include "WowRules.h"

#include <cstdint>
#include <string>

namespace Wow::Living
{

enum class Kind
{
	None,
	Delivery,
	Escort,
	Hunt,
	Clear,
};

// "delivery", "escort", "hunt", "clear" (anything else: None).
Kind KindOf(const std::string& Key);
const char* KindKey(Kind K);

// A mission card as the backend offers it.
struct Card
{
	std::string Id;     // "living:<uuid>"
	std::string Npc;    // who offered it
	Kind K = Kind::None;
	std::string From, To;   // delivery: job points
	std::string Escort;     // escort: its id (the escorts' table)
	std::string Animal;     // hunt: its id (the animals' table)
	std::string Place;      // clear: a job point
	int Count = 0;          // hunt: animals; clear: raiders
	std::int64_t Money = 0;
	double Xp = 0.0;
	std::string Brief;      // one sentence, in the player's language
};

// A card the game can play: an id of the backend's form, a person, the fields its kind needs
// (two different places for a delivery; 1..20 for a count), money and xp >= 0 (and none NaN).
bool Valid(const Card& C);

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
	Done,       // tell the backend: it pays
	Failed,     // tell the backend: nothing paid
};

struct Outcome
{
	Result R = Result::None;
	std::string Key;      // the toast
	std::string Mission;  // the card's id
	int Got = 0;
	int Need = 0;
};

// One character's mission from a conversation.
class Run
{
public:
	bool Active() const { return !Mission.Id.empty(); }
	const Card& Current() const { return Mission; }
	bool HasParcel() const { return bPicked; }
	int Got() const { return Count; }
	double Deadline() const { return Until; }
	// The job point to head for now (delivery: From, then To; clear: Place; else empty; an escort's
	// post is found by the escort's id).
	std::string Target() const;

	// Takes `C` at `NowHours` (absolute in-game hours), with LivingDeliveryHours / LivingHuntHours /
	// LivingClearHours / LivingEscortHours to do it in (an escort: started at its post by the player,
	// then the escort's own rules run it; its end ends this).
	Outcome Accept(const Card& C, double NowHours, const Balance& B);
	// At job point `Point`: a delivery's parcel is taken at From, handed over at To.
	Outcome Arrive(const std::string& Point);
	// The character killed one of `Animal`.
	Outcome Killed(const std::string& Animal);
	// The character brought down a raider `DistanceM` from the clear's place.
	Outcome RaiderDown(double DistanceM, const Balance& B);
	// An escort the character took ended (arrived or lost).
	Outcome EscortEnded(const std::string& EscortId, bool bArrived);
	// Each tick: failed once `NowHours` passes the deadline.
	Outcome Check(double NowHours);
	// The body died: a carried parcel is lost (the delivery fails); the others go on.
	Outcome Lose();
	// The player gave it up.
	Outcome Abandon();

	// Everything of it, to save with the character.
	struct Saved
	{
		Card Mission;
		double Until = -1.0;
		bool bPicked = false;
		int Count = 0;
	};
	Saved Save() const { return {Mission, Until, bPicked, Count}; }
	// (An invalid saved card restores nothing.)
	void Restore(const Saved& S);

private:
	Outcome End(Result R, const char* Key);
	Card Mission;
	double Until = -1.0;  // < 0: no deadline
	bool bPicked = false;
	int Count = 0;
};

} // namespace Wow::Living
