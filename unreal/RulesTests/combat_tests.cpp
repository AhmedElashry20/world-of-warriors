// Combat and movement: the Godot test bed's tests/unit/test_weapon.gd and test_net.gd, ported.
// (The random numbers differ from Godot's: these tests check the rules, not Godot's generator.)
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "harness.h"

#include <algorithm>
#include <limits>

using namespace Wow;

namespace
{
constexpr double Dt = 1.0 / 60.0;

Input In(uint32_t Buttons, uint32_t Seq = 1)
{
	Input F;
	F.Seq = Seq;
	F.Buttons = Buttons;
	return F;
}

int Hold(WeaponSim& W, uint32_t Buttons, double Seconds, double Speed = 0.0)
{
	int Shots = 0;
	const int N = static_cast<int>(std::lround(Seconds / Dt));
	for (int I = 0; I < N; ++I)
	{
		Shots += static_cast<int>(W.Step(In(Buttons, static_cast<uint32_t>(I)), Dt, Speed, true, false, 4.6, 7).Shots.size());
	}
	return Shots;
}

int StepLoadout(Loadout& L, uint32_t Buttons, double Seconds)
{
	int Shots = 0;
	const int N = static_cast<int>(std::lround(Seconds / Dt));
	for (int I = 0; I < N; ++I)
	{
		Shots += static_cast<int>(L.Step(In(Buttons, static_cast<uint32_t>(I)), Dt, 0.0, true, false, 4.6, 7).Shots.size());
	}
	return Shots;
}

// Flat ground at y = 0.
struct Ground : IRayWorld
{
	RayHit Ray(const Vec3& From, const Vec3& To) const override
	{
		if (To.Y >= 0.0)
		{
			return {};
		}
		const double T = From.Y / std::max(From.Y - To.Y, 0.0001);
		return {true, From.Lerp(To, T), {0.0, 1.0, 0.0}};
	}
};
}

// ---- test_net.gd --------------------------------------------------------------------------

TEST(input_sanitize)
{
	Input F;
	F.Seq = 7;
	F.Move = {1000.0, -1000.0};
	F.Yaw = 50.0;
	F.Pitch = 9.0;
	F.Buttons = 0xFFFFFFu;
	Check(F.Sanitize(), "a finite frame is accepted");
	Near(F.Move.Length(), 1.0, "move clamped to unit length");
	Check(F.Yaw >= -Math::Pi && F.Yaw <= Math::Pi, "yaw wrapped");
	Near(F.Pitch, Input::PitchLimit, "pitch clamped");
	Check(F.Buttons == Input::AllButtons, "unknown button bits dropped");
	Input Bad;
	Bad.Move.X = std::numeric_limits<double>::quiet_NaN();
	Check(!Bad.Sanitize(), "NaN rejected");
	Input Inf;
	Inf.ViewTick = std::numeric_limits<double>::infinity();
	Check(!Inf.Sanitize(), "infinite view tick rejected");
}

TEST(wish_speeds_follow_balance)
{
	Balance B;
	auto Frame = [](Vec2 Move, uint32_t Buttons) {
		Input F;
		F.Move = Move;
		F.Buttons = Buttons;
		return F;
	};
	const Vec2 Fwd{0, -1};
	Near(Movement::WishSpeed(Frame(Fwd, 0), B), B.RunSpeed, "run");
	Near(Movement::WishSpeed(Frame(Fwd, Input::Sprint), B), B.SprintSpeed, "sprint forward");
	Near(Movement::WishSpeed(Frame({1, 0}, Input::Sprint), B), B.RunSpeed, "no sprint sideways");
	Near(Movement::WishSpeed(Frame(Fwd, Input::Crouch | Input::Sprint), B), B.CrouchSpeed, "crouch wins");
	Near(Movement::WishSpeed(Frame(Fwd, Input::Walk), B), B.WalkSpeed, "walk");
	Near(Movement::WishSpeed(Frame(Fwd, Input::Sprint | Input::Fire), B), B.RunSpeed, "firing stops sprint");
	Near(Movement::WishSpeed(Frame(Fwd, Input::Aim), B, 0.7), B.RunSpeed * 0.7, "aiming slows");
}

TEST(velocity_converges_and_jumps)
{
	Balance B;
	Input F;
	F.Move = {0, -1};
	Vec3 V;
	for (int I = 0; I < 120; ++I)
	{
		V = Movement::StepVelocity(V, F, true, Dt, B, 9.8);
	}
	Near(std::hypot(V.X, V.Z), B.RunSpeed, "reaches run speed in 2 s", 0.01);
	Check(V.Z < 0.0, "yaw 0 forward is -Z");
	const Vec3 J = Movement::StepVelocity(V, In(Input::Jump), true, Dt, B, 9.8);
	Near(J.Y, B.JumpVelocity, "jump from the floor");
	const Vec3 Air = Movement::StepVelocity({0, 1, 0}, In(Input::Jump), false, 0.5, B, 9.8);
	Near(Air.Y, 1.0 - 4.9, "no jump in the air, gravity applies");
}

TEST(movement_is_deterministic)
{
	Balance B;
	Vec3 A;
	Vec3 C;
	for (int I = 0; I < 300; ++I)
	{
		Input F;
		F.Move = {std::sin(I * 0.1), -std::cos(I * 0.07)};
		F.Sanitize();
		F.Buttons = I % 50 < 25 ? Input::Sprint : 0;
		F.Yaw = I * 0.01;
		A = Movement::StepVelocity(A, F, I % 90 != 0, Dt, B, 9.8);
		C = Movement::StepVelocity(C, F, I % 90 != 0, Dt, B, 9.8);
	}
	Check(A.X == C.X && A.Y == C.Y && A.Z == C.Z, "same inputs give identical velocity");
}

TEST(lean_and_obstacles)
{
	double Lean = 0.0;
	for (int I = 0; I < 30; ++I)
	{
		Lean = Movement::LeanToward(Lean, In(Input::LeanRight), Dt, true);
	}
	Near(Lean, 1.0, "lean comes in");
	Near(Movement::LeanToward(1.0, In(Input::LeanRight), Dt, false), 1.0 - Movement::LeanRate * Dt, "not allowed: it goes back out");
	Near(Movement::LeanOffsetFor(0.0, 1.0).X, Movement::LeanOffset, "leaning right moves the eye right");
	Check(Movement::ObstacleMove(0.3) == 0 && Movement::ObstacleMove(1.0) == 1 && Movement::ObstacleMove(1.8) == 2 && Movement::ObstacleMove(2.5) == 0,
		"low steps walk, waist-high vault, shoulder-high climb, higher stops");
	const Vec3 S = Movement::SlideVelocity({5, 0, 0}, true, 1.0, 9.8);
	Near(S.X, 5.0 * std::exp(-Movement::SlideFriction), "a slide bleeds speed");
}

// ---- test_weapon.gd -----------------------------------------------------------------------

TEST(rifle_fire_rate)
{
	const WeaponData R = WeaponData::Rifle();
	Near(R.FireInterval(), 0.08, "750 rpm is one shot per 80 ms");
	WeaponSim W(R);
	const int Shots = Hold(W, Input::Fire, 1.0);
	Check(Shots >= 12 && Shots <= 13, "about 12.5 shots in one second at 750 rpm (" + std::to_string(Shots) + ")");
	Check(W.Ammo == 30 - Shots, "each shot uses a round");
}

