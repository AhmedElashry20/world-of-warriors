// The Living World mode in the game server: who may talk, what of a line is sent, and a mission
// from a conversation played step by step (delivery, escort, hunt, clear, going somewhere, talking
// to someone), one at a time, with its deadline, kept between servers.
#include "../Source/WorldOfWarriors/Rules/WowLifeState.h"
#include "../Source/WorldOfWarriors/Rules/WowLiving.h"
#include "harness.h"

#include <cmath>
#include <string>

using namespace Wow;

namespace
{
const std::string IdA = "living:0f8e2c7a-1b2c-4d5e-8f90-123456789abc";
const std::string IdB = "living:aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee";

Living::Step Deliver(const char* From, const char* To)
{
	Living::Step S;
	S.K = Living::Kind::Delivery;
	S.From = From;
	S.To = To;
	return S;
}

Living::Step Of(Living::Kind K, const char* What, int Count = 0)
{
	Living::Step S;
	S.K = K;
	S.Count = Count;
	switch (K)
	{
	case Living::Kind::Escort:
		S.Escort = What;
		break;
	case Living::Kind::Hunt:
		S.Animal = What;
		break;
	case Living::Kind::Clear:
	case Living::Kind::Goto:
		S.Place = What;
		break;
	case Living::Kind::Talk:
		S.Npc = What;
		break;
	default:
		break;
	}
	return S;
}

Living::Card CardOf(std::vector<Living::Step> Steps)
{
	Living::Card C;
	C.Id = IdA;
	C.Npc = "trader_saeed";
	C.Steps = std::move(Steps);
	C.Money = 165;
	C.Xp = 90.0;
	return C;
}
} // namespace

TEST(living_cards)
{
	Check(Living::Valid(CardOf({Deliver("village", "oasis")})), "a delivery between two places");
	Check(!Living::Valid(CardOf({Deliver("camp", "camp")})), "not from a place to itself");
	Check(!Living::Valid(CardOf({})), "no steps: nothing to play");
	Check(Living::Valid(CardOf({Of(Living::Kind::Talk, "elder_mansour"), Of(Living::Kind::Goto, "oasis"), Of(Living::Kind::Clear, "oasis", 3),
		Deliver("oasis", "village"), Of(Living::Kind::Talk, "trader_saeed")})), "five steps");
	std::vector<Living::Step> Six(6, Of(Living::Kind::Goto, "camp"));
	Check(!Living::Valid(CardOf(Six)), "not six");
	Check(!Living::Valid(CardOf({Of(Living::Kind::Escort, "a"), Of(Living::Kind::Escort, "b")})), "one escort at most");
	Check(!Living::Valid(CardOf({Of(Living::Kind::Goto, "camp"), Of(Living::Kind::Hunt, "gazelle", 0)})), "every step valid");
	Check(!Living::Valid(CardOf({Of(Living::Kind::Talk, "")})), "talk to someone");
	Living::Card C = CardOf({Deliver("village", "oasis")});
	C.Id = "living:not-a-uuid";
	Check(!Living::Valid(C), "only the backend's ids");
	C.Id = "living:0F8E2C7A-1B2C-4D5E-8F90-123456789ABC";
	Check(!Living::Valid(C), "lower-case hex, as the backend writes them");
	C = CardOf({Deliver("village", "oasis")});
	C.Money = -1;
	Check(!Living::Valid(C), "no negative money");
	C.Money = 0;
	C.Xp = std::nan("");
	Check(!Living::Valid(C), "no NaN experience");
	Check(Living::KindOf("talk") == Living::Kind::Talk && Living::KindOf("party") == Living::Kind::None, "kinds by name");
	Check(std::string(Living::KindKey(Living::Kind::Goto)) == "goto", "and back");
}

TEST(living_talk_gate)
{
	const Balance B;
	Check(Living::CanTalk(2.0, 60.0, 10.0, B) == nullptr, "near, calm, not too fast");
	Check(std::string(Living::CanTalk(4.0, 60.0, 10.0, B)) == "living.err_far", "too far");
	Check(std::string(Living::CanTalk(2.0, 3.0, 10.0, B)) == "living.err_fighting", "just fought");
	Check(std::string(Living::CanTalk(2.0, 60.0, 0.5, B)) == "living.err_wait", "too fast");
	Check(Living::CanTalk(std::nan(""), 60.0, 10.0, B) != nullptr, "an unknown distance is not near");
}

