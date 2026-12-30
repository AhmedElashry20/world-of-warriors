// The gamepad: dead zones and curves, a look that does not depend on the frame rate, taps and holds,
// the layouts, the aim's help, what the hands feel, and which machine gets what.
#include "../Source/WorldOfWarriors/Rules/WowAimHelp.h"
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "../Source/WorldOfWarriors/Rules/WowFeel.h"
#include "../Source/WorldOfWarriors/Rules/WowMachine.h"
#include "../Source/WorldOfWarriors/Rules/WowPad.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Pads;

namespace
{
uint32_t On(std::initializer_list<Key> K)
{
	uint32_t B = 0;
	for (const Key One : K)
	{
		B |= 1u << static_cast<uint32_t>(One);
	}
	return B;
}
constexpr double Tick = 1.0 / 60.0;

void Run(Buttons& B, uint32_t Down, double Seconds, double Forward = 0.0)
{
	for (double T = 0.0; T < Seconds - 1e-9; T += Tick)
	{
		B.Step(Down, Forward, Tick);
	}
}
}

TEST(pad_dead_zones_are_round_and_the_rim_is_full)
{
	const StickSet S{0.12, 0.05, Curve::Straight};
	Check(Shape({0.11, 0.0}, S).X == 0.0 && Shape({0.08, 0.08}, S).X == 0.0, "a loose stick turns nothing");
	Check(Shape({0.13, 0.0}, S).X > 0.0 && Shape({0.13, 0.0}, S).X < 0.02, "and past the play it begins from nothing, not with a jump");
	Near(Shape({0.95, 0.0}, S).X, 1.0, "a worn stick still reaches the end");
	const Push D = Shape({0.8, 0.8}, S);
	Near(std::hypot(D.X, D.Y), 1.0, "pushed into the corner: no faster than straight");
	const Push Small = Shape({0.5, 0.05}, S);
	Near(Small.Y / Small.X, 0.1, "the way it is pushed is kept (no sticking to the axes)");
	Check(Shape({std::nan(""), 0.2}, S).X == 0.0, "a broken reading is none");
	for (int C = 0; C < static_cast<int>(Curve::Count); ++C)
	{
		const StickSet Q{0.1, 0.05, static_cast<Curve>(C)};
		double Before = 0.0;
		for (double L = 0.1; L <= 1.0; L += 0.01)
		{
			const double V = Shape({L, 0.0}, Q).X;
			Check(V >= Before - 1e-9 && V <= 1.0 + 1e-9, "every curve only rises");
			Before = V;
		}
		Near(Before, 1.0, "to the full");
	}
	Check(Shape({0.5, 0.0}, {0.1, 0.05, Curve::Eased}).X < Shape({0.5, 0.0}, {0.1, 0.05, Curve::Straight}).X, "the eased one is finer in the middle");
}

TEST(pad_look_is_the_same_at_any_frame_rate)
{
	const LookSet L;
	const auto Turned = [&L](double Fps, Push P, double Ads) {
		Looker K;
		double Yaw = 0.0;
		for (int I = 0; I < static_cast<int>(Fps * 2.0); ++I)
		{
			Yaw += K.Step(P, L, Ads, false, 1.0 / Fps).X;
		}
		return Yaw;
	};
	Near(Turned(30.0, {0.5, 0.0}, 0.0), 0.5 * L.Yaw * 2.0, "two seconds at half push, 30 frames", 1e-6);
	Near(Turned(240.0, {0.5, 0.0}, 0.0), 0.5 * L.Yaw * 2.0, "the same at 240", 1e-6);
	const double A = Turned(30.0, {1.0, 0.0}, 0.0), B = Turned(240.0, {1.0, 0.0}, 0.0);
	Check(std::fabs(A - B) < 0.02 * B && B > L.Yaw * 2.0 * 1.2, "held at the rim it rushes, at both alike");
	Near(Turned(60.0, {1.0, 0.0}, 1.0), L.Yaw * L.Aim * 2.0, "aimed: slower, and no rush", 1e-6);
	LookSet Inverted;
	Inverted.bInvert = true;
	Check(Looker().Step({0.0, 1.0}, Inverted, 0.0, false, Tick).Y < 0.0, "up is down for who wants it");
}