TEST(tapping_cannot_beat_the_fire_rate)
{
	for (const int Every : {1, 2, 3, 5})
	{
		WeaponSim W(WeaponData::Rifle());
		int Shots = 0;
		for (int I = 0; I < 120; ++I)
		{
			const bool bHeld = (I / Every) % 2 == 0;
			Shots += static_cast<int>(W.Step(In(bHeld ? Input::Fire : 0, static_cast<uint32_t>(I)), Dt, 0.0, true, false, 4.6, 7).Shots.size());
		}
		Check(Shots <= 26, "tapping every " + std::to_string(Every) + " tick(s) fires at most 750 rpm");
	}
}

TEST(magazine_empties_then_reloads)
{
	const WeaponData R = WeaponData::Rifle();
	WeaponSim W(R);
	Check(Hold(W, Input::Fire, 3.0) == 30, "a full magazine and no more");
	Check(W.IsReloading(), "holding the trigger on empty starts a reload");
	Hold(W, 0, R.ReloadEmptyTime + 0.1);
	Check(W.Ammo == 30, "magazine refilled");
	Check(W.Reserve == R.Reserve - 30, "reserve paid for it");
}

TEST(cannot_fire_while_reloading_or_sprinting)
{
	WeaponSim W(WeaponData::Rifle());
	Hold(W, Input::Fire, 0.2);
	W.Step(In(Input::Reload), Dt, 0.0, true, false, 4.6, 1);
	Check(W.IsReloading(), "R starts a reload with a partly used magazine");
	Check(Hold(W, Input::Fire, 0.5) == 0, "no shots during the reload");
	WeaponSim S(WeaponData::Rifle());
	int Shots = 0;
	for (int I = 0; I < 30; ++I)
	{
		Shots += static_cast<int>(S.Step(In(Input::Fire), Dt, 7.0, true, true, 4.6, 1).Shots.size());
	}
	Check(Shots == 0, "no shots while sprinting");
}

TEST(dry_fire)
{
	WeaponSim W(WeaponData::Rifle());
	W.Ammo = 0;
	W.Reserve = 0;
	const auto R = W.Step(In(Input::Fire), Dt, 0.0, true, false, 4.6, 1);
	Check(R.bDry && R.Shots.empty(), "click, no shot");
}

TEST(ads_tightens_spread)
{
	const WeaponData R = WeaponData::Rifle();
	WeaponSim W(R);
	const double Hip = W.Spread(0.0, true, false, 4.6);
	Hold(W, Input::Aim, R.AdsTime * 0.5);
	Check(W.Ads > 0.3 && W.Ads < 0.7, "half way after half the ADS time");
	Hold(W, Input::Aim, R.AdsTime);
	Near(W.Ads, 1.0, "fully aimed");
	const double Aimed = W.Spread(0.0, true, false, 4.6);
	Check(Aimed < Hip * 0.2, "aiming down sights is far more accurate");
	Check(W.Spread(4.6, true, false, 4.6) > Aimed, "moving adds spread");
	Check(W.Spread(0.0, false, false, 4.6) > Aimed, "jumping adds spread");
	WeaponSim Still(R);
	Check(Still.Spread(0.0, true, true, 4.6) < Still.Spread(0.0, true, false, 4.6), "crouching reduces spread");
}

TEST(recoil_has_a_pattern)
{
	const WeaponData Rifle = WeaponData::Rifle();
	const WeaponData Pistol = WeaponData::Pistol();
	for (int B = 1; B <= WeaponSim::PatternStraight; ++B)
	{
		Check(WeaponSim::PatternSide(Rifle, B) == 0.0, "the first shots go straight up");
	}
	double Lo = 0.0;
	double Hi = 0.0;
	for (int B = 1; B < 30; ++B)
	{
		Lo = std::min(Lo, WeaponSim::PatternSide(Rifle, B));
		Hi = std::max(Hi, WeaponSim::PatternSide(Rifle, B));
	}
	Check(std::max(std::fabs(Lo), std::fabs(Hi)) > 0.6, "then it swings aside");
	Check(Lo < -0.1 && Hi > 0.1, "and back past the middle (a swing, not a drift)");
	bool bDiffers = false;
	for (int B = 4; B < 20; ++B)
	{
		bDiffers = bDiffers || std::fabs(WeaponSim::PatternSide(Rifle, B) - WeaponSim::PatternSide(Pistol, B)) > 0.05;
	}
	Check(bDiffers, "each weapon has its own");
	double Ends[2] = {0.0, 0.0};
	for (int Run = 0; Run < 2; ++Run)
	{
		WeaponSim W(Rifle);
		for (int I = 0; I < 90; ++I)
		{
			W.Step(In(Input::Fire, static_cast<uint32_t>(Run * 1000 + I)), Dt, 0.0, true, false, 4.0, static_cast<uint64_t>(Run * 7919 + I));
		}
		Ends[Run] = W.Recoil.Y;
	}
	Check(std::fabs(Ends[0] - Ends[1]) < Rifle.RecoilSide * 12.0 * WeaponSim::PatternJitter, "two bursts land close together");
}

TEST(recoil_climbs_and_settles)
{
	WeaponSim W(WeaponData::Rifle());
	Hold(W, Input::Fire, 0.5);
	Check(W.Recoil.X > 2.0, "sustained fire climbs");
	Check(W.Recoil.X <= WeaponSim::MaxRecoilUp, "climb is capped");
	Hold(W, 0, 1.0);
	Check(W.Recoil.Length() < 0.1, "released trigger settles back");
}

TEST(first_aimed_shot_follows_the_crosshair)
{
	const WeaponData R = WeaponData::Rifle();
	WeaponSim W(R);
	Hold(W, Input::Aim, R.AdsTime + 0.05);
	const auto Res = W.Step(In(Input::Fire | Input::Aim), Dt, 0.0, true, false, 4.6, 99);
	Check(Res.Shots.size() == 1, "one shot");
	const ShotDir S = Res.Shots[0];
	Check(std::hypot(S.Yaw, S.Pitch) <= Math::Radians(R.SpreadAds) + 1e-9, "inside the ADS cone");
}

TEST(shots_are_deterministic)
{
	WeaponSim A(WeaponData::Rifle());
	WeaponSim C(WeaponData::Rifle());
	std::vector<ShotDir> Sa;
	std::vector<ShotDir> Sc;
	for (int I = 0; I < 40; ++I)
	{
		for (const ShotDir& S : A.Step(In(Input::Fire, static_cast<uint32_t>(I)), Dt, 3.0, true, false, 4.6, 1234u + static_cast<uint64_t>(I)).Shots)
		{
			Sa.push_back(S);
		}
		for (const ShotDir& S : C.Step(In(Input::Fire, static_cast<uint32_t>(I)), Dt, 3.0, true, false, 4.6, 1234u + static_cast<uint64_t>(I)).Shots)
		{
			Sc.push_back(S);
		}
	}
	bool bSame = !Sa.empty() && Sa.size() == Sc.size();
	for (size_t I = 0; bSame && I < Sa.size(); ++I)
	{
		bSame = Sa[I].Yaw == Sc[I].Yaw && Sa[I].Pitch == Sc[I].Pitch;
	}
	Check(bSame, "same inputs and seeds give the same bullets");
	Check(A.Ammo == C.Ammo && A.Recoil.X == C.Recoil.X && A.Recoil.Y == C.Recoil.Y && A.Bloom == C.Bloom, "same state afterwards");
	// A known value, so a change of generator or seeding (which would split server and client) shows.
	Math::Random R(42);
	const uint64_t First = R.Next();
	Check(First == 0xBDD732262FEB6E95ull, "SplitMix64(42) first value is fixed across machines");
}

