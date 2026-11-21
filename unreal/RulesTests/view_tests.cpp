// The first-person view: each shot punches the view up and it springs back without wobble; aiming
// down sights kicks less; long frames are safe; the ADS zoom follows the weapon's data.
#include "../Source/WorldOfWarriors/Rules/WowView.h"
#include "harness.h"

#include <cmath>
#include <fstream>
#include <sstream>
#include <string>
#include <limits>

using namespace Wow;

TEST(view_kick_punches_and_settles)
{
	const WeaponData Rifle = WeaponData::Rifle();
	View::Kick K;
	K.Shot(Rifle, 0.0, 7);
	double Peak = 0.0;
	double PeakAt = 0.0;
	double Lowest = 0.0;
	for (int I = 1; I <= 60; ++I)  // half a second at 120 Hz
	{
		K.Step(1.0 / 120.0);
		if (K.Angles().X > Peak)
		{
			Peak = K.Angles().X;
			PeakAt = I / 120.0;
		}
		Lowest = std::min(Lowest, K.Angles().X);
	}
	Check(Peak > 0.2 && Peak < 1.0, "a rifle shot punches the view up a fraction of a degree");
	Check(PeakAt < 0.06, "the punch peaks at once (under 60 ms)");
	Check(Lowest > -0.01, "critically damped: it never dips below the aim");
	Check(std::fabs(K.Angles().X) < 0.01 && std::fabs(K.Angles().Z) < 0.01, "back on the aim within half a second");
}

TEST(view_kick_ads_and_weapons)
{
	auto PeakOf = [](const WeaponData& D, double Ads) {
		View::Kick K;
		K.Shot(D, Ads, 3);
		double P = 0.0;
		for (int I = 0; I < 30; ++I)
		{
			K.Step(1.0 / 120.0);
			P = std::max(P, K.Angles().X);
		}
		return P;
	};
	const WeaponData Rifle = WeaponData::Rifle();
	Check(PeakOf(Rifle, 1.0) < PeakOf(Rifle, 0.0), "aiming down sights kicks less");
	Near(PeakOf(Rifle, 1.0) / PeakOf(Rifle, 0.0), Rifle.RecoilAdsFactor, "by the weapon's ADS factor", 1e-9);
	Check(PeakOf(WeaponData::Shotgun(), 0.0) > PeakOf(WeaponData::Pistol(), 0.0), "a shotgun kicks harder than a pistol");
}

TEST(view_kick_safe_and_bounded)
{
	const WeaponData Shotgun = WeaponData::Shotgun();
	View::Kick K;
	for (int I = 0; I < 200; ++I)
	{
		K.Shot(Shotgun, 0.0, static_cast<uint64_t>(I));
	}
	K.Step(1.0 / 60.0);
	const Vec3 A = K.Angles();
	Check(std::fabs(A.X) <= View::Kick::MaxAngle && std::fabs(A.Y) <= View::Kick::MaxAngle && std::fabs(A.Z) <= View::Kick::MaxAngle,
		"never more than the cap, however many shots");
	K.Step(0.25);  // a long frame is split, not exploded
	Check(std::isfinite(K.Angles().X) && std::fabs(K.Angles().X) <= View::Kick::MaxAngle, "a long frame stays sane");
	K.Step(5.0);
	Check(K.Angles().X == 0.0 && K.Angles().Z == 0.0, "after a stall nothing is left");
	K.Step(-1.0);
	K.Step(std::nan(""));
	Check(K.Angles().X == 0.0, "bad frame times are ignored");
	View::Kick A1;
	View::Kick A2;
	A1.Shot(Shotgun, 0.0, 99);
	A2.Shot(Shotgun, 0.0, 99);
	A1.Step(0.01);
	A2.Step(0.01);
	Check(A1.Angles().Z == A2.Angles().Z, "the same seed rolls the same way");
}

TEST(view_fov_and_lean)
{
	const WeaponData Rifle = WeaponData::Rifle();
	const WeaponData Marksman = WeaponData::Marksman();
	Near(View::Fov(90.0, Rifle, 0.0), 90.0, "hip: the base view", 1e-9);
	Near(View::Fov(90.0, Rifle, 1.0), 90.0 * Rifle.AdsFovFactor, "aimed: the weapon's zoom", 1e-9);
	Check(View::Fov(90.0, Marksman, 1.0) < View::Fov(90.0, Rifle, 1.0), "the scope zooms more");
	Near(View::Fov(90.0, Rifle, 3.0), View::Fov(90.0, Rifle, 1.0), "ADS clamped", 1e-9);
	Near(View::LeanRoll(1.0), View::LeanRollMax, "full lean right: full roll", 1e-9);
	Near(View::LeanRoll(-0.5), -View::LeanRollMax * 0.5, "half left: half the other way", 1e-9);
	Near(View::LeanRoll(4.0), View::LeanRollMax, "clamped", 1e-9);
}

