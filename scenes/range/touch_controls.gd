class_name TouchControls
extends Control
## On-screen controls for phones, laid out like mobile shooters: a joystick resting at the bottom
## left that a thumb takes from wherever it lands on the left (pushed fully forward it sprints),
## dragging anywhere on the right turns the view (slower while aiming), and buttons for fire (on
## both sides; it also turns the view while held), aim, crouch and prone (toggles), reload, jump,
## grenade, weapon swap, use and pause. Symbols only, no text, so no translation is needed. Presentation and
## input only: the range reads move, buttons and the view turn from here into its NetInput.

signal pause_pressed
signal map_pressed
signal view_pressed
signal bag_pressed
## The talk button (push to talk): held (true), let go (false).
signal talk_changed(held: bool)
## The whole map open: a finger dragged on it moves it, two fingers pinched zoom it (the change
## in their spread: > 1 apart, < 1 together, about `centre`).
signal map_drag(relative: Vector2)
signal map_pinch(ratio: float, centre: Vector2)
## A short tap on the open map, with no drag or pinch (a marker set there, or taken off).
signal map_tap(at: Vector2)

## A tap that is not on a button and not the stick: the HUD's own tappable parts (a weapon slot,
## the grenade, the minimap) get first look; it returns true when it took the tap.
var tap_handler := Callable()
## Where the whole map is on screen while open (Rect2() when closed): fingers there move and zoom
## it instead of turning the view.
var map_rect := Rect2():
	set(r):
		if r != map_rect:
			map_rect = r
			queue_redraw()
var _map_fingers := {}
## A panel open over the play (global; Rect2() when none), as the scoreboard held open: the
## buttons under it are not drawn and take no tap while it is up (part 48: the heal, falcon and
## throw buttons lay over the score rows, on every screen size).
var cover := Rect2():
	set(r):
		if r != cover:
			cover = r
			queue_redraw()
## Each map finger's [where it went down, when (ms), whether it moved or pinched]: a tap is one
## that did neither and was let go soon.
var _map_down := {}
const TAP_SLOP := 14.0
const TAP_MS := 450
## Driving a car: only the stick (to drive), the use button (to get out), the map, the view and
## pause are shown (as PUBG's driving screen drops the weapon buttons).
var driving := false:
	set(on):
		if on != driving:
			driving = on
			queue_redraw()

## Out of the fight (down for good, watching a teammate or the killer): only pause, the map and
## the mic stay (as PUBG's spectator screen); no stick and no weapon buttons.
var out := false:
	set(on):
		if on != out:
			out = on
			_stick_finger = -1
			move = Vector2.ZERO
			firing = false
			aiming = false
			queue_redraw()

## The drop (PUBG's): "plane" aboard, "fall" falling free, "chute" under the canopy, "" on the
## ground. Then only the drop's buttons show (DROP_BUTTONS): no weapons, no stances; aboard, no
## stick either. The jump button grows and wears `drop_word` under it ("Jump", "Open the
## parachute"), lit gold; with no word (falling, too high to open) it is hidden.
var dropping := "":
	set(on):
		if on != dropping:
			dropping = on
			firing = false
			aiming = false
			if on == "plane":
				_stick_finger = -1
				move = Vector2.ZERO
			queue_redraw()
var drop_word := "":
	set(w):
		if w != drop_word:
			drop_word = w
			queue_redraw()
## Aboard before the ramp is down: the jump button shown all the same, plain and not lit, with
## this under it ("The door opens in 12"): the 18 s of the approach with no button at all read
## on the phone as "there is no button to jump out of the plane" (the owner, Dec 14).
var drop_wait := "":
	set(w):
		if w != drop_wait:
			drop_wait = w
			queue_redraw()
const DROP_BUTTONS := ["jump", "map", "pause", "look", "talk", "view"]
## The jump button's size while it is the drop's (as PUBG's big Jump).
const DROP_JUMP_SIZE := 1.45

## View turn per pixel of drag at 720 px screen height (radians).
const LOOK_PER_PIXEL := 0.0042
## Turning by swipe speed (the phone shooters' "acceleration" turning): a drag slower than
## ACCEL_FROM (pixels a second at 720 px screen height) turns as LOOK_PER_PIXEL says; faster, it
## turns further for the same distance, up to 1 + ACCEL_MOST x the setting from ACCEL_FULL on.
const ACCEL_FROM := 250.0
const ACCEL_FULL := 1800.0
const ACCEL_MOST := 2.5
## Gyroscope rates below this (rad/s) are a still hand or the sensor drifting: no turn.
const GYRO_DEAD := 0.03
const STICK_RADIUS := 95.0
## [name, centre as a share of the screen (x, y), radius at 720 px height], laid out as the phone
## shooters lay them out (PUBG, Call of Duty): the big fire button under the right thumb with aim
## above it, jump, crouch and prone along the bottom right, reload and grenade beside them, a
## second fire button on the left above the stick (Settings.touch_left_fire), pause clear of the
## minimap and compass. Sizes and opacity follow Settings.touch_size / touch_opacity.
const BUTTONS := [
	["fire", Vector2(0.86, 0.6), 70.0],
	# (Lower since part 29: at 0.38 the kill feed under the squad list ran over it.)
	["fire_l", Vector2(0.11, 0.44), 44.0],
	["aim", Vector2(0.945, 0.4), 42.0],
	["jump", Vector2(0.95, 0.76), 40.0],
	["crouch", Vector2(0.815, 0.9), 35.0],
	# (Larger and off the corner since 2026-12-12: the owner's phone test, "there is no prone button";
	# it was there, small, its lying figure a thin line at the screen's rounded corner.)
	["prone", Vector2(0.9, 0.895), 38.0],
	["reload", Vector2(0.725, 0.9), 33.0],
	["grenade", Vector2(0.735, 0.72), 30.0],
	["smoke", Vector2(0.695, 0.6), 22.0],
	["swap", Vector2(0.78, 0.47), 30.0],
	# The weapon put away, the fists up (the fire button then punches): PUBG's holster.
	["fists", Vector2(0.78, 0.355), 24.0],
	["use", Vector2(0.655, 0.72), 30.0],
	["heal", Vector2(0.6, 0.6), 26.0],
	["boost", Vector2(0.6, 0.475), 22.0],
	["falcon", Vector2(0.69, 0.475), 22.0],
	["pause", Vector2(0.715, 0.07), 26.0],
	["map", Vector2(0.785, 0.07), 26.0],
	["view", Vector2(0.645, 0.07), 26.0],
	["look", Vector2(0.79, 0.24), 28.0],
	["lean_l", Vector2(0.22, 0.4), 26.0],
	["lean_r", Vector2(0.3, 0.4), 26.0],
	["bag", Vector2(0.575, 0.07), 26.0],
	["talk", Vector2(0.06, 0.21), 26.0],
]
## Where the stick rests when no thumb is on it (a share of the screen); a thumb anywhere on the
## left takes it from where it lands.
const STICK_HOME := Vector2(0.15, 0.72)
## How far past the ring's top (in ring radii) the thumb must be for running.
const SPRINT_PAST := 1.35
## Pushed this far past the ring (beyond the run mark): tactical sprint (Call of Duty Mobile's).
const TAC_PAST := 2.1
## Further on, the run lock (PUBG's): let go there and the soldier keeps running forward until the
## stick is touched again.
const LOCK_PAST := 2.9