TEST(damage_falloff_and_headshots)
{
	const WeaponData R = WeaponData::Rifle();
	Near(R.DamageAt(10.0, false), 25.0, "full damage close");
	Near(R.DamageAt(10.0, true), 50.0, "headshot x2");
	Near(R.DamageAt(200.0, false), 25.0 * 0.7, "far shots keep 70%");
	Check(R.DamageAt(50.0, false) < 25.0 && R.DamageAt(50.0, false) > 17.5, "linear in between");
	const double Hp = 80.0 + 4.0 * 5.0;
	Check(std::ceil(Hp / R.DamageAt(10.0, false)) == 4.0, "four body shots kill up close");
	Check(std::ceil(Hp / R.DamageAt(10.0, true)) == 2.0, "two headshots kill up close");
}

TEST(hitboxes)
{
	const Vec3 Feet{0, 0, -10};
	const Vec3 O{0, 1.62, 0};
	const Vec3 Ahead{0, 0, -1};
	const Hit Head = Hitscan::HitPlayer(O, Ahead, Feet, false, 100.0);
	Check(Head.bHit && Head.bHead, "eye-level shot hits the head");
	Near(Head.Dist, 10.0 - Hitscan::HeadRadius, "at the right distance", 0.01);
	const Hit Body = Hitscan::HitPlayer({0, 1.0, 0}, Ahead, Feet, false, 100.0);
	Check(Body.bHit && !Body.bHead, "chest shot hits the body");
	Check(!Hitscan::HitPlayer({0.6, 1.0, 0}, Ahead, Feet, false, 100.0).bHit, "shot past the side misses");
	Check(!Hitscan::HitPlayer(O, Ahead, Feet, true, 100.0).bHit, "crouched target ducks under an eye-level shot");
	Check(!Hitscan::HitPlayer(O, Ahead, Feet, false, 5.0).bHit, "out of range misses");
	const Vec3 Left{-1, 0, 0};
	const Hit AtHead = Hitscan::HitPose(Feet + Vec3{3, Hitscan::HeadCrouch, -Hitscan::HeadCrouchAhead}, Left, Feet, Movement::Crouch, 0.0, 0.0, 100.0);
	Check(AtHead.bHit && AtHead.bHead, "crouched: a shot at the head drawn is a head shot");
	Check(!Hitscan::HitPose(Feet + Vec3{3, 1.25, 0}, Left, Feet, Movement::Crouch, 0.0, 0.0, 100.0).bHit, "crouched: nothing at 1.25 m");
	const Hit Turned = Hitscan::HitPose(Feet + Vec3{-Hitscan::HeadCrouchAhead, Hitscan::HeadCrouch, 3}, Ahead, Feet, Movement::Crouch, Math::Pi * 0.5, 0.0, 100.0);
	Check(Turned.bHit && Turned.bHead, "crouched and facing -X: the head is ahead that way");
	const Hit SlideHead = Hitscan::HitPose(Feet + Vec3{3, Hitscan::SlideHead.Y, Hitscan::SlideHead.Z}, Left, Feet, Movement::Slide, 0.0, 0.0, 100.0);
	Check(SlideHead.bHit && SlideHead.bHead, "sliding: the head is low and behind");
	const Hit SlideFeet = Hitscan::HitPose(Feet + Vec3{3, 0.15, -0.6}, Left, Feet, Movement::Slide, 0.0, 0.0, 100.0);
	Check(SlideFeet.bHit && !SlideFeet.bHead, "sliding: the legs ahead are the body");
	const Hit ProneHead = Hitscan::HitPose(Feet + Vec3{3, Hitscan::ProneHead.Y, Hitscan::ProneHead.Z}, Left, Feet, Movement::Prone, 0.0, 0.0, 100.0);
	Check(ProneHead.bHit && ProneHead.bHead, "prone: the head lies ahead");
	const Vec3 D = Math::Direction(0.0, 0.0);
	Check(std::fabs(D.X) < 1e-12 && std::fabs(D.Y) < 1e-12 && std::fabs(D.Z + 1.0) < 1e-12, "yaw 0 looks along -Z");
}

TEST(pose_history_interpolates)
{
	PoseHistory H;
	Pose Out;
	Check(!H.Sample(0.0, Out), "empty: nothing");
	for (int T = 0; T < 10; ++T)
	{
		H.Record(100 + T, {{static_cast<double>(T), 0, 0}});
	}
	H.Sample(104.5, Out);
	Near(Out.Feet.X, 4.5, "half way between ticks");
	H.Sample(50.0, Out);
	Near(Out.Feet.X, 0.0, "clamped to the oldest");
	for (int T = 0; T < 100; ++T)
	{
		H.Record(200 + T, {});
	}
	Check(H.OldestTick() == 300 - PoseHistory::MaxTicks, "keeps one second");
}

TEST(pistol_is_semi_automatic)
{
	WeaponSim W(WeaponData::Pistol());
	Check(Hold(W, Input::Fire, 1.0) == 1, "holding the trigger fires one round");
	Hold(W, 0, 0.1);
	Check(Hold(W, Input::Fire, 0.1) == 1, "a new press fires again");
	int Shots = 0;
	for (int I = 0; I < 20; ++I)
	{
		Shots += Hold(W, Input::Fire, 0.05);
		Hold(W, 0, 0.1);
	}
	Check(Shots == 13, "fast presses empty the magazine (15) and no more");
}

TEST(marksman_rifle)
{
	const WeaponData D = WeaponData::Marksman();
	Check(!D.bAutomatic && D.bScope && D.Magazine == 10, "semi-automatic, scoped, 10 rounds");
	Check(D.DamageAt(80.0, false) * 2.0 >= 100.0 && D.DamageAt(140.0, true) >= 100.0, "two body shots at 80 m or one head shot at 140 m kill");
}

TEST(shotgun)
{
	WeaponSim W(WeaponData::Shotgun());
	const auto Out = W.Step(In(Input::Fire | Input::Aim, 1), Dt, 0.0, true, false, 4.6, 7);
	Check(Out.Fired == 1 && Out.Shots.size() == 8, "one press, eight pellets");
	double Widest = 0.0;
	for (const ShotDir& S : Out.Shots)
	{
		Widest = std::max(Widest, std::hypot(S.Yaw, S.Pitch) * 180.0 / Math::Pi);
	}
	Check(Widest > 1.0 && Widest < 3.2 + 1.5, "pellets spread round the aim");
	Check(Hold(W, Input::Fire, 0.5) == 0, "holding the trigger does not fire again");
	Check(Hold(W, 0, 0.3) + Hold(W, Input::Fire, 0.05) == 8, "a new press after the pump fires again");
	const WeaponData S = WeaponData::Shotgun();
	Check(S.DamageAt(5.0, false) * 8 >= 100.0 && S.DamageAt(30.0, false) * 8 < 40.0, "deadly up close, weak far off");
	Check(W.Ammo == 4, "two shots fired, four in the tube");
	Hold(W, Input::Reload, Dt);
	Hold(W, 0, 0.85 + 0.5 + 0.05);
	Check(W.Ammo == 6, "a shell per half second after the first");
	W.Ammo = 2;
	W.ReloadLeft = 0.0;
	Hold(W, Input::Reload, Dt);
	Hold(W, 0, 0.9);
	Check(W.IsReloading() && W.Ammo == 3, "loading shells one at a time");
	Check(W.Step(In(Input::Fire, 900), Dt, 0.0, true, false, 4.6, 7).Fired == 1 && !W.IsReloading(), "the trigger stops the loading and fires");
}

