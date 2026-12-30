// The phone's controls: the stick with its run and its lock, a swipe's turn, taps shorter than a
// frame, fingers told apart, the buttons moved and kept, the phone's own turning.
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "../Source/WorldOfWarriors/Rules/WowTouch.h"
#include "harness.h"

using namespace Wow;
using namespace Wow::Touch;

namespace
{
Pad Phone()
{
	Pad P;
	P.Resize(1560.0);  // (a 19.5:9 phone)
	P.Is.bVoice = P.Is.bUse = P.Is.bCanHeal = P.Is.bCanBoost = true;
	return P;
}
constexpr Vec Open{1000.0, 250.0};  // nothing there but the view
}

TEST(touch_every_button_has_its_place_and_none_lies_on_another)
{
	Check(Spots().size() == static_cast<size_t>(Buttons), "a place for each");
	for (int I = 0; I < Buttons; ++I)
	{
		Check(static_cast<int>(Spots()[static_cast<size_t>(I)].Which) == I, "in the enum's order");
		Check(ByName(Spots()[static_cast<size_t>(I)].Name) == static_cast<Btn>(I), "found by its name");
	}
	// On every shape of screen, a 4:3 tablet to a long phone, with every button on.
	for (const double W : {960.0, 1080.0, 1280.0, 1560.0, 1680.0})
	{
		Pad P;
		P.Resize(W);
		P.bEditing = true;
		for (int I = 0; I < Buttons; ++I)
		{
			const Btn A = static_cast<Btn>(I);
			Check(P.Where(A).X - P.Radius(A) >= 0.0 && P.Where(A).X + P.Radius(A) <= W && P.Where(A).Y - P.Radius(A) >= 0.0 && P.Where(A).Y + P.Radius(A) <= 720.0,
				std::string(SpotOf(A).Name) + " is wholly on the screen");
			for (int J = I + 1; J < Buttons; ++J)
			{
				const Btn B = static_cast<Btn>(J);
				Check((P.Where(A) - P.Where(B)).Length() > (P.Radius(A) + P.Radius(B)) * (W < 1100.0 ? 0.8 : 0.93),
					std::string(SpotOf(A).Name) + " and " + SpotOf(B).Name + " are apart at " + std::to_string(static_cast<int>(W)));
			}
		}
	}
}

TEST(touch_a_tablet_keeps_the_buttons_under_the_thumbs)
{
	Near(FitFor(0.0), 1.0, "not known: as a phone");
	Near(FitFor(65.0), 1.0, "a phone");
	Near(FitFor(160.0), 0.5, "an 11 inch tablet: half the share of the glass, as large in the hand");
	Pad P;
	P.Resize(1030.0);
	P.Fit = 0.5;
	Check(P.Where(Btn::Fire).X > 1030.0 * 0.9 && P.Where(Btn::Fire).Y > 720.0 * 0.75 && P.StickAt().X < 100.0, "in the corners");
	Near(P.Radius(Btn::Fire), 35.0, "smaller on it");
	P.bEditing = true;
	for (int I = 0; I < Buttons; ++I)
	{
		for (int J = I + 1; J < Buttons; ++J)
		{
			const Btn A = static_cast<Btn>(I), B = static_cast<Btn>(J);
			Check((P.Where(A) - P.Where(B)).Length() > (P.Radius(A) + P.Radius(B)) * 0.8, std::string(SpotOf(A).Name) + " and " + SpotOf(B).Name + " are apart on it");
		}
	}
	P.bEditing = false;
	P.Down(1, {80.0, 600.0}, 0.0);
	P.Move(1, {80.0 + StickRadius * 0.5, 600.0}, 0.1);
	Near(P.Stick().X, 1.0, "and the stick's way is as short in the hand");
}