## The buttons drawn and answering (empty: all of them); life mode shows fewer.
var shown: Array = []
## Laying the buttons out (TouchLayoutEditor): a finger drags the button it lands on, and nothing
## else happens; `layout` holds where they are meanwhile.
var editing := false
var layout: Dictionary = {}
var _dragging := {}
## Laying out: the button last touched, whose size and see-through the editor's sliders set.
signal picked_changed(name: String)
var picked := ""
var _btn_alpha := 1.0
## Movement, -1..1 each (y forward is negative, as the move_forward action).
var move := Vector2.ZERO
var aiming := false
## The weapon held has a magnifying scope (set by the range each tick): aimed in, the look turns
## by the scope's own setting (Settings.touch_scope_sensitivity) in place of the sights'.
var scoped := false
var crouching := false
var proning := false
var firing := false
var _fire_tap := false
## The pistol in the hands (the swap button toggles it).
var secondary := false
## The weapon put away (the "fists" button; NetInput.HOLSTER). The swap button or a weapon slot
## tapped draws it again.
var holster := false
## The second long gun in the hands (when `secondary` is not set).
var weapon2 := false
## Whether a second long gun is carried (set by the HUD).
var carry2 := Callable()
## Cooking a grenade (the fire button held while one is ready); let go, it is thrown.
var grenade := false
## A tap on the grenade button takes one in hand (as the phone shooters do): aim at leisure, then
## hold fire to pull and cook it and let go to throw; a second tap puts it away.
var grenade_ready := false
## The throwable chosen: a smoke grenade (its button lit), else a frag.
var smoke := false
## ... or a stun grenade (the same button, a second tap; a third goes back to the frag).
var flash := false

## The talk button shows only when there is someone to talk to (set by the HUD); held, it is lit,
## gold when the voice goes to the squad.
var can_talk := false:
	set(v):
		if v != can_talk:
			can_talk = v
			if not v and talking:
				talking = false
				talk_changed.emit(false)
			queue_redraw()
var talking := false
var squad_talk := false:
	set(v):
		if v != squad_talk:
			squad_talk = v
			queue_redraw()

## What the use button would do (Range.use_context): it shows only when there is something, with
## the owner's icon for it ("door": his hand on a handle); "" hides it.
var use_context := "door":
	set(v):
		if v != use_context:
			use_context = v
			queue_redraw()
const USE_ICONS := {"pickup": "hud_pickup", "car": "hud_vehicle_enter", "exit": "hud_vehicle_enter", "revive": "hud_revive", "power": "hud_power",
	"haven": "hud_haven", "haven_out": "hud_haven_out"}
var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_at := Vector2.ZERO
## Finger index -> button name it went down on ("" for a look drag).
var _fingers := {}
var _look := Vector2.ZERO
## Free look (PUBG's eye): held, the thumb on it turns the view round without turning the player
## (see take_free_look); let go, the view comes back.
var free_looking := false
var _free_look := Vector2.ZERO
## Look finger -> when its last drag came (microseconds), for the swipe speed.
var _drag_us := {}
var _jump := false
var _reload := false
var _boost := false
var _falcon := false
## How much of the falcon's rest is still to go (1 just released .. 0 ready): its button shows it
## (redrawn as it goes down, a third of a second of the rest at a time).
var falcon_rest := 0.0:
	set(v):
		if absf(v - falcon_rest) > 0.004 or (v <= 0.0) != (falcon_rest <= 0.0):
			falcon_rest = v
			queue_redraw()
## What the heal and boost buttons would do now (set by the HUD): each shows only while it can
## (something to heal with and hurt enough; pills carried and the boost not full), as the phone
## shooters show their meds.
var can_heal := true:
	set(v):
		if v != can_heal:
			can_heal = v
			queue_redraw()
var can_boost := true:
	set(v):
		if v != can_boost:
			can_boost = v
			queue_redraw()
## The extras (map, swap, view, free look, the peeks) shown only with Settings.touch_more_buttons:
## the minimap opens the map and the weapon bar swaps (range_hud.touch_tap).
const EXTRAS := ["map", "swap", "view", "look", "lean_l", "lean_r"]
## The buttons left while out of the fight (see `out`).
const OUT_BUTTONS := ["pause", "map", "talk"]
var _heal := false
var _use := false
var _sprint := false
## Running on by itself (see LOCK_PAST), and whether the thumb is over the lock now.
var run_locked := false
## Peeking round a corner (PUBG's peek buttons, tapped on and off): -1 left, 1 right, 0 upright.
var lean := 0
var _over_lock := false
var _tactical := false


func _ready() -> void:
	# Under a CanvasLayer there is no parent Control to stretch to: set the offsets too.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The layout is in shares of the screen: draw again whenever the screen size is known or changes.
	resized.connect(queue_redraw)
	# (The pictures are drawn at half their size and less: without smaller copies their lines broke up.)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_gauge = Control.new()
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gauge)
	# (The whole screen from its left: an empty box sits at the right edge in Arabic, and so would
	# all that is drawn from it.)
	_gauge.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_gauge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gauge.draw.connect(_draw_gauge)


## Whether to use these controls: a touch screen, or --wow-touch to try them with a mouse.
static func wanted() -> bool:
	return DisplayServer.is_touchscreen_available() or GameState.cli.has("touch")


