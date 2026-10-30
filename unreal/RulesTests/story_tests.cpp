// Story missions (the test bed's tests/unit/test_story.gd, against the same data): the missions
// made from data/story read and are sound; the order and what is open; a run through reach, clear,
// hold and extract with the radio lines at their times; a hold pauses away and is lost to an
// overrun; planting; failing; what clients get; bad data reported; every text has a string.
#include "../Source/WorldOfWarriors/Rules/WowStory.h"
#include "harness.h"

#include <cmath>
#include <fstream>
#include <set>
#include <sstream>

using namespace Wow::Story;

namespace
{
std::string Here()
{
	const std::string F = __FILE__;
	const size_t Slash = F.find_last_of("/\\");
	return Slash == std::string::npos ? std::string(".") : F.substr(0, Slash);
}

std::string ReadFile(const std::string& Path)
{
	std::ifstream In(Path, std::ios::binary);
	std::stringstream S;
	S << In.rdbuf();
	return S.str();
}

Mission Load(const std::string& Id)
{
	Mission M;
	std::string Error;
	Check(Parse(ReadFile(Here() + "/../Content/Data/Story/" + Id + ".story"), M, Error), Id + " reads (" + Error + ")");
	return M;
}

std::vector<std::string> Order()
{
	std::vector<std::string> Out;
	std::istringstream In(ReadFile(Here() + "/../Content/Data/Story/order.txt"));
	std::string L;
	while (std::getline(In, L))
	{
		if (!L.empty())
		{
			Out.push_back(L);
		}
	}
	return Out;
}

bool Same(double A, double B)
{
	return std::abs(A - B) < 1e-9;
}
}

TEST(story_data_order_and_open)
{
	const std::vector<std::string> O = Order();
	Check(O == std::vector<std::string>{"m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon"}, "three missions, in order");
	for (const std::string& Id : O)
	{
		const Mission M = Load(Id);
		Check(M.Problems().empty(), Id + ": no problems");
	}
	const Mission M1 = Load("m1_dirah_sunset");
	std::vector<Kind> K;
	for (const Step& S : M1.Steps)
	{
		K.push_back(S.K);
	}
	Check(K == std::vector<Kind>{Kind::Goto, Kind::Clear, Kind::Hold, Kind::Extract} && M1.Map == "riyadh" && !M1.bAlliesFollow,
		"Riyadh: reach, clear, hold, extract; Rashid's men hold the gate");
	const Mission M2 = Load("m2_cairo_dawn");
	Check(M1.Xp == 200.0, "the first mission's experience");
	Check(M2.Map == "cairo" && M2.Time == "morning" && M2.bAlliesFollow && M2.Steps.size() == 5 && M2.Steps[3].K == Kind::Plant, "Cairo at dawn, a charge to set");
	Check(NextId(O, {}) == "m1_dirah_sunset" && NextId(O, {"m1_dirah_sunset"}) == "m2_cairo_dawn" && NextId(O, O) == "m3_jeddah_noon", "the next one");
	Check(OpenIds(O, {}) == std::vector<std::string>{"m1_dirah_sunset"} && OpenIds(O, {"m1_dirah_sunset"}).size() == 2 && OpenIds(O, O) == O, "open ones");
}

TEST(story_every_text_has_a_string)
{
	std::set<std::string> Keys;
	std::istringstream In(ReadFile(Here() + "/../../localization/strings.csv"));
	std::string L;
	while (std::getline(In, L))
	{
		const size_t Comma = L.find(',');
		if (Comma != std::string::npos && Comma + 1 < L.size() && L[Comma + 1] != ',')
		{
			Keys.insert(L.substr(0, Comma));
		}
	}
	for (const std::string& Id : Order())
	{
		const Mission M = Load(Id);
		std::vector<std::string> Need = {M.TitleKey};
		Need.insert(Need.end(), M.Briefing.begin(), M.Briefing.end());
		Need.insert(Need.end(), M.Allies.begin(), M.Allies.end());
		for (const Step& S : M.Steps)
		{
			Need.push_back(S.Objective);
			for (const Line& Ln : S.Lines)
			{
				Need.push_back(Ln.Who);
				Need.push_back(Ln.Say);
			}
		}
		std::string Missing;
		for (const std::string& K : Need)
		{
			if (!Keys.count(K))
			{
				Missing += K + " ";
			}
		}
		Check(Missing.empty(), Id + ": every key in strings.csv (missing: " + Missing + ")");
	}
}

