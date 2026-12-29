// World of Warriors: the phone's controls (standard C++), as the test bed's scenes/range/
// touch_controls.gd has them: a stick that rests at the bottom left and is taken from wherever the
// thumb lands, pushed past its ring to run and further still to lock the run; the rest of the screen
// turns the view, further for a fast swipe; and round buttons the player may move, size and fade one
// by one. Fingers in, buttons and a turn of the view out: what the
// server is then asked is the same input frame a keyboard makes.
// The screen here is the part between the notches: its height is 720 units on every phone.
#pragma once

#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace Wow::Touch
{

enum class Btn : int
{
	Fire, FireLeft, Aim, Jump, Crouch, Prone, Reload, Grenade, Kind, Swap, Fists, Use, Heal, Boost, NightVision,
	Eat, Drink, Pause, Map, View, Look, LeanLeft, LeanRight, Bag, Talk, Count, None = -1
};
constexpr int Buttons = static_cast<int>(Btn::Count);

struct Vec
{
	double X = 0.0;
	double Y = 0.0;
	Vec operator+(const Vec& O) const { return {X + O.X, Y + O.Y}; }
	Vec operator-(const Vec& O) const { return {X - O.X, Y - O.Y}; }
	Vec operator*(double K) const { return {X * K, Y * K}; }
	double Length() const;
};

struct Spot
{
	Btn Which;
	const char* Name;  // in the saved layout, the strings (touch.name_<name>) and the pictures
	double X, Y;       // its middle, in shares of the screen
	double Radius;     // at 720 units of height
	bool bExtra;       // shown only when the player asks for more buttons
};
// Every button where it starts, in the order they are looked for under a finger.
const std::vector<Spot>& Spots();
const Spot& SpotOf(Btn B);
Btn ByName(const std::string& Name);

// What the player changed of one button.
struct Changed
{
	double X = -1.0, Y = -1.0;  // below 0: where it starts
	double Size = 1.0;
	double Alpha = 1.0;
	bool Same() const { return X < 0.0 && Size == 1.0 && Alpha == 1.0; }
};
constexpr double SizeMin = 0.5, SizeMax = 1.6, AlphaMin = 0.2;
constexpr double InsideX = 0.03, InsideY = 0.04;  // a button's middle stays this far from the edges

struct Layout
{
	std::map<std::string, Changed> Own;
	bool operator==(const Layout& O) const;
	// "fire:0.5,0.6,1.2,0.8;aim:..." and back: what is not a button or not a number is dropped, and
	// everything is brought within its limits.
	std::string Save() const;
	static Layout Load(const std::string& Text);
};

enum class FireBy : int { Button, Itself, Aiming };  // the button; by itself on an enemy; the button aims too
enum class GyroWhen : int { Off, Aiming, Always };

struct Options
{
	double Size = 1.0;       // all the buttons, 0.7 .. 1.4
	double Opacity = 0.75;   // 0.3 .. 1
	double Look = 0.55, Aim = 0.55, Scope = 0.45, Firing = 0.85;  // how far a drag turns; shares of it aimed, scoped, firing
	double Swiftness = 0.5;  // how much further a fast swipe turns, 0 .. 1
	FireBy Fire = FireBy::Button;
	GyroWhen Gyro = GyroWhen::Off;
	double GyroSpeed = 1.0;  // 1: the view turns as far as the phone
	bool bLeftFire = true;
	bool bMore = false;
	bool bLeftHanded = false;  // everything mirrored: the stick on the right
	bool bHoldAim = false;     // aims while held instead of a tap on, a tap off
	Layout Places;
	void Clean();
};
// Low, medium, high: Look, Aim, Swiftness and Firing together. Which one they are now (-1: his own).
void Preset(Options& O, int Which);
int PresetOf(const Options& O);

// What there is to do now, told each frame by the game.
struct Now
{
	bool bOut = false;       // down for good, watching: only pause, map and voice
	bool bDriving = false;   // the stick, get out, map, view, pause
	int Drop = 0;            // 0 on the ground, 1 aboard, 2 falling, 3 under the canopy
	bool bCanLeave = false;  // the jump button is the way out of the plane, or opens the canopy
	bool bUse = false;       // something to use here
	bool bCanHeal = false, bCanBoost = false, bGoggles = false, bEat = false, bDrink = false;
	bool bSecondGun = false;
	bool bVoice = false;     // somebody to talk to
	bool bScoped = false;    // the eye at a magnifying scope
	bool bMapOpen = false;
	bool bOnEnemy = false;   // the crosshair on an enemy in plain sight (for FireBy::Itself)
	bool bLife = false;      // the mode with food and a sheet
};

// View turns, degrees: X to the right, Y up.
constexpr double LookPerUnit = 0.0042 * 57.29577951308232;
constexpr double SwiftFrom = 250.0, SwiftFull = 1800.0, SwiftMost = 2.5;  // units a second
constexpr double GyroStill = 1.72;  // degrees a second: a still hand, the sensor's own drift
double SwiftGain(double UnitsPerSecond, double Swiftness);
// `RightAxis`, `UpAxis`: the phone's turning about the screen's own axes, degrees a second.
Vec GyroTurn(double RightAxis, double UpAxis, double Dt, const Options& O, bool bAiming);

// From the height of the glass, millimetres (0: not known).
double FitFor(double Millimetres);

constexpr double StickRadius = 95.0, StickKnob = 36.0;
constexpr double StickX = 0.15, StickY = 0.72;        // where it rests, shares of the screen
constexpr double RunPast = 1.35, LockPast = 2.5;  // up, in ring radii
constexpr double StickPart = 0.45;                    // this much of the screen's side takes the stick
constexpr double PressSeconds = 0.17;                 // a button's give after a tap
constexpr double DropSize = 1.45;                     // the jump button while it is the way out

class Pad
{
public:
	Options Set;
	Now Is;
	bool bEditing = false;   // laying the buttons out: a finger drags what it lands on, nothing else
	Layout Draft;            // where they are meanwhile
	Btn Picked = Btn::None;
	// How large 720 units are to a thumb: 1 on a phone, less on a tablet (FitFor), where the buttons keep
	// to the corners the thumbs reach instead of growing with the glass.
	double Fit = 1.0;

	// The screen between the notches, in its own units (height 720), and time in seconds.
	void Resize(double Width) { W = Width > 1.0 ? Width : 1.0; }
	double Width() const { return W; }

	// True when the finger was taken (always, but for a tap `bTaken` elsewhere: the caller asks its own
	// parts first).
	void Down(int Finger, Vec At, double Time);
	void Move(int Finger, Vec At, double Time);
	void Up(int Finger, Vec At, double Time);
	// Every finger gone at once (a call, a menu): nothing is left running by itself.
	void ReleaseAll();

	// This frame's buttons (Wow::Input bits) and levels; a tap counts once however short.
	uint32_t TakeButtons();
	Vec TakeLook();
	Vec TakeFreeLook();
	// The buttons that are no part of the fight, each once per press.
	bool TakePress(Btn B);
	bool IsTalking() const { return bTalking; }
	bool IsFreeLooking() const { return bFreeLook; }

	Vec Stick() const { return Moved; }   // X right, Y back, -1 .. 1
	Vec StickAt() const;                  // its ring's middle now
	bool HasThumb() const { return StickFinger >= 0; }
	bool IsRunning() const { return bRun; }
	bool IsOverLock() const { return bOverLock; }
	bool IsLocked() const { return bLocked; }

	bool Aiming() const { return bAim; }
	bool Crouching() const { return bCrouch; }
	bool Lying() const { return bProne; }
	int Leaning() const { return Lean; }
	bool HoldsPistol() const { return bPistol; }
	bool HoldsSecond() const { return bSecond; }
	int Gun() const { return bPistol ? 1 : (bSecond ? 2 : 0); }
	void HoldGun(int Which) { bPistol = Which == 1; bSecond = Which == 2; }
	// Whether a finger rests on it.
	bool IsDown(Btn B) const;
	bool GrenadeReady() const { return bReady; }
	int ThrowKind() const { return Kind; }  // 0 frag, 1 smoke, 2 stun
	bool IsFiring() const { return bFire; }
	// The body changed otherwise (stood up by itself, a weapon picked up by its slot): follow it.
	void Follow(bool bIsCrouched, bool bIsProne, bool bIsPistol);

	bool Shows(Btn B) const;
	bool Lit(Btn B) const;
	Vec Where(Btn B) const;
	double Radius(Btn B) const;
	double Alpha(Btn B) const;
	double Give(Btn B, double Time) const;  // 1 as the thumb lands .. 0 when it is back
	Btn At(Vec Point) const;
	int Fingers() const { return static_cast<int>(Held.size()) + (StickFinger >= 0 ? 1 : 0); }

private:
	Vec Home() const;
	Vec Reach(double X, double Y) const;
	const Changed* OwnOf(Btn B) const;
	void Press(Btn B, double Time);
	void Turn(int Finger, Vec By, double Time);
	double Mirror(double X) const { return Set.bLeftHanded ? 1.0 - X : X; }

	double W = 1280.0;
	struct Finger
	{
		Btn On = Btn::None;
		Vec Last;
		double At = 0.0;
		Vec Grip;  // (the layout screen: from the finger to the button's middle)
	};
	std::map<int, Finger> Held;
	int StickFinger = -1;
	Vec StickFrom, Moved;
	bool bRun = false, bOverLock = false, bLocked = false;
	Vec Look, Free;
	bool bFreeLook = false, bTalking = false;
	bool bFire = false, bFireTap = false, bCook = false, bCookTap = false, bReady = false;
	bool bAim = false, bCrouch = false, bProne = false, bPistol = false, bSecond = false;
	int Lean = 0, Kind = 0;
	uint32_t Taps = 0;               // rule bits pressed since the last frame
	uint32_t Holding = 0;            // rule bits of buttons that work while held (heal, use, boost)
	uint32_t Presses = 0;            // the other buttons, by Btn
	double PressedAt[Buttons] = {};
	bool bPressed[Buttons] = {};
};

}  // namespace Wow::Touch
