// The Living World mode in the game server: who may talk, what of a line is sent, and a mission
// from a conversation played out (delivery, escort, hunt, clear), one at a time, with its deadline.
#include "../Source/WorldOfWarriors/Rules/WowLiving.h"
#include "harness.h"

#include <cmath>
#include <string>

using namespace Wow;

namespace
{
const std::string IdA = "living:0f8e2c7a-1b2c-4d5e-8f90-123456789abc";
const std::string IdB = "living:aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee";

Living::Card Delivery()
{
	Living::Card C;
	C.Id = IdA;
	C.Npc = "trader_saeed";
	C.K = Living::Kind::Delivery;
	C.From = "village";
	C.To = "oasis";
	C.Money = 165;
	C.Xp = 90.0;
	return C;
}
} // namespace

TEST(living_cards)
{
	Check(Living::Valid(Delivery()), "a delivery between two places");
	Living::Card C = Delivery();
	C.To = C.From;
	Check(!Living::Valid(C), "not from a place to itself");
	C = Delivery();
	C.Id = "living:not-a-uuid";
	Check(!Living::Valid(C), "only the backend's ids");
	C = Delivery();
	C.Id = "living:0F8E2C7A-1B2C-4D5E-8F90-123456789ABC";
	Check(!Living::Valid(C), "lower-case hex, as the backend writes them");
	C = Delivery();
	C.Money = -1;
	Check(!Living::Valid(C), "no negative money");
	C = Delivery();
	C.Xp = std::nan("");
	Check(!Living::Valid(C), "no NaN experience");
	C = Delivery();
	C.K = Living::Kind::Hunt;
	C.Animal = "gazelle";
	C.Count = 0;
	Check(!Living::Valid(C), "a hunt of none");
	C.Count = 21;
	Check(!Living::Valid(C), "nor of too many");
	C.Count = 3;
	Check(Living::Valid(C), "three gazelles");
	C.K = Living::Kind::None;
	Check(!Living::Valid(C), "a kind the game runs");
	Check(Living::KindOf("escort") == Living::Kind::Escort && Living::KindOf("party") == Living::Kind::None, "kinds by name");
	Check(std::string(Living::KindKey(Living::Kind::Clear)) == "clear", "and back");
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
	// Arabic: two bytes a letter; never cut inside one.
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
	Check(R.Accept(Delivery(), 100.0, B).R == Living::Result::Accepted, "taken");
	Check(R.Target() == "village", "first to where the parcel waits");
	Living::Card Other = Delivery();
	Other.Id = IdB;
	Check(R.Accept(Other, 100.0, B).R == Living::Result::Busy, "one at a time");
	Check(R.Arrive("oasis").R == Living::Result::None, "the destination before the parcel: nothing");
	Check(R.Arrive("village").R == Living::Result::Picked && R.HasParcel(), "the parcel taken");
	Check(R.Target() == "oasis", "then to the destination");
	const Living::Outcome O = R.Arrive("oasis");
	Check(O.R == Living::Result::Done && O.Mission == IdA && !R.Active(), "handed over: done (the backend pays)");
}

TEST(living_deadline_and_death)
{
	const Balance B;
	Living::Run R;
	R.Accept(Delivery(), 100.0, B);
	Check(R.Check(100.0 + B.LivingDeliveryHours - 0.01).R == Living::Result::None, "in time");
	Check(R.Check(100.0 + B.LivingDeliveryHours + 0.01).R == Living::Result::Failed && !R.Active(), "late: failed");
	R.Accept(Delivery(), 0.0, B);
	Check(R.Lose().R == Living::Result::None && R.Active(), "a death before the parcel loses nothing");
	R.Arrive("village");
	const Living::Outcome O = R.Lose();
	Check(O.R == Living::Result::Failed && O.Key == "living.lost", "with the parcel: lost");
	Check(R.Abandon().R == Living::Result::None, "nothing left to give up");
}