TEST(story_a_run_through_the_steps)
{
	Mission M = Load("m1_dirah_sunset");
	Check(M.GetState() == State::Briefing && !M.Tick(1.0, 0.0, 0).bDone, "the briefing: nothing happens");
	M.Begin();
	TickResult R = M.Tick(1.5, 100.0, 0);
	Check(!R.bDone && R.Lines.size() == 1, "far off: the first radio line");
	R = M.Tick(6.0, 50.0, 0);
	Check(R.Lines.size() == 1, "the second at its time");
	Check(M.Tick(0.1, 3.0, 0).bDone && M.StepIndex() == 1, "at the gate: on to clearing");
	Check(!M.Tick(1.0, 20.0, 3).bDone, "three left: not clear");
	Check(M.Tick(1.0, 20.0, 0).bDone && M.StepIndex() == 2, "none left: on to holding");
	for (int I = 0; I < 30; ++I)
	{
		M.Tick(1.0, 5.0, 2);
	}
	Check(Same(M.HoldLeft(), 30.0), "30 s held, 30 left");
	for (int I = 0; I < 10; ++I)
	{
		M.Tick(1.0, 50.0, 2);
	}
	Check(Same(M.HoldLeft(), 30.0), "away: it pauses");
	for (int I = 0; I < 30; ++I)
	{
		M.Tick(1.0, 5.0, 2);
	}
	Check(M.StepIndex() == 3 && !M.Tick(1.0, 30.0, 0).bDone, "held: on to the car, not there yet");
	Check(M.Tick(1.0, 2.0, 0).bDone && M.GetState() == State::Won, "in the car: won");
}

TEST(story_overrun_plant_fail_clients_bad_data)
{
	Mission M = Load("m1_dirah_sunset");
	M.Begin();
	M.Tick(1.0, 3.0, 0);
	M.Tick(1.0, 20.0, 0);
	for (int I = 0; I < 8; ++I)
	{
		M.Tick(1.0, 40.0, 3);
	}
	Check(M.GetState() == State::Playing && Same(M.Overrun(), 8.0), "8 s away with 3 in it: not lost yet");
	for (int I = 0; I < 5; ++I)
	{
		M.Tick(1.0, 5.0, 3);
	}
	Check(Same(M.Overrun(), 3.0), "back: it recovers");
	for (int I = 0; I < 20; ++I)
	{
		M.Tick(1.0, 40.0, 2);
	}
	Check(M.GetState() == State::Playing, "two alone never take it");
	for (int I = 0; I < 12; ++I)
	{
		M.Tick(1.0, 40.0, 4);
	}
	Check(M.GetState() == State::Failed, "away while four take it: lost");
	Mission Copy = Load("m1_dirah_sunset");
	Copy.SetFromServer(M.GetState(), M.StepIndex(), M.Held(), M.Overrun());
	Check(Copy.GetState() == State::Failed && Copy.Overrun() >= OverrunTime, "a client sees it lost");

	Mission P;
	std::string Error;
	Check(Parse("id=p\ntitle=t\nmap=riyadh\nstep=plant\nat=landmark\nradius=4\nseconds=6\nobjective=o\nstep=extract\nat=extract\nobjective=o\n", P, Error)
			&& P.Problems().empty(),
		"a plant step is sound data");
	P.Begin();
	P.Tick(3.0, 10.0, 0, true);
	Check(Same(P.Held(), 0.0), "out of reach: nothing set");
	P.Tick(3.0, 2.0, 0, false);
	Check(Same(P.Held(), 0.0), "in reach, not holding Use: nothing");
	P.Tick(4.0, 2.0, 0, true);
	P.Tick(1.0, 2.0, 0, false);
	Check(Same(P.Held(), 4.0) && P.StepIndex() == 0, "4 s held, let go: kept");
	Check(P.Tick(2.5, 2.0, 0, true).bDone && P.StepIndex() == 1, "the rest: set");

	Mission F = Load("m1_dirah_sunset");
	F.Begin();
	F.Fail();
	Check(F.GetState() == State::Failed && !F.Tick(1.0, 0.0, 0).bDone, "failed: nothing more");

	Mission Bad;
	Check(Parse("id=x\ntitle=t\nmap=riyadh\nstep=hold\nat=a\nobjective=o\n", Bad, Error) && Bad.Problems().size() >= 2,
		"a hold without seconds and no extract at the end are reported");
	Check(!Parse("step=fly\n", Bad, Error) && !Error.empty(), "an unknown step kind is refused, with the line");
	Check(!Parse("id=x\nstep=goto\nline=who|say\n", Bad, Error), "a radio line needs its time");
	Check(!Parse("nonsense\n", Bad, Error), "a line without '='");
}