TEST(touch_stick_walks_runs_and_locks)
{
	Pad P = Phone();
	const Vec From{230.0, 520.0};
	P.Down(1, From, 0.0);
	Check(P.HasThumb() && P.StickAt().X == From.X, "the stick is taken from where the thumb lands");
	P.Move(1, From + Vec{StickRadius * 0.5, 0.0}, 0.02);
	Near(P.Stick().X, 0.5, "half way right");
	P.Move(1, From + Vec{0.0, -StickRadius}, 0.04);
	Near(P.Stick().Y, -1.0, "all the way ahead");
	Check((P.TakeButtons() & Input::Sprint) == 0, "a full push is a jog");
	P.Move(1, From + Vec{0.0, -StickRadius * 1.5}, 0.06);
	Check((P.TakeButtons() & Input::Sprint) != 0, "well past the ring: running");
	Near(P.Stick().Y, -1.0, "and never past 1");
	P.Up(1, From + Vec{0.0, -StickRadius * 1.5}, 0.08);
	Check(!P.IsLocked() && P.Stick().Y == 0.0, "let go there, he stops");
	P.Down(1, From, 1.0);
	P.Move(1, From + Vec{0.0, -StickRadius * 2.7}, 1.02);
	Check(P.IsOverLock(), "over the lock");
	P.Up(1, From, 1.04);
	Check(P.IsLocked() && P.Stick().Y == -1.0 && (P.TakeButtons() & Input::Sprint) != 0, "let go over the lock: running on");
	P.Down(2, From, 1.5);
	Check(!P.IsLocked() && P.Stick().Y == 0.0, "the stick touched again: the lock is off");
}

TEST(touch_view_turns_with_a_drag_further_with_a_flick)
{
	Pad P = Phone();
	const auto Swipe = [&P](int N, double Step) {
		P.Down(3, Open, 0.0);
		for (int I = 1; I <= N; ++I)
		{
			P.Move(3, Open + Vec{Step * I, 0.0}, I / 60.0);
		}
		P.Up(3, Open, 1.0);
		return P.TakeLook();
	};
	const Vec Slow = Swipe(60, 4.0), Flick = Swipe(3, 80.0);
	Near(Slow.X, 240.0 * LookPerUnit * 0.55, "a slow drag turns as far as it is long, to the right");
	Check(Flick.X > Slow.X * 1.8, "a flick over the same way turns further");
	Check(P.TakeLook().X == 0.0, "taken once");
	Near(SwiftGain(100.0, 1.0), 1.0, "slow: no gain");
	Near(SwiftGain(9000.0, 0.5), 1.0 + SwiftMost * 0.5, "the most at the default setting");
	// Aimed and firing, their own shares.
	P.Down(1, P.Where(Btn::Aim), 2.0);
	P.Up(1, P.Where(Btn::Aim), 2.05);
	Check(P.Aiming(), "a tap aims");
	Near(Swipe(60, 4.0).X, Slow.X * 0.55, "aimed: a share of it");
	P.Down(1, P.Where(Btn::Fire), 3.0);
	P.Move(1, P.Where(Btn::Fire) + Vec{0.0, 40.0}, 3.5);
	Check(P.TakeLook().Y < 0.0, "the thumb on the fire button turns the view too (down)");
	Check(P.TakeButtons() == (Input::Fire | Input::Aim), "and fires, aimed");
	P.Up(1, P.Where(Btn::Fire), 3.6);
	Check(P.TakeButtons() == Input::Aim, "until it is let go");
}

TEST(touch_a_tap_between_two_frames_counts_once)
{
	Pad P = Phone();
	P.Down(1, P.Where(Btn::Fire), 0.0);
	P.Up(1, P.Where(Btn::Fire), 0.004);
	Check((P.TakeButtons() & Input::Fire) != 0, "a shot from a tap shorter than a frame");
	Check((P.TakeButtons() & Input::Fire) == 0, "and only one");
	P.Down(1, P.Where(Btn::Reload), 1.0);
	Check((P.TakeButtons() & Input::Reload) != 0 && (P.TakeButtons() & Input::Reload) == 0, "a reload once a press, held or not");
	P.Up(1, P.Where(Btn::Reload), 1.2);
	P.Down(1, P.Where(Btn::Use), 2.0);
	P.TakeButtons();
	Check((P.TakeButtons() & Input::Use) != 0, "use works while it is held (a charge is set so)");
	P.Up(1, P.Where(Btn::Use), 2.5);
	Check((P.TakeButtons() & Input::Use) == 0, "and stops with it");
	P.Down(1, P.Where(Btn::Pause), 3.0);
	P.Up(1, P.Where(Btn::Pause), 3.01);
	Check(P.TakePress(Btn::Pause) && !P.TakePress(Btn::Pause) && P.TakeButtons() == 0, "the menu's button is told once, and is no part of the fight");
}