TEST(living_clamp_line)
{
	Check(Living::ClampLine("  hello   there \n friend ", 300) == "hello there friend", "spaces folded, trimmed");
	Check(Living::ClampLine("abcdef", 4) == "abcd", "cut to the limit");
	const std::string Ar = "\xd9\x85\xd8\xad\xd8\xaa\xd8\xa7\xd8\xac";  // محتاج
	Check(Living::ClampLine(Ar, 3) == Ar.substr(0, 6), "three letters, six bytes");
	Check(Living::ClampLine("a\xe2\x80\xae" "b\x01" "c", 10) == "abc", "direction override and control characters out");
	Check(Living::ClampLine("a\xff\xc3" "b", 10) == "ab", "malformed bytes dropped");
	Check(Living::ClampLine("ab cd", 3) == "ab", "no trailing space at the cut");
	Check(Living::ClampLine("", 10).empty() && Living::ClampLine("   ", 10).empty(), "nothing said");
}

TEST(living_delivery)
{
	const Balance B;
	Living::Run R;
	Check(R.Accept(CardOf({Deliver("village", "oasis")}), 100.0, B).R == Living::Result::Accepted, "taken");
	Near(R.Deadline(), 100.0 + B.LivingDeliveryHours, "its hours", 1e-9);
	Check(R.Target() == "village", "first to where the parcel waits");
	Living::Card Other = CardOf({Deliver("village", "oasis")});
	Other.Id = IdB;
	Check(R.Accept(Other, 100.0, B).R == Living::Result::Busy, "one at a time");
	Check(R.Arrive("oasis").R == Living::Result::None, "the destination before the parcel: nothing");
	Check(R.Arrive("village").R == Living::Result::Picked && R.HasParcel(), "the parcel taken");
	Check(R.Target() == "oasis", "then to the destination");
	const Living::Outcome O = R.Arrive("oasis");
	Check(O.R == Living::Result::Done && O.Mission == IdA && !R.Active(), "handed over: done (the backend pays)");
}

TEST(living_a_whole_story)
{
	// "Ask Mansour what he saw; go to the oasis; clear the raiders there; bring the spice back to
	// the village; tell Saeed."
	const Balance B;
	Living::Run R;
	const Living::Outcome A = R.Accept(CardOf({Of(Living::Kind::Talk, "elder_mansour"), Of(Living::Kind::Goto, "oasis"),
		Of(Living::Kind::Clear, "oasis", 2), Deliver("oasis", "village"), Of(Living::Kind::Talk, "trader_saeed")}), 0.0, B);
	Check(A.R == Living::Result::Accepted && A.Step == 0 && A.Steps == 5, "five steps, the first now");
	Near(R.Deadline(), B.LivingStepHours * 3 + B.LivingClearHours + B.LivingDeliveryHours, "the steps' hours added up", 1e-9);
	Check(R.Target() == "elder_mansour", "to Mansour");
	Check(R.Talked("trader_saeed").R == Living::Result::None, "not Saeed yet");
	Check(R.Arrive("oasis").R == Living::Result::None, "nor the oasis before asking");
	const Living::Outcome T = R.Talked("elder_mansour");
	Check(T.R == Living::Result::StepDone && T.Step == 1 && R.Target() == "oasis", "asked: now the oasis");
	Check(R.Arrive("oasis").R == Living::Result::StepDone && R.Now().K == Living::Kind::Clear, "there: the raiders");
	Check(R.RaiderDown(5.0, B).R == Living::Result::Progress && R.Got() == 1, "one down");
	Check(R.RaiderDown(5.0, B).R == Living::Result::StepDone && R.Got() == 0, "cleared: the count starts again for the next step");
	Check(R.Target() == "oasis" && R.Arrive("oasis").R == Living::Result::Picked, "the spice taken at the oasis");
	Check(R.Arrive("village").R == Living::Result::StepDone && R.Target() == "trader_saeed", "brought to the village: tell Saeed");
	Check(R.Talked("trader_saeed").R == Living::Result::Done && !R.Active(), "told: done");
}

TEST(living_deadline_and_death)
{
	const Balance B;
	Living::Run R;
	R.Accept(CardOf({Deliver("village", "oasis")}), 100.0, B);
	Check(R.Check(100.0 + B.LivingDeliveryHours - 0.01).R == Living::Result::None, "in time");
	Check(R.Check(100.0 + B.LivingDeliveryHours + 0.01).R == Living::Result::Failed && !R.Active(), "late: failed");
	R.Accept(CardOf({Deliver("village", "oasis")}), 0.0, B);
	Check(R.Lose().R == Living::Result::None && R.Active(), "a death before the parcel loses nothing");
	R.Arrive("village");
	const Living::Outcome O = R.Lose();
	Check(O.R == Living::Result::Failed && O.Key == "living.lost", "with the parcel: lost");
	Check(R.Abandon().R == Living::Result::None, "nothing left to give up");
}

