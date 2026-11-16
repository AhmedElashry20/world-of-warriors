class_name FrameCost
extends RefCounted
## Where a frame's script time goes, by part, for measuring on a device (tools/hitch_log.gd turns it
## on and prints it): each timed _process adds its microseconds under its name.

static var on := false
static var usec := {}
static var calls := {}


static func add(part: String, t0: int) -> void:
	if on:
		usec[part] = int(usec.get(part, 0)) + Time.get_ticks_usec() - t0
		calls[part] = int(calls.get(part, 0)) + 1


## The parts' cost in ms a frame over `frames` frames, the dearest first, as text; then cleared.
static func report(frames: int) -> String:
	var names := usec.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return int(usec[a]) > int(usec[b]))
	var out := PackedStringArray()
	for n: String in names:
		out.append("%s %.2f (%d a frame)" % [n, float(usec[n]) / 1000.0 / maxf(frames, 1), int(calls[n]) / maxi(frames, 1)])
	usec.clear()
	calls.clear()
	return ", ".join(out)