TEST(view_hands_sway_bob_breath)
{
	const Balance B;
	// Standing still, rested, at the hip: almost nothing moves.
	{
		View::Hands H;
		View::HandsOut O;
		View::HandsIn In;
		In.Dt = 1.0 / 60.0;
		for (int I = 0; I < 120; ++I)
		{
			O = H.Step(In, B);
		}
		Check(O.Offset.Length() < 1e-9, "still: no bob");
		Check(std::fabs(O.CameraRoll) < 1e-9, "still: no roll");
		Check(O.BreathPitch == 0.0 && O.BreathYaw == 0.0, "at the hip the look carries no breath");
	}
	// A quick turn right: the hands lag to the left, then come back when the turn stops.
	{
		View::Hands H;
		View::HandsIn In;
		In.Dt = 1.0 / 60.0;
		In.LookYaw = -3.0;  // 180 deg/s to the right
		View::HandsOut O;
		for (int I = 0; I < 30; ++I)
		{
			O = H.Step(In, B);
		}
		Check(O.Angles.Y > 1.0, "a turn right leaves the hands turned left");
		Check(O.Angles.Y <= B.ViewSwayMax + 1e-9, "at most the sway's limit");
		In.LookYaw = 0.0;
		for (int I = 0; I < 60; ++I)
		{
			O = H.Step(In, B);
		}
		Check(std::fabs(O.Angles.Y) < 0.05, "the turn over: back in a second");
	}
	// Walking: the hands bob and the camera rolls a little, both within their sizes; less aimed.
	{
		View::Hands Hip;
		View::Hands Aimed;
		View::HandsIn In;
		In.Dt = 1.0 / 60.0;
		In.Speed = 4.0;
		double HipMost = 0.0;
		double AimMost = 0.0;
		double RollMost = 0.0;
		for (int I = 0; I < 240; ++I)
		{
			In.Ads = 0.0;
			const View::HandsOut A = Hip.Step(In, B);
			In.Ads = 1.0;
			const View::HandsOut C = Aimed.Step(In, B);
			if (I > 60)
			{
				HipMost = std::max(HipMost, A.Offset.Length());
				AimMost = std::max(AimMost, C.Offset.Length());
				RollMost = std::max(RollMost, std::fabs(A.CameraRoll));
			}
		}
		Check(HipMost > B.ViewBobM * 0.5 && HipMost < B.ViewBobM * 1.5, "walking: a bob of about ViewBobM");
		Check(AimMost < HipMost * 0.3, "aimed: the bob almost gone");
		Check(RollMost > 0.0 && RollMost <= B.ViewStepRoll + 1e-9, "a small roll with the steps");
	}
	// Aimed: the breath sways the look, more when winded and tired, and faster.
	{
		const auto Sway = [&B](double Stamina, double Fatigue, int& Crossings) {
			View::Hands H;
			View::HandsIn In;
			In.Dt = 1.0 / 60.0;
			In.Ads = 1.0;
			In.StaminaShare = Stamina;
			In.Fatigue = Fatigue;
			double Most = 0.0;
			double Was = 0.0;
			Crossings = 0;
			for (int I = 0; I < 600; ++I)  // ten seconds
			{
				const View::HandsOut O = H.Step(In, B);
				Most = std::max(Most, std::fabs(O.BreathPitch));
				if (I > 0 && (O.BreathPitch > 0.0) != (Was > 0.0))
				{
					++Crossings;
				}
				Was = O.BreathPitch;
			}
			return Most;
		};
		int Calm = 0;
		int Winded = 0;
		const double Rested = Sway(1.0, 0.0, Calm);
		const double Spent = Sway(0.0, 100.0, Winded);
		Near(Rested, B.ViewBreathDeg, "rested: a sway of ViewBreathDeg", B.ViewBreathDeg * 0.05);
		Near(Spent, B.ViewBreathTiredDeg, "winded: ViewBreathTiredDeg", B.ViewBreathTiredDeg * 0.05);
		Check(Winded > Calm * 2, "winded: the breath comes faster");
	}
	// A sidestep right leans the camera into it: right side down (positive, as LeanRoll); left, the other way.
	{
		View::Hands Right;
		View::Hands Left;
		View::HandsIn In;
		In.Dt = 1.0 / 60.0;
		In.Speed = 4.0;
		View::HandsOut R;
		View::HandsOut L;
		double RightSum = 0.0;
		double LeftSum = 0.0;
		for (int I = 0; I < 240; ++I)
		{
			In.Strafe = 1.0;
			R = Right.Step(In, B);
			In.Strafe = -1.0;
			L = Left.Step(In, B);
			if (I >= 120)
			{
				RightSum += R.CameraRoll;
				LeftSum += L.CameraRoll;
			}
		}
		Check(RightSum / 120.0 > B.ViewStrafeRoll * 0.8, "stepping right: rolled right side down on average");
		Check(LeftSum / 120.0 < -B.ViewStrafeRoll * 0.8, "stepping left: the other way");
	}
	// The sprint lowers the weapon; a stall or nonsense is safe.
	{
		View::Hands H;
		View::HandsIn In;
		In.Dt = 1.0 / 60.0;
		In.Speed = 6.0;
		In.bSprinting = true;
		View::HandsOut O;
		for (int I = 0; I < 60; ++I)
		{
			O = H.Step(In, B);
		}
		Check(O.Angles.Y > B.ViewSprintTilt * 0.9, "sprinting: the weapon turned in");
		In.Dt = 5.0;
		O = H.Step(In, B);
		Check(O.Offset.Length() == 0.0 && O.Angles.Length() == 0.0, "a stall: from rest");
		In.Dt = 1.0 / 60.0;
		In.Speed = std::nan("");
		In.LookYaw = std::numeric_limits<double>::infinity();
		O = H.Step(In, B);
		Check(std::isfinite(O.Offset.Length()) && std::isfinite(O.Angles.Length()) && std::isfinite(O.CameraRoll), "nonsense in, sane out");
	}
}

