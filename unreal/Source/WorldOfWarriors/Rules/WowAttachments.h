// World of Warriors: weapon attachments (PUBG's), standard C++ (core/net/attachments.gd, Attachments):
// bits on a held weapon, one of each slot. The muzzle: a Suppressor (the shot heard over 40 % of the
// usual reach, and not marked for the other side) or a Compensator (75 % of the kick, up and to the
// side); the magazine: Extended (a third more rounds, rounded up: 30 -> 40, 15 -> 20); the grip: a
// vertical Grip (85 % of the upward kick). The numbers are also in data/export/attachments.json.
#pragma once

namespace Wow::Attachments
{

constexpr int Suppressor = 1;
constexpr int Compensator = 2;
constexpr int Extended = 4;
constexpr int Grip = 8;
constexpr int Muzzle = Suppressor | Compensator;

constexpr double SuppressedReach = 0.4;
constexpr double CompensatorKick = 0.75;
constexpr double GripKick = 0.85;
constexpr double ExtendedShare = 1.0 / 3.0;

// A magazine of Base rounds with these attachments.
int Magazine(int Base, int Mods);
// The share of the upward kick kept.
double KickUp(int Mods);
// The share of the side kick kept.
double KickSide(int Mods);
// The share of a shot's usual reach it is heard over.
double HeardShare(int Mods);
// Mods with Bit fitted: a muzzle replaces the other muzzle.
int Fit(int Mods, int Bit);
// The attachment's id ("suppressor", "compensator", "extended_mag", "vertical_grip"); "" for none.
const char* Id(int Bit);

} // namespace Wow::Attachments
