class_name NetInput
extends RefCounted
## One tick of player input, the only thing a client sends about its own movement. The server
## rebuilds it with from_array(), which rejects malformed data and clamps every field, so a
## modified client cannot move faster or look further than the rules allow.

const JUMP := 1
const SPRINT := 2
const CROUCH := 4
const WALK := 8
const FIRE := 16
const AIM := 32
const ALL_BUTTONS := JUMP | SPRINT | CROUCH | WALK | FIRE | AIM
const PITCH_LIMIT := 1.45
const FIELDS := 6

var seq: int = 0
var move := Vector2.ZERO
var yaw: float = 0.0
var pitch: float = 0.0
var buttons: int = 0


func has(button: int) -> bool:
	return buttons & button != 0


func to_array() -> Array:
	return [seq, move.x, move.y, yaw, pitch, buttons]


## Returns null when the payload is not a well-formed input frame.
static func from_array(a: Variant) -> NetInput:
	if not a is Array or (a as Array).size() != FIELDS:
		return null
	var arr: Array = a
	if typeof(arr[0]) != TYPE_INT or typeof(arr[5]) != TYPE_INT:
		return null
	for i in range(1, 5):
		if not typeof(arr[i]) in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(arr[i])):
			return null
	var f := NetInput.new()
	f.seq = arr[0]
	f.move = Vector2(float(arr[1]), float(arr[2])).limit_length(1.0)
	f.yaw = wrapf(float(arr[3]), -PI, PI)
	f.pitch = clampf(float(arr[4]), -PITCH_LIMIT, PITCH_LIMIT)
	f.buttons = int(arr[5]) & ALL_BUTTONS
	return f
