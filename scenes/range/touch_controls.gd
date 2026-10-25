class_name TouchControls
extends Control
## On-screen controls for phones, laid out like mobile shooters: a joystick resting at the bottom
## left that a thumb takes from wherever it lands on the left (pushed fully forward it sprints),
## dragging anywhere on the right turns the view (slower while aiming), and buttons for fire (on
## both sides; it also turns the view while held), aim, crouch and prone (toggles), reload, jump,
## grenade, weapon swap, use and pause. Symbols only, no text, so no translation is needed. Presentation and
## input only: the range reads move, buttons and the view turn from here into its NetInput.

signal pause_pressed

## View turn per pixel of drag at 720 px screen height (radians).
const LOOK_PER_PIXEL := 0.0042
const STICK_RADIUS := 95.0
## [name, centre as a share of the screen (x, y), radius at 720 px height], laid out as the phone
## shooters lay them out (PUBG, Call of Duty): the big fire button under the right thumb with aim
## above it, jump, crouch and prone along the bottom right, reload and grenade beside them, a
## second fire button on the left above the stick (Settings.touch_left_fire), pause clear of the
## minimap and compass. Sizes and opacity follow Settings.touch_size / touch_opacity.
const BUTTONS := [
	["fire", Vector2(0.86, 0.6), 70.0],
	["fire_l", Vector2(0.11, 0.38), 44.0],
	["aim", Vector2(0.945, 0.4), 42.0],
	["jump", Vector2(0.95, 0.76), 40.0],
	["crouch", Vector2(0.815, 0.9), 35.0],
	["prone", Vector2(0.905, 0.92), 32.0],
	["reload", Vector2(0.725, 0.9), 33.0],
	["grenade", Vector2(0.735, 0.72), 30.0],
	["swap", Vector2(0.78, 0.47), 30.0],
	["use", Vector2(0.655, 0.72), 30.0],
	["pause", Vector2(0.67, 0.07), 26.0],
]
## Where the stick rests when no thumb is on it (a share of the screen); a thumb anywhere on the
## left takes it from where it lands.
const STICK_HOME := Vector2(0.15, 0.72)

## The buttons drawn and answering (empty: all of them); life mode shows fewer.
var shown: Array = []
## Movement, -1..1 each (y forward is negative, as the move_forward action).
var move := Vector2.ZERO
var aiming := false
var crouching := false
var proning := false
var firing := false
## The pistol in the hands (the swap button toggles it).
var secondary := false
## The grenade button is held (cooking); let go, it is thrown.
var grenade := false

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_at := Vector2.ZERO
## Finger index -> button name it went down on ("" for a look drag).
var _fingers := {}
var _look := Vector2.ZERO
var _jump := false
var _reload := false
var _use := false


func _ready() -> void:
	# Under a CanvasLayer there is no parent Control to stretch to: set the offsets too.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The layout is in shares of the screen: draw again whenever the screen size is known or changes.
	resized.connect(queue_redraw)


## Whether to use these controls: a touch screen, or --wow-touch to try them with a mouse.
static func wanted() -> bool:
	return DisplayServer.is_touchscreen_available() or GameState.cli.has("touch")


## The view turn since the last call (radians: x yaw, y pitch), then cleared.
func take_look() -> Vector2:
	var l := _look
	_look = Vector2.ZERO
	return l


## NetInput buttons for this tick; jump and reload count once per press.
func buttons() -> int:
	var b := 0
	if firing:
		b |= NetInput.FIRE
	if aiming:
		b |= NetInput.AIM
	if crouching:
		b |= NetInput.CROUCH
	if proning:
		b |= NetInput.PRONE
	if _jump:
		b |= NetInput.JUMP
	if _reload:
		b |= NetInput.RELOAD
	if secondary:
		b |= NetInput.SECONDARY
	if grenade:
		b |= NetInput.GRENADE
	if _use:
		b |= NetInput.USE
	_use = false
	if move.y < -0.92 and not aiming and not crouching and not proning:
		b |= NetInput.SPRINT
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


func _touch(finger: int, at: Vector2, down: bool) -> void:
	if down:
		var hit := _button_at(at)
		if hit != "":
			_fingers[finger] = hit
			match hit:
				"fire", "fire_l":
					firing = true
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
				"swap":
					secondary = not secondary
				"grenade":
					grenade = true
				"use":
					_use = true
				"pause":
					pause_pressed.emit()
		elif at.x < size.x * 0.45 and _stick_finger < 0:
			_stick_finger = finger
			_stick_origin = at
			_stick_at = at
		else:
			_fingers[finger] = ""
	else:
		if finger == _stick_finger:
			_stick_finger = -1
			move = Vector2.ZERO
		elif _fingers.get(finger, "") in ["fire", "fire_l"]:
			firing = false
		elif _fingers.get(finger, "") == "grenade":
			grenade = false
		_fingers.erase(finger)
	queue_redraw()


func _drag(finger: int, at: Vector2, relative: Vector2) -> void:
	if finger == _stick_finger:
		_stick_at = at
		var r := STICK_RADIUS * _scale()
		move = ((at - _stick_origin) / r).limit_length(1.0)
		queue_redraw()
	elif _fingers.get(finger, null) in ["", "fire", "fire_l"]:
		var k := LOOK_PER_PIXEL / _scale() * Settings.mouse_sensitivity / 10.0
		# Slower while aiming, as the phone shooters' "ADS sensitivity".
		if aiming:
			k *= Settings.touch_aim_sensitivity
		_look += Vector2(-relative.x, -relative.y) * k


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
		var c := Vector2(size.x * b[1].x, size.y * b[1].y)
		if at.distance_to(c) <= float(b[2]) * _scale() * Settings.touch_size * 1.15:
			return b[0]
	return ""


