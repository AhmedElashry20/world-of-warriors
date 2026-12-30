// World of Warriors: how a side's bots move and hold ground together, standard C++. Wow::Ai::Brain is one
// man: what he sees, fights and flees from. This is his squad: who goes where, by which cover, who watches
// while another moves, who holds which way in. It gives each man an order; the brain carries it out when
// it has no fight of its own (Unreal: AWowGameMode::BotGoal and Wow::Squad::Carry).
//
//   Far from the enemy and nothing heard: on the move together, a pair to each side of the street, from
//     cover to cover without stopping.
//   Near the place, or once somebody has been met: by bounds. One of each pair goes to the next cover while
//     the other watches ahead from his; then the other passes him.
//   The second pair comes in from another side than the first.
//   Open ground under an enemy's eye: a smoke first, then across.
//   At the place: each to cover of his own facing a way in of his own, and he stays there.
// What it knows of the enemy is what its men have seen or heard (Seen), nothing else.
#pragma once

#include "WowMath.h"

#include <cstdint>
#include <map>
#include <vector>

namespace Wow::Ai
{
struct Intent;
}

namespace Wow::Squad
{

// A place on the ground with something to get behind: bit k of `Low`, something as high as a crouched head
// within a step in direction k (Sector); of `High`, as high as a standing eye.
struct Spot
{
	Vec3 At;
	uint16_t Low = 0;
	uint16_t High = 0;
};

constexpr int Sectors = 16;
int Sector(const Vec3& From, const Vec3& To);
Vec3 SectorDir(int K);
// Hidden there, crouched, from somebody in that direction; and able to shoot that way from it: over it
// standing, or past its corner.
bool Hides(const Spot& S, int Toward);
bool Shoots(const Spot& S, int Toward);
// How well it serves against that direction: 0 nothing, 1 something at his back or side, 2 hidden, 3 hidden
// and able to shoot over or past it.
int Worth(const Spot& S, int Toward);

class IGround
{
public:
	virtual ~IGround() = default;
	// The way on foot (its corners, the first where it starts); empty: none.
	virtual std::vector<Vec3> Way(const Vec3& From, const Vec3& To) const = 0;
	virtual void SpotsNear(const Vec3& At, double Within, std::vector<Spot>& Out) const = 0;
	// Nothing solid (nor smoke) between two points.
	virtual bool Clear(const Vec3& From, const Vec3& To) const = 0;
};

// One of the side's bots now.
struct Man
{
	int Id = 0;
	Vec3 At;
	double Health = 100.0;
	int Smokes = 0;
	// Fighting, falling back or treating himself: his brain's own business for now.
	bool bBusy = false;
};

// Where a pair is to go.
struct Goal
{
	Vec3 At;
	double Radius = 6.0;
	int Place = -1;          // the place's number, for the calls
	bool bTake = true;       // must be stood on to be taken or kept
	std::vector<Vec3> Ways;  // the ways into it, some way out along each
};

struct Order
{
	enum class Kind : int { None, Go, Watch, Hold, Smoke };
	Kind What = Kind::None;
	Vec3 To;
	bool bLook = false;
	Vec3 LookAt;
	bool bCrouch = false;
	bool bRun = false;
	// Smoke: where it is to land, and which one of the round it is (the order stands a moment: it is thrown
	// once).
	Vec3 SmokeAt;
	int Smoke = 0;
};

// What is said on the side's radio: by key, for the HUD and the sound to put into words and voices.
enum class Say : int
{
	MoveOut,      // the start: all together
	Moving,       // the pair's next man goes
	Covering,     // and the one who watches for him
	Flanking,     // the second pair goes round
	Smoke,        // a smoke before crossing
	InPosition,   // at the place, watching his way in
	Contact,      // somebody seen
	ManDown,
	FallBack,
};
const char* SayKey(Say S);

struct Call
{
	Say What = Say::Moving;
	int Man = 0;
	int Place = -1;
	Vec3 At;
};

// Keeps a side's radio from talking without end: a call now and then, the same one seldom.
class Radio
{
public:
	static constexpr double Gap = 3.0;
	static constexpr double SameGap = 14.0;
	void Step(double Dt) { Now += Dt; }
	bool May(Say S);
	void Reset() { Last.clear(); LastAny = -100.0; }

private:
	double Now = 0.0;
	double LastAny = -100.0;
	std::map<int, double> Last;
};

class Leader
{
public:
	// From cover to cover: the next one this far along the way.
	static constexpr double BoundLeast = 6.0;
	static constexpr double BoundMost = 19.0;
	static constexpr double Aside = 9.0;       // off the way at most
	static constexpr double There = 1.4;       // this near his cover he is in it
	static constexpr double Breath = 0.7;      // seconds in it before the other goes
	static constexpr double Room = 2.4;        // between two men
	// By bounds within this of the place, or this long after the enemy was last known of.
	static constexpr double Careful = 45.0;
	static constexpr double Fresh = 14.0;
	// An open crossing under a known enemy's eye, this long at least, is worth a smoke; so often a side.
	static constexpr double Crossing = 9.0;
	static constexpr double SmokeFresh = 9.0;
	static constexpr double SmokeEvery = 22.0;
	static constexpr double SmokeSpread = 2.0;
	static constexpr double SmokeReach = 24.0;
	static constexpr double Think = 0.25;
	// Seconds a man keeps a post with nobody about before he takes another, and as many more by who he is.
	static constexpr double PostKept = 16.0;
	static constexpr double PostMore = 4.0;

