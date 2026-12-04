class_name AudioMix
extends RefCounted
## The mix's tuning numbers (`data/audio/mix.json`) and the pure rules that turn game numbers into
## sound levels: the wind's loudness from its speed, how quiet the town is at night, the muffle
## in the water, the heartbeat of a wounded player, the ringing after a blast. Presentation only:
## nothing here is read by the server or changes a rule.

const PATH := "res://data/audio/mix.json"
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func num(section: String, key: String, fallback := 0.0) -> float:
	var s: Variant = data().get(section, {})
	return float((s as Dictionary).get(key, fallback)) if s is Dictionary else fallback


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


## Ringing in the ears after a blast `distance` m away: its level (dB), or -INF when too far.
static func blast_ring_db(distance: float) -> float:
	var r := num("blast", "ring_radius", 14.0)
	if distance >= r:
		return -INF
	return lerpf(num("blast", "ring_db_near", -1.0), num("blast", "ring_db_far", -20.0), clampf(distance / r, 0.0, 1.0))
