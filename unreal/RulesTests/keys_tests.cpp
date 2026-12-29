// The player's keys: changing them, two actions wanting one, what is saved; and the taps.
#include "../Source/WorldOfWarriors/Rules/WowCombat.h"
#include "../Source/WorldOfWarriors/Rules/WowKeys.h"
#include "harness.h"

using namespace Wow;

namespace
{
	Keys::Bindings Some()
	{
		return Keys::Bindings({{"Jump", "SpaceBar", ""}, {"Jump", "Gamepad_FaceButton_Bottom", ""}, {"Use", "F", ""}, {"Reload", "R", ""}, {"Reload", "T", ""},
			{"Eat", "Gamepad_DPad_Up", ""}, {"SheetUp", "Gamepad_DPad_Up", "sheet"}});
	}
}

TEST(keys_bind_and_clash)
{
	Keys::Bindings B = Some();
	Eq(B.Key("Jump:SpaceBar"), "SpaceBar", "the default");
	Check(B.Bind("Jump:SpaceBar", "V").empty(), "a free key: nobody loses");
	Eq(B.Key("Jump:SpaceBar"), "V", "bound");
	const auto Lost = B.Bind("Use:F", "R");
	Check(Lost.size() == 1 && Lost[0] == "Reload:R", "reload loses its key");
	Eq(B.Key("Reload:R"), "", "and has none there");
	Check(B.Unbound().empty(), "but it has its other key");
	B.Bind("Jump:SpaceBar", "T");
	Check(B.Unbound().size() == 1 && B.Unbound()[0] == "Reload", "with neither it is told");
	Check(B.Bind("Use:F", "Escape").empty() && B.Key("Use:F") == "R", "Escape is the menu's");
	Check(B.Bind("Use:F", "Gamepad_FaceButton_Top").empty() && B.Key("Use:F") == "R", "no gamepad button on a keyboard slot");
	Check(B.Bind("Eat:Gamepad_DPad_Up", "Gamepad_DPad_Down").empty(), "another window's key is no clash");
	B.Reset();
	Check(B.Changes().empty(), "reset: nothing to save");
	// The action's two keys swap rather than one being lost.
	B.Bind("Reload:R", "T");
	Eq(B.Key("Reload:T"), "R", "an action's own two keys swap");
}

TEST(keys_saved)
{
	Keys::Bindings B = Some();
	B.Bind("Use:F", "E");
	B.Bind("Reload:R", "F");
	const auto Saved = B.Changes();
	Check(Saved.size() == 2, "only what changed is saved");
	Keys::Bindings C = Some();
	C.Load(Saved);
	Eq(C.Key("Use:F"), "E", "read back");
	Eq(C.Key("Reload:R"), "F", "read back too");
	C.Load({{"Use:F", "R"}, {"Gone:Q", "X"}, {"Jump:SpaceBar", "Gamepad_FaceButton_Top"}});
	Eq(C.Key("Use:F"), "R", "the player's choice keeps the key");
	Eq(C.Key("Reload:R"), "", "over another's default");
	Eq(C.Key("Jump:SpaceBar"), "SpaceBar", "a key not allowed is dropped");
	Eq(C.Key("SheetUp:Gamepad_DPad_Up"), "Gamepad_DPad_Up", "places apart");
}

TEST(keys_taps)
{
	Keys::Toggles T;
	const uint32_t Mask = Input::Aim | Input::Crouch | Input::Prone | Input::LeanLeft | Input::LeanRight;
	Check(T.Step(Input::Aim | Input::Fire, Mask) == (Input::Aim | Input::Fire), "tapped: on");
	Check(T.Step(Input::Fire, Mask) == (Input::Aim | Input::Fire), "let go: stays");
	Check(T.Step(Input::Aim, Mask) == 0, "tapped again: off");
	T.Step(0, Mask);
	T.Step(Input::Crouch, Mask);
	T.Step(0, Mask);
	Check(T.Step(Input::Prone, Mask) == Input::Prone, "lying down ends the crouch");
	T.Step(0, Mask);
	T.Step(Input::LeanLeft, Mask);
	T.Step(0, Mask);
	Check(T.Step(Input::LeanRight, Mask) == (Input::Prone | Input::LeanRight), "one lean at a time");
	T.Step(0, Mask);
	Check(T.Step(Input::Sprint, Mask) == Input::Sprint, "running ends them");
	T.Step(0, Mask);
	T.Step(Input::Crouch, Mask);
	T.Drop(Input::Crouch);
	Check(T.Step(Input::Crouch, Mask) == 0, "dropped, and not tapped anew while still held");
	T.Step(0, Mask);
	T.Step(Input::Crouch, Mask);
	Check(T.Step(0, 0) == 0, "set back to hold: nothing stays");
	Check(T.Step(Input::Crouch, 0) == Input::Crouch, "and it is held");
}

TEST(keys_cleared)
{
	Keys::Bindings K({{"Use", "F", ""}, {"Reload", "R", ""}});
	K.Clear("Use:F");
	Eq(K.Key("Use:F"), "", "no key");
	Check(K.Unbound().size() == 1, "and told so");
	Keys::Bindings Again({{"Use", "F", ""}, {"Reload", "R", ""}});
	Again.Load(K.Changes());
	Eq(Again.Key("Use:F"), "", "kept in the settings");
	K.Reset("Use:F");
	Eq(K.Key("Use:F"), "F", "and back");
}
