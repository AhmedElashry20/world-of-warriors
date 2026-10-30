// World of Warriors: story missions (the test bed's core/story/story_mission.gd), standard C++. A
// mission is a briefing and steps done one after the other; the server runs it and sends clients
// (state, step, held, overrun). Places are names the level resolves (`At`); every text is a key in
// localization/strings.csv. Armies and people are fictional.
// Step kinds:
//   goto     reach At (within Radius m)
//   clear    no enemy left within Radius m of At (after Count were sent there)
//   hold     stay within Radius m of At for Seconds while enemies come (being away pauses it; away
//            while OverrunEnemies or more are in it for OverrunTime s: lost)
//   plant    at At (within Radius), hold Use for Seconds; what is done stays done if let go
//   extract  reach At to end the mission (won)
// Each step may carry radio lines {who, say, after s}, said in order once the step starts.
// The data: data/story/<id>.json, made into Content/Data/Story/<id>.story by unreal/Tools/make_data.py
// (one "key=value" a line; Parse reads it).
#pragma once

#include <string>
#include <vector>

namespace Wow::Story
{

enum class Kind
{
	Goto,
	Clear,
	Hold,
	Plant,
	Extract,
};

enum class State
{
	Briefing,
	Playing,
	Won,
	Failed,
};

struct Line
{
	std::string Who;
	std::string Say;
	double After = 0.0;
};

struct Step
{
	Kind K = Kind::Goto;
	std::string At;
	std::string Objective;
	double Radius = 6.0;
	double Seconds = 0.0;
	int Count = 0;
	std::vector<Line> Lines;
};

constexpr int OverrunEnemies = 3;
constexpr double OverrunTime = 12.0;

struct TickResult
{
	bool bDone = false;
	std::vector<Line> Lines;  // to show now
};

class Mission
{
public:
	std::string Id;
	std::string TitleKey;
	std::string Map;
	std::string Time = "noon";
	std::vector<std::string> Briefing;
	std::vector<std::string> Allies;
	bool bAlliesFollow = false;
	double Xp = 0.0;  // given once per character, the first time it is won
	std::vector<Step> Steps;

	// Problems with the data (empty: sound).
	std::vector<std::string> Problems() const;

	// Briefing read: play starts at the first step.
	void Begin();
	void Fail();
	// One server tick: the player's distance (m) to the step's place, enemies alive within its
	// radius (for clear: how many of its count are left), whether Use is held.
	TickResult Tick(double Dt, double Dist, int EnemiesNear, bool bUsing = false);
	// Seconds left to hold (hold or plant), else 0.
	double HoldLeft() const;

	const Step* Current() const { return Index < Steps.size() ? &Steps[Index] : nullptr; }
	State GetState() const { return S; }
	size_t StepIndex() const { return Index; }
	double Held() const { return HeldFor; }
	double Overrun() const { return Over; }
	// What clients get, and setting it there.
	void SetFromServer(State InState, size_t InIndex, double InHeld, double InOverrun);

private:
	void Enter(size_t I);
	size_t Index = 0;
	double HeldFor = 0.0;
	double StepTime = 0.0;
	double Over = 0.0;
	size_t Said = 0;
	State S = State::Briefing;
};

// Reads a mission from its .story text; false (with `Error`) when it cannot be read.
bool Parse(const std::string& Text, Mission& Out, std::string& Error);

// The order missions are played in (ids), the next one to play, and the ones open.
std::string NextId(const std::vector<std::string>& Order, const std::vector<std::string>& Done);
std::vector<std::string> OpenIds(const std::vector<std::string>& Order, const std::vector<std::string>& Done);

} // namespace Wow::Story