TEST(pad_tap_and_hold_are_told_apart)
{
	Buttons B;
	Run(B, On({Key::Right}), 0.1);
	Check((B.Bits() & (Input::Crouch | Input::Prone)) == 0, "not yet: it may be a hold");
	Run(B, 0, Tick);
	Check((B.Bits() & Input::Crouch) != 0, "let go soon: a crouch");
	Run(B, On({Key::Right}), 0.5);
	Check((B.Bits() & Input::Prone) != 0 && (B.Bits() & Input::Crouch) == 0, "held: lying");
	Run(B, 0, 0.1);
	Check((B.Bits() & Input::Prone) != 0, "and it stays");
	Run(B, On({Key::Down}), Tick);
	Check((B.Bits() & (Input::Prone | Input::Jump)) == 0, "jump gets up first");
	Run(B, 0, Tick);
	Run(B, On({Key::Down}), Tick);
	Check((B.Bits() & Input::Jump) != 0, "and then jumps");
	Run(B, 0, Tick);
	Run(B, On({Key::Left}), 0.1);
	Run(B, 0, Tick);
	Check((B.Bits() & Input::Reload) != 0, "a tap reloads");
	Run(B, 0, Tick);
	Check((B.Bits() & Input::Reload) == 0, "once");
	Run(B, On({Key::Left}), 1.0);
	Check((B.Bits() & Input::Use) != 0 && (B.Bits() & Input::Reload) == 0, "held, it uses, as long as it is held");
	Run(B, 0, Tick);
	Check((B.Bits() & Input::Use) == 0, "and stops");
}

TEST(pad_aim_lean_sprint_and_throws)
{
	Buttons B;
	Run(B, On({Key::L3}), Tick, 1.0);
	Run(B, 0, 0.5, 1.0);
	Check((B.Bits() & Input::Sprint) != 0, "clicked once: running while the stick is ahead");
	Run(B, 0, Tick, 0.0);
	Run(B, 0, Tick, 1.0);
	Check((B.Bits() & Input::Sprint) == 0, "until it is let go");
	Run(B, On({Key::L2}), 0.1);
	Check((B.Bits() & Input::Aim) != 0, "aiming while held");
	Run(B, On({Key::L2, Key::R3}), Tick);
	Check((B.Bits() & Input::LeanRight) != 0 && (B.Bits() & Input::Melee) == 0, "aimed, the stick's button leans");
	Run(B, On({Key::L2}), 0.1);
	Check((B.Bits() & Input::LeanRight) != 0, "and keeps leaning");
	Run(B, 0, Tick);
	Check((B.Bits() & (Input::Aim | Input::LeanRight)) == 0, "sights down: upright");
	Run(B, On({Key::R3}), Tick);
	Check((B.Bits() & Input::Melee) != 0, "not aimed, it strikes");
	Run(B, 0, Tick);
	Run(B, On({Key::R1}), 0.5);
	Check((B.Bits() & Input::Grenade) != 0 && (B.Bits() & (Input::Smoke | Input::Flash)) == 0, "the right bumper cooks a frag");
	Run(B, 0, Tick);
	Run(B, On({Key::L1}), 0.5);
	Check((B.Bits() & (Input::Grenade | Input::Smoke)) == (Input::Grenade | Input::Smoke), "the left one a smoke");
	Run(B, 0, Tick);
	Run(B, On({Key::PadLeft}), 0.1);
	Run(B, 0, Tick);
	Run(B, On({Key::L1}), 0.1);
	Check((B.Bits() & Input::Flash) != 0, "or, chosen, a stun");
	B.ReleaseAll();
	Run(B, 0, Tick);
	Check((B.Bits() & (Input::Grenade | Input::Aim)) == 0, "the pad unplugged: nothing stays held");
	B.Set.bToggleAim = true;
	Run(B, On({Key::L2}), 0.1);
	Run(B, 0, 0.5);
	Check(B.Aiming(), "aim tapped on");
	Run(B, On({Key::L2}), 0.1);
	Run(B, 0, 0.1);
	Check(!B.Aiming(), "and off");
	B.Set.bToggleCrouch = false;
	Run(B, On({Key::Right}), 0.1);
	Check((B.Bits() & Input::Crouch) != 0, "crouch held: at once");
	Run(B, 0, Tick);
	Check((B.Bits() & Input::Crouch) == 0, "and up with the thumb");
	B.Set.bAutoSprint = true;
	Run(B, 0, 0.1, 1.0);
	Check((B.Bits() & Input::Sprint) != 0, "runs by itself with the stick right out");
}

