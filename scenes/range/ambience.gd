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
const CHECK_EVERY := 0.25
## Rays from the listener: up for a roof, and round about for walls (long enough to cross the
## biggest room), at two heights from the eye: under window sills and over door lintels, so a
## window or a doorway is not taken for a gap in the walls.
const ROOF_RAY := 10.0
const WALL_RAY := 12.5
const WALL_RAYS := 8
const WALL_HEIGHTS := [-0.7, 1.0]
## Of WALL_RAYS, this many must meet a wall for walls all round (a covered street is open both ways).
const WALLS_ROUND := 7
const ENCLOSURE := {"open": 0.0, "covered": 0.35, "inside": 1.0}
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


func _ready() -> void:
	_wind = AudioStreamPlayer.new()
	_wind.stream = looped(WIND)
	_wind.bus = AudioSetup.AMBIENCE
	_wind.volume_db = -8.0
	add_child(_wind)
	_wind.play(randf() * 20.0)


## A WAV resource set to loop over its whole length (the files are made to loop without a seam).
static func looped(path: String) -> AudioStream:
	var s: AudioStream = load(path)
	if s is AudioStreamWAV:
		var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		# In samples, from the length: the data is compressed (QOA), so its byte count is not the
		# sample count (data / 2 put the end at a fifth of the loop: the wind repeated its first
		# 5 s, and a crowd started past that point ran out and stopped).
		w.loop_end = int(round(w.get_length() * w.mix_rate))
		return w
	return s


## "open", "covered" or "inside" for a listener at `at`.
static func classify(space: PhysicsDirectSpaceState3D, at: Vector3) -> String:
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.UP * ROOF_RAY, 1)).is_empty():
		return "open"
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


func _process(dt: float) -> void:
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
		for spot: Vector3 in spots:
			var c := AudioStreamPlayer3D.new()
			c.stream = looped(CROWD)
			c.bus = AudioSetup.AMBIENCE
			c.unit_size = 9.0
			c.max_distance = 70.0
			c.volume_db = -4.0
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
	enclosure = move_toward(enclosure, ENCLOSURE[place], dt * 2.0)
	AudioSetup.set_enclosure(enclosure)
	# Inside, the wind is only heard through the walls (the bus is muffled too).
	_wind.volume_db = lerpf(-8.0, -20.0, enclosure)
	if _traffic:
		_traffic.volume_db = _traffic_db - 8.0 * enclosure