## Gyroscope aiming: the phone's turning since the last frame, added to the view's while the
## controls are shown (hidden, nothing piles up for later).
func _process(delta: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(delta)
	FrameCost.add("touch", frame_t0)


func _process_timed(delta: float) -> void:
	if visible:
		_look += gyro_turn(Input.get_gyroscope(), delta, Settings.touch_gyro, aiming, Settings.touch_gyro_sensitivity)
		if not _press_at.is_empty():
			var now := Time.get_ticks_msec()
			for name: String in _press_at.keys():
				if now - int(_press_at[name]) > PRESS_MS:
					_press_at.erase(name)
			queue_redraw()


## A button answers the thumb: it gives a little and lights up, and comes back within this time
## (milliseconds); until Dec 25 a jump, a reload or a dressing pressed showed nothing.
const PRESS_MS := 170
## The buttons pressed just now: name -> when (Time.get_ticks_msec).
var _press_at := {}


## How far into its press button `name` is: 1 as the thumb lands, 0 when it is back.
func press_part(name: String) -> float:
	if not _press_at.has(name):
		return 0.0
	return clampf(1.0 - float(Time.get_ticks_msec() - int(_press_at[name])) / PRESS_MS, 0.0, 1.0)


## The magazine round the fire button and the reload round its own, on a layer of their own (only
## it is drawn again as they run). `mag`: the share of the magazine left (-1: nothing to show);
## `reload`: how far the reload is (-1: none going).
var _gauge: Control
var gun_mag := -1.0
var gun_reload := -1.0
## The magazine this far down turns the ring red and lights the reload button.
const MAG_LOW := 0.3


func set_gun(mag: float, reload: float) -> void:
	# (In steps the eye takes for smooth: not a new drawing each frame.)
	mag = snappedf(mag, 0.01)
	reload = snappedf(reload, 0.025) if reload >= 0.0 else -1.0
	if mag == gun_mag and reload == gun_reload:
		return
	var low := mag_low()
	gun_mag = mag
	gun_reload = reload
	if _gauge:
		_gauge.queue_redraw()
	if mag_low() != low:
		queue_redraw()


func mag_low() -> bool:
	return gun_mag >= 0.0 and gun_mag <= MAG_LOW and gun_reload < 0.0


func _draw_gauge() -> void:
	if editing or out:
		return
	var s := _scale()
	var a := Settings.touch_opacity
	if gun_mag >= 0.0 and _shows("fire") and not grenade_ready:
		var r := button_rect("fire")
		var c := r.get_center()
		var rad := r.size.x * 0.5 - 5.0 * s
		var alpha := a * button_alpha("fire")
		var col := Color(1.0, 0.33, 0.2, alpha) if gun_mag <= MAG_LOW else Color(1.0, 0.78, 0.35, 0.95 * alpha)
		if gun_mag > 0.0:
			_gauge.draw_arc(c, rad, -PI * 0.5, -PI * 0.5 + TAU * gun_mag, 48, col, 4.0 * s, true)
	if gun_reload >= 0.0 and _shows("reload"):
		var r := button_rect("reload")
		_gauge.draw_arc(r.get_center(), r.size.x * 0.5 - 2.5 * s, -PI * 0.5, -PI * 0.5 + TAU * gun_reload, 32,
				Color(1.0, 0.78, 0.35, a * button_alpha("reload")), 4.0 * s, true)



## The view turn (radians: x yaw, y pitch) for the phone turning at `rate` (rad/s about the
## screen's axes, as the engine gives it for the screen's orientation: x to the right, y up, z out
## of the screen) for `dt` seconds. Turning the phone left (about y) turns the view left; tilting
## its top towards you (about x: its back then faces up) looks up. Nothing below GYRO_DEAD rad/s
## (a still hand, the sensor's drift), nor when off (`mode` 0) or set to aiming only (1) and not
## aiming.
static func gyro_turn(rate: Vector3, dt: float, mode: int, is_aiming: bool, sensitivity: float) -> Vector2:
	if mode == 0 or (mode == 1 and not is_aiming):
		return Vector2.ZERO
	var r := Vector2(rate.y, rate.x)
	if r.length() < GYRO_DEAD:
		return Vector2.ZERO
	return r * dt * sensitivity


## The view turn since the last call (radians: x yaw, y pitch), then cleared.
func take_look() -> Vector2:
	var l := _look
	_look = Vector2.ZERO
	return l


## The free-look turn since the last call (radians: x yaw, y pitch), then cleared.
func take_free_look() -> Vector2:
	var l := _free_look
	_free_look = Vector2.ZERO
	return l


## NetInput buttons for this tick; jump and reload count once per press.
func buttons() -> int:
	var b := 0
	# (A quick tap, down and up between two ticks, still fires once: v14 lost those, and the
	# button felt dead, the owner, Dec 13.)
	if firing or _fire_tap:
		b |= NetInput.FIRE
	_fire_tap = false
	# ADS fire: the fire button aims down the sights as it fires.
	if aiming or (firing and Settings.touch_fire_mode == 2):
		b |= NetInput.AIM
	if crouching:
		b |= NetInput.CROUCH
	if proning:
		b |= NetInput.PRONE
	if _jump:
		b |= NetInput.JUMP
	if _reload:
		b |= NetInput.RELOAD
	if _heal:
		b |= NetInput.HEAL
	_heal = false
	if _boost:
		b |= NetInput.BOOST
	_boost = false
	if _falcon:
		b |= NetInput.FALCON
	_falcon = false
	if holster:
		b |= NetInput.HOLSTER
	if secondary:
		b |= NetInput.SECONDARY
	elif weapon2:
		b |= NetInput.WEAPON2
	if grenade:
		b |= NetInput.GRENADE
	if lean < 0:
		b |= NetInput.LEAN_LEFT
	elif lean > 0:
		b |= NetInput.LEAN_RIGHT
	if _use:
		b |= NetInput.USE
	_use = false
	if _sprint and (_stick_finger >= 0 or run_locked) and not aiming and not crouching and not proning:
		b |= NetInput.SPRINT
		b |= NetInput.TAC_SPRINT if _tactical else 0
	_jump = false
	_reload = false
	return b


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_touch(event.index, event.position, event.pressed)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position, event.relative)
		get_viewport().set_input_as_handled()
	elif GameState.cli.has("touch"):
		# Trying the layout with a mouse: the left button is finger 0.
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_touch(0, event.position, event.pressed)
		elif event is InputEventMouseMotion and (_fingers.has(0) or _stick_finger == 0):
			_drag(0, event.position, event.relative)


## Every finger let go at once (the phone took the screen: a call, another app), and nothing left
## running by itself: no run lock, no shot from a tap still waiting.
func release_all() -> void:
	_over_lock = false
	var held: Array = _fingers.keys() + _map_fingers.keys()
	if _stick_finger >= 0:
		held.append(_stick_finger)
	for finger: int in held:
		_touch(finger, _stick_at, false)
	_dragging.clear()
	_map_fingers.clear()
	_map_down.clear()
	move = Vector2.ZERO
	run_locked = false
	firing = false
	_fire_tap = false
	_sprint = false
	_tactical = false
	free_looking = false
	_look = Vector2.ZERO
	_free_look = Vector2.ZERO
	queue_redraw()


func _touch(finger: int, at: Vector2, down: bool) -> void:
	if editing:
		if down:
			var hit := _button_at(at)
			if hit != "":
				_dragging[finger] = hit
				if hit != picked:
					picked = hit
					picked_changed.emit(hit)
				queue_redraw()
		else:
			_dragging.erase(finger)
		return
	if down:
		var hit := _button_at(at)
		if hit != "":
			_fingers[finger] = hit
			_press_at[hit] = Time.get_ticks_msec()
			# (A tick under the thumb: the button took it. Not fire's, which the shot itself knocks.)
			if not hit in ["fire", "fire_l"]:
				Haptics.play("tap")
			match hit:
				"fire", "fire_l":
					if grenade_ready:
						grenade = true
					else:
						firing = true
						_fire_tap = true
				"aim":
					aiming = not aiming
				"crouch":
					crouching = not crouching
					proning = false
				"prone":
					proning = not proning
					crouching = false
				"jump":
					_jump = true
				"reload":
					_reload = true
				"heal":
					_heal = true
				"boost":
					_boost = true
				"falcon":
					_falcon = true
				"fists":
					holster = not holster
				"swap":
					# Drawn again from the fists: the weapon that was put away comes back out.
					if holster:
						holster = false
					else:
						# Round the weapons carried: the first long gun, the second, the pistol.
						var two: bool = carry2.call() if carry2.is_valid() else false
						if secondary:
							secondary = false
							weapon2 = false
						elif weapon2 or not two:
							weapon2 = false
							secondary = true
						else:
							weapon2 = true
				"grenade":
					grenade_ready = not grenade_ready
				"smoke":
					next_throwable()
				"use":
					_use = true
				"pause":
					pause_pressed.emit()
				"map":
					map_pressed.emit()
				"view":
					view_pressed.emit()
				"look":
					free_looking = true
				"lean_l":
					lean = 0 if lean < 0 else -1
				"lean_r":
					lean = 0 if lean > 0 else 1
				"bag":
					bag_pressed.emit()
				"talk":
					talking = true
					talk_changed.emit(true)
		elif map_rect.has_point(at):
			_map_fingers[finger] = at
			_map_down[finger] = [at, Time.get_ticks_msec(), _map_fingers.size() > 1]
			# A second finger makes it a pinch for both.
			for f: int in _map_down:
				if _map_fingers.size() > 1:
					(_map_down[f] as Array)[2] = true
		elif tap_handler.is_valid() and tap_handler.call(at):
			pass
		elif at.x < size.x * 0.45 and _stick_finger < 0 and not out and dropping != "plane":
			# Touching the stick again ends a run lock.
			run_locked = false
			_stick_finger = finger
			_stick_origin = at
			_stick_at = at
		else:
			_fingers[finger] = ""
	else:
		if finger == _stick_finger:
			_stick_finger = -1
			# Let go over the lock: running on, straight ahead.
			run_locked = _over_lock
			_over_lock = false
			move = Vector2(0, -1) if run_locked else Vector2.ZERO
			_sprint = run_locked
			_tactical = false
		elif _fingers.get(finger, "") == "look":
			free_looking = false
		elif _fingers.get(finger, "") == "talk":
			talking = false
			talk_changed.emit(false)
		elif _fingers.get(finger, "") in ["fire", "fire_l"]:
			firing = false
			if grenade:
				grenade = false
				grenade_ready = false
		_fingers.erase(finger)
		_drag_us.erase(finger)
		if _map_down.has(finger):
			var went: Array = _map_down[finger]
			if not went[2] and Time.get_ticks_msec() - int(went[1]) < TAP_MS and at.distance_to(went[0]) < TAP_SLOP:
				map_tap.emit(at)
			_map_down.erase(finger)
		_map_fingers.erase(finger)
	queue_redraw()


