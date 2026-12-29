// World of Warriors: the player's keys (standard C++): actions with a default key each on the keyboard
// or mouse and on the gamepad, what the player changed them to, and what happens when two actions
// would share one; and the buttons he taps on and off instead of holding (aim, crouch, prone, lean).
// Keys are the engine's names ("LeftMouseButton", "Gamepad_FaceButton_Bottom"), only compared here.
#pragma once

#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace Wow::Keys
{

struct Slot
{
	std::string Action;
	std::string Default;
	// Actions of different places never clash: "" is the fight; "sheet", "talk" ... their own window.
	std::string Place;

	// The slot's own name in the saved settings.
	std::string Id() const { return Action + ":" + Default; }
};

inline bool IsPad(const std::string& Key) { return Key.rfind("Gamepad_", 0) == 0; }

class Bindings
{
public:
	explicit Bindings(std::vector<Slot> InSlots = {});

	const std::vector<Slot>& Slots() const { return All; }
	// The slot's key now (empty: none, the player gave its key away).
	std::string Key(const std::string& Id) const;
	// Whether the key may be bound at all: Escape opens the pause menu whatever is chosen, and a
	// keyboard slot takes no gamepad button, nor the other way.
	static bool Allowed(const Slot& S, const std::string& Key);
	// Gives `Key` to the slot. Every other slot of its place that had it is left with none, except
	// another key of the same action, which takes this slot's old one; their ids are returned.
	// Nothing changes (and nothing is returned) when the key is not allowed.
	std::vector<std::string> Bind(const std::string& Id, const std::string& Key);
	// Leaves the slot with no key.
	void Clear(const std::string& Id);
	void Reset();
	void Reset(const std::string& Id);
	// Only what differs from the defaults (saved), and back. Unknown slots and keys not allowed
	// are dropped, and a key two slots claim stays with the first.
	std::map<std::string, std::string> Changes() const;
	void Load(const std::map<std::string, std::string>& Saved);
	// Actions with no key left at all on the keyboard (shown in red).
	std::vector<std::string> Unbound() const;

private:
	const Slot* Find(const std::string& Id) const;
	std::vector<Slot> All;
	std::map<std::string, std::string> Now;
};

// Buttons tapped on and off instead of held. `Mask`: which ones (bits of Wow::Input).
class Toggles
{
public:
	// The buttons to send for those held down now; `Mask` may change between calls.
	uint32_t Step(uint32_t Held, uint32_t Mask);
	void Clear() { On = 0; }
	// Off, though it was not tapped again (a run ends when he stops).
	void Drop(uint32_t Which) { On &= ~Which; }
	uint32_t Latched() const { return On; }

private:
	uint32_t Was = 0;
	uint32_t On = 0;
};

}  // namespace Wow::Keys