TEST(armour)
{
	Armour A;
	A.Vest = 100.0;
	A.Helmet = 30.0;
	Near(A.Absorb(40.0, false, true), 40.0 * 0.65, "a vest takes 35% off a body hit");
	Near(A.Vest, 100.0 - Armour::VestWear, "and wears");
	Near(A.Absorb(40.0, true, true), 40.0 * 0.7, "a helmet takes 30% off a head shot");
	Near(A.Absorb(40.0, true, true), 40.0 * 0.7, "the helmet's last 5 still stops a share");
	Near(A.Helmet, 0.0, "worn out");
	Near(A.Absorb(40.0, true, true), 40.0, "no helmet: full damage");
	Near(A.Absorb(10.0, false, false), 10.0, "the zone ignores armour");
}

// ---- Loadout ------------------------------------------------------------------------------

TEST(switching_weapons)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	Check(StepLoadout(L, Input::Fire, 0.5) >= 6, "the rifle fires at the start");
	const int RifleAmmo = L.Weapons[0].Ammo;
	StepLoadout(L, Input::Reload, 0.1);
	Check(L.Weapons[0].IsReloading(), "rifle reload starts");
	const auto Out = L.Step(In(Input::Secondary | Input::Fire), Dt, 0.0, true, false, 4.6, 7);
	Check(Out.bSwitched && L.Slot == 1 && L.IsEquipping(), "the switch puts the pistol in the hands");
	Check(!L.Weapons[0].IsReloading() && L.Weapons[0].Ammo == RifleAmmo, "the rifle's reload is abandoned, its ammo kept");
	Check(StepLoadout(L, Input::Secondary | Input::Fire | Input::Aim, WeaponData::Pistol().EquipTime - 0.05) == 0, "no shot while drawing");
	Check(L.Current().Ads == 0.0, "no aiming while drawing");
	Check(StepLoadout(L, Input::Secondary | Input::Fire, 0.2) == 0, "a trigger held through the draw does not fire");
	StepLoadout(L, Input::Secondary, 0.05);
	Check(StepLoadout(L, Input::Secondary | Input::Fire, 0.1) == 1, "the drawn pistol fires on a new press");
	Check(L.Weapons[1].Ammo == 14 && L.Weapons[0].Ammo == RifleAmmo, "each weapon keeps its own ammo");
	StepLoadout(L, 0, WeaponData::Rifle().EquipTime + 0.05);
	Check(L.Slot == 0 && !L.IsEquipping(), "releasing the switch goes back to the rifle");
}

TEST(a_parked_car_goes_up_with_the_tenth_shot)
{
	CarHarm Rifle;
	for (int I = 1; I <= 9; ++I)
	{
		const CarHarm::Stage S = Rifle.Pellet(1);
		Check(S == (I >= 8 ? CarHarm::Stage::Burns : I >= 5 ? CarHarm::Stage::Smokes : CarHarm::Stage::Whole), "whole, then smoking from the fifth, burning from the eighth");
	}
	Check(Rifle.Pellet(1) == CarHarm::Stage::Gone, "the tenth blows it up");
	// A shotgun's shell is one shot, however many pellets it sends.
	for (const int Pellets : {8, 9, 12})
	{
		CarHarm Shells;
		int Fired = 0;
		while (Shells.Now() != CarHarm::Stage::Gone && Fired < 200)
		{
			Shells.Pellet(Pellets);
			++Fired;
		}
		Check(Fired == 10 * Pellets, "ten whole shells");
	}
	// A grenade under it is enough; one across the road is not, and out of its reach it does nothing.
	CarHarm Under, Across, Away;
	Check(Under.Blast(1.0) == CarHarm::Stage::Gone, "a grenade beside it blows it up");
	Check(Across.Blast(4.5) != CarHarm::Stage::Gone && Across.Taken > 0.0, "one further off only hurts it");
	Check(Away.Blast(GrenadeSim::Outer + 0.1) == CarHarm::Stage::Whole && Away.Taken == 0.0, "one out of reach does nothing");
}

TEST(flames_burn_who_stands_in_them)
{
	Check(Flames::Holds(0.0, 0.0, 2.0) && Flames::Holds(0.7, 0.0, 2.0), "in the middle of it, and at its edge");
	Check(!Flames::Holds(1.0, 0.0, 2.0), "a step beside it only warms");
	Check(Flames::Holds(0.3, 0.7, 2.6) && Flames::Holds(0.3, -0.7, 2.6), "on a burning car's roof, and with the flames at his waist");
	Check(!Flames::Holds(0.0, 3.0, 2.6) && !Flames::Holds(0.0, -3.0, 2.6), "not a storey over it, nor under it");
	// A man of full health has the time to get out of it, and not to stay.
	Check(100.0 / Flames::PerSecond > 6.0 && 100.0 / Flames::PerSecond < 12.0, "it kills in six to twelve seconds");
	// His clothes: alight soon, out some while after he is, and black from then on.
	double Burns = 0.0, Black = 0.0;
	for (int I = 0; I < 60; ++I)
	{
		Burns = Flames::Burning(Burns, true, 1.0 / 60.0);
		Black = Flames::Blackened(Black, Burns, 1.0 / 60.0);
	}
	Check(Burns == 1.0 && Black > 0.05 && Black < 0.3, "a second in it: alight, and singed");
	const double Was = Black;
	for (int I = 0; I < 180; ++I)
	{
		Burns = Flames::Burning(Burns, false, 1.0 / 60.0);
		Black = Flames::Blackened(Black, Burns, 1.0 / 60.0);
	}
	Check(Burns == 0.0 && Black > Was && Black < 1.0, "three seconds out of it: out, and as black as it left him");
}

TEST(grenade_throws)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	int Shots = 0;
	for (uint32_t I = 0; I < 60; ++I)
	{
		Shots += static_cast<int>(L.Step(In(Input::Grenade | Input::Fire, I), Dt, 0.0, true, false, 4.6, 7).Shots.size());
	}
	Check(L.Cook > 0.9 && Shots == 0, "holding the button cooks the grenade and the rifle does not fire");
	const double Cooked = L.Step(In(0, 61), Dt, 0.0, true, false, 4.6, 7).Throw;
	Check(Cooked > 0.95 && Cooked < 1.1 && L.GrenadeCount == 1, "letting go throws it, one left");
	Check(L.Step(In(Input::Fire, 62), Dt, 0.0, true, false, 4.6, 7).Shots.empty(), "the arm is still coming back: no shot");
	for (uint32_t I = 0; I < 30; ++I)
	{
		L.Step(In(0, 63 + I), Dt, 0.0, true, false, 4.6, 7);
	}
	Check(L.Step(In(Input::Fire, 100), Dt, 0.0, true, false, 4.6, 7).Shots.size() == 1, "then the rifle fires again");
	double Gone = -1.0;
	const int FuseTicks = static_cast<int>(GrenadeSim::Fuse / Dt) + 5;
	for (int I = 0; I < FuseTicks; ++I)
	{
		const auto O = L.Step(In(Input::Grenade, 200u + static_cast<uint32_t>(I)), Dt, 0.0, true, false, 4.6, 7);
		if (O.Throw >= 0.0)
		{
			Gone = O.Throw;
		}
	}
	Near(Gone, GrenadeSim::Fuse, "held for the whole fuse it leaves with no fuse left");
	Check(L.GrenadeCount == 0, "none left");
	for (uint32_t I = 0; I < 10; ++I)
	{
		L.Step(In(0, 400 + I), Dt, 0.0, true, false, 4.6, 7);
	}
	bool bNone = true;
	for (uint32_t I = 0; I < 30; ++I)
	{
		bNone = bNone && L.Step(In(I < 20 ? Input::Grenade : 0, 500 + I), Dt, 0.0, true, false, 4.6, 7).Throw < 0.0;
	}
	Check(bNone, "no grenades left, nothing is thrown");
	L.Refill();
	Check(L.GrenadeCount == Loadout::Grenades, "respawn gives the grenades back");
}

