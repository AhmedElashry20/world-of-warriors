// World of Warriors: training as a round with an end (the test bed's core/match/training_drill.gd),
// standard C++. Nobody attacks while the player warms up; the first steel target shot down starts it: a
// stage of targets that come back up quickly, then the raid, waves of soldiers each bigger than the last
// with a breath between them. Two lives. The end counts it up: points, stars, the best so far.
#pragma once

#include <vector>

namespace Wow
{

class Drill
{
public:
	enum class Phase : int { Free, Steel, Breath, Wave, Done };

	static constexpr double SteelFor = 40.0;
	static constexpr double BreathFor = 6.0;
	static constexpr double DoneFor = 20.0;
	// A new player's first round is a short one, over in two minutes.
	static constexpr double FirstSteelFor = 25.0;
	// A wave not cleared by then is joined by the next one (somebody hiding holds nothing up).
	static constexpr double WaveLimit = 60.0;
	static constexpr int StartLives = 2;
	// A target shot down comes back this soon in the steel stage, and this soon in the quiet before.
	static constexpr double TargetBack = 1.2;
	static constexpr double TargetBackFree = 5.0;
	static constexpr int Target = 10;
	static constexpr double Chain = 2.5;
	static constexpr int ChainMore = 5;
	static constexpr int Soldier = 25;
	static constexpr int HeadMore = 10;
	static constexpr int Cleared = 50;
	static constexpr int LifeLeft = 100;

	Phase CurrentPhase = Phase::Free;
	double Left = 0.0;
	int Wave = 0;
	int Lives = StartLives;
	int Points = 0;
	int Steel = 0;
	int Soldiers = 0;
	int Best = 0;
	bool bRecord = false;
	bool bWon = false;
	bool bFirst = false;

	const std::vector<int>& Waves() const;
	bool IsRaiding() const { return CurrentPhase == Phase::Wave; }
	bool IsLastWave() const { return IsRaiding() && Wave == static_cast<int>(Waves().size()); }
	// A steel target went down by the player's hand.
	void TargetDown();
	// One of the raid fell to the player; the player fell.
	void SoldierDown(bool bHead);
	void PlayerDown();
	// `Standing`: the raid's soldiers alive. Returns how many to send now (mostly none).
	int Tick(double Dt, int Standing);
	// The range quiet again, for another round (the full one, from then on).
	void Again();
	// One for the first wave cleared, two for the last one reached, three for all of them.
	int Stars() const;

private:
	void End(bool bClean);
	double Since = 1e9;
};

} // namespace Wow
