class_name InputSetup
extends RefCounted
## Default input bindings, registered at startup. Physical key codes are used so WASD stays in
## the same place on Arabic and other keyboard layouts. Kept as data so a remapping screen can
## edit it later.

const ACTIONS := {
	"move_forward": [{"key": KEY_W}, {"key": KEY_UP}, {"axis": JOY_AXIS_LEFT_Y, "dir": -1.0}],
	"move_back": [{"key": KEY_S}, {"key": KEY_DOWN}, {"axis": JOY_AXIS_LEFT_Y, "dir": 1.0}],
	"move_left": [{"key": KEY_A}, {"key": KEY_LEFT}, {"axis": JOY_AXIS_LEFT_X, "dir": -1.0}],
	"move_right": [{"key": KEY_D}, {"key": KEY_RIGHT}, {"axis": JOY_AXIS_LEFT_X, "dir": 1.0}],
	"look_left": [{"axis": JOY_AXIS_RIGHT_X, "dir": -1.0}],
	"look_right": [{"axis": JOY_AXIS_RIGHT_X, "dir": 1.0}],
	"look_up": [{"axis": JOY_AXIS_RIGHT_Y, "dir": -1.0}],
	"look_down": [{"axis": JOY_AXIS_RIGHT_Y, "dir": 1.0}],
	"sprint": [{"key": KEY_SHIFT}, {"button": JOY_BUTTON_LEFT_STICK}],
	"walk": [{"key": KEY_ALT}],
	"crouch": [{"key": KEY_C}, {"key": KEY_CTRL}, {"button": JOY_BUTTON_B}],
	"jump": [{"key": KEY_SPACE}, {"button": JOY_BUTTON_A}],
	"prone": [{"key": KEY_Z}, {"button": JOY_BUTTON_DPAD_DOWN}],
	# Q and E also drink and interact in the survival world; the online range uses them to lean.
	"lean_left": [{"key": KEY_Q}, {"button": JOY_BUTTON_DPAD_LEFT}],
	"lean_right": [{"key": KEY_E}, {"button": JOY_BUTTON_DPAD_RIGHT}],
	"attack": [{"mouse": MOUSE_BUTTON_LEFT}, {"button": JOY_BUTTON_RIGHT_SHOULDER}],
	"aim": [{"mouse": MOUSE_BUTTON_RIGHT}, {"axis": JOY_AXIS_TRIGGER_LEFT, "dir": 1.0}],
	"reload": [{"key": KEY_R}],
	"heal": [{"key": KEY_H}],
	# Online range: take pills (energy) at any health.
	"boost": [{"key": KEY_J}],
	# Online range: release the falcon where you look.
	"falcon": [{"key": KEY_X}],
	# Online range: 1 the rifle, 2 the pistol; the wheel or Y swaps between them.
	"weapon_primary": [{"key": KEY_1}],
	"weapon_secondary": [{"key": KEY_2}],
	"weapon_third": [{"key": KEY_3}],
	# Online range: put the weapon away (the fists up; the trigger punches); a weapon key draws it.
	"holster": [{"key": KEY_4}],
	# The held weapon's fire mode: single, burst, auto (the ones it has).
	"fire_mode": [{"key": KEY_L}],
	"weapon_switch": [{"mouse": MOUSE_BUTTON_WHEEL_UP}, {"mouse": MOUSE_BUTTON_WHEEL_DOWN}, {"button": JOY_BUTTON_Y}],
	# Online range: pick up the weapon on the ground (E leans there).
	"use": [{"key": KEY_F}, {"button": JOY_BUTTON_X}],
	# Online range: the next primary weapon in the list (from the next life).
	"loadout_next": [{"key": KEY_B}, {"button": JOY_BUTTON_DPAD_UP}],
	# Hold to cook a grenade, let go to throw.
	"grenade": [{"key": KEY_G}, {"button": JOY_BUTTON_LEFT_SHOULDER}],
	# The throwable held ready: a frag or a smoke grenade.
	"throwable": [{"key": KEY_T}],
	"interact": [{"key": KEY_E}, {"button": JOY_BUTTON_X}],
	"camera_toggle": [{"key": KEY_V}, {"button": JOY_BUTTON_Y}],
	# Night-vision goggles on and off (when carried: NightVision).
	"night_vision": [{"key": KEY_N}],
	"pause": [{"key": KEY_ESCAPE}, {"button": JOY_BUTTON_START}],
	"help": [{"key": KEY_H}],
	"inventory": [{"key": KEY_I}, {"key": KEY_TAB}, {"button": JOY_BUTTON_BACK}],
	"scoreboard": [{"key": KEY_TAB}, {"button": JOY_BUTTON_BACK}],
	# Voice chat, held to talk: to the team, to everyone (VoiceMic).
	"voice_team": [{"key": KEY_Y}],
	"voice_all": [{"key": KEY_U}],
	"voice_squad": [{"key": KEY_K}],
	"drink": [{"key": KEY_Q}, {"button": JOY_BUTTON_LEFT_SHOULDER}],
}


static func ensure() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.25)
		for spec in ACTIONS[action]:
			InputMap.action_add_event(action, _event(spec))


static func _event(spec: Dictionary) -> InputEvent:
	if spec.has("key"):
		var k := InputEventKey.new()
		k.physical_keycode = spec["key"]
		return k
	if spec.has("mouse"):
		var m := InputEventMouseButton.new()
		m.button_index = spec["mouse"]
		return m
	if spec.has("button"):
		var b := InputEventJoypadButton.new()
		b.button_index = spec["button"]
		return b
	var a := InputEventJoypadMotion.new()
	a.axis = spec["axis"]
	a.axis_value = spec["dir"]
	return a
