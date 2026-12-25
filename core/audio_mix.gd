class_name AudioMix
extends RefCounted
## The mix's tuning numbers (`data/audio/mix.json`) and the pure rules that turn game numbers into
## sound levels: the wind's loudness from its speed, how quiet the town is at night, the muffle
## in the water, the heartbeat of a wounded player, the ringing after a blast. Presentation only:
## nothing here is read by the server or changes a rule.

const PATH := "res://data/audio/mix.json"
## Each sound's own levelling (dB), measured and written by tools/audio/level_sounds.py.
const TRIMS_PATH := "res://data/audio/trims.json"
static var _data: Dictionary = {}
static var _trims: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func num(section: String, key: String, fallback := 0.0) -> float:
	var s: Variant = data().get(section, {})
	return float((s as Dictionary).get(key, fallback)) if s is Dictionary else fallback


## What is added to `sound`'s level (dB) so that a bank's takes are heard equally loud and each
## weapon has its place (a sniper over a rifle over a pistol): 0 for a sound that needs nothing.
## (Before, Dec 24: a pistol was heard as loud as a sniper, a rifle 3 dB under both, and one
## gravel step in ten 5 dB over the others.)
static func trim(sound: String) -> float:
	if _trims.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TRIMS_PATH))
		_trims = (parsed as Dictionary).get("trims", {}) if parsed is Dictionary else {}
		_trims["_read"] = 0.0
	return float(_trims.get(sound, 0.0))


## 0..1 of the way from calm to a gale for a wind of `speed` m/s.
static func wind_share(speed: float) -> float:
	var lo := num("wind", "speed_calm", 3.0)
	var hi := num("wind", "speed_gale", 17.0)
	return clampf((speed - lo) / maxf(hi - lo, 0.01), 0.0, 1.0)


## How loud the wind's loop plays in the open (dB) for a wind of `speed` m/s.
static func wind_db(speed: float) -> float:
	return lerpf(num("wind", "db_calm", -24.0), num("wind", "db_gale", -4.0), wind_share(speed))


## A harder wind is also higher and thinner.
static func wind_pitch(speed: float) -> float:
	return lerpf(num("wind", "pitch_calm", 0.92), num("wind", "pitch_gale", 1.1), wind_share(speed))


## The wind heard from a spot as enclosed as `enclosure` (0 open .. 1 inside a room).
static func wind_db_at(speed: float, enclosure: float) -> float:
	return wind_db(speed) + num("wind", "indoor_db", -12.0) * clampf(enclosure, 0.0, 1.0)


## How much of the crowd and traffic is left at night, in dB (0 by day).
static func night_db(kind: String, night: bool) -> float:
	return num("night", kind + "_db", 0.0) if night else 0.0


## The birds, crickets and dogs of a place ("birds", "night", "dogs"): their level (dB) from a spot
## as enclosed as `enclosure`, `since` seconds after the last shot or blast close by. They stop
## at once, stay quiet for hush_seconds and come back over return_seconds, as birds do.
static func life_db(kind: String, enclosure: float, since: float) -> float:
	var back := clampf((since - num("life", "hush_seconds", 9.0)) / maxf(num("life", "return_seconds", 14.0), 0.01), 0.0, 1.0)
	return num("life", kind + "_db", -80.0) + num("life", "indoor_db", -9.0) * clampf(enclosure, 0.0, 1.0) \
		+ num("life", "hush_db", -26.0) * (1.0 - back)


## How enclosed a class of spot ("open", "alley", "covered", "inside") sounds, 0..1.
static func enclosure_of(place: String) -> float:
	var e: Variant = data().get("enclosure", {})
	return float((e as Dictionary).get(place, 0.0)) if e is Dictionary else 0.0


## How far under the water the ears are (0 dry .. 1): at the waterline while swimming, fully in
## when drowning. Eased by the caller.
static func underwater_target(swimming: bool, drowning: bool) -> float:
	if drowning:
		return num("underwater", "drowning_share", 1.0)
	return num("underwater", "swimming_share", 0.8) if swimming else 0.0