## `now_us`: when the drag came (microseconds; the clock when -1, a test passes its own).
func _drag(finger: int, at: Vector2, relative: Vector2, now_us := -1) -> void:
	if editing:
		if _dragging.has(finger):
			layout[_dragging[finger]] = Vector2(clampf(at.x / maxf(size.x, 1.0), 0.03, 0.97), clampf(at.y / maxf(size.y, 1.0), 0.04, 0.96))
			queue_redraw()
		return
	if _map_fingers.has(finger):
		var before: Vector2 = _map_fingers[finger]
		_map_fingers[finger] = at
		if _map_down.has(finger) and at.distance_to((_map_down[finger] as Array)[0]) >= TAP_SLOP:
			(_map_down[finger] as Array)[2] = true
		var others: Array = _map_fingers.keys().filter(func(f: int) -> bool: return f != finger)
		if others.is_empty():
			map_drag.emit(relative)
		else:
			var other: Vector2 = _map_fingers[others[0]]
			var was := before.distance_to(other)
			if was > 8.0:
				map_pinch.emit(at.distance_to(other) / was, (at + other) * 0.5)
		return
	if finger == _stick_finger:
		_stick_at = at
		var r := STICK_RADIUS * _scale()
		var raw := (at - _stick_origin) / r
		move = raw.limit_length(1.0)
		# Running needs the thumb well past the top of the ring (as in PUBG), not just the stick
		# pushed all the way: a full push is a jog.
		_sprint = raw.y < -SPRINT_PAST
		_tactical = raw.y < -TAC_PAST
		_over_lock = raw.y < -LOCK_PAST
		queue_redraw()
	elif _fingers.get(finger, null) == "look":
		_free_look += Vector2(-relative.x, -relative.y) * LOOK_PER_PIXEL / _scale() * Settings.touch_look_sensitivity
	elif _fingers.get(finger, null) in ["", "fire", "fire_l"]:
		# (It used the mouse setting / 10: a whole screen's drag turned the view about 10 degrees,
		# "weak" on the phone. Its own setting now: about 170 degrees a screen at the default.)
		var k := LOOK_PER_PIXEL / _scale() * Settings.touch_look_sensitivity
		# Slower while aiming, as the phone shooters' "ADS sensitivity".
		if aiming:
			k *= Settings.touch_scope_sensitivity if scoped else Settings.touch_aim_sensitivity
		# And while firing, its own share (to hold the recoil down with the thumb).
		if firing:
			k *= Settings.touch_fire_sensitivity
		# Faster swipes turn further: a slow drag aims finely, a flick turns round. (The first
		# drag of a touch counts as a frame after the last.)
		var now := now_us if now_us >= 0 else Time.get_ticks_usec()
		var span := clampf(float(now - int(_drag_us.get(finger, now - 16667))) / 1e6, 0.004, 0.1)
		_drag_us[finger] = now
		k *= turn_gain(relative.length() / _scale() / span, Settings.touch_turn_accel)
		_look += Vector2(-relative.x, -relative.y) * k


## How much further a drag at `speed` (pixels a second at 720 px height) turns, for an
## acceleration setting `accel` (0: none).
static func turn_gain(speed: float, accel: float) -> float:
	return 1.0 + ACCEL_MOST * accel * smoothstep(ACCEL_FROM, ACCEL_FULL, speed)


## A jump or a use since the last call (life mode reads them as one press each).
func take_jump() -> bool:
	var j := _jump
	_jump = false
	return j


func take_use() -> bool:
	var u := _use
	_use = false
	return u


func _button_at(at: Vector2) -> String:
	for b: Array in BUTTONS:
		if not _shows(b[0]):
			continue
		if at.distance_to(_centre(b)) <= float(b[2]) * _scale() * Settings.touch_size * button_size(b[0]) * drop_size(b[0]) * 1.15:
			return b[0]
	return ""


## The square round button `name` takes on screen (global), or an empty rect while it is hidden.
## (The kill feed stops short of the left fire button.)
func button_rect(name: String) -> Rect2:
	if not is_visible_in_tree() or not _shows(name):
		return Rect2()
	for b: Array in BUTTONS:
		if b[0] == name:
			var r := float(b[2]) * _scale() * Settings.touch_size * button_size(name) * drop_size(name)
			var c := get_global_transform() * _centre(b)
			return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
	return Rect2()


## Where button `b` sits on screen: where the player put it, else its place in BUTTONS.
func _centre(b: Array) -> Vector2:
	var share: Vector2 = _laid(b[0], b[1])
	return Vector2(size.x * share.x, size.y * share.y)


## A value of the layout: the one being laid out; else, in play, the one saved. (Laying out, the
## default layout is `layout` emptied: the saved places must not show through it.)
func _laid(key: String, fallback: Variant) -> Variant:
	if layout.has(key):
		return layout[key]
	return fallback if editing else Settings.touch_layout.get(key, fallback)


## One button's own size (1 as laid out at first) and see-through (1: as the setting for all).
func button_size(name: String) -> float:
	return float(_laid("size:" + name, 1.0))


## A button's size for the drop: the jump button big while it is the way out or the canopy.
func drop_size(name: String) -> float:
	return DROP_JUMP_SIZE if name == "jump" and dropping != "" and (drop_word != "" or _door_wait()) and not editing else 1.0


## Aboard with the door still shut: the jump button shows big already, dark with a gold rim and
## the seconds left under it, so the player knows where it is before it lights.
func _door_wait() -> bool:
	return dropping == "plane" and drop_word == "" and drop_wait != ""


func button_alpha(name: String) -> float:
	return float(_laid("alpha:" + name, 1.0))


func _shows(name: String) -> bool:
	if name == "use" and use_context == "":
		return false
	if name == "fire_l" and not Settings.touch_left_fire:
		return false
	if name == "talk" and not can_talk:
		return false
	# Laying them out, every button is there to move.
	if not editing:
		if name in EXTRAS and not Settings.touch_more_buttons:
			return false
		if name == "heal" and not can_heal:
			return false
		if name == "boost" and not can_boost:
			return false
		# The throwable's choice only with a grenade in hand; the falcon only when it can fly.
		if name == "smoke" and not grenade_ready:
			return false
		if name == "falcon" and falcon_rest > 0.0:
			return false
	# The whole map open: no buttons over it (its own bar has the close button, as PUBG's);
	# the stick still walks.
	if map_rect.has_area() and not editing:
		return false
	if out and not editing and not name in OUT_BUTTONS:
		return false
	if dropping != "" and not editing:
		if not name in DROP_BUTTONS:
			return false
		if name == "jump" and drop_word == "" and not (dropping == "plane" and drop_wait != ""):
			return false
	if driving and not name in ["use", "map", "pause", "view", "talk"]:
		return false
	if cover.has_area() and not editing and _under_cover(name):
		return false
	return shown.is_empty() or name in shown


## Whether button `name`'s disc reaches into `cover`.
func _under_cover(name: String) -> bool:
	for b: Array in BUTTONS:
		if b[0] == name:
			var r := float(b[2]) * _scale() * Settings.touch_size * button_size(name) * drop_size(name)
			var c := get_global_transform() * _centre(b)
			return cover.intersects(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0))
	return false


func _scale() -> float:
	return maxf(size.y, 1.0) / 720.0


func _draw() -> void:
	var s := _scale()
	var a := Settings.touch_opacity
	# (Rims and pictures each carry a dark edge in the atlas since Dec 25: on a sunlit wall the white
	# lines alone were lost, on the phone in daylight most of all.)
	var edge := Color(1, 1, 1, 0.62 * a)
	var fill := Color(0.04, 0.05, 0.06, 0.46 * a)
	# The stick: where the thumb is, else resting at home so it is always there to find (not while
	# out of the fight: nothing to walk).
	if (not out and dropping != "plane") or editing:
		_draw_stick(s, a, edge, fill)
	_draw_buttons(s, a, edge, fill)