func _shows(name: String) -> bool:
	if name == "fire_l" and not Settings.touch_left_fire:
		return false
	return shown.is_empty() or name in shown


func _scale() -> float:
	return maxf(size.y, 1.0) / 720.0


func _draw() -> void:
	var s := _scale()
	var a := Settings.touch_opacity
	var edge := Color(1, 1, 1, 0.6 * a)
	var fill := Color(0, 0, 0, 0.28 * a)
	# The stick: where the thumb is, else resting at home so it is always there to find.
	var origin := _stick_origin if _stick_finger >= 0 else Vector2(size.x * STICK_HOME.x, size.y * STICK_HOME.y)
	draw_circle(origin, STICK_RADIUS * s, fill)
	draw_arc(origin, STICK_RADIUS * s, 0.0, TAU, 48, edge, 2.0 * s)
	draw_circle(origin + move * STICK_RADIUS * s, 34.0 * s, Color(1, 1, 1, 0.4 * a))
	# Pushed far forward: running (a mark at the top of the ring).
	if move.y < -0.92:
		draw_circle(origin + Vector2(0, -STICK_RADIUS * s), 9.0 * s, Color(1, 0.75, 0.3, 0.9 * a))
	for b: Array in BUTTONS:
		if not _shows(b[0]):
			continue
		var c := Vector2(size.x * b[1].x, size.y * b[1].y)
		var r: float = b[2] * s * Settings.touch_size
		var on: bool = (b[0] in ["fire", "fire_l"] and firing) or (b[0] == "aim" and aiming) or (b[0] == "crouch" and crouching) or (b[0] == "prone" and proning)
		draw_circle(c, r, Color(1, 0.55, 0.2, 0.4 * a) if on else fill)
		draw_arc(c, r, 0.0, TAU, 40, edge, 2.0 * s)
		_symbol(b[0], c, r * 0.5, s)


## Simple drawn symbols: a bullet for fire, a scope for aim, a circling arrow for reload, chevrons
## up and down for jump and crouch, two bars for pause.
func _symbol(kind: String, c: Vector2, r: float, s: float) -> void:
	var col := Color(1, 1, 1, 0.9 * Settings.touch_opacity)
	var w := 3.0 * s
	match kind:
		"fire", "fire_l":
			draw_rect(Rect2(c + Vector2(-r * 0.22, -r * 0.4), Vector2(r * 0.44, r * 1.1)), col)
			draw_circle(c + Vector2(0, -r * 0.4), r * 0.22, col)
		"aim":
			draw_arc(c, r * 0.8, 0.0, TAU, 32, col, w)
			draw_line(c - Vector2(r, 0), c + Vector2(r, 0), col, w * 0.6)
			draw_line(c - Vector2(0, r), c + Vector2(0, r), col, w * 0.6)
		"reload":
			draw_arc(c, r * 0.75, -0.4, PI * 1.5, 24, col, w)
			draw_line(c + Vector2(r * 0.75, -r * 0.3), c + Vector2(r * 0.95, r * 0.15), col, w)
		"jump":
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, r * 0.35), c + Vector2(0, -r * 0.4), c + Vector2(r * 0.7, r * 0.35)]), col, w)
		"crouch":
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, -r * 0.35), c + Vector2(0, r * 0.4), c + Vector2(r * 0.7, -r * 0.35)]), col, w)
		"prone":
			# A body lying flat: the head and a long line.
			draw_circle(c + Vector2(-r * 0.6, r * 0.05), r * 0.2, col)
			draw_line(c + Vector2(-r * 0.35, r * 0.15), c + Vector2(r * 0.75, r * 0.15), col, w * 1.3)
		"use":
			# An open hand: the palm and four fingers.
			draw_circle(c + Vector2(0, r * 0.25), r * 0.38, col)
			for k in 4:
				var fx := -r * 0.33 + k * r * 0.22
				draw_line(c + Vector2(fx, r * 0.05), c + Vector2(fx, -r * 0.6), col, w * 1.3)
		"grenade":
			draw_circle(c + Vector2(0, r * 0.12), r * 0.45, col)
			draw_rect(Rect2(c + Vector2(-r * 0.15, -r * 0.62), Vector2(r * 0.3, r * 0.3)), col)
			draw_arc(c + Vector2(-r * 0.32, -r * 0.5), r * 0.18, 0.0, TAU, 12, col, w * 0.6)
		"swap":
			# Two arrows, one each way.
			draw_line(c + Vector2(-r * 0.7, -r * 0.3), c + Vector2(r * 0.7, -r * 0.3), col, w)
			draw_polyline(PackedVector2Array([c + Vector2(r * 0.4, -r * 0.6), c + Vector2(r * 0.7, -r * 0.3), c + Vector2(r * 0.4, 0.0)]), col, w)
			draw_line(c + Vector2(r * 0.7, r * 0.3), c + Vector2(-r * 0.7, r * 0.3), col, w)
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.4, 0.0), c + Vector2(-r * 0.7, r * 0.3), c + Vector2(-r * 0.4, r * 0.6)]), col, w)
		"pause":
			draw_rect(Rect2(c + Vector2(-r * 0.55, -r * 0.6), Vector2(r * 0.35, r * 1.2)), col)
			draw_rect(Rect2(c + Vector2(r * 0.2, -r * 0.6), Vector2(r * 0.35, r * 1.2)), col)