## The heartbeat of a wounded player at `hp`: {} while healthy, else {period, db}.
static func heartbeat(hp: float, alive: bool) -> Dictionary:
	var start := num("heartbeat", "hp_start", 40.0)
	if not alive or hp >= start:
		return {}
	var k := clampf(remap(hp, start, num("heartbeat", "hp_full", 10.0), 0.0, 1.0), 0.0, 1.0)
	return {
		"period": lerpf(num("heartbeat", "period_slow", 1.15), num("heartbeat", "period_fast", 0.52), k),
		"db": lerpf(num("heartbeat", "db_quiet", -20.0), num("heartbeat", "db_loud", -7.0), k),
	}


## The match's own tension, heard as a quieter heartbeat while no wound beats (mix "tension"):
## 0 when calm, up to 1. `s` holds what the HUD knows: "wanted_me" (bool: the hunt is
## on you), "op" (bool: a combat operation), "standing" (players still up, both sides), "playing"
## (bool), "clock" (seconds left), "gap" (the score between the teams) and "limit" (the score to
## win). Tense: being wanted; an operation down to its last few; a close team match's last seconds.
static func tension(s: Dictionary) -> float:
	if not bool(s.get("playing", false)):
		return 0.0
	var k := 0.0
	if bool(s.get("wanted_me", false)):
		k = num("tension", "wanted", 0.6)
	var standing := int(s.get("standing", 0))
	if bool(s.get("op", false)) and standing > 0 and standing <= int(num("tension", "op_last", 4.0)):
		k = maxf(k, 1.0 if standing <= 2 else num("tension", "op_few", 0.75))
	var last := num("tension", "last_seconds", 30.0)
	var clock := float(s.get("clock", INF))
	var close := absi(int(s.get("gap", 999))) <= maxi(int(num("tension", "close_gap", 3.0)), int(int(s.get("limit", 0)) * 0.1))
	if not bool(s.get("op", false)) and clock <= last and close:
		k = maxf(k, 0.5 + 0.5 * (1.0 - clampf(clock / last, 0.0, 1.0)))
	return k


## The tension's beat for `k` (tension()): {} at 0, else slower and quieter than a wound's.
static func tension_beat(k: float) -> Dictionary:
	if k <= 0.0:
		return {}
	return {
		"period": lerpf(num("tension", "period_slow", 1.05), num("tension", "period_fast", 0.6), k),
		"db": lerpf(num("tension", "db_quiet", -26.0), num("tension", "db_loud", -13.0), k),
	}


## Ringing in the ears after a blast `distance` m away: its level (dB), or -INF when too far.
static func blast_ring_db(distance: float) -> float:
	var r := num("blast", "ring_radius", 14.0)
	if distance >= r:
		return -INF
	return lerpf(num("blast", "ring_db_near", -1.0), num("blast", "ring_db_far", -20.0), clampf(distance / r, 0.0, 1.0))


## 0..1 of the way from a slow fall to a full dive for a free fall of `speed` m/s (down).
static func fall_share(speed: float) -> float:
	var lo := num("sky", "fall_slow", 10.0)
	var hi := num("sky", "fall_fast", 30.0)
	return clampf((speed - lo) / maxf(hi - lo, 0.01), 0.0, 1.0)


## The rushing air in a free fall of `speed` m/s: its level (dB) and pitch (a dive roars higher).
static func sky_wind_db(speed: float) -> float:
	return lerpf(num("sky", "wind_db_slow", -16.0), num("sky", "wind_db_fast", -3.0), fall_share(speed))


static func sky_wind_pitch(speed: float) -> float:
	return lerpf(num("sky", "wind_pitch_slow", 0.88), num("sky", "wind_pitch_fast", 1.18), fall_share(speed))


## The canopy's flutter under an open parachute sinking at `sink` m/s: louder pulled down fast.
static func flap_db(sink: float) -> float:
	var lo := num("sky", "chute_sink_slow", 2.4)
	var hi := num("sky", "chute_sink_fast", 7.0)
	return lerpf(num("sky", "flap_db_slow", -12.0), num("sky", "flap_db_fast", -5.0), clampf((sink - lo) / maxf(hi - lo, 0.01), 0.0, 1.0))


## A landing after falling at `speed` m/s: "hard" (a heavy thud, a grunt of kit) or "soft".
static func landing_kind(speed: float) -> String:
	return "hard" if speed >= num("sky", "land_hard_fall", 7.0) else "soft"