	// A new round, or a new body: what a man was doing is over.
	void Reset();
	void Forget(int Id) { Men.erase(Id); }
	// An enemy seen or heard at `At`.
	void Seen(const Vec3& At);
	bool Knows(double Within) const { return SinceSeen <= Within; }
	const Vec3& Enemy() const { return EnemyAt; }

	// Which pair a man belongs to, by the order of the ids of `All` (0, 0, 1, 1, ...).
	static int PairOf(int Id, const std::vector<Man>& All);

	// One step: `Now` the bots alive, `Goals` by pair (the last one serves the pairs past its end), `Front`
	// where the enemy comes from when nothing is known of him.
	void Step(double Dt, const std::vector<Man>& Now, const std::vector<Goal>& Goals, const Vec3& Front, const IGround& Ground);
	const Order& OrderFor(int Id) const;
	// The calls made since the last time this was asked.
	std::vector<Call> TakeCalls();
	Radio Air;

private:
	struct State
	{
		Order Does;
		Vec3 Goal{1e9, 0.0, 1e9};
		std::vector<Vec3> Way;
		bool bVia = false;       // the way goes by a side street first
		Vec3 Via;
		Spot Cover;
		bool bCover = false;     // Cover is where he stands or goes
		bool bPost = false;      // and it is his post at the place
		Vec3 Left{1e9, 0.0, 1e9};    // the post he had before
		double Since = 0.0;      // seconds in it
		double Going = 0.0;      // seconds on his way to it
		double Late = 8.0;       // and as long as that may take
		int Pair = 0;
		int WayIn = -1;
	};
	void StepMan(const Man& M, State& S, const Man* Mate, State* MateS, const Goal& G, const std::vector<Man>& Now, const Vec3& Threat, bool bCareful,
		const IGround& Ground);
	bool PickCover(const Man& M, State& S, const State* MateS, const Goal& G, const std::vector<Man>& Now, const Vec3& Threat, bool bPass, const IGround& Ground);
	bool PickPost(const Man& M, State& S, const Goal& G, const std::vector<Man>& Now, const Vec3& Threat, const IGround& Ground);
	bool Taken(const Vec3& At, int By) const;
	void Tell(Say What, int Who, int Place, const Vec3& At);

	std::map<int, State> Men;
	std::vector<Call> Calls;
	double Clock = 0.0;
	double SinceSeen = 1e9;
	double SinceSmoke = 1e9;
	double SmokeLeft = 0.0;
	int Smokes = 0;
	Vec3 EnemyAt;
	std::vector<Spot> Near;
};

// The brain's decision with his order carried out in it: only while it has nothing of its own going on
// (on patrol); then where he looks, whether he keeps low and whether he runs are the order's.
void Carry(const Order& O, const Vec3& Me, Ai::Intent& I);

} // namespace Wow::Squad