func _draw_stick(s: float, a: float, edge: Color, fill: Color) -> void:
	var origin := _stick_origin if _stick_finger >= 0 else Vector2(size.x * STICK_HOME.x, size.y * STICK_HOME.y)
	_disc(origin, STICK_RADIUS * s, Color(fill, fill.a * 0.7))
	_ring(origin, STICK_RADIUS * s, edge)
	_disc(origin + move * STICK_RADIUS * s, 36.0 * s, Color(1, 1, 1, 0.62 * a) if _stick_finger >= 0 or run_locked else Color(1, 1, 1, 0.42 * a))
	_ring(origin + move * STICK_RADIUS * s, 36.0 * s, Color(1, 1, 1, 0.9 * a))
	# Pushed far forward: running (a mark at the top of the ring).
	# The run zone above the ring, lit while the thumb is in it.
	var run_at := origin + Vector2(0, -STICK_RADIUS * s * (SPRINT_PAST + 0.25))
	# (A running man since Dec 25; it was an empty ring, which said nothing.)
	var run := _icon_for("run")
	if run:
		_flush_atlas()
		var region: Rect2 = _icon_regions[_icon_key("run")]
		var big := region.size * 34.0 * s / maxf(region.size.x, region.size.y)
		var rim := Vector2(EDGE, EDGE) * big.x / region.size.x
		draw_texture_rect_region(run, Rect2(run_at - big * 0.5 - rim, big + rim * 2.0), region.grow(EDGE), Color(1, 0.75, 0.3, a) if _sprint else Color(1, 1, 1, 0.55 * a))
	# The run lock, furthest on: a padlock shown while running, lit with the thumb over it; locked,
	# it sits lit over the resting stick.
	if _sprint or run_locked:
		var lock_at := origin + Vector2(0, -STICK_RADIUS * s * (LOCK_PAST + 0.2)) if not run_locked else origin + Vector2(0, -STICK_RADIUS * s * 1.35)
		var lc := Color(1, 0.75, 0.3, 0.95 * a) if _over_lock or run_locked else Color(1, 1, 1, 0.45 * a)
		draw_rect(Rect2(lock_at + Vector2(-9, -2) * s, Vector2(18, 14) * s), lc)
		draw_arc(lock_at + Vector2(0, -2) * s, 6.0 * s, PI, TAU, 12, lc, 2.4 * s, true)
	# Further on, the tactical sprint's mark: shown while running.
	if _sprint and not run_locked:
		var tac_at := origin + Vector2(0, -STICK_RADIUS * s * (TAC_PAST + 0.2))
		draw_arc(tac_at, 13.0 * s, 0.0, TAU, 24, Color(1, 0.45, 0.2, 0.95 * a) if _tactical else Color(1, 1, 1, 0.35 * a), 2.0 * s, true)
		if _tactical:
			draw_circle(tac_at, 7.0 * s, Color(1, 0.45, 0.2, 0.95 * a))


func _draw_buttons(s: float, a: float, edge: Color, fill: Color) -> void:
	# In passes, so the phone draws them in few calls: every disc and rim first (no picture between
	# them), then every symbol (their pictures one atlas), then the names. Drawn button by button,
	# each picture between two discs cost its own draw call: 66 for the buttons (2026-12-12).
	var shown_now: Array = []
	for b: Array in BUTTONS:
		if _shows(b[0]):
			var give := press_part(b[0])
			shown_now.append([b, _centre(b), float(b[2]) * s * Settings.touch_size * button_size(b[0]) * drop_size(b[0]) * (1.0 - 0.1 * give)])
	for item: Array in shown_now:
		var b: Array = item[0]
		var c: Vector2 = item[1]
		var r: float = item[2]
		_btn_alpha = button_alpha(b[0])
		var fill_b := Color(fill, fill.a * _btn_alpha)
		var edge_b := Color(edge, edge.a * _btn_alpha)
		if editing and (_dragging.values().has(b[0]) or b[0] == picked):
			draw_arc(c, r + 6.0 * s, 0.0, TAU, 40, Color(1, 0.75, 0.3, 0.9), 3.0 * s)
		var on: bool = (b[0] in ["fire", "fire_l"] and firing) or (b[0] == "aim" and aiming) or (b[0] == "lean_l" and lean < 0) or (b[0] == "lean_r" and lean > 0) or (b[0] == "crouch" and crouching) or (b[0] == "fists" and holster) \
				or (b[0] == "prone" and proning) or (b[0] == "grenade" and grenade_ready) or (b[0] == "smoke" and (smoke or flash)) \
				or (b[0] == "talk" and talking)
		# A faint smoked disc with one thin rim, so the world shows through (lit orange while on;
		# the talk button gold when it talks to the squad, as the squad's markers).
		var lit := Color(0.91, 0.72, 0.29, 0.5 * a) if b[0] == "talk" and squad_talk else Color(1, 0.5, 0.15, 0.4 * a)
		# A stance (a lean, down on one knee, lying) stays on after the finger lifts: its disc lit
		# deeper, so it shows it is still held.
		if on and b[0] in STANCES:
			lit = Color(0.95, 0.45, 0.1, 0.72 * a)
		# The drop's jump: gold, the one thing to press (PUBG's Jump).
		# (Grey while the doors are still shut: there, not yet to press.)
		if drop_size(b[0]) > 1.0 and drop_word != "":
			on = true
			lit = Color(0.1, 0.09, 0.07, 0.72 * a) if _door_wait() else Color(0.91, 0.69, 0.23, 0.82 * a)
		# Pressed just now: lit, going out as it comes back.
		var glow := press_part(b[0])
		if glow > 0.0 and not on:
			fill_b = fill_b.lerp(Color(1.0, 0.62, 0.22, 0.6 * a), glow)
			edge_b = edge_b.lerp(Color(1, 0.85, 0.5, a), glow)
		# The magazine nearly out: the reload's button says so.
		elif b[0] == "reload" and mag_low():
			fill_b = Color(0.8, 0.16, 0.06, 0.62 * a * _btn_alpha)
		_disc(c, r, lit if on else fill_b)
		_ring(c, r, Color(1, 0.8, 0.45, 0.9 * a) if on else edge_b)
		# The one that fires stands out from the rest: a second rim inside, where its magazine runs.
		if b[0] == "fire":
			_ring(c, r - 10.0 * s, Color(edge_b, edge_b.a * 0.45))
	# Every picture into the atlas before any is drawn: the atlas sent to the screen once.
	for item: Array in shown_now:
		_icon_for((item[0] as Array)[0])
	_flush_atlas()
	# The pictures first, all from the atlas (one draw), then the few shapes drawn by hand: drawn
	# in turn, each shape between two pictures broke the batch (33 draw calls with the extras).
	for pictures: bool in [true, false]:
		for item: Array in shown_now:
			var b: Array = item[0]
			if (_icon_for(b[0]) != null) != pictures:
				continue
			_btn_alpha = button_alpha(b[0])
			_btn_held = (b[0] == "lean_l" and lean < 0) or (b[0] == "lean_r" and lean > 0) \
					or (b[0] == "crouch" and crouching) or (b[0] == "prone" and proning) or (b[0] == "fists" and holster)
			_symbol(b[0], item[1], float(item[2]) * 0.5, s)
	_btn_alpha = 1.0
	_btn_held = false
	_gauge.queue_redraw()
	# The drop's word under the big jump button (or, the door still shut, how long until it opens).
	for item: Array in shown_now:
		if drop_size((item[0] as Array)[0]) > 1.0:
			_caption(drop_wait if _door_wait() else drop_word, (item[1] as Vector2) + Vector2(0, float(item[2]) + 20.0 * s), s, true)
	# Laying them out, each button's name under it, in the player's language (PUBG's editor).
	if editing:
		for item: Array in shown_now:
			_caption(tr("touch.name_" + (item[0] as Array)[0]), (item[1] as Vector2) + Vector2(0, float(item[2]) + 16.0 * s), s)
		var home := Vector2(size.x * STICK_HOME.x, size.y * STICK_HOME.y)
		_caption(tr("touch.name_stick"), (_stick_origin if _stick_finger >= 0 else home) + Vector2(0, STICK_RADIUS * s + 18.0 * s), s)


