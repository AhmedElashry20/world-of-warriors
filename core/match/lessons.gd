class_name Lessons
extends RefCounted
## What a new player is told as they play, a thing at a time, when it is of use, until they have done
## it once: move, look, shoot; what to do with no gun after the drop; reload; heal; the circle. In the
## place of pages to read before the first match. Pure logic: what is so now in, the line to show out.

## [id, the state that calls for it, the state that shows it done, the touch controls it is about].
## In the order they matter: the first that applies is the one said.
const ALL := [
	["jump", "in_plane", "falling", ["jump"]],
	["look", "warming", "looked", ["right"]],
	["move", "warming", "moved", ["stick"]],
	["shoot", "warming", "round_on", ["fire", "aim"]],
	["heal", "hurt", "healing", ["heal"]],
	["reload", "gun_low", "reloading", ["reload"]],
	["gun", "no_gun", "armed", []],
	["circle", "outside", "inside", ["map"]],
	["cover", "breath", "crouched", ["crouch"]],
]
## A lesson is not taken away before this, nor said more than TRIES times unheeded.
const LEAST := 1.2
const MOST := 14.0
const TRIES := 3
## The "well done" after it.
const PRAISE := 1.1
## Between two of them.
const REST := 0.7

var learnt := {}
var now := ""
## Just done: shown with a tick.
var praise := 0.0
var _t := 0.0
var _rest := 0.0
var _tried := {}


func _init(known := "") -> void:
	for id in known.split(",", false):
		learnt[id] = true


## `s`: the states above, true or absent. Returns the id newly learnt ("" mostly).
func tick(dt: float, s: Dictionary) -> String:
	if praise > 0.0:
		praise -= dt
		if praise <= 0.0:
			now = ""
			_rest = REST
		return ""
	if now != "":
		_t += dt
		var l := _of(now)
		if bool(s.get(l[2], false)) and _t >= LEAST:
			learnt[now] = true
			praise = PRAISE
			return now
		if not bool(s.get(l[1], false)) or _t >= MOST and l[1] != "warming":
			# (No longer of use, or not heeded: another time.)
			now = ""
			_rest = REST
		return ""
	_rest -= dt
	if _rest > 0.0:
		return ""
	for l: Array in ALL:
		var id := String(l[0])
		if learnt.has(id) or int(_tried.get(id, 0)) >= TRIES or not bool(s.get(l[1], false)):
			continue
		# (Done already without being told: nothing to say.)
		if bool(s.get(l[2], false)):
			learnt[id] = true
			return id
		now = id
		_t = 0.0
		_tried[id] = int(_tried.get(id, 0)) + 1
		break
	return ""


func about() -> Array:
	return _of(now)[3] if now != "" else []


func known() -> String:
	return ",".join(PackedStringArray(learnt.keys()))


static func _of(id: String) -> Array:
	for l: Array in ALL:
		if l[0] == id:
			return l
	return ["", "", "", []]