TEST(pad_weapons_go_round)
{
	Buttons B;
	const auto Tap = [&B] { Run(B, On({Key::Up}), 0.1); Run(B, 0, Tick); };
	Tap();
	Check((B.Bits() & Input::Secondary) != 0 && B.Take(Act::Swap) && !B.Take(Act::Swap), "the pistol, told once");
	Tap();
	Check((B.Bits() & (Input::Secondary | Input::Weapon2)) == 0, "the long gun");
	B.bSecondGun = true;
	Tap();
	Check((B.Bits() & Input::Weapon2) != 0, "the second");
	Run(B, On({Key::Up}), 0.6);
	Check((B.Bits() & Input::Secondary) != 0, "held: straight to the pistol");
}

TEST(pad_layouts_are_whole_and_buttons_can_be_moved)
{
	for (int L = 0; L < Layouts; ++L)
	{
		for (int A = 1; A < static_cast<int>(Act::Count); ++A)
		{
			Check(KeyFor(static_cast<Act>(A), L) != Key::None, std::string(NameOf(static_cast<Act>(A))) + " is on a button in layout " + std::to_string(L));
		}
		for (const Line& One : LayoutOf(L))
		{
			int Same = 0;
			for (const Line& Other : LayoutOf(L))
			{
				Same += One.Which == Other.Which && One.By == Other.By ? 1 : 0;
			}
			Check(Same == 1 && One.Which != Key::Menu, "one thing for one press, and the menu button is the menu's");
		}
	}
	Check(KeyFor(Act::Melee, 1) == Key::Right && KeyFor(Act::Crouch, 1) == Key::R3, "the tactical one: the strike on the button, down on the stick");
	Check(KeyFor(Act::Fire, 2) == Key::R1 && KeyFor(Act::Fire, 3) == Key::L2, "bumpers; left hand");
	Buttons B;
	B.Set.Swap(Key::R2, Key::R1);
	Run(B, On({Key::R1}), Tick);
	Check((B.Bits() & Input::Fire) != 0 && (B.Bits() & Input::Grenade) == 0, "fire moved to the bumper");
	Run(B, 0, Tick);
	Run(B, On({Key::R2}), Tick);
	Check((B.Bits() & Input::Grenade) != 0, "and what was there to the trigger");
	B.Set.Swap(Key::R2, Key::Menu);
	Check(B.Set.Swapped[static_cast<size_t>(Key::Menu)] == static_cast<int>(Key::Menu), "the menu button cannot be given away");
	B.Set.Swapped[0] = 99;
	B.Set.Clean();
	Check(B.Set.Swapped == Options::Same(), "a broken saved set is put right");
	for (int I = 0; I < Keys; ++I)
	{
		Check(ByEngineName(EngineName(static_cast<Key>(I))) == static_cast<Key>(I), "the engine's names both ways");
	}
	Check(KindOf("DualSense Wireless Controller") == Kind::Shapes && KindOf("PS4 Wireless Controller") == Kind::Shapes, "shapes");
	Check(KindOf("Xbox Wireless Controller") == Kind::Letters && KindOf("XInputController") == Kind::Letters, "letters");
	Check(KindOf("ExtendedGamepad") == Kind::Plain && KindOf("") == Kind::Plain, "any other: places");
}