func _caption(text: String, at: Vector2, s: float, big := false) -> void:
	var font := get_theme_default_font()
	var fs := int(round((17.0 if big else 14.0) * s))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	# (Kept on screen: the jump button sits near the right edge.)
	var x := minf(at.x - w * 0.5, size.x - w - 12.0 * s)
	draw_rect(Rect2(Vector2(x - 6.0, at.y - fs - 2.0), Vector2(w + 12.0, fs + 8.0)), Color(0, 0, 0, 0.55 if big else 0.45))
	draw_string(font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.86, 0.5) if big else Color(0.95, 0.93, 0.88))


## The buttons' symbols, drawn smooth (antialiased) and filled where a shape reads better than
## a line: a cartridge for fire, a reticle for aim, a curling arrow for reload, an arrow up for
## jump, a crouching and a lying figure, an open hand, a grenade, two crossing arrows, two bars.
## The throwable chosen goes round: frag, smoke, stun grenade, frag.
func next_throwable() -> void:
	if flash:
		flash = false
	elif smoke:
		smoke = false
		flash = true
	else:
		smoke = true


## The owner's icons for the buttons (white on clear, assets/ui/icons); a button with none, or
## whose icon is missing, keeps the shape drawn below. The throwable's button shows the one chosen.
const BUTTON_ICONS := {"fire": "btn_fire", "fire_l": "btn_fire", "aim": "btn_aim", "jump": "btn_jump", "crouch": "btn_kneel",
	"prone": "btn_lie", "reload": "hud_reload", "grenade": "btn_throw", "swap": "btn_switch_weapon", "heal": "btn_heal",
	"pause": "btn_settings", "map": "btn_map", "bag": "btn_inventory", "talk": "btn_mic",
	"lean_l": "btn_peek_left", "lean_r": "btn_peek_right", "fists": "btn_fist",
	"view": "btn_view", "look": "btn_look", "boost": "btn_boost", "falcon": "btn_falcon", "run": "btn_sprint"}
## The realistic style keeps the owner's own stance pictures (it has none drawn here).
const REAL_NAMES := {"btn_kneel": "btn_crouch", "btn_lie": "btn_prone"}
var _button_icons := {}
var _icon_regions := {}


func _icon_name(kind: String) -> String:
	if kind == "smoke":
		return "flashbang" if flash else "grenade_smoke"
	if kind == "use":
		return String(USE_ICONS.get(use_context, "btn_interact"))
	return String(BUTTON_ICONS.get(kind, ""))


## The picture's name with its style before it (as `_button_icons` and `_icon_regions` keep it):
## the thin line pictures (the default), the owner's flat white ones or his realistic ones, as
## chosen in the settings; a style without this picture falls back to his flat one.
var _keys := {}
func _icon_key(kind: String) -> String:
	var name := _icon_name(kind)
	if name == "":
		return ""
	var ask := name + str(Settings.touch_icon_style)
	if not _keys.has(ask):
		if Settings.touch_icon_style == 2 and ResourceLoader.exists("res://assets/ui/icons_real/%s.png" % String(REAL_NAMES.get(name, name))):
			_keys[ask] = "real:" + name
		elif Settings.touch_icon_style == 0 and ResourceLoader.exists("res://assets/ui/icons_line/%s.png" % name):
			_keys[ask] = "line:" + name
		else:
			_keys[ask] = name
	return _keys[ask]


func _icon_for(kind: String) -> Texture2D:
	var name := _icon_key(kind)
	if name == "":
		return null
	if not _button_icons.has(name):
		var file := name.get_slice(":", 1) if ":" in name else name
		var path := "res://assets/ui/icons/%s.png" % file
		if name.begins_with("real:"):
			path = "res://assets/ui/icons_real/%s.png" % String(REAL_NAMES.get(file, file))
		elif name.begins_with("line:"):
			path = "res://assets/ui/icons_line/%s.png" % file
		var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
		_button_icons[name] = tex
		# The part of it the shape takes (the pictures have wide empty margins): drawn alone.
		_icon_regions[name] = Rect2(tex.get_image().get_used_rect()) if tex else Rect2()
		if tex:
			_to_atlas(name, tex)
	return _button_icons[name]


## The buttons' pictures share one texture (an atlas), so they draw together: each picture's
## shape (its used part, made at most ATLAS_CELL across) in its own cell of a square image.
const ATLAS_SIDE := 1024
const ATLAS_CELL := 160
var _atlas_img: Image
var _atlas_tex: ImageTexture
var _atlas_used := 0
var _atlas_dirty := false


func _to_atlas(name: String, tex: Texture2D) -> void:
	var per_row := ATLAS_SIDE / ATLAS_CELL
	if _atlas_used >= per_row * per_row:
		return
	var img := tex.get_image()
	if img == null:
		return
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var used := img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return
	var shape := img.get_region(used)
	var most := float(ATLAS_CELL - 4 - 2 * EDGE)
	var k := minf(1.0, most / float(maxi(used.size.x, used.size.y)))
	if k < 1.0:
		shape.resize(maxi(1, roundi(used.size.x * k)), maxi(1, roundi(used.size.y * k)), Image.INTERPOLATE_LANCZOS)
	_ensure_atlas()
	var cell := Vector2i((_atlas_used % per_row) * ATLAS_CELL, (_atlas_used / per_row) * ATLAS_CELL) + Vector2i(2, 2)
	cell += Vector2i(EDGE, EDGE)
	var whole := Rect2i(Vector2i.ZERO, shape.get_size())
	# The line pictures drawn a little bolder, and every picture with a soft dark edge round it, laid
	# down as copies of its shape set round it (the engine's own copying: quick on a phone).
	var dark := Image.create_empty(shape.get_width(), shape.get_height(), false, Image.FORMAT_RGBA8)
	dark.fill(Color(0.02, 0.025, 0.03, 0.16))
	for ring: int in [EDGE - 1, EDGE / 2 + 1]:
		for step in 12:
			_atlas_img.blend_rect_mask(dark, shape, whole, cell + Vector2i((Vector2.from_angle(TAU * step / 12.0) * ring).round()))
	if name.begins_with("line:"):
		for to: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			_atlas_img.blend_rect(shape, whole, cell + to)
	_atlas_img.blend_rect(shape, whole, cell)
	_atlas_used += 1
	if _atlas_tex == null:
		_atlas_tex = ImageTexture.create_from_image(_small_copies(_atlas_img))
	else:
		_atlas_dirty = true
	_button_icons[name] = _atlas_tex
	_icon_regions[name] = Rect2(cell, shape.get_size())


## The dark edge round a picture in the atlas, in its pixels (a picture is up to 144 across, and
## 40 to 70 on the screen).
const EDGE := 6


## The atlas with its smaller copies, for the screen.
static func _small_copies(img: Image) -> Image:
	var out := img.duplicate() as Image
	out.generate_mipmaps()
	return out


