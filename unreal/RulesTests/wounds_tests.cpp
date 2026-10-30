// Wounds: where a bullet strikes, the bleeding and the hurt limbs, what a bandage and a kit do.
#include "../Source/WorldOfWarriors/Rules/WowLifeState.h"
#include "../Source/WorldOfWarriors/Rules/WowWounds.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Wounds;

TEST(wounds_zones)
{
	const Vec3 Feet{0.0, 0.0, 0.0};
	// Facing yaw 0 (-Z ahead, +X right).
	Check(ZoneOf({0.0, 1.66, 0.0}, Feet, Movement::Stand, 0.0, 0.0, true) == Zone::Head, "the hit test's head wins");
	Check(ZoneOf({0.0, 1.1, -0.27}, Feet, Movement::Stand, 0.0, 0.0, false) == Zone::Torso, "the chest");
	Check(ZoneOf({0.0, 0.5, -0.27}, Feet, Movement::Stand, 0.0, 0.0, false) == Zone::Leg, "a thigh");
	Check(ZoneOf({0.26, 1.1, 0.0}, Feet, Movement::Stand, 0.0, 0.0, false) == Zone::Arm, "out to the side: an arm");
	Check(ZoneOf({0.0, 1.1, 0.26}, Feet, Movement::Stand, Math::Pi / 2.0, 0.0, false) == Zone::Arm, "turned: the side is another way");
	Check(ZoneOf({0.2, 1.1, -0.18}, Feet, Movement::Stand, 0.0, 0.0, false) == Zone::Torso, "a flank shot meeting the chest's front corner: torso");
	Check(ZoneOf({0.0, 0.6, -0.27}, Feet, Movement::Crouch, 0.0, 0.0, false) == Zone::Torso, "crouched: the hips are lower");
	Check(ZoneOf({0.0, 0.2, 0.7}, Feet, Movement::Prone, 0.0, 0.0, false) == Zone::Leg, "lying: the legs behind");
	Check(ZoneOf({0.0, 0.2, -0.3}, Feet, Movement::Prone, 0.0, 0.0, false) == Zone::Torso, "lying: the body ahead");
	Check(ZoneOf({0.0, 0.2, -0.6}, Feet, Movement::Slide, 0.0, 0.0, false) == Zone::Leg, "sliding: feet first");
	Check(ZoneOf({std::nan(""), 1.0, 0.0}, Feet, Movement::Stand, 0.0, 0.0, false) == Zone::Torso, "no point: the torso");
	Check(std::string(ZoneName(Zone::Leg)) == "leg", "names");
}

TEST(wounds_bleeding_and_limbs)
{
	const Balance B;
	Near(DamageFactor(Zone::Torso, B), 1.0, "the torso takes it all");
	Check(DamageFactor(Zone::Arm, B) < 1.0 && DamageFactor(Zone::Leg, B) < 1.0, "a limb a little less");
	Character C = NewCharacter(DefaultAttributes(B), B);
	OnHit(C, Zone::Torso, 5.0, B);
	Near(C.BleedRate, 0.0, "a graze does not bleed");
	OnHit(C, Zone::Torso, 25.0, B);
	Near(C.BleedRate, B.BleedTorso, "a hard hit bleeds");
	Check(!C.bLegWound && !C.bArmWound, "no limb hurt by a chest hit");
	const double Speed = Vitals::SpeedFactor(C, B);
	OnHit(C, Zone::Leg, 20.0, B);
	Check(C.bLegWound, "a leg hit hard: the leg is hurt");
	Near(Vitals::SpeedFactor(C, B), Speed * B.WoundLegSpeed, "a limp");
	Near(C.BleedRate, B.BleedTorso + B.BleedLimb, "both wounds bleed");
	OnHit(C, Zone::Arm, 16.0, B);
	Check(C.bArmWound && AimFactor(C, B) > 1.0, "an arm hurt: the aim shakes");
	for (int I = 0; I < 20; ++I)
	{
		OnHit(C, Zone::Torso, 40.0, B);
	}
	Near(C.BleedRate, B.BleedMax, "bleeding held to its most");
	Near(Bleed(C, 2.0, B), B.BleedMax * 2.0, "two seconds' loss");
	Near(C.BleedRate, B.BleedMax, "a bad wound does not close by itself");
	Bandage(C);
	Near(C.BleedRate, 0.0, "a bandage stops it");
	Check(C.bLegWound && C.bArmWound, "but mends nothing");
	Mend(C);
	Check(!C.bLegWound && !C.bArmWound && C.BleedRate == 0.0, "a kit mends the limbs");
	Character Small = NewCharacter(DefaultAttributes(B), B);
	OnHit(Small, Zone::Arm, 12.0, B);
	double Lost = 0.0;
	for (int I = 0; I < 200; ++I)
	{
		Lost += Bleed(Small, 1.0, B);
	}
	Near(Small.BleedRate, 0.0, "a small wound clots in time");
	Check(Lost > 5.0 && Lost < 20.0, "after a few points of health");
	Small.BleedRate = std::nan("");
	Near(Bleed(Small, 1.0, B), 0.0, "no number: no bleeding");
	OnHit(Small, Zone::Torso, std::nan(""), B);
	Near(Small.BleedRate, 0.0, "nor from no damage");
	OnHit(Small, Zone::Head, 80.0, B);
	Near(Small.BleedRate, 0.0, "the head's hit is its weapon's (no bleed counted)");
}