TEST(grenade_flight_and_blast)
{
	const Ground G;
	GrenadeSim S;
	S.Position = {0, 1.6, 0};
	S.Velocity = GrenadeSim::ThrowVelocity(0.0, 0.3, {});
	double Peak = 0.0;
	double LandedAt = 0.0;
	double T = 0.0;
	bool bExploded = false;
	while (!bExploded && T < 10.0)
	{
		bExploded = S.Step(Dt, G);
		T += Dt;
		Peak = std::max(Peak, S.Position.Y);
		if (LandedAt == 0.0 && S.Position.Y < 0.06)
		{
			LandedAt = -S.Position.Z;
		}
	}
	Check(bExploded && std::fabs(T - GrenadeSim::Fuse) < Dt * 1.5, "it explodes when the fuse runs out");
	Check(Peak > 2.8 && Peak < 4.5, "thrown a little upwards it lobs");
	Check(LandedAt > 15.0 && LandedAt < 30.0, "it first lands 15-30 m away");
	Check(S.bResting && S.Position.Y > 0.0 && S.Position.Y < 0.1, "it comes to rest on the ground");
	Check(-S.Position.Z > LandedAt && -S.Position.Z < LandedAt + 8.0, "it bounces and rolls on a little");
	Check(GrenadeSim::DamageAt(0.5) >= 100.0, "close to it is lethal");
	Check(GrenadeSim::DamageAt(4.0) > 10.0 && GrenadeSim::DamageAt(4.0) < 60.0, "at 4 m it wounds");
	Check(GrenadeSim::DamageAt(7.5) == 0.0, "beyond 7 m nothing");
}

TEST(grenade_aim_lands_on_target)
{
	const Ground G;
	for (const double Dist : {8.0, 15.0, 24.0})
	{
		const Vec3 From{0, 1.55, 0};
		const Vec3 Aim = GrenadeSim::AimToLand(From, {0, 0, -Dist});
		GrenadeSim S;
		S.Position = From;
		S.Velocity = GrenadeSim::ThrowVelocity(0.0, Aim.X, {});
		double T = 0.0;
		while (S.Position.Y > GrenadeSim::Radius + 0.01 && T < 5.0)
		{
			S.Step(Dt, G);
			T += Dt;
		}
		Check(std::fabs(-S.Position.Z - Dist) < 1.0 && std::fabs(T - Aim.Y) < 0.1, "aimed at " + std::to_string(Dist) + " m it lands there");
	}
	const Vec3 Lob = GrenadeSim::AimToLand({0, 1.55, 0}, {0, 0, -16}, 9.8, true);
	const auto Pts = GrenadeSim::FlightPoints({0, 1.55, 0}, 0.0, Lob.X, Lob.Y, 20);
	double Top = 0.0;
	for (const Vec3& P : Pts)
	{
		Top = std::max(Top, P.Y);
	}
	Check(Top > 6.0 && std::fabs(-Pts.back().Z - 16.0) < 0.3 && std::fabs(Pts.back().Y) < 0.3, "the high arc lobs over cover and comes down on target");
	const Vec3 Far = GrenadeSim::AimToLand({}, {0, 0, -80});
	Check(Far.X == 0.0 && Far.Y == 0.0 && Far.Z == 0.0, "out of reach: no aim");
}

TEST(choosing_the_primary)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol(), WeaponData::Marksman()});
	L.ChoosePrimary(1);
	Check(L.NextPrimary == -1, "the pistol cannot be the primary");
	L.ChoosePrimary(2);
	Check(L.Primary == 0 && L.Current().Data.Id == "rifle", "the rifle stays until the next life");
	L.Refill();
	Check(L.Primary == 2 && L.Current().Data.Id == "dmr" && L.HeldIndex() == 2, "after a respawn the marksman rifle is in the hands");
	L.Step(In(Input::Secondary), Dt, 0.0, true, false, 4.6, 7);
	Check(L.HeldIndex() == 1 && L.Current().Data.Id == "pistol", "the pistol is still the second slot");
}

TEST(picking_up_a_weapon)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol(), WeaponData::Marksman(), WeaponData::Shotgun()});
	L.Weapons[0].Ammo = 12;
	Dropped D = L.Take(3, 4, 9);
	Check(D.Kind.empty() || D.Index == -1, "a free second slot: nothing dropped");
	Check(L.Primary == 0 && L.Primary2 == 3 && L.Slot == 2 && L.HeldIndex() == 3 && L.Current().Ammo == 4 && L.Current().Reserve == 9,
		"the shotgun is in the hands as the second long gun, the rifle kept");
	Check(L.IsEquipping(), "it has to be brought up first");
	D = L.Take(2, 10, 20);
	Check(D.Index == 3 && D.Ammo == 4 && D.Reserve == 9 && L.Primary2 == 2 && L.Primary == 0, "both full: the one in the hands is swapped");
	L.Slot = 1;
	D = L.Take(3, 2, 2);
	Check(D.Index == 0 && D.Ammo == 12 && D.Reserve == 120 && L.Primary == 3 && L.Slot == 0, "with the pistol in the hands: the first long gun is swapped");
	L.Refill();
	Check(L.Primary == 0 && L.Primary2 == -1 && L.Current().Data.Id == "rifle", "after a respawn the chosen kit is back");
}

TEST(two_long_guns)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol(), WeaponData::Marksman(), WeaponData::Shotgun()});
	for (uint32_t I = 0; I < 5; ++I)
	{
		L.Step(In(Input::Weapon2, I), Dt, 0.0, true, false, 5.0, I);
	}
	Check(L.Slot == 0, "no second gun: asking for it keeps the first");
	L.Take(3, 6, 18);
	for (uint32_t I = 0; I < 5; ++I)
	{
		L.Step(In(0, I), Dt, 0.0, true, false, 5.0, I);
	}
	Check(L.Slot == 2, "picked up: it stays in the hands while the request catches up");
	L.Slot = 0;
	L.AskedLast = 0;
	for (uint32_t I = 0; I < 5; ++I)
	{
		L.Step(In(Input::Weapon2, I), Dt, 0.0, true, false, 5.0, I);
	}
	Check(L.Slot == 2 && L.HeldIndex() == 3, "WEAPON2: the second long gun in the hands");
	L.Step(In(Input::Secondary | Input::Weapon2, 9), Dt, 0.0, true, false, 5.0, 9);
	Check(L.HeldIndex() == 1, "SECONDARY wins: the pistol");
	L.Weapons[3].Ammo = 0;
	L.Weapons[3].Reserve = 0;
	for (uint32_t I = 0; I < 60; ++I)
	{
		L.Step(In(Input::Weapon2, I), Dt, 0.0, true, false, 5.0, I);
	}
	Check(L.Slot == 0, "an emptied second gun: the first long gun instead");
}

TEST(empty_long_gun_stays_away)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	L.StripPrimary();
	for (uint32_t I = 0; I < 60; ++I)
	{
		L.Step(In(0, I), Dt, 0.0, true, false, 5.0, I);
	}
	Check(L.Slot == 1, "the pistol stays in the hands");
	L.Take(0, 30, 60);
	for (uint32_t I = 0; I < 120; ++I)
	{
		L.Step(In(0, I), Dt, 0.0, true, false, 5.0, I);
	}
	Check(L.Slot == 0 && !L.PrimaryEmpty(), "a picked-up gun comes to the hands");
}