## The atlas made, with its first two cells a soft-edged white disc and a thin white ring: the
## buttons' discs and rims drawn from them are rectangles, which the phone draws together (a
## circle drawn as a shape was a draw call each, two a button).
func _ensure_atlas() -> void:
	if _atlas_img != null:
		return
	_atlas_img = Image.create_empty(ATLAS_SIDE, ATLAS_SIDE, false, Image.FORMAT_RGBA8)
	var side := ATLAS_CELL - 4
	var half := side * 0.5
	for y in side:
		for x in side:
			var d := Vector2(x + 0.5 - half, y + 0.5 - half).length()
			# The disc a little lighter in its middle: a button, not a hole. The rim white with a dark
			# line on either side of it.
			var disc := clampf(half - d, 0.0, 1.0) * lerpf(0.72, 1.0, smoothstep(0.25, 0.95, d / half))
			var off := absf(d - (half - RING_W * 0.5 - RING_EDGE))
			var ring := clampf(RING_W * 0.5 + 0.5 - off, 0.0, 1.0)
			var round_it := clampf((RING_W * 0.5 + RING_EDGE - off) / RING_EDGE, 0.0, 1.0) * 0.6
			_atlas_img.set_pixel(x + 2, y + 2, Color(1, 1, 1, disc))
			_atlas_img.set_pixel(ATLAS_CELL + x + 2, y + 2, Color(ring, ring, ring, maxf(ring, round_it)))
	_atlas_used = 2
	_disc_region = Rect2(2, 2, side, side)
	_ring_region = Rect2(ATLAS_CELL + 2, 2, side, side)
	_atlas_tex = ImageTexture.create_from_image(_small_copies(_atlas_img))


## The ring's width in the atlas (pixels across 156), and the dark line's on either side of it.
const RING_W := 4.0
const RING_EDGE := 3.0
var _disc_region: Rect2
var _ring_region: Rect2


func _disc(c: Vector2, r: float, col: Color) -> void:
	_ensure_atlas()
	_flush_atlas()
	draw_texture_rect_region(_atlas_tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), _disc_region, col)


func _ring(c: Vector2, r: float, col: Color) -> void:
	_ensure_atlas()
	_flush_atlas()
	draw_texture_rect_region(_atlas_tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), _ring_region, col)


func _flush_atlas() -> void:
	if _atlas_dirty and _atlas_tex:
		_atlas_tex.update(_small_copies(_atlas_img))
		_atlas_dirty = false


## The buttons that stay on once pressed (stances, and the weapon put away): lit deeper while on,
## the picture full white.
const STANCES := ["lean_l", "lean_r", "crouch", "prone", "fists"]
## Whether the button being drawn is a stance held on: its picture is lit full, not only its disc.
var _btn_held := false