TEST(aim_help_slows_and_draws_a_little)
{
	const AimHelp::Numbers N;
	const double R = AimHelp::Ring(20.0, N);
	Check(R > N.MinDegrees && R < N.MaxDegrees, "at 20 m the ring is a body's width");
	Near(AimHelp::Slow(0.0, 20.0, N), N.Slow, "on them the look is slow");
	Near(AimHelp::Slow(3.0 * R, 20.0, N), 1.0, "well off them, all of it");
	Near(AimHelp::Slow(0.0, N.Reach + 1.0, N), 1.0, "too far: no help");
	Near(AimHelp::Slow(std::nan(""), 20.0, N), 1.0, "a bad number changes nothing");
	const AimHelp::Turn Off{2.0, -1.0};
	Near(AimHelp::Pull(Off, 20.0, true, true, false, Tick, N).Yaw, 1.0, "the sights coming up take half of the way");
	Check(AimHelp::Pull(Off, 20.0, false, false, true, Tick, N).Yaw == 0.0, "not aiming: nothing");
	Check(AimHelp::Pull({9.0, 0.0}, 20.0, true, true, true, Tick, N).Yaw == 0.0, "nor to one far off the crosshair");
	Check(AimHelp::Pull(Off, 20.0, false, true, false, Tick, N).Yaw == 0.0, "a pad left alone never turns");
	const double Small = AimHelp::Pull({1.0, 0.0}, 20.0, false, true, true, Tick, N).Yaw;
	Check(Small > 0.0 && Small < 0.1, "held, it follows slowly");
	Check(AimHelp::Pull({6.0, 0.0}, 5.0, false, true, true, 0.1, N).Yaw <= N.FollowMost * 0.1 + 1e-9, "and never faster than it may");
	Check(AimHelp::Pull(Off, N.Reach + 1.0, true, true, true, Tick, N).Yaw == 0.0, "too far: no pull");
}

TEST(feel_a_strong_knock_is_not_cut_short)
{
	using namespace Wow::Feel;
	Hands H;
	Check(H.Take(What::Kill, Level::Full, 1.0) && !H.Take(What::ShotRifle, Level::Full, 1.05), "a shot does not cut the kill's");
	Check(H.Take(What::Blast, Level::Full, 1.06), "a blast does");
	Check(H.Take(What::ShotRifle, Level::Full, 1.5), "and after it the shots are back");
	Check(!H.Take(What::Kill, Level::Off, 9.0), "switched off: nothing");
	const std::vector<Pulse> Full = Plan(What::Head, Level::Full), Light = Plan(What::Head, Level::Light);
	Check(Full.size() == 2 && Full[1].At > Full[0].For, "a head: two knocks with a pause");
	Check(Light[0].Sharp < Full[0].Sharp && Light[0].For < Full[0].For, "light: weaker and shorter");
	Check(ShotOf("shotgun", 0.4) == What::ShotHeavy && ShotOf("pistol", 0.6) == What::ShotPistol && ShotOf("rifle", 0.55) == What::ShotRifle && ShotOf("rifle", 2.0) == What::ShotHeavy, "by the weapon and its kick");
	Check(ShotStrength(0.5, true) < ShotStrength(0.5, false), "suppressed: softer");
	Check(FireTrigger("rifle", false) == Trigger{} && !(FireTrigger("rifle", true) == FireTrigger("shotgun", true)), "an empty weapon's trigger is loose");
	for (const char* Hold : {"rifle", "pistol", "shotgun", "marksman"})
	{
		for (const Trigger& T : {FireTrigger(Hold, true), AimTrigger(Hold)})
		{
			Check(T.Start >= 0 && T.End <= 9 && T.Start < T.End && T.From >= 0 && T.From <= T.To && T.To <= 8, "within what a trigger can do");
		}
	}
}

