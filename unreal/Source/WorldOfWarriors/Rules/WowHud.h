// World of Warriors: the numbers behind the heads-up display (standard C++, no drawing): how wide the
// crosshair opens, the hit mark's life, which side a hit came from, the small map's turning, the
// ammunition and health marks, the order of the score table. Ported from the Godot test bed's
// range_hud.gd, hit_mark.gd, hud_weapon_bar.gd, hud_minimap.gd and match_hud.gd.
#pragma once

#include "WowMath.h"

namespace Wow::Hud
{

// ---- The crosshair ----
// How far off the middle a cone of `SpreadDegrees` (from the axis) reaches on a screen `HalfWidth`
// wide (from the middle to its side) with a `FovDegrees` view across: the crosshair's true gap.
double SpreadToScreen(double SpreadDegrees, double HalfWidth, double FovDegrees);
// How much of the crosshair is seen: whole at the hip, gone well before the sight is up.
double CrosshairSeen(double Ads);

// ---- The hit mark ----
enum class Hit : int { Body, Armour, Head, Kill };
double HitLife(Hit Kind);              // seconds it stays
double HitSize(Hit Kind, double Age);  // 1 at rest: snaps in from outside, a kill's drifts on
double HitAlpha(Hit Kind, double Age);

// ---- Where a hit came from ----
// Degrees clockwise from straight ahead (-180..180) of `From`, seen by one at `Me` facing `Yaw`
// (the rules': 0 faces -Z, positive turns left).
double SideOf(const Vec3& Me, double Yaw, const Vec3& From);
constexpr double HurtShown = 1.4;
double HurtAlpha(double Age);

// ---- The small map ----
// Where `World` (x east, z south, metres) is drawn: right and down from the middle, in units of the
// map's half-side, for one at `Me` with the view's heading `Heading` (degrees clockwise from north)
// up and `Range` metres from the middle to the edge. North up when `bNorth`.
Vec2 OnMap(const Vec2& World, const Vec2& Me, double Heading, double Range, bool bNorth = false);
// A mark past the edge is held at it (`Inset`: how far in, 0..1); true when it was past.
bool HoldAtEdge(Vec2& At, double Inset);

// ---- Ammunition and health ----
enum class Ammo : int { Fine, Low, Empty, None };
// `None`: nothing in the magazine and nothing left to load.
Ammo AmmoState(int InMagazine, int Magazine, int Reserve);
enum class Level : int { Good, Half, Low };
Level HealthLevel(double Share);
// The health just lost stays shown a moment, then runs down to what is left.
struct Trail
{
	double Shown = 100.0;
	double Wait = 0.0;
	void Step(double Now, double Dt);
};

// ---- The score table ----
// Whether the first player stands above the second: the score, the kills, the fewer deaths, the id.
struct Row
{
	int Score = 0;
	int Kills = 0;
	int Deaths = 0;
	int Id = 0;
};
bool Above(const Row& A, const Row& B);

// ---- Grenades ----
constexpr double GrenadeNear = 9.0;   // metres: within the blast's reach, the warning shows
double GrenadeDanger(double Distance);  // 0 none .. 1 at one's feet

}  // namespace Wow::Hud
