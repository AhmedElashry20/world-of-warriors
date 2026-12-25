class_name Ambience
extends Node3D
## The sound of the place round the listener: wind everywhere (strongest in the open), the crowd
## round the covered souq and the market square, and how the spot itself sounds. Four times a
## second the camera's spot is classed open, covered (a roof, open sides: the souq) or inside (a
## roof and walls round) and the buses follow: reverb on gunfire and steps, the outside muffled.
## Presentation only.

const WIND := "res://assets/audio/ambience/wind.wav"
const CROWD := "res://assets/audio/ambience/crowd.wav"
const TRAFFIC := "res://assets/audio/ambience/traffic.wav"
## A district's living things (tools/audio/make_ambience.py, 2026-12-24: at night, with the crowd and
## the traffic turned down, a city had nothing left but wind): birds by day, crickets and a far
## dog by night, none in the rain. They fall quiet when a shot goes off close by.
const LIFE := {
	"birds": "res://assets/audio/ambience/birds.wav",
	"night": "res://assets/audio/ambience/night.wav",
	"dogs": "res://assets/audio/ambience/dogs.wav",
}
const CHECK_EVERY := 0.25
## A crowd's own level by day.
const CROWD_DB := -4.0
## Rays from the listener: up for a roof, and round about for walls (long enough to cross the
## biggest room), at two heights from the eye: under window sills and over door lintels, so a
## window or a doorway is not taken for a gap in the walls.
const ROOF_RAY := 10.0
const WALL_RAY := 12.5
const WALL_RAYS := 8
const WALL_HEIGHTS := [-0.7, 1.0]
## Of WALL_RAYS, this many must meet a wall for walls all round (a covered street is open both ways).
const WALLS_ROUND := 7
## Alley: a narrow street open to the sky: walls this many of the WALL_RAYS (two facing ones) close by.
const ALLEY_RAY := 6.0
## Where people gather in the town (crowd sound sources): the souq's middle and the square.
const CROWD_SPOTS := [Vector3(32.0, 1.6, 0.0), Vector3(0.0, 1.6, 0.0)]

## The range or online session (for its map), set by whoever adds this node.
var session: Node
## Current class of the listener's spot, and how enclosed it sounds (eased).
var place := "open"
var enclosure := 0.0

var _wind: AudioStreamPlayer
## A city's distant traffic (non-positional) and its loudness there.
var _traffic: AudioStreamPlayer
var _traffic_db := -80.0
var _crowds: Array[AudioStreamPlayer3D] = []
var _check := 0.0
## The living things playing here: LIFE's name -> its loop.
var _life: Dictionary = {}


func _ready() -> void:
	_wind = AudioStreamPlayer.new()
	_wind.stream = looped(WIND)
	_wind.bus = AudioSetup.AMBIENCE
	_wind.volume_db = AudioMix.wind_db(AudioMix.num("wind", "speed_calm", 3.0))
	add_child(_wind)
	_wind.play(randf() * 20.0)


## A loop over a whole file (the files are made to loop without a seam). The loop is set where the
## files are imported (whole length, uncompressed): set here at run time on QOA-compressed data,
## its end at the sample count, the mixer read past the data and the game crashed on an Android
## phone (Tecno Spark 20 Pro) as soon as a district's ambience started.
static func looped(path: String) -> AudioStream:
	return load(path)


## "open", "covered" or "inside" for a listener at `at`.
static func classify(space: PhysicsDirectSpaceState3D, at: Vector3) -> String:
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.UP * ROOF_RAY, 1)).is_empty():
		return "alley" if is_alley(space, at) else "open"
	var walls := 0
	for i in WALL_RAYS:
		var a := TAU * i / WALL_RAYS
		var dir := Vector3(sin(a), 0.0, cos(a)) * WALL_RAY
		for dy: float in WALL_HEIGHTS:
			var from := at + Vector3(0, dy, 0)
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir, 1)).is_empty():
				walls += 1
				break
	return "inside" if walls >= WALLS_ROUND else "covered"


## A narrow street under the open sky: a wall within ALLEY_RAY on both sides of the eye (a pair of
## opposite rays, at the eye's height and at the knee's), so shots and steps ring a little.
static func is_alley(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	for i in WALL_RAYS / 2:
		var a := TAU * i / WALL_RAYS
		var dir := Vector3(sin(a), 0.0, cos(a)) * ALLEY_RAY
		for dy: float in WALL_HEIGHTS:
			var from := at + Vector3(0, dy, 0)
			var both := not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir, 1)).is_empty() \
				and not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - dir, 1)).is_empty()
			if both:
				return true
	return false


