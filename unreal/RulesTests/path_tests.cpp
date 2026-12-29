// How others are drawn (Rules/WowPath.h): on the way they took, evenly, through lost and late words,
// at the moment the server is told; and the shots judged there (Wow::PoseHistory).
#include "harness.h"

#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "../Source/WorldOfWarriors/Rules/WowPath.h"

#include <vector>

using namespace Wow;

TEST(path_between_places)
{
	Net::Path P;
	Net::Place Out;
	Check(!P.At(1.0, Out), "nothing known, nothing drawn");
	P.Add({1.0, {0.0, 0.0, 0.0}, {380.0, 0.0, 0.0}, 170.0, 0.0});
	P.Add({1.0 + 1.0 / 60.0, {380.0 / 60.0, 0.0, 0.0}, {380.0, 0.0, 0.0}, -170.0, 0.0});
	Check(!P.Add({1.0, {9.0, 0.0, 0.0}, {}, 0.0, 0.0}), "an old word is dropped");
	Check(P.At(1.0 + 0.5 / 60.0, Out), "between two");
	Near(Out.At.X, 380.0 / 120.0, "halfway");
	Near(std::fabs(Out.Yaw), 180.0, "turning the short way round");
	P.At(1.0 + 1.0 / 60.0 + 0.1, Out);
	Near(Out.At.X, 380.0 / 60.0 + 38.0, "no word: on along its way for a moment");
	P.At(3.0, Out);
	Near(Out.At.X, 380.0 / 60.0 + 380.0 * Net::Path::Onward, "and no further");
}

TEST(path_stands_then_runs)
{
	Net::Path P;
	Net::Place Out;
	P.Add({1.0, {0.0, 0.0, 0.0}, {}, 0.0, 0.0});
	P.Add({5.0, {6.0, 0.0, 0.0}, {380.0, 0.0, 0.0}, 0.0, 0.0});
	P.At(4.9, Out);
	Near(Out.At.X, 0.0, "stood still until it ran, not crept for four seconds");
	P.At(5.0, Out);
	Near(Out.At.X, 6.0, "then ran");
	P.Add({5.1, {9000.0, 0.0, 0.0}, {}, 0.0, 0.0});
	P.At(5.05, Out);
	Near(Out.At.X, 9000.0, "put elsewhere: there at once, not flown across");
}

TEST(path_what_is_seen_is_what_is_judged)
{
	// A soldier runs a curve on the server at 60 ticks a second; its places come with 60 ms of delay,
	// 30 ms of jitter and one in twenty lost. What is drawn at the moment told to the server is where
	// the server's log has it.
	Math::Random Rng(3);
	auto Truth = [](double T) { return Vec3{std::sin(T * 1.2) * 300.0, std::cos(T * 0.9) * 320.0, 0.0}; };
	auto Speed = [](double T) { return Vec3{std::cos(T * 1.2) * 360.0, -std::sin(T * 0.9) * 288.0, 0.0}; };
	struct Mail
	{
		double Comes;
		Net::Place P;
	};
	std::vector<Mail> Post;
	PoseHistory Log;
	Net::Path P;
	Net::Behind B;
	double Worst = 0.0;
	double Sum = 0.0;
	int N = 0;
	double Late = 0.0;
	for (int Tick = 1; Tick < 60 * 60; ++Tick)
	{
		const double Now = Tick / 60.0;
		Pose Stood;
		Stood.Feet = Truth(Now);
		Log.Record(Now * 60.0, Stood);
		if (Rng.Unit() >= 0.05)
		{
			Post.push_back({Now + 0.06 + 0.03 * Rng.Unit(), {Now, Truth(Now), Speed(Now), 0.0, 0.0}});
		}
		// The client's reckoning of the server's time runs the middle of the way's delay behind.
		const double Est = Now - 0.075;
		for (std::size_t I = 0; I < Post.size();)
		{
			if (Post[I].Comes > Now)
			{
				++I;
				continue;
			}
			if (!P.IsEmpty())
			{
				B.Heard(P.Newest().T, Est);
			}
			P.Add(Post[I].P);
			Post.erase(Post.begin() + static_cast<long>(I));
		}
		B.Step(1.0 / 60.0);
		Net::Place Seen;
		Pose Judged;
		const double View = Est - B.Get();
		if (Tick > 600 && P.At(View, Seen) && Log.Sample(View * 60.0, Judged))
		{
			const double Off = (Seen.At - Judged.Feet).Length();
			Worst = std::max(Worst, Off);
			Sum += Off;
			++N;
			Late = std::max(Late, B.Get());
		}
	}
	Check(N > 2000, "drawn all along");
	Near(Sum / N, 0.0, "in the middle within half a centimetre of where the server has it", 0.5);
	Check(Worst < 12.0, "and never a hand's breadth off (" + std::to_string(Worst) + " cm)");
	Check(Late < 0.12, "drawn at most " + std::to_string(Late) + " s back");
}

TEST(path_behind_follows_the_line)
{
	Net::Behind Good;
	Net::Behind Rough;
	Math::Random Rng(9);
	for (int I = 0; I < 60 * 60; ++I)
	{
		Good.Heard(0.0, 0.017 + 0.002 * Rng.Unit());
		Rough.Heard(0.0, 0.017 + 0.1 * Rng.Unit());
		Good.Step(1.0 / 60.0);
		Rough.Step(1.0 / 60.0);
	}
	Near(Good.Get(), Net::Behind::Least, "a steady line: as near as it gets", 0.004);
	Check(Rough.Get() > 0.09 && Rough.Get() < 0.14, "a rough one: further back (" + std::to_string(Rough.Get()) + ")");
	for (int I = 0; I < 6000; ++I)
	{
		Good.Heard(0.0, 0.5);
		Good.Step(1.0 / 60.0);
	}
	Near(Good.Get(), Net::Behind::Longest, "never further than the most");
}

TEST(path_uneven_line_even_walk)
{
	// A move every 60th of a second, taken by the server up to 40 ms late, sometimes three at once.
	Math::Random Rng(11);
	Net::Timeline L;
	double Last = 0.0;
	double Worst = 0.0;
	double Raw = 0.0;
	double LastRaw = 0.0;
	double Now = 100.0;
	for (int I = 0; I < 3600; ++I)
	{
		const double Own = 5.0 + I / 60.0;
		Now = std::max(Now, 100.0 + I / 60.0 + 0.04 * Rng.Unit());
		const double T = L.Date(Own, Now);
		if (I > 600)
		{
			Worst = std::max(Worst, std::fabs(T - Last - 1.0 / 60.0));
			Raw = std::max(Raw, std::fabs(Now - LastRaw - 1.0 / 60.0));
		}
		Check(T > Last, "always later");
		Last = T;
		LastRaw = Now;
	}
	Check(Worst < 0.002 && Raw > 0.015, "evenly dated (" + std::to_string(Worst * 1000.0) + " ms off, the line itself " + std::to_string(Raw * 1000.0) + ")");
	const double After = L.Date(2.0, Now + 1.0);
	Check(After > Last && std::fabs(After - (Now + 1.0)) < 0.05, "a new clock is taken as it is");
}