TEST(touch_four_fingers_at_once)
{
	Pad P = Phone();
	const Vec Stick{230.0, 520.0};
	P.Down(0, Stick, 0.0);
	P.Down(1, P.Where(Btn::Fire), 0.0);
	P.Down(2, P.Where(Btn::Aim), 0.0);
	P.Down(3, Open, 0.0);
	P.Move(0, Stick + Vec{0.0, -90.0}, 0.02);
	P.Move(3, Open + Vec{50.0, 0.0}, 0.02);
	const uint32_t B = P.TakeButtons();
	Check(P.Fingers() == 4 && P.Stick().Y < -0.9 && P.TakeLook().X > 0.0 && B == (Input::Fire | Input::Aim), "walks, fires, aims and turns together");
	P.Down(4, P.Where(Btn::FireLeft), 0.03);
	P.Up(1, P.Where(Btn::Fire), 0.04);
	Check((P.TakeButtons() & Input::Fire) != 0, "the left button holds the fire on");
	P.ReleaseAll();
	Check(P.Fingers() == 0 && (P.TakeButtons() & Input::Fire) == 0 && P.Stick().Y == 0.0, "a call comes in: everything is let go");
}

TEST(touch_grenade_stances_lean_and_weapons)
{
	Pad P = Phone();
	const auto Tap = [&P](Btn B) { P.Down(1, P.Where(B), 0.0); P.Up(1, P.Where(B), 0.01); };
	Check(!P.Shows(Btn::Kind), "the kind to throw shows with one in hand");
	Tap(Btn::Grenade);
	Check(P.GrenadeReady() && P.Shows(Btn::Kind) && P.TakeButtons() == 0, "taken in hand, not yet pulled");
	Tap(Btn::Kind);
	P.Down(1, P.Where(Btn::Fire), 1.0);
	Check(P.TakeButtons() == (Input::Grenade | Input::Smoke), "the fire button cooks it, the kind chosen");
	P.Up(1, P.Where(Btn::Fire), 2.0);
	Check((P.TakeButtons() & Input::Grenade) == 0 && !P.GrenadeReady(), "let go: thrown, the weapon back");
	Tap(Btn::Crouch);
	Check(P.TakeButtons() == Input::Crouch, "crouched");
	Tap(Btn::Prone);
	Check(P.TakeButtons() == Input::Prone, "then lying, not both");
	Tap(Btn::Prone);
	Tap(Btn::LeanLeft);
	Check(P.TakeButtons() == Input::LeanLeft, "leaning");
	Tap(Btn::LeanRight);
	Check(P.TakeButtons() == Input::LeanRight, "the other way");
	Tap(Btn::LeanRight);
	Tap(Btn::Swap);
	Check(P.TakeButtons() == Input::Secondary, "the pistol");
	Tap(Btn::Swap);
	Check(P.TakeButtons() == 0, "the long gun again");
	P.Is.bSecondGun = true;
	Tap(Btn::Swap);
	Check(P.TakeButtons() == Input::Weapon2, "with a second one carried, that first");
	P.Follow(false, false, true);
	Check(P.TakeButtons() == Input::Secondary, "and it follows the body when that changed by itself");
}

TEST(touch_fire_ways)
{
	Pad P = Phone();
	P.Is.bOnEnemy = true;
	Check(P.TakeButtons() == 0, "by the button: never by itself");
	P.Set.Fire = FireBy::Itself;
	Check(P.TakeButtons() == Input::Fire, "by itself on an enemy");
	P.Is.bOnEnemy = false;
	Check(P.TakeButtons() == 0, "and off them it stops");
	P.Set.Fire = FireBy::Aiming;
	P.Down(1, P.Where(Btn::Fire), 0.0);
	Check(P.TakeButtons() == (Input::Fire | Input::Aim), "or the button aims as it fires");
	P.Up(1, P.Where(Btn::Fire), 0.1);
	P.Set.bHoldAim = true;
	P.Down(1, P.Where(Btn::Aim), 1.0);
	Check(P.Aiming(), "aim, held");
	P.Up(1, P.Where(Btn::Aim), 1.5);
	Check(!P.Aiming(), "and let go");
}

TEST(touch_left_handed_is_the_mirror)
{
	Pad P = Phone();
	const Vec Fire = P.Where(Btn::Fire), Home = P.StickAt();
	P.Set.bLeftHanded = true;
	Near(P.Where(Btn::Fire).X, P.Width() - Fire.X, "the fire button on the other side");
	Near(P.StickAt().X, P.Width() - Home.X, "and the stick");
	P.Down(1, {P.Width() - 230.0, 520.0}, 0.0);
	Check(P.HasThumb(), "taken by the right thumb");
}

