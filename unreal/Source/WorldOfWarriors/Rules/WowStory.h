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
//   extract  reach At to end the mission (won); Chase enemies come after the player from behind
//   search   Count points round At (within Radius), each reached in any order (SearchReach m)
//   rescue   the ally Ally is a captive at At, held by Count guards within GuardRadius: with them
//            down, reach the captive (within Radius). Until then the captive cannot be hurt
// Any step may carry Limit (s: not done in time, lost) and Lost (the text of that loss); an
// EscortAlly (that ally falls: lost, EscortLost). goto, search and plant may be Unseen: Guards
// sentries stand watch, and being taken in by one loses the mission. A plant with bBlast false
// (a beacon) sets nothing off at the end.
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
	Search,
	Rescue,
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
	int Guards = 0;            // search: mercenaries round it; unseen: the sentries
	double GuardNear = 0.0;    // 0: by the kind of step
	double GuardRadius = 0.0;
	int Ally = -1;             // rescue: the captive (an index in Allies)
	int Chase = 0;             // extract
	double Limit = 0.0;        // seconds; 0: none
	std::string Lost;
	bool bUnseen = false;
	bool bBlast = true;        // plant
	int EscortAlly = -1;
	std::string EscortLost;
};

constexpr int OverrunEnemies = 3;
constexpr double OverrunTime = 12.0;
constexpr double SearchReach = 3.5;  // m: how near a search's point is collected
constexpr int SearchMax = 12;
constexpr int ChaseMax = 8;
constexpr double LimitMin = 10.0;
constexpr double LimitMax = 900.0;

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
	int Chapter = 1;
	int Tier = 0;     // how far along the campaign (0: the first): sharpens the mercenaries
	std::vector<Step> Steps;

	// Problems with the data (empty: sound).
	std::vector<std::string> Problems() const;

	// Briefing read: play starts at the first step.
	void Begin();
	void Fail();
	// One server tick: the player's distance (m) to the step's place, enemies alive within its
	// radius (for clear: how many of its count are left; rescue: guards within their radius),
	// whether Use is held, the step's escorted ally down, a sentry taking the player in.
	TickResult Tick(double Dt, double Dist, int EnemiesNear, bool bUsing = false, bool bEscortDown = false, bool bSpotted = false);
	// A search's point `I` collected; true the first time.
	bool MarkFound(int I);
	bool IsFound(int I) const { return I >= 0 && I < SearchMax && (Found & (1u << I)) != 0; }
	int FoundCount() const;
	unsigned FoundBits() const { return Found; }
	// The ally still held captive (an index in Allies; a rescue at or after the step in play), or -1.
	int Captive() const;
	// The ally the step in play must keep alive, or -1.
	int EscortAlly() const { return Current() ? Current()->EscortAlly : -1; }
	// A stealth step is in play.
	bool Unseen() const;
	// Seconds left of the step's limit (0: it has none, or it is up).
	double LimitLeft() const;
	double StepElapsed() const { return StepTime; }
	// Why a lost mission was lost: a text key ("": overrun, or not lost).
	const std::string& FailKey() const { return Why; }
	// Seconds left to hold (hold or plant), else 0.
	double HoldLeft() const;

	const Step* Current() const { return Index < Steps.size() ? &Steps[Index] : nullptr; }
	State GetState() const { return S; }
	size_t StepIndex() const { return Index; }
	double Held() const { return HeldFor; }
	double Overrun() const { return Over; }
	// What clients get, and setting it there.
	void SetFromServer(State InState, size_t InIndex, double InHeld, double InOverrun, unsigned InFound = 0,
		const std::string& InWhy = std::string(), double InStepTime = 0.0);

private:
	void Enter(size_t I);
	std::string LostText(const char* Fallback) const;
	unsigned Found = 0;
	std::string Why;
	size_t Index = 0;
	double HeldFor = 0.0;
	double StepTime = 0.0;
	double Over = 0.0;
	size_t Said = 0;
	State S = State::Briefing;
};

// Reads a mission from its .story text; false (with `Error`) when it cannot be read.
bool Parse(const std::string& Text, Mission& Out, std::string& Error);

// The heading a won mission ends on: the campaign done (NextChapter 0: none after), a chapter done,
// or plain won.
std::string WonHead(int Chapter, int NextChapter);

// The order missions are played in (ids), the next one to play, and the ones open.
std::string NextId(const std::vector<std::string>& Order, const std::vector<std::string>& Done);
std::vector<std::string> OpenIds(const std::vector<std::string>& Order, const std::vector<std::string>& Done);

} // namespace Wow::Story
