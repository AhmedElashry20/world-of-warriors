// Weapon attachments (WowAttachments): the Godot game's rules, and its numbers in data/export/attachments.json.
#include "../Source/WorldOfWarriors/Rules/WowAttachments.h"
#include "../Source/WorldOfWarriors/Rules/WowJson.h"
#include "harness.h"

#include <string>

using namespace Wow;
namespace A = Wow::Attachments;

TEST(attachments_magazine)
{
	Check(A::Magazine(30, 0) == 30 && A::Magazine(30, A::Extended) == 40, "30 -> 40 extended");
	Check(A::Magazine(15, A::Extended) == 20 && A::Magazine(7, A::Extended) == 10, "15 -> 20, 7 -> 10 (a third, rounded up)");
	Check(A::Magazine(30, A::Grip | A::Suppressor) == 30, "other attachments leave the magazine");
}

TEST(attachments_kick_and_sound)
{
	Near(A::KickUp(0), 1.0, "nothing fitted: the whole kick");
	Near(A::KickUp(A::Compensator), 0.75, "a compensator: 75 % up");
	Near(A::KickUp(A::Compensator | A::Grip), 0.6375, "and a grip: 0.75 x 0.85");
	Near(A::KickSide(A::Grip), 1.0, "a grip leaves the side kick");
	Near(A::KickSide(A::Compensator), 0.75, "a compensator: 75 % to the side");
	Near(A::HeardShare(A::Suppressor), 0.4, "suppressed: heard over 40 % of the reach");
	Near(A::HeardShare(A::Compensator), 1.0, "a compensator is as loud");
}

TEST(attachments_fit)
{
	Check(A::Fit(A::Suppressor, A::Compensator) == A::Compensator, "a muzzle replaces the other muzzle");
	Check(A::Fit(A::Suppressor | A::Grip, A::Extended) == (A::Suppressor | A::Grip | A::Extended), "other slots add");
	Check(std::string(A::Id(A::Grip)) == "vertical_grip" && std::string(A::Id(3)).empty(), "ids, none for a mix");
}

TEST(attachments_match_the_export)
{
	std::string Dir = __FILE__;
	Dir = Dir.substr(0, Dir.find_last_of("/\\") + 1);
	Json::Value E;
	Check(Json::ParseFile(Dir + "../../data/export/attachments.json", E), "data/export/attachments.json reads");
	Check(E["suppressor"]["bit"].Int() == A::Suppressor && E["compensator"]["bit"].Int() == A::Compensator
		&& E["extended_mag"]["bit"].Int() == A::Extended && E["vertical_grip"]["bit"].Int() == A::Grip, "the bits");
	Near(E["suppressor"]["heard_share"].Num(), A::SuppressedReach, "heard share");
	Near(E["compensator"]["kick_up"].Num(), A::CompensatorKick, "compensator kick up");
	Near(E["compensator"]["kick_side"].Num(), A::CompensatorKick, "compensator kick side");
	Near(E["vertical_grip"]["kick_up"].Num(), A::GripKick, "grip kick");
	Near(E["extended_mag"]["extra_share"].Num(), A::ExtendedShare, "extended share");
}