TEST(wounds_heal_choice_and_save)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	L.HpNow = 100.0;
	L.Kits = 1;
	Check(L.HealChoice().empty(), "whole: nothing to use");
	L.bBleeding = true;
	Check(L.HealChoice() == "bandage", "bleeding at full health: a bandage");
	L.bBleeding = false;
	L.bLimbHurt = true;
	Check(L.HealChoice() == "kit", "a hurt limb: the kit");
	LifeSave::State S;
	S.BleedRate = 0.43;
	S.bLegWound = true;
	LifeSave::State Back;
	Check(LifeSave::Read(LifeSave::Write(S), Back) && Back.BleedRate == 0.43 && Back.bLegWound && !Back.bArmWound, "wounds go between servers");
	std::string Old = LifeSave::Write(LifeSave::State());
	const size_t Cut = Old.find("bleed=");
	Old.erase(Cut, Old.find("\n", Old.find("arm=")) + 1 - Cut);
	LifeSave::State FromOld;
	FromOld.BleedRate = 9.0;
	Check(LifeSave::Read(Old, FromOld) && FromOld.BleedRate == 0.0 && !FromOld.bLegWound, "a text from before wounds reads as none");
	std::string Bad = LifeSave::Write(S);
	Bad.replace(Bad.find("leg=1"), 5, "leg=7");
	LifeSave::State Refused;
	Check(!LifeSave::Read(Bad, Refused), "a damaged wound is refused");
}

TEST(wounds_no_natural_healing_while_bleeding)
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	C.Health = 60.0;
	C.BleedRate = 0.25;
	Needs::TickHealth(C, 10.0, B);
	Near(C.Health, 60.0, "bleeding: no natural healing");
	Bandage(C);
	Needs::TickHealth(C, 10.0, B);
	Check(C.Health > 60.0, "bound: it heals again");
}

TEST(wounds_falls)
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	const auto From = [](double Metres) { return std::sqrt(2.0 * 9.8 * Metres); };
	Near(Fall(C, From(1.0), B), 0.0, "a step down: nothing");
	Near(Fall(C, From(3.0), B), 0.0, "three metres: still nothing");
	const double Four = Fall(C, From(4.0), B);
	Check(Four > 5.0 && Four < 15.0 && !C.bLegWound, "four metres: a jolt, the legs hold");
	const double Six = Fall(C, From(6.0), B);
	Check(Six > 25.0 && C.bLegWound, "six metres: hurt, and a broken leg");
	Check(Fall(C, From(15.0), B) > 100.0, "fifteen: deadly");
	Near(Fall(C, std::nan(""), B), 0.0, "no number: no fall");
}