TEST(smoke_and_stun_grenades)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	LoadoutStepResult Out;
	for (uint32_t I = 0; I < 20; ++I)
	{
		Out = L.Step(In(Input::Grenade | Input::Smoke, I), Dt, 0.0, true, false, 4.6, 7);
	}
	Out = L.Step(In(Input::Smoke, 21), Dt, 0.0, true, false, 4.6, 7);
	Check(Out.Throw >= 0.0 && Out.bThrowSmoke && L.SmokeCount == 0 && L.GrenadeCount == Loadout::Grenades, "with smoke chosen the throw is a smoke");
	for (uint32_t I = 0; I < 30; ++I)
	{
		L.Step(In(0, 22 + I), Dt, 0.0, true, false, 4.6, 7);
	}
	L.Step(In(Input::Grenade | Input::Smoke, 60), Dt, 0.0, true, false, 4.6, 7);
	Check(L.Cook == 0.0, "no smoke left: none is pulled");
	L.Step(In(0, 61), Dt, 0.0, true, false, 4.6, 7);
	for (uint32_t I = 0; I < 20; ++I)
	{
		Out = L.Step(In(Input::Grenade | Input::Flash, 70 + I), Dt, 0.0, true, false, 4.6, 7);
	}
	Out = L.Step(In(0, 95), Dt, 0.0, true, false, 4.6, 7);
	Check(Out.Throw >= 0.0 && Out.bThrowFlash && !Out.bThrowSmoke && L.FlashCount == 0 && L.GrenadeCount == Loadout::Grenades, "a stun grenade from its own count");
	L.Refill();
	Check(L.SmokeCount == Loadout::Smokes && L.FlashCount == Loadout::Flashes, "respawn gives them back");
}

TEST(healing)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	Check(L.Bandages == Loadout::StartBandages && L.Kits == 0, "a respawn gives two bandages");
	L.HpNow = 40.0;
	L.Step(In(Input::Heal), 0.1, 0.0, true, false, 5.0, 1);
	Check(L.HealKind == "bandage" && L.IsBusy(), "HEAL hurt, no kit: a bandage; the weapon waits");
	Check(L.Step(In(Input::Fire), 0.1, 0.0, true, false, 5.0, 2).Fired == 0, "no shot while bandaging");
	double Healed = -1.0;
	for (uint32_t I = 0; I < 40; ++I)
	{
		L.Step(In(0), 0.1, 0.0, true, false, 5.0, 3 + I);
		if (L.HealedTo >= 0.0)
		{
			Healed = L.HealedTo;
		}
	}
	Near(Healed, 55.0, "4 s later: 40 -> 55");
	Check(L.Bandages == Loadout::StartBandages - 1, "one bandage used");
	L.Kits = 1;
	L.HpNow = 30.0;
	L.Step(In(Input::Heal), 0.1, 0.0, true, false, 5.0, 50);
	Check(L.HealKind == "kit", "badly hurt with a kit: the kit");
	L.Step(In(0), 0.1, 0.0, true, true, 5.0, 51);
	Check(L.HealLeft == 0.0 && L.Kits == 1, "sprinting stops it, the kit kept");
	L.Step(In(Input::Heal), 0.1, 0.0, true, false, 5.0, 52);
	for (uint32_t I = 0; I < 70; ++I)
	{
		L.Step(In(0), 0.1, 0.0, true, false, 5.0, 60 + I);
		if (L.HealedTo >= 0.0)
		{
			Healed = L.HealedTo;
		}
	}
	Near(Healed, Loadout::HealCap, "the kit: up to 75");
	Check(L.Kits == 0, "kit used");
	L.HpNow = 80.0;
	L.Step(In(Input::Heal), 0.1, 0.0, true, false, 5.0, 200);
	Check(L.HealLeft == 0.0, "above 75: nothing to heal");
}

TEST(healing_by_its_own_key)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	L.Kits = 1;
	L.Syringes = 1;
	L.HpNow = 40.0;
	L.HealAsk = "bandage";
	L.Step(In(0), 0.1, 0.0, true, false, 5.0, 1);
	Check(L.HealKind == "bandage" && L.HealAsk.empty(), "a bandage asked for, though a syringe and a kit are carried: the bandage");
	L.HealAsk = "kit";
	L.Step(In(0), 0.1, 0.0, true, false, 5.0, 2);
	Check(L.HealKind == "bandage" && L.HealAsk.empty(), "another asked for meanwhile: the first goes on");
	L.Step(In(0), 0.1, 0.0, true, true, 5.0, 3);
	L.HealAsk = "pills";
	L.Step(In(0), 0.1, 0.0, true, false, 5.0, 4);
	Check(L.HealLeft == 0.0, "pills asked for, none carried: nothing");
	L.HpNow = 90.0;
	L.HealAsk = "kit";
	L.Step(In(0), 0.1, 0.0, true, false, 5.0, 5);
	Check(L.HealLeft == 0.0, "a kit asked for at 90 health, nothing hurt: kept");
	L.HealAsk = "syringe";
	L.Step(In(0), 0.1, 0.0, true, false, 5.0, 6);
	Check(L.HealKind == "syringe", "a syringe at 90 health: taken");
	L.HealAsk = "kit";
	L.Step(In(0), 0.1, 0.0, true, true, 5.0, 7);
	L.Step(In(0), 0.1, 0.0, true, false, 5.0, 8);
	Check(L.HealLeft == 0.0, "asked for while sprinting: not kept for later");
}

TEST(dropping_from_the_backpack)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol(), WeaponData::Marksman(), WeaponData::Shotgun()});
	L.Take(3, 6, 18);
	Dropped Got = L.Drop("gun2");
	Check(Got.Index == 3 && Got.Ammo == 6 && Got.Reserve == 18 && L.Primary2 == -1 && L.Slot == 0 && L.EquipLeft > 0.0, "the second gun leaves; the first comes up");
	Check(L.Drop("gun2").Kind.empty(), "no second gun: nothing to leave");
	const int A = L.Weapons[0].Ammo;
	const int R = L.Weapons[0].Reserve;
	Got = L.Drop("gun1");
	Check(Got.Index == 0 && Got.Ammo == A && Got.Reserve == R && L.PrimaryEmpty() && L.Slot == 1, "the first gun leaves; the pistol comes out");
	Check(L.Drop("gun1").Kind.empty(), "an empty first slot: nothing to leave");
	L.Bandages = 5;
	L.Kits = 1;
	Got = L.Drop("bandage");
	Check(Got.Kind == "bandage" && Got.Count == 3 && L.Bandages == 2, "a roll of three");
	Got = L.Drop("bandage");
	Check(Got.Count == 2 && L.Bandages == 0, "then the last two");
	Check(L.Drop("bandage").Kind.empty(), "none left");
	L.HealLeft = 2.0;
	Check(L.Drop("kit").Kind.empty() && L.Kits == 1, "not while putting one on");
	L.HealLeft = 0.0;
	Got = L.Drop("kit");
	Check(Got.Kind == "kit" && L.Kits == 0, "a kit");
	Check(L.Drop("pistol").Kind.empty(), "the pistol is kept");
}

// ---- Smoke and stun grenades (range.gd's numbers) -----------------------------------------

TEST(smoke_cloud)
{
	using namespace Throwables;
	Near(SmokeRadiusAt(0.0), SmokeRadius * 0.15, "a puff at first");
	Near(SmokeRadiusAt(SmokeSpread), SmokeRadius, "spread after 2.5 s");
	Check(SmokeRadiusAt(SmokeTime + 0.1) == 0.0, "gone after 25 s");
	const Vec3 At{0, 0, -10};
	const Vec3 Eye{0, 1.6, 0};
	Check(SmokeBlocks(At, 5.0, Eye, {0, 1.3, -20}), "a cloud between two soldiers hides them from each other");
	Check(!SmokeBlocks(At, 5.0, Eye, {6, 1.3, -10}), "a line passing 6 m to its side is clear");
	Check(!SmokeBlocks(At, 5.0, Eye, {0, 1.3, -4}), "a target in front of the cloud is not behind it");
	Check(!SmokeBlocks(At, 30.0, Eye, {0, 1.3, -20}), "a cleared cloud hides nothing");
}

