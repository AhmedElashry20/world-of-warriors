// World of Warriors: where a bullet strikes the body and what it leaves (PROJECT_NOTES.md section 4: "Unreal
// version: per-limb injuries, bleeding, fractures, limp"), standard C++.
//
// A body hit is in the torso, an arm or a leg (the head is the weapon's headshot already): an arm
// or a leg takes a little less damage. A hard hit (BleedFrom damage or more) opens a wound that
// bleeds: health lost every second until a bandage or a first-aid kit stops it; a small one clots
// slowly by itself. A hard hit in a leg (LimbFrom or more) leaves the leg hurt: the body limps
// (slower) until a kit; in an arm, the aim shakes (a wider cone) until a kit. The state is on the
// character (the server's), so it travels with the body between servers (Wow::LifeSave).
#pragma once

#include "WowCombat.h"
#include "WowRules.h"

namespace Wow::Wounds
{

enum class Zone : int { Torso, Head, Arm, Leg };
const char* ZoneName(Zone Z);

// Where on a body standing or crouched at `Feet` (Stance, facing `Yaw`, leaning `Lean`) the point
// `At` on its surface is: below the hips a leg, out to the side above them an arm, else the torso;
// lying or sliding, the back part of the body is the legs. (`bHead` from the hit test wins.)
Zone ZoneOf(const Vec3& At, const Vec3& Feet, int Stance, double Yaw, double Lean, bool bHead);

// The share of a hit's damage a zone takes (the head: 1, its weapon's multiplier is applied apart).
double DamageFactor(Zone Z, const Balance& B);

// A hit of `Damage` in `Z`: the bleeding it opens, the limb it hurts.
void OnHit(Character& C, Zone Z, double Damage, const Balance& B);

// One step of bleeding: the health it takes now (the caller applies it, so a death is a death) and
// the clotting of a small wound.
double Bleed(Character& C, double Dt, const Balance& B);

// A bandage stops the bleeding; a first-aid kit stops it and mends the limbs.
void Bandage(Character& C);
void Mend(Character& C);

// A fall: landing at `ImpactSpeed` m/s (downward). Nothing up to FallSafeSpeed (about a 3 m drop);
// past it, FallDamagePerMps health for every m/s more; past FallFractureSpeed (about 5 m) a leg is
// broken (hurt until a kit). Returns the damage (the caller applies it).
double Fall(Character& C, double ImpactSpeed, const Balance& B);

// On the body's speed (a leg: a limp) and on the aim's cone (an arm).
double SpeedFactor(const Character& C, const Balance& B);
double AimFactor(const Character& C, const Balance& B);
// On every weapon's kick (an arm).
double KickFactor(const Character& C, const Balance& B);

} // namespace Wow::Wounds
