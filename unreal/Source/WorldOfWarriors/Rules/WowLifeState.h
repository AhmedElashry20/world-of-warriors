// World of Warriors: what a Life character carries between servers that is not money or items
// (those are the backend's ledger): its body's state, its gear, the day's takes, its parcel and the
// day's counts. Written as text (Write) the backend keeps as it is (backend schema 9), read back on
// whichever server the character joins next (Read). Standard C++.
// Format: version 1, one "key=value" per line (unknown keys are ignored, for later versions to add
// to); lists "a,b"; a day's take "source@day"; a gun "id/ammo/reserve". Ids must be plain
// (letters, digits, '.', '_', '-', ':'): Write leaves out what is not (a gun, a job, a take), so
// what it writes always reads back; a damaged text, another version or a number out of range is
// refused whole. Numbers are written and read in the C locale (the game server's).
#pragma once

#include "WowCombat.h"
#include "WowEscort.h"
#include "WowJobs.h"
#include "WowLife.h"
#include "WowLiving.h"

#include <map>
#include <string>
#include <vector>

namespace Wow::LifeSave
{

struct State
{
	double Health = 0.0;
	double Fatigue = 0.0;
	double Hunger = 0.0;
	double Thirst = 0.0;
	double FlaskMl = 0.0;
	double Vest = 0.0;
	double Helmet = 0.0;
	// Wounds (optional keys: a text without them reads as none).
	double BleedRate = 0.0;
	bool bLegWound = false;
	bool bArmWound = false;
	bool bKit = false;
	Loadout::Kit Kit;
	std::map<std::string, int> Daily;   // source -> day last taken
	std::vector<std::string> TakenToday;
	int TakenDay = -1;
	Jobs::Run::Saved Job;
	Escort::Run::Counts Escorts;
	// A mission from a Living World conversation (optional key "living": a text without it reads
	// as none). Its one-sentence brief is not kept (the HUD shows the kind and the place).
	bool bLiving = false;
	Living::Run::Saved Living;
};

std::string Write(const State& S);
// False (and `Out` untouched) when the text is damaged, of another version, or out of range.
bool Read(const std::string& Text, State& Out);

// Whether `Id` is a plain id (1..64 of letters, digits, '.', '_', '-', ':').
bool PlainId(const std::string& Id);

} // namespace Wow::LifeSave