TEST(night_vision)
{
	const Balance B;
	Character C = NewCharacter(DefaultAttributes(B), B);
	Check(!NightVision::Owns(C), "a new character has no goggles");
	const double Before = Vitals::LoadKg(C);
	Needs::AddItem(C, NightVision::Item, 1);
	Check(NightVision::Owns(C), "bought: owned");
	Near(Vitals::LoadKg(C) - Before, 0.6, "and carried: 0.6 kg", 1e-9);
	C.Supplies[NightVision::Item] = 0;
	Check(!NightVision::Owns(C), "none left: not owned");

	const NightVision::Look Moon = NightVision::For(B.SunNightLight, B);
	Near(Moon.ExposureStops, std::log2(B.NvgTargetLight / B.SunNightLight), "under the moon: lifted to the light it aims at (x10)", 1e-9);
	Check(Moon.Grain > 0.5 && Moon.Grain <= B.NvgGrainMax, "and grainy");
	Check(Moon.Wash == 0.0, "no wash at night");
	const NightVision::Look Dusk = NightVision::For(0.1, B);
	Near(Dusk.ExposureStops, 2.0, "a tenth of daylight: two stops (x4)", 1e-9);
	Check(Dusk.Grain > 0.0 && Dusk.Grain < Moon.Grain, "less grain than at night");
	const NightVision::Look Noon = NightVision::For(1.0, B);
	Near(Noon.ExposureStops, 0.0, "daylight: no gain", 1e-9);
	Near(Noon.Grain, 0.0, "no grain", 1e-9);
	Near(Noon.Wash, 1.0, "washed out in full day", 1e-9);
	const NightVision::Look Odd = NightVision::For(std::nan(""), B);
	Check(std::isfinite(Odd.ExposureStops) && std::isfinite(Odd.Grain) && std::isfinite(Odd.Wash), "no number: sane");
	Near(NightVision::For(0.0, B).ExposureStops, std::log2(B.NvgGainMax), "pitch dark: held to the most gain", 1e-9);
}

TEST(view_hold_breath)
{
	// Aimed, the sprint key held standing still holds the breath: steadier for
	// ViewBreathHoldSeconds, then a gasp (wider), then the key must be let go (as the test bed's
	// ScopeBreath).
	const Balance B;
	auto Most = [&](View::Hands& H, View::HandsIn In, double Seconds, int* LastState) {
		double M = 0.0;
		const int N = static_cast<int>(Seconds * 60.0);
		for (int I = 0; I < N; ++I)
		{
			const View::HandsOut O = H.Step(In, B);
			if (I > N / 2)
				M = std::max(M, std::hypot(O.BreathPitch, O.BreathYaw));
			if (LastState)
				*LastState = O.BreathState;
		}
		return M;
	};
	View::HandsIn In;
	In.Dt = 1.0 / 60.0;
	In.Ads = 1.0;
	View::Hands Rested;
	const double Free = Most(Rested, In, 12.0, nullptr);
	Check(Free > 0.0, "aimed: the breath sways the look");
	View::Hands H;
	Most(H, In, 6.0, nullptr);
	In.bHoldBreath = true;
	int State = -1;
	const double Held = Most(H, In, 3.0, &State);
	Check(State == 1, "held: the state says so");
	Check(Held < Free * 0.5, "held: steadier");
	Most(H, In, 1.2, &State);
	Check(State == 2, "past the breath's seconds: a gasp");
	const double Gasping = Most(H, In, 1.0, &State);
	Check(Gasping > Free * 0.9, "gasping: wider again");
	Most(H, In, 2.0, &State);
	Check(State == 0, "after the gasp, the key still held: not held again until let go");
	In.bHoldBreath = false;
	Most(H, In, 4.0, &State);
	In.bHoldBreath = true;
	Most(H, In, 0.5, &State);
	Check(State == 1, "let go and pressed again: held");
	View::Hands Hip;
	View::HandsIn HipIn;
	HipIn.Dt = 1.0 / 60.0;
	HipIn.bHoldBreath = true;
	int HipState = -1;
	Most(Hip, HipIn, 2.0, &HipState);
	Check(HipState == 0, "at the hip the key holds nothing");
}