TEST(stun_grenade_strength)
{
	using namespace Throwables;
	const Vec3 Eye{0, 1.6, 0};
	const Vec3 Ahead{0, 0, -1};
	const double NearFacing = FlashStrength(Eye, Ahead, {0, 1.0, -3});
	const double FarFacing = FlashStrength(Eye, Ahead, {0, 1.0, -15});
	const double NearAway = FlashStrength(Eye, {0, 0, 1}, {0, 1.0, -3});
	Check(NearFacing > 0.75 && FarFacing < NearFacing * 0.5, "nearer and facing it is worse");
	Check(NearAway > 0.1 && NearAway < NearFacing * 0.4, "looking away still takes some");
	Check(FlashStrength(Eye, Ahead, {0, 1.0, -25}) == 0.0, "out of range: nothing");
}

TEST(loadout_kit_round_trip)
{
	const std::vector<WeaponData> Catalog{WeaponData::Rifle(), WeaponData::Pistol(), WeaponData::Shotgun(), WeaponData::Marksman()};
	Loadout A(Catalog);
	A.Primary = 2;
	A.Primary2 = 3;
	A.Slot = 2;
	A.Weapons[2].Ammo = 3;
	A.Weapons[2].Reserve = 11;
	A.Weapons[1].Ammo = 4;
	A.Weapons[3].Reserve = 7;
	A.GrenadeCount = 3;
	A.Bandages = 5;
	A.Kits = 1;
	A.Cook = 1.2;
	const Loadout::Kit K = A.Pack();
	Check(K.Primary.Id == "shotgun" && K.Pistol.Id == "pistol" && K.Primary2.Id == "dmr", "packed by weapon id");
	Loadout B(Catalog);
	Check(B.Unpack(K), "a whole kit goes back whole");
	Check(B.Primary == 2 && B.Primary2 == 3 && B.Slot == 2, "the same guns, the same one in the hands");
	Check(B.Weapons[2].Ammo == 3 && B.Weapons[2].Reserve == 11 && B.Weapons[1].Ammo == 4 && B.Weapons[3].Reserve == 7, "the same rounds");
	Check(B.GrenadeCount == 3 && B.Bandages == 5 && B.Kits == 1, "the same throwables and dressings");
	Check(B.Cook == 0.0 && B.EquipLeft == 0.0 && B.HealLeft == 0.0, "nothing half done carried over");
	Check(B.Current().Data.Id == "dmr", "the second long gun in the hands");
}

TEST(loadout_kit_checked)
{
	const std::vector<WeaponData> Catalog{WeaponData::Rifle(), WeaponData::Pistol()};
	Loadout L(Catalog);
	Loadout::Kit K = L.Pack();
	K.Primary.Ammo = 999;
	K.Primary.Reserve = -4;
	K.Grenades = 40;
	K.Primary2.Id = "laser";  // not in this catalog
	K.Slot = 2;
	Check(!L.Unpack(K), "a kit out of bounds is cut, and says so");
	Check(L.Weapons[0].Ammo == WeaponData::Rifle().Magazine && L.Weapons[0].Reserve == 0, "rounds within the magazine, none below 0");
	Check(L.GrenadeCount == Loadout::MaxGrenades, "throwables within the loadout's limit");
	Check(L.Primary2 == -1 && L.Slot == 0, "an unknown gun is dropped (and not held)");
	Loadout::Kit Pistol = L.Pack();
	Pistol.Primary.Id = "pistol";
	Loadout M(Catalog);
	M.Unpack(Pistol);
	Check(M.Primary == 0, "the pistol is never the primary");
}

TEST(combat_aim_factor)
{
	const Balance B;
	Near(Vitals::AimFactor(50.0, 5.0, 0.0, B), 1.0, "average and rested: the weapon's own cone");
	Near(Vitals::AimFactor(100.0, 5.0, 0.0, B), 0.75, "a master marksman: three quarters");
	Near(Vitals::AimFactor(0.0, 5.0, 0.0, B), 1.25, "untrained: a quarter wider");
	Check(Vitals::AimFactor(50.0, 12.0, 0.0, B) < 1.0, "quick reflexes steady it");
	Near(Vitals::AimFactor(50.0, 5.0, 100.0, B), 1.3, "worn out: 30% wider");
	Near(Vitals::AimFactor(50.0, 5.0, 4.9, B), 1.0, "fatigue counts in steps (both machines agree as it creeps)");
	Check(Vitals::AimFactor(100.0, 20.0, 0.0, B) >= 0.5 && Vitals::AimFactor(0.0, 1.0, 100.0, B) <= 1.6, "held to 0.5 .. 1.6");
	Near(Vitals::AimFactor(std::nan(""), std::nan(""), std::nan(""), B), 1.0, "no numbers: average");
	// On the loadout: a steadier shooter's shots land closer to the aim, with the same seed.
	const auto Spread = [](double Factor) {
		Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
		L.AimFactor = Factor;
		Input In;
		In.Buttons = Input::Fire;
		double Worst = 0.0;
		for (int I = 0; I < 30; ++I)
		{
			const LoadoutStepResult Out = L.Step(In, 1.0 / 60.0, 0.0, true, false, 3.8, 77u + static_cast<uint64_t>(I));
			for (const ShotDir& D : Out.Shots)
			{
				Worst = std::max(Worst, std::hypot(D.Yaw, D.Pitch));
			}
		}
		return Worst;
	};
	Check(Spread(0.75) < Spread(1.25), "a master's cone is tighter than a beginner's");
}

TEST(combat_gear_weighs)
{
	const Balance B;
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	const WeaponSim& Rifle = L.Weapons[0];
	const WeaponSim& Pistol = L.Weapons[1];
	const double Guns = 3.6 + 0.012 * (Rifle.Ammo + Rifle.Reserve) + 0.9 + 0.008 * (Pistol.Ammo + Pistol.Reserve);
	const double Throw = L.GrenadeCount * Loadout::GrenadeKg + L.SmokeCount * Loadout::SmokeKg + L.FlashCount * Loadout::FlashKg;
	Near(L.WeightKg(), Guns + Throw + L.Bandages * Loadout::BandageKg, "a rifle, a pistol, their rounds, the throwables and bandages");
	L.StripPrimary();
	Check(L.WeightKg() < Guns + Throw - 3.6, "a stripped long gun is not carried");
	Armour A;
	Near(A.WeightKg(), 0.0, "nothing worn");
	A.Vest = 40.0;
	A.Helmet = 5.0;
	Near(A.WeightKg(), Armour::VestKg + Armour::HelmetKg, "a vest and a helmet");
	Character C = NewCharacter(DefaultAttributes(B), B);
	const double Bare = Vitals::LoadKg(C);
	C.GearKg = 12.0;
	Near(Vitals::LoadKg(C), Bare + 12.0, "the gear counts in the load");
	C.GearKg = 40.0;
	Check(Vitals::IsOverloaded(C, B), "too much gear: overloaded (-35% speed)");
	C.GearKg = std::nan("");
	Near(Vitals::LoadKg(C), Bare, "no number: nothing");
}

