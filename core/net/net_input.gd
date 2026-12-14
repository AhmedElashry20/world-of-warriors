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
const RELOAD := 64
const PRONE := 128
const LEAN_LEFT := 256
const LEAN_RIGHT := 512
## Held weapon: set = the second slot (pistol), clear = the first (rifle). A level, not a press,
## so a lost or replayed input frame cannot switch twice.
const SECONDARY := 1024
## Held: a grenade cooking in the hand; released: thrown.
const GRENADE := 2048
## Pressed: pick up the weapon on the ground nearby (the server acts on the press).
const USE := 4096
## Held: the throwable chosen is a smoke grenade, not a frag (a level, as SECONDARY).
const SMOKE := 8192
## Held weapon: set = the second long gun (PUBG's two primaries), when SECONDARY is not set. A level.
const WEAPON2 := 16384
## Held: heal (a first-aid kit when hurt below a kit's mark and one is carried, else a bandage).
const HEAL := 32768
## With GRENADE: the throw is a stun grenade (from its own count).
const FLASH := 65536
## Call of Duty's tactical sprint: held with SPRINT (Shift tapped twice; on a phone, the thumb
## pushed past the run mark), a faster run for a short while (NetPlayer.TAC_TIME).
const TAC_SPRINT := 131072
## Held: take pills (Loadout.PILL_BOOST energy), at any health.
const BOOST := 262144
## Pressed: release the falcon at where the look meets the world (FalconSim; docs/IDEAS.md 1).
const FALCON := 524288
## Played on a touch screen: the weapon kicks and spreads less (NetPlayer.TOUCH_KICK, TOUCH_SPREAD),
## as mobile shooters ease them for a thumb against a mouse.
const TOUCH := 1048576
## Held weapon put away (a level, as SECONDARY): empty hands, the fists up; FIRE then punches
## (Loadout.PUNCH_*). PUBG's holster, asked for by the owner on Dec 13 ("he can fight with his hands
## and lower the weapon").
const HOLSTER := 2097152
## Held to switch the held weapon's fire mode (single, burst, auto; WeaponData.modes): each press
## the next mode it has (WeaponSim.step, on the press, not while held).
const FIRE_MODE := 4194304
const ALL_BUTTONS := JUMP | SPRINT | CROUCH | WALK | FIRE | AIM | RELOAD | PRONE | LEAN_LEFT | LEAN_RIGHT | SECONDARY | GRENADE | USE | SMOKE | WEAPON2 | HEAL | FLASH | TAC_SPRINT | BOOST | FALCON | TOUCH | HOLSTER | FIRE_MODE
const PITCH_LIMIT := 1.45
const FIELDS := 7

var seq: int = 0
var move := Vector2.ZERO
var yaw: float = 0.0
var pitch: float = 0.0
var buttons: int = 0
## Server tick (fractional) at which this client was drawing other players when it made this
## input. The server checks shots against that moment and limits how far back it goes.
var view_tick: float = 0.0


func has(button: int) -> bool:
	return buttons & button != 0


func to_array() -> Array:
	return [seq, move.x, move.y, yaw, pitch, buttons, view_tick]


## Returns null when the payload is not a well-formed input frame.
static func from_array(a: Variant) -> NetInput:
	if not a is Array or (a as Array).size() != FIELDS:
		return null
	var arr: Array = a
	if typeof(arr[0]) != TYPE_INT or typeof(arr[5]) != TYPE_INT:
		return null
	for i in [1, 2, 3, 4, 6]:
		if not typeof(arr[i]) in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(arr[i])):
			return null
	var f := NetInput.new()
	f.seq = arr[0]
	f.move = Vector2(float(arr[1]), float(arr[2])).limit_length(1.0)
	f.yaw = wrapf(float(arr[3]), -PI, PI)
	f.pitch = clampf(float(arr[4]), -PITCH_LIMIT, PITCH_LIMIT)
	f.buttons = int(arr[5]) & ALL_BUTTONS
	f.view_tick = float(arr[6])
	return f