// The reload's steps against the Godot game's own (data/reload_poses.tsv, tools/reload_fixture.gd).
TEST(view_reload_poses_match_the_godot_game)
{
	std::ifstream F(std::string(__FILE__).substr(0, std::string(__FILE__).find_last_of('/') + 1) + "data/reload_poses.tsv");
	Check(F.good(), "the reload fixture is there");
	std::string Line;
	int Rows = 0;
	int Bad = 0;
	while (std::getline(F, Line))
	{
		if (Line.empty() || Line[0] == '#')
		{
			continue;
		}
		std::istringstream S(Line);
		int Empty = 0, Shown = 0, With = 0, Sounds = 0;
		double T = 0, Tilt = 0, Fore = 0, Mag = 0, Pouch = 0, Handle = 0, Drop = 0, Pull = 0, Tuck = 0;
		S >> Empty >> T >> Tilt >> Fore >> Mag >> Pouch >> Handle >> Drop >> Shown >> With >> Pull >> Sounds >> Tuck;
		const Reload::Pose P = Reload::PoseAt(T, Empty == 1);
		const bool bSame = std::fabs(P.Tilt - Tilt) < 1e-4 && std::fabs(P.HandFore - Fore) < 1e-4 && std::fabs(P.HandMag - Mag) < 1e-4
			&& std::fabs(P.HandPouch - Pouch) < 1e-4 && std::fabs(P.HandHandle - Handle) < 1e-4 && std::fabs(P.MagDrop - Drop) < 1e-4
			&& P.bMagShown == (Shown == 1) && P.bMagWithHand == (With == 1) && std::fabs(P.Handle - Pull) < 1e-4
			&& Reload::SoundsBetween(T - 0.025, T, Empty == 1) == Sounds
			&& std::fabs(Jump::TuckAt(T * 14.0 - 7.0) - Tuck) < 1e-4;
		Bad += bSame ? 0 : 1;
		++Rows;
	}
	Check(Rows == 82, "82 moments of the two reloads read");
	Check(Bad == 0, "every pose, sound and jump tuck as the Godot game's");
}

TEST(view_reload_tells_its_story)
{
	Check(Reload::PoseAt(-1.0, false).HandFore == 1.0 && Reload::PoseAt(-1.0, false).Tilt == 0.0, "no reload: the hand on the handguard, no cant");
	Check(Reload::At(0.5, false).Which == Reload::Phase::Fetch && Reload::At(0.75, true).Which == Reload::Phase::Pull, "half way a tactical reload fetches; an empty one pulls the handle near its end");
	Check(Reload::PoseAt(0.2, true).MagDrop > Reload::MagDown, "an empty reload lets the spent magazine fall away");
	Check(Reload::SoundsBetween(0.0, 1.0, true) == 7 && Reload::SoundsBetween(0.0, 1.0, false) == 3, "an empty reload sounds the bolt too");
	Check(Jump::TuckAt(0.0) == Jump::Tuck && Jump::TuckAt(6.0) < Jump::Tuck * 0.3, "knees up over the top of a jump, legs long at speed");
}

TEST(view_crouch_walk_keeps_the_head_over_the_pack)
{
	Check(Crouch::WalkUprightAt(1.0, 0.0, 0.0) == 0.0, "crouched still: only the still crouch's straightening");
	Check(std::fabs(Crouch::WalkUprightAt(1.0, 1.4, 0.0) - Crouch::WalkUpright) < 1e-9, "walking crouched: the back straightened");
	Check(Crouch::WalkUprightAt(0.0, 3.0, 0.0) == 0.0 && Crouch::WalkUprightAt(1.0, 5.0, 1.0) == 0.0, "upright or sliding: nothing");
	Check(std::fabs(Crouch::WalkUprightAt(1.0, 0.375, 0.0) - Crouch::WalkUpright * 0.5) < 1e-9, "half way to a walk: half of it (smoothstep)");
	Check(Crouch::Upright + Crouch::WalkUpright < 1.0, "within what a back bends back");
	Check(Crouch::TppLiftAt(0.0) == 0.0 && std::fabs(Crouch::TppLiftAt(2.0) - Crouch::TppLift) < 1e-9, "the camera lifted only crouched, never past a full crouch");
}
