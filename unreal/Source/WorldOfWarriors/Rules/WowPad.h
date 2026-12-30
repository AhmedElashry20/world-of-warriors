// World of Warriors: the gamepad (standard C++): what a stick's push means once its play in the
// middle and its worn rim are taken off and the player's curve is laid over it; how fast it turns
// the view (degrees a second, whatever the frame rate, a little faster after a moment held at the
// rim); and what each button does, tapped, held, or pressed while aiming, in the layouts the player
// can choose from. Buttons in, the same input frame's bits out as a keyboard's.
#pragma once

#include <array>
#include <cstdint>
#include <string>
#include <vector>

namespace Wow::Pads
{

struct Push
{
	double X = 0.0;  // right
	double Y = 0.0;  // up (forward)
};

enum class Curve : int { Straight, Eased, Swift, Count };  // even; fine in the middle; fine in the middle, quick at the end

struct StickSet
{
	double Inner = 0.12;  // the play in the middle, a share of the way out
	double Outer = 0.05;  // the rim a worn stick no longer reaches
	Curve Shape = Curve::Eased;
	void Clean();
};
// The push after the dead zones and the curve: 0 inside the inner one, 1 from the outer one on, its
// direction kept (a round zone, not a cross: no sticking to the axes).
Push Shape(Push Raw, const StickSet& S);

struct LookSet
{
	double Yaw = 170.0;    // degrees a second at the rim
	double Pitch = 105.0;
	double Aim = 0.55;     // shares of it aimed, and through a scope
	double Scope = 0.35;
	double Rush = 0.45;    // this much faster once held at the rim (0: never)
	bool bInvert = false;
	void Clean();
};

class Looker
{
public:
	static constexpr double RushAfter = 0.12;  // seconds at the rim before it begins
	static constexpr double RushOver = 0.35;   // seconds until it is all there
	static constexpr double RushAt = 0.95;     // the push that counts as the rim
	// Degrees to turn this frame: X to the right, Y up. `Shaped`: after Shape. `Ads` 0 .. 1.
	Push Step(Push Shaped, const LookSet& L, double Ads, bool bScoped, double Dt);
	void Reset() { AtRim = 0.0; }

private:
	double AtRim = 0.0;
};

// The buttons by their place on the pad.
enum class Key : int { Down, Right, Left, Up, L1, R1, L2, R2, L3, R3, PadUp, PadDown, PadLeft, PadRight, View, Menu, Count, None = -1 };
constexpr int Keys = static_cast<int>(Key::Count);
const char* EngineName(Key K);  // "Gamepad_FaceButton_Bottom" ...
Key ByEngineName(const std::string& Name);

enum class Act : int
{
	None, Jump, Crouch, Prone, Reload, Use, Swap, Pistol, Aim, Fire, Grenade, Tactical, Kind, Sprint, Melee, LeanLeft, LeanRight,
	Heal, Boost, Goggles, Eat, Drink, Sheet, Map, View, Count
};
const char* NameOf(Act A);

enum class How : int { Press, Tap, Hold, Aimed };  // while down; let go soon; down for a while; pressed while aiming

struct Line
{
	Key Which;
	How By;
	Act Does;
};
// Standard; the strike under the right thumb's own button and crouch on the stick; triggers and
// bumpers changed over; one for playing with the left hand's thumb on the buttons.
constexpr int Layouts = 4;
const std::vector<Line>& LayoutOf(int Which);
// The button an act is on in a layout (None: not there) and how it is pressed.
Key KeyFor(Act A, int LayoutIndex, How* By = nullptr);

struct Options
{
	StickSet Move{0.14, 0.05, Curve::Straight};
	StickSet Look{0.12, 0.05, Curve::Eased};
	LookSet Turn;
	double TriggerAt = 0.25;   // how far a trigger is pulled before it counts
	int Layout = 0;
	bool bSticksSwapped = false;
	bool bToggleAim = false;
	bool bToggleCrouch = true;
	bool bToggleSprint = true;  // on until the stick is let go
	bool bToggleLean = true;
	bool bAutoSprint = false;   // runs with the stick pushed right out
	// Which button of the pad stands in for each (the player's own changes; a permutation).
	std::array<int, static_cast<std::size_t>(Key::Count)> Swapped = Same();
	static std::array<int, static_cast<std::size_t>(Key::Count)> Same();
	// Puts what `Logical` does under the button `Pressed`, and the other way round.
	void Swap(Key Logical, Key Pressed);
	void Clean();
};

class Buttons
{
public:
	static constexpr double HoldSeconds = 0.32;
	Options Set;
	bool bSecondGun = false;  // a second long gun is carried
	bool bInAir = false;      // from the plane to the ground: no stances

	// `Down`: the pad's buttons held now, bit per Key. `Forward`: the move stick's push ahead, -1 .. 1.
	void Step(uint32_t Down, double Forward, double Dt);
	// The input frame's bits now (Wow::Input).
	uint32_t Bits() const { return Now; }
	// The acts that are no part of the frame (Swap .. View), each once per press.
	bool Take(Act A);
	// Whether a button is down that does it (the score table, shown while its button is held).
	bool Holds(Act A) const;
	bool Aiming() const { return bAim; }
	bool HoldsPistol() const { return bPistol; }
	// The gun in the hands: 0 the long one, 1 the pistol, 2 the second long one. Told from outside when the
	// keyboard or the server changed it.
	int Gun() const { return bPistol ? 1 : (bSecond ? 2 : 0); }
	void HoldGun(int Which) { bPistol = Which == 1; bSecond = Which == 2; }
	int ThrowKind() const { return Kind; }  // 1 smoke, 2 stun: the left bumper's
	// The body changed otherwise: follow it.
	void Follow(bool bIsCrouched, bool bIsProne, bool bIsPistol);
	void ReleaseAll();

private:
	void Begin(Act A);
	void End(Act A);
	uint32_t Was = 0;
	uint32_t Now = 0;
	std::array<double, static_cast<std::size_t>(Key::Count)> For{};
	std::array<Act, static_cast<std::size_t>(Key::Count)> Doing{};  // what each held button is doing
	uint32_t Taps = 0;
	uint32_t Holding = 0;
	uint32_t Presses = 0;
	bool bAim = false, bSprint = false, bCrouch = false, bProne = false, bPistol = false, bSecond = false;
	int Lean = 0, Kind = 1;
};

// ---- Which pad it is, for the pictures on the screen ----
enum class Kind : int { Letters, Shapes, Plain };
// By what the system calls the device ("DualSense Wireless Controller", "Xbox One" ...).
Kind KindOf(const std::string& Device);

}  // namespace Wow::Pads
