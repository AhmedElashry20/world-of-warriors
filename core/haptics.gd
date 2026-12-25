class_name Haptics
extends RefCounted
## The phone's own motor under the player's fingers: each shot a knock as hard as the weapon kicks,
## a hit and a kill told apart without looking, the magazine seating, a blow taken, a blast close by.
## (Until Dec 25 the game never moved the phone at all, though the Android build has asked for the
## permission since October.) Presentation only, on this machine, and nothing at all off a phone.
##
## Android's motor plays one pulse at a time and a new one cuts the last short, so a kill's pulse
## in the middle of a burst would be lost under the next shot. Each kind has a rank: while a higher
## one plays, a lower one is not sent.

## kind: [[milliseconds, strength 0..1] a pulse, ..., with [ms, 0] a pause between], rank.
const PULSES := {
	"tap": [[[7, 0.22]], 0],
	"shot_pistol": [[[14, 0.42]], 1],
	"shot_rifle": [[[16, 0.5]], 1],
	"shot_heavy": [[[32, 0.95]], 1],
	"dry": [[[6, 0.3]], 1],
	"mag_out": [[[9, 0.28]], 1],
	"mag_in": [[[15, 0.6]], 1],
	"bolt": [[[11, 0.45]], 1],
	"land": [[[24, 0.55]], 1],
	"hit": [[[11, 0.75]], 2],
	"head": [[[12, 1.0], [26, 0.0], [12, 0.8]], 3],
	"kill": [[[22, 1.0], [48, 0.0], [42, 0.9]], 4],
	"hurt": [[[46, 0.8]], 3],
	"blast": [[[130, 1.0]], 5],
}
## Settings.touch_vibration: none, light, full.
enum { OFF, LIGHT, FULL }
const LEVELS := 3
## Light: this much of a pulse's strength, and a little of its length.
const LIGHT_STRENGTH := 0.5
const LIGHT_LENGTH := 0.8
## Set by Settings (not asked here: this is compiled by tests before the autoloads exist).
static var level := FULL
## Off a phone nothing is sent; a test listens instead: called with (ms, strength).
static var listener := Callable()

static var _busy_until := 0
static var _busy_rank := -1


## Whether `kind` may play at `now` (ms): not under a stronger one still playing.
static func allowed(kind: String, now: int) -> bool:
	if level == OFF or not PULSES.has(kind):
		return false
	return now >= _busy_until or int(PULSES[kind][1]) >= _busy_rank


## `kind`'s pulses at `strength` (0..1 of its own) and the player's level: [[ms from the start, ms
## long, strength], ...], the pauses taken out.
static func plan(kind: String, strength := 1.0) -> Array:
	var out := []
	var at := 0
	for p: Array in PULSES[kind][0]:
		if float(p[1]) > 0.0:
			var k := float(p[1]) * clampf(strength, 0.0, 1.0) * (LIGHT_STRENGTH if level == LIGHT else 1.0)
			out.append([at, maxi(roundi(int(p[0]) * (LIGHT_LENGTH if level == LIGHT else 1.0)), 5), clampf(k, 0.05, 1.0)])
		at += int(p[0])
	return out


static func play(kind: String, strength := 1.0) -> void:
	if not listener.is_valid() and not OS.has_feature("mobile"):
		return
	var now := Time.get_ticks_msec()
	if not allowed(kind, now):
		return
	var pulses := plan(kind, strength)
	_busy_rank = int(PULSES[kind][1])
	_busy_until = now + int(pulses.back()[0]) + int(pulses.back()[1])
	var mine := _busy_until
	for p: Array in pulses:
		if int(p[0]) == 0:
			_send(p[1], p[2])
		else:
			var tree := Engine.get_main_loop() as SceneTree
			if tree:
				tree.create_timer(int(p[0]) / 1000.0, true, false, true).timeout.connect(func() -> void:
					# (Unless something stronger came in the pause.)
					if _busy_until == mine:
						_send(p[1], p[2]))


static func _send(ms: int, strength: float) -> void:
	if listener.is_valid():
		listener.call(ms, strength)
	else:
		Input.vibrate_handheld(ms, strength)


## A shot's pulse for the weapon kind the sounds go by (WeaponData.sound_kind) and how hard it
## kicks the view (WeaponData.camera_punch: a pistol 0.8, a rifle 0.6, a shotgun 2.2).
static func shot(kind: String, punch: float, canned := false) -> void:
	var heavy := punch >= 1.0
	play("shot_heavy" if heavy else ("shot_pistol" if kind.begins_with("pistol") else "shot_rifle"),
		(clampf(0.6 + punch * 0.18, 0.7, 1.0) if heavy else 1.0) * (0.6 if canned else 1.0))