// The syringe (the owner, Nov 1): HEAL takes it first, over SyringeTime, up to full health (past a
// kit's 75); the test bed's test_syringe.
TEST(syringe)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	L.Syringes = 1;
	L.Kits = 1;
	L.HpNow = 30.0;
	L.HpMax = 100.0;
	Input Heal;
	Heal.Buttons = Input::Heal;
	L.Step(Heal, 0.1, 0.0, true, false, 5.0, 1);
	Check(L.HealKind == "syringe", "HEAL with a syringe and a kit: the syringe");
	std::string Used;
	for (int I = 0; I < 51 && Used.empty(); ++I)
	{
		L.HealedTo = -1.0;
		Used = L.Step(Input(), 0.1, 0.0, true, false, 5.0, static_cast<uint64_t>(2 + I)).Healed;
	}
	Check(Used == "syringe" && L.HealedTo == 100.0 && L.Syringes == 0 && L.Kits == 1, "5 s later: up to 100, the syringe used, the kit kept");
	L.HpNow = 90.0;
	L.Step(Heal, 0.1, 0.0, true, false, 5.0, 100);
	Check(L.HealLeft == 0.0, "at 90 with none left: nothing (kits and bandages stop at 75)");
	Near(Loadout::UseTime("syringe"), 5.0, "five seconds");
}

// Pills: BOOST at any health, PillBoost energy each; the energy runs down, heals a little, and above
// BoostFast speeds the run (the test bed's test_pills_and_energy, the same numbers).
TEST(pills_and_energy)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	L.Pills = 3;
	L.HpNow = 100.0;
	Input Boost;
	Boost.Buttons = Input::Boost;
	L.Step(Boost, 0.1, 0.0, true, false, 5.0, 1);
	Check(L.HealKind == "pills" && L.IsBusy(), "BOOST at full health: the pills are taken; the weapon waits");
	std::string Used;
	for (int I = 0; I < 21 && Used.empty(); ++I)
	{
		L.HealedTo = -1.0;
		Used = L.Step(Input(), 0.1, 0.0, true, false, 5.0, static_cast<uint64_t>(2 + I)).Healed;
	}
	Check(Used == "pills" && L.Pills == 2 && L.HealedTo < 0.0, "2 s later: two left, no health set at once");
	Near(L.Boost, 40.0, "energy 40");
	Near(L.BoostSpeedFactor(), 1.0, "40: no faster run");
	L.Boost = 90.0;
	Near(L.BoostSpeedFactor(), 1.06, "above 60: 6% faster");
	double Back = 0.0;
	for (int I = 0; I < 100; ++I)
	{
		Back += L.StepBoost(0.1);
	}
	Near(Back, 5.0, "10 s: 5 health back", 1e-9);
	Near(L.Boost, 84.0, "the energy down by 6", 1e-9);
	L.Boost = 0.05;
	Check(L.StepBoost(1.0) <= 0.5 && L.Boost == 0.0, "running out: no more than it had");
	Near(L.StepBoost(1.0), 0.0, "none: nothing");
	L.Boost = Loadout::BoostMax;
	L.Step(Boost, 0.1, 0.0, true, false, 5.0, 200);
	Check(L.HealLeft == 0.0, "full of energy: none taken");
	L.Boost = 0.0;
	const Dropped D = L.Drop("pills");
	Check(D.Kind == "pills" && D.Count == 2 && L.Pills == 0, "dropped: the two left");
}

// The backpack's levels carry more, and a kit keeps it (Life mode gives it back).
TEST(backpack_levels)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	Check(L.MaxOf("bandages") == Loadout::MaxBandages && L.MaxOf("nothing") == -1, "none: the counts as before");
	int Was = L.MaxOf("pills");
	for (int Level = 1; Level <= 3; ++Level)
	{
		L.Backpack = Level;
		Check(L.MaxOf("pills") > Was, "each level carries more pills");
		Was = L.MaxOf("pills");
	}
	L.Pills = Was;
	L.Syringes = 2;
	const double Kg = L.WeightKg();
	const Loadout::Kit K = L.Pack();
	Loadout Back({WeaponData::Rifle(), WeaponData::Pistol()});
	Check(Back.Unpack(K) && Back.Backpack == 3 && Back.Pills == Was && Back.Syringes == 2, "a kit keeps the backpack and what it holds");
	Near(Back.WeightKg(), Kg, "the same weight", 1e-9);
	L.Refill();
	Check(L.Backpack == 0 && L.Pills == 0 && L.Boost == 0.0, "a respawn: none");
}

// ---- Fire modes, the weapon put away (weapon_sim.gd's fire modes, data/weapons/fire_modes.json) ----

TEST(weapon_fire_modes)
{
	WeaponData D = WeaponData::Rifle();
	D.FireModes = FireModesOf("auto burst single");
	D.BurstRpm = 937.5;
	WeaponSim W(D);
	const auto Held = [&W](uint32_t Buttons, int Ticks)
	{
		Input I;
		I.Buttons = Buttons;
		int Shots = 0;
		for (int N = 0; N < Ticks; ++N)
		{
			I.Seq = static_cast<uint32_t>(N);
			Shots += W.Step(I, 1.0 / 60.0, 0.0, true, false, 4.6, 7).Fired;
		}
		return Shots;
	};
	Check(Held(Input::Fire, 60) > 10, "automatic: it fires as long as it is held");
	Held(0, 30);
	Held(Input::FireMode, 10);
	Check(W.ModeNow() == FireMode::Burst, "one press, one mode on, however long it is held");
	Held(0, 2);
	Check(Held(Input::Fire, 1) + Held(0, 60) == 3, "a burst: three for one touch, all of them");
	Check(Held(Input::Fire, 90) == 3, "and no more while it is held");
	Held(0, 10);
	Held(Input::FireMode, 1);
	Held(0, 1);
	Check(W.ModeNow() == FireMode::Single && Held(Input::Fire, 60) == 1, "single: one a press");
	Held(0, 2);
	Held(Input::FireMode, 1);
	Check(W.ModeNow() == FireMode::Auto, "and round again");
	WeaponSim One(WeaponData::Marksman());
	Input Ask;
	Ask.Buttons = Input::FireMode;
	Check(!One.Step(Ask, 1.0 / 60.0, 0.0, true, false, 4.6, 7).bModeChanged && One.ModeNow() == FireMode::Single, "a weapon with one mode keeps it");
}

TEST(weapon_put_away)
{
	Loadout L({WeaponData::Rifle(), WeaponData::Pistol()});
	const auto Held = [&L](uint32_t Buttons, int Ticks)
	{
		Input I;
		I.Buttons = Buttons;
		int Shots = 0;
		for (int N = 0; N < Ticks; ++N)
		{
			Shots += L.Step(I, 1.0 / 60.0, 0.0, true, false, 4.6, 7).Fired;
		}
		return Shots;
	};
	Check(Held(Input::Holster | Input::Fire | Input::Aim, 60) == 0 && L.bAway && L.Current().Ads == 0.0, "away: no shot and no aim");
	Check(Held(Input::Fire, 20) == 0 && L.IsEquipping(), "it has to be drawn again first");
	Held(0, 60);
	Check(Held(Input::Fire, 10) > 0, "then it fires");
}

TEST(weapon_recoil_pattern_of_its_data)
{
	WeaponData D = WeaponData::Rifle();
	D.PatternStraight = 1;
	D.PatternWidth = 0.5;
	D.PatternPace = 0.6;
	D.PatternSide = -1;
	Near(WeaponSim::PatternSide(D, 1), 0.0, "straight up at first");
	Near(WeaponSim::PatternSide(D, 3), -0.5 * std::sin(1.2), "then its own swing, to its own side");
}
