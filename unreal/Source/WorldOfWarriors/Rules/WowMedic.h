// How a wound is dressed, hand by hand: the weapon goes down, the bandage goes round the forearm turn
// by turn, the injector is uncapped and pressed in, the tablets are shaken out and swallowed, the
// weapon comes up. How long each takes and what it does is the rules' (WowCombat: Loadout::UseTime,
// StepHeal); this only says where the hands and the things are at any moment of it, for the player's
// own arms and for the body others see (WowMedicRig.h). Drawing: nothing here decides anything.
#pragma once

#include "WowMedicRig.h"

#include <array>
#include <string>
#include <vector>

namespace Wow::Medic
{
	enum class Act
	{
		None,
		Bandage,
		Kit,
		Syringe,
		Pills,
		Revive,   // a mate who is down
		Take,     // something off the ground
	};
	// By the rules' word for it ("bandage", "kit", "syringe", "pills"); None for any other.
	Act ActOf(const std::string& Kind);
	// How long it takes: the rules' own times (a taken thing: what the hand needs).
	double TimeOf(Act A);

	// Who does it and from where. The moves are written before the eye (x right, y up, -z ahead); `Eye`
	// is where that is in the rig's own space and `Size` what a metre of it is there.
	struct Stage
	{
		const Rig* Body = nullptr;
		Place Eye;
		double Size = 1.0;
		std::array<Vec3, 2> Shoulder;   // left, right: in the rig's own space
		double Reach = 0.66;            // how far before the eye both hands are laid on a mate's wound
		double Thick = 0.048;           // the forearm's radius at the wound, with its sleeve
		Vec3 Thing{0.0, -0.9, -0.5};    // before the eye: what is reached for (a mate's wound, a thing to take)
		double Hurt = 0.0;              // 0..1: how much the hands shake
	};
	// A stage for the player's own arms.
	Stage OwnArms(const Rig& Body);
	// The same, bent over a mate: the shoulders come forward with the back, so that the sleeves are not right before the eye.
	Stage OwnArmsOver(const Rig& Body);
	// One for a body in a pose: its shoulders now, facing +Z.
	Stage Seen(const Rig& Body, const Vec3& LeftShoulder, const Vec3& RightShoulder);

	struct Thing
	{
		bool bSeen = false;
		Place At;         // in the rig's own space
		double Size = 1.0;
	};
	struct Scene
	{
		std::array<Rig::Arm, 2> Arms;
		// How far each arm is this work's and not its own pose's (for a body others see).
		std::array<double, 2> Held{0.0, 0.0};
		double WeaponDown = 0.0;      // 0 in the hands .. 1 out of the way
		Thing Roll, Pouch, Injector, Cap, Bottle, Lid;
		std::array<Thing, 2> Pill;
		// The bandage from the roll to the arm: from `Strip.At`, along its +Y for `StripLength`, its width along Z.
		Thing Strip;
		double StripLength = 0.0;
		double Wrapped = 0.0;         // how much of the bandage is on the arm, 0..1
		bool bPad = false;            // the dressing under it
		bool bStrap = false;          // the tourniquet: how far it is from its place on the arm yet, its rod turned
		Vec3 StrapOff;
		double RodTurn = 0.0;
		double Flap = 0.0;            // the pouch's flap, opened by this many radians
		double Pushed = 0.0;          // how far the injector is emptied, 0..1
		double Stain = 0.0;           // the wound's blood on the sleeve, 0..1
		Vec3 Nod;                     // what the head does with it: pitch, yaw, roll, degrees
	};
	// The moment `T` seconds into it, of the `Whole` it takes.
	Scene Perform(Act A, double T, double Whole, const Stage& On);

	// What is heard, and when (seconds of the act's own time).
	struct Cue
	{
		double At;
		const char* Sound;
	};
	const std::vector<Cue>& Cues(Act A);

	// Where the bandage goes round (as Tools/kit/kit.cpp draws it): the place along the forearm (of its
	// length) and round it (radians from the back of the hand to the little finger's side), `U` of the way on.
	struct Wrap
	{
		static constexpr double Turns = 4.0;
		static constexpr double Start = -0.6;
		static constexpr double From = 0.80;
		static constexpr double To = 0.50;
		static double Round(double U) { return Math::Tau * (Turns * U + Start); }
		static double Along(double U);
	};
	// The wound is here on the forearm (of its length), and the tourniquet here above it.
	constexpr double WoundAlong = 0.65;
	constexpr double StrapAlong = 0.30;
}