TEST(living_hunt_clear_escort)
{
	const Balance B;
	Living::Run R;
	Check(R.Accept(CardOf({Of(Living::Kind::Hunt, "gazelle", 2)}), 0.0, B).Need == 2, "two to hunt");
	Check(R.Killed("goat").R == Living::Result::None, "the wrong animal");
	const Living::Outcome One = R.Killed("gazelle");
	Check(One.R == Living::Result::Progress && One.Got == 1 && One.Need == 2, "one of two");
	Check(R.Killed("gazelle").R == Living::Result::Done, "both: done");

	R.Accept(CardOf({Of(Living::Kind::Clear, "camp", 2)}), 0.0, B);
	Check(R.RaiderDown(B.LivingClearRadius + 1.0, B).R == Living::Result::None, "a raider elsewhere does not count");
	Check(R.RaiderDown(10.0, B).R == Living::Result::Progress, "one down near it");
	Check(R.Lose().R == Living::Result::None && R.Active() && R.Got() == 1, "a death does not end a clear");
	Check(R.RaiderDown(10.0, B).R == Living::Result::Done, "cleared");

	R.Accept(CardOf({Of(Living::Kind::Escort, "camp_to_oasis")}), 0.0, B);
	Near(R.Deadline(), B.LivingEscortHours, "to be started and brought in within its hours", 1e-9);
	Check(R.Target() == "camp_to_oasis", "its post");
	Check(R.EscortEnded("village_to_camp", true).R == Living::Result::None, "another escort");
	Check(R.EscortEnded("camp_to_oasis", false).R == Living::Result::Failed, "lost: failed");
	R.Accept(CardOf({Of(Living::Kind::Escort, "camp_to_oasis"), Of(Living::Kind::Talk, "elder_mansour")}), 0.0, B);
	Check(R.EscortEnded("camp_to_oasis", true).R == Living::Result::StepDone, "arrived: on to the next step");
	Check(R.Check(B.LivingEscortHours + B.LivingStepHours + 0.1).R == Living::Result::Failed, "never finished: failed");
}

TEST(living_save_restore)
{
	const Balance B;
	Living::Run R;
	R.Accept(CardOf({Of(Living::Kind::Talk, "elder_mansour"), Of(Living::Kind::Hunt, "goat", 3), Deliver("camp", "oasis")}), 50.0, B);
	R.Talked("elder_mansour");
	R.Killed("goat");
	Living::Run Back;
	Back.Restore(R.Save());
	Check(Back.Active() && Back.StepIndex() == 1 && Back.Got() == 1 && Back.Deadline() == R.Deadline() && Back.Now().Animal == "goat",
		"the same mission back, at the same step");
	Living::Run::Saved Bad = R.Save();
	Bad.Mission.Id = "nope";
	Back.Restore(Bad);
	Check(!Back.Active(), "an invalid saved card restores nothing");
	Bad = R.Save();
	Bad.Index = 3;
	Back.Restore(Bad);
	Check(!Back.Active(), "nor a step past the last");
	Bad = R.Save();
	Bad.Count = 99;
	Bad.bPicked = true;
	Back.Restore(Bad);
	Check(Back.Got() == 3 && !Back.HasParcel(), "a count kept in range; no parcel on a hunt");
}

TEST(living_saved_between_servers)
{
	const Balance B;
	LifeSave::State S;
	S.Health = 80.0;
	Living::Run R;
	R.Accept(CardOf({Of(Living::Kind::Talk, "elder_mansour"), Deliver("village", "oasis"), Of(Living::Kind::Goto, "camp")}), 30.0, B);
	R.Talked("elder_mansour");
	R.Arrive("village");
	S.bLiving = true;
	S.Living = R.Save();
	LifeSave::State Back;
	Check(LifeSave::Read(LifeSave::Write(S), Back), "reads back");
	const Living::Card& L = Back.Living.Mission;
	Check(Back.bLiving && L.Id == IdA && L.Steps.size() == 3 && L.Steps[1].To == "oasis" && L.Steps[2].Place == "camp", "every step");
	Check(Back.Living.Index == 1 && Back.Living.bPicked, "at the delivery, its parcel taken");
	Near(Back.Living.Until, R.Deadline(), "its deadline", 1e-9);
	Check(L.Money == 165 && L.Steps[0].K == Living::Kind::Talk && L.Steps[0].Npc == "elder_mansour", "its money and kinds");

	LifeSave::State None = S;
	None.bLiving = false;
	LifeSave::State Out;
	Check(LifeSave::Read(LifeSave::Write(None), Out) && !Out.bLiving, "an older text (no mission) reads as none");
	std::string Text = LifeSave::Write(S);
	const size_t At = Text.find("living_steps=");
	Check(At != std::string::npos, "written");
	std::string Bad = Text;
	Bad.replace(At, 13, "living_steps=talk|x;");
	Check(!LifeSave::Read(Bad, Out), "a damaged step: refused whole");
	Bad = Text;
	Bad.erase(At, Text.find('\n', At) - At + 1);
	Check(!LifeSave::Read(Bad, Out), "a mission without its steps: refused");
	LifeSave::State Odd = S;
	Odd.Living.Mission.Steps[1].To = "village";
	Check(LifeSave::Write(Odd).find("living=") == std::string::npos, "an unplayable card is left out");
}