## The living things heard at a time of day (a TimeOfDay preset): LIFE's names.
static func life_of(preset: String) -> Array[String]:
	if TimeOfDay.rain_of(preset) > 0.0:
		return []
	if TimeOfDay.is_night(preset):
		return ["night", "dogs"]
	return ["birds"]


## The wind's loop for a wind of `speed` m/s, heard from a spot as enclosed as `enclosure`: its
## level (dB) and pitch (a harder wind is louder and higher).
static func wind_mix(speed: float, enclosure: float) -> Dictionary:
	return {"db": AudioMix.wind_db_at(speed, enclosure), "pitch": AudioMix.wind_pitch(speed)}


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(dt)
	FrameCost.add("ambience", frame_t0)


## The living things of the time it is now, in place of those there were (night falls on a match: Nightfall).
func new_time() -> void:
	var now := life_of(String(session.get("time_of_day")))
	for kind: String in _life.keys():
		if kind not in now:
			(_life[kind] as Node).queue_free()
			_life.erase(kind)
	for kind in now:
		if _life.has(kind):
			continue
		var l := AudioStreamPlayer.new()
		l.stream = looped(LIFE[kind])
		l.bus = AudioSetup.AMBIENCE
		l.volume_db = -80.0
		add_child(l)
		l.play(randf() * 15.0)
		_life[kind] = l


func _process_timed(dt: float) -> void:
	var map: Node = session.get("map") if session else null
	if _crowds.is_empty() and (map is TownMap or map is CityMap):
		# A city district: crowds round its fighting area and the city's distant traffic.
		var spots: Array = CROWD_SPOTS if map is TownMap else (map as CityMap).crowd_spots()
		if map is CityMap:
			_traffic = AudioStreamPlayer.new()
			_traffic.stream = looped(TRAFFIC)
			_traffic.bus = AudioSetup.AMBIENCE
			_traffic_db = (map as CityMap).traffic_db()
			_traffic.volume_db = _traffic_db
			add_child(_traffic)
			_traffic.play(randf() * 20.0)
		new_time()
		for spot: Vector3 in spots:
			var c := AudioStreamPlayer3D.new()
			c.stream = looped(CROWD)
			c.bus = AudioSetup.AMBIENCE
			c.unit_size = 9.0
			c.max_distance = 70.0
			c.volume_db = CROWD_DB
			add_child(c)
			c.global_position = spot
			c.play(randf() * 18.0)
			_crowds.append(c)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_check -= dt
	if _check <= 0.0:
		_check = CHECK_EVERY
		place = classify(cam.get_world_3d().direct_space_state, cam.global_position)
	enclosure = move_toward(enclosure, AudioMix.enclosure_of(place), dt * 2.0)
	AudioSetup.set_enclosure(enclosure)
	# The wind's level follows the server's wind (the same for everyone), quieter inside: it is
	# only heard through the walls (the bus is muffled too).
	var night: bool = session != null and TimeOfDay.is_night(String(session.get("time_of_day")))
	var wind := wind_mix(_wind_speed(), enclosure)
	_wind.volume_db = float(wind["db"])
	_wind.pitch_scale = float(wind["pitch"])
	if _traffic:
		_traffic.volume_db = _traffic_db - 8.0 * enclosure + AudioMix.night_db("traffic", night)
	if not _life.is_empty():
		var fx := session.get("_fx") as RangeFx
		var since := Time.get_ticks_msec() / 1000.0 - fx.last_bang if fx else 1000.0
		for kind: String in _life:
			var l := _life[kind] as AudioStreamPlayer
			# (Down within a quarter of a second, not cut.)
			l.volume_db = move_toward(l.volume_db, AudioMix.life_db(kind, enclosure, since), dt * 120.0)
	for c in _crowds:
		c.volume_db = CROWD_DB + AudioMix.night_db("crowd", night)


## The wind's speed now (m/s): the session's (the server's, as the bodies feel it), else the game's.
func _wind_speed() -> float:
	if session and session.has_method("sim_wind"):
		var w := (session.call("sim_wind") as Vector2).length()
		if w > 0.01:
			return w
	# The autoload by node, not by name: test runners load this script before autoloads exist.
	var state: Node = get_tree().root.get_node_or_null("GameState") if is_inside_tree() else null
	if state and state.has_method("wind_vector"):
		return (state.call("wind_vector") as Vector2).length()
	return 0.0
