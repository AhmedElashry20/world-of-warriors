// World of Warriors: Life mode's hunting, standard C++ (the server runs every animal; the clients
// only see them move). A herd animal grazes and wanders near its home, runs from a soldier it
// senses (less far when the soldier crouches or lies down) or a shot it hears, and is hit by the
// same hitscan as soldiers (a body capsule along its spine and a head sphere). A kill leaves a
// carcass to butcher once, for raw meat (cooked at a campfire).
// The kinds of animal are data (Content/Data/Animals.csv, from data/life/animals.json).
#pragma once

#include "WowCombat.h"
#include "WowRules.h"

#include <cstdint>
#include <string>
#include <vector>

namespace Wow::Hunt
{

struct AnimalDef
{
	std::string Id;
	double Health = 60.0;
	double WalkSpeed = 1.2;     // m/s
	double RunSpeed = 11.0;
	double SenseRange = 45.0;   // m, a soldier standing
	double CrouchSense = 0.55;  // share of it for a crouching soldier
	double ProneSense = 0.3;
	double HearShot = 150.0;    // m
	double FleeSeconds = 8.0;   // running after the last scare
	double Roam = 40.0;         // m from home it wanders
	// The body, in metres from the feet (forward is the way it faces).
	double BodyHeight = 0.8;
	double BodyLength = 1.1;
	double BodyRadius = 0.28;
	double HeadForward = 0.7;
	double HeadHeight = 1.1;
	double HeadRadius = 0.13;
	std::string MeatItem = "item.meat_raw";
	int Meat = 3;
	double RespawnSeconds = 600.0;
};

// Playable: an id, health > 0, speeds 0 < walk < run, senses > 0 with 0 < prone <= crouch <= 1, a
// body, a known meat item, 1..20 of it.
bool Valid(const AnimalDef& D);

// How far `D` senses a soldier in `Stance` (Movement::Stand / Crouch / Prone / Slide).
double SenseRange(const AnimalDef& D, int Stance);

// The ray `O` + t `D` (unit) against the animal at `Feet` facing `Yaw` (radians, as soldiers).
Hit HitAnimal(const Vec3& O, const Vec3& D, const Vec3& Feet, double Yaw, const AnimalDef& Def, double MaxDist);

enum class Mood
{
	Graze,
	Walk,
	Flee,
	Dead,
};

struct Threat
{
	Vec3 At;
	int Stance = 0;
};

struct Steer
{
	Vec3 Velocity;  // flat, m/s
	double Yaw = 0.0;
	bool bMoving = false;
};

// One animal: its health and its mind. Deterministic from its seed.
class Animal
{
public:
	Animal(const AnimalDef& InDef, const Vec3& InHome, uint64_t Seed);

	// A step of `Dt` s at `Feet`: the soldiers around it (`Threats`), and whether a shot was heard
	// from `ShotFrom` this step. What it wants to do.
	Steer Step(double Dt, const Vec3& Feet, const std::vector<Threat>& Threats, bool bShotHeard, const Vec3& ShotFrom);
	// Hit at `Feet` for `Damage` from `From`: true when this killed it (it runs from `From` otherwise).
	bool Hurt(double Damage, const Vec3& Feet, const Vec3& From);

	Mood GetMood() const { return State; }
	bool IsAlive() const { return State != Mood::Dead; }
	double Health() const { return Hp; }
	const AnimalDef& Def() const { return D; }

private:
	double Next01();
	void Scare(const Vec3& Feet, const Vec3& From);
	AnimalDef D;
	Vec3 Home;
	uint64_t Rng;
	Mood State = Mood::Graze;
	double Hp;
	double Timer = 0.0;
	double Heading = 0.0;  // yaw it walks or runs along
	double Side = 0.0;     // its swerve while it flees (chosen as the fright starts)
	double Yaw = 0.0;
	Vec3 FleeFrom;
};

// What a kill leaves: butchered once for its meat.
class Carcass
{
public:
	explicit Carcass(const AnimalDef& InDef) : D(InDef) {}
	bool Butchered() const { return bDone; }
	const AnimalDef& Def() const { return D; }
	// Into `C`'s supplies; how many (0: already butchered).
	int Butcher(Character& C);

private:
	AnimalDef D;
	bool bDone = false;
};

// The yaw that faces along flat `V` (0 when it is still).
double YawOf(const Vec3& V);

} // namespace Wow::Hunt