TEST(living_hunt_and_clear)
{
	const Balance B;
	Living::Card H = Delivery();
	H.K = Living::Kind::Hunt;
	H.Animal = "gazelle";
	H.Count = 2;
	Living::Run R;
	Check(R.Accept(H, 0.0, B).Need == 2, "two to hunt");
	Check(R.Killed("goat").R == Living::Result::None, "the wrong animal");
	const Living::Outcome One = R.Killed("gazelle");
	Check(One.R == Living::Result::Progress && One.Got == 1 && One.Need == 2, "one of two");
	Check(R.Killed("gazelle").R == Living::Result::Done, "both: done");
	Check(R.Lose().R == Living::Result::None, "nothing after");

	Living::Card C = Delivery();
	C.K = Living::Kind::Clear;
	C.Place = "camp";
	C.Count = 2;
	R.Accept(C, 0.0, B);
	Check(R.Target() == "camp", "head for the place");
	Check(R.RaiderDown(B.LivingClearRadius + 1.0, B).R == Living::Result::None, "a raider elsewhere does not count");
	Check(R.RaiderDown(10.0, B).R == Living::Result::Progress, "one down near it");
	Check(R.Lose().R == Living::Result::None && R.Active() && R.Got() == 1, "a death does not end a clear");
	Check(R.RaiderDown(10.0, B).R == Living::Result::Done, "cleared");
}

TEST(living_escort)
{
	const Balance B;
	Living::Card E = Delivery();
	E.K = Living::Kind::Escort;
	E.Escort = "camp_to_oasis";
	Living::Run R;
	R.Accept(E, 0.0, B);
	Near(R.Deadline(), B.LivingEscortHours, "to be started and brought in within its hours", 1e-9);
	Check(R.EscortEnded("village_to_camp", true).R == Living::Result::None, "another escort");
	Check(R.EscortEnded("camp_to_oasis", false).R == Living::Result::Failed, "lost: failed");
	R.Accept(E, 0.0, B);
	Check(R.EscortEnded("camp_to_oasis", true).R == Living::Result::Done, "arrived: done");
	R.Accept(E, 0.0, B);
	Check(R.Check(B.LivingEscortHours + 0.1).R == Living::Result::Failed, "never brought in: failed");
}

TEST(living_save_restore)
{
	const Balance B;
	Living::Run R;
	Living::Card H = Delivery();
	H.K = Living::Kind::Hunt;
	H.Animal = "goat";
	H.Count = 3;
	R.Accept(H, 50.0, B);
	R.Killed("goat");
	Living::Run Back;
	Back.Restore(R.Save());
	Check(Back.Active() && Back.Got() == 1 && Back.Deadline() == R.Deadline() && Back.Current().Animal == "goat", "the same mission back");
	Living::Run::Saved Bad = R.Save();
	Bad.Mission.Id = "nope";
	Back.Restore(Bad);
	Check(!Back.Active(), "an invalid saved card restores nothing");
	Bad = R.Save();
	Bad.Count = 99;
	Bad.bPicked = true;
	Back.Restore(Bad);
	Check(Back.Got() == 3 && !Back.HasParcel(), "a count kept in range; no parcel on a hunt");
}

#include "../Source/WorldOfWarriors/Rules/WowLifeState.h"

TEST(living_saved_between_servers)
{
	const Balance B;
	LifeSave::State S;
	S.Health = 80.0;
	Living::Run R;
	R.Accept(Delivery(), 30.0, B);
	R.Arrive("village");
	S.bLiving = true;
	S.Living = R.Save();
	LifeSave::State Back;
	Check(LifeSave::Read(LifeSave::Write(S), Back), "reads back");
	Check(Back.bLiving && Back.Living.Mission.Id == IdA && Back.Living.Mission.To == "oasis" && Back.Living.bPicked, "the delivery, its parcel taken");
	Near(Back.Living.Until, R.Deadline(), "its deadline", 1e-9);
	Check(Back.Living.Mission.Money == 165 && Back.Living.Mission.K == Living::Kind::Delivery, "its money and kind");

	// An older text (no mission) reads as none; a damaged one is refused whole.
	LifeSave::State None = S;
	None.bLiving = false;
	LifeSave::State Out;
	Check(LifeSave::Read(LifeSave::Write(None), Out) && !Out.bLiving, "none");
	std::string Text = LifeSave::Write(S);
	const size_t At = Text.find("living=");
	Check(At != std::string::npos, "written");
	std::string Bad = Text;
	Bad.replace(At, 7, "living=x,");
	Check(!LifeSave::Read(Bad, Out), "damaged: refused");
	// A card that is not playable is not written.
	LifeSave::State Odd = S;
	Odd.Living.Mission.To = Odd.Living.Mission.From;
	Check(LifeSave::Write(Odd).find("living=") == std::string::npos, "an unplayable card is left out");
}
