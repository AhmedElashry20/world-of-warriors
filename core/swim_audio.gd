class_name SwimAudio
extends RefCounted
## What one body in the water sounds like, from its swimming state alone: a splash going in and
## one coming out, a stroke every so often while it moves (slower treading water), bubbles when
## it is drowning. One of these per body (the local player's, and every other body's heard from
## where it is). It only says which sound is due: whoever owns it plays it. Presentation only.
## Numbers: data/audio/mix.json "swim" and "underwater".

var was_swimming := false
var _stroke_t := 0.0
var _bubbles_t := 0.0
var _stroke_i := 0
## How far under the ears are, eased towards the state's target (the local player's muffle).
var underwater := 0.0


## Advances by `dt`; returns the sounds due now: "splash_in", "splash_out", "swim_stroke_1", "swim_stroke_2",
## "bubbles".
func update(swimming: bool, drowning: bool, speed: float, dt: float) -> PackedStringArray:
	var due := PackedStringArray()
	if swimming and not was_swimming:
		due.append("splash_in")
		_stroke_t = AudioMix.num("swim", "stroke_every", 1.1) * 0.6
		_bubbles_t = AudioMix.num("swim", "bubbles_every", 1.7)
	elif was_swimming and not swimming:
		due.append("splash_out")
	was_swimming = swimming
	if swimming:
		var moving := speed > AudioMix.num("swim", "min_speed", 0.3)
		_stroke_t -= dt
		if _stroke_t <= 0.0:
			_stroke_t = AudioMix.num("swim", "stroke_every" if moving else "stroke_every_tread", 1.1)
			_stroke_i += 1
			due.append("swim_stroke_%d" % (_stroke_i % 2 + 1))
		if drowning:
			_bubbles_t -= dt
			if _bubbles_t <= 0.0:
				_bubbles_t = AudioMix.num("swim", "bubbles_every", 1.7)
				due.append("bubbles")
	underwater = move_toward(underwater, AudioMix.underwater_target(swimming, drowning), AudioMix.num("underwater", "ease_per_sec", 4.0) * dt)
	return due


## The level (dB) of a sound of this tracker's kinds.
static func level_db(sound: String) -> float:
	if sound.begins_with("splash"):
		return AudioMix.num("swim", "splash_db", 0.0)
	if sound == "bubbles":
		return AudioMix.num("swim", "bubbles_db", -9.0)
	return AudioMix.num("swim", "stroke_db", -7.0)