TEST(touch_layout_moved_and_kept)
{
	Pad P = Phone();
	P.bEditing = true;
	P.Down(1, P.Where(Btn::Jump), 0.0);
	Check(P.Picked == Btn::Jump, "the button touched is the one picked");
	P.Move(1, {780.0, 300.0}, 0.1);
	P.Up(1, {780.0, 300.0}, 0.2);
	Near(P.Where(Btn::Jump).X, 780.0, "dragged there");
	Check(P.TakeButtons() == 0, "and nobody jumped");
	P.Draft.Own["jump"].Size = 1.3;
	P.Draft.Own["jump"].Alpha = 0.4;
	const Layout Back = Layout::Load(P.Draft.Save());
	Check(Back == P.Draft, "kept and read back the same");
	P.Set.Places = Back;
	P.bEditing = false;
	Near(P.Where(Btn::Jump).X, 780.0, "and it stands there in play");
	Near(P.Radius(Btn::Jump), 40.0 * 1.3, "at its own size");
	Near(P.Alpha(Btn::Jump), 0.75 * 0.4, "at its own strength");
	P.Resize(1280.0);
	Near(P.Where(Btn::Jump).X, 640.0, "at the same share of another screen");
	// Broken or hostile text.
	const Layout Odd = Layout::Load("fire:0.5,0.5,9,0;nobody:0.1,0.1,1,1;aim:nan,0.2,1,1;crouch:0.2;;prone:5,-3,1,1;jump:9,9,1,1");
	Check(Odd.Own.size() == 3 && Odd.Own.count("fire") == 1 && Odd.Own.count("jump") == 1, "what is no button or no number is dropped");
	Near(Odd.Own.at("fire").Size, SizeMax, "within the limits");
	Near(Odd.Own.at("jump").X, 1.0 - InsideX, "on the screen");
	Check(Odd.Own.at("prone").X < 0.0, "half a place is none");
}

TEST(touch_shows_only_what_can_be_done)
{
	Pad P = Phone();
	P.Is.bUse = P.Is.bCanHeal = false;
	Check(!P.Shows(Btn::Use) && !P.Shows(Btn::Heal) && P.Shows(Btn::Fire), "nothing to use, nothing to heal");
	Check(P.At(P.Where(Btn::Use)) == Btn::None, "and no tap there does it");
	Check(!P.Shows(Btn::View), "the extras wait to be asked for");
	P.Is.Drop = 1;
	Check(!P.Shows(Btn::Jump) && !P.Shows(Btn::Fire), "aboard: no weapon, no way out yet");
	P.Down(1, {230.0, 520.0}, 0.0);
	Check(!P.HasThumb(), "and no walking");
	P.Up(1, {230.0, 520.0}, 0.0);
	P.Is.bCanLeave = true;
	Check(P.Shows(Btn::Jump) && P.Radius(Btn::Jump) > 55.0, "the door open: a big jump button");
	P.Is.Drop = 0;
	P.Is.bOut = true;
	Check(P.Shows(Btn::Pause) && !P.Shows(Btn::Fire) && !P.Shows(Btn::Use), "out of the fight: only the menu, the map, the voice");
	P.Is.bOut = false;
	P.Is.bMapOpen = true;
	Check(!P.Shows(Btn::Fire), "nothing over the open map");
}

TEST(touch_the_phone_turned_in_the_hands)
{
	Options O;
	Check(GyroTurn(50.0, 50.0, 0.1, O, true).X == 0.0, "off: nothing");
	O.Gyro = GyroWhen::Aiming;
	Check(GyroTurn(50.0, 50.0, 0.1, O, false).X == 0.0, "while aiming, not aiming: nothing");
	Near(GyroTurn(0.0, 30.0, 0.1, O, true).X, -3.0, "turned three degrees left, the view too");
	Near(GyroTurn(30.0, 0.0, 0.1, O, true).Y, 3.0, "its top tilted to the face: up");
	Check(GyroTurn(1.0, 1.0, 0.1, O, true).X == 0.0, "a still hand's drift is nothing");
	Check(GyroTurn(std::nan(""), 90.0, 0.1, O, true).X == 0.0, "nor is a broken sensor");
	Options P;
	Check(PresetOf(P) == 1, "the defaults are the middle preset");
	Preset(P, 2);
	Check(PresetOf(P) == 2 && P.Look > 0.8, "the high one");
	P.Look = 0.6;
	Check(PresetOf(P) == -1, "moved by hand: his own");
	P.Look = std::nan("");
	P.Size = 90.0;
	P.Clean();
	Check(P.Look == 0.55 && P.Size == 1.4, "a broken saved number is put right");
}