func _symbol(kind: String, c: Vector2, r: float, s: float) -> void:
	var col := Color(1, 1, 1, 0.95 * Settings.touch_opacity * _btn_alpha)
	var w := 3.2 * s
	var icon := _icon_for(kind)
	if icon:
		var real := Settings.touch_icon_style == 2 and _button_icons.has("real:" + _icon_name(kind))
		var line := not real and Settings.touch_icon_style == 0 and _button_icons.has("line:" + _icon_name(kind))
		if real:
			col = Color(1, 1, 1, Settings.touch_opacity * _btn_alpha)
		elif line:
			col = Color(1.0, 0.99, 0.96, minf(1.15 * Settings.touch_opacity, 1.0) * _btn_alpha)
		# The shape fitted into 55% of the button across (the big fire button's 40%; `r` is half the
		# button's radius): at 35% (before 2026-12-12) the owner could not make out the figures on his
		# phone.
		var region: Rect2 = _icon_regions.get(_icon_key(kind), Rect2())
		if region.size.x <= 0.0:
			region = Rect2(Vector2.ZERO, icon.get_size())
		# (The lying figure is long and flat: it takes 75% across, to be seen.)
		# A stance held on: its soldier full white on the deep orange disc, so it reads as held at a glance.
		if _btn_held:
			col = Color(1, 1, 1, Settings.touch_opacity * _btn_alpha)
		var fit := r * 2.0 * (0.8 if kind == "fire" else (1.5 if kind == "prone" else (1.25 if kind in ["lean_l", "lean_r"] else 1.1))) / maxf(region.size.x, region.size.y)
		# The falcon resting: faint, its button filling back round as the rest runs out.
		if kind == "falcon" and falcon_rest > 0.0:
			col = Color(col, col.a * 0.4)
		var size := region.size * fit
		# (With its dark edge, which lies outside the shape itself.)
		var rim := Vector2(EDGE, EDGE) * fit
		draw_texture_rect_region(icon, Rect2(c - size * 0.5 - rim, size + rim * 2.0), region.grow(EDGE), col)
		if kind == "falcon" and falcon_rest > 0.0:
			draw_arc(c, r * 1.84, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - falcon_rest), 40, Color(1.0, 0.75, 0.3, col.a * 2.5), w, true)
		return
	match kind:
		"talk":
			# A microphone: a rounded head on a stand.
			draw_rect(Rect2(c + Vector2(-r * 0.22, -r * 0.7), Vector2(r * 0.44, r * 0.8)), col)
			draw_arc(c + Vector2(0, r * 0.05), r * 0.42, 0.0, PI, 20, col, w * 0.8, true)
			draw_line(c + Vector2(0, r * 0.47), c + Vector2(0, r * 0.8), col, w * 0.8, true)
		"fire", "fire_l":
			# A cartridge: pointed bullet on a case with a rim.
			var tip := PackedVector2Array([c + Vector2(-r * 0.24, -r * 0.2), c + Vector2(-r * 0.2, -r * 0.55), c + Vector2(0, -r * 0.85),
				c + Vector2(r * 0.2, -r * 0.55), c + Vector2(r * 0.24, -r * 0.2)])
			draw_colored_polygon(tip, col)
			draw_rect(Rect2(c + Vector2(-r * 0.26, -r * 0.12), Vector2(r * 0.52, r * 0.82)), col)
			draw_rect(Rect2(c + Vector2(-r * 0.32, r * 0.72), Vector2(r * 0.64, r * 0.14)), col)
		"aim":
			draw_arc(c, r * 0.72, 0.0, TAU, 40, col, w, true)
			for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				draw_line(c + d * r * 0.35, c + d * r * 1.0, col, w * 0.8, true)
			draw_circle(c, r * 0.1, col)
		"falcon":
			# A falcon seen from below: long pointed wings swept back, a narrow tail; resting, its
			# button fills back round as the rest runs out.
			var k := r * 0.95
			var bird := PackedVector2Array([Vector2(0, -0.42), Vector2(0.12, -0.2), Vector2(0.45, -0.22), Vector2(0.98, 0.08),
				Vector2(0.4, 0.06), Vector2(0.12, 0.12), Vector2(0.16, 0.5), Vector2(-0.16, 0.5), Vector2(-0.12, 0.12),
				Vector2(-0.4, 0.06), Vector2(-0.98, 0.08), Vector2(-0.45, -0.22), Vector2(-0.12, -0.2)])
			for i in bird.size():
				bird[i] = c + bird[i] * k
			var dim := col if falcon_rest <= 0.0 else Color(col, col.a * 0.4)
			draw_colored_polygon(bird, dim)
			if falcon_rest > 0.0:
				draw_arc(c, r * 0.92, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - falcon_rest), 40, Color(1.0, 0.75, 0.3, col.a), w, true)
		"boost":
			# A capsule, half orange, laid aslant (the pills).
			var axis := Vector2(1, -1).normalized()
			var a := c - axis * r * 0.45
			var b := c + axis * r * 0.45
			draw_line(a, c, Color(1.0, 0.6, 0.2, col.a), r * 0.5, true)
			draw_line(c, b, col, r * 0.5, true)
			draw_circle(a, r * 0.25, Color(1.0, 0.6, 0.2, col.a))
			draw_circle(b, r * 0.25, col)
		"heal":
			# A cross, as on a first-aid kit.
			draw_rect(Rect2(c + Vector2(-r * 0.16, -r * 0.6), Vector2(r * 0.32, r * 1.2)), col)
			draw_rect(Rect2(c + Vector2(-r * 0.6, -r * 0.16), Vector2(r * 1.2, r * 0.32)), col)
		"reload":
			draw_arc(c, r * 0.68, -0.6, PI * 1.45, 28, col, w, true)
			var head := c + Vector2.from_angle(-0.6) * r * 0.68
			draw_colored_polygon(PackedVector2Array([head + Vector2(-r * 0.3, -r * 0.05), head + Vector2(r * 0.22, -r * 0.18), head + Vector2(r * 0.05, r * 0.32)]), col)
		"jump":
			draw_line(c + Vector2(0, r * 0.75), c + Vector2(0, -r * 0.15), col, w * 1.2, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.5, -r * 0.05), c + Vector2(0, -r * 0.75), c + Vector2(r * 0.5, -r * 0.05)]), col)
		"crouch":
			# A figure crouching: head, bent back, bent leg.
			draw_circle(c + Vector2(r * 0.15, -r * 0.55), r * 0.2, col)
			draw_polyline(PackedVector2Array([c + Vector2(r * 0.05, -r * 0.3), c + Vector2(-r * 0.2, r * 0.15), c + Vector2(r * 0.3, r * 0.3), c + Vector2(r * 0.25, r * 0.75)]), col, w * 1.15, true)
			draw_line(c + Vector2(-r * 0.2, r * 0.15), c + Vector2(-r * 0.45, r * 0.75), col, w * 1.15, true)
		"prone":
			# A figure lying on its front, propped on the arms.
			draw_circle(c + Vector2(-r * 0.6, -r * 0.05), r * 0.2, col)
			draw_line(c + Vector2(-r * 0.38, r * 0.12), c + Vector2(r * 0.8, r * 0.22), col, w * 1.3, true)
			draw_line(c + Vector2(-r * 0.3, r * 0.14), c + Vector2(-r * 0.45, r * 0.45), col, w, true)
		"fists":
			# (Only if its picture is missing.) A closed fist seen from the front: four knuckles over the folded fingers, the thumb across.
			draw_rect(Rect2(c + Vector2(-r * 0.5, -r * 0.42), Vector2(r * 1.0, r * 0.84)), col, false, w, true)
			for k in 3:
				var kx := -r * 0.5 + (k + 1) * r * 0.25
				draw_line(c + Vector2(kx, -r * 0.42), c + Vector2(kx, -r * 0.05), col, w * 0.8, true)
			draw_line(c + Vector2(-r * 0.5, r * 0.12), c + Vector2(r * 0.2, r * 0.12), col, w, true)
			draw_line(c + Vector2(-r * 0.3, r * 0.42), c + Vector2(-r * 0.3, r * 0.72), col, w, true)
			draw_line(c + Vector2(r * 0.3, r * 0.42), c + Vector2(r * 0.3, r * 0.72), col, w, true)
		"use":
			# An open hand: the palm, four fingers and the thumb.
			draw_circle(c + Vector2(0, r * 0.28), r * 0.36, col)
			for k in 4:
				var fx := -r * 0.3 + k * r * 0.2
				draw_line(c + Vector2(fx, r * 0.1), c + Vector2(fx, -r * 0.62 + absf(k - 1.5) * r * 0.1), col, w * 1.1, true)
			draw_line(c + Vector2(r * 0.3, r * 0.3), c + Vector2(r * 0.62, -r * 0.05), col, w * 1.1, true)
		"grenade":
			draw_circle(c + Vector2(0, r * 0.2), r * 0.46, col)
			draw_rect(Rect2(c + Vector2(-r * 0.16, -r * 0.48), Vector2(r * 0.32, r * 0.26)), col)
			draw_line(c + Vector2(r * 0.12, -r * 0.42), c + Vector2(r * 0.5, -r * 0.05), col, w, true)
			draw_arc(c + Vector2(-r * 0.36, -r * 0.5), r * 0.17, 0.0, TAU, 14, col, w * 0.7, true)
		"smoke":
			# A can with a cloud over it.
			draw_rect(Rect2(c + Vector2(-r * 0.22, -r * 0.05), Vector2(r * 0.44, r * 0.7)), col)
			for p: Vector3 in [Vector3(-0.3, -0.42, 0.26), Vector3(0.05, -0.62, 0.3), Vector3(0.36, -0.38, 0.24)]:
				draw_circle(c + Vector2(p.x, p.y) * r, p.z * r, col)
		"swap":
			# Two arrows, one each way.
			draw_line(c + Vector2(-r * 0.7, -r * 0.3), c + Vector2(r * 0.45, -r * 0.3), col, w, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.35, -r * 0.6), c + Vector2(r * 0.8, -r * 0.3), c + Vector2(r * 0.35, 0.0)]), col)
			draw_line(c + Vector2(r * 0.7, r * 0.3), c + Vector2(-r * 0.45, r * 0.3), col, w, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.35, 0.0), c + Vector2(-r * 0.8, r * 0.3), c + Vector2(-r * 0.35, r * 0.6)]), col)
		"map":
			# A folded map: three panels, the middle one raised.
			var pts := PackedVector2Array([c + Vector2(-r * 0.75, -r * 0.5), c + Vector2(-r * 0.25, -r * 0.65), c + Vector2(r * 0.25, -r * 0.5),
				c + Vector2(r * 0.75, -r * 0.65), c + Vector2(r * 0.75, r * 0.55), c + Vector2(r * 0.25, r * 0.7), c + Vector2(-r * 0.25, r * 0.55),
				c + Vector2(-r * 0.75, r * 0.7), c + Vector2(-r * 0.75, -r * 0.5)])
			draw_polyline(pts, col, w * 0.8, true)
			draw_line(c + Vector2(-r * 0.25, -r * 0.65), c + Vector2(-r * 0.25, r * 0.55), col, w * 0.7, true)
			draw_line(c + Vector2(r * 0.25, -r * 0.5), c + Vector2(r * 0.25, r * 0.7), col, w * 0.7, true)
		"lean_l", "lean_r":
			# (Only if its picture is missing.) A body leaning out from behind a wall edge.
			var k := -1.0 if kind == "lean_l" else 1.0
			draw_line(c + Vector2(-k * r * 0.55, -r * 0.7), c + Vector2(-k * r * 0.55, r * 0.7), col, w * 0.8, true)
			draw_line(c + Vector2(-k * r * 0.1, r * 0.6), c + Vector2(k * r * 0.25, -r * 0.25), col, w, true)
			draw_circle(c + Vector2(k * r * 0.4, -r * 0.5), r * 0.2, col)
		"look":
			# An eye with a turning arrow round it (look round without turning).
			draw_arc(c + Vector2(0, r * 0.4), r * 0.7, -PI * 0.78, -PI * 0.22, 16, col, w * 0.7, true)
			draw_arc(c - Vector2(0, r * 0.4), r * 0.7, PI * 0.22, PI * 0.78, 16, col, w * 0.7, true)
			draw_circle(c, r * 0.18, col)
			draw_arc(c, r * 0.95, -PI * 0.15, PI * 1.15, 24, col, w * 0.6, true)
			draw_line(c + Vector2(r * 0.95, 0).rotated(-PI * 0.15), c + Vector2(r * 0.95, 0).rotated(-PI * 0.15) + Vector2(-r * 0.3, -r * 0.1), col, w * 0.6, true)
		"view":
			# An eye: the outline and the pupil.
			draw_arc(c + Vector2(0, r * 0.55), r * 0.95, -PI * 0.78, -PI * 0.22, 20, col, w * 0.8, true)
			draw_arc(c - Vector2(0, r * 0.55), r * 0.95, PI * 0.22, PI * 0.78, 20, col, w * 0.8, true)
			draw_circle(c, r * 0.24, col)
		"pause":
			draw_rect(Rect2(c + Vector2(-r * 0.5, -r * 0.6), Vector2(r * 0.32, r * 1.2)), col)
			draw_rect(Rect2(c + Vector2(r * 0.18, -r * 0.6), Vector2(r * 0.32, r * 1.2)), col)
