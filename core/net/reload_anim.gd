class_name ReloadAnim
extends RefCounted
## How a magazine reload looks, step by step, from how far into it the weapon is (0..1 of its
## reload time: WeaponSim's reload_left). Presentation only: the rules (WeaponSim) decide when the
## rounds go in; this says where the hands, the weapon and the magazine are meanwhile, and when its
## sounds fall, so the first-person view (Viewmodel) and its sounds agree.
##
## Two kinds (the owner, Nov 1: a tactical reload and an empty one, as Call of Duty's):
## - Tactical (rounds left, one in the chamber): the weapon cants to show the magwell, the left hand
##   leaves the handguard, pulls the magazine down and stows it, brings a full one up and seats it
##   (a click), and goes back to the handguard.
## - Empty (nothing left): the same quicker, the spent magazine let fall instead of stowed, then the
##   left hand reaches for the charging handle (a pistol's slide), pulls it back and lets it run
##   forward to chamber a round, then back to the handguard. Its reload time is longer
##   (WeaponData.reload_empty_time).
##
## Phases: [name, start, end] in 0..1 of the reload.
const TACTICAL := [["tilt", 0.0, 0.12], ["out", 0.12, 0.34], ["fetch", 0.34, 0.56], ["in", 0.56, 0.76], ["back", 0.76, 1.0]]
const EMPTY := [["tilt", 0.0, 0.09], ["out", 0.09, 0.24], ["fetch", 0.24, 0.42], ["in", 0.42, 0.6], ["reach", 0.6, 0.7],
	["pull", 0.7, 0.8], ["release", 0.8, 0.86], ["back", 0.86, 1.0]]
## Sounds: [name, at] in 0..1: the magazine leaving, the new one seating, the bolt running home.
const TACTICAL_SOUNDS := [["mag_out", 0.2], ["mag_in", 0.72]]
const EMPTY_SOUNDS := [["mag_out", 0.14], ["mag_in", 0.57], ["bolt", 0.82]]
## How far the magazine comes down (metres, the weapon's space) and how far a spent one falls before
## it is out of sight.
const MAG_DOWN := 0.16
const MAG_FALL := 0.9
## The cant to show the magwell (radians: roll, the magwell turned up towards the eye; pitch,
## the muzzle a little up), the weapon brought in towards the middle and up (metres, camera space),
## and the charging handle's travel (metres).
## (Higher and further in than it was, 0.15 up and 0.08 in: on a wide phone screen the magwell sat
## at the bottom edge and the hand's work with the magazine went on under it, out of sight.)
## (And further from the eye, 0.04 -> 0.1: brought up as near as before, the right forearm filled
## a third of the screen.)
const TILT := Vector2(-0.62, 0.3)
const TILT_SHIFT := Vector3(-0.06, 0.07, -0.03)
const HANDLE_TRAVEL := 0.07


static func phases(empty: bool) -> Array:
	return EMPTY if empty else TACTICAL


static func sounds(empty: bool) -> Array:
	return EMPTY_SOUNDS if empty else TACTICAL_SOUNDS


## The phase at `t` ([name, 0..1 through it]); before 0 or after 1, ["", 0].
static func phase_at(t: float, empty: bool) -> Array:
	if t < 0.0 or t > 1.0:
		return ["", 0.0]
	for p: Array in phases(empty):
		if t <= float(p[2]):
			return [p[0], clampf((t - float(p[1])) / maxf(float(p[2]) - float(p[1]), 0.001), 0.0, 1.0)]
	return ["", 0.0]


## The sounds whose moment falls in (from, to]: a frame's worth of the reload.
static func sounds_between(from: float, to: float, empty: bool) -> Array[String]:
	var out: Array[String] = []
	for s: Array in sounds(empty):
		if float(s[1]) > from and float(s[1]) <= to:
			out.append(String(s[0]))
	return out


## The pose at `t`: {"tilt": 0..1 the cant, "hand": where the left hand is, as weights
## {"fore", "mag", "pouch", "handle"} summing to 1, "mag": the magazine's drop (metres down from
## seated, the left hand under it; MAG_FALL a spent one fallen), "mag_shown": whether a magazine is
## in sight, "mag_with_hand": whether it is in the hand away from the magwell (fetching), "handle":
## the charging handle's pull 0..1}.
static func pose(t: float, empty: bool) -> Dictionary:
	var out := {"tilt": 0.0, "hand": {"fore": 1.0, "mag": 0.0, "pouch": 0.0, "handle": 0.0}, "mag": 0.0, "mag_shown": true,
		"mag_with_hand": false, "handle": 0.0}
	var ph := phase_at(t, empty)
	var name := String(ph[0])
	var k: float = smoothstep(0.0, 1.0, float(ph[1]))
	if name == "":
		return out
	# The cant comes in over "tilt", holds, and goes over "back".
	out["tilt"] = k if name == "tilt" else (1.0 - k if name == "back" else 1.0)
	match name:
		"tilt":
			out["hand"] = _hand("fore", "mag", k if empty else k * 0.5)
		"out":
			if empty:
				# The spent one is let go: it drops out and falls away while the hand goes to the pouch.
				out["hand"] = _hand("mag", "pouch", k)
				out["mag"] = MAG_FALL * k * k
				out["mag_shown"] = k < 0.85
			else:
				# Pulled down out of the magwell in the hand.
				out["hand"] = _hand("fore", "mag", 0.5 + 0.5 * minf(k * 2.0, 1.0))
				out["mag"] = MAG_DOWN * k
		"fetch":
			out["mag_with_hand"] = true
			out["mag"] = MAG_DOWN
			if empty:
				# A full one from the pouch, up under the magwell.
				out["hand"] = _hand("pouch", "mag", k)
			else:
				# The old one down into the pouch, a full one back up.
				out["hand"] = _hand("mag", "pouch", 1.0 - absf(k - 0.5) * 2.0)
		"in":
			# Pushed up into the magwell.
			out["hand"] = _hand("mag", "fore", 0.0)
			out["mag"] = MAG_DOWN * (1.0 - k)
		"reach":
			out["hand"] = _hand("mag", "handle", k)
		"pull":
			out["hand"] = _hand("handle", "fore", 0.0)
			out["handle"] = k
		"release":
			out["hand"] = _hand("handle", "fore", 0.0)
			out["handle"] = 1.0 - k
		"back":
			out["hand"] = _hand("handle" if empty else "mag", "fore", k)
	return out


## Hand weights: from `a` to `b` by `k`.
static func _hand(a: String, b: String, k: float) -> Dictionary:
	var w := {"fore": 0.0, "mag": 0.0, "pouch": 0.0, "handle": 0.0}
	w[a] = float(w[a]) + 1.0 - k
	w[b] = float(w[b]) + k
	return w