TEST(machine_each_gets_what_it_can_hold)
{
	using namespace Wow::Machine;
	const auto Pick = [](Family F, double Gb, double Gpu, double Cpu = 100.0, double Video = 0.0, double Inches = 0.0) { return Choose({F, Gb, Gpu, Cpu, Video, Inches}); };
	Check(Pick(Family::Phone, 3.6, 0.0) == Tier::PhoneLow, "a 4 GB phone");
	Check(Pick(Family::Phone, 7.4, 0.0) == Tier::PhoneHigh, "an 8 GB phone");
	Check(Pick(Family::Phone, 7.4, 12.0) == Tier::PhoneLow, "with a slow GPU all the same");
	Check(Pick(Family::Phone, 7.4, 60.0, 100.0, 0.0, 11.0) == Tier::Tablet && Pick(Family::Tablet, 2.8, 0.0) == Tier::PhoneLow, "tablets");
	Check(Pick(Family::Desktop, 32.0, 260.0, 190.0, 12.0) == Tier::PcEpic, "a strong PC");
	Check(Pick(Family::Desktop, 32.0, 260.0, 190.0, 6.0) == Tier::PcHigh, "short of video memory");
	Check(Pick(Family::Desktop, 8.0, 260.0, 190.0) == Tier::PcMiddle, "short of memory");
	Check(Pick(Family::Desktop, 16.0, 20.0) == Tier::PcLow && Pick(Family::Desktop, 16.0, 200.0, 30.0) == Tier::PcLow, "slow either way");
	Check(Pick(Family::Desktop, 0.0, 0.0, 0.0) == Tier::PcMiddle, "nothing known: the middle");
	Check(Pick(Family::Mac, 36.0, 250.0) == Tier::Mac && Pick(Family::Mac, 8.0, 90.0) == Tier::PcMiddle, "Macs");
	for (int I = 0; I < static_cast<int>(Tier::Count); ++I)
	{
		const Plan& P = PlanOf(static_cast<Tier>(I));
		Check(ByProfile(P.Profile) == static_cast<Tier>(I), "found by its profile");
		Check(P.Smallest < P.Largest && P.Largest <= 100.0 && (P.Fps == 30 || P.Fps == 60), "a plan that holds together");
	}
	Check(ByProfile("Android_Low") == Tier::PhoneLow && ByProfile("IOS_High") == Tier::PhoneHigh && ByProfile("WindowsEditor") == Tier::Count, "the engine's own names");
	const Plan& Phone = PlanOf(Tier::PhoneHigh);
	Check(Phone.bPlainCity && Phone.MapMb <= 1600, "a phone's map within its memory");
	Check(FpsNow(Phone, 0, 0, false) == 60 && FpsNow(Phone, 0, 2, false) == 30 && FpsNow(Phone, 0, 0, true) == 30 && FpsNow(Phone, 30, 0, false) == 30, "hot or saving: 30");
}

TEST(machine_is_fitted_by_what_a_frame_takes)
{
	using namespace Wow::Machine;
	const double Full = 1920.0 * 1080.0, Four = 3840.0 * 2160.0;
	const auto Holds = [](const Fitted& F, double Ms, double Pixels, double Out, double Fps) {
		const double Size = Out * F.Share * F.Share / 10000.0;
		return Ms * CostOf(F.Quality) * (0.4 + 0.6 * Size / Pixels) <= 1000.0 / Fps;
	};
	Check(Fit(18.7, Full, Full, 60.0, 3).Quality == 2, "the Mac this was measured on: high, a little under full size");
	Check(Fit(6.0, Full, Full, 60.0, 3).Quality == 3 && Fit(6.0, Full, Full, 60.0, 3).Share == 100.0, "three times as fast: ultra, full size");
	Check(Fit(6.0, Full, Full, 60.0, 1).Quality == 1, "held back by its memory");
	Check(Fit(70.0, Full, Full, 60.0, 3).Quality == 0 && Fit(400.0, Full, Full, 60.0, 3).Share == 50.0, "a slow one: low, never under half");
	Check(Fit(18.7, Full, Full, 30.0, 3).Quality == 3, "30 asked: more to look at");
	Check(Fit(0.0, 0.0, 0.0, 60.0, 3).Quality == 1, "nothing measured: the middle");
	Fitted Before{4, 100.0};
	for (double Ms = 3.0; Ms < 60.0; Ms += 0.5)
	{
		for (const double Out : {Full, Four})
		{
			const Fitted F = Fit(Ms, Full, Out, 60.0, 3);
			Check(F.Quality <= 3 && F.Share >= 50.0 && F.Share <= 100.0, "within what the page can show");
			Check(F.Quality == 0 || Holds(F, Ms, Full, Out, 60.0), "it holds what it promises");
		}
		const Fitted F = Fit(Ms, Full, Full, 60.0, 3);
		Check(F.Quality <= Before.Quality, "a slower machine never gets more");
		Before = F;
	}
	Check(MostFor({Family::Desktop, 32.0, 0.0, 0.0, 12.0, 0.0}) == 3 && MostFor({Family::Desktop, 32.0, 0.0, 0.0, 4.0, 0.0}) == 1 && MostFor({Family::Mac, 8.0}) == 1, "by memory");
}
