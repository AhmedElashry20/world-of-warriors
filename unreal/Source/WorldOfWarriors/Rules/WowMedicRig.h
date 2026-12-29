// Two arms that can be told where their hands should be: the player's own and those of the body
// others see. What is known of them is learned from the bones' names and the pose they rest in, so
// the same dressing of a wound (WowMedic.h) is done by either. Axes: the rules' (metres, Y up); a
// rig's own space has its face toward +Z and its left at +X, as both models are made.
#pragma once

#include "WowMath.h"

#include <array>
#include <string>
#include <vector>

namespace Wow::Medic
{
	inline Vec3 Cross(const Vec3& A, const Vec3& B) { return {A.Y * B.Z - A.Z * B.Y, A.Z * B.X - A.X * B.Z, A.X * B.Y - A.Y * B.X}; }

	// A turn in space (a unit quaternion).
	struct Turn
	{
		double X = 0.0;
		double Y = 0.0;
		double Z = 0.0;
		double W = 1.0;

		static Turn About(const Vec3& Axis, double Radians);
		// The shortest turn that takes one direction to another.
		static Turn Between(const Vec3& From, const Vec3& To);
		// The turn whose Y axis is `Y` and whose Z axis is as near `Z` as can be.
		static Turn Facing(const Vec3& Y, const Vec3& Z);
		Turn operator*(const Turn& O) const;
		Vec3 operator*(const Vec3& V) const;
		Turn Inverse() const { return {-X, -Y, -Z, W}; }
		// Its angle about an axis, -Pi..Pi: what is left of it is a turn of the axis itself.
		double TwistAbout(const Vec3& Axis) const;
		Turn Toward(const Turn& To, double Share) const;
	};

	struct Place
	{
		Vec3 At;
		Turn By;

		Place operator*(const Place& O) const { return {At + By * O.At, By * O.By}; }
		Vec3 operator*(const Vec3& P) const { return At + By * P; }
		Place Inverse() const { return {By.Inverse() * -At, By.Inverse()}; }
	};

	// How far each finger is closed. Each of the four: its three joints' bend from straight, degrees,
	// and how far it leans to the thumb's side; the thumb: where its three bones point, by the thumb's
	// side, along the fingers and out of the palm.
	struct Grip
	{
		std::array<std::array<double, 4>, 4> Fingers;   // little, ring, middle, first
		std::array<Vec3, 3> Thumb;

		Grip Toward(const Grip& To, double Share) const;
	};

	// Where a hand should be: its wrist, the way its fingers point, the way its palm faces; which way
	// its elbow goes when it bends.
	struct Hand
	{
		Vec3 At;
		Vec3 Fingers{0.0, 0.0, -1.0};
		Vec3 Palm{0.0, -1.0, 0.0};
		Vec3 Elbow{0.0, -1.0, 0.0};
		Grip Close{};
	};

	struct RigBone
	{
		std::string Name;
		int Parent = -1;
		Place Rest;       // in the rig's own space
	};

	class Rig
	{
	public:
		static constexpr int Left = 0;
		static constexpr int Right = 1;

		// False: no two arms were found among these bones.
		bool Learn(const std::vector<RigBone>& Bones);
		bool IsReady() const { return bReady; }

		struct Posed
		{
			int Bone = -1;
			Place At;     // in the rig's own space
		};
		struct Arm
		{
			std::vector<Posed> Bones;   // (parents before their children)
			// The forearm as Tools/kit/forearms.py measures it: elbow, wrist along +Y, the back of the
			// hand +X (so a left arm's little finger is on +Z), turned with what turns it halfway to the wrist.
			Place Forearm;
			Place Hand;                 // wrist; fingers along +Y, palm toward +Z
			double ForearmLength = 0.0;
		};
		// The arm with its shoulder at `Shoulder` and its hand as asked (or as near as it reaches).
		Arm Reach(int Side, const Vec3& Shoulder, const Hand& Want) const;

		double ArmLength() const { return Sides[Left].Upper + Sides[Left].Fore; }
		double HandLength() const { return Sides[Left].Palm; }
		double ForearmLength() const { return Sides[Left].Fore; }
		Vec3 RestShoulder(int Side) const { return Sides[static_cast<size_t>(Side)].RestShoulder; }
		// The bone what is put on the forearm hangs from.
		int UpperBone(int Side) const { return Sides[static_cast<size_t>(Side)].UpperBone; }
		int ForearmBone(int Side) const { return Sides[static_cast<size_t>(Side)].TwistBone; }

	private:
		struct Finger
		{
			std::array<int, 3> Bone{-1, -1, -1};
			std::array<Place, 3> Rest;
			std::array<Vec3, 3> Along;   // the way each bone points at rest
		};
		struct Side_
		{
			int UpperBone = -1;
			int ForeBone = -1;
			int TwistBone = -1;          // the one halfway down the forearm (the forearm itself without one)
			int TwistRoot = -1;          // one at the elbow, that turns a little
			int HandBone = -1;
			std::vector<int> Carried;    // what hangs from the hand and is no finger (a palm's bone)
			Place RestUpper, RestFore, RestTwist, RestTwistRoot, RestHand;
			std::vector<Place> RestCarried;
			Vec3 RestShoulder;
			double Upper = 0.0, Fore = 0.0, Palm = 0.0;
			Vec3 UpperDir, ForeDir, Flex;
			Turn HandFrame;              // fingers +Y, palm +Z, at rest
			std::array<Finger, 5> Fingers;   // little, ring, middle, first, thumb
		};
		std::array<Side_, 2> Sides;
		bool bReady = false;
	};
}
